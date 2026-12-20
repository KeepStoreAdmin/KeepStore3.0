[CmdletBinding()]
param()
# SITE-CARDS-THUMB-1A - le schede prodotto (catalogo, HOME, elenchi della scheda prodotto) usano la miniatura "_nome"
# solo se e larga almeno 400 px e non e piu vecchia dell'originale; altrimenti l'originale. Galleria, zoom, anteprima
# rapida (data-ks-img), visti di recente, JSON-LD, feed ed e-mail restano invariati. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$fail = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }
function Read-Src([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel)) }

function New-Photo([string]$path, [int]$w, [int]$h, [string]$kind = 'jpg') {
    $bmp = New-Object Drawing.Bitmap($w, $h)
    $g = [Drawing.Graphics]::FromImage($bmp); $g.Clear([Drawing.Color]::White); $g.FillRectangle([Drawing.Brushes]::SteelBlue, 0, 0, [int]($w / 2), [int]($h / 2)); $g.Dispose()
    if ($kind -eq 'png') { $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Png) } else { $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Jpeg) }
    $bmp.Dispose()
}
function Set-Age([string]$path, [int]$minutes) { [IO.File]::SetLastWriteTimeUtc($path, [DateTime]::UtcNow.AddMinutes($minutes)) }

function Test-Unit([string]$vbSource) {
    $bad = New-Object Collections.Generic.List[string]
    $dir = Join-Path $env:TEMP ('ks-cardthumb-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    try {
        $name = 'KsCardImg' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
        $src = $vbSource.Replace('Public NotInheritable Class StorefrontCardImage', 'Public NotInheritable Class ' + $name)
        Add-Type -TypeDefinition $src -Language VisualBasic -ReferencedAssemblies @('System.dll', 'System.Web.dll') | Out-Null
        $t = $name -as [type]
        $base = '/Public/assets/images/articoli/'
        function Card([string]$url) { return $t::CardUrl($url, $dir) }
        foreach ($p in @(@('a.jpg', 1200, 800), @('_a.jpg', 600, 400), @('b.jpg', 1200, 800), @('_b.jpg', 399, 266), @('c.jpg', 1200, 800), @('_c.jpg', 400, 266),
                         @('d.jpg', 1200, 800), @('_d.jpg', 150, 100), @('e.jpg', 1200, 800), @('f.jpg', 1200, 800), @('_f.jpg', 600, 400),
                         @('g.jpg', 1200, 800), @('_g.jpg', 600, 400), @('h.png', 1000, 1000, 'png'), @('_h.png', 600, 600, 'png'), @('nome con 100%.jpg', 900, 900), @('_nome con 100%.jpg', 600, 600))) {
            New-Photo (Join-Path $dir $p[0]) $p[1] $p[2] $(if ($p.Count -gt 3) { $p[3] } else { 'jpg' })
        }
        foreach ($n in @('_a.jpg', '_b.jpg', '_c.jpg', '_d.jpg', '_f.jpg', '_g.jpg', '_h.png', '_nome con 100%.jpg')) { Set-Age (Join-Path $dir $n) 1 }
        [IO.File]::WriteAllBytes((Join-Path $dir '_e.jpg'), [byte[]](1..120)); Set-Age (Join-Path $dir '_e.jpg') 1
        Set-Age (Join-Path $dir '_f.jpg') -60   # "_" piu vecchia dell'originale (foto cambiata, "_" non arrivata)
        $cases = @(
            @('a.jpg', '_a.jpg', 'U01 "_" da 600'), @('b.jpg', 'b.jpg', 'U02 "_" da 399 scartata'), @('c.jpg', '_c.jpg', 'U03 "_" da 400 usata'),
            @('d.jpg', 'd.jpg', 'U04 "_" da 150 scartata'), @('e.jpg', 'e.jpg', 'U05 "_" rotta scartata'), @('f.jpg', 'f.jpg', 'U06 "_" piu vecchia scartata'),
            @('h.png', '_h.png', 'U07 PNG da 600'), @('zz.jpg', 'zz.jpg', 'U08 "_" assente'), @('_a.jpg', '_a.jpg', 'U09 URL gia "_" invariato'),
            @('nome%20con%20100%25.jpg', '_nome%20con%20100%25.jpg', 'U10 nome codificato'))
        foreach ($c in $cases) { $got = Card ($base + $c[0]); if ($got -ne ($base + $c[1])) { $bad.Add($c[2] + ': ' + $got) } }
        foreach ($u in @('https://cdn.example.com/x.jpg', '/Public/assets/images/img/placeholder.svg', '', 'data:image/png;base64,AAAA')) { if ((Card $u) -ne $u) { $bad.Add('U11 invariato: ' + $u) } }
        # U12 la cache rilegge la "_" riscritta: da 150 (scartata) a 600 (usata)
        if ((Card ($base + 'd.jpg')) -ne ($base + 'd.jpg')) { $bad.Add('U12 prima lettura') }
        New-Photo (Join-Path $dir '_d.jpg') 600 400; Set-Age (Join-Path $dir '_d.jpg') 2
        if ((Card ($base + 'd.jpg')) -ne ($base + '_d.jpg')) { $bad.Add('U12 la cache non rilegge la "_" riscritta') }
        # U13 la "_" letta non resta bloccata
        $null = Card ($base + 'g.jpg'); try { [IO.File]::Open((Join-Path $dir '_g.jpg'), 'Open', 'ReadWrite', 'None').Dispose() } catch { $bad.Add('U13 file bloccato') }
    } catch { $bad.Add('eccezione: ' + $_.Exception.Message) }
    finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
    return $bad.ToArray()
}

function Test-Source([string]$cardVb, [string]$homeVb, [string]$cat, [string]$catVb, [string]$pdp, [string]$pdpVb) {
    $bad = New-Object Collections.Generic.List[string]
    if (-not $cardVb.Contains('Public Shared Function CardUrl(ByVal url As String) As String')) { $bad.Add('S01 CardUrl pubblico') }
    if ($cardVb -match 'System\.Drawing') { $bad.Add('S02 nessun System.Drawing') }
    if (([regex]::Matches($homeVb, [regex]::Escape('EncodeAttr(StorefrontCardImage.CardUrl(StorefrontProductImageSlots.CoverUrl(row)))'))).Count -ne 4) { $bad.Add('S03 HOME: src e data-src delle due schede') }
    if (-not $homeVb.Contains("If Not String.Equals(hoverCard, hoverFull, StringComparison.Ordinal) Then`r`n            hoverShown = hoverCard`r`n            hoverFull = hoverCard") -and -not $homeVb.Contains("If Not String.Equals(hoverCard, hoverFull, StringComparison.Ordinal) Then`n            hoverShown = hoverCard`n            hoverFull = hoverCard")) { $bad.Add('S04 HOME: seconda foto "_" senza attributo della foto piena') }
    if ($homeVb -match 'StorefrontCardImage\.CardUrl\([^\r\n]*\)\)\.Append\("'' data-ks|Dim img As String = StorefrontCardImage') { $bad.Add('S05 HOME: anteprima rapida invariata') }
    if (([regex]::Matches($cat, [regex]::Escape('StorefrontCardImage.CardUrl(StorefrontProductImageSlots.CoverUrl(Container.DataItem))'))).Count -ne 4) { $bad.Add('S06 catalogo: src e data-src') }
    if (-not $catVb.Contains('Dim imageUrl As String = StorefrontCardImage.CardUrl(StorefrontProductImageSlots.CoverUrl(dataItem))') -or -not $catVb.Contains('model.HoverImageUrl = StorefrontCardImage.CardUrl(StorefrontProductImageSlots.HoverUrl(dataItem))')) { $bad.Add('S07 catalogo: ProductCard') }
    if (-not $catVb.Contains('attrs.Append(" data-ks-img=""").Append(HA(StorefrontProductImageSlots.CoverUrl(dataItem)))')) { $bad.Add('S08 catalogo: data-ks-img invariato') }
    if (([regex]::Matches($pdp, [regex]::Escape('<%# CardImg(Eval("Img")) %>'))).Count -ne 8 -or ([regex]::Matches($pdp, [regex]::Escape('<%# CardImg(Eval("ImgHover")) %>'))).Count -ne 6) { $bad.Add('S09 scheda prodotto: elenchi con CardImg') }
    if (-not $pdpVb.Contains('sb.Append("data-ks-img=' + [char]39 + '").Append(EncodeAttr(item.Img))')) { $bad.Add('S10 scheda prodotto: data-ks-img invariato') }
    if ($pdpVb -match 'item\.Img = StorefrontCardImage|Dim img As String = StorefrontCardImage') { $bad.Add('S11 scheda prodotto: item.Img e visti di recente invariati') }
    return $bad.ToArray()
}

$cardPath = Join-Path $root 'App_Code\StorefrontCardImage.vb'
Write-Host '(U) StorefrontCardImage'
if (-not (Test-Path -LiteralPath $cardPath)) { Note $false 'U00 file presente'; Write-Host ('CARD_THUMBS FAIL ' + $fail.Count); exit 1 }
$cardVb = [IO.File]::ReadAllText($cardPath)
$u = @(Test-Unit $cardVb)
Note ($u.Count -eq 0) ('U01-U13' + $(if ($u.Count) { ' - ' + ($u -join '; ') } else { '' }))
Write-Host '(S) sorgente'
$homeVb = Read-Src 'Default.aspx.vb'; $cat = Read-Src 'articoli.aspx'; $catVb = Read-Src 'articoli.aspx.vb'; $pdp = Read-Src 'articolo.aspx'; $pdpVb = Read-Src 'articolo.aspx.vb'
$s = @(Test-Source $cardVb $homeVb $cat $catVb $pdp $pdpVb)
Note ($s.Count -eq 0) ('S01-S11' + $(if ($s.Count) { ' - ' + ($s -join '; ') } else { '' }))

Write-Host '(M) mutazioni'
$unitMutants = @(
    @('M1 soglia 0', 'Private Const MinCardWidth As Integer = 400', 'Private Const MinCardWidth As Integer = 0'),
    @('M2 cache senza data ne lunghezza', 'cached.Ticks = thumb.LastWriteTimeUtc.Ticks AndAlso cached.Length = thumb.Length', 'True'),
    @('M3 data dell''originale ignorata', 'If original.Exists AndAlso thumb.LastWriteTimeUtc < original.LastWriteTimeUtc Then Return url', 'If False Then Return url'),
    @('M4 PNG ignorato', 'If IsPng(head, read) Then Return ReadBigEndian(head, 16, 4)', 'If False Then Return 0')
)
foreach ($mu in $unitMutants) {
    if (-not $cardVb.Contains($mu[1])) { Note $false ($mu[0] + ': ancora non trovata'); continue }
    $mb = @(Test-Unit $cardVb.Replace($mu[1], $mu[2]))
    Note ($mb.Count -gt 0) ($mu[0] + ' -> rossa (' + $mb.Count + ')')
}
$srcMutants = @(
    @('M5 data-ks-img della scheda prodotto con la "_"', 'pdp', '.Append(EncodeAttr(item.Img)).Append("'' ")', '.Append(EncodeAttr(CardImg(item.Img))).Append("'' ")'),
    @('M6 hover HOME con attributo della foto piena', 'home', '            hoverFull = hoverCard', '            hoverFull = hoverFull')
)
foreach ($mu in $srcMutants) {
    $h2 = $homeVb; $p2 = $pdpVb
    if ($mu[1] -eq 'pdp') { if (-not $pdpVb.Contains($mu[2])) { Note $false ($mu[0] + ': ancora non trovata'); continue }; $p2 = $pdpVb.Replace($mu[2], $mu[3]) }
    else { if (-not $homeVb.Contains($mu[2])) { Note $false ($mu[0] + ': ancora non trovata'); continue }; $h2 = $homeVb.Replace($mu[2], $mu[3]) }
    $mb = @(Test-Source $cardVb $h2 $cat $catVb $pdp $p2)
    Note ($mb.Count -gt 0) ($mu[0] + ' -> rossa (' + $mb.Count + ')')
}
if ($fail.Count -gt 0) { Write-Host ('CARD_THUMBS FAIL ' + $fail.Count); exit 1 }
Write-Host 'CARD_THUMBS PASS'
exit 0
