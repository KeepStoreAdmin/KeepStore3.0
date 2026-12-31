# BANCASELLA-PAY-FIRST-S2S-1A: carta con ConfermaOrdinePrimaPagamento = 0, l'ordine nasce solo con il pagamento confermato dalla banca.
# (A) sorgenti delle pagine; (B) regole del modulo compilato; (C) percorso vero sul LAB locale con la banca simulata; (D) mutazioni. Solo ASCII.
param([switch]$SkipLab, [switch]$SkipMutations)
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -ne 'Desktop') { throw 'WINDOWS_POWERSHELL_5_1_REQUIRED' }
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), $utf8).Replace("`r`n", "`n") }
$fail = New-Object Collections.Generic.List[string]
function Source-Check([string]$name, [bool]$ok) { if (-not $ok) { $fail.Add($name); Write-Host ('FAIL ' + $name) } }

# (A) pagine
$ord = Read-Repo 'ordine.aspx.vb'
$iGate = $ord.IndexOf('cardPayFirst = (paymentPolicyOutcome = PaymentPolicyGateOutcome.PayFirstCard)')
$iStock = $ord.IndexOf('OrderInventoryAvailabilityService.InspectCurrentCart(conn, trns')
$iBranch = $ord.IndexOf("If cardPayFirst Then`n")
$iProc = $ord.IndexOf('Using cmd As New MySqlCommand("Carrello_Documento", conn, trns)')
Source-Check 'A01 carta prima del pagamento: dopo i controlli e prima della routine' ($iGate -gt 0 -and $iStock -gt $iGate -and $iBranch -gt $iStock -and $iProc -gt $iBranch)
Source-Check 'A02 il ramo annulla la transazione ed esce' ($ord -match 'If cardPayFirst Then\s+trns\.Rollback\(\)\s+trns\.Dispose\(\)\s+trns = Nothing\s+claimCreated = False\s+StartCardPayFirst\(orderIdentity, checkoutConnectionString, checkoutDraft\)\s+Exit Sub')
Source-Check 'A03 niente secondo pagamento con uno in attesa' ($ord -match 'If cardPayFirst AndAlso BancaSellaPayFirst\.HasPendingPayment\(checkoutConnectionString, orderIdentity\.CompanyId, LoginId\) Then')
Source-Check 'A04 ripresa a ogni invio del checkout' ($ord -match "BancaSellaPayFirstEmail\.SweepAndDispatch\([^\n]+orderIdentity\.CompanyId\)\n\n\s+SyncLock Semaforo")
$s2s = Read-Repo 'BancaSella/comunication.aspx.vb'
Source-Check 'A05 notifica: 500 finche non e registrato' ($s2s -match '(?s)Response\.StatusCode = 500\s(?:(?!Response\.StatusCode = 200\s+(?!\s|BancaSellaCallback\.WriteLog)).)*?Dim payFirst As CardPayFirstResult = BancaSellaPayFirst\.ProcessBankResult\(connectionString, shopLogin, fields\)' -and $s2s -match 'If payFirst\.Outcome <> CardPayFirstOutcome\.Pending Then Response\.StatusCode = 200')
Source-Check 'A06 notifica: e-mail e ripresa' ($s2s -match 'BancaSellaPayFirstEmail\.Dispatch\(connectionString, payFirst\)' -and $s2s -match 'If noticeCompany > 0 Then BancaSellaPayFirstEmail\.SweepAndDispatch\(connectionString, noticeCompany\)')
$back = Read-Repo 'BancaSella/responseClient.aspx.vb'
$iPf = $back.IndexOf('ReturnFromPayFirst(connectionString, payFirst, site)')
$iOld = $back.IndexOf('If Not parsed Then Return')
Source-Check 'A07 ritorno del cliente gestito prima del flusso di sempre' ($iPf -gt 0 -and $iOld -gt $iPf)
Source-Check 'A08 ritorno: stesso metodo della notifica' ($back -match 'payFirst = BancaSellaPayFirst\.ProcessBankResult\(connectionString, shopLogin, fields\)')
$pay = Read-Repo 'bancasella.aspx.vb'
Source-Check 'A09 avvio solo per il proprio tentativo aperto' ($pay -match 'attempt\.CompanyId <> owner\.CompanyId OrElse attempt\.LoginId <> owner\.LoginId OrElse\s+attempt\.UtentiId <> owner\.UtentiId OrElse attempt\.State <> BancaSellaPayFirst\.StateStarted')
$mod = Read-Repo 'App_Code/BancaSellaPayFirst.vb'
Source-Check 'A10 tabella assente = come oggi' (([regex]::Matches($mod, 'Catch ex As MySqlException When ex\.Number = 1146')).Count -eq 2)
Source-Check 'A11 il modulo non usa la sessione' ($mod -notmatch 'HttpContext\.Current\.Session|\.Session\(')

# (B) e (C): harness compilato con tutto App_Code
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$bin = Join-Path $root 'Bin'
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-sella-payfirst-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$refs = New-Object Collections.ArrayList
$redirects = New-Object Collections.ArrayList
foreach ($d in @(Get-ChildItem -LiteralPath $bin -Filter *.dll -File)) {
    try { $asm = [Reflection.AssemblyName]::GetAssemblyName($d.FullName) } catch { continue }
    [void]$refs.Add('/r:' + $d.FullName)
    Copy-Item -LiteralPath $d.FullName -Destination (Join-Path $work $d.Name)
    $token = [BitConverter]::ToString($asm.GetPublicKeyToken()).Replace('-', '').ToLowerInvariant()
    if ($token -and $d.Name -ne 'MySql.Data.dll') { [void]$redirects.Add('<dependentAssembly><assemblyIdentity name="' + $asm.Name + '" publicKeyToken="' + $token + '" /><bindingRedirect oldVersion="0.0.0.0-' + $asm.Version + '" newVersion="' + $asm.Version + '" /></dependentAssembly>') }
}
$config = '<configuration><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' + ($redirects -join '') + '</assemblyBinding></runtime></configuration>'

function Invoke-Harness([string]$moduleText, [bool]$lab, [string]$name) {
    $module = Join-Path $work ($name + '.module.vb')
    [IO.File]::WriteAllText($module, $moduleText, $utf8)
    $files = @(Get-ChildItem -LiteralPath (Join-Path $root 'App_Code') -Filter *.vb -File | Where-Object { $_.Name -ne 'BancaSellaPayFirst.vb' } | ForEach-Object { $_.FullName })
    $exe = Join-Path $work ($name + '.exe')
    $log = & $vbc /nologo /target:exe /out:$exe /imports:System.Collections.Generic,System.Configuration /r:System.dll /r:System.Data.dll /r:System.Configuration.dll /r:System.Web.dll /r:System.Web.Extensions.dll /r:System.Drawing.dll /r:System.Xml.dll /r:System.Xml.Linq.dll /r:System.Core.dll /r:System.Runtime.Serialization.dll /r:System.Security.dll /r:System.Net.Http.dll /r:System.ComponentModel.DataAnnotations.dll @($refs.ToArray()) (Join-Path $root 'Tools\BancaSellaPayFirstHarness.vb') $module @files 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { return @{ exit = 3; lines = @('COMPILE ' + ((@($log | Where-Object { "$_" -match 'error' }) | Select-Object -First 3) -join ' | ')) } }
    [IO.File]::WriteAllText(($exe + '.config'), $config, [Text.Encoding]::UTF8)
    $mutex = New-Object Threading.Mutex($false, 'Global\KeepStoreLocalLabSql')
    $held = $false
    try {
        if ($lab) {
            try { $held = $mutex.WaitOne(600000) } catch [Threading.AbandonedMutexException] { $held = $true }
            if (-not $held) { return @{ exit = 4; lines = @('LAB_BUSY') } }
        }
        $previous = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        $lines = if ($lab) { @(& $exe lab 2>&1 | ForEach-Object { "$_" }) } else { @(& $exe 2>&1 | ForEach-Object { "$_" }) }
        $code = $LASTEXITCODE; $ErrorActionPreference = $previous
    } finally {
        if ($held) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
    return @{ exit = $code; lines = $lines }
}

$plain = $null
try {
    $lab = -not $SkipLab
    if ($lab) {
        $credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
        if (-not (Test-Path -LiteralPath $credFile)) { throw 'LAB_CREDENTIAL_MISSING (usare -SkipLab)' }
        $cred = Import-Clixml -LiteralPath $credFile
        $plain = $cred.GetNetworkCredential().Password
        [Environment]::SetEnvironmentVariable('KS_LAB_USER', $cred.UserName, 'Process')
        [Environment]::SetEnvironmentVariable('KS_LAB_PWD', $plain, 'Process')
        # La tabella del LAB nasce dallo script consegnato (solo i due parametri cambiano).
        $doc = Read-Repo 'docs/BANCASELLA_PAY_FIRST_DB_SCRIPTS.md'
        $block = [regex]::Match($doc, '(?s)## 20261216_BANCASELLA_PAY_FIRST_1A_forward\.sql\s+```sql\n(.*?)\n```').Groups[1].Value
        if (-not $block) { throw 'FORWARD_BLOCK_MISSING' }
        $block = $block.Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = 'keepstore_regorder_lab_20261025';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = 'ks_claude_lab';")
        $sql = Join-Path $work 'forward.sql'
        [IO.File]::WriteAllText($sql, $block, $utf8)
        $out = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File (Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1') -SqlFile $sql -Write 2>&1 | ForEach-Object { "$_" }
        Source-Check 'C00 lo script forward crea la tabella sul LAB' (($out -join "`n") -match 'BANCASELLA_PAY_FIRST_FORWARD_OK')
    }
    $run = Invoke-Harness $mod $lab 'real'
    $run.lines | Where-Object { $_ -like 'FAIL *' -or $_ -like 'RESULT *' -or $_ -like 'COMPILE *' -or $_ -like 'LAB*' } | ForEach-Object { Write-Host $_ }
    if ($run.exit -ne 0) { $fail.Add('B harness') }

    if (-not $SkipMutations -and $fail.Count -eq 0) {
        $mutations = @(
            @{ n = 'M1 impronta del carrello ignorata'; lab = $true; old = 'If Not String.Equals(cart, draft.CartFingerprint, StringComparison.Ordinal) Then Throw'; new = 'If cart Is Nothing Then Throw' },
            @{ n = 'M2 totale non confrontato'; lab = $true; old = 'If total <> attempt.Amount Then Throw'; new = 'If total < -100 Then Throw' },
            @{ n = 'M3 importo della banca non confrontato'; lab = $false; old = 'amount <> attempt.Amount Then Return CardPayFirstVerdict.Mismatch'; new = 'amount < 0D Then Return CardPayFirstVerdict.Mismatch' },
            @{ n = 'M4 negozio di un''altra azienda accettato'; lab = $false; old = 'If Not loginOfCompany OrElse Not BancaSellaCallback'; new = 'If Not BancaSellaCallback' },
            @{ n = 'M5 ripresa senza attesa'; lab = $true; old = 'DataPagamento < DATE_SUB(NOW(), INTERVAL ?minuti MINUTE)'; new = 'DataPagamento <= DATE_ADD(NOW(), INTERVAL ?minuti MINUTE)' }
        )
        foreach ($m in $mutations) {
            if ($m.lab -and -not $lab) { continue }
            if (-not $mod.Contains($m.old)) { $fail.Add('MUTATION_NOT_APPLIED ' + $m.n); continue }
            $mutated = Invoke-Harness $mod.Replace($m.old, $m.new) $m.lab ('m' + $m.n.Substring(1, 1))
            if ($mutated.exit -eq 1) { Write-Host ('PASS MUTATION_DETECTED ' + $m.n) } else { $fail.Add('MUTATION_NOT_DETECTED ' + $m.n + ' exit=' + $mutated.exit) }
        }
    }
} finally {
    [Environment]::SetEnvironmentVariable('KS_LAB_PWD', $null, 'Process')
    $plain = $null
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fail.Count -gt 0) { $fail | ForEach-Object { Write-Host ('FAIL ' + $_) }; Write-Host ('RESULT=FAIL ' + $fail.Count); exit 1 }
Write-Host 'RESULT=PASS'
exit 0
