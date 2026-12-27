[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants)

# SITE-EMAIL-PANEL-1A. La casella del negozio scritta dal gestionale: /posta-negozio.ashx, password cifrata nel database, stato delle e-mail.
# (A) sorgenti; (B) LAB: script veri del documento, poi servizi reali con posta finta (Tools/ShopMailboxLabHarness.vb), prima senza e poi con le colonne nuove;
# (C) mutazioni eseguite sul LAB: un mutante e "ucciso" solo se compila e fa fallire un controllo. Le colonne si tolgono alla fine solo se all'inizio non c'erano.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), [Text.Encoding]::UTF8) }
$bad = New-Object Collections.Generic.List[string]

# ---------------------------------------------------------------- (A)
$handler = ((Read-Repo 'App_Code\KeepStoreShopMailboxHandler.vb') -split "`r?`n" | Where-Object { $_ -notmatch "^\s*'" }) -join "`n"
$service = ((Read-Repo 'App_Code\KeepStoreShopMailbox.vb') -split "`r?`n" | Where-Object { $_ -notmatch "^\s*'" }) -join "`n"
if ((Read-Repo 'posta-negozio.ashx') -notmatch 'Class="KeepStoreShopMailboxHandler"') { $bad.Add('A01 gestore non collegato') }
if ($handler -match 'IRequiresSessionState|IReadOnlySessionState|\.Session\b|Request\.Form|Request\.Params') { $bad.Add('A02 sessione o Request.Form') }
if ($handler -notmatch '(?s)NativeSmtpAllowed\(\).*KeepStoreShopMailbox\.Execute\(.*tenant\.CompanyId') { $bad.Add('A03 sito di prova o azienda dall''host') }
if ($handler -notmatch '"POST"' -or $handler -notmatch 'StatusCode = 405' -or $handler -notmatch 'QueryString\.Count <> 0 OrElse Not IsHttps') { $bad.Add('A04 metodo, HTTPS o parametri') }
if (($handler + $service) -match 'ex\.Message|ex\.ToString|KeepStoreLog\.Error') { $bad.Add('A05 testo dell''errore nel registro') }
if ($bad.Count -gt 0) { Write-Host ('SHOP_MAILBOX FAIL ' + ($bad -join '; ')); exit 1 }
Write-Host 'SHOP_MAILBOX sorgenti OK'
if ($SkipLab) { Write-Host 'SHOP_MAILBOX PASS (senza LAB)'; exit 0 }

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Lock-LabSiteTests)) { Write-Host 'LAB_BUSY: un altro test o una sincronizzazione sta usando il LAB; riprova quando ha finito'; exit 1 }
$credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
if (-not (Test-Path -LiteralPath $credFile)) { Write-Host 'LAB_UNAVAILABLE credenziale assente'; exit 1 }
$labUser = (Import-Clixml -LiteralPath $credFile).UserName
$labMutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLocalLabSql')
$doc = Read-Repo 'docs\POSTA_NEGOZIO_DB_SCRIPTS.md'

# Gli script del documento, cosi come li esegue il PO: per il LAB cambiano solo i parametri dichiarati in testa.
function Invoke-DocScript([string]$name, [switch]$AsWritten, [switch]$Confirm) {
    $m = [regex]::Match($doc, '(?s)## 20261227_POSTA_NEGOZIO_1A_' + $name + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if (-not $m.Success) { throw ('SCRIPT_MISSING ' + $name) }
    $sql = $m.Groups[1].Value
    if (-not $AsWritten) { $sql = $sql.Replace("@ks_database_atteso = 'taikun'", "@ks_database_atteso = 'keepstore_regorder_lab_20261025'").Replace("@ks_account_atteso = 'ks_taikun'", "@ks_account_atteso = '" + $labUser + "'") }
    if ($Confirm) { $sql = $sql.Replace("@ks_conferma = 'NO'", "@ks_conferma = 'SI'") }
    $file = [IO.Path]::GetTempFileName()
    try { [IO.File]::WriteAllText($file, $sql, $utf8); return ((& (Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1') -SqlFile $file -Write -Force:$AsWritten 2>&1 | Out-String)) }
    finally { Remove-Item -LiteralPath $file -Force }
}
function Assert-Script([string]$out, [string]$expected) { if ($out -notmatch $expected) { throw ('SCRIPT_RESULT ' + $expected + ' :: ' + $out.Trim()) }; Write-Host ('  OK ' + $expected) }

function Invoke-Harness([hashtable]$Changed = @{}, [string]$Mode = '') {
    $bin = Join-Path $root 'Bin'
    $work = Join-Path $env:TEMP ('ks-shopmailbox-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $held = $false
    try {
        foreach ($dep in Get-ChildItem -LiteralPath $bin -Filter '*.dll') { Copy-Item -LiteralPath $dep.FullName -Destination $work -Force }
        $redirect = { param($n, $k, $v) '<dependentAssembly><assemblyIdentity name="' + $n + '" publicKeyToken="' + $k + '" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-' + $v + '" newVersion="' + $v + '"/></dependentAssembly>' }
        $cfg = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
            (& $redirect 'System.Threading.Tasks.Extensions' 'cc7b13ffcd2ddd51' '4.2.4.0') + (& $redirect 'System.Buffers' 'cc7b13ffcd2ddd51' '4.0.5.0') + (& $redirect 'System.Memory' 'cc7b13ffcd2ddd51' '4.0.5.0') +
            (& $redirect 'System.Runtime.CompilerServices.Unsafe' 'b03f5f7f11d50a3a' '6.0.3.0') + (& $redirect 'System.Numerics.Vectors' 'b03f5f7f11d50a3a' '4.1.6.0') + '</assemblyBinding></runtime></configuration>'
        $exe = Join-Path $work 'ShopMailboxLabHarness.exe'
        [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
        $refs = @('System.dll', 'System.Core.dll', 'System.Data.dll', 'System.Web.dll', 'System.Configuration.dll', 'System.Security.dll', 'System.Xml.dll') +
                @('MySql.Data.dll', 'MailKit.dll', 'MimeKit.dll', 'BouncyCastle.Cryptography.dll', 'System.Formats.Asn1.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll' | ForEach-Object { Join-Path $bin $_ })
        $src = foreach ($name in @('TenantEmailTransportContracts.vb', 'TenantEmailTransportProfileResolver.vb', 'EmailCredentialStore.vb', 'KeepStoreDpapiSecretDeposit.vb', 'MailKitEmailTransport.vb', 'TenantEmailDeliveryService.vb', 'KeepStoreTestIsolation.vb', 'KeepStoreShopMailbox.vb')) {
            if ($Changed.ContainsKey($name)) { $f = Join-Path $work $name; [IO.File]::WriteAllText($f, $Changed[$name], [Text.Encoding]::UTF8); $f } else { Join-Path $root ('App_Code\' + $name) }
        }
        $build = & (Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe') /nologo /target:exe /optionstrict- '/imports:Microsoft.VisualBasic' ('/out:' + $exe) ('/reference:' + ($refs -join ',')) $src (Join-Path $root 'Tools\ShopMailboxLabHarness.vb') 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { return ('COMPILE_ERROR ' + ((@($build) | Where-Object { $_ -match 'error' } | Select-Object -First 6) -join ' | ')) }
        try { $held = $labMutex.WaitOne(600000) } catch [System.Threading.AbandonedMutexException] { $held = $true }
        if (-not $held) { return 'LAB_UNAVAILABLE occupato' }
        $cred = Import-Clixml -LiteralPath $credFile
        $plain = $cred.GetNetworkCredential().Password
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = $exe; $info.Arguments = $Mode; $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
        $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
        $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
        $proc = [Diagnostics.Process]::Start($info)
        $outTask = $proc.StandardOutput.ReadToEndAsync(); $errTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(240000)) { try { $proc.Kill() } catch { }; return 'HARNESS_ERROR tempo scaduto' }
        $stdout = $outTask.Result
        if ($plain) { $stdout = $stdout.Replace($plain, '<hidden>') }
        return $stdout
    } finally {
        $plain = $null; $cred = $null
        if ($held) { try { $labMutex.ReleaseMutex() } catch { } }
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
function Assert-Harness([string]$out, [string]$what) {
    $out -split "`r?`n" | Where-Object { $_ -match '^(FAIL|HARNESS_ERROR|COMPILE_ERROR|LAB_UNAVAILABLE|SHOP_MAILBOX_LAB)' } | ForEach-Object { Write-Host ('  ' + $_) }
    if ($out -notmatch '(?m)^SHOP_MAILBOX_LAB total=\d+ FAIL=0\s*$') { throw ('SHOP_MAILBOX FAIL ' + $what) }
}

# ---------------------------------------------------------------- (B)
$added = $false
$exit = 1
try {
    $pre = Invoke-DocScript 'preflight'
    Assert-Script $pre 'POSTA_NEGOZIO_PREFLIGHT_OK'
    $present = $pre -match '(?m)^1\t6\tPOSTA_NEGOZIO_PREFLIGHT_OK'
    if (-not $present) {
        $wrong = Invoke-DocScript 'forward' -AsWritten
        Assert-Script $wrong 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'
        Assert-Script (Invoke-DocScript 'preflight') '(?m)^1\t0\tPOSTA_NEGOZIO_PREFLIGHT_OK'
        Assert-Harness (Invoke-Harness @{} 'senza-colonne') 'senza colonne'
    }
    $added = -not $present
    Assert-Script (Invoke-DocScript 'forward') 'POSTA_NEGOZIO_FORWARD_OK'
    Assert-Script (Invoke-DocScript 'forward') 'POSTA_NEGOZIO_FORWARD_OK'
    Assert-Script (Invoke-DocScript 'verify') 'POSTA_NEGOZIO_VERIFY_OK'
    Assert-Harness (Invoke-Harness) 'con le colonne'

    # ------------------------------------------------------------ (C)
    if (-not $SkipMutants) {
        $mutants = @(
            @{ Id = 'M1_HOST_NOT_BOUND'; File = 'EmailCredentialStore.vb'; Old = '_purpose, _host,'; New = '_purpose, "",' },
            @{ Id = 'M2_SAVE_WITHOUT_PROOF'; File = 'KeepStoreShopMailbox.vb'; Old = 'If check.Status <> EmailTransportOperationStatus.Succeeded Then Return Finish(ActionSave'; New = 'If False Then Return Finish(ActionSave' },
            @{ Id = 'M3_CLAIM_IGNORED'; File = 'KeepStoreShopMailbox.vb'; Old = '"WHERE AziendeId=@companyId AND Purpose=@purpose AND PanelTicketHash=@claim", conn)' + "`r`n" + '            AddOwner(cmd, companyId, claim)' + "`r`n" + '            cmd.Parameters.Add("@provider"'; New = '"WHERE AziendeId=@companyId AND Purpose=@purpose", conn)' + "`r`n" + '            AddOwner(cmd, companyId, claim)' + "`r`n" + '            cmd.Parameters.Add("@provider"' },
            @{ Id = 'M4_STATE_ERROR_RISES'; File = 'MailKitEmailTransport.vb'; Old = "outcome.Code)`r`n        Catch`r`n        End Try"; New = "outcome.Code)`r`n        Finally`r`n        End Try" },
            @{ Id = 'M5_BLIND_ON_MISSING_PASSWORD'; File = 'MailKitEmailTransport.vb'; Old = 'If outcome.Code = "PROFILE_SOURCE_FAILURE" OrElse'; New = 'If outcome.FailureKind = EmailTransportFailureKind.Resolver OrElse' },
            @{ Id = 'M6_ANY_ACTION'; File = 'KeepStoreShopMailbox.vb'; Old = 'If Not ClaimTicket(conn, companyId, TicketHash(action,'; New = 'If Not ClaimTicket(conn, companyId, TicketHash(If(action = ActionSave, ActionVerify, action),' }
        )
        $survived = New-Object Collections.Generic.List[string]
        foreach ($mu in $mutants) {
            $text = Read-Repo ('App_Code\' + $mu.File)
            if (([regex]::Matches($text, [regex]::Escape($mu.Old))).Count -ne 1) { $survived.Add($mu.Id + ' (ancora non unica)'); continue }
            $out = Invoke-Harness @{ $mu.File = $text.Replace($mu.Old, $mu.New) }
            $hits = @([regex]::Matches($out, '(?m)^FAIL (\S+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
            if ($out -match '(?m)^SHOP_MAILBOX_LAB total=\d+ FAIL=[1-9]' -and $hits -notcontains 'Z1') { Write-Host ('  ucciso ' + $mu.Id + ' da ' + ($hits -join ',')) } else { $survived.Add($mu.Id + ' ' + $out.Substring(0, [Math]::Min(300, $out.Length))) }
        }
        if ($survived.Count -gt 0) { throw ('SHOP_MAILBOX FAIL mutanti: ' + ($survived -join '; ')) }
        Write-Host ('SHOP_MAILBOX mutanti uccisi sul LAB: ' + $mutants.Count)
    }
    $exit = 0
} catch { Write-Host $_.Exception.Message }
finally {
    if ($added) {
        try {
            Assert-Script (Invoke-DocScript 'rollback') 'POSTA_NEGOZIO_CONFERMA_MANCANTE'
            Assert-Script (Invoke-DocScript 'rollback' -Confirm) 'POSTA_NEGOZIO_ROLLBACK_OK'
        } catch { Write-Host $_.Exception.Message; $exit = 1 }
    }
}
if ($exit -eq 0) { Write-Host 'SHOP_MAILBOX PASS' }
exit $exit
