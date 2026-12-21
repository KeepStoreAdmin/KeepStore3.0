[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB con banner di prova temporanei delle aziende 1 e 2 nel database del LAB (cancellati alla fine).
    [switch]$Lab,
    # Con -Lab: prova anche il database non ancora allineato. Rinomina la vista vbannersito del LAB per pochi secondi e la rimette.
    [switch]$ViewMissing,
    # Con -Lab: lascia i banner di prova (controllo nel browser). Si tolgono con -CleanupOnly.
    [switch]$KeepFixtures,
    [switch]$CleanupOnly,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$SecondUrl = 'https://www.webaffare.it:18843/',
    [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site'
)

# SITE-BANNER-SLOTS-1A (progetto BANNER-UNICO-1A, decisione PO 21/12/2026) - la HOME legge i banner dalla vista vbannersito.
# Prima (stable 187b940f): slide lette da bannerv2 senza stato (un banner disabilitato o scaduto restava in pagina), nessun
# sottotitolo, testo del pulsante solo calcolato, nessuna posizione 4.
# Ora: App_Code/StorefrontBannerSlots.vb legge una volta sola le posizioni 3 e 4 dell'azienda risolta, solo Visibile=1;
# posizione 3 = slide (sottotitolo e testo del pulsante del gestionale), posizione 4 = due riquadri sotto la slide (i primi due
# con il file presente). Vista assente (database non allineato) = slide lette come prima, nessun riquadro; ogni altro errore =
# nessun banner. Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.
# SITE-BANNER-DEFAULT-IMAGE-1A (richiesta PO 21/12/2026): un banner visibile di posizione 3 o 4 senza immagine caricata (nome
# vuoto o file assente nella cartella banner/) non si salta piu: esce con l'immagine predefinita della posizione
# (banner-predefinito-1200x560.jpg, banner-predefinito-600x300.jpg). Si salta solo se manca anche quella. Le slide con
# l'immagine predefinita non si tolgono come doppioni. Con la vista assente resta la lettura vecchia, senza predefinita.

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
$classSrc = Read-Repo 'App_Code/StorefrontBannerSlots.vb'

# ---- 1. Sorgente della pagina ----
$ctaLine = 'If buttonText.Length > 0 Then newRow("CtaText") = buttonText'
$pairFilter = 'rows = FilterRowsByResolvedImage(rows, "Image", AddressOf ResolveHomePairImageOrDefault)'
$slideFilter = 'dt = FilterRowsByResolvedImage(dt, "Image", AddressOf ResolveHomeSlideImageOrDefault)'
$oldFilter = 'dt = FilterRowsByResolvedImage(dt, "Image", AddressOf ResolveAdvertisingImagePath)'
$defaultGuard = 'Return If(VirtualPathExists(defaultImage), defaultImage, String.Empty)'
$slideDistinct = 'Dim wideSource As DataTable = DistinctSlideRows(GetHeroWideBanners())'
$keepDefault = 'If String.Equals(key, StorefrontBannerSlots.HomeSlideDefaultImage, StringComparison.OrdinalIgnoreCase) OrElse seen.Add(key) Then result.ImportRow(row)'
$pairMedia = '<%# BannerMediaOpenTag(Eval("LinkMode"), Eval("LinkUrl"), Eval("Caption"), "ks-home-pair-media") %>'
$caseMissing = 'Case StorefrontBannerSlotsOutcome.ViewMissing'
function Get-PageFailures([string]$vb, [string]$aspx) {
    $f = New-Object System.Collections.Generic.List[string]

    $reader = Get-Between $vb 'Private Function HomeBannerSlots() As StorefrontBannerSlotsResult' 'End Function'
    if (-not $reader.Contains('StorefrontBannerSlots.Read(lease.Connection, GetCurrentAziendaId(), StorefrontBannerSlots.PositionHomeSlide, StorefrontBannerSlots.PositionHomePair)')) { $f.Add('P01 lettura unica con l''azienda risolta e le posizioni 3 e 4') }
    $report = Get-Between $reader 'If result.Outcome = StorefrontBannerSlotsOutcome.Failed Then' 'End If'
    if (-not $report.Contains('InvalidateHomeQueryConnection()') -or -not $report.Contains('ReportHomeError(') -or (Count-Of $reader 'ReportHomeError(') -ne 1) { $f.Add('P02 registro e connessione scartata solo per l''esito errore') }

    $wide = Get-Between $vb 'Private Function GetHeroWideBanners() As DataTable' 'End Function'
    $rowsBranch = Get-Between $wide 'Case StorefrontBannerSlotsOutcome.Rows' $script:caseMissing
    $missingBranch = Get-Between $wide $script:caseMissing 'Case Else'
    $elseBranch = (Get-Between $wide 'Case Else' 'End Select') -replace '\s+', ' '
    if (-not $rowsBranch.Contains('StorefrontBannerSlots.ToBannerRows(slots.Rows, StorefrontBannerSlots.PositionHomeSlide)') -or $rowsBranch.Contains('bannerv2')) { $f.Add('P03 slide dalla vista') }
    if (-not $missingBranch.Contains('FROM bannerv2 ') -or -not $missingBranch.Contains('WHERE AziendeId=@companyId AND COALESCE(Posizione,0)=3 ')) { $f.Add('P04 vista assente: slide lette come prima') }
    if ($elseBranch -ne 'Case Else Return HeroSlidesFallback() ') { $f.Add('P05 ogni altro esito: nessun banner') }

    $prep = Get-Between $vb 'Private Function PrepareHeroRows(' 'End Function'
    $iSet = $prep.IndexOf('SetBannerLink(newRow, rawLink, linkMode)')
    $iCta = $prep.IndexOf($script:ctaLine)
    if ($iSet -lt 0 -or $iCta -lt $iSet -or
        -not $prep.Contains('Dim buttonText As String = CleanMarketingText(If(row.Table.Columns.Contains("ButtonText"), row("ButtonText"), String.Empty), String.Empty)')) { $f.Add('P06 testo del pulsante del gestionale applicato dopo quello calcolato') }

    $pair = Get-Between $vb 'Private Function GetHomePairBanners() As DataTable' 'End Function'
    $iFilter = $pair.IndexOf($script:pairFilter)
    $iSlice = $pair.IndexOf('SliceTable(')
    if (-not $pair.Contains('If slots.Outcome <> StorefrontBannerSlotsOutcome.Rows Then Return HeroSlidesFallback()') -or
        -not $pair.Contains('StorefrontBannerSlots.ToBannerRows(slots.Rows, StorefrontBannerSlots.PositionHomePair)')) { $f.Add('P07 riquadri solo dalla vista') }
    if ($iFilter -lt 0 -or $iSlice -lt $iFilter -or (Count-Of $pair 'SliceTable(') -ne 1 -or -not $pair.Contains(', 0, StorefrontBannerSlots.HomePairLimit)')) { $f.Add('P08 i primi due riquadri scelti dopo lo scarto dei file mancanti') }

    $bind = Get-Between $vb 'Private Sub BindHome()' 'Dim realSectors As List(Of CatalogMenuSector)'
    if (-not $bind.Contains('hero = SliceTable(hero, 0, StorefrontBannerSlots.HomeSlideLimit)')) { $f.Add('P09 limite delle slide dopo scarto e doppioni') }
    if (-not $bind.Contains('rptPairBanners.DataSource = GetHomePairBanners()') -or -not $bind.Contains('HomePairSection.Visible = (rptPairBanners.Items.Count > 0)')) { $f.Add('P10 sezione dei riquadri visibile solo con almeno un riquadro') }
    $mode = Get-Between $vb 'Private Sub ApplyHeroMode(' 'End Sub'
    if ($mode -eq '' -or $mode.Contains('Pair')) { $f.Add('P11 i riquadri non dipendono dal modo della slide') }

    $iIntro = $aspx.IndexOf('<section id="HomeIntroSection"')
    $iPair = $aspx.IndexOf('<section id="HomePairSection" runat="server" visible="false" class="ks-home-section ks-home-pair" aria-label="In evidenza">')
    $iCats = $aspx.IndexOf('<section id="HomeMainCategoriesSection"')
    if ($iIntro -lt 0 -or $iPair -lt $iIntro -or $iCats -lt $iPair) { $f.Add('P12 sezione dei riquadri fra introduzione e reparti, spenta in partenza'); return $f.ToArray() }
    $section = $aspx.Substring($iPair, $aspx.IndexOf('</section>', $iPair) - $iPair)
    if ($section -match 'ks-home-hero-|ks-home-side-|<h[1-6][ >]') { $f.Add('P13 riquadri con classi proprie e senza titoli di sezione') }
    if ((Count-Of $section $script:pairMedia) -ne 1 -or (Count-Of $section '<%# BannerMediaCloseTag(Eval("LinkMode")) %>') -ne 1) { $f.Add('P14 immagine del riquadro col tag dal modo del link') }
    if ((Count-Of $section " src='<%# SafeText(PairImageSrc(Eval(""Image""))) %>'") -ne 1 -or -not $section.Contains("alt='<%# SafeText(Eval(""Caption"")) %>'") -or
        -not $section.Contains('<%# PairImageSizeAttributes(Eval("Image")) %>')) { $f.Add('P15 immagine del riquadro: src codificato, testo alternativo, misure') }
    $cta = Get-Between $section "<asp:PlaceHolder runat=""server"" Visible='<%# BannerHasLink(Eval(""LinkMode"")) %>'>" '</asp:PlaceHolder>'
    if ((Count-Of $section '<a ') -ne 1 -or
        -not $cta.Contains("<a href='<%# SafeText(Eval(""LinkUrl"")) %>' class=""tf-btn btn-line ks-home-pair-cta""<%# BannerTargetAttributes(Eval(""LinkMode"")) %>>") -or
        -not $cta.Contains('<span><%# SafeText(Eval("CtaText")) %></span><%# BannerNewTabHint(Eval("LinkMode")) %>')) { $f.Add('P16 pulsante del riquadro solo con un collegamento') }
    if (-not $section.Contains('<p class="ks-home-pair-title"><%# SafeText(Eval("Caption")) %></p>') -or
        -not $section.Contains('<p class="ks-home-pair-copy"><%# SafeText(Eval("Description")) %></p>')) { $f.Add('P17 titolo e sottotitolo del riquadro codificati') }

    if ((Count-Of $aspx '<style') -ne (Count-Of $aspx '</style>')) { $f.Add('P18 ogni blocco di stile e chiuso') }
    $side = Get-Between $aspx '<style id="ksHomeSideBannerStyles">' '<style id="ksHomeCatalogDiscoveryStyles">'
    if (-not $side.TrimEnd().EndsWith('</style>')) { $f.Add('P19 stile dei laterali chiuso prima dello stile del catalogo') }
    $css = Get-Between $aspx '<style id="ksHomeBannerSlotStyles">' '</style>'
    if (-not $css.Contains('body.ks-page-home #ksHomePage .ks-home-hero-area .ks-home-hero-copy { display: -webkit-box;') -or
        -not $css.Contains('@media (min-width: 576px)') -or -not $css.Contains('.ks-home-pair-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }')) { $f.Add('P20 sottotitolo visibile anche sul telefono e riquadri affiancati da 576 px') }

    # SITE-BANNER-DEFAULT-IMAGE-1A: immagine predefinita solo dalla vista, solo se il file c'e, una per posizione.
    if ((Count-Of $rowsBranch $script:slideFilter) -ne 1 -or $rowsBranch.Contains('ResolveAdvertisingImagePath')) { $f.Add('P21 slide dalla vista: immagine predefinita della slide') }
    if ((Count-Of $missingBranch $script:oldFilter) -ne 1 -or $missingBranch.Contains('OrDefault')) { $f.Add('P22 vista assente: nessuna immagine predefinita') }
    $afterSelect = Get-Between ($wide + 'End Function') 'End Select' 'End Function'
    if ($afterSelect.Contains('FilterRowsByResolvedImage')) { $f.Add('P22 nessun filtro comune ai due esiti dopo la scelta') }
    $orDefault = Get-Between $vb 'Private Function ResolveBannerImageOrDefault(ByVal value As Object, ByVal defaultImage As String) As String' 'End Function'
    $iOwn = $orDefault.IndexOf('Dim resolved As String = ResolveAdvertisingImage(value, String.Empty)')
    $iKeep = $orDefault.IndexOf('If Not String.IsNullOrWhiteSpace(resolved) Then Return resolved')
    $iGuard = $orDefault.IndexOf($script:defaultGuard)
    if ($iOwn -lt 0 -or $iKeep -lt $iOwn -or $iGuard -lt $iKeep) { $f.Add('P23 prima il file del banner, poi la predefinita solo se il suo file esiste') }
    $slideOr = Get-Between $vb 'Private Function ResolveHomeSlideImageOrDefault(ByVal value As Object) As String' 'End Function'
    $pairOr = Get-Between $vb 'Private Function ResolveHomePairImageOrDefault(ByVal value As Object) As String' 'End Function'
    if (-not $slideOr.Contains('Return ResolveBannerImageOrDefault(value, StorefrontBannerSlots.HomeSlideDefaultImage)') -or
        -not $pairOr.Contains('Return ResolveBannerImageOrDefault(value, StorefrontBannerSlots.HomePairDefaultImage)')) { $f.Add('P24 ogni posizione la sua immagine predefinita') }
    $slides = Get-Between $vb 'Private Function GetHeroSlides() As DataTable' 'End Function'
    $distinct = Get-Between $vb 'Private Function DistinctSlideRows(ByVal source As DataTable) As DataTable' 'End Function'
    if (-not $slides.Contains($script:slideDistinct) -or -not $distinct.Contains($script:keepDefault)) { $f.Add('P25 le slide con l''immagine predefinita non si tolgono come doppioni') }
    $project = (Get-Between $vb 'Private Function ResolveProjectImage(' 'End Function') -replace '\s+', ' '
    if (-not $project.Contains('Try fileName = Path.GetFileName(fileName) Catch ex As ArgumentException fileName = String.Empty End Try')) { $f.Add('P28 nome non valido trattato come file che manca') }
    return $f.ToArray()
}
$pageFail = @(Get-PageFailures $vbSrc $aspxSrc)
Check ($pageFail.Count -eq 0) ('P01-P25 sorgente: ' + ($pageFail -join '; '))
Check ($classSrc.Contains('Public Const HomeSlideDefaultImage As String = "/Public/assets/images/banner/banner-predefinito-1200x560.jpg"') -and
       $classSrc.Contains('Public Const HomePairDefaultImage As String = "/Public/assets/images/banner/banner-predefinito-600x300.jpg"')) 'P26 nomi delle due immagini predefinite'
foreach ($n in @(@('banner-predefinito-1200x560.jpg', 1200, 560), @('banner-predefinito-600x300.jpg', 600, 300))) {
    $file = Join-Path $repoRoot ('Public\assets\images\banner\' + $n[0])
    $ok = $false
    if (Test-Path -LiteralPath $file) {
        Add-Type -AssemblyName System.Drawing
        $img = [Drawing.Image]::FromFile($file)
        try { $ok = ($img.Width -eq $n[1] -and $img.Height -eq $n[2] -and (Get-Item -LiteralPath $file).Length -le 60000) } finally { $img.Dispose() }
    }
    Check $ok ('P27 file predefinito versionato, misure giuste, non oltre 60 KB: ' + $n[0])
}
if ($pageFail.Count -eq 0) {
    $mutants = @(
        @('MP1 testo del pulsante del gestionale ignorato', (Mutate $vbSrc $ctaLine '' 'MP1'), $aspxSrc),
        @('MP2 riquadri tagliati prima dello scarto', (Mutate $vbSrc $pairFilter 'rows = FilterRowsByResolvedImage(SliceTable(rows, 0, StorefrontBannerSlots.HomePairLimit), "Image", AddressOf ResolveHomePairImageOrDefault)' 'MP2'), $aspxSrc),
        @('MP3 riquadri con le classi della slide', $vbSrc, (Mutate $aspxSrc $pairMedia '<%# BannerMediaOpenTag(Eval("LinkMode"), Eval("LinkUrl"), Eval("Caption"), "ks-home-hero-media") %>' 'MP3')),
        @('MP4 lettura vecchia anche su un errore', (Mutate $vbSrc $caseMissing 'Case Else' 'MP4'), $aspxSrc),
        @('MD1 predefinita anche con la vista assente', (Mutate $vbSrc $oldFilter $slideFilter 'MD1'), $aspxSrc),
        @('MD2 doppioni tolti anche fra le predefinite', (Mutate $vbSrc $keepDefault 'If seen.Add(key) Then result.ImportRow(row)' 'MD2'), $aspxSrc),
        @('MD3 predefinita senza controllare che il file esista', (Mutate $vbSrc $defaultGuard 'Return defaultImage' 'MD3'), $aspxSrc),
        @('MD4 riquadri con l''immagine della slide', (Mutate $vbSrc 'Return ResolveBannerImageOrDefault(value, StorefrontBannerSlots.HomePairDefaultImage)' 'Return ResolveBannerImageOrDefault(value, StorefrontBannerSlots.HomeSlideDefaultImage)' 'MD4'), $aspxSrc),
        @('MD5 slide senza predefinita come prima', (Mutate $vbSrc $slideFilter $oldFilter 'MD5'), $aspxSrc)
    )
    foreach ($m in $mutants) { Check (@(Get-PageFailures $m[1] $m[2]).Count -gt 0) ('MUT_' + $m[0] + ' mutazione sorgente non rilevata') }
}

# ---- 2. Classe reale compilata (collaudo VB) piu mutazioni ----
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('ks-bannerslots-' + [guid]::NewGuid().ToString('N'))
$mysqlDll = Join-Path $repoRoot 'Bin\MySql.Data.dll'
function Invoke-Harness([string]$classPath, [string]$name) {
    $exe = Join-Path $tempRoot ($name + '.exe')
    & $compiler /nologo /target:exe "/out:$exe" /reference:System.dll /reference:System.Data.dll /reference:System.Xml.dll "/reference:$mysqlDll" $classPath (Join-Path $repoRoot 'Tools\StorefrontBannerSlotsHarness.vb') | Out-Null
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ ExitCode = 99; Output = @('COMPILE_FAILED') } }
    $lines = @(& $exe | ForEach-Object { [string]$_ })
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $lines }
}
New-Item -ItemType Directory -Path $tempRoot | Out-Null
try {
    # Il connettore e le sue dipendenze accanto all'eseguibile di prova.
    Get-ChildItem -LiteralPath (Join-Path $repoRoot 'Bin') -Filter '*.dll' | Where-Object { $_.Name -match '^(MySql\.Data|System\.|BouncyCastle|Google\.Protobuf)' } |
        ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $tempRoot }
    if ($classSrc -eq '') { Check $false 'H00 App_Code/StorefrontBannerSlots.vb assente' }
    else {
        $real = Invoke-Harness (Join-Path $repoRoot 'App_Code\StorefrontBannerSlots.vb') 'real'
        Check ($real.ExitCode -eq 0) ('H01 collaudo sulla classe reale: ' + ((@($real.Output) | Where-Object { $_ -like 'FAIL *' -or $_ -eq 'COMPILE_FAILED' }) -join '; '))
        if ($real.ExitCode -eq 0) {
            $behaviour = @(
                @('C1 filtro per azienda tolto', 'WHERE AziendeId=@companyId AND Visibile=1', 'WHERE Visibile=1'),
                @('C2 banner non visibili letti', 'WHERE AziendeId=@companyId AND Visibile=1', 'WHERE AziendeId=@companyId'),
                @('C3 ogni errore di MySQL preso per vista assente', 'Catch ex As MySqlException When ex.Number = MissingObjectError', 'Catch ex As MySqlException'),
                @('C4 query anche senza azienda', 'If companyId <= 0 Then Return', 'If companyId < -100000 Then Return')
            )
            foreach ($b in $behaviour) {
                $path = Join-Path $tempRoot ('mut' + $b[0].Substring(1, 1) + '.vb')
                [IO.File]::WriteAllText($path, (Mutate $classSrc $b[1] $b[2] $b[0]))
                Check ((Invoke-Harness $path ('mut' + $b[0].Substring(1, 1))).ExitCode -ne 0) ('MUT_' + $b[0] + ' mutazione comportamentale non rilevata')
            }
        }
    }
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        $resolvedTemp = (Resolve-Path -LiteralPath $tempRoot).Path
        if (-not $resolvedTemp.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) { throw 'UNSAFE_TEMP_CLEANUP_PATH' }
        Remove-Item -LiteralPath $resolvedTemp -Recurse -Force
    }
}

# ---- 3. LAB: banner di prova delle aziende 1 e 2 (ID 900201-900260), HTML della HOME da ospite ----
if ($Lab -or $CleanupOnly) {
    $tmp = Join-Path $env:TEMP ('ks-bannerslots-lab-' + [guid]::NewGuid().ToString('N'))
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
    function Get-Home([string]$url, [string]$name) {
        $out = Join-Path $tmp $name
        $hostName = ([uri]$url).Host
        $code = (& curl.exe --noproxy '*' -s --max-time 180 --resolve ($hostName + ':18843:127.0.0.1') -o $out -w '%{http_code}' $url) -join ''
        $html = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) } else { '' }
        return [pscustomobject]@{ Code = $code; Html = $html }
    }
    # Fermo vero se non e il LAB: la PREPARE di una tabella che non esiste da errore e il client si ferma prima di ogni scrittura.
    $guard = "SET @ks_s = IF(@@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10' AND DATABASE() = 'keepstore_regorder_lab_20261025', 'SELECT 1 AS lab_ok', 'SELECT 1 FROM ks_stop_non_e_il_lab'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st; "
    $cleanup = $guard + 'DELETE FROM bannerv2 WHERE ID BETWEEN 900201 AND 900260;'
    $viewBack = $guard + "SET @ks_off = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_zz_vbannersito_off'); SET @ks_s = IF(@ks_off = 1, 'RENAME TABLE ks_zz_vbannersito_off TO vbannersito', 'SELECT 1 AS vista_al_suo_posto'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st;"
    # File predefiniti del sito LAB: tolti (rinominati in .ks-off) o rimessi. Solo quei due nomi, solo nella cartella banner/ del sito LAB.
    $defaultNames = @('banner-predefinito-1200x560.jpg', 'banner-predefinito-600x300.jpg')
    function Set-DefaultFiles([bool]$present) {
        $folder = Join-Path ([IO.Path]::GetFullPath($SitePath)) 'Public\assets\images\banner'
        if (-not $folder.StartsWith('C:\Temp\KeepStoreRegOrderLab-20261025\site\', [StringComparison]::OrdinalIgnoreCase)) { throw 'UNSAFE_LAB_SITE_PATH' }
        foreach ($n in $defaultNames) {
            $on = Join-Path $folder $n
            $off = $on + '.ks-off'
            if ($present) { if (Test-Path -LiteralPath $off) { if (Test-Path -LiteralPath $on) { Remove-Item -LiteralPath $off -Force } else { Move-Item -LiteralPath $off -Destination $on } } }
            else { if (-not (Test-Path -LiteralPath $on)) { throw ('DEFAULT_FILE_NOT_IN_LAB_SITE ' + $n) }; Move-Item -LiteralPath $on -Destination $off }
        }
    }
    if ($CleanupOnly) {
        Set-DefaultFiles $true
        $null = Invoke-Lab ($viewBack + ' ' + $cleanup) -Write
        Write-Output 'HOME_BANNER_SLOTS_CLEANUP_DONE'
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
        exit 0
    }
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest)) { Write-Output 'FAIL L00 sito LAB non disponibile o non allineato'; exit 1 }
    # id, azienda, posizione, ordinamento, titolo, immagine, sottotitolo (SQL), testo del pulsante (SQL), link (SQL), target (SQL), abilitato, inizio (SQL), fine (SQL).
    $fixtures = @(
        @(900201, 1, 3, -20, 'KSBS01', "'banner-1.jpg'", "'KSBS01 sotto <b>x</b>'", "'KSBS01 compra'", "'articoli.aspx?q=ksbs01'", "'_parent'", 1, 'NULL', 'NULL'),
        @(900202, 1, 3, -19, 'KSBS02', "'banner-2.jpg'", 'NULL', "'KSBS02 no'", "'articoli.aspx?q=ksbs02'", "'_self'", 1, 'NULL', 'NULL'),
        @(900203, 1, 3, -18, 'KSBS03', "'banner-3.jpg'", "''", 'NULL', "'articolo.aspx?id=1'", "'_parent'", 1, 'CURDATE()', 'CURDATE()'),
        @(900204, 1, 3, -17, 'KSBS04', "'banner-4.jpg'", 'NULL', "'KSBS04 vai'", "'https://example.org/ksbs04'", "'_blank'", 1, 'NULL', 'NULL'),
        @(900205, 1, 3, -16, 'KSBS05', "'Banner_HP_305.png'", 'NULL', 'NULL', "'articoli.aspx'", "'_parent'", 0, 'NULL', 'NULL'),
        @(900206, 1, 3, -15, 'KSBS06', "'Banner_ITEK_alimentatore_BD650w_1200x560.jpg'", 'NULL', 'NULL', "'articoli.aspx'", "'_parent'", 1, 'NULL', 'CURDATE() - INTERVAL 1 DAY'),
        @(900207, 1, 3, -14, 'KSBS07', "'Banner_ITEK_alimentatore_GF750w_1200x560.jpg'", 'NULL', 'NULL', "'articoli.aspx'", "'_parent'", 1, 'CURDATE() + INTERVAL 1 DAY', 'NULL'),
        # Senza immagine caricata: file che manca (KSBS08) e nessun nome (KSBS09). Escono tutte e due con l'immagine predefinita.
        @(900208, 1, 3, -13, 'KSBS08', "'ksbs-file-che-manca.png'", "'KSBS08 sotto'", "'KSBS08 compra'", "'articoli.aspx?q=ksbs08'", "'_parent'", 1, 'NULL', 'NULL'),
        @(900209, 1, 3, -12, 'KSBS09', 'NULL', 'NULL', 'NULL', "'articoli.aspx?q=ksbs09'", "'_parent'", 1, 'NULL', 'NULL'),
        # Stesso file vero di KSBS01: doppione, non esce (regola di prima).
        @(900210, 1, 3, -11, 'KSBS10', "'banner-1.jpg'", 'NULL', 'NULL', "'articoli.aspx?q=ksbs10'", "'_parent'", 1, 'NULL', 'NULL'),
        # Nome con un carattere non ammesso nei percorsi: non e un file, quindi predefinita (prima era un errore su tutta la HOME).
        @(900216, 1, 3, -10, 'KSBS16', "'ksbs`"rotto.png'", 'NULL', 'NULL', "'articoli.aspx?q=ksbs16'", "'_parent'", 1, 'NULL', 'NULL'),
        @(900211, 1, 4, 1, 'KSBS11', "'ksbs-file-che-manca.png'", 'NULL', "'KSBS11 no'", "'articoli.aspx?q=ksbs11'", "'_self'", 1, 'NULL', 'NULL'),
        @(900212, 1, 4, 2, 'KSBS12', "'Banner_philips_monitor_gaming_1200x560.png'", "'KSBS12 sotto'", "'KSBS12 compra'", "'articoli.aspx?q=ksbs12'", "'_parent'", 1, 'NULL', 'NULL'),
        @(900213, 1, 4, 3, 'KSBS13', "'Banner_PC_ricondizionati_1200x560.png'", 'NULL', 'NULL', "'articoli.aspx?q=ksbs13'", "'_parent'", 1, 'NULL', 'NULL'),
        @(900214, 1, 4, 4, 'KSBS14', "'Banner_PC_ricondizionati_EliteDesk_g3_1200x560.png'", 'NULL', 'NULL', "'articoli.aspx'", "'_parent'", 1, 'NULL', 'NULL'),
        @(900215, 1, 4, 0, 'KSBS15', "'Banner_PC_ricondizionati_EliteDesk_g3_2_1200x560.png'", 'NULL', 'NULL', "'articoli.aspx'", "'_parent'", 0, 'NULL', 'NULL'),
        @(900221, 2, 3, -20, 'KSBS21', "'banner-1.jpg'", "'KSBS21 sotto'", 'NULL', "'articoli.aspx?q=ksbs21'", "'_parent'", 1, 'NULL', 'NULL'),
        @(900222, 2, 4, 1, 'KSBS22', "'Banner_philips_monitor_gaming_1200x560.png'", 'NULL', 'NULL', "'articoli.aspx?q=ksbs22'", "'_parent'", 1, 'NULL', 'NULL'),
        @(900223, 2, 4, 0, 'KSBS23', "''", 'NULL', 'NULL', "'articoli.aspx?q=ksbs23'", "'_parent'", 1, 'NULL', 'NULL'),
        @(900224, 2, 3, -19, 'KSBS24', "'   '", 'NULL', 'NULL', "'articoli.aspx?q=ksbs24'", "'_parent'", 1, 'NULL', 'NULL')
    )
    $nt = '(si apre in una nuova scheda)'
    function Split-Slides([string]$html) {
        $map = @{}
        foreach ($chunk in ($html -split '<div class="swiper-slide">')) {
            $m = [regex]::Match($chunk, '>(KSBS\d\d)</(h1|p)>')
            if ($m.Success) { $map[$m.Groups[1].Value] = $chunk }
        }
        return $map
    }
    function Get-PairCards([string]$html) {
        $m = [regex]::Match($html, '(?s)<section id="[^"]*HomePairSection"[^>]*>(.*?)</section>')
        if (-not $m.Success) { return @() }
        return @(($m.Groups[1].Value -split '<div class="ks-home-pair-card">') | Select-Object -Skip 1)
    }
    function Get-Cta([hashtable]$map, [string]$k) { if (-not $map.ContainsKey($k)) { return '' }; return [regex]::Match($map[$k], '(?s)<div class="ks-home-hero-actions[^"]*">\s*<a [^>]*>.*?</a>').Value }
    function Get-Media([hashtable]$map, [string]$k) { if (-not $map.ContainsKey($k)) { return '' }; return [regex]::Match($map[$k], '<(a|div) [^>]*class="ks-home-hero-media"[^>]*>').Value }
    try {
        $ins = New-Object System.Collections.Generic.List[string]
        foreach ($x in $fixtures) { $ins.Add(("({0}, {1}, {2}, {3}, '{4}', {5}, {6}, {7}, {8}, {9}, {10}, {11}, {12})" -f $x)) }
        $null = Invoke-Lab ($viewBack + ' ' + $cleanup + ' INSERT INTO bannerv2 (ID, AziendeId, Posizione, Ordinamento, Descrizione, Immagine, Sottotitolo, TestoPulsante, Link, Target, Abilitato, DataInizio, DataFine) VALUES ' + ($ins -join ', ') + ';') -Write
        # Fatti attesi letti dalla vista: quali banner di prova il database dichiara visibili.
        $facts = @(Invoke-Lab 'SELECT CONCAT(''V'', ID, ''='', Visibile) AS v FROM vbannersito WHERE ID BETWEEN 900201 AND 900260 ORDER BY ID;')
        $visible = @($facts | ForEach-Object { if ($_ -match '^V(\d+)=1$') { $Matches[1] } })
        $hidden = @($facts | ForEach-Object { if ($_ -match '^V(\d+)=0$') { $Matches[1] } })
        Check (($visible -join ',') -eq '900201,900202,900203,900204,900208,900209,900210,900211,900212,900213,900214,900216,900221,900222,900223,900224' -and ($hidden -join ',') -eq '900205,900206,900207,900215') ('L01 stato calcolato dalla vista: visibili ' + ($visible -join ',') + ' nascosti ' + ($hidden -join ','))

        $one = Get-Home $BaseUrl 'home1.html'
        $two = Get-Home $SecondUrl 'home2.html'
        Check ($one.Code -eq '200' -and $two.Code -eq '200') ('L02 HOME delle due aziende: ' + $one.Code + ' ' + $two.Code)
        $s1 = Split-Slides $one.Html
        $c01 = Get-Cta $s1 'KSBS01'
        Check ((Get-Media $s1 'KSBS01') -eq '<a href="articoli.aspx?q=ksbs01" class="ks-home-hero-media" aria-label="KSBS01">') ('L03 slide dalla vista: ' + (Get-Media $s1 'KSBS01'))
        Check ($s1.ContainsKey('KSBS01') -and $s1['KSBS01'].Contains('<p class="body-text ks-home-hero-copy mb-0">KSBS01 sotto &lt;b&gt;x&lt;/b&gt;</p>') -and -not $one.Html.Contains('KSBS01 sotto <b>')) 'L04 sottotitolo del gestionale, codificato'
        Check ($c01.Contains("href='articoli.aspx?q=ksbs01'") -and $c01.Contains('<span>KSBS01 compra</span>')) ('L05 testo del pulsante del gestionale: ' + $c01)
        Check ((Get-Media $s1 'KSBS02') -eq '<div class="ks-home-hero-media">' -and (Get-Cta $s1 'KSBS02') -eq '' -and -not $one.Html.Contains('KSBS02 no')) ('L06 No Link: nessun pulsante, il testo del pulsante non esce: ' + (Get-Media $s1 'KSBS02'))
        Check ((Get-Cta $s1 'KSBS03').Contains('<span>Vedi il prodotto</span>') -and $s1.ContainsKey('KSBS03') -and -not $s1['KSBS03'].Contains('ks-home-hero-copy')) ('L07 senza testo: pulsante calcolato, nessun sottotitolo vuoto: ' + (Get-Cta $s1 'KSBS03'))
        $c04 = Get-Cta $s1 'KSBS04'
        Check ($c04.Contains("href='https://example.org/ksbs04'") -and $c04.Contains(' target="_blank" rel="noopener">') -and $c04.Contains('<span>KSBS04 vai</span><span class="visually-hidden"> ' + $nt + '</span>')) ('L08 link esterno col testo del gestionale: ' + $c04)
        foreach ($k in @('KSBS05', 'KSBS06', 'KSBS07', 'KSBS10', 'KSBS13', 'KSBS14', 'KSBS15')) { Check (-not $one.Html.Contains($k)) ('L09 banner che non deve uscire: ' + $k) }

        # Senza immagine caricata: la slide esce con l'immagine predefinita 1200x560, misure del file, testi e collegamento suoi.
        $slideDefault = "src='/Public/assets/images/banner/banner-predefinito-1200x560.jpg'"
        foreach ($k in @('KSBS08', 'KSBS09', 'KSBS16')) {
            Check ($s1.ContainsKey($k) -and $s1[$k].Contains($slideDefault) -and $s1[$k].Contains('<img width="1200" height="560" ') -and $s1[$k].Contains("alt='" + $k + "'")) ('L40 slide senza immagine: predefinita con le sue misure: ' + $k)
        }
        Check ($s1.ContainsKey('KSBS08') -and $s1['KSBS08'].Contains('KSBS08 sotto') -and (Get-Cta $s1 'KSBS08').Contains('<span>KSBS08 compra</span>') -and (Get-Media $s1 'KSBS08') -eq '<a href="articoli.aspx?q=ksbs08" class="ks-home-hero-media" aria-label="KSBS08">') 'L41 slide con la predefinita: sottotitolo, pulsante e collegamento del gestionale'
        Check ($one.Html.IndexOf('>KSBS04<') -gt 0 -and $one.Html.IndexOf('>KSBS08<') -gt $one.Html.IndexOf('>KSBS04<') -and $one.Html.IndexOf('>KSBS09<') -gt $one.Html.IndexOf('>KSBS08<') -and $one.Html.IndexOf('>KSBS16<') -gt $one.Html.IndexOf('>KSBS09<')) 'L42 le slide con la predefinita restano tutte, nell''ordine'
        Check ($s1.ContainsKey('KSBS01') -and -not $s1['KSBS01'].Contains('banner-predefinito')) 'L43 una slide col suo file non usa la predefinita'

        $pairDefault = "src='/Public/assets/images/banner/banner-predefinito-600x300.jpg'"
        $cards = @(Get-PairCards $one.Html)
        Check ($cards.Count -eq 2 -and $cards[0].Contains('>KSBS11<') -and $cards[1].Contains('>KSBS12<')) ('L10 due riquadri, i primi due nell''ordine (il primo senza immagine): ' + $cards.Count)
        if ($cards.Count -eq 2) {
            Check ($cards[1].Contains('<a href="articoli.aspx?q=ksbs12" class="ks-home-pair-media" aria-label="KSBS12">') -and $cards[1] -match "src='/Public/assets/images/banner/[^']+'" -and -not $cards[1].Contains('banner-predefinito') -and $cards[1].Contains("alt='KSBS12'")) 'L11 immagine del riquadro collegata'
            Check ($cards[1].Contains('<p class="ks-home-pair-title">KSBS12</p>') -and $cards[1].Contains('<p class="ks-home-pair-copy">KSBS12 sotto</p>') -and $cards[1].Contains('<span>KSBS12 compra</span>')) 'L12 titolo, sottotitolo e pulsante del riquadro'
            Check ($cards[0].Contains('<div class="ks-home-pair-media">') -and -not $cards[0].Contains('<a ') -and -not $cards[0].Contains('ks-home-pair-copy') -and -not $one.Html.Contains('KSBS11 no')) 'L13 riquadro senza collegamento: nessun pulsante, nessun sottotitolo vuoto'
            Check (-not (($cards -join '') -match 'ks-home-hero-|ks-home-side-')) 'L14 riquadri senza le classi della slide'
            Check ($cards[0].Contains($pairDefault) -and $cards[0].Contains('<img width="600" height="300" ') -and $cards[0].Contains("alt='KSBS11'") -and -not $cards[0].Contains('1200x560')) 'L44 riquadro senza immagine: predefinita 600x300 con le sue misure'
        }
        Check ($one.Html.IndexOf('HomePairSection') -gt $one.Html.IndexOf('class="swiper ks-home-hero-slider"') -and $one.Html.IndexOf('HomePairSection') -lt $one.Html.IndexOf('HomeMainCategoriesSection')) 'L15 riquadri sotto la slide e sopra i reparti'

        # Isolamento: stessa immagine nelle due aziende, ognuna vede solo i suoi banner.
        $s2 = Split-Slides $two.Html
        $cards2 = @(Get-PairCards $two.Html)
        Check (-not ($one.Html -match 'KSBS2\d')) 'L16 azienda 1: nessun banner dell''azienda 2'
        Check ($s2.ContainsKey('KSBS21') -and $s2['KSBS21'].Contains('KSBS21 sotto') -and $cards2.Count -eq 2 -and $cards2[0].Contains('>KSBS23<') -and $cards2[0].Contains($pairDefault) -and $cards2[1].Contains('>KSBS22<') -and $s2.ContainsKey('KSBS24') -and $s2['KSBS24'].Contains($slideDefault)) ('L17 azienda 2: i suoi banner, riquadro senza nome e slide con soli spazi con la predefinita (riquadri ' + $cards2.Count + ')')
        Check (-not ($two.Html -match 'KSBS[01]\d')) 'L18 azienda 2: nessun banner dell''azienda 1'

        # Manca anche l'immagine predefinita (file tolti dal sito LAB per una richiesta): il banner si salta, come prima.
        try {
            Set-DefaultFiles $false
            $bare = Get-Home $BaseUrl 'home1-senza-predefinita.html'
        }
        finally { Set-DefaultFiles $true }
        $sb = Split-Slides $bare.Html
        $cardsBare = @(Get-PairCards $bare.Html)
        Check ($bare.Code -eq '200' -and $sb.ContainsKey('KSBS01') -and -not $sb.ContainsKey('KSBS08') -and -not $sb.ContainsKey('KSBS09') -and -not $sb.ContainsKey('KSBS16') -and -not $bare.Html.Contains('banner-predefinito')) ('L45 senza i file predefiniti: slide senza immagine saltate: ' + $bare.Code)
        Check ($cardsBare.Count -eq 2 -and $cardsBare[0].Contains('>KSBS12<') -and $cardsBare[1].Contains('>KSBS13<')) ('L46 senza i file predefiniti: i primi due riquadri con il file presente: ' + $cardsBare.Count)
        $backAgain = Get-Home $BaseUrl 'home1-predefinita-rimessa.html'
        Check ((Split-Slides $backAgain.Html).ContainsKey('KSBS09')) 'L47 file predefiniti rimessi: la slide senza immagine torna'

        if ($ViewMissing) {
            # Database non ancora allineato: la vista manca. La HOME legge le slide come prima e non mostra riquadri.
            try {
                $null = Invoke-Lab ($guard + 'RENAME TABLE vbannersito TO ks_zz_vbannersito_off;') -Write
                $old = Get-Home $BaseUrl 'home1-senza-vista.html'
            }
            finally { $null = Invoke-Lab $viewBack -Write }
            $so = Split-Slides $old.Html
            Check ($old.Code -eq '200' -and $so.ContainsKey('KSBS01')) ('L20 senza vista: HOME 200 con le slide: ' + $old.Code)
            Check ((Get-Cta $so 'KSBS01').Contains('<span>Esplora il catalogo</span>') -and -not $old.Html.Contains('KSBS01 sotto') -and -not $old.Html.Contains('KSBS01 compra')) 'L21 senza vista: slide come prima (testo calcolato, nessun sottotitolo)'
            Check ($so.ContainsKey('KSBS05') -and -not $old.Html.Contains('<div class="ks-home-pair-card">') -and -not $old.Html.Contains('KSBS12')) 'L22 senza vista: lettura vecchia, nessun riquadro'
            Check (-not $old.Html.Contains('banner-predefinito') -and -not $so.ContainsKey('KSBS08') -and -not $so.ContainsKey('KSBS09') -and -not $so.ContainsKey('KSBS16')) 'L24 senza vista: nessuna immagine predefinita, il banner senza file si salta come prima'
            $back = @(Invoke-Lab "SELECT CONCAT('VISTE=', COUNT(*)) AS v FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vbannersito', 'ks_zz_vbannersito_off') AND TABLE_TYPE = 'VIEW' AND TABLE_NAME = 'vbannersito';")
            $again = Get-Home $BaseUrl 'home1-dopo.html'
            Check (($back -join ' ') -match 'VISTE=1' -and (Get-Cta (Split-Slides $again.Html) 'KSBS01').Contains('<span>KSBS01 compra</span>')) 'L23 vista rimessa e HOME di nuovo dalla vista'
        }
    }
    finally {
        Set-DefaultFiles $true
        if (-not $KeepFixtures) {
            $null = Invoke-Lab ($viewBack + ' ' + $cleanup) -Write
            $left = @(Invoke-Lab 'SELECT CONCAT(''RESTANO='', COUNT(*)) AS n FROM bannerv2 WHERE ID BETWEEN 900201 AND 900260;')
            Check (($left -join ' ') -match 'RESTANO=0') ('L30 banner di prova cancellati: ' + ($left -join ' '))
        }
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failures.Count -gt 0) {
    foreach ($f in $failures) { Write-Output ('FAIL ' + $f) }
    Write-Output ('HOME_BANNER_SLOTS_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    exit 1
}
Write-Output ('HOME_BANNER_SLOTS_PASS checks=' + $passes)
exit 0
