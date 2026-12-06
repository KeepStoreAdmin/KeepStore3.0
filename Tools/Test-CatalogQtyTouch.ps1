[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (quattro viste, sei larghezze, emulazione del telefono sotto 1000 px).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$Page = 'articoli.aspx?st=11&disponibile=1',
    [int[]]$Widths = @(320, 340, 360, 375, 390, 414, 576, 720, 768, 992, 1280),
    # Fotografia della stable (altezza del riquadro e della scheda per vista, larghezza e scheda) e confronto: stesse altezze.
    [string]$CaptureBaseline = '',
    [string]$BaselineFile = ''
)

# CATALOG-QTY-TOUCH-1A - catalogo, pulsanti "-" e "+" della quantita comodi da toccare (06/12/2026).
# Prima (LAB, stable 5ab03d88): in tutte le viste e a ogni larghezza i pulsanti erano 23-27 x 46 px (gruppo quantita fisso a
# 108 px). Sotto 1200 px il selettore delle viste e nascosto (catalog-ui.css): telefoni e tablet vedono solo la griglia
# tabgrid-1. Li ora pulsanti 44 px, campo elastico, due righe "quantita" / "Seleziona + carrello" (stessa altezza di prima) o una
# riga con gruppo 132-160 px; le altre viste e il computer sopra 1200 restano identici (confronto con la fotografia della stable).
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

$version = '20261206-catalog-qty-touch-1a'

# ---- Controlli di sorgente ----
function Get-TouchBlock([string]$css) {
    $i = $css.IndexOf('/* CATALOG-QTY-TOUCH-1A')
    if ($i -lt 0) { return '' }
    $j = $css.IndexOf('/* /CATALOG-QTY-TOUCH-1A */', $i)
    if ($j -lt 0) { return '' }
    return $css.Substring($i, $j - $i)
}
function Test-Source([string]$css, [string]$aspx) {
    $errors = New-Object System.Collections.Generic.List[string]
    $blk = Get-TouchBlock $css
    if (-not $blk) { $errors.Add('S01 blocco assente'); return $errors }
    if (-not $blk.Contains("@media (max-width: 1199.98px) {")) { $errors.Add('S01 non limitato sotto 1200') }
    $p = '#ksCatalogPage #gridLayout.layout-tabgrid-1 article.card-product'
    $sel = [regex]::Matches($blk, '(?m)^\s*(#[^{]+?)\s*[,{]\s*$') | ForEach-Object { $_.Groups[1].Value.Trim() }
    if (@($sel).Count -lt 5) { $errors.Add('S01 selettori mancanti') }
    foreach ($s in $sel) { if (-not $s.StartsWith($p + ' ')) { $errors.Add('S01 selettore fuori da tabgrid-1/article: ' + $s) } }
    if ($blk.Contains('ks-catalog-card-actions')) { $errors.Add('S01 tocca il ripiego') }
    foreach ($s in @('grid-template-columns: minmax(0, 1fr) 44px;', 'grid-template-areas: "quantity quantity" "selection buy";',
                     '@container ks-card-purchase-panel (min-width: 304px) {', 'grid-template-columns: minmax(88px, 1fr) minmax(132px, 160px) 44px;',
                     'grid-template-areas: "selection quantity buy";', 'flex: 0 0 44px;', 'width: 44px;', 'touch-action: manipulation;',
                     'flex: 1 1 0;', 'max-width: none;')) {
        if (-not $blk.Contains($s)) { $errors.Add('S02 regola senza ' + $s) }
    }
    if (-not $blk.Contains($p + ' .ks-card-purchase-actions > .ks-qty-wrap {') -or -not $blk.Contains('  width: 100%;')) { $errors.Add('S02 gruppo non a tutta larghezza') }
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
        'M02 gruppo di nuovo a 108' = { param($c, $a) @((Mutate $c "  width: 100%;" "  width: 108px;" 'M02'), $a) }
        'M03 aree vecchie' = { param($c, $a) @((Mutate $c 'grid-template-areas: "quantity quantity" "selection buy";' 'grid-template-areas: "selection selection" "quantity buy";' 'M03'), $a) }
        'M04 anche sopra 1200' = { param($c, $a) @((Mutate $c '@media (max-width: 1199.98px) {' '@media all {' 'M04'), $a) }
        'M05 tutte le viste' = { param($c, $a) @((Mutate $c '#ksCatalogPage #gridLayout.layout-tabgrid-1 article.card-product .ks-card-purchase-actions > .ks-qty-wrap {' '#ksCatalogPage #gridLayout article.card-product .ks-card-purchase-actions > .ks-qty-wrap {' 'M05'), $a) }
        'M06 pulsanti senza larghezza fissa' = { param($c, $a) @((Mutate $c 'flex: 0 0 44px;' 'flex: 0 1 auto;' 'M06'), $a) }
        'M07 versione non cambiata' = { param($c, $a) @($c, (Mutate $a ('css/catalog-product-flow.css") %>?v=' + $version) 'css/catalog-product-flow.css") %>?v=20261119-compact-1a' 'M07')) }
    }
    foreach ($name in $mutants.Keys) {
        $m = & $mutants[$name] $css $aspx
        Check (@(Test-Source $m[0] $m[1]).Count -gt 0) ('mutante respinto: ' + $name)
    }
}

# ---- Prove sul LAB ----
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $url = $BaseUrl + $Page
    # Geometria di tre schede: pulsanti >= 44x44, campo >= 40 e "9999" misurato col font effettivo, carrello 44x44, ogni parte
    # dentro il riquadro e il riquadro dentro la scheda, nessuna sovrapposizione. Restituisce "ok|altezze" oppure gli errori.
    $geoFn = @'
(function(mode,strict){
  function r(e){return e?e.getBoundingClientRect():null}
  function inter(a,b){var w=Math.min(a.right,b.right)-Math.max(a.left,b.left),h=Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top);return (w>0.5&&h>0.5)}
  function inside(x,o){return x.left>=o.left-0.5&&x.right<=o.right+0.5&&x.top>=o.top-0.5&&x.bottom<=o.bottom+0.5}
  var cv=document.createElement('canvas').getContext('2d');
  var bad=[],hs=[];var cards=[].slice.call(document.querySelectorAll('#gridLayout article.card-product')).filter(function(c){var q=c.querySelector('.ks-card-purchase-actions input.ks-qty');return q&&(mode==='unavail'?q.disabled:!q.disabled)}).slice(0,3);
  if(cards.length<(mode==='unavail'?1:3))return 'cards='+cards.length;
  cards.forEach(function(card,i){
    var a=card.querySelector('.ks-card-purchase-actions');var m=a.querySelector('.ks-qty-minus'),p=a.querySelector('.ks-qty-plus'),q=a.querySelector('input.ks-qty');
    var buy=a.querySelector('.ks-compact-buy-cta')||a.querySelector('.js-ks-cart-link')||a.querySelector('.ks-card-buy-unavailable');var lab=a.querySelector('.form-check-input label')||a.querySelector('.form-check-input');
    var rm=r(m),rp=r(p),rq=r(q),rb=r(buy),rl=r(lab),rc=r(card),ra=r(a);
    if(strict){[['minus',rm],['plus',rp]].forEach(function(x){if(x[1].width<44||x[1].height<44)bad.push(i+':'+x[0]+'='+Math.round(x[1].width)+'x'+Math.round(x[1].height))});
    if(rq.width<40)bad.push(i+':qty='+Math.round(rq.width));}
    if(rb.width<44||rb.height<44)bad.push(i+':buy='+Math.round(rb.width)+'x'+Math.round(rb.height));
    var parts=[['minus',rm],['qty',rq],['plus',rp],['buy',rb],['label',rl]];
    parts.forEach(function(x){if(!inside(x[1],ra))bad.push(i+':'+x[0]+' fuori dal riquadro')});
    if(!inside(ra,rc))bad.push(i+':riquadro fuori dalla scheda');
    for(var s=0;s<parts.length;s++)for(var t=s+1;t<parts.length;t++)if(inter(parts[s][1],parts[t][1]))bad.push(i+':'+parts[s][0]+'/'+parts[t][0]+' sovrapposti');
    var cs=getComputedStyle(q);cv.font=cs.fontStyle+' '+cs.fontWeight+' '+cs.fontSize+' '+cs.fontFamily;
    var need=cv.measureText('9999').width+parseFloat(cs.paddingLeft)+parseFloat(cs.paddingRight)+parseFloat(cs.borderLeftWidth)+parseFloat(cs.borderRightWidth);
    if(need>rq.width+0.5)bad.push(i+':9999 tagliato '+need.toFixed(1)+'>'+rq.width.toFixed(1));
    hs.push(Math.round(ra.height)+'/'+Math.round(rc.height));
  });
  return (bad.length?bad.join(' '):'ok')+'|'+hs.join(',');
})
'@ -replace "`r`n", "`n"
    function Geo($b, [string]$mode, [bool]$strict) { return [string](Invoke-KsJs $b ($geoFn.Trim() + "('" + $mode + "'," + $strict.ToString().ToLower() + ")")) }
    $baseline = @{}
    if ($BaselineFile) { foreach ($line in [IO.File]::ReadAllLines($BaselineFile)) { $kv = $line.Split('='); $baseline[$kv[0]] = $kv[1] } }
    $captured = New-Object System.Collections.Generic.List[string]
    function Compare-Heights([string]$key, [string]$result) {
        $p = $result.LastIndexOf('|')
        if ($p -lt 0) { return }
        $h = $result.Substring($p + 1)
        $captured.Add($key + '=' + $h)
        if ($BaselineFile) { Check ($baseline.ContainsKey($key) -and $baseline[$key] -eq $h) ("L05 $key altezze uguali alla stable: " + $h + ' (stable ' + $(if ($baseline.ContainsKey($key)) { $baseline[$key] } else { 'n/d' }) + ')') }
    }
    foreach ($w in $Widths) {
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 -Mobile:($w -lt 1000)
        try {
            foreach ($layout in @('tabgrid-1', 'tabgrid-2', 'tablist-1', 'tablist-2')) {
                Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 500
                $null = Invoke-KsJs $b ("sessionStorage.setItem('KeepStore:CatalogLayout','" + $layout + "');1")
                Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 1200
                $strict = ($layout -eq 'tabgrid-1' -and $w -lt 1200)
                $g = Geo $b 'avail' $strict
                if (-not $CaptureBaseline) { Check ($g.StartsWith('ok|')) ("L01 $w $layout " + $(if ($strict) { 'pulsanti 44 e ' } else { '' }) + "geometria: " + $g) }
                Compare-Heights ("$w|$layout") $g
            }
            if ($CaptureBaseline) { continue }
            $null = Invoke-KsJs $b "sessionStorage.setItem('KeepStore:CatalogLayout','tabgrid-1');1"
            # L04: schede non disponibili (pulsanti spenti), stessa geometria.
            Open-KsUrl $b ($BaseUrl + 'articoli.aspx?q=cavo%20flat') | Out-Null; Start-Sleep -Milliseconds 1200
            $g = Geo $b 'unavail' ($w -lt 1200)
            $dis = [string](Invoke-KsJs $b "(function(){var q=[].slice.call(document.querySelectorAll('#gridLayout .ks-card-purchase-actions input.ks-qty')).filter(function(q){return q.disabled})[0];if(!q)return 'none';var w=q.parentNode;return String(w.querySelector('.ks-qty-minus').disabled&&w.querySelector('.ks-qty-plus').disabled)})()")
            Check ($g.StartsWith('ok|') -and $dis -eq 'true') ("L04 $w non disponibile: " + $g + ' spenti=' + $dis)
            if ($w -eq 320 -or $w -eq 375 -or $w -eq 390 -or $w -eq 1280) {
                # L02: "+" e "-" col clic; L03: riquadro verde sulla stessa scheda misurata (prima scheda acquistabile).
                Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 1200
                $pm = [string](Invoke-KsJs $b "(function(){var a=document.querySelector('#gridLayout article.card-product .ks-card-purchase-actions');var q=a.querySelector('input.ks-qty');a.querySelector('.ks-qty-plus').click();a.querySelector('.ks-qty-plus').click();var v1=q.value;a.querySelector('.ks-qty-minus').click();return v1+'/'+q.value})()")
                Check ($pm -eq '3/2') ("L02 $w + e - col clic: " + $pm)
                $null = Invoke-KsJs $b "(function(){var c=[].slice.call(document.querySelectorAll('#gridLayout article.card-product input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return !c.disabled})[0];if(!c.checked)c.click();document.getElementById('MainContent_btnAggiungiSelezionati').click();return 1})()"
                Start-Sleep -Milliseconds 1500; Wait-KsLoad $b; Start-Sleep -Milliseconds 800
                $green = [string](Invoke-KsJs $b "(function(){var c=[].slice.call(document.querySelectorAll('#gridLayout article.card-product')).filter(function(c){var q=c.querySelector('.ks-card-purchase-actions input.ks-qty');return q&&!q.disabled})[0];var q=c.querySelector('input.ks-qty');return (q.classList.contains('ks-cart-qty-input-present')?'green':'plain')+' '+getComputedStyle(q).color})()")
                $g = Geo $b 'avail' ($w -lt 1200)
                Check ($green -eq 'green rgb(19, 140, 64)' -and $g.StartsWith('ok|')) ("L03 $w riquadro verde sulla prima scheda: " + $green + ' ' + $g)
            }
        } finally { Stop-KsBrowser $b }
    }
    if ($CaptureBaseline) { [IO.File]::WriteAllLines($CaptureBaseline, $captured.ToArray()); Write-Output ('BASELINE_CAPTURED=' + $captured.Count) }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'ALL PASS'
