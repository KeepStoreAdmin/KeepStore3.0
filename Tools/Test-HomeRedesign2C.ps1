[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 320/360/390/430, 744, tablet emulato 820 e 1024, desktop 1280) e aggiunta reale al carrello.
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$EvidenceDirectory = ''
)

# HOME-REDESIGN-2C - schede prodotto della HOME (04/12/2026).
# Azioni (carrello, preferiti, vedi prodotto, confronta) tolte dalla foto e messe in una fila in fondo alla scheda, sempre visibili, 44 px,
# quante ne stanno nella larghezza della fila; stesso pulsante del carrello (funzione RenderActionButtons invariata, variante compatta).
# Scheda offerta senza la fila di miniature, piu bassa, conto alla rovescia compatto con la scadenza leggibile dai lettori di schermo.
# Titolo quasi nero solo in HOME, sempre tre righe riservate.
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser sulla pagina vera (cascata completa) e aggiunta reale con e senza JS.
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
function Get-Fn([string]$vb, [string]$name) { return [regex]::Match($vb, '(?s)    (?:Protected|Private) Function ' + $name + '\(.*?End Function').Value }
function Get-Rule([string]$css, [string]$selector) {
    return [regex]::Match($css, '(?s)(?:^|\n)\s*' + [regex]::Escape($selector) + ' \{([^}]*)\}').Groups[1].Value
}
$P = 'body.ks-page-home #ksHomePage '
$actionsCall = "sb.Append(""<div class='ks-home-card-actions'>"").Append(RenderActionButtons(row, True)).Append(""</div>"")"

# S01 scheda a griglia: fila azioni dopo la disponibilita, fuori dalla foto, solo per le schede acquistabili (guardia informativa).
function Test-GridActions([string]$vb) {
    $f = Get-Fn $vb 'RenderGridCard'
    $info = $f.IndexOf("<div class='card-product-info'>"); $avail = $f.IndexOf('sb.Append(RenderAvailability(row))'); $call = $f.IndexOf($actionsCall)
    return ($info -gt 0 -and $avail -gt $info -and $call -gt $avail -and $f.Contains('If Not informativeOnly Then ' + $actionsCall) -and
            $f -notmatch 'RenderActionButtons\(row, False\)' -and ([regex]::Matches($f, 'RenderActionButtons\(')).Count -eq 1)
}
# S02 scheda offerta: fila azioni in fondo (dopo conto alla rovescia e barra), nessuna miniatura.
function Test-DealActions([string]$vb) {
    $f = Get-Fn $vb 'RenderDealCard'
    $progress = $f.IndexOf('sb.Append(progressHtml)'); $call = $f.IndexOf($actionsCall)
    return ($progress -gt 0 -and $call -gt $progress -and $f -notmatch 'RenderActionButtons\(row, False\)' -and
            $f -notmatch 'ks-deal-thumbs|ks-deal-slot--gallery|ProductGalleryImages|image-swap')
}
# S03 pulsante del carrello invariato: corpo di RenderActionButtons identico alla stable 29383381 (modulo nativo, richiesta idempotente, 4 azioni).
function Test-ButtonsUnchanged([string]$vb) {
    $f = Get-Fn $vb 'RenderActionButtons'
    $h = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($f))).Replace('-', '')
    return ($h -eq 'E1C547B4E02F02DD41530288E9D24174651929F99194D9AA3FE5625C10026E93' -and $f.Contains("form='ksNativeCartForm' name='ksCartAction'") -and
            $f.Contains('BuildNativeActionValue(articleId, tcId, 1D, requestId)'))
}
# S04 fila azioni nel flusso e sempre visibile (il tema la nasconde senza il passaggio del mouse da 1200 px).
function Test-ActionRow([string]$css) {
    $row = Get-Rule $css ($P + '.ks-home-card-actions .list-product-btn')
    $li = Get-Rule $css ($P + '.ks-home-card-actions .list-product-btn > li')
    $icon = Get-Rule $css ($P + '.ks-home-card-actions .box-icon')
    return ($row -match 'position: static;' -and $row -match 'flex-direction: row;' -and $row -match 'justify-content: flex-start;' -and
            $li -match 'opacity: 1;' -and $li -match 'visibility: visible;' -and $li -match 'transform: none;' -and $li -match 'transition: none;' -and
            $icon -match 'width: 44px;' -and $icon -match 'height: 44px;')
}
# S05 quante azioni: contenitore sulla fila, 4 da 200 px, 3 da 148 px, sotto carrello e preferiti.
function Test-ActionCount([string]$css) {
    return ((Get-Rule $css ($P + '.ks-home-card-actions')) -match 'container: ks-actions / inline-size;' -and
            $css -match '(?s)@container ks-actions \(max-width: 199\.98px\) \{\s*body\.ks-page-home #ksHomePage \.ks-home-card-actions \.list-product-btn > li:has\(> \.js-ks-compare\) \{ display: none; \}' -and
            $css -match '(?s)@container ks-actions \(max-width: 147\.98px\) \{\s*body\.ks-page-home #ksHomePage \.ks-home-card-actions \.list-product-btn > li:has\(> \.js-ks-quickview\) \{ display: none; \}' -and
            $css -notmatch 'container: ks-tile')
}
# S06 titolo quasi nero solo in HOME (anche visitato, passaggio del mouse e focus), tre righe riservate intatte.
function Test-Title([string]$css) {
    $m = [regex]::Match($css, '(?s)\nbody\.ks-page-home #ksHomePage \.card-product \.ks-card-title,\s*\nbody\.ks-page-home #ksHomePage \.card-product \.ks-card-title:visited \{([^}]*)\}')
    $h = [regex]::Match($css, '(?s)\nbody\.ks-page-home #ksHomePage \.card-product \.ks-card-title:hover,\s*\nbody\.ks-page-home #ksHomePage \.card-product \.ks-card-title:focus-visible \{([^}]*)\}')
    return ($m.Success -and $m.Groups[1].Value -match 'color: #1F2933 !important;' -and $h.Success -and $h.Groups[1].Value -match 'color: #1F2933 !important;' -and
            $h.Groups[1].Value -match 'text-decoration: underline;' -and $css -notmatch '(?m)^\.ks-card-title[^{]*\{[^}]*#1F2933' -and
            $css -match '(?s)\.ks-card-title \{[^}]*height: 3lh !important;')
}
# S07 niente miniature ne riserve della scheda offerta; niente altezza minima di 628 px.
function Test-NoGallery([string]$css, [string]$aspx) {
    return ($css -notmatch 'ks-deal-thumbs|ks-deal-slot--gallery' -and $aspx -notmatch 'ks-deal-thumbs|ks-deal-slot--gallery' -and $css -notmatch 'min-height: 628px')
}
# S08 il segnale "nel carrello" va prima della fila azioni, non sotto.
function Test-CartState([string]$js, [string]$master) {
    return ($js -match "target\.querySelector\('\.ks-home-card-actions,\.ks-card-buy-cta," -and $master -match 'keepstore-cart-state\.js"\) %>\?v=(?:20261204-home-redesign-2c|20261204-pdp-ux-2a|20261205-pdp-minicart-1a|20261225-header-anon-1a)"')
}
# S09 conto alla rovescia: 4 etichette (il ciclo d'avvio si rompe con meno voci) e scadenza scritta dal server per i lettori di schermo.
function Test-Countdown([string]$vb) {
    $f = Get-Fn $vb 'RenderCountdownBlock'
    return ($f -match "data-labels='g,h,m,s'" -and $f -match "<span class='visually-hidden'>Offerta valida fino al " -and $f -match 'deadline\.ToString\("dd/MM/yyyy HH:mm", ItCulture\)')
}
# S10 regole della vecchia colonna sulla foto tolte anche dalla pagina; versione del foglio di stile cambiata.
function Test-Leftovers([string]$aspx, [string]$master) {
    return ($aspx -notmatch 'ks-home-catalog-discovery \.card-product \.list-product-btn' -and
            $master -match 'theme-overrides\.css"\) & "\?v=(?:20261204-home-redesign-2c|20261205-home-cart-hover1a)"')
}

$css = Read-Repo 'Public\assets\keepstore\css\theme-overrides.css'
$vb = Read-Repo 'Default.aspx.vb'
$aspx = Read-Repo 'Default.aspx'
$master = Read-Repo 'Page.master'
$cartJs = Read-Repo 'Public\assets\keepstore\js\keepstore-cart-state.js'
Check (Test-GridActions $vb) 'S01 grid card: actions row after availability, informative guard kept'
Check (Test-DealActions $vb) 'S02 deal card: actions row last, no thumbnails'
Check (Test-ButtonsUnchanged $vb) 'S03 cart button markup unchanged (RenderActionButtons body = stable)'
Check (Test-ActionRow $css) 'S04 actions row in flow and always visible'
Check (Test-ActionCount $css) 'S05 number of actions by row width'
Check (Test-Title $css) 'S06 title near black only in HOME'
Check (Test-NoGallery $css $aspx) 'S07 no deal thumbnails, no 628 px minimum'
Check (Test-CartState $cartJs $master) 'S08 in-cart notice before the actions row'
Check (Test-Countdown $vb) 'S09 countdown labels and readable deadline'
Check (Test-Leftovers $aspx $master) 'S10 old photo-column rules gone, stylesheet version'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    $gridFn = Get-Fn $vb 'RenderGridCard'
    $moved = $gridFn.Replace('If Not informativeOnly Then ' + $actionsCall + "`n", '').Replace('sb.Append(RenderCornerBadgeStack(row, True))', 'If Not informativeOnly Then ' + $actionsCall + "`n        sb.Append(RenderCornerBadgeStack(row, True))")
    Detected (Test-GridActions ($vb.Replace($gridFn, $moved))) 'M01 actions back inside the photo'
    Detected (Test-ButtonsUnchanged (Mutate $vb "form='ksNativeCartForm' name='ksCartAction'" "name='ksCartAction'" 'M02')) 'M02 cart button loses its native form'
    Detected (Test-GridActions (Mutate $vb ('If Not informativeOnly Then ' + $actionsCall) $actionsCall 'M03')) 'M03 informative cards get actions'
    Detected (Test-ActionRow (Mutate $css '  visibility: visible;
  transform: none;
  transition: none;' '  transform: none;
  transition: none;' 'M04')) 'M04 actions hidden without hover'
    Detected (Test-Title (Mutate $css "`nbody.ks-page-home #ksHomePage .card-product .ks-card-title,`nbody.ks-page-home #ksHomePage .card-product .ks-card-title:visited {" "`n.ks-card-title,`n.ks-card-title:visited {" 'M05')) 'M05 title colour made global'
    Detected (Test-NoGallery ($css + "`nbody.ks-page-home .ks-home-deals .ks-deal-thumbs { display: grid; }") $aspx) 'M06 thumbnails back'
    Detected (Test-Leftovers $aspx ($master -replace 'theme-overrides\.css"\) & "\?v=[^"]+"', 'theme-overrides.css") & "?v=20261204-home-redesign-2b"')) 'M07 stylesheet version unchanged'
    Detected (Test-Countdown (Mutate $vb "data-labels='g,h,m,s'" "data-labels='g,h,m'" 'M08')) 'M08 countdown with three labels'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    # Misure sulla stable 29383381 prima del task (pagina intera e scheda offerta), LAB, 04/12/2026.
    $pageBefore = @{ 320 = 4234; 360 = 4170; 390 = 4201; 430 = 4259; 744 = 4451; 820 = 5045; 1024 = 4557; 1256 = 4491 }
    $probe = @'
(function(){
 var out={w:innerWidth, overflowX: document.documentElement.scrollWidth>innerWidth+1, page:document.documentElement.scrollHeight, bad:[], small:[], hidden:[], over:[], titles:[], noCart:0, cards:0};
 var cards=Array.from(document.querySelectorAll('#ksHomePage .card-product')).filter(function(c){return c.offsetParent;});
 cards.forEach(function(c){
   var row=c.querySelector('.ks-home-card-actions'); if(!row) return; out.cards++;
   var cr=c.getBoundingClientRect(), pr=c.querySelector('.card-product-wrapper').getBoundingClientRect();
   var t=c.querySelector('.ks-card-title'); if(t){var col=getComputedStyle(t).color; if(col!=='rgb(31, 41, 51)') out.titles.push(col);}
   if(!row.querySelector('.js-ks-cart-link')||getComputedStyle(row.querySelector('.js-ks-cart-link').parentElement).display==='none') out.noCart++;
   Array.from(row.querySelectorAll('.list-product-btn > li')).filter(function(li){return getComputedStyle(li).display!=='none';}).forEach(function(li){
     var a=li.querySelector('.box-icon'), r=a.getBoundingClientRect(), cs=getComputedStyle(li);
     if(r.width<44||r.height<44) out.small.push(Math.round(r.width)+'x'+Math.round(r.height));
     if(cs.opacity!=='1'||cs.visibility!=='visible') out.hidden.push(a.className);
     if(r.left<cr.left-0.5||r.right>cr.right+0.5||r.bottom>cr.bottom+0.5) out.bad.push('outside '+Math.round(r.left)+'/'+Math.round(r.right)+' card '+Math.round(cr.left)+'/'+Math.round(cr.right));
     if(r.top<pr.bottom-0.5&&r.bottom>pr.top&&r.left<pr.right&&r.right>pr.left) out.over.push('on photo');
   });
 });
 var d=document.querySelector('.ks-deal-card'); out.deal=d?Math.round(d.getBoundingClientRect().height):0;
 var first=document.querySelector('#ksHomePage .ks-grid-card .ks-home-card-actions .js-ks-cart-link');
 if(first){first.scrollIntoView({block:'center', inline:'nearest', behavior:'instant'}); var fr=first.getBoundingClientRect(); var hit=document.elementFromPoint(fr.left+fr.width/2, fr.top+fr.height/2); out.hit=!!(hit&&(hit===first||first.contains(hit))); out.hitWhat=hit?(hit.tagName+'.'+String(hit.className).slice(0,40)):'none';}
 var cd=document.querySelector('.ks-deal-card .js-countdown'); out.cd=cd?cd.textContent:''; out.cdText=cd?((cd.parentElement.querySelector('.visually-hidden')||{}).textContent||''):'';
 return JSON.stringify(out);
})()
'@
    $sizes = @(@(320, 700, $true), @(360, 780, $true), @(390, 844, $true), @(430, 932, $true), @(768, 1024, $false), @(820, 1180, $true), @(1024, 1366, $true), @(1280, 900, $false))
    foreach ($s in $sizes) {
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            Open-KsUrl $b $BaseUrl | Out-Null
            Start-Sleep -Seconds 3
            $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
            $w = [int]$m.w
            Check (-not $m.overflowX) "L01 $w no horizontal scroll of the page"
            Check ($m.cards -ge 6 -and $m.noCart -eq 0) "L02 $w $($m.cards) cards with the actions row, cart always shown"
            Check (@($m.over).Count -eq 0 -and @($m.bad).Count -eq 0 -and $m.hit -eq $true) ("L03 $w actions inside the card, never on the photo, cart clickable (" + ((@($m.over) + @($m.bad)) -join '; ') + '; hit ' + $m.hitWhat + ')')
            Check (@($m.small).Count -eq 0 -and @($m.hidden).Count -eq 0) ("L04 $w actions at least 44 px and visible without hover (" + ((@($m.small) + @($m.hidden)) -join '; ') + ')')
            Check (@($m.titles).Count -eq 0) ("L05 $w titles near black (" + (@($m.titles) -join ', ') + ')')
            $dealMax = if ($w -lt 576) { 650 } else { 700 }
            Check ($m.deal -le $dealMax) "L06 $w deal card $($m.deal) px (max $dealMax, before 630-789)"
            $grow = if ($w -lt 768) { 220 } else { 160 }
            Check ($m.page -le $pageBefore[$w] + $grow) ("L07 $w page {0} px (before {1}, max +{2})" -f $m.page, $pageBefore[$w], $grow)
            Check ($m.cdText -match '^Offerta valida fino al \d\d/\d\d/\d{4} \d\d:\d\d$') "L08 $w deadline readable by screen readers"
            if ($w -eq 390 -or $w -eq 1256) {
                Start-Sleep -Milliseconds 1600
                $cd2 = [string](Invoke-KsJs $b "document.querySelector('.ks-deal-card .js-countdown').textContent")
                Check ($m.cd -ne '' -and $cd2 -ne $m.cd) "L09 $w countdown runs"
            }
            if ($EvidenceDirectory) {
                Invoke-KsJs $b "document.querySelector('.ks-home-deals').scrollIntoView();" | Out-Null
                Start-Sleep -Milliseconds 600
                Save-KsScreenshot $b (Join-Path $EvidenceDirectory ("home2c-deal-$w.png")) | Out-Null
                Invoke-KsJs $b "document.querySelector('#ksHomePage .ks-grid-card').closest('section').scrollIntoView();" | Out-Null
                Start-Sleep -Milliseconds 600
                Save-KsScreenshot $b (Join-Path $EvidenceDirectory ("home2c-grid-$w.png")) | Out-Null
            }
            if ($w -eq 1256) {
                Open-KsUrl $b ($BaseUrl + 'articoli.aspx') | Out-Null
                Start-Sleep -Seconds 2
                $c = [string](Invoke-KsJs $b "(function(){var t=document.querySelector('.ks-card-title');return t?getComputedStyle(t).color:'';})()")
                # Dal 04/12/2026 (CATALOG-LIST-UX-2C) anche il catalogo ha il titolo quasi nero.
                Check ($c -eq 'rgb(31, 41, 51)') "L10 catalog title near black like the HOME ($c)"
            }
        } finally { Stop-KsBrowser $b }
    }

    # Aggiunta reale al carrello del LAB dalla prima scheda a griglia: con JS (via asincrona) e senza JS (modulo nativo, clic vero sul pulsante).
    $count = "(function(){var e=document.querySelector('[data-ks-cart-count]');return e?parseInt(e.textContent,10)||0:-1;})()"
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        Open-KsUrl $b $BaseUrl | Out-Null
        Start-Sleep -Seconds 3
        $c0 = [int](Invoke-KsJs $b $count)
        Invoke-KsClick $b '#ksHomePage .ks-grid-card .ks-home-card-actions .js-ks-cart-link' -NoWait
        Start-Sleep -Seconds 4
        $c1 = [int](Invoke-KsJs $b $count)
        $url1 = [string](Invoke-KsJs $b 'location.pathname')
        Check ($c1 -ge $c0 + 1 -and $url1 -eq '/') "L11 add with JS: cart $c0 -> $c1, page stays on HOME"

        $null = Invoke-KsCdp $b 'Emulation.setScriptExecutionDisabled' @{ value = $true }
        Open-KsUrl $b $BaseUrl | Out-Null
        $doc = Invoke-KsCdp $b 'DOM.getDocument' @{ depth = 0 }
        # Un altro prodotto (la seconda scheda): il contatore puo contare le righe, non i pezzi.
        $nodes = Invoke-KsCdp $b 'DOM.querySelectorAll' @{ nodeId = $doc['root']['nodeId']; selector = '#ksHomePage .ks-grid-card .ks-home-card-actions .js-ks-cart-link' }
        $nodeId = $nodes['nodeIds'][1]
        $null = Invoke-KsCdp $b 'DOM.scrollIntoViewIfNeeded' @{ nodeId = $nodeId }
        $box = Invoke-KsCdp $b 'DOM.getBoxModel' @{ nodeId = $nodeId }
        $q = $box['model']['content']; $x = ($q[0] + $q[2]) / 2; $y = ($q[1] + $q[5]) / 2
        foreach ($t in 'mousePressed', 'mouseReleased') { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = $x; y = $y; button = 'left'; clickCount = 1 } }
        Start-Sleep -Seconds 5
        $null = Invoke-KsCdp $b 'Emulation.setScriptExecutionDisabled' @{ value = $false }
        Open-KsUrl $b $BaseUrl | Out-Null
        Start-Sleep -Seconds 2
        $c2 = [int](Invoke-KsJs $b $count)
        Check ($c2 -ge $c1 + 1) "L12 add without JS (native form): cart $c1 -> $c2"
    } finally { Stop-KsBrowser $b }
}

if ($script:failures -gt 0) { throw ('FAILURES=' + $script:failures) }
Write-Output 'ALL PASS'
