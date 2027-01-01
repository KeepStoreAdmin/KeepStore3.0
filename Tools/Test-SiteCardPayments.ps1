[CmdletBinding()]
param([switch]$SkipMutations)

# SITE-CARD-PAYMENTS-1A. Ordine con carta nato prima del pagamento: importo uguale al documento, doppio invio, notifica della banca, avvisi al negozio.
# Compila il codice vero (App_Code, pagina di notifica e i pezzi di ordine.aspx.vb) con una banca finta e un MySQL privato e temporaneo. Nessun LAB, nessuna rete.
# Le mutazioni rimettono ogni difetto e devono diventare rosse. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'KeepStorePrivateMySql.ps1')
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-card-payments-' + [Guid]::NewGuid().ToString('N'))
$db = 'prova_carta'
function Read-Lf([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel)).Replace("`r`n", "`n") }
function Cut([string]$text, [string]$start, [string]$end, [switch]$WithEnd) {
    $i = $text.IndexOf($start); if ($i -lt 0) { throw "pezzo non trovato: $start" }
    $j = $text.IndexOf($end, $i + $start.Length); if ($j -lt 0) { throw "fine non trovata: $end" }
    if ($WithEnd) { $j += $end.Length }
    return $text.Substring($i, $j - $i) + "`n"
}

$stub = @'
Imports System
Imports System.Net
Imports System.Web
Imports System.Data
Imports System.Configuration
Imports System.Globalization
Imports Microsoft.VisualBasic
Imports MySql.Data.MySqlClient
Public Class OrderTail
    Public Session As New SessionBag()
    Public PagamentoOnLine As Integer = 3, FailAfterCommit As Boolean
    Public Shared Completed As OrderDurableIdempotencyRecord
    Private outcome As String = "", redirect As String = "", retired As Boolean
    Const PAYMENT_ONLINE_PAYPAL As Integer = 2
    Const Tls12 As SecurityProtocolType = CType(3072, SecurityProtocolType)
    Class FakeRequest
        Public UserHostAddress As String = "127.0.0.1"
    End Class
    Private Request As New FakeRequest()
    Class PayPalWebLaunchContext
        Public Shared Last As String = ""
        Shared Sub Issue(c As HttpContext, id As Integer, owner As OrderStorefrontIdentity, r As String, Optional channel As String = "PAYPAL", Optional amount As Decimal = 0D)
            Last = channel & " " & id.ToString() & " " & amount.ToString("0.00", CultureInfo.InvariantCulture)
        End Sub
    End Class
    Class OrderDurableIdempotencyService
        Shared Function TryReadCompleted(c As MySqlConnection, r As String, login As Long, company As Integer) As OrderDurableIdempotencyRecord
            Return Completed
        End Function
        Shared Function RecordRetryRequired(c As MySqlConnection, r As String, login As Long, company As Integer, tipo As Integer, f As String) As Boolean
            Return True
        End Function
        Shared Sub Complete(c As MySqlConnection, t As MySqlTransaction, r As String, login As Long, company As Integer, tipo As Integer, f As String, number As Long, id As Integer)
            Completed = New OrderDurableIdempotencyRecord() With {.Status = OrderDurableClaimStatus.CompletedReplay, .DocumentiId = id, .DocumentoMemorizzato = number}
        End Sub
    End Class
    Class CheckoutFailureRecoveryService
        Public Shared Retired As Boolean
        Shared Sub TracePhase(c As HttpContext, r As String, p As String, s As String, Optional ex As Exception = Nothing)
        End Sub
        Shared Sub RetireRequest(c As HttpContext, r As String)
            Retired = True
        End Sub
    End Class
    Class PayFirstStub
        Public AttemptKey As String = ""
    End Class
    Sub LogDurableCheckoutFailure(ex As Exception, phase As String)
    End Sub
    Sub SafeRedirect(url As String)
        redirect = url
    End Sub
    Sub RedirectToPayFirstFinish(i As OrderStorefrontIdentity, k As String)
    End Sub
    Sub RedirectToOrderConfirmation(r As String, i As OrderStorefrontIdentity)
        outcome = "conferma"
    End Sub
    Sub ReturnToCartWithReviewMessage(message As String)
        outcome = "carrello" & If(CheckoutFailureRecoveryService.Retired, " annullato", "")
    End Sub
    Function GetSessionInt(key As String, value As Integer) As Integer
        Return value
    End Function
    Public Function Describe() As String
        If redirect = "" Then Return outcome
        If redirect.StartsWith("/paypalcheckout.aspx?id=") Then Return "paypal " & redirect.Substring(24) & " contesto " & PayPalWebLaunchContext.Last
        Dim q As System.Collections.Specialized.NameValueCollection = HttpUtility.ParseQueryString(redirect.Substring(redirect.IndexOf("?"c) + 1))
        Dim c As String() = PayPalWebLaunchContext.Last.Split(" "c)
        Return outcome & "banca " & q("iddocumento") & " " & q("amount") & " " & q("shopTransactionId") & " contesto " & If(c(0) = "SELLA" AndAlso c(1) = q("iddocumento"), c(2), "assente")
    End Function
    Public Sub Again(userId As Long)
        PayPalWebLaunchContext.Last = "nessuno"
        RedirectAfterCommit("r", New OrderStorefrontIdentity() With {.CompanyId = 1, .LoginId = 5, .UtentiId = userId}, False)
    End Sub
    Public Sub Place(NumDoc As Long, id As Integer, draftTotal As Decimal, conn As MySqlConnection)
        Dim payFirst As Boolean = False, commitCompleted As Boolean = False, payAttempt As New PayFirstStub()
        Dim checkoutRequestId As String = "r", payloadFingerprint As String = "f", LoginId As Long = 5, TipoDoc As Integer = 4
        Dim orderIdentity As New OrderStorefrontIdentity() With {.CompanyId = 1, .LoginId = 5, .UtentiId = 5}
        Dim checkoutDraft As New CheckoutDraftState() With {.Total = draftTotal}
        Dim documentTotal As Decimal = 0D, documentYear As Integer = DateTime.Now.Year
        PayPalWebLaunchContext.Last = "nessuno"
        Dim trns As MySqlTransaction = conn.BeginTransaction(IsolationLevel.Serializable)
        Try
@@TRANSACTION@@
            trns.Commit()
            commitCompleted = True
            If FailAfterCommit Then Throw New InvalidOperationException("prova")
@@TAIL@@
        Catch ex As Exception
@@CATCH@@
            Throw
        End Try
    End Sub
@@ROUTINES@@
End Class
'@

function Build-Tail([string]$order) {
    $a = $order.IndexOf("                ' Coupon flow`n"); $b = $order.IndexOf("            Catch ex As Exception`n", $a)
    $transaction = Cut $order "                ' SITE-CARD-PAYMENTS-1A: la carta incassa" 'TipoDoc, payloadFingerprint, NumDoc, id)' -WithEnd
    $catch = Cut $order.Substring($b) "                If commitCompleted Then`n" "                    Return`n                End If`n" -WithEnd
    $routines = ''
    foreach ($s in 'Private Sub RedirectAfterCommit(', '    Private Sub set_check_documento_pie(', '    Private Sub set_porto_spedizione(') { $routines += Cut $order $s 'End Sub' -WithEnd }
    foreach ($s in 'Private Function TryLaunchPaymentForCompletedOrder(', 'Private Function BuildCardLaunchUrl(', '    Private Function ReadDocumentTotal(') { $routines += Cut $order $s 'End Function' -WithEnd }
    return $stub.Replace('@@TRANSACTION@@', $transaction).Replace('@@TAIL@@', $order.Substring($a, $b - $a)).Replace('@@CATCH@@', $catch).Replace('@@ROUTINES@@', $routines)
}

$references = @(); $redirects = ''
foreach ($dll in @(Get-ChildItem -LiteralPath (Join-Path $root 'Bin') -Filter *.dll)) {
    try { $n = [Reflection.AssemblyName]::GetAssemblyName($dll.FullName) } catch { continue }
    $references += '/r:"' + $dll.FullName + '"'
    $token = [BitConverter]::ToString($n.GetPublicKeyToken()).Replace('-', '').ToLowerInvariant()
    if ($token -and $dll.Name -ne 'MySql.Data.dll') { $redirects += '<dependentAssembly><assemblyIdentity name="' + $n.Name + '" publicKeyToken="' + $token + '"/><bindingRedirect oldVersion="0.0.0.0-' + $n.Version + '" newVersion="' + $n.Version + '"/></dependentAssembly>' }
}
$framework = 'System', 'System.Data', 'System.Configuration', 'System.Web', 'System.Web.Extensions', 'System.Drawing', 'System.Xml', 'System.Xml.Linq', 'System.Core', 'System.Runtime.Serialization', 'System.Security', 'System.Net.Http', 'System.ComponentModel.DataAnnotations' | ForEach-Object { '/r:' + $_ + '.dll' }

# Sorgenti di una variante: le mutazioni cambiano un solo punto, che deve esistere una volta sola.
function Start-Compile([string]$id, [string]$file, [string]$old, [string]$new) {
    $dir = Join-Path $work $id
    $null = New-Item -ItemType Directory -Path $dir -Force
    $text = @{}
    foreach ($f in 'ordine.aspx.vb', 'BancaSella/comunication.aspx.vb', 'BancaSella/responseClient.aspx.vb', 'App_Code/BancaSellaCallback.vb') { $text[$f] = Read-Lf $f }
    if ($file) {
        if (([regex]::Matches($text[$file], [regex]::Escape($old))).Count -ne 1) { throw "mutazione ${id}: punto non univoco" }
        $text[$file] = $text[$file].Replace($old, $new)
    }
    [IO.File]::WriteAllText((Join-Path $dir 'tail.vb'), (Build-Tail $text['ordine.aspx.vb']))
    [IO.File]::WriteAllText((Join-Path $dir 'page.vb'), $text['BancaSella/comunication.aspx.vb'].Replace('Handles form1.Load', ''))
    [IO.File]::WriteAllText((Join-Path $dir 'return.vb'), $text['BancaSella/responseClient.aspx.vb'].Replace('Handles Me.Load', '').Replace('Context.ApplicationInstance.CompleteRequest()', ''))
    [IO.File]::WriteAllText((Join-Path $dir 'callback.vb'), $text['App_Code/BancaSellaCallback.vb'])
    $sources = @(Get-ChildItem -LiteralPath (Join-Path $root 'App_Code') -Filter *.vb -File | Where-Object { $_.Name -ne 'BancaSellaCallback.vb' } | ForEach-Object { '"' + $_.FullName + '"' })
    $list = @('/nologo', '/target:exe', '/optioninfer+', '/main:SiteCardPayments', ('/out:"' + (Join-Path $dir 'p.exe') + '"'), '/imports:System,System.Web,System.Collections.Generic,System.Configuration,Microsoft.VisualBasic') + $framework + $references +
        @('"' + (Join-Path $PSScriptRoot 'SiteCardPaymentsHarness.vb') + '"') + @('tail.vb', 'page.vb', 'return.vb', 'callback.vb' | ForEach-Object { '"' + (Join-Path $dir $_) + '"' }) + $sources
    [IO.File]::WriteAllLines((Join-Path $dir 'list.rsp'), [string[]]$list)
    $config = '<configuration><connectionStrings><clear/><add name="EntropicConnectionString" connectionString="x"/></connectionStrings><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
        '<probing privatePath="."/>' + $redirects + '</assemblyBinding></runtime></configuration>'
    [IO.File]::WriteAllText((Join-Path $dir 'p.exe.config'), $config)
    Copy-Item (Join-Path $root 'Bin\*.dll') $dir
    $i = New-Object Diagnostics.ProcessStartInfo
    $i.FileName = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'; $i.Arguments = '/noconfig @"' + (Join-Path $dir 'list.rsp') + '"'
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true
    $p = [Diagnostics.Process]::Start($i)
    return @{ Id = $id; Dir = $dir; Process = $p; Output = $p.StandardOutput.ReadToEndAsync() }
}
function Invoke-Variant($c) {
    $c.Process.WaitForExit()
    if ($c.Process.ExitCode -ne 0) { throw ('compilazione ' + $c.Id + ': ' + (($c.Output.Result -split "`n" | Where-Object { $_ -match 'error' } | Select-Object -First 8) -join "`n")) }
    $ErrorActionPreference = 'Continue'
    $lines = @(& (Join-Path $c.Dir 'p.exe') $script:PmPipe $db 2>&1 | ForEach-Object { [string]$_ })
    return @{ Exit = $LASTEXITCODE; Lines = $lines }
}

$schema = @'
CREATE TABLE documenti (id INT PRIMARY KEY, AziendeId INT, UtentiId INT, TipoDocumentiId INT, NDocumento INT, DataDocumento DATE, PagamentiTipoId INT, Pagato INT, StatiId INT, StatoPagamentoWeb INT, DataStatoPagamentoWeb DATETIME, UltimoEsitoPagamentoWeb VARCHAR(255), OrigineOrdine VARCHAR(20), Ordine_Web INT);
CREATE TABLE aziende (id INT PRIMARY KEY, URL1 VARCHAR(100), URL2 VARCHAR(100), email VARCHAR(100));
INSERT INTO aziende VALUES (1,'prova.test','',''),(2,'altro.test','','');
CREATE TABLE documentipie (id INT AUTO_INCREMENT PRIMARY KEY, DocumentiId INT, TotaleDocumento DOUBLE, CausaliPortoId INT, KEY (DocumentiId));
CREATE TABLE documentiplus (id INT AUTO_INCREMENT PRIMARY KEY, DocumentiId INT, Assicurazione INT, Spedizione INT, Pagamento INT, KEY (DocumentiId));
CREATE TABLE pagamentitipo (id INT PRIMARY KEY, OnLine INT, PermettiPagamentoSuccessivo INT);
CREATE TABLE tipodocumenti (id INT PRIMARY KEY, Web INT, Abilitato INT, ImpegnaQnt INT);
CREATE TABLE bancasella_impostazioni_azienda (id INT AUTO_INCREMENT PRIMARY KEY, AziendeId INT, PagamentiTipoId INT, shopLogin VARCHAR(50), Attivo INT);
CREATE TABLE bancasella_ordini_pagati (id INT AUTO_INCREMENT PRIMARY KEY, DocumentiId INT, numeroDocumento VARCHAR(20), codiceAutorizzazione VARCHAR(50), UNIQUE KEY (DocumentiId, codiceAutorizzazione));
CREATE TABLE bancasella_tentativi (id INT AUTO_INCREMENT PRIMARY KEY, DocumentiId INT, AziendeId INT, UtentiId INT, ShopLogin VARCHAR(20), Importo DECIMAL(15,2), Valuta VARCHAR(3), Stato VARCHAR(12), CodiceAutorizzazione VARCHAR(50), DataAvvio DATETIME DEFAULT CURRENT_TIMESTAMP, DataEsito DATETIME);
CREATE TABLE bancasella_log (idLog INT AUTO_INCREMENT PRIMARY KEY, Ip VARCHAR(20), Log VARCHAR(1000), XML TEXT);
CREATE TABLE paypal_checkout_transazioni (Id INT AUTO_INCREMENT PRIMARY KEY, DocumentiId INT, TentativoNo INT, CurrentSlot INT, AziendeId INT, PagamentiTipoId INT, PayPalAccountId INT, PayPalOrderId VARCHAR(50), PayPalCaptureId VARCHAR(50), Stato VARCHAR(20), Importo DECIMAL(15,2), Valuta VARCHAR(3), PayeeEmail VARCHAR(50), MerchantId VARCHAR(50), CreateRequestId VARCHAR(50), CaptureRequestId VARCHAR(50));
CREATE TABLE paypal_checkout_tentativi (DocumentiId INT);
'@

$O = 'ordine.aspx.vb'; $S = 'BancaSella/comunication.aspx.vb'; $K = 'App_Code/BancaSellaCallback.vb'; $R = 'BancaSella/responseClient.aspx.vb'
$mutants = @(
    @{ Id = 'M01_INDIRIZZO_ALTERATO'; File = $O; Old = '"&amount=" & HttpUtility.UrlEncode(amount.ToString('; New = '"&amount=" & HttpUtility.UrlEncode((amount + 2.2D).ToString(' },
    @{ Id = 'M02_CONTESTO_ALTERATO'; File = $O; Old = 'requestId, "SELLA", amount)'; New = 'requestId, "SELLA", amount + 2.2D)' },
    @{ Id = 'M03_TOTALE_NON_CONFRONTATO'; File = $O; Old = 'documentTotal <> Math.Round(checkoutDraft.Total, 2, MidpointRounding.AwayFromZero) Then'; New = 'False Then' },
    @{ Id = 'M04_DOPPIO_INVIO_SOLO_CONFERMA'; File = $O; Old = 'ElseIf TryLaunchPaymentForCompletedOrder(requestId, identity) Then'; New = 'ElseIf False Then' },
    @{ Id = 'M05_DOPPIO_INVIO_SENZA_REGOLE'; File = $O; Old = 'If Not InternalOrderRemotePaymentPolicy.CanPayNow(facts, True, True) Then Return False'; New = '' },
    @{ Id = 'M06_DATABASE_ASSENTE_200'; File = $S; Old = 'BancaSellaCallback.LoginIsConfigured('; New = 'BancaSellaCallback.IsKnownLogin(' },
    @{ Id = 'M07_ERRORE_200'; File = $S; Old = "            Response.StatusCode = 500`n"; New = '' },
    @{ Id = 'M08_RISPOSTA_VUOTA_200'; File = $S; Old = 'If Not BancaSellaCallback.HasPaymentData(fields) Then'; New = 'If False Then' },
    @{ Id = 'M09_IMPORTO_DIVERSO_PAGATO'; File = $K; Old = 'ElseIf amountDiffers OrElse Not amountRead Then'; New = 'ElseIf Not amountRead Then' },
    @{ Id = 'M10_AVVISO_RIPETUTO'; File = $K; Old = 'If Convert.ToInt64(check.ExecuteScalar(), CultureInfo.InvariantCulture) > 0L Then Return False'; New = 'If Convert.ToInt64(check.ExecuteScalar(), CultureInfo.InvariantCulture) > 0L Then Return True' },
    @{ Id = 'M12_AVVISO_NON_COLLEGATO_RIPETUTO'; File = $K; Old = 'If String.IsNullOrEmpty(key) Then Return False'; New = 'If True Then Return False' },
    @{ Id = 'M13_PAYPAL_SOLO_CONFERMA'; File = $O; Old = ' AndAlso facts.OnlineMethod <> PAYMENT_ONLINE_PAYPAL)'; New = ')' },
    @{ Id = 'M20_PAYPAL_ALTRO_TENTATIVO'; File = $O; Old = 'If open.Exists AndAlso (open.TentativoNo <> 1 OrElse '; New = 'If open.Exists AndAlso (' },
    @{ Id = 'M21_PAYPAL_ANNULLATO'; File = $O; Old = '(open.Stato <> "CREATING" AndAlso open.Stato <> "CREATED")'; New = 'False' },
    @{ Id = 'M14_RITORNO_NON_REGISTRATO'; File = $R; Old = 'If paid AndAlso parsed AndAlso Not isCoupon Then RecordReturn('; New = 'If False Then RecordReturn(' },
    @{ Id = 'M15_RITORNO_SENZA_TENTATIVO'; File = $K; Old = 'If customerReturn AndAlso Not (facts.AttemptFound AndAlso facts.AttemptShopMatches AndAlso '; New = 'If customerReturn AndAlso Not (' },
    @{ Id = 'M16_ANNULLATO_PAGATO'; File = $K; Old = 'ElseIf facts.Cancelled Then'; New = 'ElseIf False Then' },
    @{ Id = 'M17_IMPORTO_ILLEGGIBILE_PAGATO'; File = $K; Old = 'ElseIf amountDiffers OrElse Not amountRead Then'; New = 'ElseIf amountDiffers Then' },
    @{ Id = 'M18_RIFIUTO_DAL_RITORNO'; File = $K; Old = 'AndAlso String.Equals(If(fields.TransactionResult, String.Empty).Trim(), "OK", StringComparison.OrdinalIgnoreCase)) Then'; New = ') Then' },
    @{ Id = 'M19_ERRORE_FERMA_IL_CLIENTE'; File = $R; Old = '"Errore ritorno non registrato -> " & ex.GetType().Name & ": " & BancaSellaCallback.SanitizeOutcome(ex.Message))'; New = '"x") : Throw' },
    @{ Id = 'M11_ARROTONDAMENTO_AL_PARI'; File = $O; Old = 'Return Math.Round(Convert.ToDecimal(value, CultureInfo.InvariantCulture), 2, MidpointRounding.AwayFromZero)'; New = 'Return Math.Round(Convert.ToDecimal(value, CultureInfo.InvariantCulture), 2)' }
)

$failed = 0; $stop = ''
# L'invio vero non si prova qui: si controlla che la pagina guardi il registro prima di spedire e lo scriva solo dopo un invio riuscito.
$mail = Read-Lf 'App_Code/BancaSellaPayFirstEmail.vb'
if ($mail -notmatch '(?s)NoticeAlreadySent\(connectionString, noticeKey\) Then Return.*?Dim sent As Boolean = DeliverShopNotice\(.*?If sent AndAlso noticeKey\.Length > 0 Then BancaSellaCallback\.WriteLog') { $failed++; Write-Host 'FAIL S1 avviso non collegato: registro prima e dopo l''invio' }
try {
    $null = New-Item -ItemType Directory -Path $work
    $base = Start-Compile 'base' '' '' ''
    Start-PrivateMySql -Database $db
    $made = Invoke-PrivateSql $schema -Write
    if ($made -notmatch 'client exit=0') { throw ('schema: ' + $made) }
    $r = Invoke-Variant $base
    $r.Lines | ForEach-Object { Write-Host $_ }
    if ($r.Exit -ne 0) { $failed++ }
    elseif (-not $SkipMutations) {
        for ($i = 0; $i -lt $mutants.Count; $i += 4) {
            $group = @($mutants[$i..([Math]::Min($i + 3, $mutants.Count - 1))] | ForEach-Object { Start-Compile $_.Id $_.File $_.Old $_.New })
            foreach ($c in $group) {
                $m = Invoke-Variant $c
                $red = @($m.Lines | Where-Object { $_ -match '^FAIL ' })
                if ($red.Count -gt 0) { Write-Host ('PASS mutazione ' + $c.Id + ' (' + ($red[0] -split ' ')[1] + ')') } else { $failed++; Write-Host ('FAIL mutazione ' + $c.Id + ' non rilevata') }
                Remove-Item -LiteralPath $c.Dir -Recurse -Force
            }
        }
    }
} finally {
    $stop = Stop-PrivateMySql
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($stop) { $failed++; Write-Host ('FAIL chiusura del MySQL privato: ' + $stop) }
Write-Host ('RESULT=' + $(if ($failed -eq 0) { 'PASS' } else { 'FAIL' }))
exit $(if ($failed -eq 0) { 0 } else { 1 })
