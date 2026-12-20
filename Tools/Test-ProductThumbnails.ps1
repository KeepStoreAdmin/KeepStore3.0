[CmdletBinding()]
param([string]$ScriptPath = '')
# SITE-PRODUCT-THUMBS-600-1A - prova di Tools/Update-KeepStoreProductThumbnails.ps1 in una cartella temporanea con foto generate:
# miniature "_" a 600 px di larghezza (altezza proporzionale, EXIF applicato, JPEG 82, PNG con alpha), backup delle vecchie,
# nessuna scrittura senza -Apply, secondo giro senza riscritture, file bloccato e file rotto contati come errori, intatti gli
# originali, le "_" orfane, i Facebook_ e gli altri file. Con le mutazioni del meccanismo. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
if ($ScriptPath -eq '') { $ScriptPath = Join-Path $root 'Tools\Update-KeepStoreProductThumbnails.ps1' }
$fail = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }

function New-Photo([string]$path, [int]$w, [int]$h, [string]$kind = 'jpg', [int]$orientation = 0) {
    $bmp = New-Object Drawing.Bitmap($w, $h, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($bmp)
    if ($kind -eq 'png') { $g.Clear([Drawing.Color]::Transparent) } else { $g.Clear([Drawing.Color]::White) }
    $g.FillRectangle([Drawing.Brushes]::SteelBlue, 0, 0, [int]($w / 2), [int]($h / 3))
    $g.FillEllipse([Drawing.Brushes]::OrangeRed, [int]($w / 3), [int]($h / 3), [int]($w / 3), [int]($h / 3))
    $g.Dispose()
    if ($orientation -gt 0) {
        $pi = [Runtime.Serialization.FormatterServices]::GetUninitializedObject([Drawing.Imaging.PropertyItem])
        $pi.Id = 0x0112; $pi.Type = 3; $pi.Len = 2; $pi.Value = [BitConverter]::GetBytes([uint16]$orientation)
        $bmp.SetPropertyItem($pi)
    }
    if ($kind -eq 'png') { $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Png) } else { $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Jpeg) }
    $bmp.Dispose()
}
function Get-Size([string]$path) {
    $bytes = [IO.File]::ReadAllBytes($path)
    $ms = New-Object IO.MemoryStream(, $bytes)
    $img = [Drawing.Image]::FromStream($ms)
    $r = @($img.Width, $img.Height, $img.RawFormat.Guid, ($img.PixelFormat -band [Drawing.Imaging.PixelFormat]::Alpha) -ne 0)
    $img.Dispose(); $ms.Dispose()
    return $r
}
function Get-Pixel([string]$path, [double]$fx, [double]$fy) {
    $bytes = [IO.File]::ReadAllBytes($path)
    $ms = New-Object IO.MemoryStream(, $bytes)
    $bmp = New-Object Drawing.Bitmap($ms)
    $c = $bmp.GetPixel([int](($bmp.Width - 1) * $fx), [int](($bmp.Height - 1) * $fy))
    $bmp.Dispose(); $ms.Dispose()
    return $c
}
function Is-Blue($c) { return ($c.B -gt 120 -and $c.R -lt 120 -and $c.A -gt 200) }
function Get-Hashes([string]$dir) {
    $h = @{}
    foreach ($f in Get-ChildItem -LiteralPath $dir -File) { $h[$f.Name] = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash }
    return $h
}
function Same([hashtable]$a, [hashtable]$b) {
    if ($a.Count -ne $b.Count) { return $false }
    foreach ($k in $a.Keys) { if (-not $b.ContainsKey($k) -or $b[$k] -ne $a[$k]) { return $false } }
    return $true
}

function Invoke-Case([string]$script) {
    $bad = New-Object Collections.Generic.List[string]
    $work = Join-Path $env:TEMP ('ks-thumbs-' + [Guid]::NewGuid().ToString('N'))
    $dir = Join-Path $work 'siteA\articoli'; $dir2 = Join-Path $work 'siteB\articoli'; $backup = Join-Path $work 'backup'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    New-Item -ItemType Directory -Force -Path $dir2 | Out-Null
    try {
        New-Photo (Join-Path $dir 'grande.jpg') 1500 1000
        New-Photo (Join-Path $dir '_grande.jpg') 150 100
        New-Photo (Join-Path $dir 'PICCOLA.JPG') 400 300
        New-Photo (Join-Path $dir '_PICCOLA.JPG') 150 113
        New-Photo (Join-Path $dir 'alta.jpeg') 800 2400
        New-Photo (Join-Path $dir 'ruotata.jpg') 1200 400 'jpg' 6
        New-Photo (Join-Path $dir2 'grande.jpg') 1000 500
        New-Photo (Join-Path $dir2 '_grande.jpg') 150 75
        New-Photo (Join-Path $dir 'trasparente.png') 1000 1000 'png'
        New-Photo (Join-Path $dir 'senza.jpg') 900 900
        New-Photo (Join-Path $dir 'bloccata.jpg') 1000 1000
        New-Photo (Join-Path $dir '_bloccata.jpg') 150 150
        New-Photo (Join-Path $dir '_orfana.jpg') 150 150
        New-Photo (Join-Path $dir 'Facebook_x.jpg') 470 246
        [IO.File]::WriteAllText((Join-Path $dir 'nota.txt'), 'testo')
        [IO.File]::WriteAllBytes((Join-Path $dir 'rotta.jpg'), [byte[]](1..200))
        $before = Get-Hashes $dir
        $originals = @('grande.jpg', 'PICCOLA.JPG', 'alta.jpeg', 'ruotata.jpg', 'trasparente.png', 'senza.jpg', 'bloccata.jpg', '_orfana.jpg', 'Facebook_x.jpg', 'nota.txt', 'rotta.jpg')

        # 1. senza -Apply: nessun file cambia, nessun backup
        $out = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $script -Folder $dir,$dir2 -BackupRoot $backup 2>&1 | Out-String
        if (-not (Same $before (Get-Hashes $dir))) { $bad.Add('senza -Apply ha cambiato file') }
        if (Test-Path -LiteralPath $backup) { $bad.Add('senza -Apply ha creato il backup') }
        if ($out -notmatch 'THUMBS_PLAN') { $bad.Add('manca la riga THUMBS_PLAN') }

        # 2. -Apply con _bloccata.jpg aperta in esclusiva
        $lock = [IO.File]::Open((Join-Path $dir '_bloccata.jpg'), 'Open', 'Read', 'None')
        try { $out = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $script -Folder $dir,$dir2 -BackupRoot $backup -Apply 2>&1 | Out-String } finally { $lock.Dispose() }
        $m = [regex]::Match($out, 'THUMBS_DONE written=(\d+) skipped=(\d+) errors=(\d+)')
        if (-not $m.Success) { $bad.Add('manca la riga THUMBS_DONE') }
        elseif ([int]$m.Groups[1].Value -ne 7 -or [int]$m.Groups[3].Value -ne 2) { $bad.Add('conteggi attesi written=7 errors=2: ' + $m.Value) }
        $after = Get-Hashes $dir
        foreach ($o in $originals) { if ($after[$o] -ne $before[$o]) { $bad.Add('cambiato ' + $o) } }
        if ($after.ContainsKey('_rotta.jpg') -or $after.ContainsKey('_nota.txt') -or $after.ContainsKey('__orfana.jpg') -or $after.ContainsKey('_Facebook_x.jpg')) { $bad.Add('creata una "_" che non doveva esserci') }
        if (@(Get-ChildItem -LiteralPath $dir -Filter '*.kstmp').Count -gt 0) { $bad.Add('file .kstmp rimasti') }
        if ($after['_bloccata.jpg'] -ne $before['_bloccata.jpg']) { $bad.Add('_bloccata cambiata mentre era bloccata') }
        $expect = @{ '_grande.jpg' = @(600, 400, 'jpg'); '_PICCOLA.JPG' = @(400, 300, 'jpg'); '_alta.jpeg' = @(600, 1800, 'jpg'); '_ruotata.jpg' = @(400, 1200, 'jpg'); '_trasparente.png' = @(600, 600, 'png'); '_senza.jpg' = @(600, 600, 'jpg') }
        $jpegGuid = [Drawing.Imaging.ImageFormat]::Jpeg.Guid; $pngGuid = [Drawing.Imaging.ImageFormat]::Png.Guid
        foreach ($k in $expect.Keys) {
            $p = Join-Path $dir $k
            if (-not (Test-Path -LiteralPath $p)) { $bad.Add('manca ' + $k); continue }
            $s = Get-Size $p; $e = $expect[$k]
            if ($s[0] -ne $e[0] -or [Math]::Abs($s[1] - $e[1]) -gt 1) { $bad.Add($k + ' misura ' + $s[0] + 'x' + $s[1] + ' attesa ' + $e[0] + 'x' + $e[1]) }
            if ($e[2] -eq 'png' -and ($s[2] -ne $pngGuid -or -not $s[3])) { $bad.Add($k + ' non e PNG con alpha') }
            if ($e[2] -eq 'jpg' -and $s[2] -ne $jpegGuid) { $bad.Add($k + ' non e JPEG') }
        }
        # EXIF 6 = ruota di 90 gradi in senso orario: il rettangolo blu in alto a sinistra finisce in alto a destra
        $p = Join-Path $dir '_ruotata.jpg'
        if (Test-Path -LiteralPath $p) { if (-not (Is-Blue (Get-Pixel $p 0.97 0.03)) -or (Is-Blue (Get-Pixel $p 0.03 0.03))) { $bad.Add('_ruotata orientata male') } }
        if (Test-Path -LiteralPath (Join-Path $dir '_ruotata.jpg')) {
            $b2 = [IO.File]::ReadAllBytes((Join-Path $dir '_ruotata.jpg')); $m2 = New-Object IO.MemoryStream(, $b2); $i2 = [Drawing.Image]::FromStream($m2)
            if ($i2.PropertyIdList -contains 0x0112) { $bad.Add('_ruotata conserva il tag EXIF di orientamento') }
            $i2.Dispose(); $m2.Dispose()
        }
        $p = Join-Path $dir '_trasparente.png'
        if (Test-Path -LiteralPath $p) { if ((Get-Pixel $p 0.97 0.97).A -gt 10) { $bad.Add('_trasparente ha perso la trasparenza') } }
        $p = Join-Path $dir2 '_grande.jpg'
        if (-not (Test-Path -LiteralPath $p) -or (Get-Size $p)[0] -ne 600) { $bad.Add('secondo sito non rifatto') }
        $bkAll = @(Get-ChildItem -LiteralPath $backup -Recurse -File -Filter '_grande.jpg' -ErrorAction SilentlyContinue)
        if ($bkAll.Count -ne 2 -or $bkAll[0].DirectoryName -eq $bkAll[1].DirectoryName) { $bad.Add('backup dei due siti omonimi non separati (' + $bkAll.Count + ')') }
        if (@(Get-ChildItem -LiteralPath $work -Recurse -File | Where-Object { $_.Name -match '\.(kstmp|tmp)$' }).Count -gt 0) { $bad.Add('temporanei rimasti') }
        $bk = @(Get-ChildItem -LiteralPath $backup -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
        if (-not ($bk -contains '_grande.jpg' -and $bk -contains '_PICCOLA.JPG')) { $bad.Add('backup delle vecchie "_" mancante') }
        $bkHashes = @(Get-ChildItem -LiteralPath $backup -Recurse -File -Filter '_grande.jpg' -ErrorAction SilentlyContinue | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash })
        if ($bkHashes -notcontains $before['_grande.jpg']) { $bad.Add('backup diverso dalla "_" vecchia') }

        # 3. secondo giro: solo la bloccata (ora libera) da fare, nient'altro riscritto
        $stamp = @{}; foreach ($k in $expect.Keys) { $stamp[$k] = (Get-Item -LiteralPath (Join-Path $dir $k)).LastWriteTimeUtc }
        Start-Sleep -Milliseconds 1100
        $out = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $script -Folder $dir,$dir2 -BackupRoot $backup -Apply 2>&1 | Out-String
        $m = [regex]::Match($out, 'THUMBS_DONE written=(\d+) skipped=(\d+) errors=(\d+)')
        if (-not $m.Success -or [int]$m.Groups[1].Value -ne 1) { $bad.Add('secondo giro: attesa una sola scrittura (la bloccata): ' + $(if ($m.Success) { $m.Value } else { 'nessun esito' })) }
        foreach ($k in $expect.Keys) { if ((Get-Item -LiteralPath (Join-Path $dir $k)).LastWriteTimeUtc -ne $stamp[$k]) { $bad.Add('riscritta al secondo giro ' + $k) } }
        if ((Get-Size (Join-Path $dir '_bloccata.jpg'))[0] -ne 600) { $bad.Add('_bloccata non rifatta al secondo giro') }
    } catch { $bad.Add('eccezione: ' + $_.Exception.Message) }
    finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    return $bad.ToArray()
}

# (P) listino PDF: CatalogExportImages.LoadThumbnail compilato con MapPath rediretto verso una cartella di prova.
function Test-PdfThumb([string]$vbSource, [string]$label) {
    $bad = New-Object Collections.Generic.List[string]
    $work = Join-Path $env:TEMP ('ks-pdfthumb-' + [Guid]::NewGuid().ToString('N'))
    $art = Join-Path $work 'Public\assets\images\articoli'
    New-Item -ItemType Directory -Force -Path $art | Out-Null
    try {
        $name = 'KsPdfThumb' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
        $hostName = 'KsTestHost' + $name
        $hostSrc = "Public Class $hostName`r`n    Public Shared Root As String`r`n    Public Shared Function MapPath(ByVal p As String) As String`r`n        Return System.IO.Path.Combine(Root, p.TrimStart(""~""c, ""/""c).Replace(""/""c, ""\""c))`r`n    End Function`r`nEnd Class`r`n"
        $src = $vbSource.Replace('HostingEnvironment.MapPath(', $hostName + '.MapPath(').Replace('Public NotInheritable Class CatalogExportImages', 'Public NotInheritable Class ' + $name)
        Add-Type -TypeDefinition ($src + "`r`n" + $hostSrc) -Language VisualBasic -ReferencedAssemblies @('System.dll', 'System.Drawing.dll', 'System.Web.dll') | Out-Null
        $hostType = $hostName -as [type]
        $type = $name -as [type]
        $hostType::Root = $work
        New-Photo (Join-Path $art 'piccola.jpg') 1200 1200
        New-Photo (Join-Path $art '_piccola.jpg') 150 150
        New-Photo (Join-Path $art '_grande.jpg') 600 600
        [IO.File]::WriteAllBytes((Join-Path $art 'grande.jpg'), [byte[]](1..250))
        New-Photo (Join-Path $art 'senza.jpg') 900 600
        $r = $type::LoadThumbnail('piccola.jpg', $true)
        if ($null -eq $r -or [Convert]::ToBase64String($r) -ne [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $art '_piccola.jpg')))) { $bad.Add('la "_" da 150 non e incorporata identica') }
        $r = $type::LoadThumbnail('grande.jpg', $true)
        if ($null -eq $r) { $bad.Add('la "_" da 600 non e usata (originale rotto)') } else {
            $ms = New-Object IO.MemoryStream(, $r); $img = [Drawing.Image]::FromStream($ms); $w = $img.Width; $img.Dispose(); $ms.Dispose()
            if ($w -gt 180) { $bad.Add('la "_" da 600 entra nel PDF a ' + $w + ' px') }
        }
        $r = $type::LoadThumbnail('senza.jpg', $true)
        if ($null -eq $r) { $bad.Add('senza "_" non usa piu l''originale') }
    } catch { $bad.Add('eccezione: ' + $_.Exception.Message) }
    finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    return $bad.ToArray()
}
$pdfPath = Join-Path $root 'App_Code\KeepStoreCatalogExportImages.vb'
$pdfSrc = [IO.File]::ReadAllText($pdfPath)
Write-Host '(P) listino PDF'
$pb = @(Test-PdfThumb $pdfSrc 'reale')
Note ($pb.Count -eq 0) ('P01 "_" piccola identica, "_" grande ridotta dalla "_", senza "_" dall''originale' + $(if ($pb.Count) { ' - ' + ($pb -join '; ') } else { '' }))
$pdfMutants = @(
    @('PM1 limite tornato a 600', 'img.Width > ReadyThumbMaxSide OrElse img.Height > ReadyThumbMaxSide', 'img.Width > 600 OrElse img.Height > 600'),
    @('PM2 sorgente tornata all''originale', 'Dim shrinkSource As String = If(largeThumb, thumbPath, originalPath)', 'Dim shrinkSource As String = originalPath')
)
foreach ($mu in $pdfMutants) {
    if (-not $pdfSrc.Contains($mu[1])) { Note $false ($mu[0] + ': ancora non trovata'); continue }
    $mb = @(Test-PdfThumb $pdfSrc.Replace($mu[1], $mu[2]) $mu[0])
    Note ($mb.Count -gt 0) ($mu[0] + ' -> rossa (' + $mb.Count + ')')
}

Write-Host '(R) script reale'
if (-not (Test-Path -LiteralPath $ScriptPath)) { Note $false 'R00 script presente'; Write-Host ('PRODUCT_THUMBS FAIL ' + $fail.Count); exit 1 }
$src = [IO.File]::ReadAllText($ScriptPath)
$bad = @(Invoke-Case $ScriptPath)
Note ($bad.Count -eq 0) ('R01 casi, secondo giro, file bloccato e rotto' + $(if ($bad.Count) { ' - ' + (($bad | Select-Object -First 6) -join '; ') } else { '' }))
Note ($src -match 'EncoderParameter\(\[Drawing\.Imaging\.Encoder\]::Quality' -and $src -match '\[int\]\$Quality = 82' -and $src -match '\[int\]\$Width = 600') 'R02 qualita 82 e larghezza 600 predefinite'
Note ($src -match "PriorityClass = 'BelowNormal'") 'R03 priorita bassa sul server'
Note (-not ($src -match '(?i)taikun|pittureshabby|webaffare|inetpub')) 'R04 nessun nome di sito o percorso nel codice'

Write-Host '(M) mutazioni'
$mutants = @(
    @('M1 EXIF ignorato', '$img.RotateFlip($flip)', '$null = $flip'),
    @('M2 maiuscole distinte', "notmatch '(?i)\.(jpe?g|png)$'", "notcmatch '\.(jpe?g|png)$'"),
    @('M3 nessun backup', '[IO.File]::Copy($target, $backupFile, $false)', '$null = $backupFile'),
    @('M4 scrive anche senza -Apply', 'if (-not $Apply) { $plan++; continue }', 'if ($false) { $plan++; continue }'),
    @('M6 orientamento 6 e 8 scambiati', '6 { $flip = [Drawing.RotateFlipType]::Rotate90FlipNone }', '6 { $flip = [Drawing.RotateFlipType]::Rotate270FlipNone }'),
    @('M7 backup per nome di cartella', '$folderKey = ', '$folderKey = (Split-Path -Leaf $folderPath); $null = '),
    @('M8 tag EXIF copiato nella miniatura', '$bmp.SetResolution(96, 96)', '$bmp.SetResolution(96, 96); foreach ($pi in $img.PropertyItems) { $bmp.SetPropertyItem($pi) }'),
    @('M5 larghezza fissa 150', '[Math]::Min($Width, $srcWidth)', '[Math]::Min(150, $srcWidth)')
)
foreach ($mu in $mutants) {
    if (-not $src.Contains($mu[1])) { Note $false ($mu[0] + ': ancora non trovata'); continue }
    $mp = Join-Path $env:TEMP ('ks-thumbs-mut-' + [Guid]::NewGuid().ToString('N') + '.ps1')
    [IO.File]::WriteAllText($mp, $src.Replace($mu[1], $mu[2]), (New-Object Text.UTF8Encoding($false)))
    try { $mb = @(Invoke-Case $mp) } finally { Remove-Item -LiteralPath $mp -Force -ErrorAction SilentlyContinue }
    Note ($mb.Count -gt 0) ($mu[0] + ' -> rossa (' + $mb.Count + ')')
}

if ($fail.Count -gt 0) { Write-Host ('PRODUCT_THUMBS FAIL ' + $fail.Count); exit 1 }
Write-Host 'PRODUCT_THUMBS PASS'
exit 0
