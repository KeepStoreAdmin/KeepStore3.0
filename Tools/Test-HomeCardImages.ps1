[CmdletBinding()]
param([switch]$SkipMutants, [switch]$Red, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# SITE-HOME-IMAGES-LIGHT-1A. Prova HTTP sul sito LAB (https, 127.0.0.1, porta 18843) delle foto leggere della HOME: le copertine delle
# schede offerta (RenderDealCard) e delle griglie (RenderGridCard) usano la copia da 600 px di product-card-image.ashx quando l'originale
# supera i 60 KB, con src = data-src, la versione del file e senza caricamento differito (decisione SITE-PERF HOME, punto 6); la copia
# risponde 200 image/jpeg, al massimo 600 px e piu leggera dell'originale; la seconda foto delle griglie (data-ks-hover-full) resta la
# foto piena originale (regola 3.1) e parte dalla miniatura _nome; senza miniatura parte dalla copia ridotta, mai dall'originale pesante.
# Il LAB non ha le foto dei prodotti della HOME: i nomi (Img1, Img2) si leggono in SOLA LETTURA dal database del LAB e si creano foto
# sintetiche con quei nomi (la miniatura _Img2 solo per una parte, per provare anche il caso senza miniatura), tolte alla fine. Nessuna scrittura sul database; -Red non copia i file
# del repo (test rosso prima del codice). Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($SitePath -notmatch '^C:\\Temp\\KeepStoreRegOrderLab-[0-9]+\\site$') { Write-Host 'HOME_CARD_IMAGES FAIL: il sito di prova deve essere quello del LAB'; exit 1 }
$files = @('Default.aspx.vb')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
Add-Type -AssemblyName System.Drawing
$repoBytes = @{}; $origBytes = @{}
foreach ($f in $files) {
    $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f))
    $origBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f))
}
function Get-Text([byte[]]$bytes) { $o = 0; if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $o = 3 }; return $utf8.GetString($bytes, $o, $bytes.Length - $o) }
. (Join-Path $root 'Tools\KeepStoreLabSiteHttp.ps1')
$jar = Join-Path $tmp 'anon.txt'
$imgDir = Join-Path $SitePath 'Public\assets\images\articoli'
$cacheDir = Join-Path $SitePath 'App_Data\ProductCardImages'
$handler = '/product-card-image.ashx?f='
$copied = New-Object Collections.Generic.List[string]
$exit = 0

function New-Photo([string]$name, [int]$side, [int]$seed) {
    $path = Join-Path $imgDir $name
    if (Test-Path -LiteralPath $path) { return }
    $bmp = New-Object Drawing.Bitmap($side, $side, [Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [Drawing.Graphics]::FromImage($bmp); $rnd = New-Object Random($seed)
    $g.Clear([Drawing.Color]::FromArgb(255, 200, 120, 40))
    for ($i = 0; $i -lt 400; $i++) {
        $br = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(255, $rnd.Next(256), $rnd.Next(256), $rnd.Next(256)))
        $g.FillEllipse($br, $rnd.Next($side), $rnd.Next($side), 10 + $rnd.Next([int]($side / 4)), 10 + $rnd.Next([int]($side / 4))); $br.Dispose()
    }
    $g.Dispose(); $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose(); $copied.Add($path)
}
# foto di prova per i prodotti della HOME: nomi letti in sola lettura dal database del LAB
function New-HomeFixtures([string]$body) {
    $ids = @([regex]::Matches($body, "(?:data-ks-id='|articolo\.aspx\?id=)([0-9]+)") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    if ($ids.Count -eq 0) { throw 'HOME_SENZA_PRODOTTI' }
    $sql = Join-Path $tmp 'img.sql'
    [IO.File]::WriteAllText($sql, 'SELECT id, Img1, Img2 FROM articoli WHERE id IN (' + ($ids -join ',') + ');', $utf8)
    $rows = @(& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File (Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1') -SqlFile $sql 2>&1 | ForEach-Object { [string]$_ })
    $seed = 10
    foreach ($line in $rows) {
        $p = $line.Split("`t"); if ($p.Count -ne 3 -or $p[0] -notmatch '^[0-9]+$') { continue }
        foreach ($k in 1, 2) {
            $name = $p[$k].Trim()
            if ($name -notmatch '^[A-Za-z0-9][A-Za-z0-9._() -]{0,140}\.jpe?g$') { continue }
            $seed++
            if ($k -eq 1) { New-Photo $name 2000 $seed } elseif ($name -ne $p[1].Trim()) { New-Photo $name 1200 $seed; if ($seed % 2 -eq 0) { New-Photo ('_' + $name) 150 $seed } }
        }
    }
    return $copied.Count
}

function Wait-Site {
    $ok = 0
    for ($i = 0; $i -lt 80; $i++) {
        $st = 0; try { $st = (Invoke-Http '/privacy.aspx' (Join-Path $tmp 'wait.txt')).Status } catch { $st = 0 }
        if ($st -eq 200) { $ok++; if ($ok -ge 2) { return } } else { $ok = 0 }
        Start-Sleep -Seconds 3
    }
    throw 'SITE_NOT_BACK'
}
function Set-SiteText([string]$f, [string]$text, [byte[]]$like) {
    $bom = ($like.Length -ge 3 -and $like[0] -eq 0xEF)
    [IO.File]::WriteAllText((Join-Path $SitePath $f), $text, (New-Object Text.UTF8Encoding($bom))); Start-Sleep -Seconds 3; Wait-Site
}
function Deploy-Repo { if ($Red) { return }; foreach ($f in $files) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $repoBytes[$f]) }; Start-Sleep -Seconds 3; Wait-Site }
function Restore-Site { foreach ($f in $files) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $origBytes[$f]) }; Start-Sleep -Seconds 3; Wait-Site }
function Get-Raw([string]$path) {
    $out = Join-Path $tmp ('r' + [Guid]::NewGuid().ToString('N') + '.bin'); $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt')
    $w = (& curl.exe --noproxy '*' -s --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' -D $hdr -o $out -w '%{http_code}' ($base + $path)) -join ''
    $h = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
    $b = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllBytes($out) } else { [byte[]]@() }
    $ct = ''; $m = [regex]::Match($h, '(?im)^Content-Type:\s*([^\r\n;]+)'); if ($m.Success) { $ct = $m.Groups[1].Value.Trim() }
    return [pscustomobject]@{ Status = [int]$w; Bytes = $b; Type = $ct }
}
function Get-Width([byte[]]$bytes) {
    try { $ms = New-Object IO.MemoryStream(, $bytes); $img = [Drawing.Image]::FromStream($ms); $s = [Math]::Max($img.Width, $img.Height); $img.Dispose(); $ms.Dispose(); return $s } catch { return 0 }
}
function Get-Version([string]$name) { $fi = New-Object IO.FileInfo((Join-Path $imgDir $name)); return ($fi.Length.ToString() + '-' + $fi.LastWriteTimeUtc.Ticks.ToString()) }
function Get-Attr([string]$tag, [string]$attr) { return [Net.WebUtility]::HtmlDecode([regex]::Match($tag, '\s' + $attr + "='([^']*)'").Groups[1].Value) }
# copertine della HOME: una lista per tipo di scheda
function Get-Covers([string]$body) {
    $deal = @([regex]::Matches($body, "<img class='lazyload img-product'[^>]*>") | ForEach-Object { $_.Value })
    $grid = @([regex]::Matches($body, "<img class='img-product lazyload'[^>]*>") | ForEach-Object { $_.Value })
    return @{ Deal = $deal; Grid = $grid }
}
# una copertina e corretta se: src = data-src; originale > 60 KB -> copia ridotta con la versione del file; altrimenti URL originale
function Test-Cover([string]$tag) {
    $src = Get-Attr $tag 'src'; $dsrc = Get-Attr $tag 'data-src'
    if ($src -ne $dsrc -or $tag -match "loading=") { return 'MARKUP' }
    if ($src.StartsWith($handler)) {
        $q = $src.Substring($handler.Length); $amp = $q.IndexOf('&v=')
        if ($amp -lt 0) { return 'NO_VERSION' }
        $name = [Uri]::UnescapeDataString($q.Substring(0, $amp)); $v = $q.Substring($amp + 3)
        $p = Join-Path $imgDir $name
        if (-not (Test-Path -LiteralPath $p)) { return 'MISSING' }
        if ((Get-Item -LiteralPath $p).Length -le 60KB) { return 'SMALL_ON_HANDLER' }
        if ($v -ne (Get-Version $name)) { return 'WRONG_VERSION' }
        return 'LIGHT'
    }
    $m = [regex]::Match($src, '^/Public/assets/images/articoli/(.+)$')
    if ($m.Success) {
        $p = Join-Path $imgDir ([Uri]::UnescapeDataString($m.Groups[1].Value))
        if ((Test-Path -LiteralPath $p) -and (Get-Item -LiteralPath $p).Length -gt 60KB) { return 'HEAVY_ORIGINAL' }
    }
    return 'ORIGINAL_OK'
}
function Get-Verdict([string]$body) {
    $c = Get-Covers $body
    $d = @($c.Deal | ForEach-Object { Test-Cover $_ }); $g = @($c.Grid | ForEach-Object { Test-Cover $_ })
    return [pscustomobject]@{ Deal = $d; Grid = $g; DealTags = $c.Deal; GridTags = $c.Grid }
}

# seconda foto delle griglie: THUMB_FULL (miniatura + foto piena originale), LIGHT_START (copia ridotta, senza miniatura), PLAIN (altro
# leggero), BAD_* (originale pesante come partenza, attributo che ricarica la stessa foto, foto piena non originale)
function Get-HoverVerdict([string]$body) {
    $out = @()
    foreach ($tag in @([regex]::Matches($body, "<img class='img-hover lazyload'[^>]*>") | ForEach-Object { $_.Value })) {
        $s = Get-Attr $tag 'src'; $full = Get-Attr $tag 'data-ks-hover-full'
        if ($full -ne '' -and $full -eq $s) { $out += 'BAD_SAME'; continue }
        if ($full -ne '' -and $full.StartsWith($handler)) { $out += 'BAD_FULL_LIGHT'; continue }
        if ($s -match '^/Public/assets/images/articoli/_') { $out += $(if ($full -ne '') { 'THUMB_FULL' } else { 'PLAIN' }); continue }
        if ($s.StartsWith($handler)) { $out += 'LIGHT_START'; continue }
        $m = [regex]::Match($s, '^/Public/assets/images/articoli/(.+)$')
        if ($m.Success) { $p = Join-Path $imgDir ([Uri]::UnescapeDataString($m.Groups[1].Value)); if ((Test-Path -LiteralPath $p) -and (Get-Item -LiteralPath $p).Length -gt 60KB) { $out += 'BAD_HEAVY_START'; continue } }
        $out += 'PLAIN'
    }
    return $out
}

try {
    Deploy-Repo
    if (Test-Path -LiteralPath $cacheDir) { Remove-Item -LiteralPath $cacheDir -Recurse -Force }
    Write-Host '== foto di prova'
    # le griglie della HOME ruotano i prodotti a ogni richiesta: foto per i prodotti di sei richieste
    $bodies = New-Object Text.StringBuilder
    for ($i = 0; $i -lt 6; $i++) { $null = $bodies.Append((Invoke-Http '/' $jar).Body) }
    $made = New-HomeFixtures $bodies.ToString()
    Write-Host ('  foto create ' + $made)
    Write-Host '== HOME del LAB'
    $page = Invoke-Http '/' $jar
    Check ($page.Status -eq 200) 'HOME 200'
    $r = Get-Verdict $page.Body
    Write-Host ('  offerte: ' + ($r.Deal -join ',') + ' | griglie: ' + ($r.Grid -join ','))
    Check ($r.Deal.Count -ge 1 -and $r.Grid.Count -ge 1) 'la HOME del LAB ha schede offerta e schede in griglia'
    Check (@($r.Deal | Where-Object { $_ -eq 'LIGHT' }).Count -ge 1) 'almeno una copertina delle offerte sulla copia ridotta'
    Check (@($r.Grid | Where-Object { $_ -eq 'LIGHT' }).Count -ge 1) 'almeno una copertina delle griglie sulla copia ridotta'
    Check (@($r.Deal + $r.Grid | Where-Object { $_ -ne 'LIGHT' -and $_ -ne 'ORIGINAL_OK' }).Count -eq 0) 'nessuna copertina pesante, senza versione, differita o con src diverso da data-src'

    $r2 = Get-HoverVerdict $page.Body
    Write-Host ('  seconde foto: ' + ($r2 -join ','))
    Check (@($r2 | Where-Object { $_ -eq 'THUMB_FULL' }).Count -ge 1) 'seconda foto con miniatura: parte dalla miniatura, al mouse la foto piena originale'
    Check (@($r2 | Where-Object { $_ -eq 'LIGHT_START' }).Count -ge 1) 'seconda foto senza miniatura: parte dalla copia ridotta'
    Check (@($r2 | Where-Object { $_ -like 'BAD*' }).Count -eq 0) 'nessuna seconda foto parte da un originale pesante o con attributo inutile'

    Write-Host '== copie ridotte delle copertine'
    $saved = 0L; $origTotal = 0L; $n = 0; $bad = 0
    foreach ($tag in @($r.DealTags + $r.GridTags)) {
        $src = Get-Attr $tag 'src'
        if (-not $src.StartsWith($handler)) { continue }
        $q = $src.Substring($handler.Length); $name = [Uri]::UnescapeDataString($q.Substring(0, $q.IndexOf('&v=')))
        $len = (Get-Item -LiteralPath (Join-Path $imgDir $name)).Length
        $x = $null
        for ($t = 0; $t -lt 10; $t++) { $x = Get-Raw $src; if ($x.Status -eq 200) { break }; Start-Sleep -Milliseconds 500 }
        $n++; $origTotal += $len; $saved += $x.Bytes.Length
        if ($x.Status -ne 200 -or $x.Type -ne 'image/jpeg' -or (Get-Width $x.Bytes) -gt 600 -or $x.Bytes.Length -ge $len) { $bad++; Write-Host ('  copia non valida: ' + $name + ' ' + $x.Status + ' ' + $x.Type + ' ' + $x.Bytes.Length) }
    }
    Write-Host ('  copertine ridotte ' + $n + ': originali ' + $origTotal + ' B, copie ' + $saved + ' B')
    Check ($n -ge 2 -and $bad -eq 0) 'ogni copia: 200 image/jpeg, al massimo 600 px, piu leggera dell''originale'

    if (-not $SkipMutants -and -not $Red) {
        Write-Host '== mutazioni'
        $killed = 0
        $vbText = Get-Text $repoBytes['Default.aspx.vb']
        $mutants = @(
            @{ Id = 'M1 src delle offerte sull''originale'; Find = "<img class='lazyload img-product' decoding='async' src='"").Append(EncodeAttr(dealCover))"; Repl = "<img class='lazyload img-product' decoding='async' src='"").Append(EncodeAttr(StorefrontProductImageSlots.CoverUrl(row)))"; Probe = { $v = Get-Verdict (Invoke-Http '/' $jar).Body; @($v.Deal | Where-Object { $_ -ne 'LIGHT' -and $_ -ne 'ORIGINAL_OK' }).Count -gt 0 } },
            @{ Id = 'M2 data-src delle griglie sull''originale'; Find = "Append(EncodeAttr(gridCover)).Append(""' data-src='"").Append(EncodeAttr(gridCover))"; Repl = "Append(EncodeAttr(gridCover)).Append(""' data-src='"").Append(EncodeAttr(StorefrontProductImageSlots.CoverUrl(row)))"; Probe = { $v = Get-Verdict (Invoke-Http '/' $jar).Body; @($v.Grid | Where-Object { $_ -ne 'LIGHT' -and $_ -ne 'ORIGINAL_OK' }).Count -gt 0 } },
            @{ Id = 'M4 senza miniatura parte dall''originale'; Find = 'If String.Equals(hoverShown, hoverFull, StringComparison.Ordinal) Then hoverShown = ProductCardImage.CardUrl(hoverFull)'; Repl = 'If False Then hoverShown = ProductCardImage.CardUrl(hoverFull)'; Probe = { @(Get-HoverVerdict (Invoke-Http '/' $jar).Body | Where-Object { $_ -like 'BAD*' }).Count -gt 0 } },
            @{ Id = 'M5 foto piena sulla copia ridotta'; Find = 'data-ks-hover-full=' + [char]39 + '").Append(EncodeAttr(hoverFull))'; Repl = 'data-ks-hover-full=' + [char]39 + '").Append(EncodeAttr(ProductCardImage.CardUrl(hoverFull)))'; Probe = { @(Get-HoverVerdict (Invoke-Http '/' $jar).Body | Where-Object { $_ -like 'BAD*' }).Count -gt 0 } },
            @{ Id = 'M3 copertine delle griglie differite'; Find = "<img class='img-product lazyload' decoding='async' src='"; Repl = "<img class='img-product lazyload' loading='lazy' decoding='async' src='"; Probe = { $v = Get-Verdict (Invoke-Http '/' $jar).Body; @($v.Grid | Where-Object { $_ -eq 'MARKUP' }).Count -gt 0 } }
        )
        foreach ($m in $mutants) {
            try {
                if (-not $vbText.Contains($m.Find)) { throw ('MUTANT_ANCHOR_MISSING ' + $m.Id) }
                Set-SiteText 'Default.aspx.vb' $vbText.Replace($m.Find, $m.Repl) $repoBytes['Default.aspx.vb']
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
    try { if (Test-Path -LiteralPath $cacheDir) { Remove-Item -LiteralPath $cacheDir -Recurse -Force } } catch { }
    try { Restore-Site } catch { Write-Host ('  ATTENZIONE: ripristino del sito non riuscito: ' + $_.Exception.Message); $exit = 1 }
    Close-LabSite
}
if ($e2e.Count -gt 0) { $exit = 1 }
if ($exit -eq 0) { Write-Host 'HOME_CARD_IMAGES PASS' } else { Write-Host 'HOME_CARD_IMAGES FAIL' }
exit $exit
