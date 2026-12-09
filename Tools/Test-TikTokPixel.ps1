[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# TIKTOK-PIXEL-1A - pixel di TikTok come quello di Meta: finalita t nel consenso, snippet SOLO col consenso e con l'interruttore KeepStore.TikTokPixel.Enabled
# (spento per impostazione), codice per azienda nella tabella aziende_tiktok_pixel (docs/TIKTOK_PIXEL_DB_SCRIPTS.md), CSP bit 8, scadenza dei cookie di TikTok
# indipendente da Meta. (A) prova unitaria compilata (Tools\TikTokPixelHarness.vb), (B) sorgente e script del database, (C) mutanti, (D) sito LAB (https,
# 127.0.0.1:18843): tabella creata e tolta con gli script del documento, interruttori accesi solo nel web.config del LAB e rimessi, rete di TikTok e Meta BLOCCATA
# nel browser (nessuna chiamata vera), coda window.ttq letta (load, page, ViewContent). Codice del pixel finto. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $root $rel), $utf8)).Replace("`r`n", "`n") }
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$fails = New-Object Collections.Generic.List[string]
function Fail([string]$m) { $fails.Add($m); Write-Host ('  FAIL ' + $m) }
$src = @{
    con = Read-Repo 'App_Code\KeepStoreConsent.vb'; csp = Read-Repo 'App_Code\KeepStoreContentSecurityPolicy.vb'; px = Read-Repo 'App_Code\KeepStoreMetaPixel.vb'
    tt = Read-Repo 'App_Code\KeepStoreTikTokPixel.vb'; ttd = Read-Repo 'App_Code\KeepStoreTikTokPixelData.vb'; host = Read-Repo 'App_Code\KeepStoreConsentHost.vb'
    cat = Read-Repo 'App_Code\KeepStoreCookieCatalog.vb'; mas = Read-Repo 'Page.master'; mvb = Read-Repo 'Page.master.vb'; cons = Read-Repo 'consent.aspx.vb'
    art = Read-Repo 'articolo.aspx.vb'; doc = Read-Repo 'docs\TIKTOK_PIXEL_DB_SCRIPTS.md'; tenant = Read-Repo 'App_Code\StorefrontSeoTenantContext.vb'
}
$unitKeys = @('con', 'csp', 'px', 'tt')
$tmpU = Join-Path ([IO.Path]::GetTempPath()) ('KsTikTok-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmpU | Out-Null

# ---------------------------------------------------------------- (A) prova unitaria
function Run-Unit($set) {
    $dir = Join-Path $tmpU ([Guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Path $dir | Out-Null
    $files = @(); foreach ($k in $unitKeys) { $f = Join-Path $dir ($k + '.vb'); [IO.File]::WriteAllText($f, $set[$k].Replace("`n", "`r`n"), $utf8); $files += $f }
    $exe = Join-Path $dir 'h.exe'
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        $out = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ ('/out:' + $exe) /reference:System.dll /reference:System.Core.dll /reference:System.Web.dll /reference:System.Configuration.dll $files (Join-Path $PSScriptRoot 'TikTokPixelHarness.vb') 2>&1
        if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Compiled = $false; Fails = 1; Lines = @($out | ForEach-Object { [string]$_ }) } }
        $lines = @(& $exe 2>&1 | ForEach-Object { [string]$_ })
    } finally { $ErrorActionPreference = $prev }
    return [pscustomobject]@{ Compiled = $true; Fails = @($lines | Where-Object { $_ -like 'FAIL *' }).Count; Lines = $lines }
}
Write-Host '(A) prova unitaria'
$u = Run-Unit $src
if (-not $u.Compiled) { $u.Lines | Select-Object -First 15 | ForEach-Object { Write-Host ('    ' + $_) }; Fail 'A0 harness non compilato' }
else { $u.Lines | Where-Object { $_ -like 'FAIL *' } | ForEach-Object { Write-Host ('    ' + $_) }; if ($u.Fails -gt 0) { Fail ('A1 prova unitaria: ' + $u.Fails + ' fallimenti') } else { Write-Host ('  ok   A1 ' + (@($u.Lines | Where-Object { $_ -like '  ok *' }).Count) + ' casi') } }

# ---------------------------------------------------------------- (B) sorgente
function Get-Body([string]$text, [string]$header) {
    $m = [regex]::Match($text, '(?s)' + $header + '.*?\n    End (Sub|Function)')
    if ($m.Success) { return $m.Value } else { return '' }
}
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
function Get-SourceFailures($s) {
    $f = New-Object Collections.Generic.List[string]
    if ($s.mas -notmatch '(?s)<head runat="server">.*<asp:Literal ID="litMetaPixel" runat="server" EnableViewState="False" />\s*<asp:Literal ID="litTikTokPixel" runat="server" EnableViewState="False" />.*</head>') { $f.Add('B1 il pixel di TikTok e un Literal senza ViewState nella head') }
    $third = Get-Body $s.mvb 'Private Sub PrepareThirdPartyScripts\(\)'
    $tid = Get-Body $s.mvb 'Private Function TikTokPixelIdForThisRequest\(\) As String'
    foreach ($g in @('If Not KeepStoreTikTokPixel.IsEnabled() Then Return String.Empty', 'If Not IsFinalGetResponse() Then Return String.Empty', 'If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty', 'Return KeepStoreTikTokPixelData.PixelIdForCompany(tenant.CompanyId)')) {
        if (-not $tid.Contains($g)) { $f.Add('B2 codice dell host solo con interruttore, risposta finale GET 200 e azienda: ' + $g) }
    }
    $lines = @(
        'If litGoogleStoreWidget Is Nothing OrElse litMetaPixel Is Nothing OrElse litTikTokPixel Is Nothing OrElse litConsentBanner Is Nothing OrElse litGoogleSurvey Is Nothing Then Return',
        'Dim tiktokPixelId As String = TikTokPixelIdForThisRequest()',
        'If tiktokPixelId.Length > 0 AndAlso KeepStoreTikTokPixel.IsPixelPage(path) AndAlso KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeTikTok) = KeepStoreConsent.ConsentState.Accepted Then tiktokScript = KeepStoreTikTokPixel.BuildPixelScript(tiktokPixelId, KeepStoreTikTokPixel.TakeViewContentCall(Context.Items, path))',
        'Dim scopes As String = KeepStoreConsent.ScopesFor(pixelId, googleMerchantId, KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokPixelId:=tiktokPixelId)',
        'If tiktokScript.Length > 0 Then flags = flags Or KeepStoreContentSecurityPolicy.FlagTikTokPixel',
        'If flags <> 0 AndAlso Not KeepStoreSecurity.AllowThirdParty(Response, flags) Then Return',
        'litTikTokPixel.Text = tiktokScript')
    $pos = -1
    foreach ($g in $lines) { $i = $third.IndexOf($g, [StringComparison]::Ordinal); if ($i -lt 0 -or $i -le $pos) { $f.Add('B3 PrepareThirdPartyScripts, riga mancante o fuori ordine: ' + $g.Substring(0, [Math]::Min(90, $g.Length))) } else { $pos = $i } }
    if (([regex]::Matches($third, 'litTikTokPixel\.Text = String\.Empty')).Count -ne 2) { $f.Add('B4 il Literal si azzera all inizio e nel Catch') }
    if (([regex]::Matches($s.mvb, 'litTikTokPixel\.Text = ')).Count -ne 3 -or ([regex]::Matches($s.mvb, 'KeepStoreTikTokPixel\.BuildPixelScript\(')).Count -ne 1) { $f.Add('B5 lo snippet si emette in un solo punto del master') }
    $w = Get-Body $s.con 'Public Shared Sub WriteChoice\(ByVal context As HttpContext, ByVal shownScopes As String, ByVal acceptedScopes As String\)'
    foreach ($g in @('Dim accepted As String = If(acceptedScopes, String.Empty)', 'If accepted.IndexOf(ScopeMeta) < 0 Then ExpireTrackingCookies(context, MetaTrackingCookieNames, now)', 'If accepted.IndexOf(ScopeTikTok) < 0 Then ExpireTrackingCookies(context, TikTokCookieNamesToExpire(context.Request.Cookies.AllKeys), now)')) {
        if (-not $w.Contains($g)) { $f.Add('B6 WriteChoice, due regole di scadenza indipendenti: ' + $g) }
    }
    if ($w -match '(?m)^\s*Return\b' -or $w -match 'ScopeTikTok\) < 0 AndAlso' -or $w -match 'ScopeMeta\) < 0 AndAlso') { $f.Add('B6b WriteChoice senza uscite anticipate ne condizioni incrociate') }
    $ex = Get-Body $s.con 'Private Shared Sub ExpireTrackingCookies\(ByVal context As HttpContext, ByVal names As String\(\), ByVal now As DateTime\)'
    foreach ($g in @('For Each domain As String In TrackingCookieDomains(context.Request.Url.Host)', 'gone.Domain = domain', 'gone.Expires = now.AddYears(-1)', 'hostOnly.Expires = now.AddYears(-1)', 'gone.Path = "/"', 'hostOnly.Path = "/"')) {
        if (-not $ex.Contains($g)) { $f.Add('B7 scadenza sull host e sui domini padre: ' + $g) }
    }
    if (-not $s.cons.Contains('If Not KeepStoreConsent.IsAnyScopeInUse(KeepStoreMetaPixel.IsEnabled(), KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokEnabled:=KeepStoreTikTokPixel.IsEnabled()) Then')) { $f.Add('B8 consent.aspx attivo anche con il solo TikTok') }
    foreach ($g in @('If KeepStoreTikTokPixel.IsEnabled() Then tiktokPixelId = KeepStoreTikTokPixelData.PixelIdForCompany(tenant.CompanyId)', 'tiktokPixelId:=tiktokPixelId)')) { if (-not $s.host.Contains($g)) { $f.Add('B9 finalita dell host con TikTok: ' + $g) } }
    if (-not $s.art.Contains('If Not KeepStoreMetaPixel.IsEnabled() AndAlso Not KeepStoreTikTokPixel.IsEnabled() Then Return')) { $f.Add('B10 deposito del ViewContent con Meta O TikTok acceso') }
    foreach ($g in @('FROM aziende_tiktok_pixel p WHERE (SELECT COUNT(*) FROM aziende a WHERE a.id = p.AziendeId) = 1', 'Dim key As String = CachePrefix & scope', 'AddMinutes(10)', 'AddSeconds(60)', 'KeepStoreTikTokPixel.PickPixelIds(rows)', 'command.CommandTimeout = 5')) {
        if (-not $s.ttd.Contains($g)) { $f.Add('B11 lettura del codice separata e tollerante: ' + $g) }
    }
    if ($s.tenant -match '(?i)tiktok') { $f.Add('B12 il codice TikTok non entra nella query principale delle aziende') }
    if ($s.cat -notmatch 'KeepStoreConsent\.PurposeText\("t"c\)' -or $s.cat -notmatch 'Keys\("_ttp", "ttclid", "ttcsid"\)' -or $s.cat -notmatch '" & ProviderLinksHtml\(activeScopes\) & "') { $f.Add('B13 informativa: riga TikTok con il testo del banner e fornitori dalle finalita') }
    if (($s.tt + $s.ttd + $s.con + $s.cat + $s.host) -match '[^\x00-\x7F]') { $f.Add('B14 sorgenti VB solo ASCII') }
    if (($s.tt + $s.ttd + $s.doc) -match '(?i)webaffare|onsus') { $f.Add('B15 nessun cliente nel codice condiviso') }
    # script del database: 5 blocchi, ognuno con i parametri taikun/ks_taikun e il controllo in testa; ogni scrittura dentro il controllo; nomi solo ASCII semplici
    $blocks = [regex]::Matches([string]$s.doc, '(?s)```sql\n(.*?)```')
    if ($blocks.Count -ne 5) { $f.Add('B16 blocchi SQL attesi 5, trovati ' + $blocks.Count) }
    $gateLine = 'SET @ks_s = IF(' + $guard + ", 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');"
    foreach ($bl in $blocks) {
        $t = $bl.Groups[1].Value
        if ($t -notmatch "(?m)^SET @ks_database_atteso = 'taikun';$" -or $t -notmatch "(?m)^SET @ks_account_atteso = 'ks_taikun';$") { $f.Add('B16 blocco senza i parametri taikun e ks_taikun') }
        if ($t.IndexOf($gateLine, [StringComparison]::Ordinal) -lt 0) { $f.Add('B16 blocco senza il controllo in testa') }
        $code = [regex]::Replace($t, '(?m)^\s*--.*$', '')
        if ($code -match '(?im)^\s*(CREATE|INSERT|UPDATE|DROP|ALTER|DELETE|REPLACE|TRUNCATE|RENAME|USE)\b' -or $code -match '(?i)DEFINER') { $f.Add('B16 scrittura fuori dal controllo, USE o DEFINER') }
        foreach ($ln in ($t -split "`n")) {
            if ($ln -match '(CREATE TABLE|INSERT INTO|DROP TABLE)' -and -not $ln.StartsWith('SET @ks_s = IF(' + $guard + ', ')) { $f.Add('B16 scrittura senza il controllo completo: ' + $ln.Substring(0, [Math]::Min(60, $ln.Length))) }
        }
    }
    if (-not $s.doc.Contains("CREATE TABLE IF NOT EXISTS aziende_tiktok_pixel (AziendeId int NOT NULL COMMENT ''Id_azienda'', PixelId varchar(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL DEFAULT '''' COMMENT ''Codice_pixel_TikTok''")) { $f.Add('B17 tabella: nomi e commenti solo ASCII semplici, codice ascii non nullo') }
    if (-not $s.doc.Contains("REGEXP_LIKE(PixelId, ''^([A-Z0-9]{16,32})?$'', ''c'')") -or -not $s.tt.Contains('New Regex("^[A-Z0-9]{16,32}\z"')) { $f.Add('B18 stesso formato del codice nel database e nel sito') }
    return $f
}
Write-Host '(B) sorgente e script del database'
$sf = @(Get-SourceFailures $src)
foreach ($x in $sf) { Fail $x }
if ($sf.Count -eq 0) { Write-Host '  ok   B sorgente e script' }

# ---------------------------------------------------------------- (C) mutanti (meccanismo del task)
if (-not $SkipMutants -and $fails.Count -eq 0) {
    Write-Host '(C) mutanti'
    $mutants = @(
        @('snippet-senza-consenso', 'mvb', ' AndAlso KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeTikTok) = KeepStoreConsent.ConsentState.Accepted Then tiktokScript', ' Then tiktokScript'),
        @('snippet-col-consenso-di-meta', 'mvb', 'KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeTikTok) = KeepStoreConsent.ConsentState.Accepted Then tiktokScript', 'KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeMeta) = KeepStoreConsent.ConsentState.Accepted Then tiktokScript'),
        @('snippet-su-ogni-pagina', 'mvb', ' AndAlso KeepStoreTikTokPixel.IsPixelPage(path) AndAlso KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeTikTok)', ' AndAlso KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeTikTok)'),
        @('bit-csp-perso', 'mvb', ('            If tiktokScript.Length > 0 Then flags = flags Or KeepStoreContentSecurityPolicy.FlagTikTokPixel' + "`n"), ''),
        @('snippet-mai-assegnato', 'mvb', ('            litTikTokPixel.Text = tiktokScript' + "`n"), ''),
        @('ambiti-fuori-ordine', 'con', 'If(tiktok, ScopeTikTok, String.Empty) & If(widget, ScopeWidget, String.Empty)', 'If(widget, ScopeWidget, String.Empty) & If(tiktok, ScopeTikTok, String.Empty)'),
        @('regex-senza-t', 'con', '(?=[mstw])m?s?t?w?):(-|', '(?=[msw])m?s?w?):(-|'),
        @('scadenza-dentro-meta', 'con', 'If accepted.IndexOf(ScopeTikTok) < 0 Then', 'If accepted.IndexOf(ScopeTikTok) < 0 AndAlso accepted.IndexOf(ScopeMeta) < 0 Then'),
        @('scadenza-tiktok-assente', 'con', 'If accepted.IndexOf(ScopeTikTok) < 0 Then ExpireTrackingCookies', 'If False Then ExpireTrackingCookies'),
        @('cookie-di-codice-vecchio-dimenticato', 'con', 'If name IsNot Nothing AndAlso TikTokSessionCookieRegex.IsMatch(name)', 'If False'),
        @('nomi-cookie-non-filtrati', 'con', 'New Regex("^ttcsid_[A-Za-z0-9]{1,64}\z"', 'New Regex("^ttcsid_"'),
        @('identify-chiamato', 'tt', '        sb.AppendLine("ttq.page();")', ('        sb.AppendLine("ttq.page();")' + "`n" + '        sb.AppendLine("ttq.identify({});")')),
        @('evento-qualunque', 'tt', ' AndAlso extraCalls.StartsWith(ViewContentPrefix, StringComparison.Ordinal) Then sb.AppendLine(extraCalls)', ' Then sb.AppendLine(extraCalls)'),
        @('viewcontent-fuori-scheda', 'tt', 'If Not String.Equals(appRelativeVirtualPath, ProductPage, StringComparison.OrdinalIgnoreCase) Then Return String.Empty', ''),
        @('codice-minuscolo', 'tt', '"^[A-Z0-9]{16,32}\z"', '"^[A-Za-z0-9]{16,32}\z"'),
        @('interruttore-sempre-acceso', 'tt', 'Return text IsNot Nothing AndAlso String.Equals(text.Trim(), "true", StringComparison.OrdinalIgnoreCase)', 'Return True'),
        @('pagina-carrello', 'tt', '{"~/default.aspx", "~/articoli.aspx", ProductPage}', '{"~/default.aspx", "~/articoli.aspx", ProductPage, "~/carrello.aspx"}'),
        @('prezzo-arrotondato-al-pari', 'tt', 'Math.Round(grossPrice, 2, MidpointRounding.AwayFromZero)', 'Math.Round(grossPrice, 2)'),
        @('csp-senza-immagine', 'csp', ' & If((flags And FlagTikTokPixel) <> 0, " " & TikTokHosts, "")', ''),
        @('csp-con-frame-delle-app', 'csp', 'If (flags And FlagTikTokPixel) <> 0 Then scripts.Add(TikTokHosts)', 'If (flags And FlagTikTokPixel) <> 0 Then scripts.Add(TikTokHosts & "; frame-src bytedance: sslocal:")'),
        @('deposito-solo-meta', 'art', 'If Not KeepStoreMetaPixel.IsEnabled() AndAlso Not KeepStoreTikTokPixel.IsEnabled() Then Return', 'If Not KeepStoreMetaPixel.IsEnabled() Then Return'),
        @('lettura-senza-controllo-aziende', 'ttd', ' WHERE (SELECT COUNT(*) FROM aziende a WHERE a.id = p.AziendeId) = 1', ''),
        @('script-senza-controllo-account', 'doc', ('SET @ks_s = IF(' + $guard + ', IF(@ks_conferma = 1'), 'SET @ks_s = IF(1 = 1, IF(@ks_conferma = 1')
    )
    $survived = New-Object Collections.Generic.List[string]
    foreach ($m in $mutants) {
        $name = $m[0]; $file = $m[1]; $find = $m[2]; $repl = $m[3]
        if (-not $src[$file].Contains($find)) { Fail ('mutante ' + $name + ': testo da mutare non trovato'); continue }
        $cur = @{}; foreach ($k in $src.Keys) { $cur[$k] = $src[$k] }
        $cur[$file] = $src[$file].Replace($find, $repl)
        $killed = @(Get-SourceFailures $cur).Count -gt 0
        if (-not $killed -and $unitKeys -contains $file) { $r = Run-Unit $cur; $killed = (-not $r.Compiled) -or $r.Fails -gt 0 }
        if (-not $killed) { $survived.Add($name) }
    }
    if ($survived.Count -gt 0) { Fail ('mutanti sopravvissuti: ' + ($survived -join ', ')) } else { Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count) }
}
Remove-Item -LiteralPath $tmpU -Recurse -Force -ErrorAction SilentlyContinue
if ($SkipLab) { if ($fails.Count -gt 0) { Write-Host ('TIKTOK_PIXEL FAIL (' + $fails.Count + ')'); exit 1 }; Write-Host 'TIKTOK_PIXEL PASS (senza sito LAB)'; exit 0 }
if ($fails.Count -gt 0) { Write-Host ('TIKTOK_PIXEL FAIL (' + $fails.Count + ') prima del LAB'); exit 1 }

# ---------------------------------------------------------------- (D) sito LAB
Write-Host '(D) sito LAB'
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$mig = @{}
foreach ($k in @('preflight', 'forward', 'imposta', 'verify', 'rollback')) {
    $mm = [regex]::Match($src.doc, '(?s)## 20261204_TIKTOK_PIXEL_1A_' + $k + '\.sql\n\n```sql\n(.*?)```')
    if (-not $mm.Success) { throw ('script non trovato nel documento: ' + $k) }
    $mig[$k] = $mm.Groups[1].Value
}
function With-Params([string]$sql, [string]$db, [string]$acc) {
    $s = [regex]::Replace($sql, "(?m)^SET @ks_database_atteso = 'taikun';$", ("SET @ks_database_atteso = '" + $db + "';"))
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", ("SET @ks_account_atteso = '" + $acc + "';"))
}
function Sql-Force([string]$sql) {
    $f = Join-Path $tmp ('f' + [Guid]::NewGuid().ToString('N') + '.sql'); [IO.File]::WriteAllText($f, $sql, $utf8)
    try { return ((@(& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f -Write -Force) | ForEach-Object { [string]$_ }) -join "`n") } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}
function Sql-Out([string]$sql, [switch]$Write) { return ((@(Invoke-Sql $sql -Write:$Write) | ForEach-Object { [string]$_ }) -join "`n") }
function Refused([string]$o) { return ($o -match 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI') }
function Table-Exists { return ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_tiktok_pixel';") -eq '1') }
# richiesta con intestazione Cookie scelta dal test (nessun archivio dei cookie): stato, intestazioni, corpo; con un modulo = POST con Origin del sito
function Get-Raw([string]$path, [string]$cookie, [string]$form = '') {
    $out = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N') + '.html'); $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt')
    $a = @('--noproxy', '*', '-s', '--max-time', '240', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-D', $hdr, '-o', $out, '-w', '%{http_code}|%{remote_ip}')
    if ($cookie -ne '') { $a += @('-H', ('Cookie: ' + $cookie)) }
    if ($form -ne '') { $bf = Join-Path $tmp ('p' + [Guid]::NewGuid().ToString('N') + '.txt'); [IO.File]::WriteAllText($bf, $form, $utf8); $a += @('-H', ('Origin: ' + $base), '--data', ('@' + $bf)) }
    $a += ($base + $path)
    $w = (& curl.exe @a) -join ''
    $parts = $w.Split('|')
    if ($parts.Count -lt 2 -or $parts[1] -ne '127.0.0.1') { throw ('NOT_LOOPBACK ' + $w) }
    return [pscustomobject]@{ Status = [int]$parts[0]; Headers = [IO.File]::ReadAllText($hdr); Body = [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) }
}
function Csp([string]$headers) { $m = [regex]::Match($headers, '(?im)^Content-Security-Policy:\s*([^\r\n]*)'); if ($m.Success) { return $m.Groups[1].Value } else { return '' } }
# Set-Cookie vuoti con scadenza passata per un nome: elenco ordinato dei domini (host = senza Domain)
function Expired([string]$headers, [string]$name) {
    $r = New-Object Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($headers, '(?im)^Set-Cookie:\s*' + [regex]::Escape($name) + '=;([^\r\n]*)')) {
        $attr = $m.Groups[1].Value
        $e = [regex]::Match($attr, '(?i)expires=([^;]+)')
        if (-not $e.Success) { continue }
        $when = [DateTime]::MinValue
        if (-not [DateTime]::TryParse($e.Groups[1].Value.Trim(), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal, [ref]$when) -or $when -gt [DateTime]::UtcNow) { continue }
        $d = [regex]::Match($attr, '(?i)domain=([^;]+)'); $r.Add($(if ($d.Success) { $d.Groups[1].Value.Trim() } else { 'host' }))
    }
    return (@($r | Sort-Object) -join ',')
}
$fakeId = 'KSTESTPIXEL000000001'
# il LAB puo essere indietro rispetto alla stable (il consenso di Meta non c'era): si copia per la prova tutto App_Code e le pagine e gli asset che la prova usa,
# poi si rimette ogni file com'era (o si toglie se non c'era)
$siteFiles = @(@(git -C $root ls-files -- 'App_Code/*.vb') | ForEach-Object { $_.Replace('/', '\') }) + @('App_Code\KeepStoreTikTokPixel.vb', 'App_Code\KeepStoreTikTokPixelData.vb', 'Page.master', 'Page.master.vb', 'consent.aspx', 'consent.aspx.vb', 'articolo.aspx.vb', 'privacy.aspx', 'privacy.aspx.vb', 'Public\assets\keepstore\css\ks-consent.css', 'Public\assets\keepstore\js\ks-consent.js')
$siteFiles = @($siteFiles | Select-Object -Unique)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { Close-LabSite; exit 1 }   # LAB-SITE-WRITERS-1A: lucchetto comune e sito allineato prima di ogni accesso al LAB
# Le chiavi della prova gia nel web.config del sito = prova interrotta (Kill): la fotografia le prenderebbe come originali.
if ([IO.File]::ReadAllText((Join-Path $SitePath 'web.config')).Contains('KeepStore.TikTokPixel.Enabled')) { Write-Host 'TIKTOK_PIXEL FAIL: il web.config del sito LAB ha gia le chiavi della prova (prova interrotta): rimetterlo com''era prima di rilanciare'; Close-LabSite; exit 1 }
$original = @{}
foreach ($f in ($siteFiles + @('web.config'))) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
function Put-Site([string]$rel, [string]$text) { [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text.Replace("`r`n", "`n").Replace("`n", "`r`n"), $utf8) }
$tableCreated = $false
try {
    if (Table-Exists) { throw 'la tabella aziende_tiktok_pixel esiste gia sul LAB: non la tocco' }
    $labDb = Get-Scalar 'SELECT DATABASE() AS ksval;'; $labAcc = Get-Scalar "SELECT SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS ksval;"
    $az = Get-Scalar "SELECT id AS ksval FROM aziende WHERE url1 LIKE '%www.taikun.it%' OR url2 LIKE '%www.taikun.it%' ORDER BY id LIMIT 1;"
    # file del sito e interruttori (solo web.config del LAB: due chiavi in testa ad appSettings; il file originale si rimette alla fine)
    foreach ($f in $siteFiles) { $dst = Join-Path $SitePath $f; $dir = Split-Path -Parent $dst; if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }; [IO.File]::WriteAllBytes($dst, [IO.File]::ReadAllBytes((Join-Path $root $f))) }
    $wc = [IO.File]::ReadAllText((Join-Path $SitePath 'web.config'), $utf8)
    $anchor = "`n  <appSettings>`r`n"
    if (([regex]::Matches($wc, [regex]::Escape($anchor))).Count -ne 1) { throw 'appSettings del LAB non riconosciuto' }
    [IO.File]::WriteAllText((Join-Path $SitePath 'web.config'), $wc.Replace($anchor, $anchor + "    <add key=`"KeepStore.MetaPixel.Enabled`" value=`"true`" />`r`n    <add key=`"KeepStore.TikTokPixel.Enabled`" value=`"true`" />`r`n"), $utf8)
    $wc = $null
    $now = [long][Math]::Floor(([DateTime]::UtcNow - (New-Object DateTime(1970, 1, 1, 0, 0, 0, ([DateTimeKind]::Utc)))).TotalSeconds)
    $cAll = '__Host-KeepStoreConsent=v3:mt:mt:' + $now
    # L0: interruttore acceso ma database senza tabella (non allineato): sito integro, nessun TikTok
    $r = Get-Raw '/' $cAll
    Check ($r.Status -eq 200 -and $r.Body -notmatch 'analytics\.tiktok\.com' -and $r.Body -match "fbq\('init'" -and $r.Body -match '</footer>' -and (Csp $r.Headers) -notmatch 'tiktok') ('L0 senza tabella: pagina 200 con Meta, nessun TikTok (stato ' + $r.Status + ')')
    # script del database: account o database diversi = nessuna scrittura (client che continua dopo l errore)
    $o = Sql-Force $mig['forward']
    Check ((Refused $o) -and -not (Table-Exists)) 'G1 forward del documento cosi com e (taikun, ks_taikun) sul LAB: respinto, nessuna tabella'
    $o = Sql-Force (With-Params $mig['forward'] $labDb 'ks_taikun')
    Check ((Refused $o) -and -not (Table-Exists)) 'G2 account diverso: respinto'
    $o = Sql-Out (With-Params $mig['preflight'] $labDb $labAcc)
    Check ($o -match 'TIKTOK_PIXEL_PREFLIGHT_OK') 'G3 preflight del documento sul LAB: OK'
    $o = Sql-Out (With-Params $mig['forward'] $labDb $labAcc) -Write
    $tableCreated = Table-Exists
    Check ($tableCreated -and $o -match 'TIKTOK_PIXEL_FORWARD_OK') 'G4 forward del documento: tabella creata'
    $o = Sql-Out (With-Params $mig['forward'] $labDb $labAcc) -Write
    Check ($o -match 'TIKTOK_PIXEL_FORWARD_OK') 'G5 forward ripetibile'
    $imp = With-Params $mig['imposta'] $labDb $labAcc
    $o = Sql-Out ($imp.Replace('SET @ks_azienda = NULL;', ('SET @ks_azienda = ' + [int]$az + ';')).Replace('SET @ks_pixel = NULL;', "SET @ks_pixel = 'abc';")) -Write
    Check ($o -match 'KEEPSTORE_STOP_TIKTOK_PIXEL_AZIENDA_O_CODICE_NON_VALIDI' -and (Get-Scalar 'SELECT COUNT(*) AS ksval FROM aziende_tiktok_pixel;') -eq '0') 'G6 codice di formato sbagliato: si ferma, nulla scritto'
    $o = Sql-Out ($imp.Replace('SET @ks_azienda = NULL;', 'SET @ks_azienda = 999999;').Replace('SET @ks_pixel = NULL;', ("SET @ks_pixel = '" + $fakeId + "';"))) -Write
    Check ($o -match 'KEEPSTORE_STOP_TIKTOK_PIXEL_AZIENDA_O_CODICE_NON_VALIDI') 'G7 azienda inesistente: si ferma'
    $o = Sql-Force ((With-Params $mig['imposta'] $labDb 'ks_taikun').Replace('SET @ks_azienda = NULL;', ('SET @ks_azienda = ' + [int]$az + ';')).Replace('SET @ks_pixel = NULL;', ("SET @ks_pixel = '" + $fakeId + "';")))
    Check ((Refused $o) -and (Get-Scalar 'SELECT COUNT(*) AS ksval FROM aziende_tiktok_pixel;') -eq '0') 'G8 imposta con account diverso: respinto, nulla scritto'
    $o = Sql-Out ($imp.Replace('SET @ks_azienda = NULL;', ('SET @ks_azienda = ' + [int]$az + ';')).Replace('SET @ks_pixel = NULL;', ("SET @ks_pixel = '" + $fakeId + "';"))) -Write
    Check ($o -match 'TIKTOK_PIXEL_IMPOSTA_OK') 'G9 imposta: codice scritto per l azienda del LAB'
    $o = Sql-Force "INSERT INTO aziende_tiktok_pixel (AziendeId, PixelId) VALUES (2, 'bad code');"
    Check ($o -match '(?i)check constraint|3819' -and (Get-Scalar 'SELECT COUNT(*) AS ksval FROM aziende_tiktok_pixel WHERE AziendeId = 2;') -eq '0') 'G10 il database rifiuta un codice di formato sbagliato anche fuori dallo script'
    $o = Sql-Out (With-Params $mig['verify'] $labDb $labAcc)
    Check ($o -match 'TIKTOK_PIXEL_VERIFY_OK' -and $o -match '(?m)^1\s+1\s+1\s+1\s*$') 'G11 verify: tabella, colonna, chiave e controllo'
    Write-Host '  ... attesa della cache dei codici (60 secondi dopo la lettura fallita)'
    Start-Sleep -Seconds 65
    # L1 nessuna scelta: niente snippet, banner con t
    $r = Get-Raw '/' ''
    $s1 = [regex]::Match($r.Body, 'name="s" value="([a-z]*)"').Groups[1].Value
    Check ($r.Status -eq 200 -and $s1 -eq 'mt' -and $r.Body -notmatch 'analytics\.tiktok\.com' -and $r.Body -notmatch "fbq\('init'" -and $r.Body -match 'id="ks-consent-a-t"' -and (Csp $r.Headers) -notmatch 'tiktok') ('L1 senza scelta: nessuno snippet, banner con Meta e TikTok (s=' + $s1 + ')')
    $r = Get-Raw '/' ('__Host-KeepStoreConsent=v3:m:m:' + $now)
    Check ($r.Status -eq 200 -and $r.Body -notmatch 'analytics\.tiktok\.com' -and $r.Body -match '<section id="ks-consent" class="ks-consent" role="region" aria-labelledby="ks-consent-title">') 'L2 scelta registrata prima di TikTok: niente TikTok e il banner torna visibile'
    # L3 consenso a entrambi: snippet TikTok, CSP con i tre host
    $r = Get-Raw '/' $cAll
    $csp = Csp $r.Headers
    Check ($r.Status -eq 200 -and ([regex]::Matches($r.Body, [regex]::Escape("ttq.load('" + $fakeId + "');"))).Count -eq 1 -and $r.Body -match 'ttq\.page\(\);' -and $r.Body -notmatch "ttq\.track\('ViewContent'" -and $csp -match 'script-src [^;]*https://analytics\.tiktok\.com https://analytics-ipv6\.tiktokw\.us https://ads\.tiktok\.com' -and $csp -match 'img-src [^;]*https://ads\.tiktok\.com' -and $csp -match 'connect\.facebook\.net') 'L3 HOME con consenso: snippet TikTok e Meta, CSP con gli host di entrambi'
    $cat = Get-Raw '/articoli.aspx' $cAll
    $artId = [regex]::Match($cat.Body, 'href="/articolo\.aspx\?id=(\d+)"').Groups[1].Value
    Check ($cat.Status -eq 200 -and $cat.Body -match 'ttq\.page\(\);' -and $artId -ne '') ('L4 catalogo con consenso: snippet; articolo scelto ' + $artId)
    $r = Get-Raw ('/articolo.aspx?id=' + $artId) $cAll
    $vcT = [regex]::Match($r.Body, "ttq\.track\('ViewContent',\{contents:\[\{content_id:'(\d+)',quantity:1,price:([0-9.]+)\}\],content_type:'product',value:([0-9.]+),currency:'EUR'\}\);")
    $vcM = [regex]::Match($r.Body, "fbq\('track','ViewContent',\{content_ids:\['(\d+)'\],content_type:'product',value:([0-9.]+),currency:'EUR'\}\);")
    Check ($r.Status -eq 200 -and $vcT.Success -and $vcM.Success -and $vcT.Groups[1].Value -eq $artId -and $vcT.Groups[2].Value -eq $vcM.Groups[2].Value -and $vcT.Groups[3].Value -eq $vcM.Groups[2].Value) ('L5 scheda: ViewContent di TikTok con lo stesso articolo e prezzo pubblico di Meta (' + $(if ($vcT.Success) { $vcT.Groups[2].Value } else { 'assente' }) + ')')
    $r = Get-Raw '/carrello.aspx' $cAll
    Check ($r.Body -notmatch 'analytics\.tiktok\.com' -and (Csp $r.Headers) -notmatch 'tiktok') ('L6 carrello: nessun pixel (stato ' + $r.Status + ')')
    $r = Get-Raw '/' ('__Host-KeepStoreConsent=v3:mt:m:' + $now)
    Check ($r.Status -eq 200 -and $r.Body -notmatch 'analytics\.tiktok\.com' -and $r.Body -match "fbq\('init'" -and (Csp $r.Headers) -notmatch 'tiktok') 'L7 Meta accettato e TikTok rifiutato: Meta si, TikTok no'
    $r = Get-Raw '/' ('__Host-KeepStoreConsent=v3:mt:t:' + $now)
    Check ($r.Status -eq 200 -and $r.Body -match 'analytics\.tiktok\.com' -and $r.Body -notmatch "fbq\('init'" -and (Csp $r.Headers) -notmatch 'connect\.facebook\.net') 'L8 TikTok accettato e Meta rifiutato: TikTok si, Meta no'
    $post = Get-Raw '/' $cAll 'x=1'
    Check ($post.Body -notmatch 'analytics\.tiktok\.com') ('L9 POST sulla HOME: nessuno snippet (stato ' + $post.Status + ')')
    # revoca: Meta accettato, TikTok rifiutato = scadono SOLO i cookie di TikTok (anche quello di un codice vecchio), sull host e sui domini padre
    $jarCookies = $cAll + '; _ttp=a1; ttcsid=b1; ttcsid_' + $fakeId + '=c1; ttcsid_OLDPIXEL00000000000=d1; ttclid=e1; _fbp=f1; _fbc=g1'
    $r = Get-Raw '/consent.aspx' $jarCookies 'c=p&s=mt&a=m&r=%2F'
    $want = 'host,taikun.it,www.taikun.it'
    $ttOk = ((Expired $r.Headers '_ttp') -eq $want) -and ((Expired $r.Headers 'ttcsid') -eq $want) -and ((Expired $r.Headers 'ttclid') -eq $want) -and ((Expired $r.Headers ('ttcsid_' + $fakeId)) -eq $want) -and ((Expired $r.Headers 'ttcsid_OLDPIXEL00000000000') -eq $want)
    Check ($r.Status -eq 303 -and $ttOk -and (Expired $r.Headers '_fbp') -eq '' -and (Expired $r.Headers '_fbc') -eq '' -and $r.Headers -match '(?im)^Set-Cookie:\s*__Host-KeepStoreConsent=v3:mt:m:') ('L10 Meta si, TikTok no: scadono _ttp, ttcsid, ttclid e ttcsid_* (anche di un codice vecchio) su host e domini padre, non quelli di Meta (_ttp: ' + (Expired $r.Headers '_ttp') + ')')
    $r = Get-Raw '/consent.aspx' $jarCookies 'c=p&s=mt&a=t&r=%2F'
    Check ($r.Status -eq 303 -and (Expired $r.Headers '_fbp') -eq $want -and (Expired $r.Headers '_ttp') -eq '' -and (Expired $r.Headers ('ttcsid_' + $fakeId)) -eq '') 'L11 TikTok si, Meta no: scadono solo i cookie di Meta'
    $r = Get-Raw '/consent.aspx' $jarCookies 'c=0&s=mt&r=%2F'
    Check ($r.Status -eq 303 -and (Expired $r.Headers '_fbp') -eq $want -and (Expired $r.Headers '_ttp') -eq $want) 'L12 Solo tecnici: scadono i cookie di entrambi'
    $r = Get-Raw '/consent.aspx' $jarCookies 'c=1&s=mt&r=%2F'
    Check ($r.Status -eq 303 -and (Expired $r.Headers '_fbp') -eq '' -and (Expired $r.Headers '_ttp') -eq '' -and $r.Headers -match '(?im)^Set-Cookie:\s*__Host-KeepStoreConsent=v3:mt:mt:') 'L13 Accetta tutti: nessuna scadenza'
    $r = Get-Raw '/consent.aspx' ($cAll + '; ttcsid_bad.x=1; ttcsid_' + ('A' * 70) + '=2') 'c=0&s=mt&r=%2F'
    Check ($r.Status -eq 303 -and $r.Headers -notmatch '(?i)ttcsid_bad' -and $r.Headers -notmatch ('ttcsid_' + ('A' * 70))) 'L14 nomi di cookie strani ricevuti non tornano in un intestazione'
    $r = Get-Raw '/privacy.aspx' ''
    Check ($r.Status -eq 200 -and $r.Body -match 'TikTok: _ttp, ttcsid, ttcsid_\*, ttclid' -and $r.Body -match '>TikTok</a>' -and $r.Body -match '>Meta</a>' -and $r.Body -notmatch '>Google</a>') 'L15 informativa: riga e fornitore TikTok, fornitori solo delle finalita attive'
    $r = Get-Raw '/consent.aspx?r=%2F' ''
    Check ($r.Status -eq 200 -and $r.Body -match 'id="ks-consent-a-t"' -and $r.Body -match 'id="ks-consent-a-m"') 'L16 Gestisci cookie: casella TikTok'
    # browser: rete di TikTok e Meta bloccata; banner a 320 px; Accetta tutti; coda window.ttq sulla scheda; nessuna violazione della CSP ne errore
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 320 -Height 700
    try {
        $null = Invoke-KsCdp $b 'Page.bringToFront' @{}
        $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = 320; height = 700; deviceScaleFactor = 2; mobile = $true }
        $null = Invoke-KsCdp $b 'Network.enable' @{}
        $null = Invoke-KsCdp $b 'Network.setBlockedURLs' @{ urls = @('*tiktok*', '*tiktokw*', '*facebook*', '*fbcdn*') }
        $null = Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = "window.__v=[];window.__e=[];document.addEventListener('securitypolicyviolation',function(e){window.__v.push(e.violatedDirective+' '+e.blockedURI)});window.addEventListener('error',function(e){window.__e.push(String(e.message))});" }
        Open-KsUrl $b ($base + '/') | Out-Null; Start-Sleep -Seconds 2
        $ban = [string](Invoke-KsJs $b "(function(){var s=document.getElementById('ks-consent');if(!s)return 'none';var r=s.getBoundingClientRect();return JSON.stringify({h:Math.round(r.height),vh:window.innerHeight,sw:document.documentElement.scrollWidth,w:window.innerWidth,t:!!document.getElementById('ks-consent-a-t'),ttq:typeof window.ttq})})()")
        $bj = $ban | ConvertFrom-Json
        Check ($bj.t -and $bj.w -eq 320 -and $bj.h -le [Math]::Ceiling($bj.vh * 0.4) + 1 -and $bj.sw -le $bj.w -and $bj.ttq -eq 'undefined') ('W1 banner a 320 px con due finalita: entro il 40% dell altezza, senza scorrimento orizzontale, nessun ttq prima della scelta (' + $ban + ')')
        $null = Invoke-KsJs $b "document.querySelector('#ks-consent button[name=c][value=""1""]').click();1"
        Start-Sleep -Seconds 2; Wait-KsLoad $b; Start-Sleep -Seconds 1
        Open-KsUrl $b ($base + '/articolo.aspx?id=' + $artId) | Out-Null; Start-Sleep -Seconds 3
        $q = [string](Invoke-KsJs $b ("(function(){var t=window.ttq;if(!t)return JSON.stringify({q:[],ids:[],u:'',v:window.__v,e:window.__e,fb:typeof window.fbq});var q=[];for(var i=0;i<t.length;i++){q.push(t[i])}return JSON.stringify({q:q,ids:Object.keys(t._i||{}),u:(t._i&&t._i['" + $fakeId + "'])?t._i['" + $fakeId + "']._u:'',v:window.__v,e:window.__e,fb:typeof window.fbq})})()"))
        $qj = $q | ConvertFrom-Json
        $names = @($qj.q | ForEach-Object { [string]$_[0] })
        $vcq = @($qj.q | Where-Object { [string]$_[0] -eq 'track' -and [string]$_[1] -eq 'ViewContent' })
        $okVc = $vcq.Count -eq 1 -and [string]$vcq[0][2].contents[0].content_id -eq $artId -and [string]$vcq[0][2].currency -eq 'EUR' -and [double]$vcq[0][2].value -gt 0
        Check ((@($qj.ids) -join ',') -eq $fakeId -and $qj.u -eq 'https://analytics.tiktok.com/i18n/pixel/events.js' -and ($names -join ',') -eq 'page,track' -and $okVc -and $qj.fb -eq 'function') ('W2 scheda dopo Accetta tutti: coda ttq = load del codice, page, ViewContent dell articolo; nessun identify (' + ($names -join ',') + ')')
        Check (@($qj.v).Count -eq 0 -and @($qj.e).Count -eq 0) ('W3 nessuna violazione della CSP ne errore JavaScript (' + ((@($qj.v) + @($qj.e)) -join ' | ') + ')')
    } finally { Stop-KsBrowser $b }
    # mutante eseguito sul sito: snippet senza consenso
    if (-not $SkipMutants) {
        Put-Site 'Page.master.vb' ((Read-Repo 'Page.master.vb').Replace(' AndAlso KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeTikTok) = KeepStoreConsent.ConsentState.Accepted Then tiktokScript', ' Then tiktokScript'))
        $r = Get-Raw '/' ''
        Check ($r.Body -match 'analytics\.tiktok\.com') 'ML1 mutazione "snippet senza consenso" sul sito: il caso L1 la scopre'
        Put-Site 'Page.master.vb' (Read-Repo 'Page.master.vb')
    }
    # rollback del documento
    $o = Sql-Force ("SET @KeepStoreConfirmDropTikTokPixel = 1;`n" + (With-Params $mig['rollback'] $labDb 'ks_taikun'))
    Check ((Refused $o) -and (Table-Exists)) 'G12 rollback confermato ma account diverso: respinto, tabella presente'
    $o = Sql-Out (With-Params $mig['rollback'] $labDb $labAcc) -Write
    Check ($o -match 'KEEPSTORE_STOP_TIKTOK_PIXEL_NOT_CONFIRMED' -and (Table-Exists)) 'G13 rollback senza conferma: si ferma'
    $o = Sql-Out ("SET @KeepStoreConfirmDropTikTokPixel = 1;`n" + (With-Params $mig['rollback'] $labDb $labAcc)) -Write
    $tableCreated = Table-Exists
    Check (-not $tableCreated -and $o -match 'TIKTOK_PIXEL_ROLLBACK_OK') 'G14 rollback del documento: tabella tolta'
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    if ($tableCreated) { try { $null = Invoke-Sql 'DROP TABLE IF EXISTS aziende_tiktok_pixel;' -Write } catch { $e2e.Add('rollback') } }
    foreach ($f in $original.Keys) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    try { Check (-not (Table-Exists)) 'C99 LAB senza la tabella, file del sito e web.config rimessi' } catch { $e2e.Add('C99') }
    Close-LabSite
}
if ($e2e.Count -gt 0) { Write-Host ('TIKTOK_PIXEL FAIL (' + $e2e.Count + ')'); exit 1 }
Write-Host 'TIKTOK_PIXEL PASS'
exit 0
