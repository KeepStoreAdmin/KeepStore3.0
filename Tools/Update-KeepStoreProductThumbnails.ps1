[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string[]]$Folder,
    [int]$Width = 600,
    [int]$Quality = 82,
    [string]$BackupRoot = 'C:\KeepStoreBackup\miniature',
    [switch]$Apply,
    [int]$Limit = 0,
    [int]$PauseMs = 0,
    [long]$MaxSourceBytes = 8MB,
    [int]$MaxSourceSide = 12000
)
# SITE-PRODUCT-THUMBS-600-1A - rigenera le miniature "_nome" delle foto articolo dalle foto originali della stessa cartella.
# Regola: larghezza min(Width, originale), altezza proporzionale, orientamento EXIF applicato, JPEG qualita Quality su fondo bianco,
# PNG con trasparenza. Gli originali non si toccano e nessun file si cancella: la "_" vecchia va in backup (una cartella per
# esecuzione e per cartella sorgente, fuori dal sito) e poi si sostituisce in modo atomico. Senza -Apply conta soltanto.
# Si puo rilanciare: salta le "_" gia alla larghezza giusta e non piu vecchie dell'originale. Universale: le cartelle sono parametri.
# Limiti: originali oltre MaxSourceBytes (8 MB) o MaxSourceSide (12000 px) sono errori contati, come nel listino PDF.
# Uso: powershell -NoProfile -ExecutionPolicy RemoteSigned -File Update-KeepStoreProductThumbnails.ps1 -Folder <cartella articoli> [-Apply]

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Drawing
if ($Width -lt 50 -or $Width -gt 4000) { throw 'Width fuori intervallo (50-4000).' }
if ($Quality -lt 30 -or $Quality -gt 100) { throw 'Quality fuori intervallo (30-100).' }
try { (Get-Process -Id $PID).PriorityClass = 'BelowNormal' } catch { }

$jpegCodec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.FormatID -eq [Drawing.Imaging.ImageFormat]::Jpeg.Guid } | Select-Object -First 1
$runStamp = (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + $PID
$sha = [Security.Cryptography.SHA256]::Create()

function Get-FolderKey([string]$path) {
    $h = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($path.ToLowerInvariant()))
    return (Split-Path -Leaf $path) + '-' + ([BitConverter]::ToString($h, 0, 4).Replace('-', '').ToLowerInvariant())
}

function Get-OrientedSize([Drawing.Image]$img) {
    $o = 1
    if ($img.PropertyIdList -contains 0x0112) { try { $o = [int][BitConverter]::ToUInt16($img.GetPropertyItem(0x0112).Value, 0) } catch { $o = 1 } }
    if ($o -ge 5 -and $o -le 8) { return @($img.Height, $img.Width, $o) }
    return @($img.Width, $img.Height, $o)
}

function Read-ImageInfo([string]$path) {
    # Solo intestazione: validateImageData = $false non decodifica i pixel.
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
        $img = [Drawing.Image]::FromStream($fs, $false, $false)
        try { return (Get-OrientedSize $img) + @($img.RawFormat.Guid) } finally { $img.Dispose() }
    } finally { $fs.Dispose() }
}

$plan = 0; $written = 0; $skipped = 0; $errors = 0; $ignored = 0; $bytesBefore = 0L; $bytesAfter = 0L
# Con powershell -File piu cartelle arrivano come un solo testo: si dividono su virgola o punto e virgola.
$folders = @($Folder | ForEach-Object { $_ -split '[,;]' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
foreach ($raw in $folders) {
    $folderPath = [IO.Path]::GetFullPath($raw).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $folderPath -PathType Container)) { Write-Host ('THUMBS_ERROR cartella non trovata: ' + $folderPath); $errors++; continue }
    if (((Get-Item -LiteralPath $folderPath).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Write-Host ('THUMBS_ERROR cartella collegata altrove: ' + $folderPath); $errors++; continue }
    $folderKey = Get-FolderKey $folderPath
    $backupDir = Join-Path (Join-Path $BackupRoot $folderKey) $runStamp
    if ($Apply -and [IO.Path]::GetFullPath($backupDir).StartsWith($folderPath + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'BackupRoot dentro la cartella delle foto.' }
    Write-Host ('THUMBS_FOLDER ' + $folderPath + ' backup=' + $backupDir)
    $seen = 0
    foreach ($file in [IO.Directory]::EnumerateFiles($folderPath)) {
        $name = [IO.Path]::GetFileName($file)
        if ($name.StartsWith('_') -or $name.StartsWith('Facebook_', [StringComparison]::OrdinalIgnoreCase)) { continue }
        if ($name -notmatch '(?i)\.(jpe?g|png)$') { $ignored++; continue }
        $seen++
        if ($seen % 500 -eq 0) { Write-Host ('THUMBS_PROGRESS ' + $seen + ' written=' + $written + ' skipped=' + $skipped + ' errors=' + $errors) }
        $target = Join-Path $folderPath ('_' + $name)
        $tmp = $null
        try {
            $srcInfo = New-Object IO.FileInfo($file)
            if (($srcInfo.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'originale collegato altrove' }
            if ($srcInfo.Length -le 0 -or $srcInfo.Length -gt $MaxSourceBytes) { throw ('originale vuoto o troppo grande: ' + $srcInfo.Length + ' byte') }
            $si = Read-ImageInfo $file
            $srcWidth = [int]$si[0]; $srcHeight = [int]$si[1]
            if ($srcWidth -gt $MaxSourceSide -or $srcHeight -gt $MaxSourceSide) { throw ('originale troppo grande: ' + $srcWidth + 'x' + $srcHeight) }
            $isPng = ($si[3] -eq [Drawing.Imaging.ImageFormat]::Png.Guid)
            if (-not $isPng -and $si[3] -ne [Drawing.Imaging.ImageFormat]::Jpeg.Guid) { throw 'formato reale diverso da JPEG o PNG' }
            $newWidth = [Math]::Min($Width, $srcWidth)
            $newHeight = [Math]::Max(1, [int][Math]::Round([double]$srcHeight * $newWidth / $srcWidth))

            if (Test-Path -LiteralPath $target) {
                $tInfo = New-Object IO.FileInfo($target)
                if (($tInfo.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'miniatura collegata altrove' }
                $ok = $false
                try { $ti = Read-ImageInfo $target; $ok = ([int]$ti[0] -eq $newWidth -and [Math]::Abs([int]$ti[1] - $newHeight) -le 1) } catch { $ok = $false }
                if ($ok -and $tInfo.LastWriteTimeUtc -ge $srcInfo.LastWriteTimeUtc) { $skipped++; continue }
                if ($ok -and $srcInfo.LastWriteTimeUtc -gt [DateTime]::UtcNow.AddMinutes(5)) { $skipped++; continue }
            }
            if (-not $Apply) { $plan++; continue }
            if ($Limit -gt 0 -and $written -ge $Limit) { $plan++; continue }

            $srcLen = $srcInfo.Length; $srcTime = $srcInfo.LastWriteTimeUtc
            $bytes = [IO.File]::ReadAllBytes($file)
            $ms = New-Object IO.MemoryStream(, $bytes)
            $tmp = $target + '.' + [Guid]::NewGuid().ToString('N') + '.kstmp'
            try {
                $img = [Drawing.Image]::FromStream($ms, $true, $true)
                try {
                    $flip = $null
                    switch ([int]$si[2]) {
                        2 { $flip = [Drawing.RotateFlipType]::RotateNoneFlipX }
                        3 { $flip = [Drawing.RotateFlipType]::Rotate180FlipNone }
                        4 { $flip = [Drawing.RotateFlipType]::Rotate180FlipX }
                        5 { $flip = [Drawing.RotateFlipType]::Rotate90FlipX }
                        6 { $flip = [Drawing.RotateFlipType]::Rotate90FlipNone }
                        7 { $flip = [Drawing.RotateFlipType]::Rotate270FlipX }
                        8 { $flip = [Drawing.RotateFlipType]::Rotate270FlipNone }
                    }
                    if ($null -ne $flip) { $img.RotateFlip($flip) }
                    $format = if ($isPng) { [Drawing.Imaging.PixelFormat]::Format32bppArgb } else { [Drawing.Imaging.PixelFormat]::Format24bppRgb }
                    $bmp = New-Object Drawing.Bitmap($newWidth, $newHeight, $format)
                    try {
                        $bmp.SetResolution(96, 96)
                        $g = [Drawing.Graphics]::FromImage($bmp)
                        try {
                            if ($isPng) { $g.Clear([Drawing.Color]::Transparent) } else { $g.Clear([Drawing.Color]::White) }
                            $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                            $g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::HighQuality
                            $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                            $g.CompositingQuality = [Drawing.Drawing2D.CompositingQuality]::HighQuality
                            $attr = New-Object Drawing.Imaging.ImageAttributes
                            try {
                                $attr.SetWrapMode([Drawing.Drawing2D.WrapMode]::TileFlipXY)
                                $g.DrawImage($img, (New-Object Drawing.Rectangle(0, 0, $newWidth, $newHeight)), 0, 0, $img.Width, $img.Height, [Drawing.GraphicsUnit]::Pixel, $attr)
                            } finally { $attr.Dispose() }
                        } finally { $g.Dispose() }
                        if ($isPng) {
                            $bmp.Save($tmp, [Drawing.Imaging.ImageFormat]::Png)
                        } else {
                            $ep = New-Object Drawing.Imaging.EncoderParameters(1)
                            $ep.Param[0] = New-Object Drawing.Imaging.EncoderParameter([Drawing.Imaging.Encoder]::Quality, [long]$Quality)
                            try { $bmp.Save($tmp, $jpegCodec, $ep) } finally { $ep.Dispose() }
                        }
                    } finally { $bmp.Dispose() }
                } finally { $img.Dispose() }
            } finally { $ms.Dispose() }

            # Il temporaneo deve essere un'immagine leggibile della misura giusta prima di pubblicarlo.
            $check = Read-ImageInfo $tmp
            if ([int]$check[0] -ne $newWidth) { throw 'miniatura temporanea non valida' }
            $newLen = (New-Object IO.FileInfo($tmp)).Length
            # Una "_" piu pesante dell'originale (originali gia piccoli) non serve: si usa una copia dell'originale.
            if ($newLen -ge $srcLen -and $newWidth -eq $srcWidth -and [int]$si[2] -le 1) { [IO.File]::WriteAllBytes($tmp, $bytes); $newLen = $srcLen }
            # Il gestionale puo aver caricato un originale nuovo mentre si lavorava: allora non si pubblica nulla.
            $now = New-Object IO.FileInfo($file)
            if ($now.Length -ne $srcLen -or $now.LastWriteTimeUtc -ne $srcTime) { throw 'originale cambiato durante il lavoro: rilanciare' }
            if (Test-Path -LiteralPath $target) {
                if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -ItemType Directory -Force -Path $backupDir | Out-Null }
                $backupFile = Join-Path $backupDir ('_' + $name)
                $oldLen = (New-Object IO.FileInfo($target)).Length
                [IO.File]::Copy($target, $backupFile, $false)
                [IO.File]::Replace($tmp, $target, [NullString]::Value)
                $bytesBefore += $oldLen
            } else {
                [IO.File]::Move($tmp, $target)
            }
            $bytesAfter += $newLen
            $written++
            if ($PauseMs -gt 0) { Start-Sleep -Milliseconds $PauseMs }
        } catch {
            $errors++
            Write-Host ('THUMBS_ERROR ' + $name + ': ' + $_.Exception.Message)
        } finally {
            if ($null -ne $tmp -and (Test-Path -LiteralPath $tmp)) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
            $tmp = $null
        }
    }
}
$sha.Dispose()
if (-not $Apply) { Write-Host ('THUMBS_PLAN da_fare=' + $plan + ' gia_pronte=' + $skipped + ' errori=' + $errors + ' altri_formati=' + $ignored + ' (nessun file scritto: aggiungi -Apply)') }
Write-Host ('THUMBS_DONE written=' + $written + ' skipped=' + $skipped + ' errors=' + $errors + ' other_formats=' + $ignored + ' kb_before=' + [int]($bytesBefore / 1KB) + ' kb_after=' + [int]($bytesAfter / 1KB) + ' remaining=' + $(if ($Apply) { $plan } else { 0 }))
if ($errors -gt 0) { exit 2 }
exit 0
