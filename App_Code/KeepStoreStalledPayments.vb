Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' SITE-STALLED-PAYMENTS-1A: controllo dei pagamenti fermi di un'azienda. Riprende i pagamenti con carta senza ordine, avvisa il negozio degli incassi PayPal
' senza ordine, segnala una volta al giorno i pagamenti con carta di cui la banca non ha detto nulla e libera i fondi PayPal abbandonati.
' Un avviso si segna solo dopo l'invio riuscito: se si ferma a meta si ripete, non si perde. Nessuna colonna nuova: valgono i campi esistenti.
Public NotInheritable Class KeepStoreStalledPayments
    Private Sub New()
    End Sub

    Public Const IntervalMinutes As Integer = 5
    Public Const SilentCardHours As Integer = 2
    Public Const AbandonedMinutes As Integer = 15
    Private Const MaxRows As Integer = 50
    Private Const SilentMark As String = "AVVISATO"
    Private Const StalledKey As String = "KeepStore avviso PayPal fermo tentativo="
    Private Const OrderFirstKey As String = "KeepStore avviso carta senza esito tentativo="

    Private Shared ReadOnly LastRun As New Dictionary(Of Integer, DateTime)()
    Private Shared ReadOnly LastSilentNotice As New Dictionary(Of Integer, DateTime)()
    ' Avvisi partiti ma non ancora segnati nel database: si riprova a segnarli, non a spedirli.
    Private Shared ReadOnly SentNotMarked As New HashSet(Of String)()

    Private NotInheritable Class SilentCard
        Public Id As Long
        Public OrderFirst As Boolean
        Public Line As String
    End Class

    ' Freno in memoria per azienda, prima di qualunque connessione: l'indirizzo e pubblico.
    Public Shared Function TryEnter(ByVal companyId As Integer, ByVal nowUtc As DateTime) As Boolean
        If companyId <= 0 Then Return False
        SyncLock LastRun
            Dim last As DateTime
            If LastRun.TryGetValue(companyId, last) AndAlso nowUtc >= last AndAlso nowUtc < last.AddMinutes(IntervalMinutes) Then Return False
            LastRun(companyId) = nowUtc
            Return True
        End SyncLock
    End Function

    ' Un solo controllo per volta anche fra applicazioni diverse sullo stesso database. False = lo sta gia facendo un altro.
    Public Shared Function RunLocked(ByVal connectionString As String, ByVal companyId As Integer, ByVal work As Action) As Boolean
        Dim builder As New MySqlConnectionStringBuilder(connectionString)
        builder.Pooling = False
        Using connection As New MySqlConnection(builder.ConnectionString)
            connection.Open()
            If Convert.ToInt32(LockCall(connection, "SELECT COALESCE(GET_LOCK(CONCAT('kspagamenti.', MD5(CONCAT(DATABASE(), ':', @id))), 0), 0)", companyId), CultureInfo.InvariantCulture) <> 1 Then Return False
            Try
                work()
            Finally
                Try
                    LockCall(connection, "SELECT RELEASE_LOCK(CONCAT('kspagamenti.', MD5(CONCAT(DATABASE(), ':', @id))))", companyId)
                Catch
                End Try
            End Try
        End Using
        Return True
    End Function

    Private Shared Function LockCall(ByVal connection As MySqlConnection, ByVal sql As String, ByVal companyId As Integer) As Object
        Using command As New MySqlCommand(sql, connection)
            command.Parameters.Add("@id", MySqlDbType.Int32).Value = companyId
            Return command.ExecuteScalar()
        End Using
    End Function

    ' Prima i soldi gia presi, poi gli avvisi; PayPal (lento) per ultimo. Un passo che fallisce non ferma gli altri. send = oggetto e righe, True se spedita.
    Public Shared Sub Run(ByVal connectionString As String, ByVal companyId As Integer, ByVal send As Func(Of String, String(), Boolean),
                          ByVal configFor As Func(Of PayPalAttemptRecord, PayPalCheckoutConfig), ByVal clientFor As Func(Of PayPalCheckoutConfig, PayPalOrdersV2Client), ByVal nowUtc As DateTime)
        If companyId <= 0 Then Return
        [Step]("carta", companyId, Sub() BancaSellaPayFirstEmail.SweepAndDispatch(connectionString, companyId))
        [Step]("incassi", companyId, Sub() NotifyOrphans(companyId, send))
        [Step]("incassi-fermi", companyId, Sub() NotifyStalled(connectionString, companyId, send))
        [Step]("senza-esito", companyId, Sub() NotifySilentCards(connectionString, companyId, send, nowUtc))
        [Step]("ripresa", companyId, Sub() PayPalPayFirstRecovery.ResumeStalled(companyId, configFor, clientFor))
        [Step]("fondi", companyId, Sub() ReleaseOne(companyId, configFor, clientFor))
    End Sub

    Private Shared Sub [Step](ByVal name As String, ByVal companyId As Integer, ByVal work As Action)
        Try
            work()
        Catch ex As Exception
            Log("step=" & name & " aziendaId=" & companyId.ToString(CultureInfo.InvariantCulture) & " errore=" & ex.GetType().Name)
        End Try
    End Sub

    ' ----- PayPal: incasso senza ordine -----
    Private Shared Sub NotifyOrphans(ByVal companyId As Integer, ByVal send As Func(Of String, String(), Boolean))
        Dim fresh As New List(Of PayPalAttemptRecord)()
        For Each attempt As PayPalAttemptRecord In PayPalPaymentAttempts.ListOrphansToNotify(companyId, MaxRows)
            Dim key As String = OrphanKey(attempt)
            If Not WasSent(key) Then
                fresh.Add(attempt)
            ElseIf PayPalPaymentAttempts.MarkOrphanNotified(attempt.Id, companyId) Then
                Forget(key)
            End If
        Next
        If fresh.Count = 0 Then Return
        Dim lines As New List(Of String) From {
            "PayPal ha incassato un pagamento a cui non corrisponde un ordine pagato sul sito.",
            "Controlla ogni pagamento nel tuo conto PayPal: rimborsalo, oppure inserisci l'ordine dal gestionale."}
        For Each attempt As PayPalAttemptRecord In fresh
            lines.Add("Operazione PayPal " & PayPalPaymentState.SanitizeExternalId(attempt.PayPalCaptureId) & ", " & Money(attempt.Importo) & ", codice cliente " &
                      attempt.UtentiId.ToString(CultureInfo.InvariantCulture))
        Next
        If Not send("Pagamento PayPal senza ordine da controllare", lines.ToArray()) Then Return
        For Each attempt As PayPalAttemptRecord In fresh
            If Not PayPalPaymentAttempts.MarkOrphanNotified(attempt.Id, companyId) Then Remember(OrphanKey(attempt))
        Next
    End Sub

    Private Shared Function OrphanKey(ByVal attempt As PayPalAttemptRecord) As String
        Return "P" & attempt.Id.ToString(CultureInfo.InvariantCulture)
    End Function

    ' ----- PayPal: ordine registrato ma incasso non concluso da oltre 24 ore. Il segno sta nel registro: gli stati vivi non si toccano -----
    Private Shared Sub NotifyStalled(ByVal connectionString As String, ByVal companyId As Integer, ByVal send As Func(Of String, String(), Boolean))
        Dim fresh As New List(Of PayPalAttemptRecord)()
        For Each attempt As PayPalAttemptRecord In PayPalPaymentAttempts.ListStalledToNotify(companyId, StalledKey, MaxRows)
            If Not WasSent(StalledId(attempt)) Then
                fresh.Add(attempt)
            ElseIf MarkStalled(connectionString, attempt) Then
                Forget(StalledId(attempt))
            End If
        Next
        If fresh.Count = 0 Then Return
        Dim lines As New List(Of String) From {
            "Questi ordini PayPal non risultano pagati da oltre 24 ore: il sito non riprova piu da solo. L'importo potrebbe essere ancora bloccato sul conto del cliente.",
            "Cerca ogni operazione nel tuo conto PayPal: se l'ordine e valido incassala, se e stato annullato annulla l'autorizzazione."}
        For Each attempt As PayPalAttemptRecord In fresh
            lines.Add("Ordine PayPal " & PayPalPaymentState.SanitizeExternalId(attempt.PayPalOrderId) & ", autorizzazione " & PayPalPaymentState.SanitizeExternalId(attempt.PayPalAuthorizationId) &
                      ", " & Money(attempt.Importo) & ", codice interno dell'ordine " & attempt.DocumentiId.ToString(CultureInfo.InvariantCulture) & ", codice cliente " & attempt.UtentiId.ToString(CultureInfo.InvariantCulture))
        Next
        If Not send("Ordini PayPal da controllare: incasso non concluso", lines.ToArray()) Then Return
        For Each attempt As PayPalAttemptRecord In fresh
            If Not MarkStalled(connectionString, attempt) Then Remember(StalledId(attempt))
        Next
    End Sub

    Private Shared Function MarkStalled(ByVal connectionString As String, ByVal attempt As PayPalAttemptRecord) As Boolean
        Return BancaSellaCallback.TryWriteLog(connectionString, String.Empty, StalledKey & attempt.Id.ToString(CultureInfo.InvariantCulture))
    End Function

    Private Shared Function StalledId(ByVal attempt As PayPalAttemptRecord) As String
        Return "F" & attempt.Id.ToString(CultureInfo.InvariantCulture)
    End Function

    ' ----- PayPal: fondi bloccati di chi ha abbandonato, uno per giro -----
    Private Shared Sub ReleaseOne(ByVal companyId As Integer, ByVal configFor As Func(Of PayPalAttemptRecord, PayPalCheckoutConfig),
                                  ByVal clientFor As Func(Of PayPalCheckoutConfig, PayPalOrdersV2Client))
        Dim attempt As PayPalAttemptRecord = PayPalPaymentAttempts.TakeAbandoned(companyId, AbandonedMinutes)
        If attempt Is Nothing Then Return
        Dim cfg As PayPalCheckoutConfig = configFor(attempt)
        Dim outcome As String = If(cfg Is Nothing, "NOT_AVAILABLE", PayPalPayFirstRecovery.ReleaseAbandoned(attempt, cfg, clientFor(cfg)))
        Log("step=fondi tentativo=" & attempt.Id.ToString(CultureInfo.InvariantCulture) & " esito=" & outcome)
    End Sub

    ' ----- carta: la banca non ha detto nulla -----
    ' Il sito non puo chiedere l'esito alla banca: puo solo dire al negozio quali riferimenti guardare. Una e-mail al giorno per azienda.
    Private Shared Sub NotifySilentCards(ByVal connectionString As String, ByVal companyId As Integer, ByVal send As Func(Of String, String(), Boolean), ByVal nowUtc As DateTime)
        Dim cards As New List(Of SilentCard)()
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            ' Prima si paga: il segno sta in Motivo, che la risposta della banca riscrive.
            ReadCards(connection, companyId, False, cards,
                "SELECT Id, '', Importo, UtentiId, DataAvvio FROM bancasella_checkout_tentativi WHERE AziendeId=@az AND Stato='AVVIATO' AND COALESCE(Motivo,'')<>@segno " &
                "AND DataAvvio < DATE_SUB(NOW(), INTERVAL @ore HOUR) ORDER BY Id LIMIT @max")
            ' Prima l'ordine: solo ordini non pagati, anche annullati (il cliente puo aver pagato lo stesso); il segno sta nel registro.
            ReadCards(connection, companyId, True, cards,
                "SELECT t.id, CONCAT(COALESCE(d.NDocumento,0),'/',COALESCE(YEAR(d.DataDocumento),0),IF(COALESCE(d.StatiId,0)=3,' (ordine annullato)',' (ordine gia registrato, non pagato)')), t.Importo, t.UtentiId, t.DataAvvio FROM bancasella_tentativi t " &
                "JOIN documenti d ON d.id=t.DocumentiId AND d.AziendeId=t.AziendeId WHERE t.AziendeId=@az AND t.Stato='AVVIATO' AND t.DataAvvio < DATE_SUB(NOW(), INTERVAL @ore HOUR) " &
                "AND COALESCE(d.Pagato,0)=0 AND NOT EXISTS (SELECT 1 FROM bancasella_ordini_pagati p WHERE p.DocumentiId=t.DocumentiId AND COALESCE(p.codiceAutorizzazione,'')<>'') " &
                "AND NOT EXISTS (SELECT 1 FROM bancasella_log l WHERE l.Log=CONCAT(@chiave, t.id)) ORDER BY t.id LIMIT @max")
        End Using
        Dim fresh As New List(Of SilentCard)()
        For Each card As SilentCard In cards
            If Not WasSent(CardKey(card)) Then
                fresh.Add(card)
            ElseIf MarkCard(connectionString, card) Then
                Forget(CardKey(card))
            End If
        Next
        If fresh.Count = 0 Then Return
        SyncLock LastSilentNotice
            Dim last As DateTime
            If LastSilentNotice.TryGetValue(companyId, last) AndAlso nowUtc >= last AndAlso nowUtc < last.AddHours(24) Then Return
        End SyncLock
        Dim lines As New List(Of String) From {
            "La banca non ha comunicato l'esito di questi pagamenti con carta. Molti sono clienti che hanno rinunciato, ma qualcuno potrebbe aver pagato.",
            "Cerca ogni riferimento nel pannello della banca. Se il pagamento c'e, completa l'ordine dal gestionale oppure rimborsalo; se non c'e, non devi fare nulla."}
        For Each card As SilentCard In fresh
            lines.Add(card.Line)
        Next
        If Not send("Pagamenti con carta da verificare nel pannello della banca", lines.ToArray()) Then Return
        SyncLock LastSilentNotice
            LastSilentNotice(companyId) = nowUtc
        End SyncLock
        For Each card As SilentCard In fresh
            If Not MarkCard(connectionString, card) Then Remember(CardKey(card))
        Next
    End Sub

    Private Shared Sub ReadCards(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal orderFirst As Boolean, ByVal cards As List(Of SilentCard), ByVal sql As String)
        Try
            Using command As New MySqlCommand(sql, connection)
                command.Parameters.Add("@az", MySqlDbType.Int32).Value = companyId
                command.Parameters.Add("@ore", MySqlDbType.Int32).Value = SilentCardHours
                command.Parameters.Add("@max", MySqlDbType.Int32).Value = MaxRows
                command.Parameters.Add("@segno", MySqlDbType.VarChar, 100).Value = SilentMark
                command.Parameters.Add("@chiave", MySqlDbType.VarChar, 1000).Value = OrderFirstKey
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        Dim id As Long = Convert.ToInt64(reader(0), CultureInfo.InvariantCulture)
                        cards.Add(New SilentCard With {.Id = id, .OrderFirst = orderFirst, .Line = "Riferimento " &
                            If(orderFirst, Convert.ToString(reader(1), CultureInfo.InvariantCulture), BancaSellaPayFirst.ShopTransactionId(id) & " (nessun ordine)") &
                            ", " & Money(Convert.ToDecimal(reader(2), CultureInfo.InvariantCulture)) & ", " &
                            Convert.ToDateTime(reader(4), CultureInfo.InvariantCulture).ToString("dd/MM/yyyy HH:mm", CultureInfo.InvariantCulture) &
                            ", codice cliente " & Convert.ToString(reader(3), CultureInfo.InvariantCulture)})
                    End While
                End Using
            End Using
        Catch ex As MySqlException When ex.Number = 1146
            ' Tabella non installata su questo database: quel tipo di pagamento non c'e.
        End Try
    End Sub

    Private Shared Function MarkCard(ByVal connectionString As String, ByVal card As SilentCard) As Boolean
        If card.OrderFirst Then Return BancaSellaCallback.TryWriteLog(connectionString, String.Empty, OrderFirstKey & card.Id.ToString(CultureInfo.InvariantCulture))
        Try
            Using connection As New MySqlConnection(connectionString)
                connection.Open()
                ' Se nel frattempo la banca ha risposto non c'e nulla da segnare (0 righe) ed e giusto cosi.
                Using command As New MySqlCommand("UPDATE bancasella_checkout_tentativi SET Motivo=@segno WHERE Id=@id AND Stato='AVVIATO'", connection)
                    command.Parameters.Add("@segno", MySqlDbType.VarChar, 100).Value = SilentMark
                    command.Parameters.Add("@id", MySqlDbType.Int64).Value = card.Id
                    command.ExecuteNonQuery()
                End Using
            End Using
            Return True
        Catch ex As MySqlException
            Return False
        End Try
    End Function

    Private Shared Function CardKey(ByVal card As SilentCard) As String
        Return If(card.OrderFirst, "O", "C") & card.Id.ToString(CultureInfo.InvariantCulture)
    End Function

    Private Shared Function WasSent(ByVal key As String) As Boolean
        SyncLock SentNotMarked
            Return SentNotMarked.Contains(key)
        End SyncLock
    End Function

    Private Shared Sub Remember(ByVal key As String)
        SyncLock SentNotMarked
            SentNotMarked.Add(key)
        End SyncLock
    End Sub

    Private Shared Sub Forget(ByVal key As String)
        SyncLock SentNotMarked
            SentNotMarked.Remove(key)
        End SyncLock
    End Sub

    Private Shared Function Money(ByVal value As Decimal) As String
        Return value.ToString("0.00", CultureInfo.InvariantCulture).Replace("."c, ","c) & " euro"
    End Function

    Friend Shared Sub Log(ByVal text As String)
        Try
            KeepStoreLog.Info("pagamenti-fermi", text, HttpContext.Current)
        Catch
        End Try
    End Sub
End Class

' /controllo-pagamenti.ashx: solo POST in HTTPS, senza sessione, senza parametri; il corpo non si legge e la risposta e sempre vuota. L'azienda e quella dell'host.
' Lo chiama js/ks-payment-check.js; in seguito puo chiamarlo anche un programma, senza cambiare l'indirizzo.
Public Class KeepStoreStalledPaymentsHandler
    Implements IHttpHandler

    Public ReadOnly Property IsReusable As Boolean Implements IHttpHandler.IsReusable
        Get
            Return False
        End Get
    End Property

    Public Sub ProcessRequest(ByVal context As HttpContext) Implements IHttpHandler.ProcessRequest
        context.Response.Cache.SetCacheability(HttpCacheability.NoCache)
        context.Response.Cache.SetNoStore()
        If Not String.Equals(context.Request.HttpMethod, "POST", StringComparison.Ordinal) Then
            context.Response.AppendHeader("Allow", "POST")
            context.Response.StatusCode = 405
            Return
        End If
        Try
            Check(context)
        Catch ex As Exception
            KeepStoreStalledPayments.Log("errore=" & ex.GetType().Name)
        End Try
        context.Response.StatusCode = 204
    End Sub

    Private Shared Sub Check(ByVal context As HttpContext)
        If context.Request.QueryString.Count <> 0 OrElse Not IsHttps(context.Request) Then Return
        ' Un sito di prova non avvisa nessuno e non chiama PayPal.
        If Not KeepStoreTestIsolation.NativeSmtpAllowed() Then Return
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
        If tenant Is Nothing OrElse Not KeepStoreStalledPayments.TryEnter(tenant.CompanyId, DateTime.UtcNow) Then Return
        ' PayPal puo impiegare fino a 20 secondi per chiamata.
        context.Server.ScriptTimeout = 240
        Dim companyId As Integer = tenant.CompanyId
        Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        KeepStoreStalledPayments.RunLocked(connectionString, companyId,
            Sub() KeepStoreStalledPayments.Run(connectionString, companyId,
                Function(subject, lines) BancaSellaPayFirstEmail.SendToShop(connectionString, companyId, 0, subject, "pagamenti-fermi", lines),
                Function(attempt)
                    Dim cfg As PayPalCheckoutConfig = PayPalCheckoutConfig.LoadForCompanyPayment(attempt.AziendeId, attempt.PagamentiTipoId)
                    Return If(cfg IsNot Nothing AndAlso PayPalCheckoutSafetyPolicy.CanUseLiveCheckout(context, cfg), cfg, Nothing)
                End Function,
                Function(cfg) New PayPalOrdersV2Client(cfg), DateTime.UtcNow))
    End Sub

    ' Stessa regola di KeepStoreShopMailboxHandler (proxy davanti al sito).
    Private Shared Function IsHttps(ByVal request As HttpRequest) As Boolean
        Dim forwarded As String = request.Headers("X-Forwarded-Proto")
        If Not String.IsNullOrEmpty(forwarded) Then Return forwarded.Equals("https", StringComparison.OrdinalIgnoreCase)
        Return request.IsSecureConnection
    End Function
End Class
