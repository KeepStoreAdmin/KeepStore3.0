[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB: quattro viste; tocco emulato (telefono sotto 1000 px) e computer col mouse.
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$Page = 'articoli.aspx?st=11&disponibile=1',
    [int[]]$TouchWidths = @(320, 340, 360, 390, 768, 992, 1366),
    [int[]]$MouseWidths = @(1280, 1440),
    # Fotografia della stable col mouse (rettangoli di pulsanti, campo, carrello, etichetta, riquadro e scheda per vista e
    # larghezza) e confronto: il computer col mouse resta identico.
    [string]$CaptureBaseline = '',
    [string]$BaselineFile = ''
)

# CATALOG-QTY-TOUCH-1A (06/12/2026) e 1B (07/12/2026) - catalogo, "-", "+" e "Seleziona" comodi da toccare.
# 1A copriva solo la griglia tabgrid-1 sotto 1200 px, credendo nascosto il selettore delle viste: invece sotto 1200 le viste
# passano nel pannello "Visualizzazione" (catalog-ui.js setupCatalogDisplayOptions) e sul telefono si scelgono tutte. Prima di
# 1B (LAB, stable b1c6c6d0, tocco emulato): tabgrid-2 18 px a 320 e 23 a 360, tablist-1 23 a 320, altrove 26-27; "Seleziona"
# alta 18; sopra 1200 al tocco 27 px in ogni vista. Ora, sotto 1200 o al tocco (hover:none / pointer:coarse), in ogni vista
# pulsanti 44, campo elastico, casella unica con etichetta alta 44, due righe sotto 304 px di riquadro o una riga sopra;
# tabgrid-2 sotto 152 px senza cornice (riquadro verde: cornice, 2 px ai lati). Il computer col mouse sopra 1200 resta identico (fotografia della stable).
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
    $out = $text.Replace($old, $new)
    if ($out -eq $text) { throw ('MUTATION_NOT_APPLIED=' + $code) }
    return $out
}

$version = '20261207-catalog-qty-touch-1b'

# ---- Controlli di sorgente ----
function Get-TouchBlock([string]$css) {
    $i = $css.IndexOf('/* CATALOG-QTY-TOUCH-1B')
    if ($i -lt 0) { return '' }
    $j = $css.IndexOf('/* /CATALOG-QTY-TOUCH-1B */', $i)
    if ($j -lt 0) { return '' }
    return $css.Substring($i, $j - $i)
}
$views = ':is(.layout-tabgrid-1, .layout-tabgrid-2, .layout-tablist-1, .layout-tablist-2)'
$prefix = '#ksCatalogPage #gridLayout' + $views + ' article.card-product '
$narrow = '#ksCatalogPage #gridLayout.layout-tabgrid-2 article.card-product .box-infor-detail > .ks-card-purchase-actions:not(.ks-cart-qty-present)'
$narrowGreen = '#ksCatalogPage #gridLayout.layout-tabgrid-2 article.card-product .box-infor-detail > .ks-card-purchase-actions.ks-cart-qty-present'
function Test-Source([string]$css, [string]$aspx) {
    $errors = New-Object System.Collections.Generic.List[string]
    if ($css.Contains('/* CATALOG-QTY-TOUCH-1A')) { $errors.Add('S01 blocco 1A ancora presente') }
    $blk = Get-TouchBlock $css
    if (-not $blk) { $errors.Add('S01 blocco 1B assente'); return $errors }
    if (-not $blk.Contains("@media (max-width: 1199.98px), (hover: none), (pointer: coarse) {")) { $errors.Add('S01 condizione: sotto 1200 oppure tocco') }
    $sel = [regex]::Matches($blk, '(?m)^\s*(#[^{]+?)\s*[,{]\s*$') | ForEach-Object { $_.Groups[1].Value.Trim() }
    if (@($sel).Count -lt 12) { $errors.Add('S01 selettori mancanti (' + @($sel).Count + ')') }
    foreach ($s in $sel) { if (-not $s.StartsWith($prefix) -and $s -ne $narrow -and $s -ne $narrowGreen) { $errors.Add('S01 selettore senza le quattro viste: ' + $s) } }
    if ($blk.Contains('ks-catalog-card-actions')) { $errors.Add('S01 tocca il ripiego') }
    foreach ($s in @('grid-template-columns: minmax(0, 1fr) 44px;', 'grid-template-areas: "quantity quantity" "selection buy";',
                     '@container ks-card-purchase-panel (min-width: 304px) {', 'grid-template-columns: minmax(88px, 1fr) minmax(132px, 160px) 44px;',
                     'grid-template-areas: "selection quantity buy";', 'flex: 0 0 44px;', 'width: 44px;', 'touch-action: manipulation;',
                     'flex: 1 1 0;', 'max-width: none;', 'width: 100%;', 'content: none;', 'z-index: 1;', 'outline: 2px solid var(--primary-2, #D80027);',
                     'margin: 0 0 0 -26px;', 'padding: 13px 0 13px 26px;', ':has(input:disabled) label {', 'cursor: not-allowed;',
                     '@container ks-card-purchase-panel (max-width: 151.98px) {', 'padding-inline: 0;', 'border-color: transparent;', 'column-gap: 4px;', 'padding-inline: 2px;')) {
        if (-not $blk.Contains($s)) { $errors.Add('S02 regola senza ' + $s) }
    }
    if ($blk.Contains('108px') -or $blk.Contains('70px')) { $errors.Add('S02 larghezze vecchie') }
    if (-not $aspx.Contains('css/catalog-product-flow.css") %>?v=' + $version + '"')) { $errors.Add('S03 versione del foglio') }
    return $errors
}
$css = Read-Repo 'Public/assets/keepstore/css/catalog-product-flow.css'
$aspx = Read-Repo 'articoli.aspx'
$e = @(Test-Source $css $aspx)
foreach ($x in $e) { Write-Output ('  ' + $x) }
Check ($e.Count -eq 0) 'S01-S03 sorgente'
if ($e.Count -eq 0) {
    $mutants = [ordered]@{
        'M01 campo di nuovo limitato' = { param($c, $a) @((Mutate $c 'max-width: none;' 'max-width: 70px;' 'M01'), $a) }
        'M02 gruppo di nuovo a 108' = { param($c, $a) @((Mutate $c 'width: 100%;' 'width: 108px;' 'M02'), $a) }
        'M03 aree vecchie' = { param($c, $a) @((Mutate $c 'grid-template-areas: "quantity quantity" "selection buy";' 'grid-template-areas: "selection selection" "quantity buy";' 'M03'), $a) }
        'M04 senza il tocco' = { param($c, $a) @((Mutate $c '@media (max-width: 1199.98px), (hover: none), (pointer: coarse) {' '@media (max-width: 1199.98px) {' 'M04'), $a) }
        'M05 senza sotto 1200' = { param($c, $a) @((Mutate $c '@media (max-width: 1199.98px), (hover: none), (pointer: coarse) {' '@media (hover: none), (pointer: coarse) {' 'M05'), $a) }
        'M06 selettore senza :is (perde contro tabgrid-1)' = { param($c, $a) @((Mutate $c $views '' 'M06'), $a) }
        'M07 pulsanti senza larghezza fissa' = { param($c, $a) @((Mutate $c 'flex: 0 0 44px;' 'flex: 0 1 auto;' 'M07'), $a) }
        'M08 cornice di tabgrid-2 ripristinata' = { param($c, $a) @((Mutate $c 'border-color: transparent;' 'border-color: inherit;' 'M08'), $a) }
        'M12 riquadro verde stretto col padding pieno' = { param($c, $a) @((Mutate $c 'padding-inline: 2px;' 'padding-inline: 8px;' 'M12'), $a) }
        'M09 focus della casella tolto' = { param($c, $a) @((Mutate $c 'outline: 2px solid var(--primary-2, #D80027);' 'outline: 0;' 'M09'), $a) }
        'M10 icona di Seleziona di nuovo visibile' = { param($c, $a) @((Mutate $c 'content: none;' 'content: "";' 'M10'), $a) }
        'M11 versione non cambiata' = { param($c, $a) @($c, (Mutate $a ('css/catalog-product-flow.css") %>?v=' + $version) 'css/catalog-product-flow.css") %>?v=20261206-catalog-qty-touch-1a' 'M11')) }
    }
    foreach ($name in $mutants.Keys) {
        $m = & $mutants[$name] $css $aspx
        Check (@(Test-Source $m[0] $m[1]).Count -gt 0) ('mutante respinto: ' + $name)
    }
}

# ---- Prove sul LAB ----
if ($Lab) {
    if ($BaseUrl -ne 'https://www.taikun.it:18843/') { throw ('LAB_ONLY: BaseUrl non consentito ' + $BaseUrl) }
    if (-not $CaptureBaseline -and -not ($BaselineFile -and (Test-Path -LiteralPath $BaselineFile))) { throw 'BASELINE_MISSING' }
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $url = $BaseUrl + $Page
    # Prima scheda (acquistabile o non disponibile): rettangoli, contenimento, sovrapposizioni, "9999" col font effettivo.
    $geoFn = @'
(function(mode,strict){
  function r(e){return e?e.getBoundingClientRect():null}
  function s(x){return x?Math.round(x.left)+','+Math.round(x.top)+','+Math.round(x.width)+'x'+Math.round(x.height):'-'}
  function inter(a,b){var w=Math.min(a.right,b.right)-Math.max(a.left,b.left),h=Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top);return (w>0.5&&h>0.5)}
  function inside(x,o){return x.left>=o.left-0.5&&x.right<=o.right+0.5&&x.top>=o.top-0.5&&x.bottom<=o.bottom+0.5}
  var cv=document.createElement('canvas').getContext('2d');var bad=[];
  var card=[].slice.call(document.querySelectorAll('#gridLayout article.card-product')).filter(function(c){var q=c.querySelector('.ks-card-purchase-actions input.ks-qty');return q&&(mode==='unavail'?q.disabled:!q.disabled)})[0];
  if(!card)return 'nocard|';
  var a=card.querySelector('.ks-card-purchase-actions');var m=a.querySelector('.ks-qty-minus'),p=a.querySelector('.ks-qty-plus'),q=a.querySelector('input.ks-qty');
  var buy=a.querySelector('.ks-compact-buy-cta')||a.querySelector('.js-ks-cart-link')||a.querySelector('.ks-card-buy-unavailable');var lab=a.querySelector('.form-check-input label');var box=a.querySelector('input[type=checkbox]');
  var rm=r(m),rp=r(p),rq=r(q),rb=r(buy),rl=r(lab),rc=r(card),ra=r(a);
  if(strict){[['minus',rm],['plus',rp]].forEach(function(x){if(x[1].width<44||x[1].height<44)bad.push(x[0]+'='+Math.round(x[1].width)+'x'+Math.round(x[1].height))});
    if(rl.height<44)bad.push('etichetta alta '+Math.round(rl.height));
    if(getComputedStyle(lab.parentNode,'::before').content!=='none')bad.push('icona di Seleziona visibile');
    var cs=getComputedStyle(q);cv.font=cs.fontStyle+' '+cs.fontWeight+' '+cs.fontSize+' '+cs.fontFamily;
    var need=cv.measureText('9999').width+parseFloat(cs.paddingLeft)+parseFloat(cs.paddingRight)+parseFloat(cs.borderLeftWidth)+parseFloat(cs.borderRightWidth);
    if(need>rq.width+0.5)bad.push('9999 tagliato '+need.toFixed(1)+'>'+rq.width.toFixed(1));}
  if(rb.width<44||rb.height<44)bad.push('buy='+Math.round(rb.width)+'x'+Math.round(rb.height));
  var parts=[['minus',rm],['qty',rq],['plus',rp],['buy',rb],['label',rl]];
  parts.forEach(function(x){if(!inside(x[1],ra))bad.push(x[0]+' fuori dal riquadro')});
  if(!inside(ra,rc))bad.push('riquadro fuori dalla scheda');
  for(var i=0;i<parts.length;i++)for(var j=i+1;j<parts.length;j++)if(inter(parts[i][1],parts[j][1]))bad.push(parts[i][0]+'/'+parts[j][0]+' sovrapposti');
  if(mode==='unavail'&&getComputedStyle(lab).opacity!=='0.45')bad.push('etichetta non attenuata '+getComputedStyle(lab).opacity);
  return (bad.length?bad.join(' '):'ok')+'|'+[rm,rq,rp,rb,rl,ra,rc].map(s).join(' ')+' chk='+s(r(box));
})
'@ -replace "`r`n", "`n"
    function Geo($b, [string]$mode, [bool]$strict) { return [string](Invoke-KsJs $b ($geoFn.Trim() + "('" + $mode + "'," + $strict.ToString().ToLower() + ")")) }
    $mediaJs = "[matchMedia('(hover:none)').matches,matchMedia('(pointer:coarse)').matches,matchMedia('(hover:hover) and (pointer:fine)').matches].join(',')"
    function Open-Layout($b, [string]$target, [string]$layout) {
        Open-KsUrl $b $target | Out-Null; Start-Sleep -Milliseconds 400
        $null = Invoke-KsJs $b ("sessionStorage.setItem('KeepStore:CatalogLayout','" + $layout + "');1")
        Open-KsUrl $b $target | Out-Null; Start-Sleep -Milliseconds 1100
        return [string](Invoke-KsJs $b "(document.getElementById('gridLayout')||{className:''}).className")
    }
    $layouts = @('tabgrid-1', 'tabgrid-2', 'tablist-1', 'tablist-2')
    $baseline = @{}
    if ($BaselineFile) { foreach ($line in [IO.File]::ReadAllLines($BaselineFile)) { $kv = $line.Split('='); $baseline[$kv[0]] = $kv[1] } }
    $captured = New-Object System.Collections.Generic.List[string]

    # Computer col mouse: deve essere davvero il ramo mouse, e le misure uguali alla stable.
    foreach ($w in $MouseWidths) {
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900
        try {
            foreach ($layout in $layouts) {
                $cls = Open-Layout $b $url $layout
                $media = [string](Invoke-KsJs $b $mediaJs)
                Check ($media -eq 'false,false,true' -and $cls.Contains('layout-' + $layout)) ("L00 $w $layout mouse e vista attiva: " + $media)
                $g = Geo $b 'avail' $false
                $geo = $g.Substring($g.IndexOf('|') + 1) -replace '=', ':'
                $captured.Add("$w|$layout=" + $geo)
                if (-not $CaptureBaseline) {
                    Check ($g.StartsWith('ok|')) ("L01 $w $layout mouse geometria: " + $g)
                    Check ($baseline.ContainsKey("$w|$layout") -and $baseline["$w|$layout"] -eq $geo) ("L05 $w $layout mouse uguale alla stable: " + $geo + ' (stable ' + $(if ($baseline.ContainsKey("$w|$layout")) { $baseline["$w|$layout"] } else { 'n/d' }) + ')')
                }
            }
        } finally { Stop-KsBrowser $b }
    }

    if (-not $CaptureBaseline) {
        # Tocco: ogni vista e larghezza, pulsanti e etichetta da 44, campo che contiene "9999", niente sovrapposizioni.
        foreach ($w in $TouchWidths) {
            $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 -Mobile:($w -lt 1000)
            $null = Invoke-KsCdp $b 'Emulation.setTouchEmulationEnabled' @{ enabled = $true; maxTouchPoints = 5 }
            try {
                foreach ($layout in $layouts) {
                    $cls = Open-Layout $b $url $layout
                    $media = [string](Invoke-KsJs $b $mediaJs)
                    if ($layout -eq 'tabgrid-1') { Check ($media -eq 'true,true,false') ("L00 $w tocco emulato: " + $media) }
                    $g = Geo $b 'avail' $true
                    Check ($g.StartsWith('ok|') -and $cls.Contains('layout-' + $layout)) ("L01 $w $layout tocco: " + $g)
                }
                if ($w -eq 320 -or $w -eq 1366) {
                    foreach ($layout in @('tabgrid-2', 'tablist-1')) {
                        $null = Open-Layout $b ($BaseUrl + 'articoli.aspx?q=cavo%20flat') $layout
                        $g = Geo $b 'unavail' $false
                        $dis = [string](Invoke-KsJs $b "(function(){var q=[].slice.call(document.querySelectorAll('#gridLayout .ks-card-purchase-actions input.ks-qty')).filter(function(q){return q.disabled})[0];if(!q)return 'none';var w=q.parentNode;return String(w.querySelector('.ks-qty-minus').disabled&&w.querySelector('.ks-qty-plus').disabled)})()")
                        Check ($g.StartsWith('ok|') -and $dis -eq 'true') ("L04 $w $layout non disponibile: " + $g + ' spenti=' + $dis)
                    }
                    # L02 "+" e "-"; L03 riquadro verde con "9999" a 16 px grassetto, nella vista stretta tabgrid-2.
                    $null = Open-Layout $b $url 'tabgrid-2'
                    $pm = [string](Invoke-KsJs $b "(function(){var a=document.querySelector('#gridLayout article.card-product .ks-card-purchase-actions');var q=a.querySelector('input.ks-qty');a.querySelector('.ks-qty-plus').click();a.querySelector('.ks-qty-plus').click();var v1=q.value;a.querySelector('.ks-qty-minus').click();return v1+'/'+q.value})()")
                    Check ($pm -eq '3/2') ("L02 $w + e - col tocco: " + $pm)
                    $null = Invoke-KsJs $b "(function(){var c=[].slice.call(document.querySelectorAll('#gridLayout article.card-product input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return !c.disabled})[0];if(!c.checked)c.click();var btn=document.getElementById('MainContent_btnAggiungiSelezionati');btn.form.requestSubmit(btn);return 1})()"
                    Start-Sleep -Milliseconds 1800; Wait-KsLoad $b; Start-Sleep -Milliseconds 800
                    $null = Open-Layout $b $url 'tabgrid-2'
                    $green = [string](Invoke-KsJs $b "(function(){var c=[].slice.call(document.querySelectorAll('#gridLayout article.card-product')).filter(function(c){var q=c.querySelector('.ks-card-purchase-actions input.ks-qty');return q&&!q.disabled})[0];var q=c.querySelector('input.ks-qty');var a=c.querySelector('.ks-card-purchase-actions');return (q.classList.contains('ks-cart-qty-input-present')?'green':'plain')+' '+getComputedStyle(q).fontSize+' '+getComputedStyle(a).borderTopColor})()")
                    $g = Geo $b 'avail' $true
                    Check ($green.StartsWith('green 16px') -and -not $green.EndsWith('rgba(0, 0, 0, 0)') -and $g.StartsWith('ok|')) ("L03 $w riquadro verde in tabgrid-2: " + $green + ' ' + $g)
                }
            } finally { Stop-KsBrowser $b }
        }
    }
    if ($CaptureBaseline) { [IO.File]::WriteAllLines($CaptureBaseline, $captured.ToArray()); Write-Output ('BASELINE_CAPTURED=' + $captured.Count) }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'ALL PASS'
