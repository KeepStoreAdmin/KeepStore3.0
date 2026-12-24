[CmdletBinding()]
param([switch]$SkipMutants, [switch]$SkipLab, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# NEWSLETTER-DOUBLE-OPTIN-1A. Conferma dell'indirizzo via e-mail prima del consenso alla newsletter.
# (A) sorgente e mutazioni: servizio App_Code/NewsletterConfirmationService.vb, pagina newsletter-conferma.aspx(.vb), liste delle pagine con un segreto nell'indirizzo,
#     registrazione (azienda dell'host = azienda della registrazione).
# (B) percorso completo sul LAB: oggetti newsletter gia presenti (usati e lasciati identici) oppure, se mancano, script dal documento tolti alla fine
#     (NEWSLETTER-LAB-TESTS-1A, Tools/KeepStoreLabNewsletterState.ps1); il servizio REALE emette con un invio finto in memoria
#     (Tools/NewsletterConfirmationLabHarness.vb), il link vero letto dal corpo dell'e-mail si apre (GET: nessuna scrittura) e si conferma (POST)
#     sul sito LAB (https, 127.0.0.1, porta 18843). Alla fine LAB e file del sito tornano come erano. Indirizzi sintetici. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), $utf8) }
$files = @{
    svc = Read-Repo 'App_Code\NewsletterConfirmationService.vb'
    page = Read-Repo 'newsletter-conferma.aspx'
    code = Read-Repo 'newsletter-conferma.aspx.vb'
    reg = Read-Repo 'registrazione.aspx.vb'
    consent = Read-Repo 'App_Code\KeepStoreConsent.vb'
    csp = Read-Repo 'App_Code\KeepStoreContentSecurityPolicy.vb'
    host = Read-Repo 'App_Code\StorefrontCanonicalHostPolicy.vb'
    ret = Read-Repo 'App_Code\StorefrontReturnUrlPolicy.vb'
}

function Test-Source([hashtable]$f, [switch]$Quiet) {
    $fail = New-Object Collections.Generic.List[string]
    $s = [string]$f.svc; $c = [string]$f.code; $p = [string]$f.page; $r = [string]$f.reg
    $req = [regex]::Match($s, '(?s)Public Shared Function RequestConfirmation\(.*?End Function').Value
    $con = [regex]::Match($s, '(?s)Private Shared Function ConfirmInTransaction\(.*?End Function').Value
    $cwrap = [regex]::Match($s, '(?s)Public Shared Function Confirm\(.*?End Function').Value
    # S01 emissione: impronta nel database, transazione con COMMIT solo per un Id positivo, annullamento della sola richiesta se l'invio fallisce
    if ($req -notmatch '"\?parCodiceHash", tokenHash\)' -or $req -match '"\?parCodiceHash", token\)') { $fail.Add('S01 nel database non va l''impronta') }
    if ($req -notmatch 'If requestId > 0 Then tx\.Commit\(\) Else tx\.Rollback\(\)') { $fail.Add('S01 commit della richiesta non condizionato') }
    if ($req -notmatch '(?s)result\.Status <> EmailTransportOperationStatus\.Succeeded Then\s+CancelRequest\(conn, companyId, tokenHash\)') { $fail.Add('S01 invio fallito senza annullamento della richiesta') }
    if ($s -notmatch '(?s)Private Shared Sub CancelRequest\(.*?"NewsletterConfermaAnnulla".*?"\?parCodiceHash", tokenHash\)') { $fail.Add('S01 annullamento non per codice') }
    # S02 conferma: transazione, COMMIT solo con esito positivo
    if ($con -notmatch 'conn\.BeginTransaction\(\)' -or $con -notmatch '(?s)If outcome > 0 Then\s+tx\.Commit\(\)' -or $con -notmatch '(?s)Else\s+tx\.Rollback\(\)') { $fail.Add('S02 conferma senza transazione condizionata') }
    if ($cwrap -notmatch 'Return ConfirmInTransaction\(conn, companyId, tokenHash\)' -or $cwrap -notmatch '(?s)Finally.*?innodb_lock_wait_timeout = " & previousWait') { $fail.Add('S02 attesa del blocco non rimessa com''era') }
    # S03 registro senza indirizzi, codici o eccezioni
    if ($s -match 'KeepStoreLog\.[A-Za-z]+\([^\r\n]*(email|token|tokenHash|ex\.Message|ex\.ToString)') { $fail.Add('S03 dati nel registro') }
    # S04 pagina: GET non conferma; POST con l'azienda dell'host; redirect senza il codice
    $load = [regex]::Match($c, '(?s)Protected Sub Page_Load\(.*?End Sub').Value
    $click = [regex]::Match($c, '(?s)Protected Sub btnConfirm_Click\(.*?End Sub').Value
    if ($load -match 'Confirm\(' -or $load -eq '') { $fail.Add('S04 conferma al GET') }
    if ($click -notmatch 'NewsletterConfirmationService\.Confirm\([^\r\n]*, tenant\.CompanyId, token\)') { $fail.Add('S04 conferma non con l''azienda dell''host') }
    foreach ($m in [regex]::Matches($c, 'Response\.Redirect\(([^\r\n]*)\)')) { if ($m.Groups[1].Value -match 'token|\?c=|&c=') { $fail.Add('S04 redirect con il codice') } }
    if ($c -notmatch 'Inherits System\.Web\.UI\.Page') { $fail.Add('S04 classe della pagina') }
    if ($p -notmatch 'ID="btnConfirm"' -or $p -notmatch '<h1 ') { $fail.Add('S04 pulsante o titolo principale') }
    # S05 liste delle pagine con un segreto nell'indirizzo
    if ($f.consent -notmatch '"~/newsletter-conferma\.aspx"') { $fail.Add('S05 banner dei cookie non escluso') }
    if ($f.csp -notmatch '"~/newsletter-conferma\.aspx"') { $fail.Add('S05 referrer non limitato') }
    if ($f.host -notmatch '"newsletter-conferma\.aspx"') { $fail.Add('S05 pagina indicizzabile e in cache') }
    if ($f.ret -notmatch '"newsletter-conferma\.aspx"') { $fail.Add('S05 pagina usabile come ritorno') }
    # S06 registrazione: richiesta di conferma (non piu consenso diretto), solo per l'azienda dell'host
    $rq = [regex]::Match($r, '(?s)Private Sub RequestNewsletterConfirmation\(.*?End Sub').Value
    if ($rq -notmatch 'tenant\.CompanyId <> companyId' -or $rq -notmatch 'NewsletterConfirmationService\.RequestConfirmation\(conn, companyId, email, [^\r\n]*tenant\.CanonicalBaseUrl, brand, New TenantEmailDeliveryService\(\)\)') { $fail.Add('S06 registrazione: richiesta non legata all''azienda dell''host') }
    if ($r -match '"NewsletterImposta"') { $fail.Add('S06 la registrazione scrive ancora il consenso diretto') }
    if (-not $Quiet) { foreach ($x in $fail) { Write-Host ('  FAIL ' + $x) } }
    return ($fail.Count -eq 0)
}
$sourceFailed = $false
Write-Host '(A) sorgente'
if (-not (Test-Source $files)) { $sourceFailed = $true } else { Write-Host '  ok   sorgente' }
if (-not $SkipMutants -and -not $sourceFailed) {
    $mutants = @(
        @{ Id = 'M01_PLAIN_TOKEN_IN_DB'; File = 'svc'; Old = '"?parCodiceHash", tokenHash)'; New = '"?parCodiceHash", token)' },
        @{ Id = 'M02_COMMIT_ALWAYS'; File = 'svc'; Old = 'If outcome > 0 Then'; New = 'If outcome > -99 Then' },
        @{ Id = 'M03_NO_CANCEL'; File = 'svc'; Old = '            CancelRequest(conn, companyId, tokenHash)'; New = '            ' },
        @{ Id = 'M04_LOG_EMAIL'; File = 'svc'; Old = 'Log(ResultSent, "ok")'; New = 'KeepStoreLog.Info("x", email)' },
        @{ Id = 'M05_CONFIRM_ON_GET'; File = 'code'; Old = '            ShowOnly(pnlConfirm)'; New = '            NewsletterConfirmationService.Confirm("", 1, CurrentToken())' },
        @{ Id = 'M06_ANY_COMPANY'; File = 'code'; Old = ', tenant.CompanyId, token)'; New = ', 1, token)' },
        @{ Id = 'M07_REDIRECT_TOKEN'; File = 'code'; Old = '"~/newsletter-conferma.aspx?esito=ok"'; New = '"~/newsletter-conferma.aspx?esito=ok&c=" & token' },
        @{ Id = 'M08_NO_CONSENT_EXCLUSION'; File = 'consent'; Old = ', "~/newsletter-conferma.aspx"'; New = '' },
        @{ Id = 'M09_NO_TENANT_CHECK'; File = 'reg'; Old = 'tenant.CompanyId <> companyId'; New = 'False' },
        @{ Id = 'M10_REQUEST_COMMIT_ALWAYS'; File = 'svc'; Old = 'If requestId > 0 Then tx.Commit() Else tx.Rollback()'; New = 'tx.Commit()' },
        @{ Id = 'M11_INDEXABLE'; File = 'host'; Old = ', "newsletter-conferma.aspx"'; New = '' },
        @{ Id = 'M12_WAIT_NOT_RESTORED'; File = 'svc'; Old = 'innodb_lock_wait_timeout = " & previousWait'; New = 'innodb_lock_wait_timeout = " & LockWaitSeconds' }
    )
    $survived = New-Object Collections.Generic.List[string]
    foreach ($mu in $mutants) {
        $text = [string]$files[$mu.File]
        $i = $text.IndexOf($mu.Old, [StringComparison]::Ordinal)
        if ($i -lt 0) { $survived.Add($mu.Id + ' (non trovata)'); continue }
        $copy = $files.Clone(); $copy[$mu.File] = $text.Substring(0, $i) + $mu.New + $text.Substring($i + $mu.Old.Length)
        if (Test-Source $copy -Quiet) { $survived.Add($mu.Id) }
    }
    if ($survived.Count -gt 0) { Write-Host ('NEWSLETTER_CONFIRMATION FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
}
if ($SkipLab) { if ($sourceFailed) { exit 1 }; Write-Host 'NEWSLETTER_CONFIRMATION PASS (senza LAB)'; exit 0 }
if ($sourceFailed) { Write-Host 'NEWSLETTER_CONFIRMATION FAIL (sorgente)'; exit 1 }

# ---------------------------------------------------------------- (B) LAB
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
function Get-Scripts([string]$file, [string]$prefix, [string[]]$names) {
    $doc = Read-Repo $file; $h = @{}
    foreach ($k in $names) {
        $m = [regex]::Match($doc, '(?s)## ' + [regex]::Escape($prefix + $k) + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
        if (-not $m.Success) { throw ('script non trovato: ' + $k) }
        $h[$k] = ($m.Groups[1].Value -replace '\r\n', "`n")
    }
    return $h
}
$baseScripts = Get-Scripts 'docs\NEWSLETTER_DB_SCRIPTS.md' '20261129_NEWSLETTER_TABLE_1A_' @('forward', 'rollback')
$opt = Get-Scripts 'docs\NEWSLETTER_OPTIN_DB_SCRIPTS.md' '20261130_NEWSLETTER_OPTIN_1A_' @('forward', 'rollback')
function Sql-Out([string]$sql, [switch]$Write) { return ((@(Invoke-Sql $sql -Write:$Write) | ForEach-Object { [string]$_ }) -join "`n") }
function Sql-Failed([string]$o) { return ($o -match '(?m)^stderr:' -or $o -match 'ERROR \d+' -or $o -notmatch 'client exit=0') }
$siteFiles = @('newsletter-conferma.aspx', 'newsletter-conferma.aspx.vb', 'App_Code\NewsletterConfirmationService.vb', 'App_Code\KeepStoreEmailTemplate.vb', 'App_Code\TenantEmailTransportContracts.vb',
    'App_Code\KeepStoreConsent.vb', 'App_Code\KeepStoreContentSecurityPolicy.vb', 'App_Code\StorefrontCanonicalHostPolicy.vb', 'App_Code\StorefrontReturnUrlPolicy.vb')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { Close-LabSite; exit 1 }   # LAB-SITE-WRITERS-1A: lucchetto comune e sito allineato prima di ogni accesso al LAB
$original = @{}
foreach ($f in $siteFiles) { $pp = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $pp) { [IO.File]::ReadAllBytes($pp) } else { $null } }
. (Join-Path $PSScriptRoot 'KeepStoreLabNewsletterState.ps1')
$nl = $null
$labMutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLocalLabSql')

function Invoke-Harness([int]$companyId, [string]$tag) {
    $credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
    $vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
    $bin = Join-Path $root 'Bin'
    $work = Join-Path $env:TEMP ('ks-nlconfirm-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    try {
        $deps = @('MySql.Data.dll', 'Google.Protobuf.dll', 'MailKit.dll', 'MimeKit.dll', 'BouncyCastle.Cryptography.dll', 'System.Formats.Asn1.dll', 'System.Buffers.dll', 'System.Memory.dll',
                  'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll', 'K4os.Compression.LZ4.dll', 'K4os.Compression.LZ4.Streams.dll', 'K4os.Hash.xxHash.dll', 'ZstdSharp.dll', 'System.IO.Pipelines.dll')
        foreach ($dep in $deps) { if (Test-Path -LiteralPath (Join-Path $bin $dep)) { Copy-Item -LiteralPath (Join-Path $bin $dep) -Destination $work -Force } }
        $cfg = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
            '<dependentAssembly><assemblyIdentity name="System.Threading.Tasks.Extensions" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.2.4.0" newVersion="4.2.4.0"/></dependentAssembly>' +
            '<dependentAssembly><assemblyIdentity name="System.Buffers" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
            '<dependentAssembly><assemblyIdentity name="System.Memory" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
            '<dependentAssembly><assemblyIdentity name="System.Runtime.CompilerServices.Unsafe" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-6.0.3.0" newVersion="6.0.3.0"/></dependentAssembly>' +
            '<dependentAssembly><assemblyIdentity name="System.Numerics.Vectors" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.1.6.0" newVersion="4.1.6.0"/></dependentAssembly>' +
            '</assemblyBinding></runtime></configuration>'
        $exe = Join-Path $work 'NewsletterConfirmationLabHarness.exe'
        [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
        $refs = @('System.dll', 'System.Core.dll', 'System.Data.dll', 'System.Web.dll', 'System.Configuration.dll', 'System.Security.dll', 'System.Xml.dll') +
                @('MySql.Data.dll', 'MailKit.dll', 'MimeKit.dll', 'BouncyCastle.Cryptography.dll', 'System.Formats.Asn1.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll' | ForEach-Object { Join-Path $bin $_ })
        $src = @('TenantEmailTransportContracts.vb', 'TenantEmailTransportProfileResolver.vb', 'EmailCredentialStore.vb', 'KeepStoreDpapiSecretDeposit.vb', 'MailKitEmailTransport.vb', 'TenantEmailDeliveryService.vb',
                 'KeepStoreTestIsolation.vb', 'KeepStoreEmailTemplate.vb', 'NewsletterConfirmationService.vb') | ForEach-Object { Join-Path $root ('App_Code\' + $_) }
        $build = & $vbc /nologo /target:exe /optionstrict- ('/out:' + $exe) ('/reference:' + ($refs -join ',')) $src (Join-Path $root 'Tools\NewsletterConfirmationLabHarness.vb') 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { return ('COMPILE_ERROR ' + ((@($build) | Where-Object { $_ -match 'error' } | Select-Object -First 4) -join ' | ')) }
        $held = $false
        try { $held = $labMutex.WaitOne(600000) } catch [System.Threading.AbandonedMutexException] { $held = $true }
        if (-not $held) { return 'LAB_BUSY' }
        try {
            $cred = Import-Clixml -LiteralPath $credFile
            $plain = $cred.GetNetworkCredential().Password
            $info = New-Object Diagnostics.ProcessStartInfo
            $info.FileName = $exe; $info.Arguments = ($companyId.ToString() + ' "' + $base + '" ' + $tag)
            $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
            $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
            $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
            $proc = [Diagnostics.Process]::Start($info)
            $stdout = $proc.StandardOutput.ReadToEnd(); $null = $proc.StandardError.ReadToEnd(); $proc.WaitForExit()
            if ($plain) { $stdout = $stdout.Replace($plain, '<hidden>') }
            $plain = $null; $cred = $null
            return $stdout
        } finally { $labMutex.ReleaseMutex() }
    } finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
function Get-Hdr([string]$headers, [string]$name) { $m = [regex]::Match($headers, '(?im)^' + [regex]::Escape($name) + ':\s*(.+?)\s*$'); if ($m.Success) { return $m.Groups[1].Value } else { return '' } }

try {
    $nl = Enter-NewsletterLab 'ks.optin.web%@example.test'
    Check ($nl.Mode -ne '') ('C00 oggetti newsletter del LAB tutti presenti o tutti assenti (' + $nl.Objects + ' ' + $nl.Mode + ')')
    if ($nl.Mode -eq '') { throw 'precondizione' }
    if ($nl.Mode -eq 'assenti') {
        $nl.Applied = $true
        $o = Sql-Out $baseScripts['forward'] -Write
        $o2 = Sql-Out $opt['forward'] -Write
        $okScripts = (-not (Sql-Failed $o) -and -not (Sql-Failed $o2) -and (Get-NlObjects) -eq '2/6/5')
        Check $okScripts 'C01 script newsletter e conferme applicati al LAB (dal documento)'
        if (-not $okScripts) { throw 'script non applicati' }
    }
    $companyId = Get-Scalar "SELECT MIN(Id) AS ksval FROM aziende WHERE url1 LIKE '%www.taikun.it%' OR url2 LIKE '%www.taikun.it%' HAVING COUNT(*) = 1;"
    Check ($companyId -match '^\d+$') 'C02 azienda dell''host del sito LAB'
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), [IO.File]::ReadAllBytes((Join-Path $root $f))) }

    $tag = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $h = Invoke-Harness ([int]$companyId) $tag
    foreach ($line in @($h -split "`r?`n" | Where-Object { $_ -match '^(OK|FAIL|HARNESS_ERROR|COMPILE_ERROR|LAB_BUSY)' })) { Write-Host ('  ' + $line) }
    $tok = [regex]::Match($h, '(?m)^TOKEN_A=([A-Za-z0-9_-]{43})\r?$').Groups[1].Value
    $mailA = [regex]::Match($h, '(?m)^EMAIL_A=(\S+)\r?$').Groups[1].Value
    Check ($h -match 'NEWSLETTER_CONFIRMATION_LAB total=\d+ FAIL=0' -and $tok -ne '') 'H00 harness: emissione reale, invio finto, link letto dall''e-mail'
    $hash = Get-Scalar ("SELECT SHA2('" + $tok + "', 256) AS ksval;")
    function RowA { return (Get-Scalar ("SELECT CONCAT(IF(DataUso IS NULL, '-', 'U'), IF(DataAnnullo IS NULL, '-', 'A')) AS ksval FROM newsletter_conferme WHERE CodiceHash = '" + $hash + "';")) }
    function StateA { return (Get-Scalar ("SELECT COALESCE((SELECT CONCAT_WS('/', Iscritto, IscrittoDiretto, DisiscrittoEsplicito, ConsensoVerificato) FROM newsletter_iscritti WHERE AziendeId = " + $companyId + " AND Email = '" + $mailA + "'), 'nessuna') AS ksval;")) }

    # P1 GET del link: pulsante, nessuna scrittura, pagina privata e non indicizzabile, referrer solo origine
    $jar = Join-Path $tmp 'nl.txt'
    $g = Invoke-Http ('/newsletter-conferma.aspx?c=' + $tok) $jar
    Check ($g.Status -eq 200 -and $g.Body -match 'btnConfirm' -and (RowA) -eq '--' -and (StateA) -eq 'nessuna') 'P1 GET del link: pulsante e nessuna conferma'
    # Referrer-Policy: la scrive App_Code/KeepStoreSecurity.vb, che sulla copia LAB e piu vecchia del candidato (non usa ReferrerPolicyFor): qui si prova
    # no-store e noindex; la lista del referrer e provata dal controllo del sorgente S05.
    Check ((Get-Hdr $g.Headers 'Cache-Control') -match '(?i)no-store' -and (Get-Hdr $g.Headers 'X-Robots-Tag') -match '(?i)noindex') ('P1 no-store e noindex (' + (Get-Hdr $g.Headers 'Cache-Control') + ' | ' + (Get-Hdr $g.Headers 'X-Robots-Tag') + ')')
    Check ($g.Body -notmatch 'id="ks-consent"') 'P1 nessun banner dei cookie sulla pagina del link'
    # P2 POST del pulsante: conferma, redirect senza il codice
    $btn = Get-FieldName $g.Body 'btnConfirm'
    $f = New-FormFile $g.Body @{ $btn = "Conferma l'iscrizione" }
    $pr = Invoke-Http ('/newsletter-conferma.aspx?c=' + $tok) $jar $f ('/newsletter-conferma.aspx?c=' + $tok)
    Check ($pr.Status -eq 302 -and $pr.Location -match 'esito=ok' -and $pr.Location -notmatch '[?&]c=' -and $pr.Location.IndexOf($tok) -lt 0) ('P2 POST: redirect di conferma senza il codice (' + $pr.Status + ')')
    Check ((RowA) -eq 'U-' -and (StateA) -eq '1/1/0/1') 'P2 iscritto con consenso, codice usato'
    $d = Invoke-Http '/newsletter-conferma.aspx?esito=ok' $jar
    Check ($d.Status -eq 200 -and $d.Body -match 'Iscrizione confermata') 'P3 pagina di esito'
    # P4 stesso link di nuovo (doppio clic): gia confermata
    $g2 = Invoke-Http ('/newsletter-conferma.aspx?c=' + $tok) $jar
    $f2 = New-FormFile $g2.Body @{ (Get-FieldName $g2.Body 'btnConfirm') = "Conferma l'iscrizione" }
    $pr2 = Invoke-Http ('/newsletter-conferma.aspx?c=' + $tok) $jar $f2 ('/newsletter-conferma.aspx?c=' + $tok)
    Check ($pr2.Status -eq 302 -and $pr2.Location -match 'esito=gia') 'P4 secondo invio dello stesso link: gia confermata'
    # P5 link non valido e codice ripetuto nell'indirizzo
    $bad = Invoke-Http '/newsletter-conferma.aspx?c=nonvalido' $jar
    $dup = Invoke-Http ('/newsletter-conferma.aspx?c=' + $tok + '&c=' + $tok) $jar
    Check ($bad.Status -eq 200 -and $bad.Body -match 'non e valido' -and $bad.Body -notmatch 'btnConfirm' -and $dup.Body -match 'non e valido') 'P5 link non valido o codice ripetuto: messaggio generico, nessun pulsante'
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    foreach ($f in $siteFiles) { try { $pp = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($pp, $original[$f]) } elseif (Test-Path -LiteralPath $pp) { Remove-Item -LiteralPath $pp -Force } } catch { Write-Host ('  FAIL file del sito non rimesso: ' + $f); $e2e.Add('file') } }
    try {
        if ($null -ne $nl -and $nl.Before -ne '') {
            # con gli oggetti messi dal test l'impronta e diversa comunque: la prova vale solo con gli oggetti presenti
            if ($nl.Mode -eq 'presenti') { try { Check ((Compare-NlPrint $nl.Before (Get-NlPrint)) -match 'dati') 'C98 l''impronta vede le righe sintetiche del test' } catch { $e2e.Add('C98') } }
            $diff = Exit-NewsletterLab $nl @(("SET @KeepStoreConfirmDropNewsletterOptin = 1;`n" + $opt['rollback']), ("SET @KeepStoreConfirmDropNewsletter = 1;`n" + $baseScripts['rollback']))
            Check ($diff -eq '') ('C99 oggetti e dati newsletter del LAB identici a prima, file del sito rimessi (diversi: ' + $diff + ')')
        }
    } catch { Write-Host ('  FAIL C99 ' + $_.Exception.Message); $e2e.Add('C99') }
    Close-LabSite
}
if ($e2e.Count -gt 0) { Write-Host ('NEWSLETTER_CONFIRMATION FAIL: ' + $e2e.Count + ' controlli sul LAB'); exit 1 }
Write-Host 'NEWSLETTER_CONFIRMATION PASS'
