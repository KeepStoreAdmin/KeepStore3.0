[CmdletBinding()]
param([string]$OutDir = '', [string]$FontFile = '')

# VETRINA-INTERNA-DESIGN-1A. Genera i 4 bollini standard della vetrina per TV e totem in Public/assets/images/bollini: etichette piatte
# 800x400 con angoli arrotondati, testo maiuscolo in Arial Bold (carattere di sistema, come il sito), colori con un ruolo (blu novita,
# rosso offerta come lo sconto del sito, giallo sottocosto). Stessi nomi e formati di sempre (il database salva il nome del file).
# GIF: tavolozza di 256 sfumature esatte fra rosso e bianco (niente retinatura); JPG e GIF hanno bianco solo negli angoli, fuori
# dall'etichetta (il bollino sta sulla scheda bianca della foto). I byte cambiano fra build di Windows: i test decodificano, non confrontano.
# Uso: powershell -File Tools/New-KeepStoreBollini.ps1 [-OutDir <cartella>] [-FontFile <ttf>]. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
if ($OutDir -eq '') { $OutDir = Join-Path $root 'Public\assets\images\bollini' }
if ($FontFile -eq '') { $FontFile = Join-Path $env:WINDIR 'Fonts\arialbd.ttf' }
$fonts = New-Object System.Drawing.Text.PrivateFontCollection
$fonts.AddFontFile($FontFile)
$family = $fonts.Families[0]
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }

$W = 800; $H = 400; $R = 40; $Pad = 56
function New-RoundRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure(); return $p
}
function Get-FitSize([System.Drawing.Graphics]$g, [string]$text, [float]$maxW, [float]$maxH) {
    $size = $maxH
    while ($size -gt 10) {
        $f = New-Object System.Drawing.Font($family, $size, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $m = $g.MeasureString($text, $f, [System.Drawing.PointF]::Empty, [System.Drawing.StringFormat]::GenericTypographic)
        $f.Dispose()
        if ($m.Width -le $maxW) { return $size }
        $size -= 2
    }
    return $size
}
function Draw-Line([System.Drawing.Graphics]$g, [string]$text, [float]$size, [System.Drawing.Color]$color, [float]$cx, [float]$top, [float]$spacing) {
    $f = New-Object System.Drawing.Font($family, $size, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $fmt = [System.Drawing.StringFormat]::GenericTypographic
    $b = New-Object System.Drawing.SolidBrush($color)
    $m = $g.MeasureString($text, $f, [System.Drawing.PointF]::Empty, $fmt)
    $g.DrawString($text, $f, $b, [float]($cx - $m.Width / 2), $top, $fmt)
    $b.Dispose(); $f.Dispose()
}
# Stella a quattro punte (scintilla) per la novita
function Draw-Spark([System.Drawing.Graphics]$g, [float]$cx, [float]$cy, [float]$r, [System.Drawing.Color]$color) {
    $k = $r * 0.28
    $pts = @(
        ([System.Drawing.PointF]::new($cx, $cy - $r)), ([System.Drawing.PointF]::new($cx + $k, $cy - $k)),
        ([System.Drawing.PointF]::new($cx + $r, $cy)), ([System.Drawing.PointF]::new($cx + $k, $cy + $k)),
        ([System.Drawing.PointF]::new($cx, $cy + $r)), ([System.Drawing.PointF]::new($cx - $k, $cy + $k)),
        ([System.Drawing.PointF]::new($cx - $r, $cy)), [System.Drawing.PointF]::new($cx - $k, $cy - $k))
    $b = New-Object System.Drawing.SolidBrush($color); $g.FillPolygon($b, [System.Drawing.PointF[]]$pts); $b.Dispose()
}
function New-Label([string]$kicker, [string]$main, [System.Drawing.Color]$bg, [System.Drawing.Color]$bg2, [System.Drawing.Color]$fg, [System.Drawing.Color]$kickerColor, [System.Drawing.Color]$matte, [switch]$Spark) {
    $bmp = New-Object System.Drawing.Bitmap($W, $H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'; $g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'HighQuality'
    $g.Clear($matte)
    $path = New-RoundRect 0 0 ($W - 1) ($H - 1) $R
    if ($bg2 -ne $bg) {
        $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Point(0, 0)), (New-Object System.Drawing.Point($W, $H)), $bg, $bg2)
    } else { $brush = New-Object System.Drawing.SolidBrush($bg) }
    $g.FillPath($brush, $path); $brush.Dispose()
    $left = $Pad; $usable = $W - 2 * $Pad
    if ($Spark) { Draw-Spark $g ($Pad + 46) ($H / 2) 46 $fg; $left = $Pad + 120; $usable = $W - $left - $Pad }
    $cx = $left + $usable / 2
    if ($kicker -ne '') {
        $ks = Get-FitSize $g $kicker $usable 92
        $ms = Get-FitSize $g $main $usable 170
        $total = $ks * 0.98 + $ms * 0.98
        $top = ($H - $total) / 2 - $ks * 0.06
        Draw-Line $g $kicker $ks $kickerColor $cx $top 0
        Draw-Line $g $main $ms $fg $cx ($top + $ks * 0.98) 0
    } else {
        $ms = Get-FitSize $g $main $usable 190
        Draw-Line $g $main $ms $fg $cx (($H - $ms * 0.98) / 2 - $ms * 0.04) 0
    }
    $g.Dispose()
    return $bmp
}
function Save-Png($bmp, [string]$name) { $bmp.Save((Join-Path $OutDir $name), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose() }
function Save-Jpg($bmp, [string]$name) {
    $codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
    $p = New-Object System.Drawing.Imaging.EncoderParameters(1)
    $p.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]95)
    $bmp.Save((Join-Path $OutDir $name), $codec, $p); $bmp.Dispose()
}
# GIF senza retinatura: tutti i pixel stanno sulla retta fra due colori (fondo e bianco), quindi una tavolozza di 256 sfumature fra i due e esatta
function Save-GifTwoColor($bmp, [string]$name, [System.Drawing.Color]$a, [System.Drawing.Color]$b) {
    $idx = New-Object System.Drawing.Bitmap($W, $H, [System.Drawing.Imaging.PixelFormat]::Format8bppIndexed)
    $pal = $idx.Palette
    for ($i = 0; $i -lt 256; $i++) {
        $t = $i / 255.0
        $pal.Entries[$i] = [System.Drawing.Color]::FromArgb(255, [int][Math]::Round($a.R + ($b.R - $a.R) * $t), [int][Math]::Round($a.G + ($b.G - $a.G) * $t), [int][Math]::Round($a.B + ($b.B - $a.B) * $t))
    }
    $idx.Palette = $pal
    $rect = New-Object System.Drawing.Rectangle(0, 0, $W, $H)
    $src = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $dst = $idx.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly, [System.Drawing.Imaging.PixelFormat]::Format8bppIndexed)
    $sb = New-Object byte[] ($src.Stride * $H); [Runtime.InteropServices.Marshal]::Copy($src.Scan0, $sb, 0, $sb.Length)
    $db = New-Object byte[] ($dst.Stride * $H)
    $den = [double](($b.R - $a.R) * ($b.R - $a.R) + ($b.G - $a.G) * ($b.G - $a.G) + ($b.B - $a.B) * ($b.B - $a.B))
    for ($y = 0; $y -lt $H; $y++) {
        for ($x = 0; $x -lt $W; $x++) {
            $o = $y * $src.Stride + 4 * $x
            $t = (($sb[$o + 2] - $a.R) * ($b.R - $a.R) + ($sb[$o + 1] - $a.G) * ($b.G - $a.G) + ($sb[$o] - $a.B) * ($b.B - $a.B)) / $den
            if ($t -lt 0) { $t = 0 } elseif ($t -gt 1) { $t = 1 }
            $db[$y * $dst.Stride + $x] = [byte][Math]::Round($t * 255)
        }
    }
    [Runtime.InteropServices.Marshal]::Copy($db, 0, $dst.Scan0, $db.Length)
    $bmp.UnlockBits($src); $idx.UnlockBits($dst)
    $idx.Save((Join-Path $OutDir $name), [System.Drawing.Imaging.ImageFormat]::Gif)
    $idx.Dispose(); $bmp.Dispose()
}

$white = [System.Drawing.Color]::White
$blue = [System.Drawing.Color]::FromArgb(0x00, 0x4E, 0xC3)
$red = [System.Drawing.Color]::FromArgb(0xD8, 0x00, 0x27)
$darkRed = [System.Drawing.Color]::FromArgb(0x9E, 0x00, 0x1C)
$yellow = [System.Drawing.Color]::FromArgb(0xFF, 0xD2, 0x00)
$ink = [System.Drawing.Color]::FromArgb(0x11, 0x11, 0x11)

Save-Png (New-Label '' ('NOVIT' + [char]0x00C0) $blue $blue $white $white ([System.Drawing.Color]::Transparent) -Spark) 'novita.png'
Save-GifTwoColor (New-Label 'OFFERTA' 'SPECIALE' $red $red $white $white $white) 'offertaSpeciale.gif' $red $white
Save-Jpg (New-Label '' 'SOTTOCOSTO' $yellow $yellow $ink $ink $white) 'sottocosto.jpg'
Save-Png (New-Label 'SUPER' 'OFFERTA' $red $darkRed $white $white ([System.Drawing.Color]::Transparent)) 'superOfferta.png'
Write-Host 'BOLLINI_OK'
