[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB con presentazioni di prova temporanee nel database del LAB (cancellate alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [int[]]$Widths = @(360, 390, 768, 1280)
)

# HOME-SIDE-BANNERS-1A - i banner laterali della HOME (slideshows_parts, modo full) si vedono interi, con il testo sotto (08/12/2026).
# Prima (stable f99d9e9e): annunci 600x300 tagliati (cover) con il pannello scuro sopra il testo dell'annuncio, misure fisse 540x398,
# pulsante bianco, link normalizzato due volte. Ora: classi proprie (nessuna regola vecchia le raggiunge), immagine intera con le misure
# reali, titolo e descrizione (se diversa dal titolo) sotto, pulsante scuro allineato in basso, focus scuro, stile nella pagina.
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
}
function Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    if (-not $text.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    return $text.Replace($old, $new)
}
function Get-Between([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i)
}
function Count-Of([string]$text, [string]$what) { return ([regex]::Matches($text, [regex]::Escape($what))).Count }

$vbSrc = Read-Repo 'Default.aspx.vb'
$aspxSrc = Read-Repo 'Default.aspx'

# 1. Sorgente.
function Get-SourceFailures([string]$vb, [string]$aspx) {
    $f = New-Object System.Collections.Generic.List[string]
    $side = Get-Between $aspx '<asp:Repeater ID="rptSideBanners"' '</asp:Repeater>'
    if ($side -eq '') { $f.Add('S00 ripetitore laterale assente'); return $f.ToArray() }
    foreach ($old in @('cls-category', 'style-abs', 'hover-img', 'img-box', 'img-style', 'class="content', 'box-sale-wrap', 'ks-home-side-banner', 'width="540"', 'height="398"', 'lazyload', 'data-src', 'text-white', 'btn-line-white', '<h6')) {
        if ($side.Contains($old)) { $f.Add('S01 classe o misura vecchia nel ripetitore: ' + $old) }
    }
    if (-not $side.Contains('<div class="ks-home-side-card">') -or -not $side.Contains('class="ks-home-side-media"') -or -not $side.Contains('<div class="ks-home-side-body">')) { $f.Add('S02 classi nuove assenti') }
    if (-not $side.Contains('<img <%# HeroImageSizeAttributes(Eval("Image")) %> loading="lazy" decoding="async" src=')) { $f.Add('S03 immagine senza misure reali') }
    if ($side.Contains('ResolveLink(') -or (Count-Of $side "href='<%# SafeText(Eval(""LinkUrl"")) %>'") -ne 2) { $f.Add('S04 link calcolato una volta e codificato') }
    if ($side.IndexOf('<div class="ks-home-side-body">') -lt $side.IndexOf('</a>')) { $f.Add('S05 testo dentro o prima del link immagine') }
    if (-not $side.Contains('class="tf-btn btn-line ks-home-side-cta"')) { $f.Add('S06 pulsante non scuro') }
    $css = Get-Between $aspx '<style id="ksHomeSideBannerStyles">' '</style>'
    foreach ($s in @('.ks-home-side-media img {', 'height: auto;', 'img.ks-home-hero-img-unsized { aspect-ratio: 2 / 1;', 'margin-top: auto;', 'outline: 3px solid #1d2733;', 'outline-offset: -3px;')) {
        if (-not $css.Contains($s)) { $f.Add('S07 stile senza ' + $s) }
    }
    if ($css -match 'object-fit:\s*cover' -or $css -match 'position:\s*absolute') { $f.Add('S08 stile che taglia o sovrappone') }
    $prep = Get-Between $vb 'Private Function PrepareSideBannerRows(' 'End Function'
    if (-not $prep.Contains('If String.Equals(description, title, StringComparison.OrdinalIgnoreCase) Then description = String.Empty')) { $f.Add('S09 descrizione uguale al titolo non tolta') }
    return $f.ToArray()
}
$srcFail = @(Get-SourceFailures $vbSrc $aspxSrc)
Check ($srcFail.Count -eq 0) ('S01-S09 sorgente: ' + ($srcFail -join '; '))
if ($srcFail.Count -eq 0) {
    $mutants = @(
        @('M1 classe vecchia sulla scheda', $vbSrc, (Mutate $aspxSrc '<div class="ks-home-side-card">' '<div class="ks-home-side-card ks-home-side-banner">' 'M1')),
        @('M2 cover', $vbSrc, (Mutate $aspxSrc '.ks-home-side-media img {' '.ks-home-side-media img { object-fit: cover;' 'M2')),
        @('M3 pannello assoluto', $vbSrc, (Mutate $aspxSrc '.ks-home-side-body {' '.ks-home-side-body { position: absolute;' 'M3')),
        @('M4 pulsante bianco', $vbSrc, (Mutate $aspxSrc 'class="tf-btn btn-line ks-home-side-cta"' 'class="tf-btn btn-line-white text-white ks-home-side-cta"' 'M4')),
        @('M5 doppione della descrizione', (Mutate $vbSrc 'If String.Equals(description, title, StringComparison.OrdinalIgnoreCase) Then description = String.Empty' '' 'M5'), $aspxSrc),
        @('M6 ResolveLink rimesso', $vbSrc, (Mutate $aspxSrc "<a href='<%# SafeText(Eval(""LinkUrl"")) %>' class=""ks-home-side-media""" "<a href='<%# SafeText(ResolveLink(Eval(""LinkUrl""), ""articoli.aspx"")) %>' class=""ks-home-side-media""" 'M6'))
    )
    foreach ($m in $mutants) { Check (@(Get-SourceFailures $m[1] $m[2]).Count -gt 0) ('MUT_' + $m[0] + ' mutazione sorgente non rilevata') }
}

# 2. LAB: presentazione di prova dell'azienda 1 (il banner in alto reale resta), poi una sola parte.
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    if (-not (Enter-LabSiteTest)) { Write-Output 'FAIL L00 sito LAB non disponibile o non allineato'; exit 1 }
    $tmp = Join-Path $env:TEMP ('ks-side-' + [guid]::NewGuid().ToString('N'))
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
    $cleanup = 'SET @ks_lab_uuid = ''1167ebae-d0c0-11f1-b348-9c7bef540c10''; SELECT IF(@@server_uuid = @ks_lab_uuid, 1, 1/0) AS lab_ok; DELETE FROM slideshows_parts WHERE id BETWEEN 900001 AND 900004; DELETE FROM slideshows WHERE id = 900001;'
    $longTitle = 'KSSIDEDUE' + ('X' * 70)
    $probe = @'
(async function(){
  var cards=[].slice.call(document.querySelectorAll('.ks-home-side-promos .ks-home-side-card'));
  var shift=0;
  await new Promise(function(r){try{new PerformanceObserver(function(l){l.getEntries().forEach(function(e){if((e.sources||[]).some(function(s){return s.node&&s.node.closest&&s.node.closest('.ks-home-side-promos')}))shift+=e.value})}).observe({type:'layout-shift',buffered:true})}catch(x){}setTimeout(r,600)});
  function R(e){var q=e.getBoundingClientRect();return {l:q.left,t:q.top,r:q.right,b:q.bottom,w:q.width,h:q.height}}
  function inside(a,b){return a.l>=b.l-1&&a.r<=b.r+1&&a.t>=b.t-1&&a.b<=b.b+1}
  var out=cards.map(function(c){
    var a=c.querySelector('.ks-home-side-media'),i=a.querySelector('img'),body=c.querySelector('.ks-home-side-body'),cta=c.querySelector('.ks-home-side-cta'),t=c.querySelector('.ks-home-side-title'),d=c.querySelector('.ks-home-side-copy');
    var rc=R(c),ra=R(a),ri=R(i),rb=R(body),rt=R(cta),cs=getComputedStyle(cta);
    var nat=i.naturalWidth/i.naturalHeight, shown=ri.w/ri.h;
    var clip=false;for(var p=i;p&&p!==c.parentNode;p=p.parentNode){var s=getComputedStyle(p);if(s.transform!=='none'&&p===i)clip=true}
    return {ratio:Math.abs(shown-nat)/nat<0.02,nat:i.naturalWidth+'x'+i.naturalHeight,shown:Math.round(ri.w)+'x'+Math.round(ri.h),
      nest:inside(ri,ra)&&inside(ra,rc),below:rb.t>=ri.b-1,ctaIn:inside(rt,rc),ctaBottom:Math.round(rt.b),transform:clip,
      color:cs.color,title:t?t.textContent.trim():'',copy:d?d.textContent.trim():'',fit:getComputedStyle(i).objectFit};
  });
  var pr=document.querySelector('.ks-home-side-promos');
  return JSON.stringify({n:cards.length,cards:out,shift:Math.round(shift*10000)/10000,hscroll:document.documentElement.scrollWidth>window.innerWidth+1,
    promosW:pr?Math.round(pr.getBoundingClientRect().width):0,cardW:cards[0]?Math.round(cards[0].getBoundingClientRect().width):0});
})()
'@ -replace "`r`n", "`n"
    function Get-Probe($b) { return ([string](Invoke-KsJs $b $probe.Trim()) | ConvertFrom-Json) }
    function Test-Cta($b, [int]$k) {
        # Il pulsante deve essere colpibile (puntatore) e, dalla tastiera, avere il contorno scuro da 3 px.
        $hit = [string](Invoke-KsJs $b ("(function(){var c=document.querySelectorAll('.ks-home-side-card .ks-home-side-cta')[" + $k + "];c.scrollIntoView({block:'center',behavior:'instant'});var q=c.getBoundingClientRect(),h=document.elementFromPoint(q.left+q.width/2,q.top+q.height/2);document.querySelectorAll('.ks-home-side-card .ks-home-side-media')[" + $k + "].focus();return (!!h&&(h===c||c.contains(h)))+''})()"))
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyDown'; key = 'Tab'; code = 'Tab'; windowsVirtualKeyCode = 9 }
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = 'Tab'; code = 'Tab'; windowsVirtualKeyCode = 9 }
        # styles.css: a { transition: all 0.3s }: il contorno cresce in 0,3 s.
        Start-Sleep -Milliseconds 500
        $focus = [string](Invoke-KsJs $b ("(function(){var c=document.querySelectorAll('.ks-home-side-card .ks-home-side-cta')[" + $k + "],s=getComputedStyle(c);return (document.activeElement===c)+'|'+s.outlineStyle+'|'+s.outlineWidth+'|'+s.outlineColor})()"))
        return @($hit, $focus)
    }
    try {
        $null = Invoke-Lab ($cleanup + " INSERT INTO slideshows (id, aziendeId, placeholder, titolo, descrizione, abilitato) VALUES (900001, 1, 'DefaultPage', '', 'KSSIDE descrizione comune', 1);" +
            " INSERT INTO slideshows_parts (id, slideshowid, caption, image, link, orderPosition) VALUES (900001, 900001, 'KSSIDE uno', 'Banner_SAMSUNG_Odyssey_G5_600x300.png', 'articoli.aspx?q=ksside1', 1)," +
            " (900002, 900001, '" + $longTitle + "', 'banner-3.jpg', 'articoli.aspx?q=ksside2', 2);") -Write
        foreach ($w in $Widths) {
            $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 -Mobile:($w -lt 1000)
            try {
                Open-KsUrl $b $BaseUrl | Out-Null; Start-Sleep -Milliseconds 2000
                $null = Invoke-KsJs $b "(function(){var e=document.querySelector('.ks-home-side-promos');if(e)e.scrollIntoView({block:'center',behavior:'instant'});return 1})()"; Start-Sleep -Milliseconds 1500
                $p = Get-Probe $b
                Check ($p.n -eq 2) ("L01 $w due laterali: " + $p.n)
                if ($p.n -eq 2) {
                    foreach ($k in 0, 1) {
                        $c = $p.cards[$k]
                        Check ($c.ratio -and $c.fit -ne 'cover' -and -not $c.transform) ("L02 $w immagine $k intera: naturale " + $c.nat + ' mostrata ' + $c.shown + ' fit ' + $c.fit)
                        Check ($c.nest -and $c.below -and $c.ctaIn) ("L03 $w immagine nel link, link nella scheda, testo sotto " + $k)
                        Check ($c.color -ne 'rgb(255, 255, 255)') ("L04 $w pulsante non bianco " + $k + ': ' + $c.color)
                        Check ($c.copy -eq 'KSSIDE descrizione comune') ("L05 $w descrizione diversa dal titolo mostrata " + $k + ': ' + $c.copy)
                        $t = Test-Cta $b $k
                        Check ($t[0] -eq 'true') ("L06 $w pulsante colpibile " + $k)
                        Check ($t[1] -match '^true\|solid\|3px\|rgb\(29, 39, 51\)$') ("L07 $w focus da tastiera scuro " + $k + ': ' + $t[1])
                    }
                    Check ($p.cards[1].title -eq $longTitle) ("L08 $w titolo lungo intero nel testo: " + $p.cards[1].title.Length)
                    if ($w -ge 576) { Check ([Math]::Abs($p.cards[0].ctaBottom - $p.cards[1].ctaBottom) -le 1) ("L09 $w pulsanti allineati in basso: " + $p.cards[0].ctaBottom + ' ' + $p.cards[1].ctaBottom) }
                }
                Check (-not $p.hscroll) ("L10 $w nessuno scorrimento orizzontale")
                Check ($p.shift -lt 0.01) ("L11 $w spostamento del layout dei laterali: " + $p.shift)
            } finally { Stop-KsBrowser $b }
        }
        # Una sola parte, senza didascalia: titolo = descrizione della presentazione, descrizione non ripetuta; mezza larghezza da 576 px.
        $null = Invoke-Lab ($cleanup + " INSERT INTO slideshows (id, aziendeId, placeholder, titolo, descrizione, abilitato) VALUES (900001, 1, 'DefaultPage', '', 'KSSIDE descrizione comune', 1);" +
            " INSERT INTO slideshows_parts (id, slideshowid, caption, image, link, orderPosition) VALUES (900003, 900001, NULL, 'Banner_SAMSUNG_Odyssey_G5_600x300.png', 'articoli.aspx?q=ksside3', 1);") -Write
        foreach ($w in @(390, 1280)) {
            $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 -Mobile:($w -lt 1000)
            try {
                Open-KsUrl $b $BaseUrl | Out-Null; Start-Sleep -Milliseconds 2000
                $p = Get-Probe $b
                Check ($p.n -eq 1 -and $p.cards[0].title -eq 'KSSIDE descrizione comune' -and $p.cards[0].copy -eq '') ("L12 $w un laterale, descrizione non ripetuta: " + $p.n + ' ' + $(if ($p.n -ge 1) { $p.cards[0].copy } else { '' }))
                if ($p.n -eq 1) {
                    Check ($p.cards[0].ratio) ("L13 $w laterale singolo intero: " + $p.cards[0].shown)
                    if ($w -ge 576) { Check ($p.cardW -le [Math]::Ceiling($p.promosW / 2)) ("L14 $w laterale singolo a mezza larghezza: " + $p.cardW + ' di ' + $p.promosW) }
                }
            } finally { Stop-KsBrowser $b }
        }
    }
    finally {
        $null = Invoke-Lab $cleanup -Write
        $left = @(Invoke-Lab 'SELECT (SELECT COUNT(*) FROM slideshows_parts WHERE id BETWEEN 900001 AND 900004) + (SELECT COUNT(*) FROM slideshows WHERE id = 900001) AS n;')
        Check (($left -join ' ') -match '\b0\s*$') ('L15 dati di prova cancellati: ' + ($left -join ' '))
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failures.Count -gt 0) {
    foreach ($f in $failures) { Write-Output ('FAIL ' + $f) }
    Write-Output ('HOME_SIDE_BANNERS_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    exit 1
}
Write-Output ('HOME_SIDE_BANNERS_PASS checks=' + $passes)
exit 0
