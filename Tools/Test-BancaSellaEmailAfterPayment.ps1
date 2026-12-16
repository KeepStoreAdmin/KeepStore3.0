[CmdletBinding()]
param([switch]$SkipLab)

# BANCASELLA-EMAIL-AFTER-PAYMENT-1A. Carta con InviaEmailOrdinePrimaPagamento=0: nessuna conferma alla creazione, una sola dopo il pagamento.
# (A) regola pura compilata, (B) sorgenti, (C) mutazioni, (D) lettura produttiva sul LAB locale in una transazione annullata. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { $p = Join-Path $root $rel; if (Test-Path -LiteralPath $p) { return [IO.File]::ReadAllText($p, $utf8) } else { return '' } }

$files = @{
    policy = Read-Repo 'App_Code/KeepStoreCardOrderEmailPolicy.vb'
    send   = Read-Repo 'App_Code/KeepStoreCardOrderEmail.vb'
    s2s    = Read-Repo 'BancaSella/comunication.aspx.vb'
    order  = Read-Repo 'ordine.aspx.vb'
}

function Test-Source([hashtable]$f, [switch]$Quiet) {
    $fail = New-Object Collections.Generic.List[string]
    $s = $f.s2s; $o = $f.order; $n = $f.send
    # B1 la banca: invio solo dopo la transazione del pagamento, dentro il blocco protetto
    $iProc = $s.IndexOf('BancaSellaCallback.ProcessServerCallback(connectionString, shopLogin, fields)')
    $iSend = $s.IndexOf('KeepStoreCardOrderEmail.TrySendAfterPayment(connectionString, decision)')
    $iCatch = $s.IndexOf('Catch ex As Exception')
    if (-not ($iProc -gt 0 -and $iSend -gt $iProc -and $iCatch -gt $iSend)) { $fail.Add('B1 invio assente o fuori posto nella notifica') }
    # B2 invio solo sulla transizione a pagato, mai eccezioni verso la banca
    if ($n -notmatch 'If decision Is Nothing OrElse decision\.Action <> BancaSellaCallbackAction\.MarkPaid Then Return') { $fail.Add('B2 invio non limitato a MarkPaid') }
    if ($n -notmatch 'Catch ex As Exception' -or $n -match '(?m)^\s*Throw\b(?! New InvalidOperationException)') { $fail.Add('B2 errore che puo uscire verso la notifica') }
    # B3 creazione: la regola decide sul valore autorevole del metodo, prima del ramo di invio, senza guardare il negozio Sella
    if ($o -notmatch 'deferCardEmail = KeepStoreCardOrderEmailPolicy\.DefersConfirmation\(\s*paymentPolicy\.OnLine, paymentPolicy\.SendEmailBeforePayment, checkoutDraft\.TipoDocumentiId,') { $fail.Add('B3 regola non applicata sul metodo autorevole') }
    $iDefer = $o.IndexOf('ElseIf deferCardEmail Then'); $iMail = $o.IndexOf('orderEmailSent = SendEmail(NumDoc, Documento, id, "", orderIdentity)')
    if (-not ($iDefer -gt 0 -and $iMail -gt $iDefer)) { $fail.Add('B3 rinvio non prima dell''invio') }
    if ($o -notmatch 'If Not payFirst AndAlso Not deferCardEmail Then CheckoutFailureRecoveryService\.TracePhase\(') { $fail.Add('B3 esito dell''invio tracciato anche se rinviato') }
    if (-not $Quiet) { foreach ($x in $fail) { Write-Host ('  FAIL ' + $x) } }
    return ($fail.Count -eq 0)
}

$probe = @'
Imports System
Imports System.Text
Public Module CardEmailProbe
    Private sb As New StringBuilder()
    Private Sub T(ByVal name As String, ByVal ok As Boolean)
        If sb.Length > 0 Then sb.Append(";")
        sb.Append(name).Append("=").Append(ok.ToString())
    End Sub
    Public Function Run() As String
        T("carta_campo0_ordine", KeepStoreCardOrderEmailPolicy.DefersConfirmation(3, 0, 4, False))
        T("carta_campo1", Not KeepStoreCardOrderEmailPolicy.DefersConfirmation(3, 1, 4, False))
        T("paypal", Not KeepStoreCardOrderEmailPolicy.DefersConfirmation(2, 0, 4, False))
        T("bonifico", Not KeepStoreCardOrderEmailPolicy.DefersConfirmation(0, 0, 4, False))
        T("preventivo", Not KeepStoreCardOrderEmailPolicy.DefersConfirmation(3, 0, 2, False))
        T("tipo_ignoto", Not KeepStoreCardOrderEmailPolicy.DefersConfirmation(3, 0, 0, False))
        T("coupon", Not KeepStoreCardOrderEmailPolicy.DefersConfirmation(3, 0, 4, True))
        Return sb.ToString()
    End Function
End Module
'@

function Test-Behaviour([string]$policyText, [switch]$Quiet) {
    $p = New-Object CodeDom.Compiler.CompilerParameters
    $p.GenerateInMemory = $true
    foreach ($a in 'System.dll', 'System.Data.dll', 'System.Core.dll', 'System.Xml.dll') { [void]$p.ReferencedAssemblies.Add($a) }
    [void]$p.ReferencedAssemblies.Add((Join-Path $root 'Bin\MySql.Data.dll'))
    [void][Reflection.Assembly]::LoadFrom((Join-Path $root 'Bin\MySql.Data.dll'))
    $c = (New-Object Microsoft.VisualBasic.VBCodeProvider).CompileAssemblyFromSource($p, [string[]]@($policyText, $probe))
    if ($c.Errors.HasErrors) { if (-not $Quiet) { foreach ($e in $c.Errors) { Write-Host ('  COMPILE ' + $e.ErrorText) } }; return $false }
    $out = [string]$c.CompiledAssembly.GetType('CardEmailProbe').GetMethod('Run').Invoke($null, @())
    $ok = $true
    foreach ($kv in $out.Split(';')) { if (-not $kv.EndsWith('=True')) { $ok = $false; if (-not $Quiet) { Write-Host ('  FAIL ' + $kv) } } }
    return $ok
}

$labMutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLocalLabSql')
function Invoke-Lab([string]$policyText) {
    $credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
    $vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
    $bin = Join-Path $root 'Bin'
    $work = Join-Path $env:TEMP ('ks-sellamail-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $held = $false
    try {
        $deps = 'MySql.Data.dll', 'Google.Protobuf.dll', 'BouncyCastle.Cryptography.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll'
        foreach ($dep in $deps) { if (Test-Path -LiteralPath (Join-Path $bin $dep)) { Copy-Item -LiteralPath (Join-Path $bin $dep) -Destination $work -Force } }
        $redirect = ''
        foreach ($r in @(@('System.Threading.Tasks.Extensions', 'cc7b13ffcd2ddd51', '4.2.4.0'), @('System.Buffers', 'cc7b13ffcd2ddd51', '4.0.5.0'), @('System.Memory', 'cc7b13ffcd2ddd51', '4.0.5.0'), @('System.Runtime.CompilerServices.Unsafe', 'b03f5f7f11d50a3a', '6.0.3.0'), @('System.Numerics.Vectors', 'b03f5f7f11d50a3a', '4.1.6.0'))) {
            $redirect += '<dependentAssembly><assemblyIdentity name="' + $r[0] + '" publicKeyToken="' + $r[1] + '" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-' + $r[2] + '" newVersion="' + $r[2] + '"/></dependentAssembly>'
        }
        $cfg = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' + $redirect + '</assemblyBinding></runtime></configuration>'
        $exe = Join-Path $work 'harness.exe'
        $polFile = Join-Path $work 'KeepStoreCardOrderEmailPolicy.vb'
        [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
        [IO.File]::WriteAllText($polFile, $policyText, $utf8)
        $build = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ /out:$exe ('/reference:' + (Join-Path $bin 'MySql.Data.dll')) /reference:System.dll /reference:System.Data.dll /reference:System.Core.dll /reference:System.Xml.dll (Join-Path $root 'Tools\BancaSellaEmailAfterPaymentLabHarness.vb') $polFile 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { return ('COMPILE_ERROR ' + (($build | Select-Object -First 3) -join ' | ')) }
        try { $held = $labMutex.WaitOne(600000) } catch [System.Threading.AbandonedMutexException] { $held = $true }
        if (-not $held) { return 'LAB_BUSY' }
        $cred = Import-Clixml -LiteralPath $credFile
        $plain = $cred.GetNetworkCredential().Password
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = $exe; $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
        $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
        $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
        $proc = [Diagnostics.Process]::Start($info)
        $stdout = $proc.StandardOutput.ReadToEnd(); [void]$proc.StandardError.ReadToEnd(); $proc.WaitForExit()
        if ($plain) { $stdout = $stdout.Replace($plain, '<hidden>') }
        $plain = $null; $cred = $null
        return ((@($stdout -split "`r?`n" | Where-Object { $_ -match '^(FAIL|HARNESS_ERROR|EMAIL_AFTER_PAYMENT_LAB)' })) -join "`n")
    } finally {
        if ($held) { try { $labMutex.ReleaseMutex() } catch { } }
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if (-not $files.policy -or -not $files.send) { Write-Host 'BANCASELLA_EMAIL_AFTER_PAYMENT FAIL (moduli assenti)'; exit 1 }
$okSource = Test-Source $files
$okBehaviour = Test-Behaviour $files.policy
if (-not ($okSource -and $okBehaviour)) { Write-Host 'BANCASELLA_EMAIL_AFTER_PAYMENT FAIL'; exit 1 }

$bad = 0
$mutants = @(
    @{ Id = 'M1_FLAG_IGNORED'; File = 'policy'; Old = 'sendEmailBeforePayment = 0 AndAlso '; New = '' },
    @{ Id = 'M2_METHOD_IGNORED'; File = 'policy'; Old = 'paymentOnline = CardOnlineValue AndAlso '; New = '' },
    @{ Id = 'M3_SEND_ON_EVERY_ACTION'; File = 'send'; Old = 'OrElse decision.Action <> BancaSellaCallbackAction.MarkPaid Then Return'; New = 'Then Return' },
    @{ Id = 'M4_ORDER_IGNORES_RULE'; File = 'order'; Old = 'ElseIf deferCardEmail Then'; New = 'ElseIf False Then' }
)
foreach ($mu in $mutants) {
    if (-not $files[$mu.File].Contains($mu.Old)) { Write-Host ('  MUTANT_NOT_APPLICABLE ' + $mu.Id); $bad++; continue }
    $copy = @{}; foreach ($k in $files.Keys) { $copy[$k] = $files[$k] }
    $copy[$mu.File] = $copy[$mu.File].Replace($mu.Old, $mu.New)
    if ((Test-Source $copy -Quiet) -and (Test-Behaviour $copy.policy -Quiet)) { Write-Host ('  MUTANT_SURVIVED ' + $mu.Id); $bad++ }
}
if ($bad -gt 0) { Write-Host 'BANCASELLA_EMAIL_AFTER_PAYMENT FAIL (mutanti)'; exit 1 }

$labNote = 'LAB saltato'
if (-not $SkipLab) {
    $labUp = $false
    try { $t = New-Object Net.Sockets.TcpClient; $t.Connect('127.0.0.1', 13317); $labUp = $t.Connected; $t.Close() } catch { $labUp = $false }
    if (-not $labUp) { $labNote = 'LAB non disponibile: parte (D) NON ESEGUITA' }
    else {
        $result = Invoke-Lab $files.policy
        if ($result -notmatch 'EMAIL_AFTER_PAYMENT_LAB CHECKS=\d+ FAIL=0') { $result -split "`n" | ForEach-Object { Write-Host ('  ' + $_) }; Write-Host 'BANCASELLA_EMAIL_AFTER_PAYMENT FAIL (LAB)'; exit 1 }
        $labMutants = @(
            @{ Id = 'D1_NO_WEB_FILTER'; Old = "d.OrigineOrdine='WEB' AND "; New = '' },
            @{ Id = 'D2_NOT_ONLY_PAID'; Old = 'COALESCE(d.Pagato,0)=1 AND '; New = '' }
        )
        foreach ($mu in $labMutants) {
            if (-not $files.policy.Contains($mu.Old)) { Write-Host ('  MUTANT_NOT_APPLICABLE ' + $mu.Id); $bad++; continue }
            $r = Invoke-Lab ($files.policy.Replace($mu.Old, $mu.New))
            if ($r -match 'COMPILE_ERROR|LAB_BUSY' -or $r -match 'FAIL=0') { Write-Host ('  MUTANT_SURVIVED ' + $mu.Id + ' ' + $r); $bad++ }
        }
        if ($bad -gt 0) { Write-Host 'BANCASELLA_EMAIL_AFTER_PAYMENT FAIL (mutanti LAB)'; exit 1 }
        $labNote = ([regex]::Match($result, 'EMAIL_AFTER_PAYMENT_LAB CHECKS=\d+ FAIL=0')).Value + ', 2 mutazioni sul LAB'
    }
}
Write-Host ('BANCASELLA_EMAIL_AFTER_PAYMENT PASS (' + $mutants.Count + ' mutanti; ' + $labNote + ')')
exit 0
