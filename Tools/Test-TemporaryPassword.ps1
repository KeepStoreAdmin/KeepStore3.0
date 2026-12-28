[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants)

# SITE-TEMPORARY-PASSWORD-1A. Password provvisoria creata dal gestionale e usata una volta sola sul sito.
# (A) sorgente: pagina di accesso, pagina della nuova password, verifica chiesta dal gestionale.
# (B) LAB: servizi reali (Tools/TemporaryPasswordLabHarness.vb), clienti sintetici cancellati alla fine.
# (C) mutazioni dei servizi eseguite sul LAB. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), [Text.Encoding]::UTF8) }
$service = Read-Repo 'App_Code\KeepStoreTemporaryPassword.vb'
$reset = Read-Repo 'App_Code\PasswordResetTokenService.vb'
$bad = New-Object Collections.Generic.List[string]

# ---------------------------------------------------------------- (A)
$login = Read-Repo 'login.aspx.vb'
$page = Read-Repo 'resetpassword.aspx.vb'
$handler = Read-Repo 'App_Code\KeepStoreAccessInviteHandler.vb'
if ($login -notmatch '(?s)Sub btnLogin_Click.{0,200}?EnsureLoginPostOrigin\(\) Then Return\s+''[^\r\n]*\s+If HttpContext\.Current\.Items\(TemporaryPasswordItemKey\) IsNot Nothing Then Return') { $bad.Add('A01 seconda chiamata del gestore non fermata') }
if ($login -notmatch '(?s)If dbPass\.ToLower\(\) <> pass\.ToLower\(\) Then\s+''[^\r\n]*\s+If limitDecision = AttemptLimitDecision\.Allowed Then.{0,160}?dr\.Close\(\)\s+If TryUseTemporaryPassword\(connString, aziendaId, temporaryLoginId, pass\) Then\s+limitPasswordOk = True\s+Return False') { $bad.Add('A02 codice provato fuori dal limite dei tentativi, oppure sessione collegata') }
$iTitle = $login.IndexOf('If temporaryTitle.Length > 0 Then'); $iOk = $login.IndexOf('If ok AndAlso CurrentLoginIdSafe() > 0 Then')
if ($iTitle -lt 0 -or $iTitle -gt $iOk) { $bad.Add('A03 rinvio alla nuova password dopo il collegamento') }
if (([regex]::Matches($page, 'CurrentCompanyId\(\)\)')).Count -ne 2 -or $page -notmatch 'PositiveInteger\(Session\("AziendaID"\)\)') { $bad.Add('A04 azienda non controllata in GET e POST') }
if (([regex]::Matches($reset, 'KeepStoreTemporaryPassword\.PageCondition')).Count -ne 2) { $bad.Add('A05 esclusione per origine non in tutt''e due le letture') }
if ($handler -notmatch '"verifica=provvisoria"' -or $handler -notmatch 'If Not KeepStoreAuthAttemptLimitWeb\.IsEnabled\(\) Then Return ResultTemporaryOff') { $bad.Add('A06 verifica per il gestionale') }
if (($login + $service) -match 'KeepStoreLog\.Error\([^\r\n]*(typed|title|hash|ex\.Message)') { $bad.Add('A07 codice o testo dell''errore nel registro') }
if ($bad.Count -gt 0) { Write-Host ('TEMPORARY_PASSWORD FAIL ' + ($bad -join '; ')); exit 1 }
Write-Host 'TEMPORARY_PASSWORD sorgenti OK'
if ($SkipLab) { Write-Host 'TEMPORARY_PASSWORD PASS (senza LAB)'; exit 0 }

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Lock-LabSiteTests)) { Write-Host 'LAB_BUSY: un altro test o una sincronizzazione sta usando il LAB; riprova quando ha finito'; exit 1 }

# ---------------------------------------------------------------- (B)
$labMutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLocalLabSql')
function Invoke-Lab([string]$serviceText, [string]$resetText) {
    $credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
    $vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
    $bin = Join-Path $root 'Bin'
    if (-not (Test-Path -LiteralPath $credFile)) { return 'LAB_UNAVAILABLE credenziale assente' }
    $work = Join-Path $env:TEMP ('ks-temppassword-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $held = $false
    try {
        foreach ($dep in Get-ChildItem -LiteralPath $bin -Filter '*.dll') { Copy-Item -LiteralPath $dep.FullName -Destination $work -Force }
        $redirect = { param($n, $k, $v) '<dependentAssembly><assemblyIdentity name="' + $n + '" publicKeyToken="' + $k + '" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-' + $v + '" newVersion="' + $v + '"/></dependentAssembly>' }
        $cfg = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
            (& $redirect 'System.Threading.Tasks.Extensions' 'cc7b13ffcd2ddd51' '4.2.4.0') + (& $redirect 'System.Buffers' 'cc7b13ffcd2ddd51' '4.0.5.0') + (& $redirect 'System.Memory' 'cc7b13ffcd2ddd51' '4.0.5.0') +
            (& $redirect 'System.Runtime.CompilerServices.Unsafe' 'b03f5f7f11d50a3a' '6.0.3.0') + (& $redirect 'System.Numerics.Vectors' 'b03f5f7f11d50a3a' '4.1.6.0') + '</assemblyBinding></runtime></configuration>'
        $exe = Join-Path $work 'TemporaryPasswordLabHarness.exe'
        [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
        $svcFile = Join-Path $work 'KeepStoreTemporaryPassword.vb'; [IO.File]::WriteAllText($svcFile, $serviceText, [Text.Encoding]::UTF8)
        $rstFile = Join-Path $work 'PasswordResetTokenService.vb'; [IO.File]::WriteAllText($rstFile, $resetText, [Text.Encoding]::UTF8)
        $refs = @('System.dll', 'System.Core.dll', 'System.Data.dll', 'System.Web.dll', 'System.Configuration.dll', 'System.Security.dll', 'System.Xml.dll') +
                @('MySql.Data.dll', 'MailKit.dll', 'MimeKit.dll', 'BouncyCastle.Cryptography.dll', 'System.Formats.Asn1.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll' | ForEach-Object { Join-Path $bin $_ })
        $src = @('TenantEmailTransportContracts.vb', 'TenantEmailTransportProfileResolver.vb', 'EmailCredentialStore.vb', 'KeepStoreDpapiSecretDeposit.vb', 'MailKitEmailTransport.vb', 'TenantEmailDeliveryService.vb',
                 'KeepStoreTestIsolation.vb', 'KeepStoreEmailTemplate.vb', 'PasswordResetTokenIssuance.vb', 'KeepStoreAccessInvite.vb' | ForEach-Object { Join-Path $root ('App_Code\' + $_) }) + @($svcFile, $rstFile, (Join-Path $root 'Tools\TemporaryPasswordLabHarness.vb'))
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
$run -split "`r?`n" | Where-Object { $_ -match '^(FAIL|HARNESS_ERROR|COMPILE_ERROR|LAB_UNAVAILABLE|TEMPORARY_PASSWORD_LAB)' } | ForEach-Object { Write-Host ('  ' + $_) }
if ($run -notmatch '(?m)^TEMPORARY_PASSWORD_LAB total=\d+ FAIL=0\s*$') { Write-Host 'TEMPORARY_PASSWORD FAIL (LAB)'; exit 1 }

# ---------------------------------------------------------------- (C)
if (-not $SkipMutants) {
    $mutants = @(
        @{ Id = 'M01_ORIGIN_OPENS_PAGE'; Old = '"COALESCE(t.CreatedBy,'''')<>''" & OriginCode & "'' AND (COALESCE'; New = '"(COALESCE' },
        @{ Id = 'M02_ROW_NOT_CHECKED'; Old = 'If cmd.ExecuteNonQuery() <> 1 Then' + "`r`n" + '                        tx.Rollback()'; New = 'If cmd.ExecuteNonQuery() > 9 Then' + "`r`n" + '                        tx.Rollback()' },
        @{ Id = 'M03_ANY_COMPANY'; Old = 'AND u.Abilitato=1 AND u.AziendeId=@companyId'; New = 'AND u.Abilitato=1 AND @companyId=@companyId' },
        @{ Id = 'M04_TITLE_ANY_SITE'; Old = 'WHERE c.Id=l.UtentiId)=@companyId)'; New = 'WHERE c.Id=l.UtentiId)>0 OR @companyId=0)' },
        @{ Id = 'M05_OTHERS_STAY_VALID'; Old = 'SET RevokedAt=NOW() WHERE LoginId=@loginId AND UsedAt IS NULL'; New = 'SET RevokedAt=NOW() WHERE LoginId=-@loginId AND UsedAt IS NULL' },
        @{ Id = 'M06_CODE_AS_PASSWORD'; File = 'reset'; Old = 'If KeepStoreTemporaryPassword.IsOwnCode(conn, tx, loginId, newPassword) Then'; New = 'If False Then' }
    )
    $survived = New-Object Collections.Generic.List[string]
    foreach ($mu in $mutants) {
        $isReset = $mu.ContainsKey('File')
        $text = if ($isReset) { $reset } else { $service }
        if (([regex]::Matches($text, [regex]::Escape($mu.Old))).Count -ne 1) { $survived.Add($mu.Id + ' (ancora non unica)'); continue }
        $mutated = $text.Replace($mu.Old, $mu.New)
        $out = if ($isReset) { Invoke-Lab $service $mutated } else { Invoke-Lab $mutated $reset }
        $hits = @([regex]::Matches($out, '(?m)^FAIL (\S+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        if ($out -match '(?m)^TEMPORARY_PASSWORD_LAB total=\d+ FAIL=[1-9]' -and $hits.Count -gt 0 -and $hits -notcontains 'Z1') { Write-Host ('  ucciso ' + $mu.Id + ' da ' + ($hits -join ',')) }
        else { $survived.Add($mu.Id + ' ' + (($out -split "`n")[-2..-1] -join ' ')) }
    }
    if ($survived.Count -gt 0) { Write-Host ('TEMPORARY_PASSWORD FAIL mutanti: ' + ($survived -join '; ')); exit 1 }
    Write-Host ('TEMPORARY_PASSWORD mutanti uccisi sul LAB: ' + $mutants.Count)
}
Write-Host 'TEMPORARY_PASSWORD PASS'
exit 0
