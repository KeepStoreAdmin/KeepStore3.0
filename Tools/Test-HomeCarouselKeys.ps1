[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (emulazione del telefono sotto 1000 px).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$ProductPath = 'articolo.aspx?id=20206',
    [int[]]$Widths = @(390, 1280)
)

# HOME-CAROUSEL-KEYS-1A - caroselli di prodotti su HOME e scheda prodotto: Invio e Spazio sulle frecce, etichette in italiano,
# pallini di "Visti di recente" (06/12/2026).
# Prima (LAB, stable 68b29364): carousel.js passava a Swiper un array di frecce [elemento, undefined]; il gestore della tastiera
# di Swiper confronta l'elemento premuto con === e con un array non scorre mai (indice 0 -> 0); etichette "Next slide" e
# "Go to slide N"; "Visti di recente" ricreato senza paginazione (0 pallini sul telefono).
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

# ---- Controlli di sorgente ----
function Test-Source([string]$carousel, [string]$recent) {
    $errors = New-Object System.Collections.Generic.List[string]
    $ext = $carousel.IndexOf('Swiper.extendDefaults(')
    $firstNew = $carousel.IndexOf('new Swiper(')
    if ($ext -lt 0 -or $firstNew -lt 0 -or $ext -gt $firstNew) { $errors.Add('S01 etichette italiane non impostate prima della prima istanza') }
    foreach ($s in @("prevSlideMessage: 'Scorri indietro'", "nextSlideMessage: 'Scorri avanti'", "paginationBulletMessage: 'Vai alla posizione {{index}}'",
                     "slideLabelMessage: '{{index}} di {{slidesLength}}'")) {
        if (-not $carousel.Contains($s)) { $errors.Add('S02 etichetta assente: ' + $s) }
    }
    if ($carousel -match 'nextEl:\s*\[' -or $carousel -match 'prevEl:\s*\[') { $errors.Add('S03 array di frecce passato a Swiper') }
    $key = $carousel.IndexOf('document.addEventListener("keydown"')
    $keyBlock = $(if ($key -ge 0) { $carousel.Substring($key, [Math]::Min(420, $carousel.Length - $key)) } else { '' })
    if (-not ($keyBlock.Contains('e.preventDefault()') -and $keyBlock.Contains('.swiper-button-next, .swiper-button-prev, .swiper-pagination-bullet') -and
              $keyBlock.Contains('e.keyCode !== 32') -and $keyBlock.Contains('"BUTTON"'))) { $errors.Add('S04 Spazio su frecce e pallini senza preventDefault') }
    foreach ($s in @("var pagEl = swiperEl.querySelector('.sw-pagination-products');", "if (pagEl) options.pagination = { el: pagEl, clickable: true };",
                     'new window.Swiper(swiperEl, options);', "slidesPerGroup: group('data-pagination'),", "slidesPerGroup: group('data-pagination-sm')",
                     "slidesPerGroup: group('data-pagination-md')", "slidesPerGroup: group('data-pagination-lg')")) {
        if (-not $recent.Contains($s)) { $errors.Add('S05 Visti di recente senza: ' + $s) }
    }
    return $errors
}

$carousel = Read-Repo 'Public\assets\keepstore\js\carousel.js'
$recent = Read-Repo 'Public\assets\keepstore\js\keepstore-recently-viewed.js'
$src = @(Test-Source $carousel $recent)
Check ($src.Count -eq 0) ('S01-S05 sorgente: ' + ($src -join '; '))
if ($src.Count -eq 0) {
    $mutants = [ordered]@{
        'M01 array di frecce'           = { Test-Source (Mutate $carousel 'nextEl: ksFirstEl([' 'nextEl: ([' 'M01').Replace('nextEl: ([', 'nextEl: [') $recent }
        'M02 senza preventDefault'      = { Test-Source (Mutate $carousel 'e.preventDefault();' '' 'M02') $recent }
        'M03 pallini esclusi'           = { Test-Source (Mutate $carousel '.swiper-button-prev, .swiper-pagination-bullet' '.swiper-button-prev' 'M03') $recent }
        'M04 etichette dopo'            = { Test-Source (Mutate $carousel 'if (window.Swiper && typeof' 'new Swiper(null);if (window.Swiper && typeof' 'M04') $recent }
        'M05 paginazione non passata'   = { Test-Source $carousel (Mutate $recent 'if (pagEl) options.pagination = { el: pagEl, clickable: true };' '' 'M05') }
        'M06 recenti senza gruppi'      = { Test-Source $carousel (Mutate $recent "slidesPerGroup: group('data-pagination')," '' 'M06') }
    }
    foreach ($name in $mutants.Keys) { Check (@(& $mutants[$name]).Count -gt 0) ('mutante respinto: ' + $name) }
}

# ---- Prove sul LAB ----
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    function Send-Key($b, [string]$name) {
        if ($name -eq 'Enter') { $k = @{ key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; nativeVirtualKeyCode = 13; text = "`r" } }
        else { $k = @{ key = ' '; code = 'Space'; windowsVirtualKeyCode = 32; nativeVirtualKeyCode = 32; text = ' ' } }
        $down = @{ type = 'keyDown' } + $k
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' $down
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = $k.key; code = $k.code; windowsVirtualKeyCode = $k.windowsVirtualKeyCode; nativeVirtualKeyCode = $k.nativeVirtualKeyCode }
        Start-Sleep -Milliseconds 1000
    }
    # Esegue codice sul carosello: s = istanza Swiper, pick() = primo elemento valido (anche da un array).
    function On-Swiper($b, [string]$sel, [string]$body) {
        $js = "(function(){var el=document.querySelector(""" + $sel + """);if(!el||!el.swiper)return 'none';var s=el.swiper;" +
              "var pick=function(x){return Array.isArray(x)?x.filter(Boolean)[0]:x};" +
              "var others=function(){return Array.from(document.querySelectorAll('.swiper')).filter(function(x){return x!==el&&x.swiper&&!(x.swiper.autoplay&&x.swiper.autoplay.running)}).map(function(x){return x.swiper.activeIndex}).join(',')};" +
              $body + "})()"
        return [string](Invoke-KsJs $b $js)
    }
    # Indice atteso dopo un passo avanti (o dopo il pallino 2), poi ritorno all'inizio senza animazione.
    function Get-Expected($b, [string]$sel, [string]$how) {
        $act = $(if ($how -eq 'bullet') { 's.pagination.bullets[1].click();' } else { 's.slideNext(0);' })
        return [int](On-Swiper $b $sel ('s.slideTo(0,0);' + $act + 'var e=s.activeIndex;s.slideTo(0,0);return e;'))
    }
    # Porta il carosello all'indice dato, mette a fuoco il controllo e restituisce "y|altri caroselli".
    function Focus-Control($b, [string]$sel, [string]$target, [int]$start) {
        $t = $(if ($target -eq 'bullet') { 's.pagination.bullets[1]' } else { 'pick(s.navigation.' + $target + 'El)' })
        # Prima uno scorrimento e un'attesa: immagini e intestazione si assestano, poi si legge la posizione.
        $null = On-Swiper $b $sel ('s.slideTo(' + $start + ',0);var a=' + $t + ";a.scrollIntoView({block:'center',behavior:'instant'});return 1;")
        Start-Sleep -Milliseconds 1500
        $focusJs = 's.slideTo(' + $start + ',0);var a=' + $t + ";a.scrollIntoView({block:'center',behavior:'instant'});a.focus({preventScroll:true});" +
                   "var room=scrollY+innerHeight<document.documentElement.scrollHeight-100;return Math.round(scrollY)+'|'+others()+'|'+(document.activeElement===a)+'|'+room;"
        $r = On-Swiper $b $sel $focusJs
        if ($r.Split('|')[2] -ne 'true') {
            # WOW.js puo lasciare il titolo ancora nascosto (visibility): un solo nuovo tentativo, segnalato.
            Write-Host ("INFO fuoco ritentato su $sel $target")
            Start-Sleep -Milliseconds 1500
            $r = On-Swiper $b $sel $focusJs
        }
        Start-Sleep -Milliseconds 300
        return $r
    }
    function Get-After($b, [string]$sel, [string]$target) {
        $t = $(if ($target -eq 'bullet') { 's.pagination.bullets[1]' } else { 'pick(s.navigation.' + $target + 'El)' })
        return (On-Swiper $b $sel ('var a=' + $t + ";return s.activeIndex+'|'+Math.round(scrollY)+'|'+others()+'|'+(document.activeElement===a);"))
    }
    # Un tasto su un controllo: indice esatto, pagina ferma, altri caroselli fermi, fuoco rimasto sul controllo.
    function Test-Key($b, [int]$w, [string]$label, [string]$sel, [string]$target, [string]$key, [int]$start, [int]$expect, [string]$code) {
        $pre = (Focus-Control $b $sel $target $start).Split('|')
        Send-Key $b $key
        $post = (Get-After $b $sel $target).Split('|')
        $ok = ([int]$post[0] -eq $expect) -and ($post[1] -eq $pre[0]) -and ($post[2] -eq $pre[1]) -and ($post[3] -eq 'true') -and ($pre[3] -eq 'true')
        Check $ok ("$code $w $label $key su $target da $start atteso $($expect): indice " + $post[0] + ', y ' + $pre[0] + '->' + $post[1] + ', altri ' + $pre[1] + '->' + $post[2] + ', fuoco ' + $post[3] + ', pagina scorrevole ' + $pre[3])
    }
    function Test-Carousel($b, [int]$w, [string]$label, [string]$sel) {
        $raw = On-Swiper $b $sel ("var n=s.navigation||{},nx=pick(n.nextEl),pv=pick(n.prevEl),bl=(s.pagination&&s.pagination.bullets)?s.pagination.bullets:[];" +
              "var vis=function(x){return !!x&&x.getClientRects().length>0};" +
              "return JSON.stringify({arr:Array.isArray(n.nextEl)||Array.isArray(n.prevEl),next:nx?nx.getAttribute('aria-label'):null,prev:pv?pv.getAttribute('aria-label'):null," +
              "nextVis:vis(nx),tab:nx?nx.getAttribute('tabindex')+'/'+nx.getAttribute('role'):null,dots:bl.length,dotVis:bl.length>0&&vis(bl[0]),dot1:bl.length?bl[0].getAttribute('aria-label'):null," +
              "english:Array.from(el.closest('section').querySelectorAll('[aria-label]')).filter(function(x){return /slide/i.test(x.getAttribute('aria-label'))}).length});")
        if ($raw -eq 'none') { Check $false ("K00 $w $label carosello presente"); return }
        $s0 = ConvertFrom-Json $raw
        Check (-not $s0.arr) ("K01 $w $label frecce singole (non array)")
        Check ($s0.next -eq 'Scorri avanti' -and $s0.prev -eq 'Scorri indietro') ("K02 $w $label etichette delle frecce: " + $s0.next + ' / ' + $s0.prev)
        Check ($s0.english -eq 0) ("K03 $w $label nessuna etichetta inglese: " + $s0.english)
        if ($s0.dots -gt 0) { Check ($s0.dot1 -eq 'Vai alla posizione 1') ("K04 $w $label etichetta del pallino: " + $s0.dot1) }
        if (-not $s0.nextVis) { Write-Output ("INFO $w $label nulla da scorrere: frecce nascoste"); return }
        Check ($s0.tab -eq '0/button') ("K05 $w $label freccia raggiungibile con Tab: " + $s0.tab)
        $exp = Get-Expected $b $sel 'next'
        if ($exp -le 0) { Write-Output ("INFO $w $label un solo gruppo"); return }
        Test-Key $b $w $label $sel 'next' 'Enter' 0 $exp 'K06'
        Test-Key $b $w $label $sel 'next' 'Space' 0 $exp 'K07'
        Test-Key $b $w $label $sel 'prev' 'Enter' $exp 0 'K08'
        Test-Key $b $w $label $sel 'prev' 'Space' $exp 0 'K09'
        if ($s0.dots -gt 1 -and $s0.dotVis) {
            $expB = Get-Expected $b $sel 'bullet'
            Test-Key $b $w $label $sel 'bullet' 'Enter' 0 $expB 'K10'
            Test-Key $b $w $label $sel 'bullet' 'Space' 0 $expB 'K11'
        }
    }
    function Open-Page($b, [string]$url) {
        $null = Invoke-KsCdp $b 'Page.bringToFront' @{}
        $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }
        Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 2000
        # Scorrimento lento: WOW.js mostra i titoli solo quando entrano nella finestra.
        $null = Invoke-KsJs $b '(async function(){for(var y=0;y<document.body.scrollHeight;y+=300){scrollTo(0,y);await new Promise(function(r){setTimeout(r,150)})}scrollTo(0,0);return 1})()'
        Start-Sleep -Milliseconds 1200
    }
    foreach ($w in $Widths) {
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 -Mobile:($w -lt 1000)
        try {
            # Qualche scheda visitata: la HOME mostra "Visti di recente".
            Open-KsUrl $b ($BaseUrl + 'articoli.aspx?st=11&disponibile=1') | Out-Null; Start-Sleep -Milliseconds 1500
            $links = [string](Invoke-KsJs $b "JSON.stringify(Array.from(new Set(Array.from(document.querySelectorAll('a[href*=""articolo.aspx?id=""]')).map(function(a){return a.getAttribute('href')}))).slice(0,8))")
            foreach ($h in (ConvertFrom-Json $links)) { Open-KsUrl $b ($BaseUrl + ([string]$h).TrimStart('/')) | Out-Null; Start-Sleep -Milliseconds 1500 }

            Open-Page $b $BaseUrl
            foreach ($sec in @('MainContent_HomeOffersSection', 'MainContent_HomeFeaturedProductsSection', 'MainContent_HomeLegacyBestSection', 'HomeRecentlyViewedSection')) {
                Test-Carousel $b $w $sec ('#' + $sec + ' .tf-sw-products')
            }
            if ($w -lt 992) {
                $rsel = '#HomeRecentlyViewedSection .tf-sw-products'
                $rv = On-Swiper $b $rsel "var bl=(s.pagination&&s.pagination.bullets)?s.pagination.bullets:[];return bl.length+'|'+(bl.length>0&&getComputedStyle(bl[0]).display!=='none');"
                $rvp = $rv.Split('|')
                Check ($rv -ne 'none' -and [int]$rvp[0] -gt 0 -and $rvp[1] -eq 'True'.ToLower()) ("K12 $w Visti di recente con i pallini: " + $rv)
                if ($rv -ne 'none' -and [int]$rvp[0] -gt 1) {
                    # Clic vero del mouse sul pallino 2 partendo dall'inizio.
                    $expB = Get-Expected $b $rsel 'bullet'
                    $pt = On-Swiper $b $rsel "s.slideTo(0,0);var p=s.pagination.bullets[1];p.scrollIntoView({block:'center',behavior:'instant'});var r=p.getBoundingClientRect();return Math.round(r.left+r.width/2)+','+Math.round(r.top+r.height/2);"
                    Start-Sleep -Milliseconds 300
                    $xy = $pt.Split(',')
                    foreach ($t in @('mousePressed', 'mouseReleased')) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = [int]$xy[0]; y = [int]$xy[1]; button = 'left'; clickCount = 1 } }
                    Start-Sleep -Milliseconds 1000
                    $i2 = [int](On-Swiper $b $rsel 'return s.activeIndex;')
                    Check ($i2 -eq $expB -and $expB -gt 0) ("K13 $w clic sul pallino 2 di Visti di recente: indice $i2 atteso $expB")
                }
            }
            Open-Page $b ($BaseUrl + $ProductPath)
            foreach ($sec in @('prd-similar', 'prd-related')) { Test-Carousel $b $w $sec ('#' + $sec + ' .tf-sw-products') }
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { Write-Output ('FAILURES=' + $script:failures); exit 1 }
Write-Output 'ALL PASS'
