[CmdletBinding()]
param()
# SITE-BANNER-LIGHT-1A - copia leggera dei banner della HOME: <cartella>/light/<16 esadecimali dello SHA-256 dell'originale>.jpg,
# larghezza min(1200, originale), JPEG 82. Il sito la usa nei due src solo se esiste e ha la misura attesa; altrimenti l'originale.
# (U) StorefrontBannerImage.LightUrl compilato su una cartella temporanea; (R) script Update-KeepStoreBannerImages.ps1;
# (S) sorgenti; (M) mutazioni. Nessun browser, nessun database, nessuna rete. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$fail = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }
function Read-Src([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel)) }
$sha = [Security.Cryptography.SHA256]::Create()
function Get-Hex([string]$path) { return ([BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($path))).Replace('-', '').Substring(0, 16).ToLowerInvariant()) }

# Foto "fotografica" (rumore a blocchi): il PNG pesa molto, il JPEG poco, come i banner veri.
function New-Photo([string]$path, [int]$w, [int]$h, [string]$kind = 'png', [int]$alphaTop = 255, [int]$seed = 1) {
    $bmp = New-Object Drawing.Bitmap($w, $h, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $rnd = New-Object Random($seed)
    $data = $bmp.LockBits((New-Object Drawing.Rectangle(0, 0, $w, $h)), 'WriteOnly', [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $px = New-Object byte[] ($data.Stride * $h)
    for ($y = 0; $y -lt $h; $y++) { $row = $y * $data.Stride; for ($x = 0; $x -lt $w; $x++) { $i = $row + 4 * $x; $px[$i] = [byte](($x * 200 / $w) + $rnd.Next(40)); $px[$i + 1] = [byte](($y * 200 / $h) + $rnd.Next(40)); $px[$i + 2] = [byte]((($x + $y + $seed * 37) % 200) + $rnd.Next(40)); $px[$i + 3] = 255 } }
    [Runtime.InteropServices.Marshal]::Copy($px, 0, $data.Scan0, $px.Length); $bmp.UnlockBits($data)
    if ($alphaTop -lt 255) { for ($x = 0; $x -lt $w; $x++) { $c = $bmp.GetPixel($x, 0); $bmp.SetPixel($x, 0, [Drawing.Color]::FromArgb($alphaTop, $c.R, $c.G, $c.B)) } }
    if ($kind -eq 'jpg') { $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Jpeg) } else { $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Png) }
    $bmp.Dispose()
}
function New-Jpeg([string]$path, [int]$w, [int]$h) {
    $bmp = New-Object Drawing.Bitmap($w, $h, [Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [Drawing.Graphics]::FromImage($bmp); $g.Clear([Drawing.Color]::SteelBlue); $g.Dispose()
    $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose()
}

function Test-Unit([string]$vbSource, [string]$headerSource) {
    $bad = New-Object Collections.Generic.List[string]
    $dir = Join-Path $env:TEMP ('ks-bannerlight-' + [Guid]::NewGuid().ToString('N'))
    $banner = Join-Path $dir 'banner'; $light = Join-Path $banner 'light'; $other = Join-Path $dir 'altro'
    New-Item -ItemType Directory -Force -Path $light, $other | Out-Null
    try {
        $suffix = [Guid]::NewGuid().ToString('N').Substring(0, 8)
        $body = $vbSource.Replace('Public NotInheritable Class StorefrontBannerImage', 'Public NotInheritable Class KsBanner' + $suffix).Replace('KeepStoreImageHeader.', 'KsHeader' + $suffix + '.') +
                "`r`n" + $headerSource.Replace('Public NotInheritable Class KeepStoreImageHeader', 'Public NotInheritable Class KsHeader' + $suffix)
        $imports = @([regex]::Matches($body, '(?m)^Imports [^\r\n]+') | ForEach-Object { $_.Value.Trim() } | Sort-Object -Unique)
        $src = ($imports -join "`r`n") + "`r`n" + [regex]::Replace($body, '(?m)^Imports [^\r\n]+\r?\n', '')
        Add-Type -TypeDefinition $src -Language VisualBasic -ReferencedAssemblies @('System.dll', 'System.Web.dll', 'System.Core.dll') | Out-Null
        $t = ('KsBanner' + $suffix) -as [type]
        $map = [Func[string, string]] { param($v) if ($v -like '/Public/assets/images/banner/*') { return Join-Path $banner ($v.Substring('/Public/assets/images/banner/'.Length)) } elseif ($v -like '/Public/assets/images/slideshows/*') { return Join-Path $dir ('slideshows\' + $v.Substring('/Public/assets/images/slideshows/'.Length)) } else { return Join-Path $other 'x' } }
        function L([string]$url) { return $t::LightUrl($url, $map) }
        $base = '/Public/assets/images/banner/'
        New-Photo (Join-Path $banner 'a.png') 1600 746; $ha = Get-Hex (Join-Path $banner 'a.png'); New-Jpeg (Join-Path $light ($ha + '.jpg')) 1200 560
        New-Photo (Join-Path $banner 'b.png') 1200 560 -seed 2; $hb = Get-Hex (Join-Path $banner 'b.png'); New-Jpeg (Join-Path $light ($hb + '.jpg')) 120 56
        New-Photo (Join-Path $banner 'c.png') 1200 560 -seed 3
        New-Photo (Join-Path $banner 'Promo 50%.png') 800 400 -seed 4; $hp = Get-Hex (Join-Path $banner 'Promo 50%.png'); New-Jpeg (Join-Path $light ($hp + '.jpg')) 800 400
        New-Photo (Join-Path $banner 'd.png') 1200 560 -seed 5; $hd = Get-Hex (Join-Path $banner 'd.png'); New-Jpeg (Join-Path $light ($hd + '.jpg')) 1200 561
        if ((L ($base + 'a.png')) -ne ($base + 'light/' + $ha + '.jpg')) { $bad.Add('U01 copia valida: ' + (L ($base + 'a.png'))) }
        if ((L ($base + 'b.png')) -ne ($base + 'b.png')) { $bad.Add('U02 copia di altra misura') }
        if ((L ($base + 'c.png')) -ne ($base + 'c.png')) { $bad.Add('U03 copia assente') }
        if ((L ($base + 'Promo 50%.png')) -ne ($base + 'light/' + $hp + '.jpg')) { $bad.Add('U04 nome con spazio e %') }
        if ((L ($base + 'd.png')) -ne ($base + 'light/' + $hd + '.jpg')) { $bad.Add('U05 tolleranza di 1 px') }
        foreach ($u in @('', 'https://cdn.example.com/a.png', '/Public/assets/images/articoli/a.png', '/Public/assets/images/banner/sub/a.png', '/Public/assets/images/banner/light/' + $ha + '.jpg', '/Public/assets/images/banner/a.png?x=1')) { if ((L $u) -ne $u) { $bad.Add('U06 invariato: ' + $u) } }
        # U07 originale sostituito con lo stesso nome: impronta nuova, la copia vecchia non vale piu
        New-Photo (Join-Path $banner 'a.png') 1600 746 -seed 9
        [IO.File]::SetLastWriteTimeUtc((Join-Path $banner 'a.png'), [DateTime]::UtcNow.AddMinutes(1))
        if ((L ($base + 'a.png')) -ne ($base + 'a.png')) { $bad.Add('U07 originale cambiato') }
        # U08 copia cancellata dopo la prima lettura
        if ((L ($base + 'Promo 50%.png')) -ne ($base + 'light/' + $hp + '.jpg')) { $bad.Add('U08 prima lettura') }
        Remove-Item -LiteralPath (Join-Path $light ($hp + '.jpg'))
        if ((L ($base + 'Promo 50%.png')) -ne ($base + 'Promo 50%.png')) { $bad.Add('U08 copia cancellata ancora servita') }
    } catch { $bad.Add('eccezione: ' + $_.Exception.Message) }
    finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
    return $bad.ToArray()
}

function Invoke-Script([string]$scriptText, [string[]]$scriptArgs) {
    $tmp = Join-Path $env:TEMP ('ks-banner-script-' + [Guid]::NewGuid().ToString('N') + '.ps1')
    [IO.File]::WriteAllText($tmp, $scriptText, (New-Object Text.UTF8Encoding($false)))
    try { $out = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $tmp @scriptArgs 2>&1 | Out-String } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    return $out
}

function Test-Script([string]$scriptText) {
    $bad = New-Object Collections.Generic.List[string]
    $dir = Join-Path $env:TEMP ('ks-bannerscript-' + [Guid]::NewGuid().ToString('N'))
    $f1 = Join-Path $dir 'site1\banner'; $f2 = Join-Path $dir 'site2\slideshows'
    New-Item -ItemType Directory -Force -Path $f1, $f2 | Out-Null
    try {
        New-Photo (Join-Path $f1 'grande.png') 1600 746
        New-Photo (Join-Path $f1 'quasi opaco.png') 1200 560 -alphaTop 249 -seed 2
        New-Photo (Join-Path $f1 'trasparente.png') 1200 560 -alphaTop 100 -seed 3
        New-Jpeg (Join-Path $f2 'leggero.jpg') 600 300
        New-Photo (Join-Path $f1 '_grande.png') 400 187 -seed 7
        New-Photo (Join-Path $f2 'medio.png') 900 420 -seed 4
        # Orientamento EXIF 6: tag copiato da un JPEG con la proprieta impostata
        $bmp = New-Object Drawing.Bitmap(1200, 560); $g = [Drawing.Graphics]::FromImage($bmp); $g.Clear([Drawing.Color]::Red); $g.Dispose()
        $pi = [Runtime.Serialization.FormatterServices]::GetUninitializedObject([Drawing.Imaging.PropertyItem]); $pi.Id = 0x0112; $pi.Type = 3; $pi.Len = 2; $pi.Value = [byte[]](6, 0); $bmp.SetPropertyItem($pi)
        $bmp.Save((Join-Path $f2 'ruotato.jpg'), [Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose()
        $before = @(Get-ChildItem -LiteralPath $f1, $f2 -Recurse -File | ForEach-Object { $_.FullName + '|' + $_.Length + '|' + $_.LastWriteTimeUtc.Ticks })
        $o0 = Invoke-Script $scriptText @('-Folder', ($f1 + ',' + $f2))
        $after0 = @(Get-ChildItem -LiteralPath $f1, $f2 -Recurse -File | ForEach-Object { $_.FullName + '|' + $_.Length + '|' + $_.LastWriteTimeUtc.Ticks })
        if (($before -join ';') -ne ($after0 -join ';') -or (Test-Path (Join-Path $f1 'light'))) { $bad.Add('R01 senza -Apply ha scritto') }
        if ($o0 -notmatch 'BANNERS_PLAN da_fare=3') { $bad.Add('R01 piano: ' + ($o0 -split "`n" | Select-String 'BANNERS_PLAN')) }
        $o1 = Invoke-Script $scriptText @('-Folder', ($f1 + ',' + $f2), '-Apply')
        if ($o1 -notmatch 'BANNERS_DONE written=3 skipped=0 transparent=1 exif=1 no_saving=1 ') { $bad.Add('R02 conteggi: ' + ($o1 -split "`n" | Select-String 'BANNERS_DONE')) }
        $expect = @(@($f1, 'grande.png', 1200, 560), @($f1, 'quasi opaco.png', 1200, 560), @($f2, 'medio.png', 900, 420))
        foreach ($e in $expect) {
            $p = Join-Path $e[0] ('light\' + (Get-Hex (Join-Path $e[0] $e[1])) + '.jpg')
            if (-not (Test-Path -LiteralPath $p)) { $bad.Add('R03 copia mancante: ' + $e[1]); continue }
            $img = [Drawing.Image]::FromFile($p)
            try { if ($img.Width -ne $e[2] -or $img.Height -ne $e[3] -or $img.RawFormat.Guid -ne [Drawing.Imaging.ImageFormat]::Jpeg.Guid -or $img.PropertyIdList.Count -gt 3) { $bad.Add('R03 misura o formato: ' + $e[1] + ' ' + $img.Width + 'x' + $img.Height) } } finally { $img.Dispose() }
        }
        foreach ($n in @('trasparente.png', '_grande.png')) { if (Test-Path -LiteralPath (Join-Path $f1 ('light\' + (Get-Hex (Join-Path $f1 $n)) + '.jpg'))) { $bad.Add('R04 copia di un banner trasparente') } }
        foreach ($n in @('leggero.jpg', 'ruotato.jpg')) { if (Test-Path -LiteralPath (Join-Path $f2 ('light\' + (Get-Hex (Join-Path $f2 $n)) + '.jpg'))) { $bad.Add('R05 copia non dovuta: ' + $n) } }
        if (@(Get-ChildItem -LiteralPath $f1, $f2 -Recurse -Filter '*.kstmp').Count -gt 0) { $bad.Add('R06 file temporanei rimasti') }
        $o2 = Invoke-Script $scriptText @('-Folder', ($f1 + ',' + $f2), '-Apply')
        if ($o2 -notmatch 'BANNERS_DONE written=0 skipped=3 ') { $bad.Add('R07 secondo giro: ' + ($o2 -split "`n" | Select-String 'BANNERS_DONE')) }
        # Pulizia: un'orfana vecchia si cancella; un'orfana recente e un file non esadecimale restano; le copie valide restano
        $old = Join-Path $f1 'light\0123456789abcdef.jpg'; $new = Join-Path $f1 'light\fedcba9876543210.jpg'; $foreign = Join-Path $f1 'light\logo.jpg'
        foreach ($p in @($old, $new, $foreign)) { New-Jpeg $p 100 50 }
        [IO.File]::SetLastWriteTimeUtc($old, [DateTime]::UtcNow.AddDays(-3)); [IO.File]::SetLastWriteTimeUtc($foreign, [DateTime]::UtcNow.AddDays(-3))
        $null = Invoke-Script $scriptText @('-Folder', $f1, '-Prune')
        if (-not (Test-Path -LiteralPath $old)) { $bad.Add('R08 -Prune senza -Apply ha cancellato') }
        $o3 = Invoke-Script $scriptText @('-Folder', $f1, '-Apply', '-Prune')
        if ((Test-Path -LiteralPath $old) -or -not (Test-Path -LiteralPath $new) -or -not (Test-Path -LiteralPath $foreign)) { $bad.Add('R08 pulizia: ' + ($o3 -split "`n" | Select-String 'BANNERS_DONE')) }
        if (-not (Test-Path -LiteralPath (Join-Path $f1 ('light\' + (Get-Hex (Join-Path $f1 'grande.png')) + '.jpg')))) { $bad.Add('R08 cancellata una copia valida') }
    } catch { $bad.Add('eccezione: ' + $_.Exception.Message) }
    finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
    return $bad.ToArray()
}

function Test-Source([string]$aspx, [string]$codeVb) {
    $bad = New-Object Collections.Generic.List[string]
    if (([regex]::Matches($aspx, [regex]::Escape(" src='<%# SafeText(HeroImageSrc(Eval(""Image""))) %>'"))).Count -ne 2) { $bad.Add('S01 i due src usano HeroImageSrc') }
    if ($aspx.Contains("src='<%# SafeText(ResolveHeroSlideImage(")) { $bad.Add('S02 nessun src rimasto sull''originale') }
    if ([regex]::Matches($aspx, [regex]::Escape('<%# HeroImageSizeAttributes(Eval("Image")) %>')).Count -ne 2) { $bad.Add('S03 dimensioni dall''originale') }
    if (-not $codeVb.Contains("Protected Function HeroImageSrc(ByVal value As Object) As String`r`n        Return StorefrontBannerImage.LightUrl(ResolveHeroSlideImage(value, String.Empty))")) { $bad.Add('S04 HeroImageSrc') }
    if ($codeVb -match 'Return StorefrontBannerImage\.LightUrl\(ResolveProjectImage') { $bad.Add('S05 resolver e filtro restano sull''originale') }
    return $bad.ToArray()
}

$lightPath = Join-Path $root 'App_Code\StorefrontBannerImage.vb'; $headerPath = Join-Path $root 'App_Code\KeepStoreImageHeader.vb'; $scriptPath = Join-Path $root 'Tools\Update-KeepStoreBannerImages.ps1'
foreach ($p in @($lightPath, $headerPath, $scriptPath)) { if (-not (Test-Path -LiteralPath $p)) { Note $false ('file presente: ' + (Split-Path -Leaf $p)) } }
if ($fail.Count -gt 0) { Write-Host ('BANNER_LIGHT FAIL ' + $fail.Count); exit 1 }
$lightVb = [IO.File]::ReadAllText($lightPath); $headerVb = [IO.File]::ReadAllText($headerPath); $scriptText = [IO.File]::ReadAllText($scriptPath)
$aspx = Read-Src 'Default.aspx'; $codeVb = Read-Src 'Default.aspx.vb'

Write-Host '(U) StorefrontBannerImage'
$u = @(Test-Unit $lightVb $headerVb); Note ($u.Count -eq 0) ('U01-U08' + $(if ($u.Count) { ' - ' + ($u -join '; ') } else { '' }))
Write-Host '(R) Update-KeepStoreBannerImages'
$r = @(Test-Script $scriptText); Note ($r.Count -eq 0) ('R01-R08' + $(if ($r.Count) { ' - ' + ($r -join '; ') } else { '' }))
Write-Host '(S) sorgenti'
$s = @(Test-Source $aspx $codeVb); Note ($s.Count -eq 0) ('S01-S05' + $(if ($s.Count) { ' - ' + ($s -join '; ') } else { '' }))

Write-Host '(M) mutazioni'
$mutants = @(
    @('M1 misura della copia ignorata', 'u', 'If size Is Nothing OrElse size(0) <> expectedWidth OrElse Math.Abs(size(1) - expectedHeight) > 1 Then Return url', 'If size Is Nothing Then Return url'),
    @('M2 copia presa per nome e non per impronta', 'u', 'cached.Ticks = info.LastWriteTimeUtc.Ticks AndAlso cached.Length = info.Length', 'True'),
    @('M3 trasparenza ignorata', 'r', 'if ($lowestAlpha -lt $MinAlpha)', 'if ($false)'),
    @('M4 risparmio ignorato', 'r', 'if ($ms.Length -gt [long]($bytes.Length * (1.0 - $MinSaving)))', 'if ($false)'),
    @('M5 pulizia senza controllo dell''eta', 'r', '-and $_.LastWriteTimeUtc -lt $pruneBefore', ''),
    @('M6 scrittura senza -Apply', 'r', 'if (-not $Apply) { $plan++; continue }', 'if ($false) { $plan++; continue }')
)
foreach ($mu in $mutants) {
    $text = if ($mu[1] -eq 'u') { $lightVb } else { $scriptText }
    if (-not $text.Contains($mu[2])) { Note $false ($mu[0] + ': ancora non trovata'); continue }
    $m = $text.Replace($mu[2], $mu[3])
    $mb = @(if ($mu[1] -eq 'u') { Test-Unit $m $headerVb } else { Test-Script $m })
    Note ($mb.Count -gt 0) ($mu[0] + ' -> rossa (' + $mb.Count + ')')
}
if ($fail.Count -gt 0) { Write-Host ('BANNER_LIGHT FAIL ' + $fail.Count); exit 1 }
Write-Host 'BANNER_LIGHT PASS'
exit 0
