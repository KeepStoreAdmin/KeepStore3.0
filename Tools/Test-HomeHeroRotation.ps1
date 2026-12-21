[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB con banner di prova temporanei nel database del LAB (cancellati alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$OtherCompanyUrl = 'https://www.webaffare.it:18843/',
    [int[]]$Widths = @(390, 768, 1280)
)

# HOME-HERO-ROTATION-1A - HOME, i banner in alto scorrono tutti (08/12/2026).
# Prima (stable 328199af): GetHeroSlides teneva un solo banner (SliceTable 0,1) anche con 8 banner in posizione alta.
# Ora: tutti i banner con il file presente (limite della query, 24), un solo h1 e una sola immagine ad alta priorita, link e immagini
# codificati negli attributi, barra con frecce, punti e Pausa/Avvia (44 px), stop al tocco e ai comandi, pausa col mouse sopra,
# nessun avvio con prefers-reduced-motion, gestori registrati una sola volta anche se initHome gira a ogni resize.
# SITE-BANNER-DEFAULT-IMAGE-1A (21/12/2026): un banner visibile senza immagine caricata non si salta piu, esce con l'immagine
# predefinita. Le slide attese sul LAB si calcolano quindi dalla vista e dai file presenti (non sono piu un numero fisso).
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
function Get-Between([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i)
}
function Count-Of([string]$text, [string]$what) { return ([regex]::Matches($text, [regex]::Escape($what))).Count }

$buster = '?v=20261208-hero-rotation1a'

# ---- Controlli di sorgente ----
function Test-Source([string]$vb, [string]$aspx, [string]$js) {
    $e = New-Object System.Collections.Generic.List[string]
    $slides = Get-Between $vb 'Private Function GetHeroSlides() As DataTable' 'End Function'
    if (-not $slides) { $e.Add('S01 GetHeroSlides assente') }
    elseif ($slides.Contains('SliceTable(') -or -not $slides.Contains('Return wideSource')) { $e.Add('S01 GetHeroSlides taglia ancora i banner') }
    $bind = Get-Between $vb 'rptHeroSlides.DataBind()' 'rptSideBanners.DataSource'
    if (-not $bind.Contains('HeroControls.Visible = (rptHeroSlides.Items.Count > 1)')) { $e.Add('S02 barra dei comandi non legata al numero di banner') }
    $load = Get-Between $vb 'Protected Shared Function HeroImageLoadingAttributes(' 'End Function'
    if (-not $load.Contains('If(itemIndex = 0, "fetchpriority=""high""", "loading=""lazy""")')) { $e.Add('S03 priorita solo sul primo banner') }

    $hero = Get-Between $aspx '<asp:Repeater ID="rptHeroSlides"' '</asp:Repeater>'
    if ((Count-Of $hero '<h1 ') -ne 1 -or -not $hero.Contains("<asp:PlaceHolder runat=""server"" Visible='<%# Container.ItemIndex = 0 %>'><h1 ")) { $e.Add('S04 h1 solo sul primo banner') }
    if (-not $hero.Contains("<asp:PlaceHolder runat=""server"" Visible='<%# Container.ItemIndex > 0 %>'><p class=""fw-semibold ks-home-hero-title mb-0"">")) { $e.Add('S04 titolo degli altri banner in p') }
    if ($hero.Contains('fetchpriority=') -or -not $hero.Contains('<%# HeroImageLoadingAttributes(Container.ItemIndex) %>')) { $e.Add('S05 priorita dell''immagine dal server') }
    $side = Get-Between $aspx '<asp:Repeater ID="rptSideBanners"' '</asp:Repeater>'
    foreach ($blk in @($hero, $side)) {
        if ($blk -match "href='<%# ResolveLink" -or $blk -match "src='<%# ResolveHeroSlideImage" -or $blk -match "data-src='<%# ResolveHeroSlideImage") { $e.Add('S06 attributo href/src non codificato') }
    }
    # HOME-BANNER-TARGET-1A: href dell'immagine codificato da BannerMediaOpenTag, quello del pulsante con SafeText.
    if ((Count-Of $hero "href='<%# SafeText(Eval(""LinkUrl"")) %>'") -ne 1 -or -not $hero.Contains('<%# BannerMediaOpenTag(Eval("LinkMode"), Eval("LinkUrl"), Eval("Caption"), "ks-home-hero-media") %>')) { $e.Add('S06 href del banner in alto') }
    # SITE-BANNER-LIGHT-1A: il src passa da HeroImageSrc (copia leggera se valida, altrimenti l'originale), sempre codificato.
    if ((Count-Of $hero " src='<%# SafeText(HeroImageSrc(Eval(""Image""))) %>'") -ne 1) { $e.Add('S06 src del banner in alto') }
    if ((Count-Of $side "href='<%# SafeText(Eval(""LinkUrl"")) %>'") -ne 2) { $e.Add('S06 href dei banner laterali') }
    if ((Count-Of $side " src='<%# SafeText(HeroImageSrc(Eval(""Image""))) %>'") -ne 1 -or (Count-Of $side "data-src=") -ne 0) { $e.Add('S06 src dei banner laterali') }

    $ctl = Get-Between $aspx '<div id="HeroControls" runat="server"' '<!-- /HeroControls -->'
    foreach ($s in @('class="ks-hero-controls"', 'Visible="false"', '<button type="button" class="ks-hero-nav ks-hero-prev" aria-label="Banner precedente">',
                     '<div class="ks-hero-pagination sw-dot-default"></div>', '<button type="button" class="ks-hero-nav ks-hero-next" aria-label="Banner successivo">',
                     '<button type="button" class="ks-hero-toggle" aria-label="Metti in pausa i banner" data-ks-hero-state="running">')) {
        if (-not $ctl.Contains($s)) { $e.Add('S07 barra senza ' + $s) }
    }
    $css = Get-Between $aspx '<style id="ksHomeHeroRotationStyles">' '</style>'
    foreach ($s in @('.ks-home-hero-slider .ks-hero-controls {', 'visibility: hidden;', '.ks-home-hero-slider.swiper-initialized .ks-hero-controls {', 'visibility: visible;',
                     'width: 44px;', 'height: 44px;', 'min-height: 44px;', 'touch-action: manipulation;', '@media (prefers-reduced-motion: reduce)', '@media (forced-colors: active)')) {
        if (-not $css.Contains($s)) { $e.Add('S08 stile senza ' + $s) }
    }
    if ($css -match '!important') { $e.Add('S08 !important non necessario') }
    if (-not $aspx.Contains('js/home-default.js") & "' + $buster + '"')) { $e.Add('S09 sigla dello script non aggiornata') }

    $fn = Get-Between $js 'function initHeroSlider(el) {' "`n  function initHomeSwipers() {"
    if (-not $fn) { $e.Add('S10 initHeroSlider assente') }
    else {
        foreach ($s in @("window.matchMedia('(prefers-reduced-motion: reduce)')", 'enabled: multiple && !reduce', 'delay: 6000', 'disableOnInteraction: true', 'pauseOnMouseEnter: true',
                         'lazyPreloadPrevNext: multiple ? 1 : 0', "prevSlideMessage: 'Banner precedente'", "nextSlideMessage: 'Banner successivo'", "paginationBulletMessage: 'Vai al banner {{index}}'",
                         "if (!swiper || !multiple || el.getAttribute('data-ks-hero-bound') === '1') return;", "el.setAttribute('data-ks-hero-bound', '1');",
                         "swiper.on('touchStart', function (s, e) {", "e.pointerType !== 'mouse'", 'swiper.autoplay.stop();', 'swiper.autoplay.start();',
                         "swiper.on('autoplayStart', sync);", "swiper.on('autoplayStop', sync);", "el.addEventListener('focusin'", "el.addEventListener('focusout'")) {
            if (-not $fn.Contains($s)) { $e.Add('S10 initHeroSlider senza ' + $s) }
        }
        $click = Get-Between $fn "toggle.addEventListener('click'" '});'
        if ($click.Contains('autoplay.resume(') -or -not $click.Contains("if (swiper.autoplay.running) {`n          swiper.autoplay.stop();")) { $e.Add('S11 Pausa senza stop(): il mouse che esce la annullerebbe') }
    }
    $homeSw = Get-Between $js "`n  function initHomeSwipers() {" "qsa('.tf-sw-iconbox')"
    if (-not $homeSw.Contains("qsa('.ks-home-hero-slider').forEach(initHeroSlider);")) { $e.Add('S12 il banner non usa initHeroSlider') }
    return $e
}

$vb = Read-Repo 'Default.aspx.vb'
$aspx = Read-Repo 'Default.aspx'
$js = Read-Repo 'Public/assets/keepstore/js/home-default.js'
$src = @(Test-Source $vb $aspx $js)
Check ($src.Count -eq 0) ('S01-S12 sorgente: ' + ($src -join '; '))
if ($src.Count -eq 0) {
    $mutants = [ordered]@{
        'M01 un solo banner'         = { Test-Source (Mutate $vb 'Return wideSource' 'Return SliceTable(wideSource, 0, 1)' 'M01') $aspx $js }
        'M02 h1 su tutti'            = { Test-Source $vb (Mutate $aspx "Visible='<%# Container.ItemIndex > 0 %>'><p class=""fw-semibold ks-home-hero-title mb-0"">" "Visible='<%# Container.ItemIndex > 0 %>'><h1 class=""fw-semibold ks-home-hero-title mb-0"">" 'M02') $js }
        'M03 href non codificato'    = { Test-Source $vb (Mutate $aspx "href='<%# SafeText(Eval(""LinkUrl"")) %>' class=""tf-btn" "href='<%# Eval(""LinkUrl"") %>' class=""tf-btn" 'M03') $js }
        'M04 pausa con pause()'      = { Test-Source $vb $aspx (Mutate $js '        swiper.autoplay.stop();' '        swiper.autoplay.pause();' 'M04') }
        'M05 tocco ignorato'         = { Test-Source $vb $aspx (Mutate $js "swiper.on('touchStart', function (s, e) {" "swiper.on('touchEnd', function (s, e) {" 'M05') }
        'M06 gestori a ogni init'    = { Test-Source $vb $aspx (Mutate $js "if (!swiper || !multiple || el.getAttribute('data-ks-hero-bound') === '1') return;" 'if (!swiper || !multiple) return;' 'M06') }
        'M07 movimento ridotto'      = { Test-Source $vb $aspx (Mutate $js 'enabled: multiple && !reduce' 'enabled: multiple' 'M07') }
        'M08 senza pausa col mouse' = { Test-Source $vb $aspx (Mutate $js 'pauseOnMouseEnter: true' 'pauseOnMouseEnter: false' 'M08') }
        'M09 barra sempre'           = { Test-Source (Mutate $vb 'HeroControls.Visible = (rptHeroSlides.Items.Count > 1)' 'HeroControls.Visible = True' 'M09') $aspx $js }
    }
    foreach ($name in $mutants.Keys) { Check (@(& $mutants[$name]).Count -gt 0) ('mutante respinto: ' + $name) }
}

# ---- Prove sul LAB ----
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    if (-not (Enter-LabSiteTest)) { Write-Output 'FAIL L00 sito LAB non disponibile o non allineato'; exit 1 }
    $tmp = Join-Path $env:TEMP ('ks-hero-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    function Invoke-Lab([string]$sql, [switch]$Write) {
        $f = Join-Path $tmp 'q.sql'
        [IO.File]::WriteAllText($f, $sql, [Text.Encoding]::ASCII)
        $args2 = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', (Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1'), '-SqlFile', $f)
        if ($Write) { $args2 += '-Write' }
        $out = & powershell.exe @args2 2>&1 | ForEach-Object { [string]$_ }
        if ($LASTEXITCODE -ne 0) { throw ('LAB_SQL_FAILED ' + ($out -join ' | ')) }
        return $out
    }
    # Banner di prova dell'azienda 1, immagini distinte gia presenti in Public/assets/images/banner.
    # Slide attese: i banner visibili della vista nell'ordine del sito; file assente o nome vuoto = immagine predefinita (mai un
    # doppione); due banner con lo stesso file vero = uno solo; al massimo 24.
    $defaultSlide = 'banner-predefinito-1200x560.jpg'
    function Get-ExpectedSlides([int]$companyId) {
        $folder = Join-Path $repoRoot 'Public\assets\images\banner'
        $rows = @(Invoke-Lab ("SELECT CONCAT('R=', TRIM(COALESCE(Immagine, ''))) AS r FROM vbannersito WHERE AziendeId = " + $companyId + ' AND Posizione = 3 AND Visibile = 1 ORDER BY Ordinamento, ID DESC;') | Where-Object { $_ -like 'R=*' })
        $names = New-Object System.Collections.Generic.List[string]
        $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($r in $rows) {
            $name = $r.Substring(2)
            if ($name -ne '' -and (Test-Path -LiteralPath (Join-Path $folder $name) -PathType Leaf)) { if ($seen.Add($name)) { $names.Add($name) } }
            else { $names.Add($defaultSlide) }
        }
        return @($names | Select-Object -First 24)
    }
    $fixtures = @(
        @(900001, 2, 'Banner_HP_305.png', "articoli.aspx?q=ks'hero"),
        @(900002, 13, 'Banner_ITEK_alimentatore_BD650w_1200x560.jpg', 'articoli.aspx?q=kshero2'),
        @(900003, 14, 'Banner_ITEK_alimentatore_GF750w_1200x560.jpg', 'articoli.aspx?q=kshero3'),
        @(900004, 15, 'Banner_PC_ricondizionati_1200x560 copia.png', 'articoli.aspx?q=kshero4'),
        @(900005, 16, 'Banner_PC_ricondizionati_1200x560.png', 'articoli.aspx?q=kshero5'),
        @(900006, 17, 'Banner_PC_ricondizionati_EliteDesk_g3_1200x560.png', 'articoli.aspx?q=kshero6'),
        @(900007, 18, 'Banner_PC_ricondizionati_EliteDesk_g3_2_1200x560.png', 'articoli.aspx?q=kshero7'),
        @(900008, 19, 'Banner_philips_monitor_gaming_1200x560.png', 'articoli.aspx?q=kshero8'),
        # Duplicato di immagine: non diventa una slide. File mancante: slide con l'immagine predefinita.
        @(900009, 20, 'Banner_HP_305.png', 'articoli.aspx?q=kshero9'),
        @(900010, 21, 'Banner_KS_TEST_mancante.png', 'articoli.aspx?q=kshero10')
    )
    $fixtureNames = @($fixtures | Select-Object -First 8 | ForEach-Object { $_[2] })
    $cleanup = 'SET @ks_lab_uuid = ''1167ebae-d0c0-11f1-b348-9c7bef540c10''; SELECT IF(@@server_uuid = @ks_lab_uuid, 1, 1/0) AS lab_ok; DELETE FROM bannerv2 WHERE ID BETWEEN 900001 AND 900010;'
    try {
        $ins = New-Object System.Collections.Generic.List[string]
        foreach ($f in $fixtures) { $ins.Add(("({0}, 1, 3, {1}, 'KSTEST banner {0}', '{2}', '{3}', '_parent')" -f $f[0], $f[1], $f[2], $f[3].Replace("'", "''"))) }
        $null = Invoke-Lab ($cleanup + ' INSERT INTO bannerv2 (ID, AziendeId, Posizione, Ordinamento, Descrizione, Immagine, Link, Target) VALUES ' + ($ins -join ', ') + ';') -Write
        $expected = @(Get-ExpectedSlides 1)
        $expectedOther = @(Get-ExpectedSlides 2)
        # L'attesa calcolata deve contenere le otto immagini di prova nell'ordine, una sola volta, piu la predefinita del file mancante.
        $inOrder = @($expected | Where-Object { $fixtureNames -contains $_ })
        Check ((($inOrder -join ',') -eq ($fixtureNames -join ',')) -and (@($expected | Where-Object { $_ -eq $defaultSlide }).Count -ge 1) -and $expected.Count -ge 10) ('L17 attesa calcolata: ' + $expected.Count + ' slide, ' + (@($expected | Where-Object { $_ -eq $defaultSlide }).Count) + ' con la predefinita')
        $state = @'
(function(){
  var el=document.querySelector('.ks-home-hero-slider');if(!el)return 'none';var s=el.swiper;if(!s)return 'noswiper';
  var names=[].slice.call(el.querySelectorAll('.swiper-slide')).sort(function(a,b){return (+a.getAttribute('data-swiper-slide-index'))-(+b.getAttribute('data-swiper-slide-index'))})
    .map(function(x){var i=x.querySelector('img');return decodeURIComponent((i.getAttribute('src')||'').split('/').pop())});
  var t=el.querySelector('.ks-hero-toggle');
  return JSON.stringify({n:s.slides.length,names:names,real:s.realIndex,run:!!s.autoplay.running,h1:document.querySelectorAll('h1').length,
    h1text:(document.querySelector('h1')||{}).textContent,prio:document.querySelectorAll('img[fetchpriority="high"]').length,
    toggle:t?t.getAttribute('aria-label')+'|'+t.getAttribute('data-ks-hero-state'):'',bound:el.getAttribute('data-ks-hero-bound'),
    ctl:(function(){var c=el.querySelector('.ks-hero-controls');return c?getComputedStyle(c).visibility:'absent'})()});
})()
'@ -replace "`r`n", "`n"
        function Get-State($b) { return ([string](Invoke-KsJs $b $state.Trim()) | ConvertFrom-Json) }
        function Click-El($b, [string]$selector) {
            $pt = [string](Invoke-KsJs $b ("(function(){var e=document.querySelector('" + $selector + "');if(!e)return 'none';e.scrollIntoView({block:'center',behavior:'instant'});var q=e.getBoundingClientRect();return (q.left+q.width/2)+','+(q.top+q.height/2)})()"))
            if (-not ($pt -match '^[0-9.]+,[0-9.]+$')) { return $false }
            $xy = $pt.Split(',')
            foreach ($t in @('mouseMoved', 'mousePressed', 'mouseReleased')) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = [double]$xy[0]; y = [double]$xy[1]; button = $(if ($t -eq 'mouseMoved') { 'none' } else { 'left' }); clickCount = 1 } }
            return $true
        }
        function Leave($b) {
            $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = 2; y = 2; button = 'none' }
            $null = Invoke-KsJs $b '(function(){if(document.activeElement)document.activeElement.blur();return 1})()'
        }
        foreach ($w in $Widths) {
            $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 -Mobile:($w -lt 1000)
            try {
                $null = Invoke-KsCdp $b 'Page.bringToFront' @{}
                $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }
                Open-KsUrl $b $BaseUrl | Out-Null; Start-Sleep -Milliseconds 2500
                $s = Get-State $b
                Check ($s.n -eq $expected.Count -and (($s.names -join ',') -eq ($expected -join ','))) ("L01 $w tutti i banner nell'ordine del gestionale (attesi " + $expected.Count + '): ' + $s.n + ' ' + ($s.names -join ','))
                Check ($s.h1 -eq 1 -and $s.prio -eq 1) ("L02 $w un h1 e una immagine prioritaria: h1=" + $s.h1 + ' prio=' + $s.prio)
                $href = [string](Invoke-KsJs $b "(function(){var a=[].slice.call(document.querySelectorAll('.ks-home-hero-slider a.ks-home-hero-media')).filter(function(x){return x.getAttribute('href').indexOf('ks')>=0&&x.getAttribute('href').indexOf('hero')>0})[0];return a?a.getAttribute('href')+'|'+a.attributes.length:'none'})()")
                Check ($href -match "q=ks'hero\|") ("L03 $w link con apostrofo intatto nell'attributo: " + $href)
                Check ($s.ctl -eq 'visible' -and $s.bound -eq '1') ("L04 $w barra visibile dopo l'avvio e gestori registrati: " + $s.ctl + ' ' + $s.bound)
                $geo = [string](Invoke-KsJs $b "(function(){var r=[].slice.call(document.querySelectorAll('.ks-hero-controls .ks-hero-nav,.ks-hero-controls .ks-hero-toggle')).map(function(x){var q=x.getBoundingClientRect();return Math.round(q.width)+'x'+Math.round(q.height)});var d=[].slice.call(document.querySelectorAll('.ks-hero-pagination .swiper-pagination-bullet')).map(function(x){var q=x.getBoundingClientRect();return Math.round(q.width)+'x'+Math.round(q.height)});var mw=Math.min.apply(null,d.map(function(x){return +x.split('x')[0]})),mh=Math.min.apply(null,d.map(function(x){return +x.split('x')[1]}));return r.join(',')+'|'+d.length+':'+mw+'x'+mh})()")
                $g = $geo.Split('|'); $okNav = (@($g[0].Split(',') | Where-Object { $_ -match '^(\d+)x(\d+)$' -and [int]$Matches[1] -ge 44 -and [int]$Matches[2] -ge 44 }).Count -eq 3)
                Check ($okNav -and $g[1] -match ('^' + $expected.Count + ':(\d+)x(\d+)$') -and [int]$Matches[1] -ge 24 -and [int]$Matches[2] -ge 24) ("L05 $w comandi >= 44 px e un punto per banner >= 24 px (minimo): " + $geo)
                # Titolo degli altri banner uguale al primo (stesso aspetto, tag diverso).
                $sty = [string](Invoke-KsJs $b "(function(){var t=[].slice.call(document.querySelectorAll('.ks-home-hero-slider .ks-home-hero-title'));function k(e){var c=getComputedStyle(e);return [c.fontFamily,c.fontSize,c.fontWeight,c.lineHeight,c.color,c.marginTop,c.marginBottom].join(';')}var a=t.filter(function(e){return e.tagName==='H1'})[0],p=t.filter(function(e){return e.tagName==='P'})[0];return a&&p?(k(a)===k(p)?'same':k(a)+' VS '+k(p)):'missing'})()")
                Check ($sty -eq 'same') ("L06 $w titolo h1 e p con lo stesso aspetto: " + $sty)
                # Avanza da solo (mouse e focus fuori).
                Leave $b; $r0 = (Get-State $b).real; Start-Sleep -Milliseconds 7600; $s = Get-State $b
                Check ($s.run -and $s.real -ne $r0) ("L07 $w avanza da solo: " + $r0 + '->' + $s.real)
                # Pausa: poi mouse e focus fuori, attesa oltre il ritardo: resta fermo (niente falso positivo da hover o focus).
                $null = Click-El $b '.ks-hero-toggle'; Leave $b; $r1 = (Get-State $b).real; Start-Sleep -Milliseconds 7600; $s = Get-State $b
                Check ((-not $s.run) -and $s.real -eq $r1 -and $s.toggle -eq 'Avvia i banner|paused') ("L08 $w Pausa ferma lo scorrimento: run=" + $s.run + ' ' + $r1 + '->' + $s.real + ' ' + $s.toggle)
                # Avvia: riparte.
                $null = Click-El $b '.ks-hero-toggle'; Leave $b; $r2 = (Get-State $b).real; Start-Sleep -Milliseconds 7600; $s = Get-State $b
                Check ($s.run -and $s.real -ne $r2 -and $s.toggle -eq 'Metti in pausa i banner|running') ("L09 $w Avvia riparte: " + $r2 + '->' + $s.real + ' ' + $s.toggle)
                # Freccia successiva: cambia banner e ferma lo scorrimento.
                $r3 = (Get-State $b).real; $null = Click-El $b '.ks-hero-next'; Start-Sleep -Milliseconds 1200; Leave $b; $s = Get-State $b
                Check ($s.real -ne $r3 -and -not $s.run -and $s.toggle -eq 'Avvia i banner|paused') ("L10 $w freccia: cambia e ferma: " + $r3 + '->' + $s.real + ' run=' + $s.run)
                # Resize ripetuti (initHome a ogni resize): un clic su Avvia cambia stato una sola volta.
                foreach ($k in 1..3) { $null = Invoke-KsJs $b "(function(){window.dispatchEvent(new Event('resize'));return 1})()"; Start-Sleep -Milliseconds 400 }
                $null = Click-El $b '.ks-hero-toggle'; Leave $b; Start-Sleep -Milliseconds 300; $s = Get-State $b
                Check ($s.run -and $s.toggle -eq 'Metti in pausa i banner|running') ("L11 $w dopo i resize un clic avvia una volta: run=" + $s.run + ' ' + $s.toggle)
                # Tocco senza trascinamento sul testo del banner (non sul link): ferma.
                if ($w -lt 1000) {
                    $pt = [string](Invoke-KsJs $b "(function(){var e=document.querySelector('.ks-home-hero-slider .swiper-slide-active .ks-home-hero-eyebrow');e.scrollIntoView({block:'center',behavior:'instant'});var q=e.getBoundingClientRect();return (q.left+10)+','+(q.top+q.height/2)})()")
                    $xy = $pt.Split(',')
                    # Liste esplicite: $(...) in PowerShell 5.1 srotola l'array vuoto in $null e quello di un elemento nel solo elemento.
                    $down = New-Object System.Collections.ArrayList; $null = $down.Add(@{ x = [double]$xy[0]; y = [double]$xy[1] })
                    $null = Invoke-KsCdp $b 'Input.dispatchTouchEvent' @{ type = 'touchStart'; touchPoints = $down }
                    $null = Invoke-KsCdp $b 'Input.dispatchTouchEvent' @{ type = 'touchEnd'; touchPoints = (New-Object System.Collections.ArrayList) }
                    Start-Sleep -Milliseconds 300; $s = Get-State $b
                    Check ((-not $s.run) -and $s.toggle -eq 'Avvia i banner|paused') ("L12 $w tocco ferma: run=" + $s.run + ' ' + $s.toggle)
                }
            } finally { Stop-KsBrowser $b }
        }
        # Movimento ridotto: nessun avvio, pulsante su Avvia.
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
        try {
            $null = Invoke-KsCdp $b 'Emulation.setEmulatedMedia' @{ features = @(@{ name = 'prefers-reduced-motion'; value = 'reduce' }) }
            Open-KsUrl $b $BaseUrl | Out-Null; Start-Sleep -Milliseconds 2500; Leave $b
            $r0 = (Get-State $b).real; Start-Sleep -Milliseconds 7600; $s = Get-State $b
            Check ((-not $s.run) -and $s.real -eq $r0 -and $s.toggle -eq 'Avvia i banner|paused') ("L13 movimento ridotto: fermo: run=" + $s.run + ' ' + $s.toggle)
            # Avvia col mouse sopra (nessun gestore del mouse di Swiper in questo caso): all'uscita deve scorrere davvero.
            $null = Click-El $b '.ks-hero-toggle'; Leave $b; $r1 = (Get-State $b).real; Start-Sleep -Milliseconds 7600; $s = Get-State $b
            Check ($s.run -and $s.real -ne $r1 -and $s.toggle -eq 'Metti in pausa i banner|running') ("L16 movimento ridotto, Avvia col mouse sopra poi uscita: scorre: " + $r1 + '->' + $s.real + ' run=' + $s.run)
        } finally { Stop-KsBrowser $b }
        # Altra azienda: nessun banner di prova; la barra c'e solo con piu di un banner.
        $b = Start-KsBrowser -LoopbackHosts @('www.webaffare.it') -Width 1280 -Height 900
        try {
            Open-KsUrl $b $OtherCompanyUrl | Out-Null; Start-Sleep -Milliseconds 2500
            $o = [string](Invoke-KsJs $b "(function(){var el=document.querySelector('.ks-home-hero-slider');return (el?el.querySelectorAll('.swiper-slide').length:0)+'|'+(document.body.innerHTML.indexOf('KSTEST')>=0)+'|'+(document.querySelector('.ks-hero-controls')?'bar':'nobar')+'|'+document.querySelectorAll('h1').length})()")
            Check ($o -eq ([string]$expectedOther.Count + '|false|' + $(if ($expectedOther.Count -gt 1) { 'bar' } else { 'nobar' }) + '|1')) ("L14 azienda 2 isolata, i suoi banner (attesi " + $expectedOther.Count + '): ' + $o)
        } finally { Stop-KsBrowser $b }
    } finally {
        try { $null = Invoke-Lab $cleanup -Write; $left = (Invoke-Lab 'SELECT COUNT(*) AS n FROM bannerv2 WHERE ID BETWEEN 900001 AND 900010;') -join ' '; Check ($left -match 'n\s+0') ('L15 banner di prova cancellati: ' + $left) }
        finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
    }
}

if ($script:failures -gt 0) { Write-Output ('FAILURES=' + $script:failures); exit 1 }
Write-Output 'ALL PASS'
