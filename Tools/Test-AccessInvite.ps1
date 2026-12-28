[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants)

# UTENTI-INVITO-ACCESSO-1A. Invito al cliente a scegliere la password, chiesto dal gestionale e spedito dal sito.
# (A) sorgente: gestore /invito-accesso.ashx, revoca del solo codice nel recupero, testi della pagina.
# (B) LAB: servizi reali con invio finto (Tools/AccessInviteLabHarness.vb), clienti sintetici cancellati alla fine.
# (C) mutazioni del servizio eseguite sul LAB: un mutante e "ucciso" solo se compila e fa fallire un controllo.
# Il gestore e la pagina veri sul sito LAB: Tools/Test-AccessInviteSite.ps1.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), [Text.Encoding]::UTF8) }
$service = Read-Repo 'App_Code\KeepStoreAccessInvite.vb'
$reset = Read-Repo 'App_Code\PasswordResetTokenService.vb'
$bad = New-Object Collections.Generic.List[string]

# ---------------------------------------------------------------- (A)
$handler = Read-Repo 'App_Code\KeepStoreAccessInviteHandler.vb'
$codeOnly = ($handler -split "`r?`n" | Where-Object { $_ -notmatch "^\s*'" }) -join "`n"
if ((Read-Repo 'invito-accesso.ashx') -notmatch 'Class="KeepStoreAccessInviteHandler"') { $bad.Add('A01 gestore non collegato') }
if ($codeOnly -match 'IRequiresSessionState|IReadOnlySessionState|\.Session\b') { $bad.Add('A02 il gestore usa la sessione') }
if ($codeOnly -notmatch 'KeepStoreAccessInvite\.Send\(conn, tenant\.CompanyId, ticket, recipientHash, tenant\.CanonicalBaseUrl, brand, New TenantEmailDeliveryService\(\)\)') { $bad.Add('A03 azienda o indirizzo non presi dall''host riconosciuto') }
if ($codeOnly -notmatch 'KeepStoreEmailUniqueness\.WithoutPooling\(') { $bad.Add('A04 connessione dal pool') }
if ($codeOnly -notmatch '"POST"' -or $codeOnly -notmatch 'StatusCode = 405') { $bad.Add('A05 metodo non limitato') }
if ($codeOnly -match 'ex\.Message|ex\.ToString|, ex,') { $bad.Add('A06 testo dell''errore nel registro') }
if ($reset -notmatch '(?s)Catch ex As Exception\s+Try\s+''[^\r\n]*\s+RevokeToken\(conn, tokenHash\)\s+Catch') { $bad.Add('A07 il recupero fallito annulla anche i codici degli altri') }
if (([regex]::Matches($reset, 't\.ExpiresAt >= NOW\(\) AND " & EnabledAccountCondition')).Count -ne 2) { $bad.Add('A08 stato dell''accesso non controllato in tutt''e due le letture') }
if ($bad.Count -gt 0) { Write-Host ('ACCESS_INVITE FAIL ' + ($bad -join '; ')); exit 1 }
Write-Host 'ACCESS_INVITE sorgenti OK'
if ($SkipLab) { Write-Host 'ACCESS_INVITE PASS (senza LAB)'; exit 0 }

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Lock-LabSiteTests)) { Write-Host 'LAB_BUSY: un altro test o una sincronizzazione sta usando il LAB; riprova quando ha finito'; exit 1 }

# ---------------------------------------------------------------- (B)
$labMutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLocalLabSql')
function Invoke-Lab([string]$serviceText, [string]$resetText) {
    $credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
    $vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
    $bin = Join-Path $root 'Bin'
    if (-not (Test-Path -LiteralPath $credFile)) { return 'LAB_UNAVAILABLE credenziale assente' }
    $work = Join-Path $env:TEMP ('ks-accessinvite-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $held = $false
    try {
        foreach ($dep in Get-ChildItem -LiteralPath $bin -Filter '*.dll') { Copy-Item -LiteralPath $dep.FullName -Destination $work -Force }
        $redirect = { param($n, $k, $v) '<dependentAssembly><assemblyIdentity name="' + $n + '" publicKeyToken="' + $k + '" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-' + $v + '" newVersion="' + $v + '"/></dependentAssembly>' }
        $cfg = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
            (& $redirect 'System.Threading.Tasks.Extensions' 'cc7b13ffcd2ddd51' '4.2.4.0') + (& $redirect 'System.Buffers' 'cc7b13ffcd2ddd51' '4.0.5.0') + (& $redirect 'System.Memory' 'cc7b13ffcd2ddd51' '4.0.5.0') +
            (& $redirect 'System.Runtime.CompilerServices.Unsafe' 'b03f5f7f11d50a3a' '6.0.3.0') + (& $redirect 'System.Numerics.Vectors' 'b03f5f7f11d50a3a' '4.1.6.0') + '</assemblyBinding></runtime></configuration>'
        $exe = Join-Path $work 'AccessInviteLabHarness.exe'
        [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
        $svcFile = Join-Path $work 'KeepStoreAccessInvite.vb'; [IO.File]::WriteAllText($svcFile, $serviceText, [Text.Encoding]::UTF8)
        $rstFile = Join-Path $work 'PasswordResetTokenService.vb'; [IO.File]::WriteAllText($rstFile, $resetText, [Text.Encoding]::UTF8)
        $refs = @('System.dll', 'System.Core.dll', 'System.Data.dll', 'System.Web.dll', 'System.Configuration.dll', 'System.Security.dll', 'System.Xml.dll') +
                @('MySql.Data.dll', 'MailKit.dll', 'MimeKit.dll', 'BouncyCastle.Cryptography.dll', 'System.Formats.Asn1.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll' | ForEach-Object { Join-Path $bin $_ })
        $src = @('TenantEmailTransportContracts.vb', 'TenantEmailTransportProfileResolver.vb', 'EmailCredentialStore.vb', 'KeepStoreDpapiSecretDeposit.vb', 'MailKitEmailTransport.vb', 'TenantEmailDeliveryService.vb',
                 'KeepStoreTestIsolation.vb', 'KeepStoreEmailTemplate.vb', 'PasswordResetTokenIssuance.vb', 'KeepStoreTemporaryPassword.vb' | ForEach-Object { Join-Path $root ('App_Code\' + $_) }) + @($svcFile, $rstFile, (Join-Path $root 'Tools\AccessInviteLabHarness.vb'))
        $build = & $vbc /nologo /target:exe /optionstrict- '/imports:Microsoft.VisualBasic' ('/out:' + $exe) ('/reference:' + ($refs -join ',')) $src 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { return ('COMPILE_ERROR ' + ((@($build) | Where-Object { $_ -match 'error' } | Select-Object -First 4) -join ' | ')) }
        try { $held = $labMutex.WaitOne(600000) } catch [System.Threading.AbandonedMutexException] { $held = $true }
        if (-not $held) { return 'LAB_UNAVAILABLE occupato' }
        $cred = Import-Clixml -LiteralPath $credFile
        $plain = $cred.GetNetworkCredential().Password
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = $exe; $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
        $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
        $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
        $proc = [Diagnostics.Process]::Start($info)
        $outTask = $proc.StandardOutput.ReadToEndAsync(); $errTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(240000)) { try { $proc.Kill() } catch { }; return 'HARNESS_ERROR tempo scaduto' }
        $stdout = $outTask.Result
        if ($plain) { $stdout = $stdout.Replace($plain, '<hidden>') }
        $plain = $null; $cred = $null
        return $stdout
    } finally {
        if ($held) { try { $labMutex.ReleaseMutex() } catch { } }
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
$run = Invoke-Lab $service $reset
$run -split "`r?`n" | Where-Object { $_ -match '^(FAIL|HARNESS_ERROR|COMPILE_ERROR|LAB_UNAVAILABLE|ACCESS_INVITE_LAB)' } | ForEach-Object { Write-Host ('  ' + $_) }
if ($run -notmatch '(?m)^ACCESS_INVITE_LAB total=\d+ FAIL=0\s*$') { Write-Host 'ACCESS_INVITE FAIL (LAB)'; exit 1 }

# ---------------------------------------------------------------- (C)
if (-not $SkipMutants) {
    $mutants = @(
        @{ Id = 'M01_TICKET_REUSABLE'; Old = 'AND CreatedBy = @origin AND UsedAt IS NULL AND ExpiresAt'; New = 'AND CreatedBy = @origin AND ExpiresAt' },
        @{ Id = 'M02_ANY_ORIGIN'; Old = 'AND CreatedBy = @origin AND UsedAt'; New = 'AND @origin = @origin AND UsedAt' },
        @{ Id = 'M03_TICKET_NEVER_EXPIRES'; Old = 'AND UsedAt IS NULL AND ExpiresAt >= NOW()"'; New = 'AND UsedAt IS NULL"' },
        @{ Id = 'M04_ANY_COMPANY'; Old = 'account.CompanyId <> companyId Then Return Finish(ResultInvalid, "company")'; New = 'False Then Return Finish(ResultInvalid, "company")' },
        @{ Id = 'M05_RECIPIENT_IGNORED'; Old = 'If Not String.Equals(RecipientHash(account.Email), confirmedRecipientHash, StringComparison.Ordinal) Then'; New = 'If False Then' },
        @{ Id = 'M06_SHARED_NAME_IGNORED'; Old = 'If ToInt(cmd.ExecuteScalar()) <> 1 Then Return ResultSharedName'; New = '' },
        @{ Id = 'M07_COUNT_ON_VIEW'; Old = 'FROM login l INNER JOIN utenti u ON u.Id = l.UtentiId WHERE u.AziendeId = @companyId AND UPPER(l.UserName)'; New = 'FROM vlogin l WHERE l.AziendeId = @companyId AND UPPER(l.UserName)' },
        @{ Id = 'M08_REVOKE_EVERYTHING'; Old = 'SET RevokedAt = NOW() WHERE TokenHash = @hash AND UsedAt IS NULL AND RevokedAt IS NULL"'; New = 'SET RevokedAt = NOW() WHERE LENGTH(@hash) > 0 AND CreatedBy <> ''gestionale_richiesta'' AND LoginId IN (SELECT x.LoginId FROM (SELECT LoginId FROM login_password_reset_tokens WHERE TokenHash = @hash) x) AND UsedAt IS NULL AND RevokedAt IS NULL"' },
        @{ Id = 'M09_NO_REVOKE_ON_FAILURE'; Old = "                RevokeOnly(conn, tokenHash)`r`n                Return Finish(ResultMailFailed, deliveryCode)"; New = "                Return Finish(ResultMailFailed, deliveryCode)" },
        @{ Id = 'M10_SENT_BEFORE_DELIVERY'; Old = 'Value = OriginIssued' + "`r`n" + '            cmd.Parameters.Add("@days"'; New = 'Value = OriginSent' + "`r`n" + '            cmd.Parameters.Add("@days"' },
        @{ Id = 'M11_THIRTY_MINUTES'; Old = 'DATE_ADD(CreatedAt, INTERVAL @days DAY)'; New = 'DATE_ADD(CreatedAt, INTERVAL @days*10 MINUTE)' },
        @{ Id = 'M12_DISABLED_ACCEPTED'; Old = 'AndAlso ToInt(reader("UtenteAbilitato")) = 1'; New = '' },
        @{ Id = 'M14_APPROVAL_ANY_COMPANY'; Old = 'AND u.AziendeId = @companyId AND t.RevokedAt'; New = 'AND @companyId = @companyId AND t.RevokedAt' },
        @{ Id = 'M15_APPROVAL_LIVE_CODE'; Old = 'AND t.RevokedAt IS NOT NULL AND t.UsedAt'; New = 'AND t.UsedAt' },
        @{ Id = 'M16_APPROVAL_NOT_APPROVED'; Old = 'If Not account.CanOrder Then Return Finish(ResultNotApproved, "approval-refused")'; New = '' },
        @{ Id = 'M13_PAGE_IGNORES_STATE'; File = 'reset'; Old = '"l.Abilitato=1 AND (SELECT u.Abilitato FROM utenti u WHERE u.Id=l.UtentiId)=1"'; New = '"1=1"' }
    )
    $survived = New-Object Collections.Generic.List[string]
    foreach ($mu in $mutants) {
        $isReset = $mu.ContainsKey('File')
        $text = if ($isReset) { $reset } else { $service }
        if (([regex]::Matches($text, [regex]::Escape($mu.Old))).Count -ne 1) { $survived.Add($mu.Id + ' (ancora non unica)'); continue }
        $mutated = $text.Replace($mu.Old, $mu.New)
        $out = if ($isReset) { Invoke-Lab $service $mutated } else { Invoke-Lab $mutated $reset }
        $hits = @([regex]::Matches($out, '(?m)^FAIL (\S+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        if ($out -match '(?m)^ACCESS_INVITE_LAB total=\d+ FAIL=[1-9]' -and $hits.Count -gt 0 -and $hits -notcontains 'Z1') { Write-Host ('  ucciso ' + $mu.Id + ' da ' + ($hits -join ',')) }
        else { $survived.Add($mu.Id + ' ' + (($out -split "`n")[-2..-1] -join ' ')) }
    }
    if ($survived.Count -gt 0) { Write-Host ('ACCESS_INVITE FAIL mutanti: ' + ($survived -join '; ')); exit 1 }
    Write-Host ('ACCESS_INVITE mutanti uccisi sul LAB: ' + $mutants.Count)
}
Write-Host 'ACCESS_INVITE PASS'
exit 0
