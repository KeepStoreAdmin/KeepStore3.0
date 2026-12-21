[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string[]]$Folder,
    [int]$Width = 1200,
    [int]$Quality = 82,
    [double]$MinSaving = 0.2,
    [int]$MinAlpha = 224,
    [switch]$Apply,
    [switch]$Prune,
    [int]$PruneAgeHours = 24,
    [long]$MaxSourceBytes = 20MB
)
# SITE-BANNER-LIGHT-1A - copia leggera dei banner (cartelle banner e slideshows di ogni sito) per il telefono.
# Regola unica (sito, script, maschera banner del gestionale): <cartella>\light\<primi 16 esadecimali dello SHA-256 dei byte
# dell'originale>.jpg, JPEG qualita Quality, larghezza min(Width, originale), altezza proporzionale, fondo bianco, senza metadati.
# Si ignorano i file "_nome" (miniature del gestionale). Nessuna copia per: formato diverso da JPEG/PNG, orientamento EXIF diverso da 1, un pixel con alfa < MinAlpha (letto a 32 bit,
# vale anche per le PNG a palette), copia non piu leggera di MinSaving. Gli originali non si toccano; si scrive solo in light\.
# Senza -Apply conta soltanto. -Apply -Prune cancella in light\ solo i file <16 esadecimali>.jpg che non corrispondono a nessun
# originale della cartella e piu vecchi di PruneAgeHours. Si puo rilanciare: salta le copie gia presenti e della misura giusta.
# Uso: powershell -NoProfile -ExecutionPolicy RemoteSigned -File Update-KeepStoreBannerImages.ps1 -Folder "<sito>\Public\assets\images\banner,<sito>\Public\assets\images\slideshows" [-Apply] [-Prune]

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Drawing
if ($Width -lt 200 -or $Width -gt 4000) { throw 'Width fuori intervallo (200-4000).' }
if ($Quality -lt 30 -or $Quality -gt 100) { throw 'Quality fuori intervallo (30-100).' }
if ($MinSaving -lt 0 -or $MinSaving -ge 1) { throw 'MinSaving fuori intervallo (0-0,99).' }
try { (Get-Process -Id $PID).PriorityClass = 'BelowNormal' } catch { }

$jpegCodec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.FormatID -eq [Drawing.Imaging.ImageFormat]::Jpeg.Guid } | Select-Object -First 1
$sha = [Security.Cryptography.SHA256]::Create()
$pruneBefore = [DateTime]::UtcNow.AddHours(-$PruneAgeHours)

function Get-MinAlpha([Drawing.Image]$img) {
    # Copia a 32 bit ARGB: le PNG a palette con trasparenza (tRNS) diventano alfa veri.
    $bmp = New-Object Drawing.Bitmap($img.Width, $img.Height, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $g = [Drawing.Graphics]::FromImage($bmp)
        try { $g.CompositingMode = 'SourceCopy'; $g.DrawImage($img, 0, 0, $img.Width, $img.Height) } finally { $g.Dispose() }
        $rect = New-Object Drawing.Rectangle(0, 0, $bmp.Width, $bmp.Height)
        $data = $bmp.LockBits($rect, 'ReadOnly', [Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $bytes = New-Object byte[] ($data.Stride * $data.Height)
            [Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
        } finally { $bmp.UnlockBits($data) }
        $min = 255
        for ($i = 3; $i -lt $bytes.Length; $i += 4) { if ($bytes[$i] -lt $min) { $min = $bytes[$i]; if ($min -eq 0) { break } } }
        return $min
    } finally { $bmp.Dispose() }
}

function Get-Size([string]$path) {
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try { $img = [Drawing.Image]::FromStream($fs, $false, $false); try { return @($img.Width, $img.Height) } finally { $img.Dispose() } } finally { $fs.Dispose() }
}

# SITE-BANNER-LIGHT-1B: una copia vale solo se si legge, ha la misura attesa e termina con FF D9 (upload interrotto = coda mancante).
function Test-JpegEnd([string]$path) {
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try { if ($fs.Length -lt 4) { return $false }; $null = $fs.Seek(-2, 'End'); return ($fs.ReadByte() -eq 0xFF -and $fs.ReadByte() -eq 0xD9) } finally { $fs.Dispose() }
}
function Test-LightCopy([string]$path, [int]$w, [int]$h) {
    try { $s = Get-Size $path; return ($s[0] -eq $w -and [Math]::Abs($s[1] - $h) -le 1 -and (Test-JpegEnd $path)) } catch { return $false }
}

$plan = 0; $written = 0; $skipped = 0; $transparent = 0; $exif = 0; $noSaving = 0; $other = 0; $errors = 0; $pruned = 0; $bytesBefore = 0L; $bytesAfter = 0L
# Con powershell -File piu cartelle arrivano come un solo testo: si dividono su virgola o punto e virgola.
$folders = @($Folder | ForEach-Object { $_ -split '[,;]' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
foreach ($raw in $folders) {
    $folderPath = [IO.Path]::GetFullPath($raw).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $folderPath -PathType Container)) { Write-Host ('BANNERS_ERROR cartella non trovata: ' + $folderPath); $errors++; continue }
    if (((Get-Item -LiteralPath $folderPath).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Write-Host ('BANNERS_ERROR cartella collegata altrove: ' + $folderPath); $errors++; continue }
    $lightPath = Join-Path $folderPath 'light'
    Write-Host ('BANNERS_FOLDER ' + $folderPath)
    $known = New-Object 'Collections.Generic.HashSet[string]'
    foreach ($file in @(Get-ChildItem -LiteralPath $folderPath -File)) {
        if (($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
        if ($file.Name -notmatch '(?i)\.(jpe?g|png)$') { $other++; continue }
        # "_nome": miniatura da 150 px che il gestionale (FtpFoto) crea accanto al banner; il sito non la mostra nella HOME.
        if ($file.Name.StartsWith('_')) { continue }
        $tmp = $null
        try {
            if ($file.Length -le 0 -or $file.Length -gt $MaxSourceBytes) { throw ('originale vuoto o oltre ' + [int]($MaxSourceBytes / 1MB) + ' MB') }
            $bytes = [IO.File]::ReadAllBytes($file.FullName)
            $hex = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '').Substring(0, 16).ToLowerInvariant()
            $null = $known.Add($hex + '.jpg')
            $target = Join-Path $lightPath ($hex + '.jpg')
            $ms = New-Object IO.MemoryStream(, $bytes)
            $img = [Drawing.Image]::FromStream($ms, $true, $true)
            try {
                if ($img.RawFormat.Guid -ne [Drawing.Imaging.ImageFormat]::Jpeg.Guid -and $img.RawFormat.Guid -ne [Drawing.Imaging.ImageFormat]::Png.Guid) { throw 'formato reale diverso da JPEG o PNG' }
                $tw = [Math]::Min($Width, $img.Width)
                $th = [int][Math]::Max(1, [Math]::Round($img.Height * $tw / [double]$img.Width, [MidpointRounding]::AwayFromZero))
                if ((Test-Path -LiteralPath $target) -and (Test-LightCopy $target $tw $th)) { $skipped++; continue }
                $orientation = 1
                if ($img.PropertyIdList -contains 0x0112) { try { $orientation = [int][BitConverter]::ToUInt16($img.GetPropertyItem(0x0112).Value, 0) } catch { $orientation = 1 } }
                if ($orientation -ne 1) { $exif++; continue }
                if ([Drawing.Image]::IsAlphaPixelFormat($img.PixelFormat) -or ($img.Flags -band 0x2) -ne 0) {
                    $lowestAlpha = Get-MinAlpha $img
                    if ($lowestAlpha -lt $MinAlpha) { $transparent++; continue }
                }
                $bmp = New-Object Drawing.Bitmap($tw, $th, [Drawing.Imaging.PixelFormat]::Format24bppRgb)
                try {
                    $g = [Drawing.Graphics]::FromImage($bmp)
                    try {
                        $g.Clear([Drawing.Color]::White); $g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'HighQuality'; $g.SmoothingMode = 'HighQuality'; $g.CompositingQuality = 'HighQuality'
                        $attr = New-Object Drawing.Imaging.ImageAttributes; $attr.SetWrapMode([Drawing.Drawing2D.WrapMode]::TileFlipXY)
                        $g.DrawImage($img, (New-Object Drawing.Rectangle(0, 0, $tw, $th)), 0, 0, $img.Width, $img.Height, [Drawing.GraphicsUnit]::Pixel, $attr); $attr.Dispose()
                    } finally { $g.Dispose() }
                    $ep = New-Object Drawing.Imaging.EncoderParameters(1); $ep.Param[0] = New-Object Drawing.Imaging.EncoderParameter([Drawing.Imaging.Encoder]::Quality, [long]$Quality)
                    $ms = New-Object IO.MemoryStream; $bmp.Save($ms, $jpegCodec, $ep)
                } finally { $bmp.Dispose() }
            } finally { $img.Dispose() }
            if ($ms.Length -gt [long]($bytes.Length * (1.0 - $MinSaving))) { $noSaving++; continue }
            if (-not $Apply) { $plan++; continue }
            if (-not (Test-Path -LiteralPath $lightPath)) { New-Item -ItemType Directory -Path $lightPath | Out-Null }
            $tmp = Join-Path $lightPath ($hex + '.' + [Guid]::NewGuid().ToString('N') + '.kstmp')
            [IO.File]::WriteAllBytes($tmp, $ms.ToArray())
            if (-not (Test-LightCopy $tmp $tw $th)) { throw 'copia scritta non valida (misura o fine JPEG)' }
            if (Test-Path -LiteralPath $target) { [IO.File]::Replace($tmp, $target, [NullString]::Value) } else { [IO.File]::Move($tmp, $target) }
            $tmp = $null
            $written++; $bytesBefore += $bytes.Length; $bytesAfter += $ms.Length
        } catch {
            $errors++; Write-Host ('BANNERS_ERROR ' + $file.Name + ': ' + $_.Exception.Message)
        } finally {
            if ($tmp -and (Test-Path -LiteralPath $tmp)) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        }
    }
    if ($Apply -and $Prune -and (Test-Path -LiteralPath $lightPath)) {
        foreach ($f in @(Get-ChildItem -LiteralPath $lightPath -File | Where-Object { $_.Name -cmatch '^[0-9a-f]{16}\.jpg$' -and -not $known.Contains($_.Name) -and $_.LastWriteTimeUtc -lt $pruneBefore })) {
            try { Remove-Item -LiteralPath $f.FullName -Force; $pruned++ } catch { $errors++; Write-Host ('BANNERS_ERROR pulizia ' + $f.Name + ': ' + $_.Exception.Message) }
        }
    }
}
if (-not $Apply) { Write-Host ('BANNERS_PLAN da_fare=' + $plan + ' (nessun file scritto: aggiungi -Apply)') }
Write-Host ('BANNERS_DONE written=' + $written + ' skipped=' + $skipped + ' transparent=' + $transparent + ' exif=' + $exif + ' no_saving=' + $noSaving +
            ' other_formats=' + $other + ' errors=' + $errors + ' pruned=' + $pruned + ' kb_before=' + [int]($bytesBefore / 1KB) + ' kb_after=' + [int]($bytesAfter / 1KB))
if ($errors -gt 0) { exit 2 }
exit 0
