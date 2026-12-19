[CmdletBinding()]
param([switch]$SkipMutants, [switch]$Red, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# SITE-CATALOG-IMAGES-LIGHT-1A. Prova HTTP sul sito LAB (https, 127.0.0.1, porta 18843) delle foto leggere del catalogo:
# la scheda usa la copia ridotta (600 px) servita da product-card-image.ashx, la seconda foto non si scarica finche il mouse non passa,
# il gestore rifiuta ogni nome non semplice (404), rimanda all'originale (302) le foto piccole, enormi o occupate, tiene una sola copia per
# foto in App_Data\ProductCardImages e da immutable solo se la versione richiesta e quella del file. Foto di prova sintetiche copiate nella
# cartella delle foto del LAB e tolte alla fine; nessuna scrittura sul database. -Red non copia i file del repo (test rosso prima del codice).
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($SitePath -notmatch '^C:\\Temp\\KeepStoreRegOrderLab-[0-9]+\\site$') { Write-Host 'CARD_IMAGES FAIL: il sito di prova deve essere quello del LAB'; exit 1 }
$files = @('product-card-image.ashx', 'App_Code\ProductCardImage.vb', 'Public\ui\controls\ProductCard.ascx', 'Public\ui\controls\ProductCard.ascx.vb',
    'articoli.aspx', 'articoli.aspx.vb', 'Public\assets\keepstore\js\catalog-ui.js')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
Add-Type -AssemblyName System.Drawing
$repoBytes = @{}; $origBytes = @{}
foreach ($f in $files) {
    $rp = Join-Path $root $f; $sp = Join-Path $SitePath $f
    $repoBytes[$f] = if (Test-Path -LiteralPath $rp) { [IO.File]::ReadAllBytes($rp) } else { $null }
    $origBytes[$f] = if (Test-Path -LiteralPath $sp) { [IO.File]::ReadAllBytes($sp) } else { $null }
}
function Get-Text([byte[]]$bytes) { if ($null -eq $bytes) { return '' }; $o = 0; if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $o = 3 }; return $utf8.GetString($bytes, $o, $bytes.Length - $o) }
. (Join-Path $root 'Tools\KeepStoreLabSiteHttp.ps1')
$jar = Join-Path $tmp 'anon.txt'
$imgDir = Join-Path $SitePath 'Public\assets\images\articoli'
$cacheDir = Join-Path $SitePath 'App_Data\ProductCardImages'
$copied = New-Object Collections.Generic.List[string]
$exit = 0

function Wait-Site {
    $ok = 0
    for ($i = 0; $i -lt 80; $i++) {
        $st = 0; try { $st = (Invoke-Http '/privacy.aspx' (Join-Path $tmp 'wait.txt')).Status } catch { $st = 0 }
        if ($st -eq 200) { $ok++; if ($ok -ge 2) { return } } else { $ok = 0 }
        Start-Sleep -Seconds 3
    }
    throw 'SITE_NOT_BACK'
}
function Set-SiteFile([string]$f, $bytes) {
    $sp = Join-Path $SitePath $f
    if ($null -eq $bytes) { if (Test-Path -LiteralPath $sp) { Remove-Item -LiteralPath $sp -Force } } else { [IO.File]::WriteAllBytes($sp, $bytes) }
}
function Clear-CardCache { if (Test-Path -LiteralPath $cacheDir) { Remove-Item -LiteralPath $cacheDir -Recurse -Force } }
function Deploy-Repo { if ($Red) { return }; foreach ($f in $files) { if ($null -ne $repoBytes[$f]) { Set-SiteFile $f $repoBytes[$f] } }; Clear-CardCache; Start-Sleep -Seconds 3; Wait-Site }
function Restore-Site { foreach ($f in $files) { Set-SiteFile $f $origBytes[$f] }; Start-Sleep -Seconds 3; Wait-Site }
function Set-Mutant([string]$f, [string]$find, [string]$repl) {
    $text = Get-Text $repoBytes[$f]
    if (-not $text.Contains($find)) { throw ('MUTANT_ANCHOR_MISSING ' + $f) }
    $bom = ($repoBytes[$f].Length -ge 3 -and $repoBytes[$f][0] -eq 0xEF)
    [IO.File]::WriteAllText((Join-Path $SitePath $f), $text.Replace($find, $repl), (New-Object Text.UTF8Encoding($bom)))
    Clear-CardCache; Start-Sleep -Seconds 3; Wait-Site
}

# GET binario: stato, intestazioni, byte, Location
function Get-Raw([string]$path) {
    $out = Join-Path $tmp ('r' + [Guid]::NewGuid().ToString('N') + '.bin'); $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt')
    $w = (& curl.exe --noproxy '*' -s --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' -D $hdr -o $out -w '%{http_code}' ($base + $path)) -join ''
    $h = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
    $b = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllBytes($out) } else { [byte[]]@() }
    $loc = ''; $m = [regex]::Match($h, '(?im)^Location:\s*(\S+)'); if ($m.Success) { $loc = $m.Groups[1].Value }
    $cc = ''; $m = [regex]::Match($h, '(?im)^Cache-Control:\s*([^\r\n]+)'); if ($m.Success) { $cc = $m.Groups[1].Value }
    $ct = ''; $m = [regex]::Match($h, '(?im)^Content-Type:\s*([^\r\n;]+)'); if ($m.Success) { $ct = $m.Groups[1].Value.Trim() }
    return [pscustomobject]@{ Status = [int]$w; Headers = $h; Bytes = $b; Location = $loc; CacheControl = $cc; Type = $ct }
}
function Get-ImageSize([byte[]]$bytes) {
    try { $ms = New-Object IO.MemoryStream(, $bytes); $img = [Drawing.Image]::FromStream($ms); $s = @($img.Width, $img.Height); $img.Dispose(); $ms.Dispose(); return $s } catch { return @(0, 0) }
}
function Get-Pixel([byte[]]$bytes, [int]$x, [int]$y) {
    $ms = New-Object IO.MemoryStream(, $bytes); $bmp = New-Object Drawing.Bitmap($ms); $c = $bmp.GetPixel($x, $y); $bmp.Dispose(); $ms.Dispose(); return $c
}
function Get-Version([string]$name) { $fi = New-Object IO.FileInfo((Join-Path $imgDir $name)); return ($fi.Length.ToString() + '-' + $fi.LastWriteTimeUtc.Ticks.ToString()) }
function Get-CardPath([string]$name, [string]$v) { return '/product-card-image.ashx?f=' + [Uri]::EscapeDataString($name) + '&v=' + $v }
function Get-Copies { if (-not (Test-Path -LiteralPath $cacheDir)) { return @() }; return @(Get-ChildItem -LiteralPath $cacheDir -File) }

# foto sintetiche: rumore colorato (comprime male come una foto vera)
function New-Fixture([string]$name, [int]$w, [int]$h, [string]$kind, [int]$seed) {
    $fmt = if ($kind -eq 'png' -or $kind -eq 'pngclear') { [Drawing.Imaging.PixelFormat]::Format32bppArgb } else { [Drawing.Imaging.PixelFormat]::Format24bppRgb }
    $bmp = New-Object Drawing.Bitmap($w, $h, $fmt)
    $g = [Drawing.Graphics]::FromImage($bmp)
    if ($kind -eq 'pngclear') { $g.Clear([Drawing.Color]::Transparent) } else {
        $rnd = New-Object Random($seed)
        $g.Clear([Drawing.Color]::FromArgb(255, 200, 120, 40))
        for ($i = 0; $i -lt 400; $i++) {
            $br = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(255, $rnd.Next(256), $rnd.Next(256), $rnd.Next(256)))
            $g.FillEllipse($br, $rnd.Next($w), $rnd.Next($h), 10 + $rnd.Next([Math]::Max(11, [int]($w / 4))), 10 + $rnd.Next([Math]::Max(11, [int]($h / 4)))); $br.Dispose()
        }
        if ($kind -eq 'png') { $g.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceCopy; $tb = New-Object Drawing.SolidBrush([Drawing.Color]::Transparent); $g.FillRectangle($tb, 0, 0, 50, 50); $tb.Dispose() }
    }
    $g.Dispose()
    if ($kind -eq 'exif6') {
        $pi = [Runtime.Serialization.FormatterServices]::GetUninitializedObject([Drawing.Imaging.PropertyItem])
        $pi.Id = 0x0112; $pi.Type = 3; $pi.Len = 2; $pi.Value = [byte[]](6, 0)
        $bmp.SetPropertyItem($pi)
    }
    $path = Join-Path $imgDir $name
    if ($kind -like 'png*') { $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Png) } else { $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Jpeg) }
    $bmp.Dispose()
    if (-not $copied.Contains($path)) { $copied.Add($path) }
}

try {
    $uni = 'KS_TEST_' + [char]0x00E9 + '.jpg'
    New-Fixture 'KS_TEST_BIG.jpg' 2000 2000 'jpg' 1
    New-Fixture 'KS_TEST_PNG.png' 1600 1200 'png' 2
    New-Fixture 'KS_TEST_EXIF6.jpg' 1200 800 'exif6' 3
    New-Fixture 'KS_TEST_SMALL.jpg' 300 300 'jpg' 4
    New-Fixture 'KS_TEST_HUGE.png' 5000 5000 'pngclear' 5
    New-Fixture 'KS_TEST_PAR.jpg' 2000 2000 'jpg' 6
    New-Fixture $uni 1000 1000 'jpg' 7
    Deploy-Repo

    Write-Host '== pagina del catalogo (prodotto vero ITPSEBS650)'
    $page = Invoke-Http '/articoli.aspx?q=ITPSEBS650' $jar
    $cover = [regex]::Match($page.Body, '<img class="img-product[^"]*"[^>]*>').Value
    $hover = [regex]::Match($page.Body, '<img class="img-hover[^"]*"[^>]*>').Value
    $coverSrc = [Net.WebUtility]::HtmlDecode([regex]::Match($cover, '\ssrc="([^"]*)"').Groups[1].Value)
    $hoverSrc = [Net.WebUtility]::HtmlDecode([regex]::Match($hover, '\ssrc="([^"]*)"').Groups[1].Value)
    $hoverFull = [Net.WebUtility]::HtmlDecode([regex]::Match($hover, 'data-ks-hover-full="([^"]*)"').Groups[1].Value)
    $want1 = Get-CardPath 'ALIMENTATORE_ITEK_ITPSEBS650_1.jpg' (Get-Version 'ALIMENTATORE_ITEK_ITPSEBS650_1.jpg')
    $want2 = Get-CardPath 'ALIMENTATORE_ITEK_ITPSEBS650_2.jpg' (Get-Version 'ALIMENTATORE_ITEK_ITPSEBS650_2.jpg')
    Check ($page.Status -eq 200) 'catalogo 200'
    Check ($coverSrc -eq $want1) ('copertina sulla copia ridotta (' + $coverSrc + ')')
    Check ($hoverSrc -eq $coverSrc) 'seconda foto: src = copertina (nessun byte in piu)'
    Check ($hoverFull -eq $want2) 'seconda foto ridotta solo in data-ks-hover-full'
    Check ($cover.Contains('decoding="async"') -and -not $cover.Contains('loading="lazy"')) 'prima scheda: decodifica asincrona, non differita'
    Check ($hover.Contains('loading="lazy"')) 'seconda foto differita'

    Write-Host '== gestore: copia ridotta, cache, versione'
    $origLen = (Get-Item -LiteralPath (Join-Path $imgDir 'ALIMENTATORE_ITEK_ITPSEBS650_1.jpg')).Length
    $r1 = Get-Raw $want1
    $s1 = Get-ImageSize $r1.Bytes
    Check ($r1.Status -eq 200 -and $r1.Type -eq 'image/jpeg') ('copertina 200 image/jpeg (' + $r1.Status + ' ' + $r1.Type + ')')
    Check ([Math]::Max($s1[0], $s1[1]) -eq 600) ('lato lungo 600 (' + $s1[0] + 'x' + $s1[1] + ')')
    Check ($r1.Status -eq 200 -and $r1.Bytes.Length -gt 1000 -and $r1.Bytes.Length * 4 -le $origLen) ('peso <= 25% dell originale (' + $r1.Bytes.Length + ' su ' + $origLen + ')')
    Check ($r1.CacheControl -match 'immutable' -and $r1.CacheControl -match 'max-age=31536000') ('versione giusta: immutable (' + $r1.CacheControl + ')')
    $c1 = @(Get-Copies)
    Check ($c1.Count -eq 1) ('una copia su disco (' + $c1.Count + ')')
    $t1 = if ($c1.Count -gt 0) { $c1[0].LastWriteTimeUtc } else { [DateTime]::MinValue }
    Start-Sleep -Milliseconds 1200
    $r2 = Get-Raw $want1
    $c2 = @(Get-Copies)
    Check ($r2.Status -eq 200 -and [Convert]::ToBase64String($r2.Bytes) -eq [Convert]::ToBase64String($r1.Bytes)) 'seconda richiesta: stessi byte'
    Check ($c2.Count -eq 1 -and $c2[0].LastWriteTimeUtc -eq $t1) 'seconda richiesta letta dalla copia (non ridotta di nuovo)'
    $r3 = Get-Raw (Get-CardPath 'ALIMENTATORE_ITEK_ITPSEBS650_1.jpg' '1-1')
    Check ($r3.Status -eq 200 -and $r3.CacheControl -notmatch 'immutable' -and $r3.CacheControl -match 'max-age=300') ('versione vecchia: stessi byte senza immutable (' + $r3.Status + ' ' + $r3.CacheControl + ')')
    Check (@(Get-Copies).Count -eq 1) 'versione inventata: nessuna nuova copia'

    Write-Host '== foto di prova'
    $png = Get-Raw (Get-CardPath 'KS_TEST_PNG.png' (Get-Version 'KS_TEST_PNG.png'))
    $ps = Get-ImageSize $png.Bytes
    Check ($png.Status -eq 200 -and $ps[0] -eq 600 -and $ps[1] -eq 450) ('PNG 1600x1200 -> 600x450 (' + $ps[0] + 'x' + $ps[1] + ')')
    if ($png.Status -eq 200) { $px = Get-Pixel $png.Bytes 2 2; Check ($px.R -gt 240 -and $px.G -gt 240 -and $px.B -gt 240) 'trasparenza su fondo bianco' }
    $ex = Get-Raw (Get-CardPath 'KS_TEST_EXIF6.jpg' (Get-Version 'KS_TEST_EXIF6.jpg'))
    $es = Get-ImageSize $ex.Bytes
    Check ($ex.Status -eq 200 -and $es[0] -eq 400 -and $es[1] -eq 600) ('EXIF orientamento 6 applicato: 1200x800 -> 400x600 (' + $es[0] + 'x' + $es[1] + ')')
    $sm = Get-Raw (Get-CardPath 'KS_TEST_SMALL.jpg' (Get-Version 'KS_TEST_SMALL.jpg'))
    Check ($sm.Status -eq 302 -and $sm.Location -match '/Public/assets/images/articoli/KS_TEST_SMALL\.jpg$' -and $sm.CacheControl -match 'no-store') ('foto piccola: 302 all originale (' + $sm.Status + ' ' + $sm.Location + ')')
    $hg = Get-Raw (Get-CardPath 'KS_TEST_HUGE.png' (Get-Version 'KS_TEST_HUGE.png'))
    Check ($hg.Status -eq 302 -and $hg.CacheControl -match 'no-store') ('5000x5000 (25 MP): 302 senza decodifica (' + $hg.Status + ')')

    Write-Host '== nomi rifiutati'
    $bad = @('..%2Fweb.config', '%2e%2e%5Cweb.config', '..%5C..%5Cweb.config', 'sub%2FKS_TEST_BIG.jpg', 'sub%5CKS_TEST_BIG.jpg', 'CON.jpg', 'KS_TEST_BIG.jpg%3Astream',
        'KS_TEST_BIG.jpg.', 'x.svg', 'default.aspx', [Uri]::EscapeDataString($uni), 'KS_TEST_MISSING.jpg', '', 'KS_TEST_BIG.jpg%252e', 'C%3A%5Cwindows%5Cwin.ini')
    foreach ($b in $bad) {
        $r = Get-Raw ('/product-card-image.ashx?f=' + $b + '&v=1-1')
        Check ($r.Status -eq 404 -and $r.CacheControl -match 'no-store') ('404 no-store: f=' + $b + ' (' + $r.Status + ')')
    }
    $nf = Get-Raw '/product-card-image.ashx'
    Check ($nf.Status -eq 404) 'senza parametri: 404'

    Write-Host '== sovrascrittura della foto (il gestionale usa lo stesso nome)'
    $vA = Get-Version 'KS_TEST_BIG.jpg'
    $a = Get-Raw (Get-CardPath 'KS_TEST_BIG.jpg' $vA)
    New-Fixture 'KS_TEST_BIG.jpg' 2000 2000 'jpg' 99
    [IO.File]::SetLastWriteTimeUtc((Join-Path $imgDir 'KS_TEST_BIG.jpg'), [DateTime]::UtcNow.AddMinutes(5))
    $vB = Get-Version 'KS_TEST_BIG.jpg'
    $b2 = Get-Raw (Get-CardPath 'KS_TEST_BIG.jpg' $vB)
    $a2 = Get-Raw (Get-CardPath 'KS_TEST_BIG.jpg' $vA)
    Check ($vA -ne $vB) 'nuova versione dopo la sovrascrittura'
    Check ($a.Status -eq 200 -and $b2.Status -eq 200 -and [Convert]::ToBase64String($a.Bytes) -ne [Convert]::ToBase64String($b2.Bytes)) 'nuova versione: foto nuova'
    Check ($a2.Status -eq 200 -and [Convert]::ToBase64String($a2.Bytes) -eq [Convert]::ToBase64String($b2.Bytes) -and $a2.CacheControl -notmatch 'immutable') 'URL vecchia: foto nuova, senza immutable'
    $names = @(Get-Copies | ForEach-Object { $_.Name.Split('-')[0] })
    Check (($names | Group-Object | Where-Object { $_.Count -gt 1 }) -eq $null) 'una sola copia per foto (la vecchia e cancellata)'

    Write-Host '== richieste contemporanee sulla stessa foto nuova'
    $pp = Get-CardPath 'KS_TEST_PAR.jpg' (Get-Version 'KS_TEST_PAR.jpg')
    $pa = @('--noproxy', '*', '-s', '--parallel', '--parallel-immediate', '--parallel-max', '8', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-w', '%{http_code}\n')
    for ($i = 0; $i -lt 6; $i++) { $pa += @('-o', (Join-Path $tmp ('par' + $i + '.bin')), ($base + $pp)) }
    $codes = @((& curl.exe @pa) | Where-Object { $_ -match '^\d{3}$' })
    Check ($codes.Count -eq 6 -and @($codes | Where-Object { $_ -ne '200' -and $_ -ne '302' }).Count -eq 0 -and @($codes | Where-Object { $_ -eq '200' }).Count -ge 1) ('6 richieste: solo 200 o 302, almeno un 200 (' + ($codes -join ',') + ')')
    Check (@(Get-Copies | Where-Object { $_.Name -like '*.tmp' }).Count -eq 0) 'nessun file temporaneo rimasto'

    Write-Host '== pin sul codice'
    $vb = Get-Text $repoBytes['App_Code\ProductCardImage.vb']
    $js = Get-Text $repoBytes['Public\assets\keepstore\js\catalog-ui.js']
    $aspx = Get-Text $repoBytes['articoli.aspx']
    Check ($vb -ne '' -and $vb -notmatch 'IRequiresSessionState') 'il gestore non blocca la sessione'
    Check ($vb.Contains('Monitor.TryEnter')) 'una riduzione alla volta, senza attesa'
    Check ($js.Contains('data-ks-hover-full') -and $js.Contains('pointerover')) 'catalog-ui.js carica la seconda foto al passaggio del mouse'
    Check (-not $aspx.Contains('catalog-ui.js") %>?v=20261204-catalog-list-ux-2b')) 'cache-buster di catalog-ui.js aggiornato'

    if (-not $SkipMutants -and -not $Red) {
        Write-Host '== mutazioni'
        $killed = 0
        $mutants = @(
            @{ Id = 'M1 validatore senza limite ASCII'; File = 'App_Code\ProductCardImage.vb'; Find = 'If AscW(ch) > 126 Then Return ""'; Repl = 'If AscW(ch) > 65535 Then Return ""'; Probe = { (Get-Raw ('/product-card-image.ashx?f=' + [Uri]::EscapeDataString($uni) + '&v=1-1')).Status -ne 404 } },
            @{ Id = 'M2 immutable senza confronto della versione'; File = 'App_Code\ProductCardImage.vb'; Find = 'Dim current As Boolean = String.Equals(requested, version, StringComparison.Ordinal)'; Repl = 'Dim current As Boolean = True'; Probe = { (Get-Raw (Get-CardPath 'ALIMENTATORE_ITEK_ITPSEBS650_1.jpg' '1-1')).CacheControl -match 'immutable' } },
            @{ Id = 'M3 nessun tetto ai pixel'; File = 'App_Code\ProductCardImage.vb'; Find = 'CLng(w) * CLng(h) > MaxPixels'; Repl = 'CLng(w) * CLng(h) > 0L AndAlso False'; Probe = { (Get-Raw (Get-CardPath 'KS_TEST_HUGE.png' (Get-Version 'KS_TEST_HUGE.png'))).Status -eq 200 } },
            @{ Id = 'M4 seconda foto scaricata subito'; File = 'Public\ui\controls\ProductCard.ascx'; Find = 'class="img-hover" src="<%= SafeImageUrl %>"'; Repl = 'class="img-hover" src="<%= SafeHoverImageUrl %>"'; Probe = { $p = (Invoke-Http '/articoli.aspx?q=ITPSEBS650' $jar).Body; $h = [regex]::Match($p, '<img class="img-hover[^"]*"[^>]*>').Value; -not $h.Contains($want1.Replace('&', '&amp;')) } }
        )
        foreach ($m in $mutants) {
            try {
                Set-Mutant $m.File $m.Find $m.Repl
                $dead = $false; try { $dead = [bool](& $m.Probe) } catch { $dead = $true }
                if ($dead) { $killed++; Write-Host ('  ok   mutante ' + $m.Id + ' ucciso') } else { Write-Host ('  FAIL mutante ' + $m.Id + ' sopravvissuto'); $exit = 1 }
            } finally { Deploy-Repo }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $mutants.Count)
    }
} catch {
    Write-Host ('  FAIL ' + $_.Exception.Message); $exit = 1
} finally {
    try { foreach ($c in @($copied)) { if (Test-Path -LiteralPath $c) { Remove-Item -LiteralPath $c -Force } } } catch { Write-Host '  ATTENZIONE: foto di prova non rimosse' }
    try { Clear-CardCache } catch { }
    try { Restore-Site } catch { Write-Host ('  ATTENZIONE: ripristino del sito non riuscito: ' + $_.Exception.Message); $exit = 1 }
    Close-LabSite
}
if ($e2e.Count -gt 0) { $exit = 1 }
if ($exit -eq 0) { Write-Host 'CARD_IMAGES PASS' } else { Write-Host 'CARD_IMAGES FAIL' }
exit $exit
