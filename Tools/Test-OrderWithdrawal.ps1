[CmdletBinding()]
param([switch]$SkipMutants)

# ORDER-WITHDRAWAL-ONLINE-1A. Recesso online: classi vere (KeepStoreWithdrawal, KeepStoreWithdrawalEmail, OrderStorefrontContext, KeepStoreEmailTemplate)
# e script veri di docs/RECESSO_DB_SCRIPTS.md su un MySQL privato e temporaneo (KeepStorePrivateMySql.ps1), mai sul LAB condiviso. Servizio di posta vero, spedizione finta.
# Due aziende, piu clienti, due connessioni che si fermano davvero sullo stesso ordine. Mutanti sulla classe. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'KeepStorePrivateMySql.ps1')
$fails = New-Object 'System.Collections.Generic.List[string]'
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fails.Add($name) } }
$dll = Join-Path $root 'Bin\MySql.Data.dll'
$docPath = Join-Path $root 'docs\RECESSO_DB_SCRIPTS.md'
$sources = @('KeepStoreWithdrawal.vb', 'KeepStoreWithdrawalText.vb', 'KeepStoreWithdrawalEmail.vb', 'KeepStoreWithdrawalStateEmail.vb', 'KeepStoreSiteSettings.vb', 'OrderStorefrontContext.vb', 'KeepStoreEmailTemplate.vb', 'TenantEmailTransportContracts.vb', 'StorefrontCanonicalHostPolicy.vb', 'TenantEmailDeliveryService.vb', 'KeepStoreTestIsolation.vb')
foreach ($p in @($sources | ForEach-Object { Join-Path $root ('App_Code\' + $_) }) + @($docPath, $dll)) { if (-not (Test-Path -LiteralPath $p)) { Write-Host ('RECESSO FAIL: assente ' + (Split-Path -Leaf $p)); exit 1 } }
$doc = [IO.File]::ReadAllText($docPath, $utf8) -replace "`r`n", "`n"
$stateDoc = [IO.File]::ReadAllText((Join-Path $root 'docs\RECESSO_EMAIL_STATI_DB_SCRIPTS.md'), $utf8) -replace "`r`n", "`n"
$class = [IO.File]::ReadAllText((Join-Path $root 'App_Code\KeepStoreWithdrawal.vb'), $utf8)

$harness = @'
Imports System
Imports System.Collections.Generic
Imports System.Threading
Imports System.Web
Imports MySql.Data.MySqlClient
Public Class StorefrontSeoTenantContext
    Public Shared Function ConfiguredDatabaseScopeKey() As String
        Return "prova"
    End Function
End Class
Public Class CartStorefrontOwnerScope
    Public DatabaseScopeKey As String
    Public CompanyId, LoginId, Listino As Integer
    Public IsAuthenticated As Boolean
End Class
Public Class CartStorefrontOwnerContext
    Public Shared Function Resolve(c As HttpContext) As CartStorefrontOwnerScope
        Return Nothing
    End Function
End Class
Public Class OrderDurableIdempotencyService
    Public Shared Function ComputePayloadFingerprint(ParamArray p() As Object) As String
        Return ""
    End Function
End Class
Public Module KeepStoreLog
    Public Sub Info(a As String, m As String, Optional c As HttpContext = Nothing)
    End Sub
    Public Sub [Error](a As String, m As String, ex As Exception, Optional c As HttpContext = Nothing)
        Console.WriteLine("LOG " & m)
    End Sub
End Module
' ORDER-WITHDRAWAL-REAL-FACADE-TEST-1A: il servizio di posta e quello vero (TenantEmailDeliveryService.vb), solo la spedizione e finta.
' MailKitEmailTransport qui non sa spedire: se la prova lo usasse si fermerebbe.
Public Class MailKitEmailTransport
    Implements IEmailTransport
    Public Overridable Function Deliver(r As EmailTransportRequest) As EmailDeliveryResult Implements IEmailTransport.Deliver
        Throw New InvalidOperationException("spedizione vera vietata nella prova")
    End Function
    Public Function VerifyConnection(a As String, b As Integer, c As String, d As String) As EmailConnectionVerificationResult Implements IEmailTransport.VerifyConnection
        Throw New InvalidOperationException()
    End Function
End Class
Public Class FakeTransport
    Inherits MailKitEmailTransport
    Public Overrides Function Deliver(r As EmailTransportRequest) As EmailDeliveryResult
        SyncLock Mailbox.Sent
            Mailbox.Mimes.Add(String.Join(",", New List(Of MimeKit.MailboxAddress)(r.Message.To.Mailboxes).ConvertAll(Function(x) x.Address).ToArray()) & "|" & r.PrimaryRecipientFromProfileReplyTo & "|" & r.Message.Subject & "|" & If(r.Message.HtmlBody, "") & "|" & If(r.Message.TextBody, ""))
        End SyncLock
        Return New EmailDeliveryResult() With {.Status = If(Mailbox.Fail, EmailTransportOperationStatus.Failed, EmailTransportOperationStatus.Succeeded), .Code = If(Mailbox.Code, "FINTA"), .Phase = If(Mailbox.Phase, "connect")}
    End Function
End Class
Public Class Mailbox
    Implements ITenantEmailDeliveryService
    Public Shared Sent As New List(Of TenantEmailDeliveryRequest)()
    Public Shared Mimes As New List(Of String)()
    Public Shared Refused As New List(Of String)()
    Public Shared Fail As Boolean
    Public Shared Phase, Code As String
    Public Function Deliver(r As TenantEmailDeliveryRequest) As EmailDeliveryResult Implements ITenantEmailDeliveryService.Deliver
        Dim result As EmailDeliveryResult = New TenantEmailDeliveryService(New FakeTransport(), "sintetica").Deliver(r)
        SyncLock Sent
            Sent.Add(r)
            If result.Status = EmailTransportOperationStatus.Rejected Then Refused.Add(result.Code)
        End SyncLock
        Return result
    End Function
End Class
Module Harness
    Dim Now0 As New DateTime(2026, 12, 26, 9, 30, 15, DateTimeKind.Utc)
    Function Broken() As List(Of KeepStoreEmailProductLine)
        Throw New InvalidOperationException()
    End Function
    Sub Say(name As String, ok As Boolean)
        Console.WriteLine(If(ok, "ok|", "NO|") & name)
    End Sub
    Function Who(company As Integer, login As Long, utente As Long) As OrderStorefrontIdentity
        Return New OrderStorefrontIdentity() With {.DatabaseScopeKey = "prova", .CompanyId = company, .LoginId = login, .UtentiId = utente, .PriceListId = 1}
    End Function
    Function Req(doc As Integer, ParamArray pairs() As Integer) As WithdrawalRequest
        Dim r As New WithdrawalRequest() With {.RequestKey = KeepStoreWithdrawal.NewRequestKey(), .CustomerName = "Mario <b>Rossi</b>", .Email = "uno@negozio.test", .Reason = "<script>x</script>", .DocumentId = doc}
        For i As Integer = 0 To pairs.Length - 1 Step 2
            r.Quantities(pairs(i)) = pairs(i + 1)
        Next
        Return r
    End Function
    Function Open(number As String, year As Integer, email As String) As WithdrawalRequest
        Return New WithdrawalRequest() With {.RequestKey = KeepStoreWithdrawal.NewRequestKey(), .CustomerName = "Anna", .Email = email, .OrderNumber = number, .OrderYear = year, .ProductsText = "tutto l'ordine"}
    End Function
    Function Val(c As MySqlConnection, sql As String) As String
        Using k As New MySqlCommand(sql, c)
            Return Convert.ToString(k.ExecuteScalar(), System.Globalization.CultureInfo.InvariantCulture)
        End Using
    End Function
    Function Rows(c As MySqlConnection) As String
        Return Val(c, "SELECT CONCAT((SELECT COUNT(*) FROM recessi), '/', (SELECT COUNT(*) FROM recessi_righe))")
    End Function
    ' la pipe puo essere occupata quando piu prove si collegano insieme: si riprova, senza toccare la classe
    Function Conn() As MySqlConnection
        For i As Integer = 1 To 40
            Try
                Return KeepStoreWithdrawal.OpenConfigured()
            Catch ex As MySqlException
                Thread.Sleep(100)
            End Try
        Next
        Return KeepStoreWithdrawal.OpenConfigured()
    End Function
    ' ORDER-WITHDRAWAL-STATE-EMAIL-1A: riga nuova col suo stato, poi una chiamata come la fa il gestionale.
    Function Put(c As MySqlConnection, n As Integer, sets As String) As String
        Dim ref As String = "R-STATE-" & n.ToString("00000")
        Val(c, "INSERT INTO recessi (AziendeId, ChiaveRichiesta, Riferimento, Origine, DocumentiId, UtentiId, NumeroOrdine, AnnoOrdine, Nome, EmailRicevuta, Motivo, TestoRicevuta, NoteNegozio, DataTrasmissione, DataTrasmissioneUtc, RicevutaStato, AvvisoStato) " &
               "VALUES (1, MD5('" & ref & "'), '" & ref & "', 1, 1001, 101, '5', 2026, 'ZZNOME', 'Uno@negozio.test', 'ZZMOTIVO', 'ZZTESTO', 'ZZNOTA', '2026-10-01 10:00:00', '2026-10-01 09:00:00', 1, 1); UPDATE recessi SET " & sets & " WHERE Riferimento = '" & ref & "'")
        Return ref
    End Function
    Function Go(c As MySqlConnection, ref As String, Optional company As Integer = 1) As String
        Dim n As Integer = Mailbox.Mimes.Count
        Dim outcome As String = KeepStoreWithdrawalStateEmail.Execute(c, company, ref, New KeepStoreEmailBrandInfo() With {.CompanyName = "Uno"}, New Mailbox(), Now0)
        Return outcome & "|" & (Mailbox.Mimes.Count - n) & "|" & Val(c, "SELECT CONCAT(ArrivoEmailStato, RimborsoEmailStato) FROM recessi WHERE Riferimento = '" & ref & "'")
    End Function
    Function States(c As MySqlConnection) As Integer
        Const Arrived As String = "StatoId = 2, DataPaccoArrivato = '2026-12-27', ArrivoEmailStato = 0"
        Const Refunded As String = "StatoId = 3, DataPaccoArrivato = '2026-12-20', DataRimborso = '2026-12-28', Importo = 1234.5, RimborsoEmailStato = 0"
        Dim a As String = Go(c, Put(c, 1, Arrived))
        Dim mail As String = Mailbox.Mimes(Mailbox.Mimes.Count - 1)
        Say("stato arrivo: parte una volta al cliente giusto", a = "inviata|1|13" AndAlso mail.StartsWith("Uno@negozio.test|False|Pacco ricevuto: reso R-STATE-00001|") AndAlso mail.Contains("27/12/2026") AndAlso mail.Contains("n. 5 del 2026") AndAlso Not mail.ToLowerInvariant().Contains("rimbors"))
        Say("stato arrivo: niente dati riservati", Not mail.Contains("ZZ"))
        Say("stato arrivo: la seconda chiamata non spedisce", Go(c, "R-STATE-00001") = "niente|0|13")
        a = Go(c, Put(c, 2, Refunded))
        mail = Mailbox.Mimes(Mailbox.Mimes.Count - 1)
        Say("stato rimborso: data e importo registrati, nessuna promessa", a = "inviata|1|31" AndAlso mail.Contains("|Rimborso registrato: reso R-STATE-00002|") AndAlso mail.Contains("28/12/2026") AndAlso mail.Contains("1.234,50 euro") AndAlso Not mail.Contains("stesso mezzo") AndAlso Not mail.Contains("ZZ") AndAlso Not mail.Contains("`"))
        For Each amount As String In New String() {"NULL", "0"}
            a = Go(c, Put(c, If(amount = "0", 3, 4), Refunded.Replace("1234.5", amount)))
            Say("stato rimborso senza importo (" & amount & "): non lo scrive", a = "inviata|1|31" AndAlso Not Mailbox.Mimes(Mailbox.Mimes.Count - 1).Contains("Importo"))
        Next
        Say("stato rimborso: vale anche da chiuso", Go(c, Put(c, 5, Refunded.Replace("StatoId = 3", "StatoId = 4"))) = "inviata|1|31")
        Say("stato rimborso: passa prima dell'arrivo", Go(c, Put(c, 6, Refunded & ", ArrivoEmailStato = 0")) = "inviata|1|01")
        Say("stato tornato indietro: non parte", Go(c, Put(c, 7, "StatoId = 1, ArrivoEmailStato = 0, RimborsoEmailStato = 0, DataRimborso = '2026-12-28'")) = "niente|0|00" AndAlso Go(c, Put(c, 8, "StatoId = 2, RimborsoEmailStato = 0, DataRimborso = '2026-12-28'")) = "niente|0|30")
        Say("stato rimborso senza data o con altro esito: non parte", Go(c, Put(c, 9, Refunded.Replace("'2026-12-28'", "NULL"))) = "niente|0|30" AndAlso Go(c, Put(c, 10, Refunded & ", EsitoId = 3")) = "niente|0|30")
        Say("stato non previsto: non parte", Go(c, Put(c, 11, "StatoId = 2")) = "niente|0|33")
        Say("stato: altra azienda, riferimento sconosciuto o malformato, stessa risposta", Go(c, Put(c, 12, Arrived), 2) = "niente|0|03" AndAlso Go(c, "R-ZZZZZ-ZZZZZ") = "niente|0|" AndAlso Go(c, "R-STATE-00012 ") = "niente|0|03" AndAlso Go(c, "") = "niente|0|")
        Say("stato: mai un reso al banco", Go(c, Put(c, 13, Arrived & ", Origine = 3")) = "niente|0|03")
        Say("stato, modulo senza accesso: solo con ordine collegato e stessa e-mail", Go(c, Put(c, 14, Arrived & ", Origine = 2, DocumentiId = NULL")) = "niente|0|03" AndAlso Go(c, Put(c, 15, Arrived & ", Origine = 2, DocumentiId = 1002")) = "niente|0|03" AndAlso Go(c, Put(c, 16, Arrived & ", Origine = 2, DocumentiId = 1003")) = "niente|0|03" AndAlso Go(c, Put(c, 17, Arrived & ", Origine = 2, DocumentiId = 1001")) = "inviata|1|13")
        Mailbox.Fail = True
        Say("stato, posta giu`: 2, nessun ritentativo da solo", Go(c, Put(c, 18, Arrived)) = "non_partita|1|23" AndAlso Go(c, "R-STATE-00018") = "niente|0|23")
        Mailbox.Phase = "message-send" : Mailbox.Code = "SMTP_TIMEOUT"
        Say("stato, attesa scaduta mentre spedisce: incerta, nessuna seconda e-mail", Go(c, Put(c, 19, Arrived)) = "incerta|1|43" AndAlso Go(c, "R-STATE-00019") = "niente|0|43")
        Mailbox.Code = "SMTP_COMMAND_REJECTED"
        Say("stato, rifiuto del server: non partita", Go(c, Put(c, 20, Arrived)) = "non_partita|1|23")
        Mailbox.Fail = False : Mailbox.Phase = Nothing : Mailbox.Code = Nothing
        Say("stato, indirizzo sbagliato: non partita", Go(c, Put(c, 21, Arrived & ", EmailRicevuta = 'due parole'")) = "non_partita|0|23")
        Dim both As String = Put(c, 22, Arrived), wins As Integer = 0, before As Integer = Mailbox.Mimes.Count
        Dim threads As New List(Of Thread)()
        For i As Integer = 1 To 6
            Dim t As New Thread(Sub()
                                    Using k As MySqlConnection = Conn()
                                        If KeepStoreWithdrawalStateEmail.Execute(k, 1, both, Nothing, New Mailbox(), Now0) = "inviata" Then Interlocked.Increment(wins)
                                    End Using
                                End Sub)
            threads.Add(t)
            t.Start()
        Next
        threads.ForEach(Sub(t) t.Join())
        Say("stato, sei chiamate insieme: una sola e-mail", wins = 1 AndAlso Mailbox.Mimes.Count = before + 1)
        Say("stato: le altre e-mail e i dati del reso non cambiano", Val(c, "SELECT COUNT(*) FROM recessi WHERE Riferimento LIKE 'R-STATE-%' AND (RicevutaStato <> 1 OR AvvisoStato <> 1 OR TestoRicevuta <> 'ZZTESTO')") = "0")
        Return 0
    End Function
    Function Main(args As String()) As Integer
        If args(0) = "attivo" Then
            Dim s As WithdrawalSettings = KeepStoreWithdrawal.LoadSettings(1)
            Console.Write("[" & KeepStoreWithdrawal.IsActive(1) & "|" & s.Active & "|" & s.CustomerPaysReturn & "|" & s.ReturnAddress & "|" & KeepStoreWithdrawal.IsActive(2) & "]")
            Return 0
        End If
        Dim one As OrderStorefrontIdentity = Who(1, 11, 101)
        Using c As MySqlConnection = Conn()
            If args(0) = "assenti" Then
                Say("tabelle assenti: recesso non registrato, detto con chiarezza", KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1001, 1, 1), Now0).Outcome = WithdrawalOutcome.Unavailable AndAlso KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", Open("5", 2026, "uno@negozio.test"), Now0).Outcome = WithdrawalOutcome.Unavailable)
                Return 0
            End If
            If args(0) = "senzacolonne" Then
                Say("stato: senza le colonne risponde non pronto", KeepStoreWithdrawalStateEmail.Execute(c, 1, "R-STATE-00001", Nothing, New Mailbox(), Now0) = "non_pronto")
                Return 0
            End If
            If args(0) = "stati" Then Return States(c)
            Dim before As String = Val(c, "SELECT GROUP_CONCAT(CONCAT_WS(':', id, StatiId, Piva) ORDER BY id) FROM documenti") & Val(c, "SELECT GROUP_CONCAT(CONCAT_WS(':', id, Qnt) ORDER BY id) FROM documentirighe")
            Dim o As WithdrawalOrder = KeepStoreWithdrawal.LoadOrder(c, one, 1001)
            Say("ordine del cliente: solo le righe prodotto", o IsNot Nothing AndAlso o.Lines.Count = 2 AndAlso o.Lines(0).Remaining = 3D AndAlso o.Number = 5)
            Say("elenco: solo gli ordini del sito, suoi e di questa azienda", KeepStoreWithdrawal.LoadOrders(c, one, 20).ConvertAll(Function(x) x.DocumentId).TrueForAll(Function(x) x = 1001 OrElse x = 1005 OrElse x = 1006) AndAlso KeepStoreWithdrawal.LoadOrders(c, one, 20).Count = 3)
            Say("ordine di un altro cliente, di un'altra azienda, non del sito, fattura: mai leggibile", KeepStoreWithdrawal.LoadOrder(c, one, 1002) Is Nothing AndAlso KeepStoreWithdrawal.LoadOrder(c, one, 1003) Is Nothing AndAlso KeepStoreWithdrawal.LoadOrder(c, one, 1004) Is Nothing AndAlso KeepStoreWithdrawal.LoadOrder(c, one, 1007) Is Nothing AndAlso KeepStoreWithdrawal.LoadOrder(c, one, 1008) Is Nothing)
            Say("ne registrabile", KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1002, 4, 1), Now0).Outcome = WithdrawalOutcome.OrderNotFound AndAlso KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1003, 5, 1), Now0).Outcome = WithdrawalOutcome.OrderNotFound AndAlso Rows(c) = "0/0")
            Say("riga di un altro ordine, riga descrittiva, quantita zero, nome vuoto, e-mail sbagliata: rifiutati", KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1001, 4, 1), Now0).Outcome = WithdrawalOutcome.Invalid AndAlso KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1001, 3, 1), Now0).Outcome = WithdrawalOutcome.Invalid AndAlso KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1001, 1, 0), Now0).Outcome = WithdrawalOutcome.Invalid AndAlso Bad(c, one, "", "a@b.it") AndAlso Bad(c, one, "Mario", "a@b.it,c@d.it") AndAlso Rows(c) = "0/0")
            Say("troppi pezzi: rifiutato", KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1001, 1, 4), Now0).Outcome = WithdrawalOutcome.QuantityExceeded AndAlso Rows(c) = "0/0")

            Dim r1 As WithdrawalRequest = Req(1001, 1, 2)
            Dim w As WithdrawalResult = KeepStoreWithdrawal.SaveForAccount(c, one, "Negozio Uno srl", r1, Now0)
            Say("recesso parziale salvato con data e ora italiana, numero ordine, prodotti", w.Outcome = WithdrawalOutcome.Saved AndAlso Rows(c) = "1/1" AndAlso w.Receipt.Text.Contains("26/12/2026 alle 10:30:15") AndAlso w.Receipt.Text.Contains("ordine n. 5 del 20/12/2026") AndAlso w.Receipt.Text.Contains("- 2 x Mouse (codice M1)") AndAlso w.Receipt.Text.Contains("Negozio Uno srl"))
            Say("ricevuta riletta identica, impronta giusta, segnalazione P.IVA", KeepStoreWithdrawal.LoadReceipt(c, 1, w.Receipt.Id).Text = w.Receipt.Text AndAlso Val(c, "SELECT ImprontaTesto = SHA2(TestoRicevuta, 256) FROM recessi") = "1" AndAlso w.Receipt.Warnings.Contains("partita IVA"))
            Say("ricevuta: non per altra azienda, non col riferimento di un altro cliente", KeepStoreWithdrawal.LoadReceipt(c, 2, w.Receipt.Id) Is Nothing AndAlso KeepStoreWithdrawal.LoadOwnedReceipt(c, Who(1, 12, 102), w.Receipt.Reference) Is Nothing AndAlso KeepStoreWithdrawal.LoadOwnedReceipt(c, one, w.Receipt.Reference) IsNot Nothing AndAlso KeepStoreWithdrawal.LoadForOrder(c, Who(1, 12, 102), 1001).Count = 0)
            Dim again As WithdrawalResult = KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", r1, Now0.AddMinutes(5))
            Say("stesso invio ripetuto: stessa ricevuta", again.Outcome = WithdrawalOutcome.AlreadySaved AndAlso again.Receipt.Reference = w.Receipt.Reference AndAlso again.Receipt.Text = w.Receipt.Text AndAlso Rows(c) = "1/1")
            Say("resta un pezzo solo", KeepStoreWithdrawal.LoadOrder(c, one, 1001).Lines(0).Remaining = 1D AndAlso KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1001, 1, 2), Now0).Outcome = WithdrawalOutcome.QuantityExceeded)

            ' motivi e resi al banco
            Dim listed As List(Of WithdrawalReason) = KeepStoreWithdrawal.LoadReasons(c, 1)
            Say("motivi: solo quelli accesi per il sito, in ordine, di questa azienda", listed.Count = 6 AndAlso listed(0).Label = "Ho cambiato idea" AndAlso listed(1).Label = "Non " & ChrW(232) & " come me lo aspettavo" AndAlso listed(4).ProductIssue AndAlso KeepStoreWithdrawal.LoadReasons(c, 2).Count = 7)
            Dim why As WithdrawalRequest = Open("77", 2026, "motivo@negozio.test")
            why.ReasonId = listed(4).Id
            why.Reason = "graffiato"
            Dim whyDone As WithdrawalResult = KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", why, Now0.AddHours(-3))
            Say("motivo scelto: copiato nel recesso e nella ricevuta, avviso di garanzia", whyDone.Receipt.Text.Contains("Difettoso o danneggiato - graffiato") AndAlso whyDone.Receipt.ProductIssue AndAlso Val(c, "SELECT CONCAT_WS('|', MotivoDescrizione, Motivo, RecessiMotiviId = " & why.ReasonId & ") FROM recessi WHERE NumeroOrdine = '77'") = "Difettoso o danneggiato|graffiato|1")
            Dim foreign As WithdrawalRequest = Open("78", 2026, "motivo@negozio.test")
            foreign.ReasonId = KeepStoreWithdrawal.LoadReasons(c, 2)(0).Id
            Dim other As WithdrawalRequest = Open("79", 2026, "motivo@negozio.test")
            other.ReasonId = KeepStoreWithdrawal.OtherReasonId
            Say("motivo di un'altra azienda scartato, altro motivo scritto, recesso mai fermato", KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", foreign, Now0.AddHours(-3)).Outcome = WithdrawalOutcome.Saved AndAlso KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", other, Now0.AddHours(-3)).Receipt.Text.Contains("Altro motivo") AndAlso Val(c, "SELECT CONCAT(SUM(MotivoDescrizione IS NULL), SUM(RecessiMotiviId IS NULL)) FROM recessi WHERE NumeroOrdine IN ('78', '79')") = "12")
            Val(c, "INSERT INTO recessi (AziendeId, ChiaveRichiesta, Riferimento, Origine, UtentiId, DocumentiId, DataTrasmissione, DataTrasmissioneUtc, RicevutaStato, AvvisoStato) VALUES (1, REPEAT('b', 32), 'B-1', 3, 101, 1006, NOW(), '2026-12-26 08:00:00', 3, 3)")
            Val(c, "INSERT INTO recessi_righe (RecessiId, DocumentiRigheId, RigaOrdineId, ArticoliId, TCId, Codice, Descrizione, Quantita) SELECT id, 9999, 7, 501, -1, 'M1', 'Mouse', 1 FROM recessi WHERE Riferimento = 'B-1'")
            Say("reso al banco: toglie i pezzi dal residuo online ma il cliente non lo vede", KeepStoreWithdrawal.LoadOrder(c, one, 1006).Lines(0).Remaining = 0D AndAlso KeepStoreWithdrawal.LoadForOrder(c, one, 1006).Count = 0 AndAlso KeepStoreWithdrawal.LoadOwnedReceipt(c, one, "B-1") Is Nothing)
            Val(c, "DELETE FROM recessi_righe WHERE RigaOrdineId = 7")
            Val(c, "DELETE FROM recessi WHERE Riferimento = 'B-1' OR NumeroOrdine IN ('77', '78', '79')")

            ' posta
            Mailbox.Fail = True
            KeepStoreWithdrawalEmail.DeliverPending(c, w.Receipt, Nothing, False, New Mailbox(), Now0)
            Say("posta ferma: recesso valido, due esiti segnati come non partiti", Mailbox.Sent.Count = 2 AndAlso Val(c, "SELECT CONCAT(RicevutaStato, AvvisoStato, RicevutaTentativi, StatoId) FROM recessi") = "2211")
            Mailbox.Fail = False
            KeepStoreWithdrawalEmail.DeliverPending(c, w.Receipt, Nothing, False, New Mailbox(), Now0.AddSeconds(20))
            Say("subito dopo non si ripete", Mailbox.Sent.Count = 2)
            KeepStoreWithdrawalEmail.DeliverPending(c, w.Receipt, Nothing, False, New Mailbox(), Now0.AddSeconds(90))
            KeepStoreWithdrawalEmail.DeliverPending(c, w.Receipt, Nothing, False, New Mailbox(), Now0.AddSeconds(900))
            Dim shop As TenantEmailDeliveryRequest = Mailbox.Sent(2)
            Dim cust As TenantEmailDeliveryRequest = Mailbox.Sent(3)
            Dim ctx As New WithdrawalMailContext With {.ReturnTo = "Uno, Via Reso 9", .CustomerPaysReturn = True, .PageUrl = "https://uno.test/recesso.aspx"}
            Dim photo As New List(Of KeepStoreEmailProductLine)()
            photo.Add(New KeepStoreEmailProductLine With {.ImageUrl = "https://uno.test/f.jpg", .Description = "Mouse <x>", .Code = "M1", .Quantity = "2", .HideDescriptionRow = True})
            Dim notes As String = w.Receipt.Warnings, origin As Integer = w.Receipt.Origin
            w.Receipt.Warnings = ""
            Dim fine As KeepStoreEmailRenderResult = KeepStoreWithdrawalEmail.Render(w.Receipt, Nothing, False, ctx, photo)
            Dim toShop As KeepStoreEmailRenderResult = KeepStoreWithdrawalEmail.Render(w.Receipt, Nothing, True, ctx, photo)
            w.Receipt.Warnings = KeepStoreWithdrawal.ProductIssueNote
            Dim faulty As KeepStoreEmailRenderResult = KeepStoreWithdrawalEmail.Render(w.Receipt, Nothing, False, ctx, photo)
            w.Receipt.Warnings = notes : w.Receipt.Origin = KeepStoreWithdrawal.OriginOpenForm
            Dim guest As KeepStoreEmailRenderResult = KeepStoreWithdrawalEmail.Render(w.Receipt, Nothing, False, ctx, Nothing)
            w.Receipt.Origin = origin
            Say("e-mail nuova: foto, indirizzo, testo salvato intero", fine.HtmlBody.Contains("https://uno.test/f.jpg") AndAlso fine.HtmlBody.Contains("Mouse &lt;x&gt;") AndAlso fine.HtmlBody.Contains("Via Reso 9") AndAlso fine.PlainTextBody.Contains("Via Reso 9") AndAlso Array.TrueForAll(w.Receipt.Text.Split(ControlChars.Lf), Function(x) x.Trim() = "" OrElse fine.PlainTextBody.Contains(x.Trim())) AndAlso Not fine.PlainTextBody.Contains(vbLf & ": "))
            Say("e-mail: il costo e quello della singola ricevuta", fine.PlainTextBody.Contains("a tuo carico") AndAlso Not faulty.PlainTextBody.Contains("rispedizione " & ChrW(232) & " a tuo carico") AndAlso faulty.PlainTextBody.Contains("problema del prodotto"))
            Say("e-mail: pulsante solo al cliente con account", fine.HtmlBody.Contains("recesso.aspx?ricevuta=") AndAlso Not toShop.HtmlBody.Contains("recesso.aspx?ricevuta=") AndAlso Not guest.HtmlBody.Contains("recesso.aspx?ricevuta="))
            ctx.LinesOf = Function(k, r) Broken()
            Dim mails As Integer = Mailbox.Sent.Count
            Val(c, "UPDATE recessi SET RicevutaStato = 0, RicevutaTentativi = 0, AvvisoStato = 1 WHERE id = " & w.Receipt.Id)
            w.Receipt.ReceiptState = 0
            KeepStoreWithdrawalEmail.DeliverPending(c, w.Receipt, Nothing, False, New Mailbox(), Now0.AddSeconds(9000), ctx)
            Say("foto non leggibili: l'e-mail parte lo stesso", Mailbox.Sent.Count = mails + 1)
            If Mailbox.Sent.Count > mails Then Mailbox.Sent.RemoveRange(mails, Mailbox.Sent.Count - mails)
            Say("nuovo tentativo: un avviso e una ricevuta, poi basta", Mailbox.Sent.Count = 4 AndAlso Val(c, "SELECT CONCAT(RicevutaStato, AvvisoStato) FROM recessi") = "11")
            Say("avviso alla casella del negozio, ricevuta al cliente", shop.Classification = "CONTACT_REQUEST" AndAlso shop.ToRecipients.Count = 0 AndAlso shop.ReplyToRecipients(0).Address = "uno@negozio.test" AndAlso cust.Classification = "WITHDRAWAL_RECEIPT" AndAlso cust.ToRecipients.Count = 1 AndAlso cust.ToRecipients(0).Address = "uno@negozio.test")
            Say("servizio di posta vero: ogni e-mail del recesso arriva alla spedizione, nessuna rifiutata", Mailbox.Refused.Count = 0 AndAlso Mailbox.Mimes.Count >= 5)
            Say("messaggio composto: ricevuta al cliente, avviso alla casella del negozio, testo intero", Mailbox.Mimes(3).StartsWith("uno@negozio.test|False|") AndAlso Mailbox.Mimes(3).Contains("10:30:15") AndAlso Mailbox.Mimes(2).StartsWith("|True|"))
            Say("e-mail: data e ora presenti, HTML del cliente innocuo", cust.HtmlBody.Contains("10:30:15") AndAlso cust.PlainTextBody.Contains("10:30:15") AndAlso Not cust.HtmlBody.Contains("<b>Rossi") AndAlso Not cust.HtmlBody.Contains("<script>x") AndAlso Not shop.HtmlBody.Contains("<script>x") AndAlso shop.HtmlBody.Contains("partita IVA") AndAlso Not cust.HtmlBody.Contains("partita IVA"))

            ' due richieste insieme sull'ultimo pezzo: la prima connessione tiene l'ordine, le altre aspettano davvero
            Dim outcomes As New List(Of WithdrawalOutcome)()
            Dim threads As New List(Of Thread)()
            Using holder As MySqlConnection = Conn()
                Dim tx As MySqlTransaction = holder.BeginTransaction()
                Using k As New MySqlCommand("SELECT id FROM documenti WHERE id = 1001 FOR UPDATE", holder, tx)
                    k.ExecuteScalar()
                End Using
                For i As Integer = 1 To 2
                    Dim th As New Thread(Sub()
                                             Using t As MySqlConnection = Conn()
                                                 Dim x As WithdrawalOutcome = KeepStoreWithdrawal.SaveForAccount(t, Who(1, 11, 101), "Uno", Req(1001, 1, 1), Now0).Outcome
                                                 SyncLock outcomes
                                                     outcomes.Add(x)
                                                 End SyncLock
                                             End Using
                                         End Sub)
                    th.Start()
                    threads.Add(th)
                Next
                Thread.Sleep(1200)
                Say("ordine bloccato: gli altri aspettano", outcomes.Count = 0 AndAlso Rows(c) = "1/1")
                tx.Commit()
            End Using
            For Each th As Thread In threads
                th.Join()
            Next
            outcomes.Sort()
            Say("due invii insieme sull'ultimo pezzo: uno solo passa", outcomes.Count = 2 AndAlso outcomes(0) = WithdrawalOutcome.Saved AndAlso outcomes(1) = WithdrawalOutcome.QuantityExceeded AndAlso Val(c, "SELECT CAST(SUM(Quantita) AS UNSIGNED) FROM recessi_righe WHERE DocumentiRigheId = 1") = "3")
            Say("ultimo pezzo gia dichiarato: l'invio ripetuto ritrova la sua ricevuta", KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", r1, Now0).Outcome = WithdrawalOutcome.AlreadySaved)
            Using holder As MySqlConnection = Conn()
                Dim tx As MySqlTransaction = holder.BeginTransaction()
                Using k As New MySqlCommand("SELECT id FROM documenti WHERE id = 1005 FOR UPDATE", holder, tx)
                    k.ExecuteScalar()
                End Using
                Dim normal As String = Val(c, "SELECT @@innodb_lock_wait_timeout")
                Say("ordine occupato a lungo: riprova, niente salvato", KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1005, 6, 1), Now0).Outcome = WithdrawalOutcome.Busy AndAlso Val(c, "SELECT COUNT(*) FROM recessi WHERE DocumentiId = 1005") = "0")
                Say("l'attesa della connessione torna quella di prima", Val(c, "SELECT @@innodb_lock_wait_timeout") = normal AndAlso normal <> "5")
                tx.Rollback()
            End Using
            Dim cancelled As WithdrawalResult = KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", Req(1005, 6, 1), Now0)
            Say("ordine annullato o vecchio: accettato, con segnalazione", cancelled.Outcome = WithdrawalOutcome.Saved AndAlso cancelled.Receipt.Warnings.Contains("annullato") AndAlso cancelled.Receipt.Warnings.Contains("14 giorni"))
            Dim stranger As New WithdrawalRequest() With {.RequestKey = r1.RequestKey, .CustomerName = "Altro", .Email = "due@negozio.test", .DocumentId = 1002}
            stranger.Quantities(4) = 1D
            Say("chiave di un altro cliente: nessuna ricevuta altrui", KeepStoreWithdrawal.SaveForAccount(c, Who(1, 12, 102), "Uno", stranger, Now0).Receipt Is Nothing)

            ' senza accesso
            Mailbox.Sent.Clear()
            Dim known As WithdrawalResult = KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", Open("#5", 2026, "UNO@negozio.test"), Now0)
            Dim unknown As WithdrawalResult = KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", Open("99999", 2026, "vittima@altrove.test"), Now0)
            Dim wrongYear As WithdrawalResult = KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", Open("5", 2025, "uno@negozio.test"), Now0)
            Dim otherShop As WithdrawalResult = KeepStoreWithdrawal.SaveOpenForm(c, 2, "Due", Open("5", 2026, "uno@negozio.test"), Now0)
            Say("modulo libero: sempre registrato, mai legato a un ordine o a un cliente", known.Outcome = WithdrawalOutcome.Saved AndAlso unknown.Outcome = WithdrawalOutcome.Saved AndAlso Val(c, "SELECT COUNT(*) FROM recessi WHERE Origine = 2 AND DocumentiId IS NULL AND UtentiId IS NULL") = "4")
            Say("ricevuta per e-mail solo se numero, anno, e-mail e azienda sono quelli dell'ordine", known.Receipt.ReceiptState = 0 AndAlso unknown.Receipt.ReceiptState = 3 AndAlso wrongYear.Receipt.ReceiptState = 3 AndAlso otherShop.Receipt.ReceiptState = 3)
            KeepStoreWithdrawalEmail.DeliverPending(c, unknown.Receipt, Nothing, False, New Mailbox(), Now0)
            Say("indirizzo di un estraneo: scrive solo al negozio", Mailbox.Sent.Count = 1 AndAlso Mailbox.Sent(0).ToRecipients.Count = 0)
            For i As Integer = 1 To 4
                KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", Open("7", 2026, "vittima@altrove.test"), Now0)
            Next
            Say("oltre 5 moduli all'ora con la stessa e-mail: fermato, l'altra azienda e l'ora dopo no", KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", Open("7", 2026, "vittima@altrove.test"), Now0).Outcome = WithdrawalOutcome.LimitReached AndAlso KeepStoreWithdrawal.SaveOpenForm(c, 2, "Due", Open("7", 2026, "vittima@altrove.test"), Now0).Outcome = WithdrawalOutcome.Saved AndAlso KeepStoreWithdrawal.SaveOpenForm(c, 1, "Uno", Open("7", 2026, "vittima@altrove.test"), Now0.AddMinutes(61)).Outcome = WithdrawalOutcome.Saved)
            Mailbox.Sent.Clear()
            KeepStoreWithdrawalEmail.DeliverPending(c, cancelled.Receipt, Nothing, True, New Mailbox(), Now0.AddMinutes(10))
            Say("gli invii rimasti indietro ripartono col recesso successivo, solo della stessa azienda", Mailbox.Sent.Count >= 4 AndAlso Mailbox.Sent.TrueForAll(Function(x) x.AziendaId = 1))
            Say("ordini, righe e quantita del gestionale mai toccati", before = Val(c, "SELECT GROUP_CONCAT(CONCAT_WS(':', id, StatiId, Piva) ORDER BY id) FROM documenti") & Val(c, "SELECT GROUP_CONCAT(CONCAT_WS(':', id, Qnt) ORDER BY id) FROM documentirighe"))
        End Using
        Dim info As New WithdrawalSettings() With {.Active = True, .CustomerPaysReturn = True, .Exclusions = "<i>x</i>"}
        Dim html As String = KeepStoreWithdrawal.InformationHtml(info, "Uno", "Via Roma 1" & vbLf & "80100 Napoli", "info@uno.test")
        info.CustomerPaysReturn = False
        Say("informazioni: costo secondo la scelta, testo innocuo, spento = vuoto", html.Contains("14 giorni") AndAlso html.Contains("a tuo carico") AndAlso Not html.Contains("<i>x") AndAlso KeepStoreWithdrawal.InformationHtml(info, "Uno", "", "").Contains("a nostro carico") AndAlso KeepStoreWithdrawal.InformationHtml(New WithdrawalSettings(), "Uno", "", "") = "")
        ' e-mail d'ordine: stessi testi del sito, in HTML e in testo semplice
        info.Exclusions = "<i>x</i> & y" & vbCrLf & "seconda riga"
        Dim address As String = KeepStoreWithdrawalText.AddressLines("Via Roma 1", "80100", "Napoli", "NA")
        Dim same As List(Of WithdrawalSection) = KeepStoreWithdrawalText.Sections(info, "Uno", address, "info@uno.test", "")
        Dim terms As List(Of WithdrawalSection) = KeepStoreWithdrawalText.Sections(info, "Uno", address, "info@uno.test", "https://uno.test/recesso.aspx?ordine=7")
        Say("sito ed e-mail: stessi testi, cambia solo l'indirizzo della pagina", KeepStoreWithdrawalText.Html(same, "ks-withdrawal__info-title") = KeepStoreWithdrawal.InformationHtml(info, "Uno", address, "info@uno.test") AndAlso KeepStoreWithdrawalText.Html(terms, "").Replace(" (https://uno.test/recesso.aspx?ordine=7)", "") = KeepStoreWithdrawalText.Html(same, ""))
        Dim model As New KeepStoreEmailMessageModel() With {.LegalText = "legale"}
        Dim plainMail As KeepStoreEmailRenderResult = KeepStoreEmailRenderer.Render(model)
        model.TermsTitle = "Diritto di recesso" : model.TermsHtml = KeepStoreWithdrawalText.Html(terms, "") : model.TermsPlainText = KeepStoreWithdrawalText.PlainText(terms)
        Dim after As KeepStoreEmailRenderResult = KeepStoreEmailRenderer.Render(model)
        Dim address1 As String = "Via Roma 1, 80100 Napoli (NA)"
        Say("e-mail HTML: tutte le sezioni, esclusioni codificate su due righe", after.HtmlBody.Contains("&lt;i&gt;x&lt;/i&gt; &amp; y<br />seconda riga") AndAlso after.HtmlBody.Contains("Modulo tipo di recesso") AndAlso after.HtmlBody.Contains("a nostro carico") AndAlso after.HtmlBody.Contains(address1) AndAlso after.HtmlBody.IndexOf("Diritto di recesso") > after.HtmlBody.IndexOf("legale"))
        Say("e-mail testo: tutte le sezioni leggibili", after.PlainTextBody.Contains("<i>x</i> & y" & vbCrLf & "seconda riga") AndAlso after.PlainTextBody.Contains("Modulo tipo di recesso") AndAlso after.PlainTextBody.Contains(address1) AndAlso after.PlainTextBody.Contains("ricevete l'ultimo") AndAlso Not after.PlainTextBody.Contains("<p>"))
        Say("senza condizioni l'e-mail resta com'era", Not plainMail.HtmlBody.Contains("recesso") AndAlso Not plainMail.PlainTextBody.Contains("recesso") AndAlso after.HtmlBody.Contains(model.TermsHtml) AndAlso KeepStoreWithdrawalText.Sections(New WithdrawalSettings(), "Uno", "", "", "x").Count = 0)
        Using c As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
            Dim ids As HashSet(Of Integer) = KeepStoreWithdrawal.LoadWebOrderIds(c, one)
            Say("elenco: solo gli ordini del sito di quel cliente e di quell'azienda", ids.SetEquals(New Integer() {1001, 1005, 1006}))
            Say("e-mail: accesa solo per un ordine del sito della sua azienda", KeepStoreWithdrawalText.ReadSettings(c, 1, 1001).Active AndAlso Not KeepStoreWithdrawalText.ReadSettings(c, 1, 1004).Active AndAlso Not KeepStoreWithdrawalText.ReadSettings(c, 1, 1007).Active AndAlso Not KeepStoreWithdrawalText.ReadSettings(c, 1, 1003).Active AndAlso Not KeepStoreWithdrawalText.ReadSettings(c, 2, 1003).Active)
        End Using
        Return 0
    End Function
    Function Bad(c As MySqlConnection, one As OrderStorefrontIdentity, name As String, email As String) As Boolean
        Dim r As WithdrawalRequest = Req(1001, 1, 1)
        r.CustomerName = name
        r.Email = email
        Return KeepStoreWithdrawal.SaveForAccount(c, one, "Uno", r, Now0).Outcome = WithdrawalOutcome.Invalid
    End Function
End Module
'@
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-recesso-' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $work)
$libs = @(Get-ChildItem -LiteralPath (Join-Path $root 'Bin') -Filter '*.dll' | Where-Object { $_.Name -match '^(MySql\.Data|System\.|BouncyCastle|Google\.Protobuf|K4os|ZstdSharp|Microsoft\.|MimeKit)' })
$redirects = '<runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">'
foreach ($l in $libs) {
    try { $n = [Reflection.AssemblyName]::GetAssemblyName($l.FullName) } catch { continue }
    $k = -join (@($n.GetPublicKeyToken()) | ForEach-Object { $_.ToString('x2') })
    if ($k) { $redirects += '<dependentAssembly><assemblyIdentity name="' + $n.Name + '" publicKeyToken="' + $k + '" culture="neutral" /><bindingRedirect oldVersion="0.0.0.0-65535.65535.65535.65535" newVersion="' + $n.Version + '" /></dependentAssembly>' }
}
$redirects += '</assemblyBinding></runtime>'
function Build-Class([string]$text, [string]$name, [string]$otherName = '', [string]$otherText = '') {
    $d = Join-Path $work $name; [void](New-Item -ItemType Directory -Path $d)
    $files = @()
    foreach ($s in $sources) { $f = Join-Path $d $s; $files += $f; [IO.File]::WriteAllText($f, $(if ($s -eq 'KeepStoreWithdrawal.vb') { $text } elseif ($s -eq $otherName) { $otherText } else { [IO.File]::ReadAllText((Join-Path $root ('App_Code\' + $s)), $utf8) }), (New-Object Text.UTF8Encoding($true))) }
    foreach ($p in @(, @('h.vb', $harness))) { $f = Join-Path $d $p[0]; $files += $f; [IO.File]::WriteAllText($f, $p[1], (New-Object Text.UTF8Encoding($true))) }
    foreach ($l in $libs) { Copy-Item -LiteralPath $l.FullName -Destination $d }
    $exe = Join-Path $d 'h.exe'
    $out = & $vbc /nologo /optionstrict- /optionexplicit+ /imports:Microsoft.VisualBasic /target:exe /r:System.dll /r:System.Core.dll /r:System.Data.dll /r:System.Configuration.dll /r:System.Web.dll ('/r:' + $dll) ('/r:' + (Join-Path $root 'Bin\MimeKit.dll')) "/out:$exe" $files
    if ($LASTEXITCODE -ne 0) { throw ('non compila: ' + ((@($out) | Where-Object { $_ -match 'error' } | Select-Object -First 4) -join ' ')) }
    [IO.File]::WriteAllText($exe + '.config', '<?xml version="1.0"?><configuration>' + $redirects + '<connectionStrings><add name="EntropicConnectionString" connectionString="' + $script:connection + '" /></connectionStrings></configuration>')
    return $exe
}
function Lab([string]$k, [string]$db = 'ks_recesso', [string]$acct = 'ks_prova') {
    $s = [regex]::Match($doc + "`n" + $stateDoc, '(?s)## ' + $(if ($k -like 'stato_*') { '20261228_ORDER_WITHDRAWAL_STATE_EMAIL_1A_' + $k.Substring(6) } else { '20261226_ORDER_WITHDRAWAL_ONLINE_1A_' + $k }) + '\.sql\n\n```sql\n(.*?)```').Groups[1].Value
    if ($s -eq '') { throw ('script assente: ' + $k) }
    return $s.Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = '$db';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = '$acct';")
}
function Val([string]$sql) { return (((Invoke-PrivateSql $sql) -split "`n") | Select-Object -Skip 2 -First 1) }
function Snap { return (Val "SET SESSION group_concat_max_len = 1000000; SELECT MD5(GROUP_CONCAT(TABLE_NAME, COLUMN_NAME, COLUMN_TYPE ORDER BY TABLE_NAME, ORDINAL_POSITION)) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE();") }
$base = @"
CREATE TABLE documenti (id INT PRIMARY KEY, AziendeId INT, TipoDocumentiId INT, NDocumento INT, Anno YEAR, DataDocumento DATE, UtentiId INT, Piva VARCHAR(11), StatiId INT, Ordine_Web INT, OrigineOrdine VARCHAR(16)) ENGINE=InnoDB DEFAULT CHARSET=latin1;
CREATE TABLE documentirighe (id INT PRIMARY KEY, DocumentiId INT, ArticoliId INT, TCid INT DEFAULT -1, Codice VARCHAR(100), Descrizione1 VARCHAR(255), Qnt DOUBLE(15,5), TipoRiga CHAR(1) DEFAULT 'A') ENGINE=InnoDB DEFAULT CHARSET=latin1;
CREATE TABLE utenti (Id INT PRIMARY KEY, AziendeId INT, Email VARCHAR(50)) ENGINE=InnoDB DEFAULT CHARSET=latin1;
CREATE TABLE vlogin (id INT, AziendeID INT, utentiid INT, listino INT) ENGINE=InnoDB;
INSERT INTO utenti VALUES (101,1,'uno@negozio.test'),(102,1,'due@negozio.test'),(201,2,'uno@negozio.test');
INSERT INTO vlogin VALUES (11,1,101,1),(12,1,102,1),(21,2,201,1);
INSERT INTO documenti VALUES (1001,1,4,5,2026,'2026-12-20',101,'01234567890',4,1,NULL),(1002,1,4,6,2026,'2026-12-20',102,'',1,1,'WEB'),(1003,2,4,8,2026,'2026-12-20',201,'',1,1,'WEB'),(1004,1,4,9,2026,'2026-12-20',101,'',1,0,NULL),
 (1005,1,4,10,2026,'2026-11-01',101,'',3,0,'WEB'),(1006,1,4,11,2026,'2026-12-21',101,'',1,1,'WEB'),(1007,1,1,12,2026,'2026-12-21',101,'',1,1,'WEB'),(1008,2,4,13,2026,'2026-12-21',101,'',1,1,'WEB');
INSERT INTO documentirighe (id, DocumentiId, ArticoliId, Codice, Descrizione1, Qnt, TipoRiga) VALUES (1,1001,501,'M1','Mouse',3,'A'),(2,1001,502,'T1','Tastiera',1,'A'),(3,1001,0,'','Nota',1,'D'),(4,1002,501,'M1','Mouse',2,'A'),(5,1003,501,'M1','Mouse',2,'A'),(6,1005,501,'M1','Mouse',2,'A'),(7,1006,501,'M1','Mouse',1,'A');
CREATE TABLE aziende_ecommerce (id INT NOT NULL AUTO_INCREMENT PRIMARY KEY, AziendeId INT NOT NULL, c3 INT, c4 INT, c5 INT, c6 INT, c7 INT, c8 INT, c9 INT, c10 INT, c11 INT) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
INSERT INTO aziende_ecommerce (AziendeId) VALUES (1),(2);
"@

try {
    foreach ($k in 'preflight', 'forward', 'verify', 'dati', 'rollback', 'stato_preflight', 'stato_forward', 'stato_verify', 'stato_rollback') {
        $code = (@((Lab $k) -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        Check ((Lab $k) -notmatch '[^\x00-\x7F]' -and $code -notmatch '(?i)DEFINER|\bUSE\s|FOREIGN' -and $code -notmatch '(?im)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE)\s') ('script ' + $k + ': testo a norma')
    }
    Start-PrivateMySql 'ks_recesso'
    $script:connection = 'Server=.;Protocol=pipe;Pipe Name=' + $script:PmPipe + ';Uid=ks_prova;Database=ks_recesso;SslMode=Disabled;AllowPublicKeyRetrieval=true'
    $o = Invoke-PrivateSql $base -Write
    if ($o -match 'stderr:') { throw $o }
    $exe = Build-Class $class 'base'
    function Site { return [string](& $exe 'attivo') }
    Check ((Site) -eq '[False|False|False||False]') 'database non allineato: funzione spenta, nessun errore'
    foreach ($l in @(& $exe 'assenti')) { Check ($l -like 'ok|*') $l.Substring(3) }
    $s0 = Snap
    Check (-not (Invoke-PrivateSql (Lab 'forward') -Write).Contains('FORWARD_OK') -and $s0 -eq (Snap)) 'forward prima del Pannello del sito: STOP, niente creato'
    [void](Invoke-PrivateSql 'ALTER TABLE aziende_ecommerce ADD COLUMN OrdinaNuovaAzienda TINYINT NULL;' -Write)
    $s0 = Snap
    Check ((Invoke-PrivateSql (Lab 'preflight')).Contains('RECESSO_PREFLIGHT_OK') -and $s0 -eq (Snap)) 'preflight OK, non scrive'
    Check ((Invoke-PrivateSql (Lab 'forward' 'taikun') -Write).Contains('KEEPSTORE_STOP_DATABASE') -and (Invoke-PrivateSql (Lab 'forward' 'ks_recesso' 'ks_taikun') -Write).Contains('KEEPSTORE_STOP_DATABASE') -and $s0 -eq (Snap)) 'database o account sbagliato: STOP, niente creato'
    [void](Invoke-PrivateSql ([regex]::Replace((Lab 'forward' 'taikun'), 'information_schema\.KEEPSTORE_STOP_[A-Z_]+', 'aziende_ecommerce')) -Write)
    Check ($s0 -eq (Snap)) 'guardia di ogni istruzione: tiene anche se i controlli in testa non fermano'
    Check (-not (Invoke-PrivateSql (Lab 'verify')).Contains('VERIFY_OK')) 'verify prima del forward: STOP'
    Check ((Invoke-PrivateSql (Lab 'forward') -Write).Contains('RECESSO_FORWARD_OK')) 'forward OK'
    $s1 = Snap
    Check ((Invoke-PrivateSql (Lab 'forward') -Write).Contains('RECESSO_FORWARD_OK') -and $s1 -eq (Snap) -and (Invoke-PrivateSql (Lab 'verify')).Contains('RECESSO_VERIFY_OK')) 'forward ripetuto: nessun cambio, verify OK'
    Check ((Site) -eq '[False|False|False||False]') 'dopo il forward la funzione resta spenta'
    Check ((Val "SELECT CONCAT(COUNT(*), '/', COUNT(DISTINCT AziendeId), '/', SUM(HEX(Descrizione) LIKE 'C388%')) FROM recessi_motivi;") -eq '14/2/2') 'motivi iniziali: sette per azienda, una volta sola, accenti giusti'
    $d = (Lab 'dati').Replace('SET @ks_azienda_id = 0;', 'SET @ks_azienda_id = 1;').Replace('SET @ks_attivo = 0;', 'SET @ks_attivo = 1;').Replace('SET @ks_indirizzo = NULL;', "SET @ks_indirizzo = 'Via Resi 3';")
    Check (-not (Invoke-PrivateSql (Lab 'dati') -Write).Contains('RECESSO_DATI_OK') -and (Invoke-PrivateSql $d -Write).Contains('RECESSO_DATI_OK') -and (Site) -eq '[True|True|True|Via Resi 3|False]') 'dati: accesa solo per l''azienda scelta'
    $reset = "DELETE FROM recessi_righe; DELETE FROM recessi;"
    [void](Invoke-PrivateSql "UPDATE recessi_motivi SET AbilitatoSito = 0 WHERE AziendeId = 1 AND Descrizione = 'Ho trovato un prezzo migliore';" -Write)
    # la riga di registro della prova con le foto illeggibili e voluta; ogni altra riga e un errore
    $lines = @(& $exe 'prove' | Where-Object { $_ -notlike 'LOG *code=WITHDRAWAL_EMAIL_LINES type=InvalidOperationException*' })
    foreach ($l in $lines) { Check ($l -like 'ok|*') $(if ($l.Length -gt 3) { $l.Substring(3) } else { $l }) }
    Check ($lines.Count -eq 46) ('tutti i casi eseguiti (' + $lines.Count + ')')
    # ORDER-WITHDRAWAL-STATE-EMAIL-1A: quattro colonne e le due e-mail decise dal gestionale
    foreach ($l in @(& $exe 'senzacolonne')) { Check ($l -like 'ok|*') $l }
    Check ((Invoke-PrivateSql (Lab 'stato_preflight')).Contains('RECESSO_EMAIL_PREFLIGHT_OK') -and -not (Invoke-PrivateSql (Lab 'stato_verify')).Contains('VERIFY_OK') -and $s1 -eq (Snap)) 'stato: preflight OK, verify prima del forward STOP, niente scritto'
    [void](Invoke-PrivateSql ([regex]::Replace((Lab 'stato_forward' 'taikun'), 'information_schema\.KEEPSTORE_STOP_[A-Z_]+', 'aziende_ecommerce')) -Write)
    Check ($s1 -eq (Snap)) 'stato: database sbagliato, nessuna colonna anche senza controlli in testa'
    Check ((Invoke-PrivateSql (Lab 'stato_forward') -Write).Contains('RECESSO_EMAIL_FORWARD_OK')) 'stato: forward OK'
    $s2 = Snap
    Check ((Invoke-PrivateSql (Lab 'stato_forward') -Write).Contains('RECESSO_EMAIL_FORWARD_OK') -and $s2 -eq (Snap) -and $s2 -ne $s1 -and (Invoke-PrivateSql (Lab 'stato_verify')).Contains('RECESSO_EMAIL_VERIFY_OK')) 'stato: forward ripetuto, verify OK'
    Check ((Val 'SELECT COUNT(*) FROM recessi WHERE ArrivoEmailStato <> 3 OR RimborsoEmailStato <> 3;') -eq '0') 'stato: i resi gia presenti restano non previsti'
    Check ((Invoke-PrivateSql (Lab 'preflight')).Contains('RECESSO_PREFLIGHT_OK') -and (Invoke-PrivateSql (Lab 'forward') -Write).Contains('RECESSO_FORWARD_OK') -and (Invoke-PrivateSql (Lab 'verify')).Contains('RECESSO_VERIFY_OK') -and (Invoke-PrivateSql $d -Write).Contains('RECESSO_DATI_OK') -and $s2 -eq (Snap)) 'stato: gli script del recesso funzionano anche con le colonne nuove'
    $lines = @(& $exe 'stati')
    foreach ($l in $lines) { Check ($l -like 'ok|*') $l }
    Check ($lines.Count -eq 20) ('stato: tutti i casi eseguiti (' + $lines.Count + ')')
    Check (-not (Invoke-PrivateSql (Lab 'stato_rollback') -Write).Contains('ROLLBACK_OK') -and $s2 -eq (Snap)) 'stato: rollback senza conferma STOP'
    Check ((Invoke-PrivateSql ((Lab 'stato_rollback').Replace("SET @ks_conferma = 'NO';", "SET @ks_conferma = 'SI';")) -Write).Contains('RECESSO_EMAIL_ROLLBACK_OK') -and $s1 -eq (Snap)) 'stato: rollback confermato, tabella come prima'
    $rb = "SET @KeepStoreConfirmRecessoRollback = 1;`n" + (Lab 'rollback')
    Check (-not (Invoke-PrivateSql $rb -Write).Contains('ROLLBACK_OK') -and $s1 -eq (Snap)) 'rollback con recessi salvati: STOP, nessuna dichiarazione persa'
    if (-not $SkipMutants -and $fails.Count -eq 0) {
        $n = 0; $running = @(); $connectionBase = $script:connection
        foreach ($m in @(
            @('filtro azienda', 'd.AziendeId = @companyId AND d.TipoDocumentiId', 'd.AziendeId > 0 AND d.TipoDocumentiId'),
            @('filtro cliente', 'WHERE d.UtentiId = @utentiId', 'WHERE d.UtentiId > 0'),
            @('nessun blocco sull''ordine', 'If(lockOrder, " FOR UPDATE", "")', '""'),
            @('quantita gia restituite ignorate', 'If pair.Value > line.Remaining Then', 'If pair.Value > 1000D Then'),
            @('chiave ignorata', 'AND ChiaveRichiesta = @key"', 'AND ChiaveRichiesta = @key AND 1 = 0"'),
            @('motivo di un''altra azienda', 'WHERE id = @id AND AziendeId = @companyId", connection, transaction)', 'WHERE id = @id AND @companyId > 0", connection, transaction)'),
            @('resi al banco non contati', 'WHERE b.RigaOrdineId = r.id AND', 'WHERE 1 = 0 AND'),
            @('posta a estranei', 'If(recognized, DeliveryPending, DeliveryNotPlanned)', 'DeliveryPending'),
            @('anno ignorato', 'AND d.Anno = @year AND', 'AND @year > 0 AND'),
            @('invio ripetuto senza presa in carico', 'Return command.ExecuteNonQuery() = 1', 'Return command.ExecuteNonQuery() >= 0'),
            @('elenco di tutta l''azienda', 'HeaderSql("AND " & WebOrderSql), connection)', 'HeaderSql("AND 1 = 1"), connection)', '', 'elenco: solo'),
            @('e-mail in testo senza informazioni', 'sb.AppendLine(model.TermsPlainText.Trim())', '', 'KeepStoreEmailTemplate.vb', 'e-mail testo'),
            @('e-mail per ogni documento', 'd.TipoDocumentiId = 4 AND " & WebOrderSql', 'd.TipoDocumentiId > 0 AND (1 = 1 OR " & WebOrderSql & ")"', 'KeepStoreWithdrawalText.vb', 'e-mail: accesa'),
            @('costo uguale per tutti', 'ReturnCostText(receipt.ProductIssue, ', 'ReturnCostText(False, ', 'KeepStoreWithdrawalEmail.vb', 'e-mail: il costo'),
            @('pulsante anche senza account', ' AndAlso receipt.Origin = KeepStoreWithdrawal.OriginAccount Then', ' Then', 'KeepStoreWithdrawalEmail.vb', 'e-mail: pulsante'),
            @('destinatario senza nome rifiutato', 'Return If(value, String.Empty).Trim()', 'Return Convert.ToString(value).Trim()', 'TenantEmailDeliveryService.vb', 'servizio di posta vero'),
            @('destinatario perso', 'target.Add(New MailboxAddress(displayName, parsed.Address))', '', 'TenantEmailDeliveryService.vb', 'servizio di posta vero'),
            @('esclusioni perse', 'Plain(settings.Exclusions, 4000))', '"")', 'KeepStoreWithdrawalText.vb', 'e-mail HTML'),
            @('stato: azienda ignorata', 'WHERE r.AziendeId = @companyId AND', 'WHERE @companyId > 0 AND', 'KeepStoreWithdrawalStateEmail.vb', 'altra azienda', 'stati'),
            @('stato: e-mail dell''ordine non confrontata', 'COLLATE utf8mb4_bin = CONVERT(LOWER(TRIM(r.EmailRicevuta)) USING utf8mb4)', 'COLLATE utf8mb4_bin <> CONVERT(LOWER(TRIM(r.Nome)) USING utf8mb4)', 'KeepStoreWithdrawalStateEmail.vb', 'modulo senza accesso', 'stati'),
            @('stato: passo non ricontrollato', '"r.StatoId = 2")', '"1 = 1")', 'KeepStoreWithdrawalStateEmail.vb', 'tornato indietro', 'stati'),
            @('stato: incerta spedita di nuovo', 'Stato = 0 AND " &', 'Stato IN (0, 4) AND " &', 'KeepStoreWithdrawalStateEmail.vb', 'attesa scaduta', 'stati'),
            @('stato: attesa scaduta data per non partita', 'AndAlso result.Code <> "SMTP_COMMAND_REJECTED"', 'AndAlso result.Code = ""', 'KeepStoreWithdrawalStateEmail.vb', 'attesa scaduta', 'stati'))) {
            $otherName = ''; if ($m.Count -gt 3) { $otherName = $m[3] }
            $mutated = $class; if ($otherName) { $mutated = [IO.File]::ReadAllText((Join-Path $root ('App_Code\' + $otherName)), $utf8) }
            $n++
            if (-not $mutated.Contains($m[1])) { $fails.Add('mutazione non applicabile: ' + $m[0]); continue }
            # ogni mutante ha il suo database: girano insieme senza disturbarsi
            $db = 'ks_mut' + $n
            $script:PmUser = 'root'
            [void](Invoke-PrivateSql ('CREATE DATABASE ' + $db + ' CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; GRANT ALL PRIVILEGES ON ' + $db + '.* TO ks_prova@localhost;') -Write)
            $script:PmUser = 'ks_prova'
            $script:PmDatabase = $db; $script:connection = $connectionBase.Replace('Database=ks_recesso', 'Database=' + $db)
            $o = Invoke-PrivateSql ($base + "`nALTER TABLE aziende_ecommerce ADD COLUMN OrdinaNuovaAzienda TINYINT NULL;`n" + (Lab 'forward' $db) + "`n" + $(if ($m.Count -gt 5) { (Lab 'stato_forward' $db) }) + "`nUPDATE recessi_motivi SET AbilitatoSito = 0 WHERE AziendeId = 1 AND Descrizione = 'Ho trovato un prezzo migliore';") -Write
            if (-not $o.Contains('RECESSO_FORWARD_OK')) { throw ('mutante senza database: ' + $m[0]) }
            $i = New-Object Diagnostics.ProcessStartInfo $(if ($otherName) { Build-Class $class $db $otherName ($mutated.Replace($m[1], $m[2])) } else { Build-Class ($class.Replace($m[1], $m[2])) $db }), $(if ($m.Count -gt 5) { $m[5] } else { 'prove' })
            $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true
            $p = [Diagnostics.Process]::Start($i)
            $running += [pscustomobject]@{ Name = $m[0]; Expected = $(if ($m.Count -gt 4) { $m[4] } else { '' }); Process = $p; Out = $p.StandardOutput.ReadToEndAsync() }
        }
        foreach ($r in $running) {
            if (-not $r.Process.WaitForExit(90000)) { $r.Process.Kill(); $fails.Add('mutante bloccato: ' + $r.Name); continue }
            $lines = @($r.Out.Result -split "`r?`n" | Where-Object { $_ })
            $bad = @($lines | Where-Object { $_ -like 'NO|*' })
            Check (@($bad | Where-Object { $_.Contains($r.Expected) }).Count -gt 0) ('mutazione presa: ' + $r.Name + $(if ($bad.Count) { ' <- ' + $bad[0].Substring(3) } else { ' (' + $lines.Count + ' righe, uscita ' + $r.Process.ExitCode + ', ultima: ' + ($lines | Select-Object -Last 1) + ')' }))
        }
        $script:PmDatabase = 'ks_recesso'; $script:connection = $connectionBase
    }
    [void](Invoke-PrivateSql $reset -Write)
    Check (-not (Invoke-PrivateSql (Lab 'rollback') -Write).Contains('ROLLBACK_OK')) 'rollback senza conferma: STOP'
    Check ((Invoke-PrivateSql $rb -Write).Contains('RECESSO_ROLLBACK_OK') -and $s0 -eq (Snap)) 'rollback confermato e vuoto: tutto come prima'
} catch { $fails.Add('errore: ' + $_.Exception.Message); Write-Host ('  FAIL ' + $_.Exception.Message) }
finally {
    $s = Stop-PrivateMySql
    if ($s) { $fails.Add($s) }
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fails.Count -gt 0) { Write-Host ('RECESSO FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'RECESSO PASS'
exit 0
