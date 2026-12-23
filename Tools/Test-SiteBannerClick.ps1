[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB con banner di prova temporanei delle aziende 1 e 2 (ID 900321-900340, cancellati alla fine).
    [switch]$Lab,
    # Con -Lab: anche un click vero di Edge (sendBeacon) sul banner del carrello.
    [switch]$Browser,
    [switch]$CleanupOnly,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$SecondUrl = 'https://www.webaffare.it:18843/',
    [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site'
)

# SITE-BANNER-CLICK-1A (progetto BANNER-UNICO-1A, richiesta PO 23/12/2026 "Banner carrello e click").
# Prima (stable b5885610): nessun click registrato; la tabella bannerv2_click e la routine BannerSitoClick non le usava nessuno.
# Ora: banner-click.ashx (solo POST, provenienza uguale, sessione esistente, azienda dell'host = azienda della sessione, un
# click per sessione e banner ogni 30 minuti, sempre 204) chiamato da js/banner-click.js con sendBeacon; data-ks-banner-id
# solo sui banner letti dalla vista (slide e riquadri della HOME, banner del carrello), mai sulle slide promosse o vecchie.
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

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

$ashxSrc = Read-Repo 'banner-click.ashx'
$handlerSrc = Read-Repo 'App_Code\StorefrontBannerClickHandler.vb'
$policySrc = Read-Repo 'App_Code\StorefrontBannerClickPolicy.vb'
$jsSrc = Read-Repo 'Public\assets\keepstore\js\banner-click.js'
$homeVb = Read-Repo 'Default.aspx.vb'
$homeAspx = Read-Repo 'Default.aspx'
$cartAspx = Read-Repo 'carrello.aspx'
$cartClass = Read-Repo 'App_Code\StorefrontCartBanner.vb'

$script:originLine = 'If Not StorefrontBannerClickPolicy.IsSameOrigin(request.Headers("Sec-Fetch-Site"), request.Headers("Origin"), request.Url.Scheme, request.Url.Host, request.Url.Port) Then Return'
$script:newSessionLine = 'If session Is Nothing OrElse session.IsNewSession Then Return'
$script:companyLine = 'If StorefrontCommercialIsolationPolicy.PositiveInteger(session("AziendaID")) <> tenant.CompanyId Then Return'
$script:claimLine = 'If Not Dedupe.TryClaim(key, DateTime.UtcNow) Then Return'
$script:callLine = 'New MySqlCommand("CALL BannerSitoClick(@id, @azienda)", connection)'
$script:queryLine = 'If request.QueryString.Count <> 0 OrElse Not request.IsSecureConnection Then Return'
$script:viewFlag = 'fromView = True'
$script:sideZero = 'newRow("BannerId") = 0'
$script:prepareId = 'newRow("BannerId") = If(withBannerId AndAlso row.Table.Columns.Contains("id"), SafeInt(row("id")), 0)'
$script:jsPrevented = "if (event.defaultPrevented) {"
$script:jsAux = "if (event.type === 'auxclick' && event.button !== 1) {"
$script:scriptTag = '<script src="<%= ThemeManager.Asset("js/banner-click.js") & "?v=20261223-click1a" %>" data-endpoint="<%= ResolveUrl("~/banner-click.ashx") %>" defer></script>'

# ---- 1. Sorgente ----
function Get-SourceFailures([string]$handler, [string]$homeCode, [string]$homeMarkup, [string]$js, [string]$cartMarkup, [string]$cart) {
    $f = New-Object System.Collections.Generic.List[string]
    if (-not $ashxSrc.Contains('<%@ WebHandler Language="VB" Class="StorefrontBannerClickHandler" %>')) { $f.Add('C01 banner-click.ashx') }
    if (-not $handler.Contains('Implements IHttpHandler, IReadOnlySessionState') -or $handler.Contains('IRequiresSessionState')) { $f.Add('C02 sessione in sola lettura') }
    $process = Get-Between $handler 'Public Sub ProcessRequest(' 'End Sub'
    $i405 = $process.IndexOf('context.Response.StatusCode = 405')
    $iRecord = $process.IndexOf('RecordClick(context)')
    $i204 = $process.IndexOf('context.Response.StatusCode = 204')
    if ($i405 -lt 0 -or $iRecord -lt $i405 -or $i204 -lt $iRecord -or -not $process.Contains('Catch ex As Exception')) { $f.Add('C03 solo POST (405), poi sempre 204 anche dopo un errore') }
    $record = Get-Between $handler 'Private Shared Sub RecordClick(' "`n    End Sub"
    $order = @($script:queryLine, $script:originLine, 'If Not TryReadBannerId(request, bannerId) Then Return', $script:newSessionLine, $script:companyLine, $script:claimLine, $script:callLine) | ForEach-Object { $record.IndexOf($_) }
    $sorted = $true
    for ($k = 0; $k -lt $order.Count; $k++) { if ($order[$k] -lt 0 -or ($k -gt 0 -and $order[$k] -lt $order[$k - 1])) { $sorted = $false } }
    if (-not $sorted) { $f.Add('C04 query string e HTTPS, provenienza, corpo, sessione, azienda, doppione, poi la routine') }
    if ($handler -match 'Request\.(Form|Params)|QueryString\(|request\.Cookies' -or -not $record.Contains('Dim companyId As Integer = tenant.CompanyId')) { $f.Add('C05 azienda solo da host e sessione, nulla dal corpo o dai parametri') }
    if (-not ($record -match '(?s)Catch\s+Dedupe\.Release\(key\)\s+Throw')) { $f.Add('C06 routine fallita: doppione liberato') }
    if (-not $handler.Contains('KeepStoreLog.Error("banner-click", "Banner click not recorded. errorType=" & errorType & ".", Nothing, context)') -or -not $handler.Contains('If Not LogGate.ShouldLog(errorType, DateTime.UtcNow) Then Return')) { $f.Add('C07 registro col solo tipo, una volta ogni 10 minuti') }
    if (-not $handler.Contains('New StorefrontBannerClickDedupe(TimeSpan.FromMinutes(30), 20000)')) { $f.Add('C08 doppioni: 30 minuti, tetto 20000') }
    if (-not $js.Contains($script:jsPrevented) -or -not $js.Contains($script:jsAux) -or -not $js.Contains("if (event.type === 'click' && event.button !== 0) {") -or
        -not $js.Contains("document.addEventListener('click', handle, false);") -or -not $js.Contains("document.addEventListener('auxclick', handle, false);") -or
        -not $js.Contains("target.closest('a[href]')") -or -not $js.Contains("link.closest('[data-ks-banner-id]')") -or -not $js.Contains('navigator.sendBeacon(endpoint, body)') -or
        $js.Contains('preventDefault') -or $js.Contains('location')) { $f.Add('C09 un ascoltatore su document, solo link dei banner, click non annullato, sendBeacon, nessun cambio della navigazione') }
    if ((Count-Of $homeMarkup $script:scriptTag) -ne 1 -or (Count-Of $cartMarkup $script:scriptTag) -ne 1) { $f.Add('C10 script nella HOME e nel carrello') }
    if (-not $homeMarkup.Contains('<div class="ks-home-hero-banner ks-home-hero-panel"<%# BannerIdAttribute(Eval("BannerId")) %>>') -or
        -not $homeMarkup.Contains('<div class="ks-home-pair-card"<%# BannerIdAttribute(Eval("BannerId")) %>>') -or -not $homeMarkup.Contains('<div class="swiper-slide">')) { $f.Add('C11 attributo sul banner della slide e sul riquadro, dopo la classe') }
    $wide = Get-Between $homeCode 'Private Function GetHeroWideBanners()' 'End Function'
    $iRows = $wide.IndexOf('Case StorefrontBannerSlotsOutcome.Rows')
    $iFlag = $wide.IndexOf($script:viewFlag)
    $iMissing = $wide.IndexOf('Case StorefrontBannerSlotsOutcome.ViewMissing')
    if ($iRows -lt 0 -or $iFlag -lt $iRows -or $iMissing -lt $iFlag -or -not $wide.Contains('Return PrepareHeroRows(dt, "In evidenza", String.Empty, fromView)')) { $f.Add('C12 slide: id solo dalla vista, mai dalla lettura vecchia') }
    if (-not $homeCode.Contains('Return SliceTable(PrepareHeroRows(rows, "In evidenza", String.Empty, True), 0, StorefrontBannerSlots.HomePairLimit)')) { $f.Add('C13 riquadri: id dalla vista') }
    $side = Get-Between $homeCode 'Private Function ConvertSideRowsToHeroRows(' 'End Function'
    if (-not $side.Contains($script:sideZero) -or -not $homeCode.Contains($script:prepareId) -or -not $homeCode.Contains('dt.Columns.Add("BannerId", GetType(Integer))')) { $f.Add('C14 slide promosse dai laterali senza id') }
    if (-not $homeCode.Contains('Return " data-ks-banner-id=""" & id.ToString(CultureInfo.InvariantCulture) & """"') -or -not $homeCode.Contains('If id <= 0 Then Return String.Empty')) { $f.Add('C15 attributo solo con un id positivo') }
    if (-not $cart.Contains('If view.BannerId > 0 Then html.Append(" data-ks-banner-id=""").Append(view.BannerId.ToString(CultureInfo.InvariantCulture)).Append("""")')) { $f.Add('C16 banner del carrello con il suo id') }
    return $f.ToArray()
}
$srcFail = @(Get-SourceFailures $handlerSrc $homeVb $homeAspx $jsSrc $cartAspx $cartClass)
Check ($srcFail.Count -eq 0) ('C01-C16 sorgente: ' + ($srcFail -join '; '))
if ($srcFail.Count -eq 0) {
    $mutants = @(
        @('MC1 senza controllo della provenienza', (Mutate $handlerSrc $originLine '' 'MC1'), $homeVb, $homeAspx, $jsSrc, $cartAspx, $cartClass),
        @('MC2 senza doppioni', (Mutate $handlerSrc $claimLine '' 'MC2'), $homeVb, $homeAspx, $jsSrc, $cartAspx, $cartClass),
        @('MC3 azienda non confrontata con la sessione', (Mutate $handlerSrc $companyLine '' 'MC3'), $homeVb, $homeAspx, $jsSrc, $cartAspx, $cartClass),
        @('MC4 sessione nuova accettata', (Mutate $handlerSrc $newSessionLine 'If session Is Nothing Then Return' 'MC4'), $homeVb, $homeAspx, $jsSrc, $cartAspx, $cartClass),
        @('MC5 id anche dalle slide promosse', $handlerSrc, (Mutate $homeVb $sideZero 'newRow("BannerId") = SafeInt(row("id"))' 'MC5'), $homeAspx, $jsSrc, $cartAspx, $cartClass),
        @('MC6 id anche dalla lettura vecchia', $handlerSrc, (Mutate $homeVb $viewFlag 'fromView = fromView' 'MC6').Replace('Dim fromView As Boolean = False', 'Dim fromView As Boolean = True'), $homeAspx, $jsSrc, $cartAspx, $cartClass),
        @('MC7 click annullato contato', $handlerSrc, $homeVb, $homeAspx, (Mutate $jsSrc $jsPrevented 'if (false) {' 'MC7'), $cartAspx, $cartClass),
        @('MC8 tasto destro contato', $handlerSrc, $homeVb, $homeAspx, (Mutate $jsSrc $jsAux "if (event.type === 'auxclick' && false) {" 'MC8'), $cartAspx, $cartClass)
    )
    foreach ($m in $mutants) { Check (@(Get-SourceFailures $m[1] $m[2] $m[3] $m[4] $m[5] $m[6]).Count -gt 0) ('MUT_' + $m[0] + ' mutazione sorgente non rilevata') }
}

# ---- 2. Regole pure compilate (collaudo VB) piu mutazioni ----
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('ks-bannerclick-' + [guid]::NewGuid().ToString('N'))
function Invoke-Harness([string]$policyPath, [string]$name) {
    $exe = Join-Path $tempRoot ($name + '.exe')
    & $compiler /nologo /target:exe "/out:$exe" /reference:System.dll /reference:System.Core.dll $policyPath (Join-Path $repoRoot 'Tools\StorefrontBannerClickHarness.vb') | Out-Null
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ ExitCode = 99; Output = @('COMPILE_FAILED') } }
    $lines = @(& $exe | ForEach-Object { [string]$_ })
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $lines }
}
New-Item -ItemType Directory -Path $tempRoot | Out-Null
try {
    if ($policySrc -eq '') { Check $false 'H00 App_Code/StorefrontBannerClickPolicy.vb assente' }
    else {
        $real = Invoke-Harness (Join-Path $repoRoot 'App_Code\StorefrontBannerClickPolicy.vb') 'real'
        Check ($real.ExitCode -eq 0) ('H01 collaudo delle regole: ' + ((@($real.Output) | Where-Object { $_ -like 'FAIL *' -or $_ -eq 'COMPILE_FAILED' }) -join '; '))
        if ($real.ExitCode -eq 0) {
            $behaviour = @(
                @('P1 cross-site accettato', 'If site.Length > 0 AndAlso Not String.Equals(site, "same-origin", StringComparison.OrdinalIgnoreCase) Then Return False', ''),
                @('P2 porta non confrontata', 'OrElse' + "`r`n" + '               originUri.Port <> requestPort Then Return False', ' Then Return False'),
                @('P3 nessuna intestazione accettata', 'If site.Length = 0 AndAlso originText.Length = 0 Then Return False', ''),
                @('P4 doppione contato', 'If nowUtc - claimedAt < _window Then Return False', ''),
                @('P5 memoria senza limite', 'If _entries.Count >= _capacity Then Return False', ''),
                @('P6 zero iniziale accettato', 'OrElse digits(0) = "0"c Then Return False', ' Then Return False')
            )
            foreach ($b in $behaviour) {
                $path = Join-Path $tempRoot ('mut' + $b[0].Substring(1, 1) + '.vb')
                $raw = [IO.File]::ReadAllText((Join-Path $repoRoot 'App_Code\StorefrontBannerClickPolicy.vb'))
                $from = $b[1]; if (-not $raw.Contains($from)) { $from = $from.Replace("`r`n", "`n") }
                [IO.File]::WriteAllText($path, (Mutate $raw $from $b[2] $b[0]))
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

# ---- 3. LAB: banner di prova, sessioni da ospite, POST al gestore e conteggio nella tabella ----
if ($Lab -or $CleanupOnly) {
    $tmp = Join-Path $env:TEMP ('ks-bannerclick-lab-' + [guid]::NewGuid().ToString('N'))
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
    function Get-Clicks {
        $out = Invoke-Lab 'SELECT BannerId, Click FROM bannerv2_click WHERE BannerId BETWEEN 900321 AND 900340 AND Giorno = CURDATE() ORDER BY BannerId;'
        $map = @{}
        foreach ($line in $out) {
            $p = $line.TrimEnd("`r") -split "`t"
            if ($p.Count -eq 2 -and $p[0] -match '^\d+$') { $map[[int]$p[0]] = [int]$p[1] }
        }
        return $map
    }
    function Clicks($map, [int]$id) { if ($map.ContainsKey($id)) { return $map[$id] } return 0 }
    function Invoke-Curl([string]$url, [string[]]$extra) {
        $hostName = ([uri]$url).Host
        $out = Join-Path $tmp ('r' + [guid]::NewGuid().ToString('N') + '.html')
        $code = (& curl.exe --noproxy '*' -s --max-time 180 --resolve ($hostName + ':18843:127.0.0.1') -o $out -w '%{http_code}' @extra $url) -join ''
        $html = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) } else { '' }
        return [pscustomobject]@{ Code = $code; Html = $html }
    }
    function New-Session([string]$base, [string]$jar) { return Invoke-Curl ($base + 'carrello.aspx') @('-c', $jar, '-b', $jar) }
    function Send-Click([string]$base, [string]$jar, [string]$body, [hashtable]$headers, [string]$path = 'banner-click.ashx') {
        $extra = New-Object System.Collections.Generic.List[string]
        if ($jar) { $extra.AddRange([string[]]@('-b', $jar)) }
        foreach ($k in $headers.Keys) { $extra.AddRange([string[]]@('-H', ($k + ': ' + $headers[$k]))) }
        $extra.AddRange([string[]]@('-H', 'Content-Type: application/x-www-form-urlencoded;charset=UTF-8', '--data-raw', $body))
        return (Invoke-Curl ($base + $path) $extra.ToArray()).Code
    }
    $guard = "SET @ks_s = IF(@@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10' AND DATABASE() = 'keepstore_regorder_lab_20261025', 'SELECT 1 AS lab_ok', 'SELECT 1 FROM ks_stop_non_e_il_lab'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st; "
    $cleanup = $guard + 'DELETE FROM bannerv2_click WHERE BannerId BETWEEN 900321 AND 900340; DELETE FROM bannerv2 WHERE ID BETWEEN 900321 AND 900340;'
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
        Write-Output 'SITE_BANNER_CLICK_CLEANUP_DONE'
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
        exit 0
    }
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest)) { Write-Output 'FAIL L00 sito LAB non disponibile o non allineato'; exit 1 }
    $bannerFolder = Join-Path $SitePath 'Public\assets\images\banner'
    $realImage = @(Get-ChildItem -LiteralPath $bannerFolder -File -Filter '*.jpg' | Where-Object { $_.Name -notlike 'banner-predefinito-*' -and $_.Name -match '^[A-Za-z0-9_.-]+$' } | Select-Object -First 1)
    if ($realImage.Count -eq 0) { Write-Output 'FAIL L00 nessun file jpg nella cartella banner del sito LAB'; exit 1 }
    $img = $realImage[0].Name
    # id, azienda, posizione, ordinamento, titolo, abilitato.
    $fixtures = @(
        @(900321, 1, 6, -40, 'KSCK21 carrello', 1),
        @(900322, 2, 6, -40, 'KSCK22 carrello azienda 2', 1),
        @(900323, 1, 4, -40, 'KSCK23 spento', 0),
        @(900324, 1, 4, -39, 'KSCK24 riquadro', 1),
        @(900325, 1, 3, -40, 'KSCK25 slide', 1)
    )
    $taikunOrigin = $BaseUrl.TrimEnd('/')
    $webaffareOrigin = $SecondUrl.TrimEnd('/')
    $same = @{ 'Origin' = $taikunOrigin; 'Sec-Fetch-Site' = 'same-origin' }
    [long]$savedAi = Get-AutoIncrement
    try {
        $ins = New-Object System.Collections.Generic.List[string]
        foreach ($x in $fixtures) { $ins.Add(("({0}, {1}, {2}, {3}, '{4}', '$img', NULL, NULL, 'articoli.aspx?q=ksck', '_parent', {5}, NULL, NULL)" -f $x)) }
        $null = Invoke-Lab ($cleanup + ' INSERT INTO bannerv2 (ID, AziendeId, Posizione, Ordinamento, Descrizione, Immagine, Sottotitolo, TestoPulsante, Link, Target, Abilitato, DataInizio, DataFine) VALUES ' + ($ins -join ', ') + ';') -Write
        $jar1 = Join-Path $tmp 'jar1.txt'
        $jar2 = Join-Path $tmp 'jar2.txt'
        $cart1 = New-Session $BaseUrl $jar1
        $cart2 = New-Session $SecondUrl $jar2
        $homePage = Invoke-Curl $BaseUrl @('-b', $jar1)
        Check ($cart1.Code -eq '200' -and $cart2.Code -eq '200' -and $homePage.Code -eq '200') ('L01 carrello e HOME: ' + $cart1.Code + ' ' + $cart2.Code + ' ' + $homePage.Code)
        Check ($cart1.Html.Contains('<aside class="ks-cart-banner" data-ks-banner-id="900321" aria-label="In evidenza">') -and $cart1.Html.Contains('/banner-click.ashx" defer></script>')) 'L02 banner del carrello con il suo id e lo script'
        Check ($homePage.Html.Contains('<div class="ks-home-pair-card" data-ks-banner-id="900324">') -and $homePage.Html.Contains('<div class="ks-home-hero-banner ks-home-hero-panel" data-ks-banner-id="900325">')) 'L03 riquadro e slide della HOME con il loro id'
        Check (-not $homePage.Html.Contains('data-ks-banner-id="900323"')) 'L04 banner spento senza id (non esce)'
        Check ((Send-Click $BaseUrl $jar1 'id=900321' $same) -eq '204') 'L05 click valido: 204'
        $c = Get-Clicks
        Check ((Clicks $c 900321) -eq 1) ('L06 click registrato una volta: ' + (Clicks $c 900321))
        $null = Send-Click $BaseUrl $jar1 'id=900321' $same
        $c = Get-Clicks
        Check ((Clicks $c 900321) -eq 1) ('L07 doppione della stessa sessione non contato: ' + (Clicks $c 900321))
        $get = (Invoke-Curl ($BaseUrl + 'banner-click.ashx') @('-b', $jar1)).Code
        Check ($get -eq '405') ('L08 GET: ' + $get)
        $codes = @(
            (Send-Click $BaseUrl $jar1 'id=900324' @{ 'Origin' = $taikunOrigin; 'Sec-Fetch-Site' = 'cross-site' }),
            (Send-Click $BaseUrl $jar1 'id=900324' @{ 'Origin' = 'https://www.esempio-estraneo.test' }),
            (Send-Click $BaseUrl $jar1 'id=900324' @{ 'Origin' = 'null' }),
            (Send-Click $BaseUrl $jar1 'id=900324' @{}),
            (Send-Click $BaseUrl $null 'id=900324' $same),
            (Send-Click $BaseUrl $jar1 'id=900324' $same 'banner-click.ashx?x=1'),
            (Send-Click $BaseUrl $jar1 'id=0900324' $same),
            (Send-Click $BaseUrl $jar1 'id=900324&azienda=2' $same)
        )
        Check (@($codes | Where-Object { $_ -ne '204' }).Count -eq 0) ('L09 richieste respinte rispondono comunque 204: ' + ($codes -join ' '))
        $c = Get-Clicks
        Check ((Clicks $c 900324) -eq 0) ('L10 cross-site, Origin estraneo o null, nessuna intestazione, sessione nuova, query string, corpo non valido: nessun click (' + (Clicks $c 900324) + ')')
        $null = Send-Click $BaseUrl $jar1 'id=900322' $same
        $null = Send-Click $BaseUrl $jar1 'id=900323' $same
        $c = Get-Clicks
        Check ((Clicks $c 900322) -eq 0 -and (Clicks $c 900323) -eq 0) 'L11 banner di un''altra azienda o spento: nessun click'
        # Sessione dell'azienda 1 mandata all'host dell'azienda 2: azienda della sessione diversa da quella dell'host.
        # Il nome del cookie di sessione dipende dalla configurazione (sul LAB non e ASP.NET_SessionId): si mandano tutti.
        $cookieLines = @(Get-Content -LiteralPath $jar1 | Where-Object { $_ -match "`t" -and ($_ -notmatch '^#' -or $_ -match '^#HttpOnly_') })
        Check ($cookieLines.Count -ge 1) 'L12 cookie della sessione del carrello'
        if ($cookieLines.Count -ge 1) {
            $cookieHeader = (@($cookieLines | ForEach-Object { $q = $_ -split "`t"; $q[5] + '=' + $q[6] }) -join '; ')
            $null = Send-Click $SecondUrl $null 'id=900322' @{ 'Origin' = $webaffareOrigin; 'Sec-Fetch-Site' = 'same-origin'; 'Cookie' = $cookieHeader }
            $c = Get-Clicks
            Check ((Clicks $c 900322) -eq 0) 'L13 sessione dell''azienda 1 sull''host dell''azienda 2: nessun click'
            # Controllo: lo stesso cookie sull'host giusto conta (la sessione mandata a mano e valida, L13 non passa per caso).
            $null = Send-Click $BaseUrl $null 'id=900325' @{ 'Origin' = $taikunOrigin; 'Sec-Fetch-Site' = 'same-origin'; 'Cookie' = $cookieHeader }
            $c = Get-Clicks
            Check ((Clicks $c 900325) -eq 1) ('L13b stesso cookie sull''host dell''azienda 1: contato (' + (Clicks $c 900325) + ')')
        }
        $null = Send-Click $SecondUrl $jar2 'id=900322' @{ 'Origin' = $webaffareOrigin; 'Sec-Fetch-Site' = 'same-origin' }
        $null = Send-Click $BaseUrl $jar1 'id=900324' $same
        $c = Get-Clicks
        Check ((Clicks $c 900322) -eq 1 -and (Clicks $c 900324) -eq 1) ('L14 azienda 2 dal suo host e riquadro dell''azienda 1 contati: ' + (Clicks $c 900322) + ' ' + (Clicks $c 900324))
        if ($Browser) {
            . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
            $b = Start-KsBrowser -LoopbackHosts @(([uri]$BaseUrl).Host) -Width 1280 -Height 900
            try {
                Open-KsUrl $b ($BaseUrl + 'carrello.aspx')
                $null = Invoke-KsJs $b "(function(){var a=document.querySelector('[data-ks-banner-id=""900321""] a.ks-cart-banner-cta'); if(!a){return 'nolink';} a.addEventListener('click',function(e){e.preventDefault();},{once:true}); var ev=new MouseEvent('click',{bubbles:true,cancelable:true,button:0}); a.dispatchEvent(ev); return 'ok';})()"
                $null = Invoke-KsJs $b "(function(){var a=document.querySelector('[data-ks-banner-id=""900321""] a.ks-cart-banner-cta'); var ev=new MouseEvent('auxclick',{bubbles:true,cancelable:true,button:1}); a.dispatchEvent(ev); return 'ok';})()"
                Start-Sleep -Seconds 2
                $c = Get-Clicks
                Check ((Clicks $c 900321) -eq 2) ('L15 Edge: click annullato non contato, clic centrale contato da sendBeacon (Origin e Sec-Fetch-Site veri): ' + (Clicks $c 900321))
            }
            finally { Stop-KsBrowser $b }
        }
    }
    finally {
        $null = Invoke-Lab ($cleanup + (Get-RestoreSql $savedAi)) -Write
        $afterAi = Get-AutoIncrement
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($Lab -and -not $CleanupOnly -and $savedAi -gt 0 -and $savedAi -lt 900301) {
    Check ($afterAi -eq $savedAi) ('L99 contatore di bannerv2 rimesso: prima ' + $savedAi + ', dopo ' + $afterAi)
}

if ($failures.Count -gt 0) {
    foreach ($x in $failures) { Write-Output ('FAIL ' + $x) }
    Write-Output ('SITE_BANNER_CLICK_FAIL passed=' + $passes + ' failed=' + $failures.Count)
    exit 1
}
Write-Output ('SITE_BANNER_CLICK_PASS passed=' + $passes)
exit 0
