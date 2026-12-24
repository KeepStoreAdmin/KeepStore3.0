[CmdletBinding()]
param([switch]$Mutants, [switch]$SourceOnly, [switch]$SkipCart, [string]$MutantFilter = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CATALOG-CARD-DENSITY-1A. Scheda prodotto del catalogo piu corta e semplice e "Venduti negli ultimi 12 mesi" solo sopra una
# soglia. Prova sul sito LAB (https, 127.0.0.1, porta 18843, database di prova), da ospite, a 390x844 (telefono) e 1366x900:
# altezza della scheda, prezzi della fila allineati, titolo su 2 righe, cuore e confronta sulla foto e mai sopra il bollino promo,
# vista rapida solo da 576 px, controlli visibili e area di tocco, nessun controllo coperto (anche con l'articolo gia nel carrello),
# venduti da 3 pezzi in su nel catalogo e nella HOME (PO 24/12/2026: "A, soglia 3"), "Aggiungi" e "Aggiungi selezionati" ancora
# funzionanti (carrello di prova dell'ospite nel LAB); geometria anche a 360 e 375 px. Mutazioni (-Mutants) sulla copia LAB,
# ognuna fino al controllo che la prende; file rimessi. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$css = 'Public\assets\keepstore\css\catalog-compact.css'
$sold = 'App_Code\StorefrontSoldUnits.vb'
$files = @($css, 'articoli.aspx', $sold, 'Default.aspx.vb')
$fail = 0; $checks = 0
$limitMobile = 483; $limitDesktop = 537; $limitOneColumn = 589
function Assert-Step([string]$id, [bool]$ok, [string]$text) { $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }
function Read-Repo([string]$rel) { $p = Join-Path $root $rel; if (-not (Test-Path -LiteralPath $p)) { return '' }; return [IO.File]::ReadAllText($p) }

# ---------------- sorgente ----------------
$soldText = Read-Repo $sold; $homeText = Read-Repo 'Default.aspx.vb'; $cssText = Read-Repo $css; $aspxText = Read-Repo 'articoli.aspx'
Assert-Step 'S01' ($soldText -match 'Public Const MinShownUnits As Integer = 3\b') 'una sola soglia dei venduti, 3 pezzi'
Assert-Step 'S02' ($soldText.Contains('If Not IsShown(whole) Then Return String.Empty') -and $homeText.Contains('If Not StorefrontSoldUnits.IsShown(sold) Then Return String.Empty')) 'la soglia vale per le schede del catalogo e per la HOME'
Assert-Step 'S03' ($cssText -match 'CATALOG-CARD-DENSITY-1A' -and $aspxText.Contains('catalog-compact.css") %>?v=20261224-card-density-1a"')) 'regole della scheda compatta e versione nuova del foglio'
if ($SourceOnly) { Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail); if ($fail) { Write-Host 'CATALOG_CARD_DENSITY_FAIL'; exit 1 }; Write-Host 'CATALOG_CARD_DENSITY_PASS'; exit 0 }

# ---------------- sito LAB ----------------
function Read-Bytes([string]$p) { if (Test-Path -LiteralPath $p) { return [IO.File]::ReadAllBytes($p) }; return $null }
$repoBytes = @{}; foreach ($f in $files) { $repoBytes[$f] = Read-Bytes (Join-Path $root $f) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
# Dopo il lucchetto: prima, un altro test potrebbe avere sul sito un file mutato.
$siteBytes = @{}; foreach ($f in $files) { $siteBytes[$f] = Read-Bytes (Join-Path $SitePath $f) }
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$base = 'https://www.taikun.it:18843'
function Write-Site([string]$rel, $bytes) {
    $p = Join-Path $SitePath $rel
    if ($null -eq $bytes) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }; return }
    $now = Read-Bytes $p
    if ($null -eq $now -or [Convert]::ToBase64String($now) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) }
}
function Sync-Site { foreach ($f in $files) { Write-Site $f $repoBytes[$f] } }
function Js($b, [string]$expr) { return [string](Invoke-KsJs $b $expr) }
function Wait-Ready($b) { for ($i = 0; $i -lt 300; $i++) { try { if ((Js $b "document.readyState==='complete'") -eq 'true') { break } } catch { }; Start-Sleep -Milliseconds 200 }; Start-Sleep -Milliseconds 1500 }
function Open-Page($b, [string]$path) { Open-KsUrl $b ($base + $path) 300 | Out-Null; Wait-Ready $b }

# Misura delle prime 12 schede visibili della griglia: altezza, fila, prezzo, righe del titolo, controlli visibili e coperti.
$measureJs = @'
(function(){
 document.documentElement.style.scrollBehavior='auto';
 function vis(e){var r=e.getBoundingClientRect();var s=getComputedStyle(e);return r.width>0&&r.height>0&&s.visibility!=='hidden'&&s.display!=='none'&&parseFloat(s.opacity||'1')>0.05;}
 var cards=[].slice.call(document.querySelectorAll('#gridLayout article.card-product')).filter(vis).slice(0,12);
 var out=cards.map(function(c){
  var r=c.getBoundingClientRect(), y=Math.round(r.top+scrollY); /* prima di scorrere */ var t=c.querySelector('.ks-card-title'); var p=c.querySelector('.new-price');
  var lh=t?parseFloat(getComputedStyle(t).lineHeight)||1:1;
  var ctr=[].slice.call(c.querySelectorAll('a[href],button,input:not([type=hidden]),select')).filter(vis).filter(function(e){return !e.disabled||e.classList.contains('ks-card-buy-unavailable');});
  var small=[],covered=[];
  ctr.forEach(function(e){
   var q=e.getBoundingClientRect(); var tag=(e.getAttribute('aria-label')||e.textContent||e.type||e.tagName).replace(/\s+/g,' ').trim().slice(0,24);
   var w=q.width,h=q.height; if(e.type==='checkbox'){var lab=e.closest('label')||(e.id?document.querySelector('label[for="'+e.id+'"]'):null)||e.parentElement;var lq=lab.getBoundingClientRect();w=Math.max(w,lq.width);h=Math.max(h,lq.height);}
   if(w<24||h<24)small.push(tag+' '+Math.round(w)+'x'+Math.round(h));
   e.scrollIntoView({block:'center'}); q=e.getBoundingClientRect();
   var hit=document.elementFromPoint(q.left+q.width/2,q.top+q.height/2);
   var lab2=e.type==='checkbox'?(e.closest('label')||e.parentElement):null;
   if(!(hit&&(hit===e||e.contains(hit)||(lab2&&(hit===lab2||lab2.contains(hit))))))covered.push(tag+' da '+(hit?(hit.className||hit.tagName).toString().slice(0,40):'nulla'));
  });
  var ph=c.querySelector('.card-product-wrapper').getBoundingClientRect(), bd=c.querySelector('.box-sale-wrap'), out=[];
  var ico=[].slice.call(c.querySelectorAll('.ks-card-secondary-actions .box-icon')).filter(vis);
  ico.forEach(function(e){var q=e.getBoundingClientRect(),n=e.getAttribute('aria-label');
   if(q.left<ph.left-0.5||q.right>ph.right+0.5||q.top<ph.top-0.5||q.bottom>ph.bottom+0.5)out.push(n+' fuori dalla foto');
   if(q.width<44||q.height<44)out.push(n+' '+Math.round(q.width)+'x'+Math.round(q.height));
   if(bd){var z=bd.getBoundingClientRect();if(q.left<z.right&&q.right>z.left&&q.top<z.bottom&&q.bottom>z.top)out.push(n+' sul bollino');}});
  var cart=c.querySelector('.ks-card-buy-cta,.js-ks-cart-link'); var cq=cart&&vis(cart)?cart.getBoundingClientRect():null;
  return {row:location.search+'|'+y,h:Math.round(r.height),top:y,priceTop:p?Math.round(p.getBoundingClientRect().top+scrollY):-1,
   lines:t?Math.round(t.getBoundingClientRect().height/lh*100)/100:0,controls:ctr.length,small:small,out:out,icons:ico.map(function(e){return e.classList.contains('js-ks-compare')?'c':e.classList.contains('js-ks-quickview')?'q':'w'}).join(''),covered:covered,
   cart:cq?Math.round(cq.width)+'x'+Math.round(cq.height):'',heart:!!c.querySelector('a[aria-label="Aggiungi a wishlist"]')&&vis(c.querySelector('a[aria-label="Aggiungi a wishlist"]')),
   select:!!c.querySelector('.ks-card-purchase-actions input[type=checkbox]')&&vis(c.querySelector('.ks-card-purchase-actions input[type=checkbox]')),
   qty:!!c.querySelector('.ks-card-purchase-actions .ks-qty')&&vis(c.querySelector('.ks-card-purchase-actions .ks-qty'))};
 });
 window.scrollTo(0,0);
 return JSON.stringify(out);
})()
'@
$salesJs = "JSON.stringify([].slice.call(document.querySelectorAll('[aria-valuetext*=venduti]')).map(function(e){var m=/([0-9.]+) venduti/.exec(e.getAttribute('aria-valuetext'));return m?parseInt(m[1].replace(/\./g,''),10):-1;}))"
$countJs = "(function(){var e=[].filter.call(document.querySelectorAll('[data-ks-cart-count]'),function(x){return x.offsetParent!==null})[0]||document.querySelector('[data-ks-cart-count]');return e?parseInt(e.textContent.replace(/[^0-9]/g,'')||'0',10):-1})()"

function Measure-Cards($b, [string]$path) { Open-Page $b $path; $r = @(); foreach ($x in (ConvertFrom-Json (Js $b $measureJs))) { $r += $x }; return $r }
function Read-Sales($b, [string]$path) { Open-Page $b $path; $r = @(); foreach ($x in (ConvertFrom-Json (Js $b $salesJs))) { $r += [int]$x }; return $r }
function Join-Few($items) { return ((@($items | Where-Object { $_ }) | Select-Object -First 4) -join ', ') }

# Altezza, fila, titolo, icone e controlli di una larghezza. $limit: misura del 24/12/2026 piu 10 px (prima: 580 al telefono, 634 al computer).
function Test-Geometry($all, [bool]$mobile, [int]$limit, [string]$tag, [int]$min) {
    $maxH = ($all | Measure-Object -Property h -Maximum).Maximum
    Assert-Step ('T1' + $tag) ($all.Count -ge $min -and $maxH -le $limit) ('scheda alta al massimo ' + $limit + ' px: ' + $maxH + ' px su ' + $all.Count + ' schede')
    $misaligned = @($all | Group-Object -Property row | Where-Object { $_.Count -gt 1 -and ((($_.Group | Measure-Object priceTop -Maximum).Maximum - ($_.Group | Measure-Object priceTop -Minimum).Minimum) -gt 1) })
    $maxLines = ($all | Measure-Object -Property lines -Maximum).Maximum
    Assert-Step ('T2' + $tag) ($misaligned.Count -eq 0 -and $maxLines -le 2.05) ('prezzi della fila allineati (' + $misaligned.Count + ' file storte), titolo al massimo 2 righe: ' + $maxLines)
    $icons = if ($mobile) { 'wc' } else { 'wqc' }
    $wrong = @($all | Where-Object { $_.icons -ne $icons }); $out = @($all | ForEach-Object { $_.out } | Where-Object { $_ })
    Assert-Step ('T7' + $tag) ($all.Count -gt 0 -and $wrong.Count -eq 0 -and $out.Count -eq 0) ('sulla foto ' + $icons + ' (cuore, vista rapida solo al computer, confronta), 44 px, liberi dal bollino; schede diverse: ' + $wrong.Count + '; ' + (Join-Few $out))
    $maxCtr = ($all | Measure-Object -Property controls -Maximum).Maximum
    $small = @($all | ForEach-Object { $_.small } | Where-Object { $_ })
    $ctrLimit = if ($mobile) { 9 } else { 10 }
    Assert-Step ('T3' + $tag) ($maxCtr -le $ctrLimit -and $small.Count -eq 0) ('controlli visibili per scheda al massimo ' + $ctrLimit + ': ' + $maxCtr + '; sotto 24x24: ' + (Join-Few $small))
    $covered = @($all | ForEach-Object { $_.covered } | Where-Object { $_ })
    $missing = @($all | Where-Object { -not $_.heart -or -not $_.select -or -not $_.qty -or $_.cart -eq '' })
    $cartSmall = @($all | Where-Object { $_.cart -ne '' -and ([int]($_.cart.Split('x')[0]) -lt 40 -or [int]($_.cart.Split('x')[1]) -lt 40) })
    Assert-Step ('T4' + $tag) ($all.Count -gt 0 -and $covered.Count -eq 0 -and $missing.Count -eq 0 -and $cartSmall.Count -eq 0) ('cuore, Seleziona, quantita e carrello visibili e liberi; coperti: ' + (Join-Few $covered) + '; schede senza uno dei quattro: ' + $missing.Count + '; carrello sotto 40x40: ' + $cartSmall.Count)
}
# Venduti: valori mostrati uguali o sopra 3, almeno uno presente nelle offerte e nella HOME (i dati del LAB li hanno).
function Test-Sales($b) {
    $sales = @(Read-Sales $b '/articoli.aspx?inpromo=1') + @(Read-Sales $b '/articoli.aspx?q=cuffie'); $homeSales = @(Read-Sales $b '/')
    $low = @(($sales + $homeSales) | Where-Object { $_ -lt 3 })
    Assert-Step 'T5' ($low.Count -eq 0 -and ($sales.Count + $homeSales.Count) -ge 1) ('venduti mostrati solo da 3 pezzi: sotto 3 ' + $low.Count + '; catalogo ' + ($sales -join ',') + '; HOME ' + ($homeSales -join ','))
}
function Test-Cart($b) {
    Open-Page $b '/articoli.aspx?q=mouse'
    $c0 = [int](Js $b $countJs)
    $null = Invoke-KsJs $b "(function(){var x=[].filter.call(document.querySelectorAll('#gridLayout .ks-card-buy-cta.js-ks-cart-link:not(.ks-card-buy-unavailable)'),function(e){return e.offsetParent!==null})[0];if(x){x.scrollIntoView({block:'center'});x.click()};return 1})()"
    Start-Sleep -Seconds 4; Wait-Ready $b
    $inCart = @(Measure-Cards $b '/articoli.aspx?q=mouse')
    $c1 = [int](Js $b $countJs)
    $present = [int](Js $b "document.querySelectorAll('#gridLayout .ks-cart-qty-present,#gridLayout .ks-cart-qty-input-present').length")
    $covered = @($inCart | ForEach-Object { $_.covered } | Where-Object { $_ }); $out = @($inCart | ForEach-Object { $_.out } | Where-Object { $_ })
    Assert-Step 'T8' ($present -ge 1 -and $covered.Count -eq 0 -and $out.Count -eq 0) ('scheda con l articolo gia nel carrello (' + $present + '): niente di coperto o fuori posto ' + (Join-Few ($covered + $out)))
    $null = Invoke-KsJs $b "(function(){var c=[].filter.call(document.querySelectorAll('#gridLayout .ks-card-purchase-actions input[type=checkbox]'),function(e){return e.offsetParent!==null&&!e.disabled});if(c.length>1){c[c.length-1].click();}return c.length})()"
    Start-Sleep -Milliseconds 800
    $null = Invoke-KsJs $b "(function(){var x=document.querySelector('[id`$=btnAggiungiSelezionati]');if(x){x.scrollIntoView({block:'center'});x.click()};return 1})()"
    Start-Sleep -Seconds 5; Wait-Ready $b
    Open-Page $b '/articoli.aspx?q=mouse'
    $c2 = [int](Js $b $countJs)
    Assert-Step 'T6' ($c1 -gt $c0 -and $c2 -gt $c1) ('Aggiungi e Aggiungi selezionati portano nel carrello: ' + $c0 + ' -> ' + $c1 + ' -> ' + $c2)
}
function Use-Browser([int]$w, [int]$h, [bool]$mobile, [string]$tag, [scriptblock]$body) {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height $h -Mobile:$mobile
    try { & $body $b } catch { Assert-Step ('X' + $tag) $false ('errore dello scenario: ' + $_.Exception.Message) } finally { Stop-KsBrowser $b }
}
function Invoke-Scenario([string]$Only = '') {
    Use-Browser 390 844 $true 'm' {
        param($b)
        if ($Only -eq 'T5') { Test-Sales $b; return }
        $all = @(Measure-Cards $b '/articoli.aspx?q=cuffie')
        if (-not $Only) { $all += @(Measure-Cards $b '/articoli.aspx?q=mouse') }
        Test-Geometry $all $true $limitMobile 'm' 8
        if ($Only) { return }
        Test-Sales $b
        if (-not $SkipCart) { Test-Cart $b }
    }
    if ($Only) { return }
    Use-Browser 1366 900 $false 'd' { param($b); Test-Geometry (@(Measure-Cards $b '/articoli.aspx?q=cuffie') + @(Measure-Cards $b '/articoli.aspx?q=mouse')) $false $limitDesktop 'd' 12 }
    foreach ($w in 360, 375) { Use-Browser $w 740 $true ([string]$w) { param($b); Test-Geometry @(Measure-Cards $b '/articoli.aspx?q=cuffie') $true $(if ($w -lt 375) { $limitOneColumn } else { $limitMobile }) ('m' + $w) 8 } }
}

# Mutazioni sul meccanismo: soglia, blocco intero, titolo, icone sulla foto, confronta nascosto.
$mutantTable = [ordered]@{
    'MU1' = @{ File = $sold; Old = 'Public Const MinShownUnits As Integer = 3'; New = 'Public Const MinShownUnits As Integer = 1'; Expect = 'T5' }
    'MU2' = @{ File = $css; Old = '/* CATALOG-CARD-DENSITY-1A'; New = '@media (min-width:99999px){ /* CATALOG-CARD-DENSITY-1A-OFF'; Close = '/* /CATALOG-CARD-DENSITY-1A */'; Expect = 'T1m' }
    'MU3' = @{ File = $css; Old = "-webkit-line-clamp: 2 !important; /* ks-density-title */`r`n  min-height: 2lh !important;`r`n  max-height: 2lh !important;"; New = '-webkit-line-clamp: 3 !important; min-height: 3lh !important; max-height: 3lh !important;'; Expect = 'T2m' }
    'MU4' = @{ File = $css; Old = 'position: absolute !important; /* ks-density-actions */'; New = 'position: static !important;'; Expect = 'T7m' }
    'MU5' = @{ File = $css; Old = '> li:has(> .js-ks-quickview) {'; New = '> li:has(> .js-ks-compare) {'; Expect = 'T7m' }
}

try {
    Sync-Site
    Write-Host 'NOTE prima richiesta al LAB (compilazione)'
    Invoke-Scenario
    if ($Mutants) {
        foreach ($k in $mutantTable.Keys) {
            if ($MutantFilter -and $k -notlike $MutantFilter) { continue }
            $mu = $mutantTable[$k]
            $text = $utf8.GetString($repoBytes[$mu.File])
            $count = ([regex]::Matches($text, [regex]::Escape($mu.Old))).Count
            if ($count -ne 1) { Assert-Step $k $false ('mutazione non applicabile (' + $count + ')'); continue }
            $new = $text.Replace($mu.Old, $mu.New)
            if ($mu.ContainsKey('Close')) { $new = $new.Replace($mu.Close, '} ' + $mu.Close) }
            Sync-Site
            $bom = ($repoBytes[$mu.File].Length -ge 3 -and $repoBytes[$mu.File][0] -eq 0xEF)
            $bytes = if ($bom) { [byte[]](@(0xEF, 0xBB, 0xBF) + $utf8.GetBytes($new.TrimStart([char]0xFEFF))) } else { $utf8.GetBytes($new) }
            Write-Site $mu.File $bytes
            $saveFail = $script:fail; $saveChecks = $script:checks
            $out = & { Invoke-Scenario -Only $mu.Expect } 6>&1 | Out-String
            $killed = $out -match ('FAIL ' + [regex]::Escape($mu.Expect) + ' ')
            $script:fail = $saveFail; $script:checks = $saveChecks
            Assert-Step $k $killed ('mutazione presa da ' + $mu.Expect)
        }
    }
} catch { Write-Host ('ERRORE ' + $_.Exception.Message + ' ' + $_.ScriptStackTrace); $fail++ } finally {
    foreach ($f in $files) { Write-Site $f $siteBytes[$f] }
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'CATALOG_CARD_DENSITY_FAIL'; exit 1 }
Write-Host 'CATALOG_CARD_DENSITY_PASS'
