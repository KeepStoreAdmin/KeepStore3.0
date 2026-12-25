[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipLabMutants, [switch]$LabOnly, [string]$RepositoryRoot = '')

# SITE-DB-POOLING-1B. Con il pool delle connessioni (Pooling=true, Connection Reset=false) una connessione torna ad altre richieste con lo
# stato di sessione che le e stato dato. Regola: nel codice del sito ogni connessione su cui si esegue SET SESSION si apre SENZA pool
# (Pooling = False sulla stringa), e nessun SET @variabile / SET NAMES / TEMPORARY. (A) sorgenti, (B) mutazioni dei sorgenti,
# (C) LAB locale: modulo reale del carrello con una stringa CON pool (Tools/PoolingSessionLabHarness.vb), (D) mutazione sul LAB.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = if ($RepositoryRoot) { (Resolve-Path -LiteralPath $RepositoryRoot).Path.TrimEnd('\') } else { Split-Path -Parent $PSScriptRoot }
$utf8 = New-Object Text.UTF8Encoding($false)

function Get-SiteSources {
    $list = @()
    foreach ($pattern in '*.vb', '*.aspx', '*.ascx', '*.ashx', '*.master', '*.asax') {
        $list += @(Get-ChildItem -LiteralPath $root -Recurse -File -Filter $pattern | Where-Object {
            $rel = $_.FullName.Substring($root.Length + 1)
            $rel -notmatch '^(Tools|\.git|\.claude|\.ai-review|obj|bin|Bin|node_modules)\\'
        })
    }
    return $list
}

function Strip-VbComments([string]$text) {
    $out = New-Object Text.StringBuilder
    foreach ($line in ($text -split "`n")) {
        $inString = $false; $cut = $line.Length
        for ($k = 0; $k -lt $line.Length; $k++) {
            $c = $line[$k]
            if ($c -eq '"') { $inString = -not $inString; continue }
            if (-not $inString -and $c -eq "'") { $cut = $k; break }
        }
        [void]$out.Append($line.Substring(0, $cut)).Append("`n")
    }
    return $out.ToString()
}

# File in cui un'istruzione SQL puo cambiare la sessione; ciascuno e legato qui sotto all'apertura senza pool della sua connessione.
$sessionWriters = @('App_Code\CartTransactionRetryPolicy.vb', 'App_Code\NewsletterConfirmationService.vb', 'App_Code\PasswordResetTokenIssuance.vb')

function Test-Source([hashtable]$f, [switch]$Quiet) {
    $fail = New-Object Collections.Generic.List[string]
    # S01 istruzioni che cambiano la sessione: SET di variabili di sessione o di sistema (anche senza SESSION), SET @/@@, NAMES, TRANSACTION, variabili utente (@x :=, INTO @x), tabelle temporanee
    $sessionPattern = '(?i)\bSET\s+(?:(?:SESSION|GLOBAL|LOCAL|PERSIST|PERSIST_ONLY|NAMES|TRANSACTION|autocommit|wait_timeout|interactive_timeout|time_zone|foreign_key_checks|unique_checks)\b|@|CHARACTER\s+SET\b|(?:sql_|innodb_|max_|net_|optimizer_|group_concat_|lock_wait|tx_|transaction_|collation_)[A-Za-z_]*\s*=)|@[A-Za-z_][A-Za-z0-9_]*\s*:=|\bINTO\s+@[A-Za-z_]|\bCREATE\s+TEMPORARY\b'
    foreach ($name in $f.Keys) {
        $t = Strip-VbComments ([string]$f[$name])
        if ($t -match $sessionPattern -and ($sessionWriters -notcontains $name)) { $fail.Add("S01 $name cambia la sessione MySQL fuori dai tre punti noti: resterebbe nel pool") }
    }
    # S02 carrello: la connessione su cui fa SET SESSION nasce senza pool
    $cart = Strip-VbComments ([string]$f['App_Code\CartTransactionRetryPolicy.vb'])
    if ($cart -notmatch 'conn = New MySqlConnection\(WithoutPooling\(connectionString\)\)\s+conn\.Open\(\)\s+Using sessionCommand As New MySqlCommand\(LockWaitSessionCommand, conn\)') { $fail.Add('S02 carrello: la connessione con SET SESSION non e aperta senza pool') }
    # S03 newsletter: dentro Confirm, la connessione del SET nasce senza pool
    $news = Strip-VbComments ([string]$f['App_Code\NewsletterConfirmationService.vb'])
    $m = [regex]::Match($news, '(?s)Public Shared Function Confirm\(.*?End Function')
    if (-not $m.Success -or $m.Value -notmatch 'Using conn As New MySqlConnection\(WithoutPooling\(connectionString\)\)' -or $m.Value -notmatch 'SET SESSION innodb_lock_wait_timeout' -or ([regex]::Matches($m.Value, 'New MySqlConnection\(')).Count -ne 1) { $fail.Add('S03 newsletter: Confirm non apre senza pool la connessione del SET') }
    # S04 reset password: il modulo non apre connessioni; TryIssue ha un solo chiamante, RequestReset, che apre senza pool
    $issue = Strip-VbComments ([string]$f['App_Code\PasswordResetTokenIssuance.vb'])
    if ($issue -match 'New MySqlConnection') { $fail.Add('S04 il modulo del reset apre una connessione propria') }
    $callers = @($f.Keys | Where-Object { $_ -ne 'App_Code\PasswordResetTokenIssuance.vb' -and (Strip-VbComments ([string]$f[$_])) -match 'PasswordResetTokenIssuance\.TryIssue\(' })
    $strange = @($callers | Where-Object { $_ -ne 'App_Code\PasswordResetTokenService.vb' -and $_ -ne 'App_Code\KeepStoreAccessInvite.vb' })
    if ($callers -notcontains 'App_Code\PasswordResetTokenService.vb' -or $strange.Count -ne 0) { $fail.Add('S04 TryIssue chiamato da file diversi dal servizio del reset e dall''invito: ' + ($callers -join ',')) }
    # S04b invito (UTENTI-INVITO-ACCESSO-1A): la classe non apre connessioni; la riceve dal solo gestore, che la apre senza pool
    $invite = Strip-VbComments ([string]$f['App_Code\KeepStoreAccessInvite.vb'])
    $handler = Strip-VbComments ([string]$f['App_Code\KeepStoreAccessInviteHandler.vb'])
    $senders = @($f.Keys | Where-Object { (Strip-VbComments ([string]$f[$_])) -match 'KeepStoreAccessInvite\.Send\(' })
    if ($invite -match 'New MySqlConnection' -or $senders.Count -ne 1 -or $senders[0] -ne 'App_Code\KeepStoreAccessInviteHandler.vb' -or ([regex]::Matches($handler, 'New MySqlConnection\(')).Count -ne 1 -or $handler -notmatch 'New MySqlConnection\(KeepStoreEmailUniqueness\.WithoutPooling\(') { $fail.Add('S04b invito: connessione dal pool o aperta altrove') }
    $svc = Strip-VbComments ([string]$f['App_Code\PasswordResetTokenService.vb'])
    $r = [regex]::Match($svc, '(?s)Public Sub RequestReset\(.*?End Sub')
    if (-not $r.Success -or $r.Value -notmatch 'Using conn As New MySqlConnection\(WithoutPooling\(GetConnectionString\(\)\)\)' -or $r.Value -notmatch 'PasswordResetTokenIssuance\.TryIssue\(conn,' -or ([regex]::Matches($r.Value, 'New MySqlConnection\(')).Count -ne 1 -or ([regex]::Matches($svc, 'TryIssue\(')).Count -ne 1) { $fail.Add('S04 reset: RequestReset non apre senza pool la connessione passata a TryIssue') }
    # S05 helper locale e privato che toglie davvero il pool
    foreach ($name in 'App_Code\CartTransactionRetryPolicy.vb', 'App_Code\NewsletterConfirmationService.vb', 'App_Code\PasswordResetTokenService.vb') {
        $t = Strip-VbComments ([string]$f[$name])
        if ($t -notmatch '(?s)Private (?:Shared )?Function WithoutPooling\(ByVal connectionString As String\) As String\s+Dim builder As New MySqlConnectionStringBuilder\(connectionString\)\s+builder\.Pooling = False\s+Return builder\.ConnectionString\s+End Function') { $fail.Add("S05 $name helper WithoutPooling assente o non toglie il pool") }
    }
    if (-not $Quiet) { foreach ($x in $fail) { Write-Host ('  FAIL ' + $x) } }
    return ($fail.Count -eq 0)
}
$texts = @{}
foreach ($f in Get-SiteSources) { $texts[$f.FullName.Substring($root.Length + 1)] = [IO.File]::ReadAllText($f.FullName, $utf8) }
foreach ($need in 'App_Code\CartTransactionRetryPolicy.vb', 'App_Code\NewsletterConfirmationService.vb', 'App_Code\PasswordResetTokenService.vb', 'App_Code\PasswordResetTokenIssuance.vb', 'App_Code\CartMutationService.vb', 'registrazione.aspx.vb') {
    if (-not $texts.ContainsKey($need)) { Write-Host ('POOLING_SESSION FAIL file assente: ' + $need); exit 1 }
}
if (-not $LabOnly) {
if (-not (Test-Source $texts)) { Write-Host 'POOLING_SESSION FAIL (sorgenti)'; exit 1 }
Write-Host ('POOLING_SESSION sorgenti OK (' + $texts.Count + ' file)')

$sourceMutants = @(
    @{ Id = 'M01_CART_POOLED'; File = 'App_Code\CartTransactionRetryPolicy.vb'; Old = 'conn = New MySqlConnection(WithoutPooling(connectionString))'; New = 'conn = New MySqlConnection(connectionString)' },
    @{ Id = 'M02_NEWSLETTER_POOLED'; File = 'App_Code\NewsletterConfirmationService.vb'; Old = 'Using conn As New MySqlConnection(WithoutPooling(connectionString))'; New = 'Using conn As New MySqlConnection(connectionString)' },
    @{ Id = 'M03_RESET_POOLED'; File = 'App_Code\PasswordResetTokenService.vb'; Old = 'New MySqlConnection(WithoutPooling(GetConnectionString()))'; New = 'New MySqlConnection(GetConnectionString())' },
    @{ Id = 'M04_HELPER_KEEPS_POOL'; File = 'App_Code\CartTransactionRetryPolicy.vb'; Old = 'builder.Pooling = False'; New = 'builder.Pooling = True' },
    @{ Id = 'M05_USER_VARIABLE'; File = 'App_Code\CartMutationService.vb'; Old = '"SELECT LAST_INSERT_ID()"'; New = '"SELECT @ks_last := LAST_INSERT_ID()"' },
    @{ Id = 'M06_SET_WITHOUT_SESSION'; File = 'App_Code\CartMutationService.vb'; Old = '"SELECT LAST_INSERT_ID()"'; New = '"SET innodb_lock_wait_timeout = 5"' },
    @{ Id = 'M07_SET_SESSION_IN_UNPOOLED_FILE'; File = 'registrazione.aspx.vb'; Old = 'KeepStoreEmailUniqueness.WithoutPooling('; New = 'KeepStoreEmailUniqueness.WithoutPooling("SET SESSION sql_mode=1" & ' },
    @{ Id = 'M08_EXCLUSION_ON_OTHER_OPEN'; File = 'App_Code\PasswordResetTokenService.vb'; Old = 'Using conn As New MySqlConnection(WithoutPooling(GetConnectionString()))'; New = 'Using conn As New MySqlConnection(GetConnectionString())' + "`r`n" + 'Dim spare As New MySqlConnection(WithoutPooling(GetConnectionString()))' },
    @{ Id = 'M09B_INVITE_POOLED'; File = 'App_Code\KeepStoreAccessInviteHandler.vb'; Old = 'KeepStoreEmailUniqueness.WithoutPooling('; New = '(' },
    @{ Id = 'M09_SECOND_CALLER'; File = 'App_Code\CartMutationService.vb'; Old = '"SELECT LAST_INSERT_ID()"'; New = '"SELECT LAST_INSERT_ID()" : PasswordResetTokenIssuance.TryIssue(Nothing, 0, "", "", Nothing, Nothing)' }
)
$survived = New-Object Collections.Generic.List[string]
foreach ($mu in $sourceMutants) {
    $text = [string]$texts[$mu.File]
    $i = $text.IndexOf($mu.Old, [StringComparison]::Ordinal)
    if ($i -lt 0) { $survived.Add($mu.Id + ' (testo non trovato)'); continue }
    $copy = $texts.Clone(); $copy[$mu.File] = $text.Substring(0, $i) + $mu.New + $text.Substring($i + $mu.Old.Length)
    if (Test-Source $copy -Quiet) { $survived.Add($mu.Id) }
}
if ($survived.Count -gt 0) { Write-Host ('POOLING_SESSION FAIL mutanti dei sorgenti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
Write-Host ('POOLING_SESSION mutanti dei sorgenti uccisi: ' + $sourceMutants.Count)
}
if ($SkipLab) { Write-Host 'POOLING_SESSION PASS (senza LAB)'; exit 0 }

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Lock-LabSiteTests)) { Write-Host 'LAB_BUSY: un altro test o una sincronizzazione sta usando il LAB; riprova quando ha finito'; exit 1 }

$labMutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLocalLabSql')
function Invoke-Lab([string]$moduleText) {
    $credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
    $vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
    $bin = Join-Path $root 'Bin'
    if (-not (Test-Path -LiteralPath $credFile)) { return 'LAB_UNAVAILABLE credenziale assente' }
    $work = Join-Path $env:TEMP ('ks-pooling-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $held = $false
    try {
        foreach ($dep in 'MySql.Data.dll', 'Google.Protobuf.dll', 'BouncyCastle.Cryptography.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll') {
            if (Test-Path -LiteralPath (Join-Path $bin $dep)) { Copy-Item -LiteralPath (Join-Path $bin $dep) -Destination $work -Force }
        }
        $cfg = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
            '<dependentAssembly><assemblyIdentity name="System.Threading.Tasks.Extensions" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.2.4.0" newVersion="4.2.4.0"/></dependentAssembly>' +
            '<dependentAssembly><assemblyIdentity name="System.Buffers" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
            '<dependentAssembly><assemblyIdentity name="System.Memory" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
            '<dependentAssembly><assemblyIdentity name="System.Runtime.CompilerServices.Unsafe" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-6.0.3.0" newVersion="6.0.3.0"/></dependentAssembly>' +
            '<dependentAssembly><assemblyIdentity name="System.Numerics.Vectors" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.1.6.0" newVersion="4.1.6.0"/></dependentAssembly>' +
            '</assemblyBinding></runtime></configuration>'
        $exe = Join-Path $work 'PoolingSessionLabHarness.exe'
        $modFile = Join-Path $work 'CartTransactionRetryPolicy.vb'
        [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
        [IO.File]::WriteAllText($modFile, $moduleText, $utf8)
        $ref = '/reference:' + (Join-Path $bin 'MySql.Data.dll')
        $build = & $vbc /nologo /target:exe /optionstrict- /optionexplicit+ /out:$exe $ref /reference:System.dll /reference:System.Data.dll /reference:System.Core.dll (Join-Path $root 'Tools\PoolingSessionLabHarness.vb') $modFile 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { return ('COMPILE_ERROR ' + (($build | Where-Object { $_ -match 'error' } | Select-Object -First 3) -join ' | ')) }
        try { $held = $labMutex.WaitOne(600000) } catch [System.Threading.AbandonedMutexException] { $held = $true }
        if (-not $held) { return 'LAB_UNAVAILABLE occupato' }
        $cred = Import-Clixml -LiteralPath $credFile
        $plain = $cred.GetNetworkCredential().Password
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = $exe; $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
        $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
        $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
        $proc = [Diagnostics.Process]::Start($info)
        $stdoutTask = $proc.StandardOutput.ReadToEndAsync(); $stderrTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(180000)) { try { $proc.Kill() } catch { }; return 'HARNESS_ERROR tempo scaduto' }
        $stdout = $stdoutTask.Result
        if ($plain) { $stdout = $stdout.Replace($plain, '<hidden>') }
        $plain = $null; $cred = $null
        return ((@($stdout -split "`r?`n" | Where-Object { $_ -match '^(FAIL|HARNESS_ERROR|POOLING_LAB|INFO)' })) -join "`n")
    } finally {
        if ($held) { try { $labMutex.ReleaseMutex() } catch { } }
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
function Get-LabVerdict([string]$out) {
    if ($out -match '(?m)^(COMPILE_ERROR|LAB_UNAVAILABLE|HARNESS_ERROR)' -or $out -notmatch '(?m)^POOLING_LAB CHECKS=\d+ FAIL=\d+') { return [pscustomobject]@{ State = 'INVALID'; Ids = @(); Text = $out } }
    $ids = @([regex]::Matches($out, '(?m)^FAIL (\S+)') | ForEach-Object { $_.Groups[1].Value })
    if (@($ids | Where-Object { $_ -match '^G\d+$' }).Count -gt 0) { return [pscustomobject]@{ State = 'INVALID'; Ids = $ids; Text = $out } }
    if ($out -match '(?m)^POOLING_LAB CHECKS=\d+ FAIL=0\s*$' -and $ids.Count -eq 0) { return [pscustomobject]@{ State = 'PASS'; Ids = @(); Text = $out } }
    return [pscustomobject]@{ State = 'FAIL'; Ids = $ids; Text = $out }
}

$module = [string]$texts['App_Code\CartTransactionRetryPolicy.vb']
$first = Get-LabVerdict (Invoke-Lab $module)
foreach ($line in ($first.Text -split "`n" | Where-Object { $_ -match '^INFO' })) { Write-Host ('POOLING_SESSION ' + $line) }
if ($first.State -ne 'PASS') { Write-Host ('POOLING_SESSION FAIL LAB (' + $first.State + '):'); Write-Host $first.Text; exit 1 }
Write-Host ('POOLING_SESSION LAB OK: ' + ([regex]::Match($first.Text, 'POOLING_LAB CHECKS=\d+ FAIL=0').Value))
if ($SkipLabMutants) { Write-Host 'POOLING_SESSION PASS (senza mutazioni sul LAB)'; exit 0 }

$old = 'New MySqlConnection(WithoutPooling(connectionString))'
if (([regex]::Matches($module, [regex]::Escape($old))).Count -ne 1) { Write-Host 'POOLING_SESSION FAIL mutazione LAB: testo non unico'; exit 1 }
$v = Get-LabVerdict (Invoke-Lab ($module.Replace($old, 'New MySqlConnection(connectionString)')))
if (-not ($v.State -eq 'FAIL' -and ($v.Ids -contains 'T01'))) { Write-Host ('POOLING_SESSION FAIL mutazione LAB L01_CART_POOLED sopravvissuta (' + $v.State + ' ' + ($v.Ids -join ',') + ')'); exit 1 }
Write-Host '  ucciso L01_CART_POOLED da T01'
Write-Host ('POOLING_SESSION PASS (' + $sourceMutants.Count + ' mutanti dei sorgenti, 1 mutazione sul LAB)')
exit 0
