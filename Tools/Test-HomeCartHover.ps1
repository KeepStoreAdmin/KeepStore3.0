[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (Edge 1280 px, mouse vero via CDP) per le due aziende del LAB.
    [switch]$Lab
)

# HOME-CART-HOVER-1A - HOME: il carrello delle schede prodotto al passaggio del mouse resta del colore dell'azienda (accento piu scuro),
# non il nero del tema (`.card-product .box-icon:hover` con background-color !important, styles.css); l'icona usa il colore pensato per
# stare sopra l'accento (--ks-on-accent: nero sull'arancio, bianco sul rosso), a riposo e al passaggio. Stesso schema di PDP-UX-2A.
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser sulla pagina vera.
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
function Read-Repo([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $repoRoot $relativePath)) -replace "`r`n", "`n") }
$script:failures = 0
function Check([bool]$condition, [string]$code) {
    if ($condition) { Write-Output ('PASS ' + $code) } else { Write-Output ('FAIL ' + $code); $script:failures++ }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    $out = $text.Replace(($old -replace "`r`n", "`n"), ($new -replace "`r`n", "`n"))
    if ($out -eq $text) { throw ('MUTATION_NOT_APPLIED=' + $code) }
    return $out
}
# Corpo della regola con quel selettore esatto; vuoto se manca o se il selettore compare piu di una volta (una seconda regola piu avanti vincerebbe).
function Get-Rule([string]$css, [string]$selector) {
    $all = [regex]::Matches($css, '(?s)(?:^|\n)' + [regex]::Escape($selector) + ' \{([^}]*)\}')
    if ($all.Count -ne 1) { return '' }
    return $all[0].Groups[1].Value
}
$sel = 'body.ks-page-home #ksHomePage .ks-home-card-actions .ks-home-top-buy-action'

# S01 regole del blocco HOME-REDESIGN-2C: riposo con il testo sull'accento, passaggio con l'accento piu scuro che batte il nero del tema.
# Valore VINCENTE di una proprieta nella regola: l'ultima dichiarazione con !important se ce n'e una, altrimenti l'ultima
# (le scorciatoie `background`/`border` contano come la proprieta).
function Get-Decl([string]$body, [string[]]$props) {
    $last = ''; $lastImportant = ''
    foreach ($d in ($body -split ';')) {
        $mm = [regex]::Match($d, '^\s*([a-z-]+)\s*:\s*(.+?)\s*$', 'Singleline')
        if ($mm.Success -and ($props -contains $mm.Groups[1].Value)) {
            $last = $mm.Groups[2].Value
            if ($last -match '!important$') { $lastImportant = $last }
        }
    }
    if ($lastImportant) { return $lastImportant }
    return $last
}
function Test-Style([string]$css) {
    $rest = Get-Rule $css $sel
    $hover = Get-Rule $css ($sel + ':hover')
    # Anello dell'aggiunta in corso: il colore dell'icona, non il bianco fisso della regola piu vecchia.
    $spin = Get-Rule $css ($sel + '[data-ks-cart-busy="1"] .icon-cart-2::before')
    return ((Get-Decl $rest @('background', 'background-color')) -eq 'var(--primary-2, #D80027)' -and
            (Get-Decl $rest @('color')) -eq 'var(--ks-on-accent, #fff)' -and
            (Get-Decl $hover @('background', 'background-color')) -eq 'var(--primary-hover, #B8001F) !important' -and
            (Get-Decl $hover @('border', 'border-color')) -eq 'var(--primary-hover, #B8001F)' -and
            (Get-Decl $hover @('color')) -eq 'var(--ks-on-accent, #fff)' -and
            (Get-Decl $spin @('border', 'border-color', 'border-top-color')) -eq 'currentColor' -and
            (Get-Decl $spin @('border-right-color')) -eq 'transparent')
}
# S02 cache-buster del foglio cambiato (le copie in cache del vecchio foglio terrebbero il nero).
function Test-Buster([string]$master) {
    return ($master -match 'ThemeManager\.Asset\("css/theme-overrides\.css"\) & "\?v=([^"]+)"' -and $Matches[1] -ne '20261204-home-redesign-2c')
}

$css = Read-Repo 'Public/assets/keepstore/css/theme-overrides.css'
$master = Read-Repo 'Page.master'
Check (Test-Style $css) 'S01 HOME cart: rest text on accent, hover darker company accent with !important, busy ring in the icon colour'
Check (Test-Buster $master) 'S02 theme-overrides.css cache-buster changed'

function Detected([bool]$passes, [string]$code) { Check (-not $passes) ('MUTANT ' + $code + ' detected') }
# Le mutazioni partono dal sorgente corretto: con il sorgente gia rosso non hanno nulla da falsificare.
if ($script:failures -gt 0) { Write-Output 'MUTANTS_SKIPPED source already failing' } else {
Detected (Test-Style (Mutate $css 'background-color: var(--primary-hover, #B8001F) !important;' 'background-color: var(--primary-hover, #B8001F);' 'M01')) 'M01 hover without !important loses to the black theme hover'
Detected (Test-Style (Mutate $css 'border-color: var(--primary-hover, #B8001F);
  background-color: var(--primary-hover, #B8001F) !important;' 'border-color: #B8001F;
  background: #B8001F;' 'M02')) 'M02 fixed red hover (not the company accent)'
Detected (Test-Style (Mutate $css 'border-color: var(--primary-2, #D80027);
  background: var(--primary-2, #D80027);
  color: var(--ks-on-accent, #fff);' 'border-color: var(--primary-2, #D80027);
  background: var(--primary-2, #D80027);
  color: #fff;' 'M03')) 'M03 white icon at rest on every accent'
Detected (Test-Style (Mutate $css 'background-color: var(--primary-hover, #B8001F) !important;' 'background-color: var(--primary-2, #D80027) !important;' 'M05')) 'M05 hover with the plain accent (no darker shade)'
Detected (Test-Style (Mutate $css '!important;
  color: var(--ks-on-accent, #fff);
  box-shadow: none;
}' '!important;
  color: var(--ks-on-accent, #fff);
  box-shadow: none;
  color: var(--white);
}' 'M06')) 'M06 later declaration in the hover rule restores the white icon'
Detected (Test-Style (Mutate $css '  border-color: currentColor;
  border-right-color: transparent;
}' '  border-right-color: transparent;
}' 'M07')) 'M07 busy ring keeps the fixed white of the older rule'
Detected (Test-Style ($css + "`n${sel}:hover {`n  background: #000;`n}`n")) 'M09 a second hover rule later in the file'
Detected (Test-Buster ($master -replace '(theme-overrides\.css"\) & "\?v=)[^"]+"', '${1}20261204-home-redesign-2c"')) 'M08 old cache-buster'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $sqlFile = Join-Path $env:TEMP ('ks-cart-hover-' + [guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($sqlFile, "SELECT CONCAT('ksrow|', id, '|', LOWER(TRIM(url1))) AS r FROM aziende WHERE id IN (1,2) ORDER BY id;")
    try { $rows = & (Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1') -SqlFile $sqlFile } finally { Remove-Item -LiteralPath $sqlFile -Force -ErrorAction SilentlyContinue }
    $hosts = @{}
    foreach ($mm in [regex]::Matches((@($rows) -join "`n"), 'ksrow\|(\d)\|([a-z0-9\.\-]+)')) { $hosts[[int]$mm.Groups[1].Value] = $mm.Groups[2].Value }
    Check ($hosts.ContainsKey(1) -and $hosts.ContainsKey(2)) 'L00 hosts of the two LAB companies read from the LAB database'
    # Colori risolti dalle stesse variabili, nello stesso punto della pagina: un elemento sonda accanto a ogni pulsante.
    # Ogni colore (rgb, oklch, color(srgb ...)) ridotto agli stessi byte sRGB passando da una tela 1x1.
    $probe = @'
(function(){
 var cv=document.createElement('canvas'); cv.width=cv.height=1; var cx=cv.getContext('2d',{willReadFrequently:true});
 function rgb(v){ cx.clearRect(0,0,1,1); cx.fillStyle='#010203'; cx.fillStyle=v; cx.fillRect(0,0,1,1); var d=cx.getImageData(0,0,1,1).data; return d[0]+','+d[1]+','+d[2]; }
 function want(a){ var p=document.createElement('span'); p.style.cssText='position:absolute;width:1px;height:1px;background-color:var(--primary-hover);color:var(--ks-on-accent);border:1px solid var(--primary-2)';
  a.parentNode.appendChild(p); var ps=getComputedStyle(p); var w={hover:rgb(ps.backgroundColor),on:rgb(ps.color),accent:rgb(ps.borderTopColor)}; p.remove(); return w; }
 var all=[].slice.call(document.querySelectorAll('#ksHomePage .ks-home-card-actions .ks-home-top-buy-action'));
 if(!all.length) return JSON.stringify({x:-1});
 var bad=[], kinds={};
 all.forEach(function(a,i){ var w=want(a), s=getComputedStyle(a); var k=a.closest('[class*="ks-deal-card"]')?'deal':'grid'; kinds[k]=(kinds[k]||0)+1;
  if(a.matches(':hover')) return;
  if(rgb(s.backgroundColor)!==w.accent||rgb(s.color)!==w.on) bad.push(k+i+':'+rgb(s.backgroundColor)+'/'+rgb(s.color)+' want '+w.accent+'/'+w.on); });
 // Pulsante bersaglio del passaggio del mouse: il primo della scheda richiesta (window.__ksKind: 'deal' o 'grid').
 var pick=all.filter(function(x){ return (x.closest('[class*="ks-deal-card"]')?'deal':'grid')===(window.__ksKind||'grid'); });
 var a=pick.length?pick[0]:all[0]; var kind=a.closest('[class*="ks-deal-card"]')?'deal':'grid';
 if(!window.__ksKeep) a.scrollIntoView({block:'center',behavior:'instant'});
 var r=a.getBoundingClientRect(), s=getComputedStyle(a);
 // Anello dell'aggiunta in corso (stato occupato messo a mano, poi tolto): colore dell'icona su tre lati, un lato trasparente.
 var busy=a.getAttribute('data-ks-cart-busy'); a.setAttribute('data-ks-cart-busy','1'); var ic=a.querySelector('.icon-cart-2');
 var bs=ic?getComputedStyle(ic,'::before'):null; var ring=bs?{top:rgb(bs.borderTopColor),right:bs.borderRightColor,on:rgb(getComputedStyle(a).color)}:null;
 if(busy===null) a.removeAttribute('data-ks-cart-busy'); else a.setAttribute('data-ks-cart-busy',busy);
 return JSON.stringify({x:r.left+r.width/2,y:r.top+r.height/2,n:all.length,kinds:kinds,bad:bad,kind:kind,h:a.matches(':hover'),bg:rgb(s.backgroundColor),c:rgb(s.color),bc:rgb(s.borderTopColor),want:want(a),ring:ring});
})()
'@
    function Measure-Rest($b, [string]$url, [string]$tag) {
        Open-KsUrl $b $url 300 | Out-Null
        Start-Sleep -Seconds 3
        # Il puntatore lontano dai pulsanti prima della misura a riposo.
        $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = 1.0; y = 1.0 }
        $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
        Check ($m.x -ge 0) "$tag HOME has card cart buttons"
        if ($m.x -ge 0) {
            Check (@($m.bad).Count -eq 0) ("$tag at rest: $($m.n) carts ($(($m.kinds | ConvertTo-Json -Compress))) on the company accent with the on-accent icon " + ((@($m.bad) | Select-Object -First 3) -join '; '))
            Check ($null -ne $m.ring -and $m.ring.top -eq $m.want.on -and $m.ring.top -eq $m.ring.on -and $m.ring.right -match '^rgba\(0, 0, 0, 0\)$|^transparent$') "$tag busy ring in the icon colour ($($m.ring.top), right $($m.ring.right))"
        }
        $script:rest = $m
    }
    $b = Start-KsBrowser -LoopbackHosts @($hosts[1], $hosts[2]) -Width 1280 -Height 900
    try {
        foreach ($c in 1, 2) {
            $null = Invoke-KsJs $b "(function(){window.__ksKind='grid';window.__ksKeep=false;return 1})()"
            Measure-Rest $b ('https://' + $hosts[$c] + ':18843/Default.aspx') "L1$c company $c 1280"
            $m = $script:rest
            if ($m.x -lt 0) { continue }
            # Azienda 1 ha schede offerta e schede griglia, azienda 2 solo griglia (LAB): il passaggio si prova su ogni tipo presente.
            $kinds = @('grid'); if ($c -eq 1) { Check ($null -ne $m.kinds.PSObject.Properties['deal'] -and $null -ne $m.kinds.PSObject.Properties['grid']) 'L41 company 1 HOME has both deal and grid cards'; $kinds = @('deal', 'grid') }
            foreach ($k in $kinds) {
                $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = 1.0; y = 1.0 }
                $t = ([string](Invoke-KsJs $b ("(function(){window.__ksKind='" + $k + "';window.__ksKeep=false;return 1})()"))); $t = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
                $null = Invoke-KsJs $b "(function(){window.__ksKeep=true;return 1})()"
                $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = [double]$t.x; y = [double]$t.y }
                Start-Sleep -Milliseconds 700
                # Un fotogramma forza il ricalcolo degli stili dopo il movimento del mouse.
                $null = Invoke-KsCdp $b 'Page.captureScreenshot' @{ format = 'jpeg'; quality = 10; clip = @{ x = 0; y = 0; width = 10; height = 10; scale = 1 } }
                Start-Sleep -Milliseconds 400
                $h = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
                Check ($h.kind -eq $k -and $h.h -and $h.bg -ne '0,0,0' -and $h.bg -ne $h.want.accent -and $h.bg -eq $h.want.hover -and $h.bc -eq $h.want.hover -and $h.c -eq $h.want.on) "L2$c company $c $k card on hover: darker company accent $($h.bg), border $($h.bc), icon $($h.c) (want $($h.want.hover) / $($h.want.on))"
                Check ($null -ne $h.ring -and $h.ring.top -eq $h.want.on) "L5$c company $c $k card busy while hovered: ring in the icon colour ($($h.ring.top))"
            }
            $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = 1.0; y = 1.0 }
        }
    } finally { Stop-KsBrowser $b }
    # Telefono: nessun passaggio del mouse, ma il colore a riposo cambia anche qui.
    $b = Start-KsBrowser -LoopbackHosts @($hosts[1], $hosts[2]) -Width 390 -Height 844 -Mobile
    try {
        foreach ($c in 1, 2) { Measure-Rest $b ('https://' + $hosts[$c] + ':18843/Default.aspx') "L3$c company $c 390" }
    } finally { Stop-KsBrowser $b }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'HOME_CART_HOVER_PASS'
