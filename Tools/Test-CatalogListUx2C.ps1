[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 320 e 390, tablet 768, desktop 1024 e 1280, viste compatta e lista).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$EvidenceDirectory = ''
)

# CATALOG-LIST-UX-2C - schede prodotto del catalogo come quelle della HOME (04/12/2026).
# Preferiti, vista rapida e confronta escono dal riquadro della foto e stanno in una fila sotto il contenuto della scheda
# (ultima figlia di .card-product-info, fuori da .box-infor-detail), sempre visibili anche senza mouse, tondi da 44 px,
# nessuna azione nascosta per mancanza di spazio; titolo quasi nero. Il carrello resta nella riga della quantita.
# Dal 24/12/2026 (CATALOG-CARD-DENSITY-1A, PO: "A, soglia 3") nella griglia predefinita (tabgrid-1) cuore e confronta stanno sulla
# foto in alto a destra e la vista rapida e nascosta sotto 576 px; le altre viste restano con la fila sotto il contenuto.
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
function Get-Block([string]$text, [string]$start, [string]$end) {
    $a = $text.IndexOf($start); if ($a -lt 0) { return '' }
    if ($end -eq '') { return $text.Substring($a) }
    $b = $text.IndexOf($end, $a + $start.Length); if ($b -lt 0) { return '' }
    return $text.Substring($a, $b - $a)
}

# S01 markup: nessuna azione nel riquadro della foto; la fila sta dopo .box-infor-detail e prima di .card-product-btn,
# solo quando ci sono azioni, con gli stessi indirizzi e gli stessi attributi dati.
function Test-Markup([string]$card) {
    $photo = Get-Block $card '<div class="card-product-wrapper">' '<div class="card-product-info">'
    $row = Get-Block $card '<div class="ks-card-secondary-actions">' '<div class="card-product-btn">'
    return ($photo -ne '' -and $photo -notmatch 'list-product-btn' -and
            $card -match '(?s)</asp:PlaceHolder>\s*</div>\s*<% If RenderQuickActions Then %>\s*<div class="ks-card-secondary-actions">\s*<ul class="list-product-btn" aria-label="Azioni prodotto">.*?</ul>\s*</div>\s*<% End If %>\s*</div>\s*<div class="card-product-btn">' -and
            $row.Contains('<a href="<%= SafeWishlistUrl %>" class="<%= WishlistActionClass %>" aria-label="Aggiungi a wishlist"<%= SafeActionDataAttributes %>>') -and
            $row.Contains('<a href="<%= SafeQuickViewTarget %>"<%= QuickViewToggleAttribute %> class="<%= QuickViewActionClass %>" aria-label="Vista rapida"<%= SafeActionDataAttributes %>>') -and
            $row.Contains('<a href="<%= SafeCompareTarget %>"<%= CompareToggleAttribute %> class="<%= CompareActionClass %>" aria-label="Confronta articolo"<%= SafeActionDataAttributes %>>') -and
            $row -notmatch 'top-0|end-0')
}
# S02 stile: fila statica in riga che va a capo invece di nascondere, sempre visibile, 44 px, 8 px dalla riga della quantita
# nella griglia predefinita, suggerimento sopra il tondo, bordo nei colori forzati, titolo quasi nero in tutto il catalogo.
function Test-Style([string]$css) {
    $m = Get-Block $css '/* KS-A04-CATALOG-LIST-UX-2C' ''
    $s = '#ksCatalogPage #gridLayout article.card-product .ks-card-secondary-actions'
    return ($m -ne '' -and $m -notmatch 'display:\s*none' -and
            $m.Contains("$s .list-product-btn {`n  position: static;`n  display: flex;`n  flex-direction: row;`n  flex-wrap: wrap;") -and
            $m.Contains("$s .list-product-btn > li {`n  opacity: 1;`n  visibility: visible;`n  transform: none;`n  transition: none;") -and
            $m.Contains("$s .box-icon {`n  width: 44px;`n  height: 44px;") -and
            $m.Contains("$s .box-icon:hover {`n  color: #fff;") -and
            $m.Contains("#ksCatalogPage #gridLayout.layout-tabgrid-1 article.card-product .ks-card-secondary-actions {`n  margin-top: -12px;") -and
            $m -match '@container ks-card-actions \(max-width: 147\.98px\) \{\s*#ksCatalogPage #gridLayout article\.card-product \.ks-card-secondary-actions \.list-product-btn \{ gap: 4px; \}' -and
            $m.Contains("$s .hover-tooltip.tooltip-left .tooltip {`n  right: auto;`n  left: 50%;") -and
            $m -match '@media \(forced-colors: active\)' -and
            $m.Contains("#ksCatalogPage .ks-card-title,`n#ksCatalogPage .ks-card-title:visited {`n  color: #1F2933 !important;") -and
            $m.Contains("#ksCatalogPage .ks-card-title:hover,`n#ksCatalogPage .ks-card-title:focus-visible {`n  color: #1F2933 !important;`n  text-decoration: underline;"))
}
# S03 versione nuova del foglio del catalogo.
function Test-Versions([string]$aspx) {
    return ($aspx -match 'css/catalog-ui\.css"\) %>\?v=(20261204-catalog-list-ux-2c|20261224-catalog-filters-layout-1a)"')
}

$card = Read-Repo 'Public\ui\controls\ProductCard.ascx'
$css = Read-Repo 'Public\assets\keepstore\css\catalog-ui.css'
$aspx = Read-Repo 'articoli.aspx'
Check (Test-Markup $card) 'S01 card actions out of the photo, in a row after the details'
Check (Test-Style $css) 'S02 row always visible, 44 px, never hidden, tooltip above, near-black title'
Check (Test-Versions $aspx) 'S03 new catalog stylesheet version'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Markup (Mutate $card '<img class="img-hover"' '<ul class="list-product-btn top-0 end-0"></ul><img class="img-hover"' 'M01')) 'M01 actions back on the photo'
    Detected (Test-Markup (Mutate $card "</asp:PlaceHolder>`n        </div>`n        <% If RenderQuickActions Then %>" "</asp:PlaceHolder>`n        <% If RenderQuickActions Then %>" 'M02')) 'M02 row inside .box-infor-detail (hidden by the compact list view)'
    $mBlock = Get-Block $css '/* KS-A04-CATALOG-LIST-UX-2C' ''
    $mCss = $css.Replace($mBlock, $mBlock.Replace("  opacity: 1;`n  visibility: visible;", "  opacity: 1;`n  visibility: hidden;"))
    Detected (Test-Style $mCss) 'M03 actions hidden without the mouse'
    Detected (Test-Style (Mutate $css "ks-card-secondary-actions .box-icon {`n  width: 44px;`n  height: 44px;" "ks-card-secondary-actions .box-icon {`n  width: 30px;`n  height: 30px;" 'M04')) 'M04 targets smaller than 44 px'
    Detected (Test-Style (Mutate $css "#ksCatalogPage .ks-card-title,`n#ksCatalogPage .ks-card-title:visited {" "#ksCatalogPage article.card-product .ks-card-title,`n#ksCatalogPage .ks-card-title:visited {" 'M05')) 'M05 title rule limited to article (recently viewed JS cards stay blue)'
    Detected (Test-Style ($css + "`n#ksCatalogPage #gridLayout article.card-product .ks-card-secondary-actions li:has(> .js-ks-compare) { display: none; }`n")) 'M06 compare hidden when space is short'
    Detected (Test-Style (Mutate $css "ks-card-secondary-actions .box-icon:hover {`n  color: #fff;" "ks-card-secondary-actions .box-icon:hover {`n  opacity: 1;" 'M08')) 'M08 dark icon on the black hover circle'
    Detected (Test-Versions (Mutate $aspx 'css/catalog-ui.css") %>?v=20261224-catalog-filters-layout-1a"' 'css/catalog-ui.css") %>?v=20261204-catalog-list-ux-2b"' 'M07')) 'M07 stylesheet version unchanged'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $probe = @'
(function(){
 var grid=document.getElementById('gridLayout'), cards=[].slice.call(grid.querySelectorAll('article.card-product'));
 var bad=[], n=0, onPhoto=grid.classList.contains('layout-tabgrid-1'), phone=innerWidth<576;
 cards.forEach(function(c,i){
  var row=c.querySelector('.card-product-info > .ks-card-secondary-actions'), photo=c.querySelector('.card-product-wrapper'), cr=c.getBoundingClientRect(), pr=photo.getBoundingClientRect();
  if(!row){bad.push(i+':norow');return;}
  if(photo.querySelector('.list-product-btn')) bad.push(i+':onphoto');
  var items=[].slice.call(row.querySelectorAll('.list-product-btn > li'));
  var kinds=items.map(function(li){var a=li.firstElementChild;return a.classList.contains('js-ks-wishlist-link')?'w':a.classList.contains('js-ks-quickview')?'q':a.classList.contains('js-ks-compare')?'c':'?';}).join('');
  if(kinds!=='wqc') bad.push(i+':kinds='+kinds);
  items.forEach(function(li){
   var s=getComputedStyle(li), a=li.firstElementChild, r=a.getBoundingClientRect();
   if(onPhoto&&phone&&a.classList.contains('js-ks-quickview')){ if(s.display!=='none') bad.push(i+':quickviewphone'); return; }
   if(s.display==='none'||s.visibility!=='visible'||s.opacity!=='1') bad.push(i+':hidden');
   if(r.width<44||r.height<44) bad.push(i+':small'+Math.round(r.width));
   if(r.left<cr.left-0.5||r.right>cr.right+0.5||r.bottom>cr.bottom+0.5) bad.push(i+':outside');
   if(onPhoto){ if(r.left<pr.left-0.5||r.right>pr.right+0.5||r.top<pr.top-0.5||r.bottom>pr.bottom+0.5) bad.push(i+':offphoto'); }
   else if(r.bottom>pr.top&&r.top<pr.bottom&&r.right>pr.left&&r.left<pr.right) bad.push(i+':overphoto');
   n++;
  });
  var first=c.querySelector('[data-ks-id]'), wl=row.querySelector('.js-ks-wishlist-link');
  if(!first||!wl||first.getAttribute('data-ks-id')!==wl.getAttribute('data-ks-id')) bad.push(i+':dataid');
  var cart=c.querySelector('.box-infor-detail .ks-card-purchase-actions .ks-compact-buy-cta');
  var off=cart&&cart.disabled&&cart.classList.contains('ks-card-buy-unavailable'); /* CATALOG-UNAVAILABLE-BUY-1A: grigio e spento se non disponibile */
  if(!cart||(!off&&cart.getAttribute('form')!=='ksNativeCartForm')||getComputedStyle(cart).backgroundColor!==(off?'rgb(233, 236, 239)':'rgb(216, 0, 39)')) bad.push(i+':cart');
  var t=getComputedStyle(c.querySelector('.ks-card-title')).color; if(t!=='rgb(31, 41, 51)') bad.push(i+':title='+t);
 });
 var c0=cards[0], hit='none';
 if(c0){ var a=c0.querySelector('.ks-card-secondary-actions .js-ks-compare'); a.scrollIntoView({block:'center', inline:'nearest', behavior:'instant'}); var r=a.getBoundingClientRect(); var e=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2); hit=(e&&(e===a||a.contains(e)))?'ok':(e?e.className:'null'); }
 return JSON.stringify({w:innerWidth, view:(grid.className.match(/layout-(tab\w+-\d)/)||[])[1], cards:cards.length, buttons:n, bad:bad.slice(0,8), hit:hit,
  overflowX:document.documentElement.scrollWidth>innerWidth+1, page:document.documentElement.scrollHeight,
  wish:c0?c0.querySelector('.js-ks-wishlist-link').getAttribute('href'):''});
})()
'@
    function Open-Catalog($b, [string]$view) {
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?ordinamento=P_basso') | Out-Null
        Start-Sleep -Seconds 2
        if ($view -ne 'tabgrid-1') {
            $null = Invoke-KsJs $b "(function(){var a=document.querySelector('.ks-view-layout-switch[data-ks-layout=$view]');if(a)a.click();return 1})()"
            Start-Sleep -Milliseconds 800
        }
        return (([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json)
    }
    # Altezza della pagina prima del task (stessa URL, griglia predefinita, LAB del 26/11) e aumento ammesso (+52 px per fila di schede).
    $limits = @{ 320 = @(9247, 640); 390 = @(4791, 320); 1280 = @(3183, 160) }
    $runs = @(@(320, 700, $true, @('tabgrid-1', 'tabgrid-2')), @(390, 844, $true, @('tabgrid-1', 'tablist-2')), @(768, 1024, $true, @('tabgrid-1')),
              @(1024, 900, $false, @('tabgrid-1')), @(1280, 900, $false, @('tabgrid-1', 'tabgrid-2', 'tablist-1', 'tablist-2')))
    foreach ($s in $runs) {
        $w = $s[0]
        foreach ($view in $s[3]) {
            $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
            try {
                $m = Open-Catalog $b $view
                Check ($m.view -eq $view -and $m.cards -ge 12 -and $m.buttons -eq $(if ($view -eq 'tabgrid-1' -and $w -lt 576) { 2 } else { 3 }) * $m.cards -and $m.bad.Count -eq 0) "L01 $w $view three actions >= 44 px, visible without mouse, inside the card, on the photo only in the default grid; cart and title as expected ($($m.buttons) buttons, $($m.bad -join ' '))"
                Check ($m.hit -eq 'ok' -and -not $m.overflowX) "L02 $w $view the compare button receives the click ($($m.hit)), no horizontal scroll"
                if ($view -eq 'tabgrid-1' -and $limits.ContainsKey($w)) {
                    $lim = $limits[$w]
                    Check ($m.page -le $lim[0] + $lim[1]) "L03 $w page height $($m.page) <= $($lim[0]) + $($lim[1])"
                }
                if ($view -eq 'tabgrid-1' -and $w -eq 1280) {
                    # Titolo al passaggio del mouse: resta quasi nero, sottolineato.
                    $pt = ([string](Invoke-KsJs $b "(function(){var t=document.querySelector('#gridLayout article.card-product .ks-card-title');t.scrollIntoView({block:'center',behavior:'instant'});var r=t.getBoundingClientRect();return JSON.stringify({x:r.left+10,y:r.top+8});})()")) | ConvertFrom-Json
                    $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = [double]$pt.x; y = [double]$pt.y }
                    Start-Sleep -Milliseconds 400
                    # La scheda di prova e in secondo piano: una cattura forza il fotogramma che applica lo stato :hover.
                    $null = Invoke-KsCdp $b 'Page.captureScreenshot' @{ format = 'jpeg'; quality = 10; clip = @{ x = 0; y = 0; width = 10; height = 10; scale = 1 } }
                    $h = ([string](Invoke-KsJs $b "(function(){var s=getComputedStyle(document.querySelector('#gridLayout article.card-product .ks-card-title'));return JSON.stringify({c:s.color,d:s.textDecorationLine});})()")) | ConvertFrom-Json
                    Check ($h.c -eq 'rgb(31, 41, 51)' -and $h.d -eq 'underline') "L04 1280 title on hover stays near black and underlined ($($h.c) $($h.d))"
                    # Vista rapida e confronto aperti dai tondi della fila.
                    $null = Invoke-KsJs $b "(function(){document.querySelector('#gridLayout article.card-product .ks-card-secondary-actions .js-ks-quickview').click();return 1})()"
                    Start-Sleep -Milliseconds 1500
                    $q = [string](Invoke-KsJs $b "(function(){var m=document.getElementById('quickView');return m&&m.classList.contains('show')?'open':'closed';})()")
                    Check ($q -eq 'open') "L05 1280 quick view opens from the row ($q)"
                    $null = Invoke-KsJs $b "(function(){var m=document.getElementById('quickView');var x=m&&m.querySelector('[data-bs-dismiss=modal]');if(x)x.click();return 1})()"
                    Start-Sleep -Milliseconds 1000
                    $null = Invoke-KsJs $b "(function(){document.querySelector('#gridLayout article.card-product .ks-card-secondary-actions .js-ks-compare').click();return 1})()"
                    Start-Sleep -Milliseconds 1500
                    $c = [string](Invoke-KsJs $b "(function(){var m=document.getElementById('compare');return m&&m.classList.contains('show')?'open':'closed';})()")
                    Check ($c -eq 'open') "L06 1280 compare panel opens from the row ($c)"
                    Check ($m.wish -match 'wishlist') "L07 1280 wishlist link unchanged ($($m.wish))"
                    # Tondo al passaggio del mouse: fondo nero del tema, icona bianca (prima si chiude il pannello del confronto, che copre la pagina).
                    $null = Invoke-KsJs $b "(function(){var x=document.querySelector('#compare [data-bs-dismiss=offcanvas]');if(x)x.click();return 1})()"
                    Start-Sleep -Milliseconds 1000
                    $pt = ([string](Invoke-KsJs $b "(function(){var a=document.querySelector('#gridLayout article.card-product .ks-card-secondary-actions .js-ks-wishlist-link');a.scrollIntoView({block:'center',behavior:'instant'});var r=a.getBoundingClientRect();return JSON.stringify({x:r.left+r.width/2,y:r.top+r.height/2});})()")) | ConvertFrom-Json
                    $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = [double]$pt.x; y = [double]$pt.y }
                    Start-Sleep -Milliseconds 600
                    $null = Invoke-KsCdp $b 'Page.captureScreenshot' @{ format = 'jpeg'; quality = 10; clip = @{ x = 0; y = 0; width = 10; height = 10; scale = 1 } }
                    Start-Sleep -Milliseconds 400
                    $hv = ([string](Invoke-KsJs $b "(function(){var a=document.querySelector('#gridLayout article.card-product .ks-card-secondary-actions .js-ks-wishlist-link');return JSON.stringify({h:a.matches(':hover'),bg:getComputedStyle(a).backgroundColor,ic:getComputedStyle(a.querySelector('.icon')).color});})()")) | ConvertFrom-Json
                    Check ($hv.h -and $hv.bg -eq 'rgb(0, 0, 0)' -and $hv.ic -eq 'rgb(255, 255, 255)') "L08 1280 hovered action: white icon on black ($($hv.bg) $($hv.ic))"
                }
                if ($EvidenceDirectory -and $view -eq 'tabgrid-1' -and ($w -eq 390 -or $w -eq 1280)) {
                    $null = Invoke-KsJs $b "(function(){var c=document.querySelector('#gridLayout article.card-product');c.scrollIntoView();window.scrollBy(0,-10);return 1})()"
                    Start-Sleep -Milliseconds 500
                    Save-KsScreenshot $b (Join-Path $EvidenceDirectory ("catalog2c-$w.png")) | Out-Null
                }
            } finally { Stop-KsBrowser $b }
        }
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'CATALOG_LIST_UX_2C_PASS'
