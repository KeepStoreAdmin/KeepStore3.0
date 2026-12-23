[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB con banner di prova temporanei delle aziende 1 e 2 nel database del LAB (cancellati alla fine).
    [switch]$Lab,
    # Con -Lab: lascia i banner di prova (controllo nel browser). Si tolgono con -CleanupOnly.
    [switch]$KeepFixtures,
    [switch]$CleanupOnly,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$SecondUrl = 'https://www.webaffare.it:18843/',
    [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site'
)

# SITE-BANNER-CART-1A (progetto BANNER-UNICO-1A, decisione PO 21/12/2026, richiesta PO 23/12/2026 «Banner carrello e click»).
# Prima (stable 2b5373a9): il carrello non mostrava nessun banner; la posizione 6 della vista vbannersito non la leggeva nessuno.
# Ora: un messaggio di servizio (il primo banner visibile di posizione 6 dell'azienda risolta) in fondo al primo passo del
# carrello, anche a carrello vuoto; mai in spedizione e pagamento, riepilogo, carrello non consultabile. Solo testo, immagine
# facoltativa 320x160 presa solo dalla cartella banner/ (copia leggera, misure, caricamento pigro), collegamento sicuro: senza
# link nessun pulsante. Lettura in fondo a Page_PreRenderComplete, quando il passo e lo stato del carrello sono definitivi.
# Classe pura App_Code/StorefrontCartBanner.vb; la HOME non cambia. Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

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
function Get-Between([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i)
}
function Count-Of([string]$text, [string]$needle) {
    if ($needle -eq '') { return 0 }
    return ([regex]::Matches($text, [regex]::Escape($needle))).Count
}
function Mutate([string]$text, [string]$from, [string]$to, [string]$code) {
    if (-not $text.Contains($from)) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    return $text.Replace($from, $to)
}

$vbSrc = Read-Repo 'carrello.aspx.vb'
$aspxSrc = Read-Repo 'carrello.aspx'
$classSrc = Read-Repo 'App_Code\StorefrontCartBanner.vb'
$cssSrc = Read-Repo 'Public\assets\keepstore\css\banner-site.css'

$script:bindCall = "        ApplyCartReadAvailabilityUi()`n        BindCartBanner()`n    End Sub"
$script:guardLine = 'If _cartReadUnavailable OrElse IsCheckoutStepVisible() Then Return'
$script:clearLines = "litCartBanner.Text = String.Empty`n        phCartBanner.Visible = False"
$script:companyLine = 'If companyId <= 0 Then Return'
$script:placeholder = '<asp:PlaceHolder ID="phCartBanner" runat="server" Visible="false" EnableViewState="false"><asp:Literal ID="litCartBanner" runat="server" Mode="PassThrough" EnableViewState="false" /></asp:PlaceHolder>'
$script:readLine = 'StorefrontBannerSlots.Read(connection, companyId, StorefrontBannerSlots.PositionCart)'
$script:rowsOnly = 'If slots.Outcome <> StorefrontBannerSlotsOutcome.Rows Then Return String.Empty'
$script:folderLine = 'Public Const BannerFolder As String = "/Public/assets/images/banner/"'
$script:plainCheck = 'If Not IsPlainImageName(name) Then Return'

# ---- 1. Sorgente della pagina ----
function Get-PageFailures([string]$vb, [string]$aspx, [string]$cls) {
    $f = New-Object System.Collections.Generic.List[string]
    $complete = Get-Between $vb 'Protected Sub Page_PreRenderComplete(' "`n    End Sub"
    $completeFull = Get-Between $vb 'Protected Sub Page_PreRenderComplete(' "`n    'Restituisce 1"
    if (-not $completeFull.Contains($script:bindCall) -or (Count-Of $vb 'BindCartBanner()') -ne 2) { $f.Add('S01 banner letto in fondo a PreRenderComplete, dopo lo stato definitivo del carrello') }
    $bind = Get-Between $vb 'Private Sub BindCartBanner()' 'End Sub'
    $iClear = $bind.IndexOf($script:clearLines)
    $iGuard = $bind.IndexOf($script:guardLine)
    $iCompany = $bind.IndexOf($script:companyLine)
    $iRead = $bind.IndexOf('StorefrontCartBanner.ReadHtml(connection, companyId, AddressOf IsCartBannerOwnHost)')
    if ($iClear -lt 0 -or $iGuard -lt $iClear -or $iCompany -lt $iGuard -or $iRead -lt $iCompany) { $f.Add('S02 prima vuoto, poi niente in spedizione, riepilogo, carrello non consultabile e senza azienda') }
    if (-not $bind.Contains('GetSessionInt("AziendaID", 0)') -or $bind.Contains('Request.')) { $f.Add('S03 azienda dalla sessione del negozio, mai dalla richiesta') }
    if (-not $bind.Contains('Using connection As New MySqlConnection(') -or -not $bind.Contains('KeepStoreLog.Error(') -or $bind -match 'KeepStoreLog\.Error\([^)]*,\s*ex\s*,') { $f.Add('S04 connessione propria e registro senza il testo dell''errore') }
    $iActions = $aspx.IndexOf('<asp:Literal ID="litClearCartAction" runat="server" />')
    $iPh = $aspx.IndexOf($script:placeholder)
    $iUnico = $aspx.IndexOf('<asp:Panel ID="Panel_Unico"')
    $iEmptyEnd = $aspx.IndexOf('</asp:Panel>', $aspx.IndexOf('<asp:Panel ID="CartEmptyPanel"'))
    if ((Count-Of $aspx $script:placeholder) -ne 1 -or $iPh -lt $iActions -or $iPh -gt $iUnico -or $iPh -lt $iEmptyEnd) { $f.Add('S05 un solo segnaposto dopo i pulsanti del primo passo, fuori dal passo di spedizione') }
    $between = $aspx.Substring([Math]::Max(0, $iActions), [Math]::Max(0, $iPh - $iActions))
    if ((Count-Of $between '</div>') -ne 3) { $f.Add('S06 segnaposto fuori dalla griglia a due colonne del carrello') }
    if (-not $aspx.Contains('<link rel="stylesheet" href="<%= ThemeManager.Asset("css/banner-site.css") & "?v=20261223-cart1a" %>" />')) { $f.Add('S07 foglio di stile del banner') }
    if ($cls -eq '' -or -not $cls.Contains($script:readLine) -or -not $cls.Contains($script:rowsOnly)) { $f.Add('S08 solo la posizione 6 della vista, nessun ripiego') }
    if (-not $cls.Contains($script:folderLine) -or -not $cls.Contains($script:plainCheck)) { $f.Add('S09 immagine solo dalla cartella banner/ con un nome semplice') }
    return $f.ToArray()
}
$pageFail = @(Get-PageFailures $vbSrc $aspxSrc $classSrc)
Check ($pageFail.Count -eq 0) ('S01-S09 sorgente: ' + ($pageFail -join '; '))
Check ($cssSrc.Contains('.ks-cart-banner {') -and $cssSrc.Contains('@media (min-width: 576px)') -and $cssSrc.Contains('.ks-cart-banner-cta:focus-visible')) 'S10 stile del banner: impilato sul telefono, affiancato da 576 px, fuoco visibile'
if ($pageFail.Count -eq 0) {
    $mutants = @(
        @('MS1 banner letto in PreRender', (Mutate $vbSrc $bindCall "        ApplyCartReadAvailabilityUi()`n    End Sub" 'MS1').Replace("Handles Me.PreRender`n", "Handles Me.PreRender`n        BindCartBanner()`n"), $aspxSrc, $classSrc),
        @('MS2 banner anche col carrello non consultabile', (Mutate $vbSrc $guardLine 'If IsCheckoutStepVisible() Then Return' 'MS2'), $aspxSrc, $classSrc),
        @('MS3 banner anche in spedizione e pagamento', (Mutate $vbSrc $guardLine 'If _cartReadUnavailable Then Return' 'MS3'), $aspxSrc, $classSrc),
        @('MS4 banner vecchio non azzerato', (Mutate $vbSrc $clearLines 'phCartBanner.Visible = False' 'MS4'), $aspxSrc, $classSrc),
        @('MS5 segnaposto dentro i pulsanti', $vbSrc, (Mutate $aspxSrc $placeholder '' 'MS5').Replace('<asp:Literal ID="litClearCartAction" runat="server" />', '<asp:Literal ID="litClearCartAction" runat="server" />' + $placeholder), $classSrc),
        @('MS6 ripiego senza la vista', $vbSrc, $aspxSrc, (Mutate $classSrc $rowsOnly 'If slots.Outcome = StorefrontBannerSlotsOutcome.Failed Then Return String.Empty' 'MS6')),
        @('MS7 immagine non confinata', $vbSrc, $aspxSrc, (Mutate $classSrc $plainCheck 'If name.Length = 0 Then Return' 'MS7'))
    )
    foreach ($m in $mutants) { Check (@(Get-PageFailures $m[1] $m[2] $m[3]).Count -gt 0) ('MUT_' + $m[0] + ' mutazione sorgente non rilevata') }
}

# ---- 2. Classe reale compilata (collaudo VB) piu mutazioni ----
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('ks-cartbanner-' + [guid]::NewGuid().ToString('N'))
$mysqlDll = Join-Path $repoRoot 'Bin\MySql.Data.dll'
$policyPath = Join-Path $repoRoot 'App_Code\StorefrontBannerLinkPolicy.vb'
$deps = @('App_Code\StorefrontBannerSlots.vb', 'App_Code\StorefrontBannerImage.vb', 'App_Code\KeepStoreImageHeader.vb') | ForEach-Object { Join-Path $repoRoot $_ }
function Invoke-Harness([string]$classPath, [string]$name) {
    $exe = Join-Path $tempRoot ($name + '.exe')
    $all = @($classPath, $policyPath) + $deps + @((Join-Path $repoRoot 'Tools\StorefrontCartBannerHarness.vb'))
    & $compiler /nologo /target:exe "/out:$exe" /reference:System.dll /reference:System.Data.dll /reference:System.Xml.dll /reference:System.Web.dll /reference:System.Drawing.dll /reference:System.Core.dll "/reference:$mysqlDll" @all | Out-Null
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ ExitCode = 99; Output = @('COMPILE_FAILED') } }
    $lines = @(& $exe | ForEach-Object { [string]$_ })
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $lines }
}
New-Item -ItemType Directory -Path $tempRoot | Out-Null
try {
    Get-ChildItem -LiteralPath (Join-Path $repoRoot 'Bin') -Filter '*.dll' | Where-Object { $_.Name -match '^(MySql\.Data|System\.|BouncyCastle|Google\.Protobuf)' } |
        ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $tempRoot }
    if ($classSrc -eq '') { Check $false 'H00 App_Code/StorefrontCartBanner.vb assente' }
    else {
        $real = Invoke-Harness (Join-Path $repoRoot 'App_Code\StorefrontCartBanner.vb') 'real'
        Check ($real.ExitCode -eq 0) ('H01 collaudo sulla classe reale: ' + ((@($real.Output) | Where-Object { $_ -like 'FAIL *' -or $_ -eq 'COMPILE_FAILED' }) -join '; '))
        if ($real.ExitCode -eq 0) {
            $behaviour = @(
                @('C1 link vuoto col pulsante verso il catalogo', 'If raw.Length = 0 Then Return', 'If raw.Length = 0 Then href = "articoli.aspx" : mode = StorefrontBannerLinkPolicy.ModeInternal : Return'),
                @('C2 link interno senza il controllo finale', 'If StorefrontBannerLinkPolicy.IsSafeLink(candidate) Then', 'If True Then'),
                @('C3 altro dominio accettato come interno', 'If Not isOwnHost(absolute.DnsSafeHost) Then Return', 'If False Then Return'),
                @('C4 testo non codificato', 'HttpUtility.HtmlEncode(view.Title)', 'view.Title'),
                @('C5 immagine con un percorso', 'If name.IndexOfAny(UnsafeNameChars) >= 0', 'If name.IndexOfAny(New Char() {ChrW(34)}) >= 0')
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

# ---- 3. LAB: banner di prova di posizione 6 delle aziende 1 e 2 (ID 900301-900320), carrello da ospite ----
if ($Lab -or $CleanupOnly) {
    $tmp = Join-Path $env:TEMP ('ks-cartbanner-lab-' + [guid]::NewGuid().ToString('N'))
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
    function Get-Cart([string]$url, [string]$name) {
        $out = Join-Path $tmp $name
        $hostName = ([uri]$url).Host
        $code = (& curl.exe --noproxy '*' -s --max-time 180 --resolve ($hostName + ':18843:127.0.0.1') -o $out -w '%{http_code}' ($url + 'carrello.aspx')) -join ''
        $html = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) } else { '' }
        return [pscustomobject]@{ Code = $code; Html = $html }
    }
    function Get-Banner([string]$html) { return [regex]::Match($html, '(?s)<aside class="ks-cart-banner".*?</aside>').Value }
    # Fermo vero se non e il LAB: la PREPARE di una tabella che non esiste da errore e il client si ferma prima di ogni scrittura.
    $guard = "SET @ks_s = IF(@@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10' AND DATABASE() = 'keepstore_regorder_lab_20261025', 'SELECT 1 AS lab_ok', 'SELECT 1 FROM ks_stop_non_e_il_lab'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st; "
    $cleanup = $guard + 'DELETE FROM bannerv2_click WHERE BannerId BETWEEN 900301 AND 900320; DELETE FROM bannerv2 WHERE ID BETWEEN 900301 AND 900320;'
    # SITE-BANNER-TEST-AUTOINC-1A: gli ID espliciti dei banner di prova alzano l'AUTO_INCREMENT di bannerv2 e la DELETE non lo
    # riporta indietro (il LAB restava a 900326). Si legge il contatore prima di scrivere e la pulizia lo rimette; senza un valore
    # letto (solo pulizia, o contatore gia alzato da un giro interrotto) si rimette MAX(ID)+1. InnoDB non scende mai sotto MAX(ID)+1.
    function Get-AutoIncrement {
        $out = Invoke-Lab "SET SESSION information_schema_stats_expiry = 0; SELECT AUTO_INCREMENT FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2';"
        $v = @($out | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\d+$' })
        if ($v.Count -eq 1) { return [long]$v[0] }
        return [long]0
    }
    function Get-RestoreSql([long]$value) {
        if ($value -gt 0 -and $value -lt 900301) { return (' ALTER TABLE bannerv2 AUTO_INCREMENT = ' + $value + ';') }
        return " SET @ks_next = (SELECT COALESCE(MAX(ID), 0) + 1 FROM bannerv2); SET @ks_s = CONCAT('ALTER TABLE bannerv2 AUTO_INCREMENT = ', @ks_next); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st;"
    }
    if ($CleanupOnly) {
        $null = Invoke-Lab ($cleanup + (Get-RestoreSql 0)) -Write
        Write-Output 'SITE_BANNER_CART_CLEANUP_DONE'
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
        exit 0
    }
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest)) { Write-Output 'FAIL L00 sito LAB non disponibile o non allineato'; exit 1 }
    # Un file vero della cartella banner/ del sito LAB per il banner con immagine.
    $bannerFolder = Join-Path $SitePath 'Public\assets\images\banner'
    $realImage = @(Get-ChildItem -LiteralPath $bannerFolder -File -Filter '*.jpg' | Where-Object { $_.Name -notlike 'banner-predefinito-*' -and $_.Name -match '^[A-Za-z0-9_.-]+$' } | Select-Object -First 1)
    if ($realImage.Count -eq 0) { Write-Output 'FAIL L00 nessun file jpg nella cartella banner del sito LAB'; exit 1 }
    $img = $realImage[0].Name
    # id, azienda, ordinamento, titolo, immagine (SQL), sottotitolo (SQL), testo del pulsante (SQL), link (SQL), target (SQL), abilitato, fine (SQL).
    $fixtures = @(
        @(900301, 1, -30, 'KSCB01 disabilitato', "'$img'", 'NULL', 'NULL', "'articoli.aspx'", "'_parent'", 0, 'NULL'),
        @(900302, 1, -29, 'KSCB02 scaduto', "'$img'", 'NULL', 'NULL', "'articoli.aspx'", "'_parent'", 1, 'CURDATE() - INTERVAL 1 DAY'),
        @(900303, 1, -28, 'KSCB03 <b>primo</b>', "'$img'", "'KSCB03 sotto'", "'KSCB03 vai'", "'articoli.aspx?q=kscb03'", "'_parent'", 1, 'NULL'),
        @(900304, 1, -27, 'KSCB04 secondo', "'$img'", 'NULL', 'NULL', "'articoli.aspx?q=kscb04'", "'_parent'", 1, 'NULL'),
        @(900311, 2, -30, 'KSCB11 solo testo', "'kscb-file-che-manca.jpg'", 'NULL', "'KSCB11 no'", "'javascript:alert(1)'", "'_parent'", 1, 'NULL'),
        @(900312, 2, -29, 'KSCB12 secondo', 'NULL', 'NULL', 'NULL', "'articoli.aspx'", "'_parent'", 1, 'NULL')
    )
    [long]$savedAi = Get-AutoIncrement
    try {
        $ins = New-Object System.Collections.Generic.List[string]
        foreach ($x in $fixtures) { $ins.Add(("({0}, {1}, 6, {2}, '{3}', {4}, {5}, {6}, {7}, {8}, {9}, NULL, {10})" -f $x)) }
        $null = Invoke-Lab ($cleanup + ' INSERT INTO bannerv2 (ID, AziendeId, Posizione, Ordinamento, Descrizione, Immagine, Sottotitolo, TestoPulsante, Link, Target, Abilitato, DataInizio, DataFine) VALUES ' + ($ins -join ', ') + ';') -Write
        $one = Get-Cart $BaseUrl 'cart1.html'
        $two = Get-Cart $SecondUrl 'cart2.html'
        Check ($one.Code -eq '200' -and $two.Code -eq '200') ('L01 carrello delle due aziende: ' + $one.Code + ' ' + $two.Code)
        $b1 = Get-Banner $one.Html
        $b2 = Get-Banner $two.Html
        Check ($one.Html.Contains('class="ks-cart-empty ks-cart-empty-card"') -and $two.Html.Contains('class="ks-cart-empty ks-cart-empty-card"')) 'L02 carrello vuoto da ospite'
        Check ((Count-Of $one.Html '<aside class="ks-cart-banner"') -eq 1 -and $b1.Contains('<p class="ks-cart-banner-title">KSCB03 &lt;b&gt;primo&lt;/b&gt;</p>')) ('L03 il primo banner visibile dell''azienda 1, titolo codificato: ' + $b1)
        Check ($b1.Contains('<p class="ks-cart-banner-copy">KSCB03 sotto</p>') -and $b1.Contains('href="articoli.aspx?q=kscb03" class="tf-btn btn-line ks-cart-banner-cta">') -and $b1.Contains('<span>KSCB03 vai</span>')) 'L04 sottotitolo, collegamento e testo del pulsante'
        Check ($b1 -match ' width="\d+" height="\d+" loading="lazy" decoding="async" alt="KSCB03 &lt;b&gt;primo&lt;/b&gt;"' -and $b1.Contains('/Public/assets/images/banner/')) 'L05 immagine dalla cartella banner, misure, caricamento pigro'
        foreach ($k in @('KSCB01', 'KSCB02', 'KSCB04', 'KSCB11', 'KSCB12')) { Check (-not $one.Html.Contains($k)) ('L06 banner che non esce per l''azienda 1: ' + $k) }
        Check ((Count-Of $two.Html '<aside class="ks-cart-banner"') -eq 1 -and $b2.Contains('KSCB11 solo testo') -and -not $b2.Contains('<img') -and -not $b2.Contains('<a ') -and -not $two.Html.Contains('KSCB11 no')) ('L07 azienda 2: solo testo, link ostile senza pulsante: ' + $b2)
        foreach ($k in @('KSCB03', 'KSCB12')) { Check (-not $two.Html.Contains($k)) ('L08 banner che non esce per l''azienda 2: ' + $k) }
        $iBanner = $one.Html.IndexOf('<aside class="ks-cart-banner"')
        $iEmpty = $one.Html.IndexOf('ks-cart-empty-card')
        Check ($iEmpty -ge 0 -and $iBanner -gt $iEmpty) 'L09 banner sotto il carrello vuoto'
    }
    finally {
        if (-not $KeepFixtures) { $null = Invoke-Lab ($cleanup + (Get-RestoreSql $savedAi)) -Write; $afterAi = Get-AutoIncrement }
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($Lab -and -not $CleanupOnly -and -not $KeepFixtures.IsPresent -and $savedAi -gt 0 -and $savedAi -lt 900301) {
    Check ($afterAi -eq $savedAi) ('L99 contatore di bannerv2 rimesso: prima ' + $savedAi + ', dopo ' + $afterAi)
}

if ($failures.Count -gt 0) {
    foreach ($x in $failures) { Write-Output ('FAIL ' + $x) }
    Write-Output ('SITE_BANNER_CART_FAIL passed=' + $passes + ' failed=' + $failures.Count)
    exit 1
}
Write-Output ('SITE_BANNER_CART_PASS passed=' + $passes)
exit 0
