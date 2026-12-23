[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 360/390/430, tablet 768, desktop 1280).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$EvidenceDirectory = '',
    # Banner molto largo presente nella cartella del LAB (1490x202), sostituito nella pagina per provare un rapporto diverso.
    [string]$WideBanner = ''
)

# HOME-REDESIGN-2A - banner leggibile (immagine intera, testo fuori dall'immagine) e HOME nell'ordine scelto dal PO il 04/12/2026:
# banner, reparti e categorie, offerte, guida, novita in una fila, piu scelti, chi siamo; via i riquadri di solo testo "altri reparti".
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser (immagine non tagliata, nessun testo sopra l'immagine, ordine visivo,
# nessuno scorrimento orizzontale, pagina piu corta della misura di partenza).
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
function Get-Section([string]$a, [string]$id) {
    return [regex]::Match($a, '(?ms)^    <section id="' + [regex]::Escape($id) + '".*?^    </section>').Value
}
function Get-Block([string]$css) {
    $i = $css.IndexOf('/* ===== HOME-REDESIGN-2A')
    if ($i -lt 0) { return '' }
    return ([regex]::Replace($css.Substring($i), '(?s)/\*.*?\*/', ''))
}

# S01 ordine scelto dal PO: banner (o intro), reparti, categorie, catalogo, offerte, guida, novita, piu scelti, recenti, chi siamo, marche.
function Test-Order([string]$a) {
    $ids = @('HomeHeroSection', 'HomeIntroSection', 'HomeMainCategoriesSection', 'HomeDirectCategoriesSection', 'HomeCatalogDiscoverySection', 'HomeOffersSection',
             'KsLocalAiSearch130', 'HomeFeaturedProductsSection', 'HomeLegacyBestSection', 'HomeRecentlyViewedSection', 'HomeTrustSection', 'HomeBrandsSection')
    $last = -1
    foreach ($id in $ids) {
        $i = $a.IndexOf('<section id="' + $id + '"')
        if ($i -lt 0 -or $i -le $last) { return $false }
        $last = $i
    }
    return $a.IndexOf('<asp:Panel ID="HomePriceDisplayNote"') -gt $last
}
# S02 banner: link dell'immagine nel flusso (nessuna classe assoluta, nessun zoom del template), dimensioni reali, un solo pulsante calcolato.
function Test-Hero([string]$a) {
    $hero = Get-Section $a 'HomeHeroSection'
    $slide = [regex]::Match($hero, '(?s)<asp:Repeater ID="rptHeroSlides".*?</asp:Repeater>').Value
    # HOME-BANNER-TARGET-1A: il tag dell'immagine viene dal modo del link (a oppure div), calcolato nel code-behind.
    $link = [regex]::Match($slide, '<%# BannerMediaOpenTag\(Eval\("LinkMode"\), Eval\("LinkUrl"\), Eval\("Caption"\), "[^"]*ks-home-hero-media[^"]*"\) %>').Value
    $panel = [regex]::Match($slide, '<div class="[^"]*ks-home-hero-banner[^"]*"[^>]*>').Value  # SITE-BANNER-CLICK-1A: dopo la classe puo esserci data-ks-banner-id
    $actions = [regex]::Match($slide, '(?s)<div class="ks-home-hero-actions.*?</div>').Value
    return ($link -ne '' -and $link -notmatch 'position-absolute|top-0|start-0|img-style' -and $panel -ne '' -and $panel -notmatch 'hover-img|banner-image-product-4' -and
            $slide.Contains('<img <%# HeroImageSizeAttributes(Eval("Image")) %>') -and $slide -notmatch 'width="800"' -and
            ([regex]::Matches($actions, '<a ')).Count -eq 1 -and $actions.Contains('SafeText(Eval("CtaText"))') -and
            $hero -notmatch 'ks-home-hero-slider wow' -and $slide.IndexOf('ks-home-hero-content') -gt $slide.IndexOf('BannerMediaCloseTag('))
}
# S03 via i riquadri di solo testo: tutti i settori scelti nella griglia dei reparti.
function Test-Departments([string]$a, [string]$v) {
    return ($a -notmatch 'HomeCollectionSection|HomeBottomPromoSection|rptHomeCollection|rptHomeBottomPromo' -and
            $v -notmatch 'CollectionSectors|BottomSectors|rptHomeCollection|rptHomeBottomPromo|HomeSectorMicrocopy' -and
            $v.Contains('result.MainSectors.AddRange(sectors)') -and $v.Contains('SelectHomeEditorialSectors(source, 18)'))
}
# S04 novita in una fila scorrevole (swiper riconoscibile), non piu la griglia a due righe.
function Test-Featured([string]$a) {
    $s = Get-Section $a 'HomeFeaturedProductsSection'
    return ($s -match '<div class="swiper tf-sw-products ks-home-featured-rail" data-preview="4"' -and $s -notmatch 'ks-home-product-grid' -and
            $s.Contains('<div class="swiper-slide">') -and $s.Contains('nav-next-products'))
}
# S05 CSS: niente altezze fisse, niente cover, niente testo assoluto nel banner; fila delle novita anche senza JavaScript; blocco inline senza regole del banner.
function Test-Css([string]$css, [string]$a) {
    $b = Get-Block $css
    $inline = [regex]::Match($a, '(?s)@media \(min-width: 576px\) and \(max-width: 991\.98px\) \{.*?\n        \}').Value
    return ($b -ne '' -and $b.Contains('height: auto;') -and $b.Contains('min-height: 0;') -and $b -notmatch 'object-fit:\s*cover' -and
            $b -notmatch 'position:\s*absolute' -and $b.Contains('position: static;') -and $b.Contains('.ks-home-hero-media:after { content: none;') -and
            $b.Contains('.ks-home-featured-rail:not(.swiper-initialized) .swiper-wrapper') -and $b.Contains('img.ks-home-hero-img-unsized') -and
            $inline -notmatch 'ks-home-hero-banner|ks-home-hero-content')
}
# S06 nuova versione del foglio: chi lo ha in cache prende le regole nuove insieme al markup nuovo.
function Test-Version([string]$m) { return ($m.Contains('css/theme-overrides.css") & "?v=') -and -not $m.Contains('theme-overrides.css") & "?v=20261119-compact-1a"')) }

$aspx = Read-Repo 'Default.aspx'
$vb = Read-Repo 'Default.aspx.vb'
$css = Read-Repo 'Public/assets/keepstore/css/theme-overrides.css'
$master = Read-Repo 'Page.master'

Check (Test-Order $aspx) 'S01 section order chosen by the PO'
Check (Test-Hero $aspx) 'S02 banner image in flow, real size, one computed button, text after the image'
Check (Test-Departments $aspx $vb) 'S03 secondary text-only tiles gone, all selected sectors in the departments grid'
Check (Test-Featured $aspx) 'S04 new arrivals as one scrolling row'
Check (Test-Css $css $aspx) 'S05 banner CSS without fixed height, cover or absolute text; no-JS row for new arrivals'
Check (Test-Version $master) 'S06 stylesheet version changed'

# S07 dimensioni del banner: funzione pura compilata da sola.
$fn = [regex]::Match($vb, '(?ms)^    Friend Shared Function FormatHeroImageSizeAttributes.*?^    End Function').Value
if ($fn -eq '') { Check $false 'S07 FormatHeroImageSizeAttributes present' } else {
    $src = "Imports System`nImports System.Globalization`nPublic Module KsHeroSizeProbe`n" + ($fn -replace 'Friend Shared Function', 'Public Function') + "`nEnd Module"
    $provider = New-Object Microsoft.VisualBasic.VBCodeProvider
    $params = New-Object System.CodeDom.Compiler.CompilerParameters
    $params.GenerateInMemory = $true
    [void]$params.ReferencedAssemblies.Add('System.dll')
    $res = $provider.CompileAssemblyFromSource($params, $src)
    if ($res.Errors.HasErrors) { Check $false ('S07 compile ' + ($res.Errors | ForEach-Object { $_.ErrorText }) -join '; ') } else {
        $t = $res.CompiledAssembly.GetType('KsHeroSizeProbe')
        $f = { param($w, $h) $t.GetMethod('FormatHeroImageSizeAttributes').Invoke($null, @([int]$w, [int]$h)) }
        Check ((& $f 1200 560) -eq 'width="1200" height="560"') 'S07a real size as width/height'
        Check ((& $f 0 560) -eq 'class="ks-home-hero-img-unsized"' -and (& $f 1200 0) -eq 'class="ks-home-hero-img-unsized"') 'S07b unknown size -> fixed-ratio class'
        Check ((& $f 30000 10) -eq 'class="ks-home-hero-img-unsized"') 'S07c absurd size rejected'
    }
}

# Mutazioni: ogni regola rotta apposta deve far fallire il suo controllo.
function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
$guide = Get-Section $aspx 'KsLocalAiSearch130'
$m = $aspx.Replace($guide, '').Replace('    <section id="HomeIntroSection"', ($guide + "`n`n    <section id=`"HomeIntroSection`""))
Detected (Test-Order $m) 'M01 guide back second'
Detected (Test-Hero (Mutate $aspx '"ks-home-hero-media") %>' '"img-style ks-home-hero-media position-absolute top-0 start-0 w-100") %>' 'M02')) 'M02 absolute link back'
Detected (Test-Hero (Mutate $aspx '<img <%# HeroImageSizeAttributes(Eval("Image")) %>' '<img width="800" height="794"' 'M03')) 'M03 fixed fake size back'
Detected (Test-Departments ($aspx + '<section id="HomeCollectionSection"') $vb) 'M04 secondary tiles back'
Detected (Test-Departments $aspx (Mutate $vb 'result.MainSectors.AddRange(sectors)' 'result.MainSectors.AddRange(sectors.GetRange(0, Math.Min(12, sectors.Count)))' 'M05')) 'M05 departments grid capped at 12'
Detected (Test-Featured (Mutate $aspx 'swiper tf-sw-products ks-home-featured-rail' 'ks-home-product-grid' 'M06')) 'M06 new arrivals back to the grid'
Detected (Test-Css ((Get-Block $css).Replace('object-fit: fill;', 'object-fit: cover;')) $aspx) 'M07 cover back on the banner image'
Detected (Test-Css ((Get-Block $css).Replace('position: static;', 'position: absolute;')) $aspx) 'M08 banner text absolute again'
Detected (Test-Version ($master -replace 'theme-overrides\.css"\) & "\?v=[^"]+"', 'theme-overrides.css") & "?v=20261119-compact-1a"')) 'M09 stylesheet version unchanged'

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    # Altezze della pagina misurate sulla stable 2ee4b4a0 prima del task (proposta.md, punto 1.3), con una sola slide.
    # SITE-BANNER-DEFAULT-IMAGE-1A: sul LAB le slide ora sono piu d'una (i banner senza file escono con l'immagine predefinita):
    # il confronto toglie l'altezza della barra dei comandi e il testo si misura solo sulla slide in vista.
    $before = @{ 360 = 4484; 390 = 4530; 430 = 4500; 1280 = 5060 }
    $order = @('MainContent_HomeHeroSection', 'MainContent_HomeMainCategoriesSection', 'MainContent_HomeDirectCategoriesSection', 'MainContent_HomeOffersSection',
               'KsLocalAiSearch130', 'MainContent_HomeFeaturedProductsSection', 'MainContent_HomeLegacyBestSection', 'MainContent_HomeTrustSection')
    $probe = @'
(function(){
 function rect(e){var b=e.getBoundingClientRect();return {l:b.left,t:b.top+scrollY,r:b.right,b:b.bottom+scrollY,w:b.width,h:b.height};}
 function inter(a,b){return Math.max(0,Math.min(a.r,b.r)-Math.max(a.l,b.l))*Math.max(0,Math.min(a.b,b.b)-Math.max(a.t,b.t));}
 var out={w:innerWidth, overflowX: document.documentElement.scrollWidth>innerWidth+1, pageH: document.body.scrollHeight};
 var bar=document.querySelector('#MainContent_HomeHeroSection .ks-hero-controls'); out.barH=(bar&&bar.offsetParent)?Math.ceil(bar.getBoundingClientRect().height):0;
 var img=document.querySelector('#MainContent_HomeHeroSection .ks-home-hero-media img');
 var panel=document.querySelector('#MainContent_HomeHeroSection .ks-home-hero-banner');
 var text=document.querySelector('#MainContent_HomeHeroSection .ks-home-hero-content');
 if(img&&panel&&text){
   var ri=rect(img), rp=rect(panel), rt=rect(text), cs=getComputedStyle(img);
   out.heroNatural=img.naturalWidth/img.naturalHeight; out.heroShown=ri.w/ri.h; out.heroFit=cs.objectFit;
   out.heroInside= ri.l>=rp.l-1 && ri.r<=rp.r+1 && ri.t>=rp.t-1 && ri.b<=rp.b+1;
   out.heroOverlap=inter(ri,rt); out.heroTextAbs=getComputedStyle(text).position==='absolute';
   out.heroTitleClip=(function(){var h=text.querySelector('h1');return h? h.scrollHeight>h.clientHeight+1 && getComputedStyle(h).webkitLineClamp==='none' : true;})();
   out.heroTitleVisible=(function(){var h=text.querySelector('h1');if(!h) return false;var c=getComputedStyle(h).color;return c!=='rgb(255, 255, 255)' && getComputedStyle(text).backgroundColor!=='rgba(0, 0, 0, 0)';})();
   out.heroLoaded=img.complete&&img.naturalWidth>0;
 }
 out.sections=Array.from(document.querySelectorAll('#ksHomePage > section')).filter(function(s){return s.offsetParent&&s.getBoundingClientRect().height>0;}).sort(function(x,y){return x.getBoundingClientRect().top-y.getBoundingClientRect().top;}).map(function(s){return s.id;});
 var cta=document.querySelector('#MainContent_HomeHeroSection .ks-home-hero-actions a'); if(cta){cta.scrollIntoView({block:'center'}); var cr=cta.getBoundingClientRect(); var hit=document.elementFromPoint(cr.left+cr.width/2, cr.top+cr.height/2); out.ctaHit=!!hit&&(hit===cta||cta.contains(hit)); window.scrollTo(0,0);}
 out.removed=!!document.getElementById('MainContent_HomeCollectionSection')||!!document.getElementById('MainContent_HomeBottomPromoSection');
 var feat=document.querySelector('#MainContent_HomeFeaturedProductsSection .tf-sw-products'); out.featuredRow=!!feat;
 if(feat){var cards=Array.from(feat.querySelectorAll('.swiper-slide')).filter(function(c){var r=c.getBoundingClientRect();return r.width>0;}); var tops={}; cards.forEach(function(c){tops[Math.round(c.getBoundingClientRect().top)]=1;}); out.featuredRows=Object.keys(tops).length;}
 var guide=document.querySelector('#ksGuideQuery'); if(guide&&guide.offsetParent){out.guideInputW=guide.getBoundingClientRect().width;}
 out.clipped=[];
 ['#MainContent_HomeHeroSection','#KsLocalAiSearch130','#MainContent_HomeTrustSection'].forEach(function(sel){var root=document.querySelector(sel); if(!root) return;
   root.querySelectorAll('*').forEach(function(e){ if(!e.offsetParent||e.children.length>0) return; var t=e.textContent.trim(); if(t.length<3) return; if(e.closest('.visually-hidden,[hidden],details:not([open]) > :not(summary),.ks-home-hero-slider .swiper-slide:not(.swiper-slide-active)')) return;
     var r=e.getBoundingClientRect(); if(r.right>innerWidth+1||r.left<-1) out.clipped.push(sel+' OUT '+t.slice(0,30));
     var cs=getComputedStyle(e); if(cs.overflow!=='visible'&&e.scrollWidth>e.clientWidth+1&&cs.webkitLineClamp==='none') out.clipped.push(sel+' CUT '+t.slice(0,30)); });});
 return JSON.stringify(out);
})()
'@
    $sizes = @(@(360, 780, $true), @(390, 844, $true), @(430, 932, $true), @(768, 1024, $false), @(1280, 900, $false))
    foreach ($s in $sizes) {
        $w = $s[0]
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            Open-KsUrl $b $BaseUrl | Out-Null
            Start-Sleep -Seconds 3
            $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
            Check (-not $m.overflowX) "L01 $w no horizontal scroll"
            Check ($m.heroLoaded -eq $true) "L02 $w banner image loaded"
            Check ([Math]::Abs($m.heroShown / $m.heroNatural - 1) -le 0.02) ("L03 $w banner image not cropped or stretched (shown {0:N3} natural {1:N3})" -f $m.heroShown, $m.heroNatural)
            Check ($m.heroInside -eq $true) "L04 $w banner image fully inside its panel"
            Check ($m.heroOverlap -eq 0 -and -not $m.heroTextAbs) "L05 $w banner text does not cover the image"
            Check (-not $m.heroTitleClip -and $m.heroTitleVisible -eq $true) "L06 $w banner title readable (dark on light, cut only with ellipsis)"
            Check ($m.ctaHit -eq $true) "L06b $w banner button receives the click (nothing on top)"
            $shown = @($m.sections | Where-Object { $order -contains $_ })
            $expected = @($order | Where-Object { $m.sections -contains $_ })
            Check (($shown -join ',') -eq ($expected -join ',') -and $shown.Count -ge 6) ("L07 $w section order " + ($shown -join ','))
            Check (-not $m.removed) "L08 $w secondary text-only department tiles gone"
            Check ($m.featuredRow -eq $true -and $m.featuredRows -le 1) "L09 $w new arrivals in one row"
            Check (@($m.clipped).Count -eq 0) ("L10 $w no clipped text in banner/guide/trust " + (@($m.clipped) -join ' | '))
            if ($before.ContainsKey($w)) { Check (($m.pageH - $m.barH) -lt $before[$w]) ("L11 $w page shorter than before ({0} - bar {2} < {1})" -f $m.pageH, $before[$w], $m.barH) }
            if ($EvidenceDirectory) { Save-KsScreenshot $b (Join-Path $EvidenceDirectory ("home2a-$w.png")) -FullPage | Out-Null }
            if ($WideBanner) {$wide = ([string](Invoke-KsJs $b "(async function(){var i=document.querySelector('#MainContent_HomeHeroSection .ks-home-hero-media img'); if(!i) return 'null'; i.removeAttribute('width'); i.removeAttribute('height'); i.src='/Public/assets/images/banner/'+'$WideBanner'; await new Promise(function(r){if(i.complete&&i.naturalWidth) r(); else {i.onload=r; i.onerror=r;}}); var b=i.getBoundingClientRect(), p=i.closest('.ks-home-hero-banner').getBoundingClientRect(); return JSON.stringify({n:i.naturalWidth/i.naturalHeight, s:b.width/b.height, inside:b.left>=p.left-1&&b.right<=p.right+1, ok:i.naturalWidth>0});})()")) | ConvertFrom-Json
            if ($wide -and $wide.ok) { Check ([Math]::Abs($wide.s / $wide.n - 1) -le 0.02 -and $wide.inside) ("L12 $w very wide banner shown whole ({0:N2})" -f $wide.s) } else { Check $false "L12 $w wide banner file $WideBanner not found on the LAB" } }
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { throw ('FAILURES=' + $script:failures) }
Write-Output 'ALL PASS'
