Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' SITE-STALLED-PAYMENTS-1A: controllo dei pagamenti fermi di un'azienda. Riprende i pagamenti con carta senza ordine, avvisa il negozio degli incassi PayPal
' senza ordine, chiede alla banca l'esito delle carte senza risposta, segnala una volta al giorno quelle rimaste dubbie e libera i fondi PayPal abbandonati.
' Un avviso si segna solo dopo l'invio riuscito: se si ferma a meta si ripete, non si perde. Nessuna colonna nuova: valgono i campi esistenti.
Public NotInheritable Class KeepStoreStalledPayments
    Private Sub New()
    End Sub

    Public Const IntervalMinutes As Integer = 5
    Public Const SilentCardHours As Integer = 2
    Public Const AbandonedMinutes As Integer = 15
    Private Const MaxRows As Integer = 50
    Private Const MaxCards As Integer = 200
    ' Domande alla banca: prima domanda, quante per giro e per quanto tempo (ognuna dura al massimo 10 secondi).
    Private Const FirstQueryMinutes As Integer = 15
    Private Const MaxQueries As Integer = 5
    Private Const MaxQuerySeconds As Integer = 20
    Private Const LastRound As Integer = 3
    Private Const ConfirmedMark As String = "RIFIUTO_CONFERMATO"
    Private Const StalledKey As String = "KeepStore avviso PayPal fermo tentativo="
    Private Const OrderFirstKey As String = "KeepStore avviso carta senza esito tentativo="

    Private Shared ReadOnly LastRun As New Dictionary(Of Integer, DateTime)()
    Private Shared ReadOnly LastSilentNotice As New Dictionary(Of Integer, DateTime)()
    ' Avvisi partiti ma non ancora segnati nel database: si riprova a segnarli, non a spedirli.
    Private Shared ReadOnly SentNotMarked As New HashSet(Of String)()

    ' Domande gia fatte, per tentativo. Solo in memoria: dopo un riavvio si rifanno, e chiedere non cambia nulla.
    Private Shared ReadOnly Notes As New Dictionary(Of Long, QueryNote)()
    Private Shared ReadOnly DeniedSince As New Dictionary(Of String, DateTime)()

    Private NotInheritable Class QueryNote
        Public Round As Integer
        Public LastTry As DateTime
        Public Answer As CardBankAnswer
    End Class

    Private NotInheritable Class SilentCard
        Public Id As Long
        Public OrderFirst As Boolean
        Public Line As String = String.Empty
        Public Unique As Boolean
        Public Reference As String = String.Empty
        Public ShopLogin As String = String.Empty
        Public State As String = String.Empty
        Public BankReference As String = String.Empty
        Public Mark As String = String.Empty
        Public Minutes As Long
        Public Answer As CardBankAnswer

        Public ReadOnly Property Refused As Boolean
            Get
                Return State = BancaSellaPayFirst.StateRefused
            End Get
        End Property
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
                          ByVal configFor As Func(Of PayPalAttemptRecord, PayPalCheckoutConfig), ByVal clientFor As Func(Of PayPalCheckoutConfig, PayPalOrdersV2Client), ByVal nowUtc As DateTime,
                          Optional ByVal askBank As Func(Of String, String, CardBankAnswer) = Nothing)
        If companyId <= 0 Then Return
        [Step]("carta", companyId, Sub() BancaSellaPayFirstEmail.SweepAndDispatch(connectionString, companyId))
        [Step]("incassi", companyId, Sub() NotifyOrphans(companyId, send))
        [Step]("incassi-fermi", companyId, Sub() NotifyStalled(connectionString, companyId, send))
        [Step]("banca", companyId, Sub() KeepStoreStalledPayments.AskBank(connectionString, companyId, askBank, nowUtc))
        [Step]("senza-esito", companyId, Sub() NotifySilentCards(connectionString, companyId, send, nowUtc, askBank IsNot Nothing))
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
    ' SITE-CARD-STATUS-QUERY-1A: il sito chiede alla banca (15 minuti, 2 ore e 24 ore dopo l'avvio). Solo un incasso certo crea l'ordine; tutto il resto lo decide il negozio.
    Private Shared Sub AskBank(ByVal connectionString As String, ByVal companyId As Integer, ByVal ask As Func(Of String, String, CardBankAnswer), ByVal nowUtc As DateTime)
        If ask Is Nothing Then Return
        Dim due As New List(Of SilentCard)()
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            ' A blocchi, tutti: chi e gia stato chiesto non deve nascondere gli altri.
            Dim before As Long = Long.MaxValue
            Dim page As List(Of SilentCard)
            Do
                page = New List(Of SilentCard)()
                ReadPayFirst(connection, companyId, page, "SELECT " & PayFirstColumns & " FROM bancasella_checkout_tentativi WHERE AziendeId=@az AND Id<@prima AND Stato IN ('AVVIATO','KO') AND COALESCE(Motivo,'')='' " &
                         "AND DataAvvio > DATE_SUB(NOW(), INTERVAL " & Number(BancaSellaPayFirst.QueryMaxHours) & " HOUR) AND DataAvvio <= DATE_SUB(NOW(), INTERVAL " & Number(FirstQueryMinutes) & " MINUTE) ORDER BY Id DESC LIMIT @max", before)
                If page.Count = 0 Then Exit Do
                before = page(page.Count - 1).Id
                due.AddRange(page.FindAll(Function(card) card.Unique AndAlso NoteOf(card).Round < RoundOf(card.Minutes)))
            Loop While page.Count = MaxCards
        End Using
        due.Sort(Function(x, y)
                     Dim order As Integer = NoteOf(x).LastTry.CompareTo(NoteOf(y).LastTry)
                     Return If(order <> 0, order, x.Id.CompareTo(y.Id))
                 End Function)
        Dim clock As Diagnostics.Stopwatch = Diagnostics.Stopwatch.StartNew()
        Dim unreachable As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        Dim asked As Integer = 0
        For Each card As SilentCard In due
            If asked >= MaxQueries OrElse clock.Elapsed.TotalSeconds > MaxQuerySeconds Then Exit For
            If unreachable.Contains(card.ShopLogin) OrElse IsDenied(companyId, card.ShopLogin, nowUtc) Then Continue For
            asked += 1
            Dim answer As CardBankAnswer = ask(card.ShopLogin, card.Reference)
            If answer Is Nothing Then answer = New CardBankAnswer()
            Dim round As Integer = RoundOf(card.Minutes)
            If answer.Kind = CardBankAnswerKind.ServiceDenied OrElse answer.Kind = CardBankAnswerKind.Unreachable Then
                ' Nessuna risposta sul pagamento: si riprova, senza consumare il momento della domanda.
                round = NoteOf(card).Round
                If answer.Kind = CardBankAnswerKind.Unreachable Then unreachable.Add(card.ShopLogin) Else Deny(companyId, card.ShopLogin, nowUtc)
            End If
            If answer.Kind = CardBankAnswerKind.Paid Then
                Dim result As CardPayFirstResult = BancaSellaPayFirst.ProcessBankAnswer(connectionString, companyId, card.Id, answer)
                If result Is Nothing Then
                    answer = New CardBankAnswer() With {.Kind = CardBankAnswerKind.NotMatching, .Code = answer.Code}
                Else
                    BancaSellaCallback.TryWriteLog(connectionString, String.Empty, "Pagamento trovato chiedendo alla banca. Riferimento=" & card.Reference & " esito=" & result.Outcome.ToString())
                    BancaSellaPayFirstEmail.Dispatch(connectionString, result)
                End If
            End If
            SaveNote(card, New QueryNote With {.Round = round, .LastTry = nowUtc, .Answer = answer})
            Log("step=banca tentativo=" & card.Id.ToString(CultureInfo.InvariantCulture) & " esito=" & answer.Kind.ToString() & " codice=" & answer.Code)
            ' Ultima domanda e stesso rifiuto gia comunicato dalla banca: non c'e piu nulla da controllare.
            If round >= LastRound AndAlso SameRefusal(card, answer) Then SetMark(connectionString, card, String.Empty, ConfirmedMark)
        Next
    End Sub

    Private Shared Function RoundOf(ByVal minutes As Long) As Integer
        Return If(minutes >= 24 * 60, LastRound, If(minutes >= SilentCardHours * 60, 2, 1))
    End Function

    Private Shared Function SameRefusal(ByVal card As SilentCard, ByVal answer As CardBankAnswer) As Boolean
        Return answer.Kind = CardBankAnswerKind.Refused AndAlso card.Refused AndAlso card.BankReference.Length > 0 AndAlso
               String.Equals(card.BankReference, answer.BankTransactionId, StringComparison.Ordinal)
    End Function

    Private Shared Function NoteOf(ByVal card As SilentCard) As QueryNote
        Dim note As QueryNote = Nothing
        SyncLock Notes
            If Not Notes.TryGetValue(card.Id, note) Then note = New QueryNote()
        End SyncLock
        Return note
    End Function

    Private Shared Sub SaveNote(ByVal card As SilentCard, ByVal note As QueryNote)
        SyncLock Notes
            If Notes.Count > 2000 Then
                For Each id As Long In New List(Of Long)(Notes.Keys)
                    If Notes(id).LastTry < note.LastTry.AddDays(-3) Then Notes.Remove(id)
                Next
            End If
            Notes(card.Id) = note
        End SyncLock
    End Sub

    ' Negozio non autorizzato dalla banca a questo servizio: si riprova dopo un giorno.
    Private Shared Function IsDenied(ByVal companyId As Integer, ByVal shopLogin As String, ByVal nowUtc As DateTime) As Boolean
        Dim since As DateTime
        SyncLock DeniedSince
            Return DeniedSince.TryGetValue(Number(companyId) & "|" & shopLogin.ToUpperInvariant(), since) AndAlso nowUtc >= since AndAlso nowUtc < since.AddHours(24)
        End SyncLock
    End Function

    Private Shared Sub Deny(ByVal companyId As Integer, ByVal shopLogin As String, ByVal nowUtc As DateTime)
        SyncLock DeniedSince
            DeniedSince(Number(companyId) & "|" & shopLogin.ToUpperInvariant()) = nowUtc
        End SyncLock
    End Sub

    ' True = da segnalare adesso. Senza una risposta chiara si segnala sempre: al massimo si aspetta la domanda successiva.
    Private Shared Function MustNotify(ByVal companyId As Integer, ByVal card As SilentCard, ByVal canAsk As Boolean, ByVal nowUtc As DateTime) As Boolean
        If Not canAsk OrElse Not card.Unique Then Return Not card.Refused
        Dim note As QueryNote = NoteOf(card)
        card.Answer = note.Answer
        If card.Mark = BancaSellaPayFirst.MarkReserved OrElse card.Minutes >= BancaSellaPayFirst.QueryMaxHours * 60 Then Return True
        If IsDenied(companyId, card.ShopLogin, nowUtc) Then Return True
        If note.Answer Is Nothing Then Return False
        If note.Answer.Kind = CardBankAnswerKind.Unreachable OrElse note.Answer.Kind = CardBankAnswerKind.ServiceDenied Then Return True
        If note.Round < 2 Then Return False
        If SameRefusal(card, note.Answer) Then Return False
        If note.Answer.Kind = CardBankAnswerKind.NotFound AndAlso Not card.Refused Then Return note.Round >= LastRound
        Return True
    End Function

    ' Una e-mail al giorno per azienda; subito, pero, se la banca dice che c'e del denaro da sistemare.
    Private Shared Sub NotifySilentCards(ByVal connectionString As String, ByVal companyId As Integer, ByVal send As Func(Of String, String(), Boolean), ByVal nowUtc As DateTime, ByVal canAsk As Boolean)
        Dim cards As New List(Of SilentCard)()
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            ' Prima si paga: il segno sta in Motivo, che la risposta della banca riscrive. IN_AVVISO qui = avviso interrotto a meta, si riprende.
            ' Si leggono tutti, a blocchi: un pagamento da sistemare non resta nascosto dietro quelli che aspettano ancora.
            Dim before As Long = Long.MaxValue
            Dim block As List(Of SilentCard)
            Do
                block = New List(Of SilentCard)()
                ReadPayFirst(connection, companyId, block, "SELECT " & PayFirstColumns & " FROM bancasella_checkout_tentativi WHERE AziendeId=@az AND Id<@prima AND COALESCE(Motivo,'') IN ('','" & BancaSellaPayFirst.MarkReserved & "') " &
                    "AND (Stato='AVVIATO' OR (Stato='KO' AND DataAvvio > DATE_SUB(NOW(), INTERVAL 7 DAY))) AND DataAvvio < DATE_SUB(NOW(), INTERVAL " & Number(SilentCardHours) & " HOUR) ORDER BY Id DESC LIMIT @max", before)
                If block.Count = 0 Then Exit Do
                before = block(block.Count - 1).Id
                cards.AddRange(block)
            Loop While block.Count = MaxCards
            ' Prima l'ordine: solo ordini non pagati, anche annullati (il cliente puo aver pagato lo stesso); il segno sta nel registro.
            ' La banca non si interroga: il riferimento numero/anno si ripete a ogni tentativo.
            ReadOrderFirst(connection, companyId, cards)
        End Using
        Dim fresh As New List(Of SilentCard)()
        For Each card As SilentCard In cards
            If WasSent(CardKey(card)) Then
                If MarkCard(connectionString, card) Then Forget(CardKey(card))
            ElseIf card.OrderFirst OrElse MustNotify(companyId, card, canAsk, nowUtc) Then
                fresh.Add(card)
            End If
        Next
        If fresh.Count = 0 Then Return
        ' Al massimo MaxCards tentativi per e-mail, prima quelli con del denaro da sistemare; gli altri nella prossima.
        Dim chosen As List(Of SilentCard) = fresh.FindAll(Function(card) Not card.OrderFirst)
        chosen.Sort(Function(x, y)
                        Dim order As Integer = IsMoney(y.Answer).CompareTo(IsMoney(x.Answer))
                        If order = 0 Then order = x.Refused.CompareTo(y.Refused)
                        Return If(order <> 0, order, x.Id.CompareTo(y.Id))
                    End Function)
        If chosen.Count > MaxCards Then chosen.RemoveRange(MaxCards, chosen.Count - MaxCards)
        chosen.AddRange(fresh.FindAll(Function(card) card.OrderFirst))
        fresh = chosen
        If Not fresh.Exists(Function(card) IsMoney(card.Answer)) Then
            SyncLock LastSilentNotice
                Dim last As DateTime
                If LastSilentNotice.TryGetValue(companyId, last) AndAlso nowUtc >= last AndAlso nowUtc < last.AddHours(24) Then Return
            End SyncLock
        End If
        ' Si prenota prima di spedire: da qui il sito non crea da solo un ordine che il negozio potrebbe inserire a mano.
        fresh = fresh.FindAll(Function(card) card.OrderFirst OrElse SetMark(connectionString, card, card.Mark, BancaSellaPayFirst.MarkReserved))
        If fresh.Count = 0 Then Return
        Dim sent As Boolean = False
        Try
            sent = send("Pagamenti con carta da verificare nel pannello della banca", NoticeLines(fresh))
        Finally
            If Not sent Then
                For Each card As SilentCard In fresh
                    If Not card.OrderFirst Then SetMark(connectionString, card, BancaSellaPayFirst.MarkReserved, String.Empty)
                Next
            End If
        End Try
        If Not sent Then Return
        SyncLock LastSilentNotice
            LastSilentNotice(companyId) = nowUtc
        End SyncLock
        For Each card As SilentCard In fresh
            If Not MarkCard(connectionString, card) Then Remember(CardKey(card))
        Next
    End Sub

    Private Shared Function NoticeLines(ByVal cards As List(Of SilentCard)) As String()
        Dim lines As New List(Of String) From {
            "Di questi pagamenti con carta il sito non ha un esito certo. Molti sono clienti che hanno rinunciato, ma qualcuno potrebbe aver pagato.",
            "Cerca ogni riferimento nel pannello della banca. Se il pagamento c'e, completa l'ordine dal gestionale oppure rimborsalo; se non c'e, non devi fare nulla."}
        Dim missing As New List(Of String)()
        For Each card As SilentCard In cards
            If card.Answer IsNot Nothing AndAlso card.Answer.Kind = CardBankAnswerKind.NotFound AndAlso Not card.Refused Then
                missing.Add(card.Reference)
            Else
                lines.Add(card.Line & Explain(card))
            End If
        Next
        If missing.Count > 0 Then lines.Add("La banca non trova nessun pagamento per questi riferimenti (di solito il cliente ha rinunciato): " & String.Join(", ", missing.ToArray()))
        Return lines.ToArray()
    End Function

    Private Shared Function IsMoney(ByVal answer As CardBankAnswer) As Boolean
        If answer Is Nothing Then Return False
        Return answer.Kind = CardBankAnswerKind.Authorized OrElse answer.Kind = CardBankAnswerKind.PartlyCollected OrElse
               answer.Kind = CardBankAnswerKind.NotMatching OrElse answer.Kind = CardBankAnswerKind.Cancelled
    End Function

    Private Shared Function Explain(ByVal card As SilentCard) As String
        Dim text As String = If(card.Refused, ". Una carta e stata rifiutata, il cliente potrebbe aver riprovato", String.Empty)
        If card.Answer Is Nothing Then Return text
        Select Case card.Answer.Kind
            Case CardBankAnswerKind.Authorized
                Return text & ". La banca dice: AUTORIZZATO ma non ancora incassato"
            Case CardBankAnswerKind.PartlyCollected
                Return text & ". La banca dice: autorizzato, incasso diverso dall'importo"
            Case CardBankAnswerKind.Cancelled
                Return text & ". La banca dice: annullato o rimborsato"
            Case CardBankAnswerKind.NotMatching
                Return text & ". La banca dice: PAGATO, ma i dati non corrispondono a quelli del sito"
            Case CardBankAnswerKind.Refused
                Return text & ". La banca dice: rifiutato"
            Case CardBankAnswerKind.NotFound
                Return text & ". La banca dice: nessun pagamento trovato"
            Case CardBankAnswerKind.ServiceDenied
                Return text & ". Il negozio non e autorizzato a chiedere l'esito alla banca (codice " & card.Answer.Code & ")"
            Case CardBankAnswerKind.Unreachable
                Return text & ". La banca non ha risposto alla domanda del sito"
            Case Else
                Return text & ". Risposta della banca non chiara (codice " & card.Answer.Code & ")"
        End Select
    End Function

    Private Const PayFirstColumns As String = "Id, Chiave, ShopLogin, Importo, UtentiId, DataAvvio, Stato, COALESCE(RiferimentoBanca,''), COALESCE(Motivo,''), TIMESTAMPDIFF(MINUTE, DataAvvio, NOW())"

    Private Shared Sub ReadPayFirst(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal cards As List(Of SilentCard), ByVal sql As String, Optional ByVal before As Long = 0)
        Try
            Using command As New MySqlCommand(sql, connection)
                command.Parameters.Add("@az", MySqlDbType.Int32).Value = companyId
                command.Parameters.Add("@max", MySqlDbType.Int32).Value = MaxCards
                If before > 0 Then command.Parameters.Add("@prima", MySqlDbType.Int64).Value = before
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        Dim id As Long = Convert.ToInt64(reader(0), CultureInfo.InvariantCulture)
                        Dim key As String = Convert.ToString(reader(1), CultureInfo.InvariantCulture)
                        Dim reference As String = BancaSellaPayFirst.ShopTransactionId(id, key)
                        cards.Add(New SilentCard With {.Id = id, .Unique = BancaSellaPayFirst.HasUniqueReference(key), .Reference = reference, .ShopLogin = Convert.ToString(reader(2), CultureInfo.InvariantCulture),
                            .State = Convert.ToString(reader(6), CultureInfo.InvariantCulture), .BankReference = Convert.ToString(reader(7), CultureInfo.InvariantCulture),
                            .Mark = Convert.ToString(reader(8), CultureInfo.InvariantCulture), .Minutes = Convert.ToInt64(reader(9), CultureInfo.InvariantCulture),
                            .Line = CardLine(reference & " (nessun ordine)", reader(3), reader(5), reader(4))})
                    End While
                End Using
            End Using
        Catch ex As MySqlException When ex.Number = 1146
            ' Tabella non installata su questo database: quel tipo di pagamento non c'e.
        End Try
    End Sub

    Private Shared Sub ReadOrderFirst(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal cards As List(Of SilentCard))
        Try
            Using command As New MySqlCommand(
                "SELECT t.id, CONCAT(COALESCE(d.NDocumento,0),'/',COALESCE(YEAR(d.DataDocumento),0),IF(COALESCE(d.StatiId,0)=3,' (ordine annullato)',' (ordine gia registrato, non pagato)')), t.Importo, t.UtentiId, t.DataAvvio FROM bancasella_tentativi t " &
                "JOIN documenti d ON d.id=t.DocumentiId AND d.AziendeId=t.AziendeId WHERE t.AziendeId=@az AND t.Stato='AVVIATO' AND t.DataAvvio < DATE_SUB(NOW(), INTERVAL @ore HOUR) " &
                "AND COALESCE(d.Pagato,0)=0 AND NOT EXISTS (SELECT 1 FROM bancasella_ordini_pagati p WHERE p.DocumentiId=t.DocumentiId AND COALESCE(p.codiceAutorizzazione,'')<>'') " &
                "AND NOT EXISTS (SELECT 1 FROM bancasella_log l WHERE l.Log=CONCAT(@chiave, t.id)) ORDER BY t.id LIMIT @max", connection)
                command.Parameters.Add("@az", MySqlDbType.Int32).Value = companyId
                command.Parameters.Add("@ore", MySqlDbType.Int32).Value = SilentCardHours
                command.Parameters.Add("@max", MySqlDbType.Int32).Value = MaxRows
                command.Parameters.Add("@chiave", MySqlDbType.VarChar, 1000).Value = OrderFirstKey
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        cards.Add(New SilentCard With {.Id = Convert.ToInt64(reader(0), CultureInfo.InvariantCulture), .OrderFirst = True,
                            .Line = CardLine(Convert.ToString(reader(1), CultureInfo.InvariantCulture), reader(2), reader(4), reader(3))})
                    End While
                End Using
            End Using
        Catch ex As MySqlException When ex.Number = 1146
        End Try
    End Sub

    Private Shared Function CardLine(ByVal reference As String, ByVal amount As Object, ByVal started As Object, ByVal customer As Object) As String
        Return "Riferimento " & reference & ", " & Money(Convert.ToDecimal(amount, CultureInfo.InvariantCulture)) & ", " &
               Convert.ToDateTime(started, CultureInfo.InvariantCulture).ToString("dd/MM/yyyy HH:mm", CultureInfo.InvariantCulture) &
               ", codice cliente " & Convert.ToString(customer, CultureInfo.InvariantCulture)
    End Function

    ' Cambia il segno solo se il tentativo e ancora come e stato letto. False = nel frattempo la banca ha risposto.
    Private Shared Function SetMark(ByVal connectionString As String, ByVal card As SilentCard, ByVal expected As String, ByVal value As String) As Boolean
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Using transaction As MySqlTransaction = connection.BeginTransaction()
                Using check As New MySqlCommand("SELECT COUNT(*) FROM bancasella_checkout_tentativi WHERE Id=@id AND Stato=@stato AND COALESCE(Motivo,'')=@atteso FOR UPDATE", connection, transaction)
                    check.Parameters.Add("@id", MySqlDbType.Int64).Value = card.Id
                    check.Parameters.Add("@stato", MySqlDbType.VarChar, 16).Value = card.State
                    check.Parameters.Add("@atteso", MySqlDbType.VarChar, 100).Value = expected
                    If Convert.ToInt64(check.ExecuteScalar(), CultureInfo.InvariantCulture) <> 1L Then Return False
                End Using
                Using command As New MySqlCommand("UPDATE bancasella_checkout_tentativi SET Motivo=@segno WHERE Id=@id", connection, transaction)
                    command.Parameters.Add("@segno", MySqlDbType.VarChar, 100).Value = value
                    command.Parameters.Add("@id", MySqlDbType.Int64).Value = card.Id
                    command.ExecuteNonQuery()
                End Using
                transaction.Commit()
                Return True
            End Using
        End Using
    End Function

    ' Dopo l'invio. Se nel frattempo la banca ha risposto non c'e nulla da segnare ed e giusto cosi.
    Private Shared Function MarkCard(ByVal connectionString As String, ByVal card As SilentCard) As Boolean
        If card.OrderFirst Then Return BancaSellaCallback.TryWriteLog(connectionString, String.Empty, OrderFirstKey & card.Id.ToString(CultureInfo.InvariantCulture))
        Try
            SetMark(connectionString, card, BancaSellaPayFirst.MarkReserved, BancaSellaPayFirst.MarkNotified)
            Return True
        Catch ex As MySqlException
            Return False
        End Try
    End Function

    Private Shared Function Number(ByVal value As Integer) As String
        Return value.ToString(CultureInfo.InvariantCulture)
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
        ' Un sito di prova non avvisa nessuno e non chiama ne PayPal ne la banca.
        If Not KeepStoreTestIsolation.NativeSmtpAllowed() Then Return
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
        If tenant Is Nothing OrElse Not KeepStoreStalledPayments.TryEnter(tenant.CompanyId, DateTime.UtcNow) Then Return
        ' PayPal puo impiegare fino a 20 secondi per chiamata, le domande alla banca fino a 30 in tutto.
        context.Server.ScriptTimeout = 270
        Dim companyId As Integer = tenant.CompanyId
        Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        KeepStoreStalledPayments.RunLocked(connectionString, companyId,
            Sub() KeepStoreStalledPayments.Run(connectionString, companyId,
                Function(subject, lines) BancaSellaPayFirstEmail.SendToShop(connectionString, companyId, 0, subject, "pagamenti-fermi", lines),
                Function(attempt)
                    Dim cfg As PayPalCheckoutConfig = PayPalCheckoutConfig.LoadForCompanyPayment(attempt.AziendeId, attempt.PagamentiTipoId)
                    Return If(cfg IsNot Nothing AndAlso PayPalCheckoutSafetyPolicy.CanUseLiveCheckout(context, cfg), cfg, Nothing)
                End Function,
                Function(cfg) New PayPalOrdersV2Client(cfg), DateTime.UtcNow, AddressOf BancaSellaStatusQuery.Ask))
    End Sub

    ' Stessa regola di KeepStoreShopMailboxHandler (proxy davanti al sito).
    Private Shared Function IsHttps(ByVal request As HttpRequest) As Boolean
        Dim forwarded As String = request.Headers("X-Forwarded-Proto")
        If Not String.IsNullOrEmpty(forwarded) Then Return forwarded.Equals("https", StringComparison.OrdinalIgnoreCase)
        Return request.IsSecureConnection
    End Function
End Class
