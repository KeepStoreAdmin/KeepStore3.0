[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 320 e 390, tablet 768, schermo touch 1024, desktop 1280).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [int]$ProductId = 17189,
    [string]$EvidenceDirectory = ''
)

# PDP-UX-2A - scheda prodotto: schede "Simili", "Correlati" e "Visti di recente" come quelle della HOME (04/12/2026).
# Carrello, preferiti, vista rapida e confronta escono dalla foto e stanno in una fila sotto il contenuto (come HOME),
# sempre visibili anche senza mouse e sui touch, 44 px, carrello nel colore d'accento; niente "Acquista" intero e
# "Vedi prodotto"; titolo quasi nero; il prodotto aperto non compare fra i suoi "Visti di recente"; la striscia dei
# marchi compare solo con almeno 7 marchi (prima un solo marchio mostrava "LIFE LIFE").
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

# S01 markup delle tre schede: nessuna azione sulla foto; una fila dopo il contenuto con carrello, preferiti, vista rapida,
# confronta (in quest'ordine, stessi attributi); niente pulsante intero "Acquista", niente "Vedi prodotto", niente classi che nascondono.
function Test-Card([string]$tpl) {
    if ($tpl -eq '') { return $false }
    $photo = Get-Block $tpl '<div class="card-product-wrapper">' '<div class="card-product-info">'
    $row = Get-Block $tpl '<div class="ks-card-secondary-actions">' '</ItemTemplate>'
    return ($photo -ne '' -and $photo -notmatch 'list-product-btn' -and
            $tpl -match '(?s)<%# Eval\("AvailabilityHtml"\) %>\s*</div>\s*<div class="ks-card-secondary-actions">\s*<ul class="list-product-btn" aria-label="Azioni prodotto">' -and
            $row -match '(?s)<li class="ks-pdp-cart-action">\s*<button type="submit" <%# Eval\("QuickNativeCartAttributes"\) %> class="box-icon add-to-cart btn-icon-action hover-tooltip js-ks-cart-link".*?js-ks-wishlist-link.*?js-ks-quickview" <%# Eval\("QuickViewAttrs"\) %>.*?js-ks-compare" <%# Eval\("CompareAttrs"\) %>.*?</ul>\s*</div>\s*</div>' -and
            $tpl -notmatch 'ks-mobile-card-buy-cta|PrimaryNativeCartAttributes|Vedi prodotto|card-product-btn|d-none d-sm-block|tooltip-left')
}
function Get-Template([string]$aspx, [string]$id) {
    return (Get-Block $aspx ('<asp:Repeater ID="' + $id + '"') '</asp:Repeater>')
}
function Test-Markup([string]$aspx) {
    return ((Test-Card (Get-Template $aspx 'rptSimilar')) -and (Test-Card (Get-Template $aspx 'rptRelated')) -and (Test-Card (Get-Template $aspx 'rptRecentlyViewed')))
}
# S02 stile: fila statica, visibile senza mouse da 1200 px, 44 px, carrello d'accento con hover d'accento (batte il nero del tema),
# icone bianche al passaggio, quante azioni come HOME (200/148 px), titolo quasi nero; nessuna regola che nasconde il carrello.
function Test-Style([string]$css) {
    $m = Get-Block $css '/* KS-A04-PDP-UX-2A' ''
    $s = '.ks-product-list-section .ks-card-secondary-actions'
    return ($m -ne '' -and
            $m.Contains("$s .list-product-btn {`n  position: static;`n  display: flex;`n  flex-direction: row;`n  flex-wrap: nowrap;") -and
            $m.Contains("$s .list-product-btn > li {`n  opacity: 1;`n  visibility: visible;`n  transform: none;`n  transition: none;") -and
            $m.Contains("$s .box-icon {`n  width: 44px;`n  height: 44px;") -and
            $m.Contains("$s .box-icon:hover {`n  color: #fff;") -and
            $m.Contains("$s .ks-pdp-cart-action .box-icon {`n  border-color: var(--primary-2, #D80027);`n  background-color: var(--primary-2, #D80027);") -and
            $m.Contains("$s .ks-pdp-cart-action .box-icon:hover {`n  border-color: var(--primary-hover, #B8001F);`n  background-color: var(--primary-hover, #B8001F) !important;") -and
            $m -match "@container ks-pdp-actions \(max-width: 199\.98px\) \{\s*\.ks-product-list-section \.ks-card-secondary-actions \.list-product-btn > li:has\(> \.js-ks-compare\) \{ display: none; \}" -and
            $m -match "@container ks-pdp-actions \(max-width: 147\.98px\) \{\s*\.ks-product-list-section \.ks-card-secondary-actions \.list-product-btn > li:has\(> \.js-ks-quickview\) \{ display: none; \}" -and
            $m -match '@media \(forced-colors: active\)' -and
            $m.Contains(".ks-product-list-section .ks-card-title,`n.ks-product-list-section .ks-card-title:visited {`n  color: #1F2933 !important;") -and
            $m.Contains(".ks-product-list-section .ks-card-title:hover,`n.ks-product-list-section .ks-card-title:focus-visible {`n  color: #1F2933 !important;`n  text-decoration: underline;") -and
            $css -notmatch 'ks-pdp-cart-action \{\s*display: none' -and
            $css -notmatch 'ks-mobile-card-buy-cta|\.ks-product-list-section \.card-product-btn')
}
# S03 server: il prodotto aperto si toglie dai recenti prima della query; nessun ripiego sul prodotto aperto; striscia dei marchi solo da 7.
function Test-Server([string]$vb) {
    $rec = Get-Block $vb 'Private Function LoadRecentlyViewedProducts(' 'End Function'
    $brand = Get-Block $vb 'Private Sub BindBrandCarousel(' 'End Sub'
    return ($rec -match '(?s)GetMergedRecentlyViewedIds\(100\)\s*orderedIds\.RemoveAll\(Function\(recentId\) recentId = _id\)' -and
            $rec -notmatch 'Insert\(0, _id\)|BuildCurrentRelatedItem' -and
            $vb.Contains('Private Const BrandStripMinimumBrands As Integer = 7') -and
            $brand.Contains('If items Is Nothing OrElse items.Count < BrandStripMinimumBrands Then'))
}
# S04 segnale "nel carrello" prima della fila; versioni nuove.
function Test-Script([string]$js, [string]$master, [string]$aspx) {
    return ($js.Contains("target.querySelector('.ks-home-card-actions,.ks-card-buy-cta,.ks-mobile-card-buy-cta,.ks-home-buy-cta,.ks-qty,input[type=`"checkbox`"],.ks-card-secondary-actions')") -and
            $master -match 'keepstore-cart-state\.js"\) %>\?v=(?:20261204-pdp-ux-2a|20261205-pdp-minicart-1a)"' -and
            $aspx -match 'css/product-ui\.css"\) %>\?v=20261204-pdp-ux-2[abc]"')
}

$aspx = Read-Repo 'articolo.aspx'
$vb = Read-Repo 'articolo.aspx.vb'
$css = Read-Repo 'Public\assets\keepstore\css\product-ui.css'
$js = Read-Repo 'Public\assets\keepstore\js\keepstore-cart-state.js'
$master = Read-Repo 'Page.master'
Check (Test-Markup $aspx) 'S01 similar, related and recent cards: actions in a row under the content, no full-width buy, no "Vedi prodotto"'
Check (Test-Style $css) 'S02 row always visible, 44 px, accent cart, HOME rule for narrow cards, near-black title, no hidden cart'
Check (Test-Server $vb) 'S03 open product removed from its recently viewed; brand strip only from 7 brands'
Check (Test-Script $js $master $aspx) 'S04 cart signal before the row; new versions'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    $sim = Get-Template $aspx 'rptSimilar'
    Detected (Test-Markup ($aspx.Replace($sim, (Mutate $sim '<%# Eval("PromotionBadgeHtml") %>' '<ul class="list-product-btn"></ul><%# Eval("PromotionBadgeHtml") %>' 'M01')))) 'M01 actions back on the photo'
    $rel = Get-Template $aspx 'rptRelated'
    Detected (Test-Markup ($aspx.Replace($rel, (Mutate $rel '</ul>' '</ul><a class="tf-btn btn-line w-100" href="#">Vedi prodotto</a>' 'M02')))) 'M02 "Vedi prodotto" back'
    Detected (Test-Style ($css + "`n@media (max-width: 767.98px) {`n  .ks-product-list-section .ks-pdp-cart-action {`n    display: none !important;`n  }`n}`n")) 'M03 cart hidden on phones again'
    $mb = Get-Block $css '/* KS-A04-PDP-UX-2A' ''
    Detected (Test-Style ($css.Replace($mb, $mb.Replace("  opacity: 1;`n  visibility: visible;", "  opacity: 1;`n  visibility: hidden;")))) 'M04 actions hidden without the mouse'
    Detected (Test-Style (Mutate $css "ks-card-secondary-actions .box-icon {`n  width: 44px;`n  height: 44px;" "ks-card-secondary-actions .box-icon {`n  width: 30px;`n  height: 30px;" 'M05')) 'M05 targets smaller than 44 px'
    Detected (Test-Style (Mutate $css "background-color: var(--primary-hover, #B8001F) !important;" "background-color: var(--primary-hover, #B8001F);" 'M06')) 'M06 cart hover loses against the black theme hover'
    Detected (Test-Style (Mutate $css ".ks-product-list-section .ks-card-title,`n.ks-product-list-section .ks-card-title:visited {`n  color: #1F2933 !important;" ".ks-product-list-section .ks-card-title,`n.ks-product-list-section .ks-card-title:visited {`n  color: #004EC3 !important;" 'M07')) 'M07 title blue'
    Detected (Test-Server (Mutate $vb 'orderedIds.RemoveAll(Function(recentId) recentId = _id)' 'If Not orderedIds.Contains(_id) Then orderedIds.Insert(0, _id)' 'M08')) 'M08 open product back in its recently viewed'
    Detected (Test-Server (Mutate $vb 'Private Const BrandStripMinimumBrands As Integer = 7' 'Private Const BrandStripMinimumBrands As Integer = 2' 'M09')) 'M09 brand strip with two brands (repeats on desktop)'
    Detected (Test-Script (Mutate $js ",.ks-card-secondary-actions')" "')" 'M10') $master $aspx) 'M10 cart signal after the actions'
    Detected (Test-Script $js $master (Mutate $aspx 'css/product-ui.css") %>?v=20261204-pdp-ux-2c"' 'css/product-ui.css") %>?v=20261203-refurb-badge-1a"' 'M11')) 'M11 stylesheet version unchanged'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $probe = @'
(function(){
 var res={sections:{},bad:[],buttons:0,cards:0};
 var probeAccent=document.createElement('span'); probeAccent.style.backgroundColor='var(--primary-2)'; document.body.appendChild(probeAccent); res.accent=getComputedStyle(probeAccent).backgroundColor; probeAccent.remove();
 ['prd-similar','prd-related','prd-recent'].forEach(function(id){
  var sec=document.getElementById(id); if(!sec){res.sections[id]=null;return;}
  res.sections[id]=Math.round(sec.getBoundingClientRect().height);
  [].slice.call(sec.querySelectorAll('.swiper-slide > .card-product')).forEach(function(c,i){
   var tag=id+'#'+i, row=c.querySelector('.card-product-info > .ks-card-secondary-actions'), photo=c.querySelector('.card-product-wrapper');
   res.cards++;
   if(!row){res.bad.push(tag+':norow');return;}
   if(photo.querySelector('.list-product-btn')) res.bad.push(tag+':onphoto');
   if(c.querySelector('.ks-mobile-card-buy-cta,.card-product-btn')) res.bad.push(tag+':oldbuttons');
   var cr=c.getBoundingClientRect(), pr=photo.getBoundingClientRect(), w=row.getBoundingClientRect().width;
   var want=w>=200?'kwqc':(w>=148?'kwq':'kw'), got='';
   [].slice.call(row.querySelectorAll('.list-product-btn > li')).forEach(function(li){
    var s=getComputedStyle(li); if(s.display==='none') return;
    var a=li.firstElementChild, r=a.getBoundingClientRect();
    got+=a.classList.contains('js-ks-cart-link')?'k':a.classList.contains('js-ks-wishlist-link')?'w':a.classList.contains('js-ks-quickview')?'q':a.classList.contains('js-ks-compare')?'c':'?';
    if(s.visibility!=='visible'||s.opacity!=='1') res.bad.push(tag+':hidden');
    if(r.width<44||r.height<44) res.bad.push(tag+':small'+Math.round(r.width));
    if(r.left<cr.left-0.5||r.right>cr.right+0.5||r.bottom>cr.bottom+0.5) res.bad.push(tag+':outside');
    if(r.bottom>pr.top&&r.top<pr.bottom&&r.right>pr.left&&r.left<pr.right) res.bad.push(tag+':overphoto');
    res.buttons++;
   });
   if(got!==want) res.bad.push(tag+':kinds='+got+'/'+want+'@'+Math.round(w));
   var cart=row.querySelector('.js-ks-cart-link');
   if(!cart||cart.getAttribute('form')!=='ksNativeCartForm'||getComputedStyle(cart).backgroundColor!==res.accent) res.bad.push(tag+':cart='+(cart?getComputedStyle(cart).backgroundColor:'none'));
   var t=getComputedStyle(c.querySelector('.ks-card-title')).color; if(t!=='rgb(31, 41, 51)') res.bad.push(tag+':title='+t);
  });
 });
 var a=document.querySelector('#prd-similar .ks-card-secondary-actions .js-ks-cart-link, #prd-related .ks-card-secondary-actions .js-ks-cart-link'), hit='none';
 if(a){ a.scrollIntoView({block:'center',inline:'nearest',behavior:'instant'}); var r=a.getBoundingClientRect(); var e=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2); hit=(e&&(e===a||a.contains(e)))?'ok':(e?String(e.className):'null'); }
 var recent=document.getElementById('prd-recent');
 res.hit=hit; res.overflowX=document.documentElement.scrollWidth>innerWidth+1; res.brand=!!document.querySelector('.ks-brand-strip');
 res.recentIds=recent?[].slice.call(recent.querySelectorAll('.swiper-slide > .card-product .ks-card-title')).map(function(x){return (x.getAttribute('href').match(/id=(\d+)/)||[])[1];}):null;
 return JSON.stringify(res);
})()
'@
    $productUrl = $BaseUrl + 'articolo.aspx?id=' + $ProductId
    # Altezza delle sezioni prima del task (LAB del 26/11, prodotto 17189) e aumento ammesso.
    $before = @{ 390 = @{ 'prd-similar' = 510; 'prd-related' = 533 }; 1280 = @{ 'prd-similar' = 500; 'prd-related' = 498 } }
    $runs = @(@(320, 700, $true), @(390, 844, $true), @(768, 1024, $true), @(1024, 768, $true), @(1280, 900, $false))
    foreach ($s in $runs) {
        $w = $s[0]
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            # Prima visita: la cronologia contiene solo il prodotto aperto, quindi niente "Visti di recente".
            Open-KsUrl $b $productUrl | Out-Null
            Start-Sleep -Seconds 2
            $m0 = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
            $other = [string](Invoke-KsJs $b "(function(){var a=document.querySelector('#prd-related .ks-card-title, #prd-similar .ks-card-title');return a?a.href:'';})()")
            Check ($null -eq $m0.recentIds -and -not $m0.brand) "L01 $w first visit: no recently viewed with only the open product, no brand strip with one brand"
            # Cronologia mista: un altro prodotto, poi di nuovo quello di prova.
            Open-KsUrl $b $other | Out-Null
            Start-Sleep -Seconds 2
            Open-KsUrl $b $productUrl | Out-Null
            Start-Sleep -Seconds 2
            $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
            $otherId = ([regex]::Match($other, 'id=(\d+)')).Groups[1].Value
            Check ($null -ne $m.recentIds -and ($m.recentIds -contains $otherId) -and -not ($m.recentIds -contains [string]$ProductId)) "L02 $w recently viewed shows the other product $otherId, not the open one ($($m.recentIds -join ','))"
            Check ($m.cards -ge 4 -and $m.bad.Count -eq 0) "L03 $w $($m.cards) cards: actions >= 44 px visible without mouse, under the content, expected set by width, accent cart, near-black title ($($m.bad -join ' '))"
            Check ($m.hit -eq 'ok' -and -not $m.overflowX) "L04 $w the cart button receives the click ($($m.hit)), no horizontal scroll"
            if ($before.ContainsKey($w)) {
                foreach ($k in @('prd-similar', 'prd-related')) {
                    $h = $m.sections.$k
                    Check ($null -ne $h -and $h -le $before[$w][$k] + 20) "L05 $w $k height $h <= $($before[$w][$k]) + 20"
                }
            }
            if ($w -eq 1280) {
                $null = Invoke-KsJs $b "(function(){document.querySelector('#prd-similar .ks-card-secondary-actions .js-ks-quickview').click();return 1})()"
                Start-Sleep -Milliseconds 1500
                $q = [string](Invoke-KsJs $b "(function(){var m=document.getElementById('quickView');return m&&m.classList.contains('show')?'open':'closed';})()")
                Check ($q -eq 'open') "L06 1280 quick view opens from the row ($q)"
                $null = Invoke-KsJs $b "(function(){var m=document.getElementById('quickView');var x=m&&m.querySelector('[data-bs-dismiss=modal]');if(x)x.click();return 1})()"
                Start-Sleep -Milliseconds 1000
                $null = Invoke-KsJs $b "(function(){document.querySelector('#prd-similar .ks-card-secondary-actions .js-ks-compare').click();return 1})()"
                Start-Sleep -Milliseconds 1500
                $c = [string](Invoke-KsJs $b "(function(){var m=document.getElementById('compare');return m&&m.classList.contains('show')?'open':'closed';})()")
                Check ($c -eq 'open') "L07 1280 compare panel opens from the row ($c)"
                $null = Invoke-KsJs $b "(function(){var x=document.querySelector('#compare [data-bs-dismiss=offcanvas]');if(x)x.click();return 1})()"
                Start-Sleep -Milliseconds 1000
                # Carrello al passaggio del mouse: accento piu scuro, non il nero del tema; titolo quasi nero e sottolineato.
                $pt = ([string](Invoke-KsJs $b "(function(){var a=document.querySelector('#prd-similar .ks-card-secondary-actions .js-ks-cart-link');a.scrollIntoView({block:'center',behavior:'instant'});var r=a.getBoundingClientRect();return JSON.stringify({x:r.left+r.width/2,y:r.top+r.height/2});})()")) | ConvertFrom-Json
                $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = [double]$pt.x; y = [double]$pt.y }
                Start-Sleep -Milliseconds 600
                $null = Invoke-KsCdp $b 'Page.captureScreenshot' @{ format = 'jpeg'; quality = 10; clip = @{ x = 0; y = 0; width = 10; height = 10; scale = 1 } }
                Start-Sleep -Milliseconds 400
                $hv = ([string](Invoke-KsJs $b "(function(){var a=document.querySelector('#prd-similar .ks-card-secondary-actions .js-ks-cart-link');return JSON.stringify({h:a.matches(':hover'),bg:getComputedStyle(a).backgroundColor});})()")) | ConvertFrom-Json
                Check ($hv.h -and $hv.bg -ne 'rgb(0, 0, 0)' -and $hv.bg -ne 'rgb(216, 0, 39)') "L08 1280 hovered cart: darker accent, not black ($($hv.bg))"
                $pt = ([string](Invoke-KsJs $b "(function(){var t=document.querySelector('#prd-similar .ks-card-title');t.scrollIntoView({block:'center',behavior:'instant'});var r=t.getBoundingClientRect();return JSON.stringify({x:r.left+10,y:r.top+8});})()")) | ConvertFrom-Json
                $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = [double]$pt.x; y = [double]$pt.y }
                Start-Sleep -Milliseconds 400
                $null = Invoke-KsCdp $b 'Page.captureScreenshot' @{ format = 'jpeg'; quality = 10; clip = @{ x = 0; y = 0; width = 10; height = 10; scale = 1 } }
                $h = ([string](Invoke-KsJs $b "(function(){var s=getComputedStyle(document.querySelector('#prd-similar .ks-card-title'));return JSON.stringify({c:s.color,d:s.textDecorationLine});})()")) | ConvertFrom-Json
                Check ($h.c -eq 'rgb(31, 41, 51)' -and $h.d -eq 'underline') "L09 1280 title on hover stays near black and underlined ($($h.c) $($h.d))"
            }
            if ($w -eq 390) {
                # Aggiunta vera al carrello del LAB da una scheda dei correlati: il segnale "nel carrello" compare prima della fila.
                $null = Invoke-KsJs $b "(function(){var a=document.querySelector('#prd-related .ks-card-secondary-actions .js-ks-cart-link');a.scrollIntoView({block:'center',behavior:'instant'});a.click();return 1})()"
                Start-Sleep -Seconds 4
                Open-KsUrl $b $productUrl | Out-Null
                Start-Sleep -Seconds 3
                $aw = [string](Invoke-KsJs $b "(function(){var c=document.querySelector('#prd-related .swiper-slide > .card-product');var s=c&&c.querySelector('.ks-cart-awareness');var r=c&&c.querySelector('.ks-card-secondary-actions');if(!s)return 'none';return (s.compareDocumentPosition(r)&Node.DOCUMENT_POSITION_FOLLOWING)?'before':'after';})()")
                Check ($aw -eq 'before') "L10 390 cart signal shown before the actions row after a real add ($aw)"
            }
            if ($EvidenceDirectory -and ($w -eq 390 -or $w -eq 1280)) {
                $null = Invoke-KsJs $b "(function(){var c=document.getElementById('prd-similar');c.scrollIntoView();return 1})()"
                Start-Sleep -Milliseconds 500
                Save-KsScreenshot $b (Join-Path $EvidenceDirectory ("pdp2a-$w.png")) | Out-Null
            }
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'PDP_UX_2A_PASS'
