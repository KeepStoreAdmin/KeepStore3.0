Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization
Imports System.IO
Imports System.Text
Imports System.Web
Imports System.Xml
Imports System.Xml.Serialization
Imports MySql.Data.MySqlClient

' BANCASELLA-PAY-FIRST-S2S-1A: con la carta e ConfermaOrdinePrimaPagamento = 0 l'ordine nasce solo quando la banca conferma il pagamento,
' anche se il cliente non torna sul sito. «Conferma ordine» salva un tentativo (nessun documento, nessun numero) con la bozza del checkout; la
' notifica server-to-server e il ritorno del cliente chiamano lo stesso metodo, che crea il documento con la stessa routine del checkout.
' Stati del tentativo: AVVIATO -> KO oppure PAGATO -> CREATO oppure SENZA_ORDINE. Ogni passaggio e condizionato allo stato di partenza.
' Il pagamento si scrive in una transazione propria, prima dell'ordine: qualunque cosa succeda dopo, resta registrato.
' Il modulo non usa la sessione del cliente. Nessun dato del cliente nel registro.

Public Enum CardPayFirstOutcome
    Ignored = 0
    Rejected = 1
    Refused = 2
    Created = 3
    AlreadyCreated = 4
    Pending = 5
    NoOrder = 6
End Enum

Public Enum CardPayFirstVerdict
    Reject = 0
    Ignore = 1
    Refuse = 2
    Paid = 3
    Repeat = 4
    SecondCharge = 5
    Mismatch = 6
End Enum

Public NotInheritable Class CardPayFirstAttempt
    Public Property Id As Long
    Public Property Key As String = String.Empty
    Public Property RequestId As String = String.Empty
    Public Property CompanyId As Integer
    Public Property LoginId As Long
    Public Property UtentiId As Long
    Public Property ShopLogin As String = String.Empty
    Public Property Amount As Decimal
    Public Property Currency As String = String.Empty
    Public Property State As String = String.Empty
    Public Property Data As String = String.Empty
    Public Property AuthorizationCode As String = String.Empty
    Public Property BankReference As String = String.Empty
    Public Property DocumentId As Integer
    Public Property Reason As String = String.Empty
End Class

Public NotInheritable Class CardPayFirstResult
    Public Property Reference As String = String.Empty
    Public Property Outcome As CardPayFirstOutcome = CardPayFirstOutcome.Ignored
    Public Property AttemptId As Long
    Public Property CompanyId As Integer
    Public Property LoginId As Long
    Public Property UtentiId As Long
    Public Property Amount As Decimal
    Public Property DocumentId As Integer
    Public Property DocumentNumber As Long
    Public Property Reason As String = String.Empty
    ' Un secondo incasso sullo stesso tentativo (codice di autorizzazione diverso): va avvisato il negozio.
    Public Property SecondCharge As Boolean
End Class

Public NotInheritable Class BancaSellaPayFirst
    Private Sub New()
    End Sub

    Public Const StateStarted As String = "AVVIATO"
    Public Const StateRefused As String = "KO"
    Public Const StatePaid As String = "PAGATO"
    Public Const StateOrdered As String = "CREATO"
    Public Const StateNoOrder As String = "SENZA_ORDINE"
    ' SITE-CARD-STATUS-QUERY-1A: segni in Motivo di un tentativo ancora aperto o rifiutato. Prenotato prima dell'invio dell'avviso, segnalato dopo.
    Public Const MarkReserved As String = "IN_AVVISO"
    Public Const MarkNotified As String = "AVVISATO"
    Public Const ReasonNotified As String = "SEGNALATO"
    Public Const QueryMaxHours As Integer = 48
    Public Const RetryAfterMinutes As Integer = 5
    Private Const ReferencePrefix As String = "PF"
    Private Const CustomInfoKey As String = "tentativopf"
    Private Const PartSeparator As String = "*P1*"
    Private Const Columns As String = "Id, Chiave, RequestId, AziendeId, LoginId, UtentiId, ShopLogin, Importo, Valuta, Stato, Dati, CodiceAutorizzazione, COALESCE(DocumentiId,0), Motivo, COALESCE(RiferimentoBanca,'')"

    Private Shared ReadOnly LocalGate As New Object()

    ' Motivo per cui un pagamento riuscito non puo diventare un ordine: definitivo, serve il negozio.
    Private NotInheritable Class NoOrderException
        Inherits Exception
        Public Sub New(ByVal reason As String)
            MyBase.New(reason)
        End Sub
    End Class

    ' ---------------------------------------------------------------- funzioni pure

    ' Il riferimento mandato alla banca: numero del tentativo e una parte casuale, diversa in ogni installazione (anche con lo stesso negozio in banca).
    ' I tentativi nati prima di SITE-CARD-STATUS-QUERY-1A tengono quello con cui sono partiti: il solo numero.
    Public Shared Function ShopTransactionId(ByVal attemptId As Long, ByVal attemptKey As String) As String
        Dim number As String = ReferencePrefix & attemptId.ToString(CultureInfo.InvariantCulture)
        Return If(HasUniqueReference(attemptKey), number & "X" & Cut(attemptKey, 12).ToUpperInvariant(), number)
    End Function

    ' Chiave casuale con un segno fisso: una chiave vecchia (Guid) in quella posizione ha sempre 4.
    Public Shared Function NewKey() As String
        Return Guid.NewGuid().ToString("N", CultureInfo.InvariantCulture).Remove(12, 1).Insert(12, "f")
    End Function

    ' False = riferimento vecchio, che un'altra installazione con lo stesso negozio in banca potrebbe ripetere: non si chiede alla banca.
    Public Shared Function HasUniqueReference(ByVal attemptKey As String) As Boolean
        Return attemptKey IsNot Nothing AndAlso attemptKey.Length = 32 AndAlso attemptKey(12) = "f"c
    End Function

    Public Shared Function BuildCustomInfo(ByVal attemptKey As String, ByVal site As String) As String
        Return CustomInfoKey & "=" & attemptKey & PartSeparator & "sito=" & If(site, String.Empty)
    End Function

    Public Shared Function TryParseCustomInfo(ByVal customInfo As String, ByRef attemptKey As String, ByRef site As String) As Boolean
        attemptKey = String.Empty
        site = String.Empty
        If String.IsNullOrEmpty(customInfo) Then Return False
        Dim parts As String() = customInfo.Split(New String() {PartSeparator}, StringSplitOptions.None)
        If parts.Length > 2 Then Return False
        Dim prefix As String = CustomInfoKey & "="
        If Not parts(0).StartsWith(prefix, StringComparison.OrdinalIgnoreCase) Then Return False
        Dim normalized As String = String.Empty
        If Not OrderDurableIdempotencyService.TryNormalizeRequestId(parts(0).Substring(prefix.Length).Trim(), normalized) Then Return False
        attemptKey = normalized
        If parts.Length = 2 AndAlso parts(1).StartsWith("sito=", StringComparison.OrdinalIgnoreCase) Then site = parts(1).Substring(5).Trim()
        Return True
    End Function

    ' Che cosa vale la risposta della banca per questo tentativo. loginOfCompany = il negozio che parla e dell'azienda del tentativo.
    Public Shared Function Judge(ByVal fields As BancaSellaDecrypted, ByVal attempt As CardPayFirstAttempt, ByVal receivedLogin As String,
                                 ByVal loginOfCompany As Boolean) As CardPayFirstVerdict
        If fields Is Nothing OrElse attempt Is Nothing Then Return CardPayFirstVerdict.Reject
        If Not loginOfCompany OrElse Not BancaSellaCallback.SameLogin(receivedLogin, attempt.ShopLogin) Then Return CardPayFirstVerdict.Reject
        If Not String.Equals(If(fields.ShopTransactionId, String.Empty).Trim(), ShopTransactionId(attempt.Id, attempt.Key), StringComparison.Ordinal) Then Return CardPayFirstVerdict.Reject
        Dim result As String = If(fields.TransactionResult, String.Empty).Trim().ToUpperInvariant()
        If result = "KO" Then Return If(attempt.State = StateStarted, CardPayFirstVerdict.Refuse, CardPayFirstVerdict.Ignore)
        If result <> "OK" Then Return CardPayFirstVerdict.Ignore
        Dim code As String = If(fields.AuthorizationCode, String.Empty).Trim()
        If code.Length = 0 Then Return CardPayFirstVerdict.Ignore
        If attempt.State <> StateStarted AndAlso attempt.State <> StateRefused Then
            ' La stessa operazione della banca e sempre lo stesso incasso, anche se il codice arriva scritto in un altro modo.
            If attempt.BankReference.Length > 0 AndAlso String.Equals(Cut(If(fields.BankTransactionId, String.Empty).Trim(), 50), attempt.BankReference, StringComparison.Ordinal) Then Return CardPayFirstVerdict.Repeat
            Return If(String.Equals(Cut(code, 50), attempt.AuthorizationCode, StringComparison.Ordinal), CardPayFirstVerdict.Repeat, CardPayFirstVerdict.SecondCharge)
        End If
        Dim currency As String = If(fields.Currency, String.Empty).Trim()
        If currency.Length > 0 AndAlso Not String.Equals(currency, attempt.Currency, StringComparison.Ordinal) Then Return CardPayFirstVerdict.Mismatch
        Dim amount As Decimal
        If Not Decimal.TryParse(If(fields.Amount, String.Empty).Trim(), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, amount) OrElse
           amount <> attempt.Amount Then Return CardPayFirstVerdict.Mismatch
        Return CardPayFirstVerdict.Paid
    End Function

    Public Shared Function SerializeDraft(ByVal draft As CheckoutDraftState) As String
        Dim text As New StringBuilder()
        Dim settings As New XmlWriterSettings() With {.NewLineHandling = NewLineHandling.Entitize, .OmitXmlDeclaration = True}
        Using writer As XmlWriter = XmlWriter.Create(text, settings)
            Dim serializer As New XmlSerializer(GetType(CheckoutDraftState))
            serializer.Serialize(writer, draft)
        End Using
        Return text.ToString()
    End Function

    ' Nothing se il testo non e una bozza integra (impronta ricalcolata uguale a quella salvata).
    Public Shared Function DeserializeDraft(ByVal data As String) As CheckoutDraftState
        If String.IsNullOrEmpty(data) Then Return Nothing
        Try
            Dim serializer As New XmlSerializer(GetType(CheckoutDraftState))
            Using reader As New StringReader(data)
                Using xml As XmlReader = XmlReader.Create(reader, New XmlReaderSettings() With {.DtdProcessing = DtdProcessing.Prohibit})
                    Dim draft As CheckoutDraftState = TryCast(serializer.Deserialize(xml), CheckoutDraftState)
                    If draft Is Nothing OrElse Not String.Equals(CheckoutDraftService.ComputeFingerprint(draft), draft.Fingerprint, StringComparison.Ordinal) Then Return Nothing
                    Return draft
                End Using
            End Using
        Catch
            Return Nothing
        End Try
    End Function

    ' ---------------------------------------------------------------- tentativo

    ' Lo stesso invio ripetuto (stessa bozza, stesso importo e negozio) riusa il tentativo aperto. Le eccezioni escono a chi chiama.
    Public Shared Function StartOrReuse(ByVal connectionString As String, ByVal draft As CheckoutDraftState, ByVal shopLogin As String) As CardPayFirstAttempt
        If draft Is Nothing OrElse draft.CompanyId <= 0 OrElse draft.LoginId <= 0 OrElse draft.UtentiId <= 0 OrElse
           draft.Total <= 0D OrElse Not BancaSellaCallback.IsValidStartLogin(shopLogin) Then Return Nothing
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Using find As New MySqlCommand("SELECT " & Columns & " FROM bancasella_checkout_tentativi WHERE LoginId=?login AND AziendeId=?azienda AND Stato=?stato AND RequestId=?request AND Importo=?importo AND ShopLogin=?negozio AND COALESCE(Motivo,'')='' ORDER BY Id DESC LIMIT 1", connection)
                find.Parameters.Add("?login", MySqlDbType.Int64).Value = draft.LoginId
                find.Parameters.Add("?azienda", MySqlDbType.Int32).Value = draft.CompanyId
                find.Parameters.Add("?stato", MySqlDbType.VarChar, 16).Value = StateStarted
                find.Parameters.Add("?request", MySqlDbType.VarChar, 32).Value = draft.RequestId
                AddMoney(find, "?importo", draft.Total)
                find.Parameters.Add("?negozio", MySqlDbType.VarChar, 20).Value = shopLogin.Trim()
                Dim open As CardPayFirstAttempt = ReadOne(find)
                If open IsNot Nothing Then Return open
            End Using
            Dim key As String = NewKey()
            Using insert As New MySqlCommand("INSERT INTO bancasella_checkout_tentativi (Chiave,RequestId,AziendeId,LoginId,UtentiId,ShopLogin,Importo,Valuta,Stato,Dati) " &
                                             "VALUES (?chiave,?request,?azienda,?login,?utente,?negozio,?importo,?valuta,?stato,?dati)", connection)
                insert.Parameters.Add("?chiave", MySqlDbType.VarChar, 32).Value = key
                insert.Parameters.Add("?request", MySqlDbType.VarChar, 32).Value = draft.RequestId
                insert.Parameters.Add("?azienda", MySqlDbType.Int32).Value = draft.CompanyId
                insert.Parameters.Add("?login", MySqlDbType.Int64).Value = draft.LoginId
                insert.Parameters.Add("?utente", MySqlDbType.Int64).Value = draft.UtentiId
                insert.Parameters.Add("?negozio", MySqlDbType.VarChar, 20).Value = shopLogin.Trim()
                AddMoney(insert, "?importo", draft.Total)
                insert.Parameters.Add("?valuta", MySqlDbType.VarChar, 3).Value = BancaSellaCallback.CurrencyEuro
                insert.Parameters.Add("?stato", MySqlDbType.VarChar, 16).Value = StateStarted
                insert.Parameters.Add("?dati", MySqlDbType.MediumText).Value = SerializeDraft(draft)
                insert.ExecuteNonQuery()
            End Using
            Return LoadByKey(connection, Nothing, key, False)
        End Using
    End Function

    Public Shared Function LoadByKey(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal attemptKey As String, ByVal forUpdate As Boolean) As CardPayFirstAttempt
        Dim normalized As String = String.Empty
        If Not OrderDurableIdempotencyService.TryNormalizeRequestId(attemptKey, normalized) Then Return Nothing
        Using command As New MySqlCommand("SELECT " & Columns & " FROM bancasella_checkout_tentativi WHERE Chiave=?chiave" & If(forUpdate, " FOR UPDATE", String.Empty), connection, transaction)
            command.Parameters.Add("?chiave", MySqlDbType.VarChar, 32).Value = normalized
            Return ReadOne(command)
        End Using
    End Function

    Private Shared Function LoadById(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal attemptId As Long, ByVal forUpdate As Boolean) As CardPayFirstAttempt
        Using command As New MySqlCommand("SELECT " & Columns & " FROM bancasella_checkout_tentativi WHERE Id=?id" & If(forUpdate, " FOR UPDATE", String.Empty), connection, transaction)
            command.Parameters.Add("?id", MySqlDbType.Int64).Value = attemptId
            Return ReadOne(command)
        End Using
    End Function

    ' Un pagamento riuscito il cui ordine non e ancora registrato: il cliente non deve pagare di nuovo. Tabella assente = nessuno.
    Public Shared Function HasPendingPayment(ByVal connectionString As String, ByVal companyId As Integer, ByVal loginId As Long) As Boolean
        Try
            Using connection As New MySqlConnection(connectionString)
                connection.Open()
                Using command As New MySqlCommand("SELECT COUNT(*) FROM bancasella_checkout_tentativi WHERE LoginId=?login AND AziendeId=?azienda AND Stato=?stato", connection)
                    command.Parameters.Add("?login", MySqlDbType.Int64).Value = loginId
                    command.Parameters.Add("?azienda", MySqlDbType.Int32).Value = companyId
                    command.Parameters.Add("?stato", MySqlDbType.VarChar, 16).Value = StatePaid
                    Return Convert.ToInt64(command.ExecuteScalar(), CultureInfo.InvariantCulture) > 0L
                End Using
            End Using
        Catch ex As MySqlException When ex.Number = 1146
            Return False
        End Try
    End Function

    ' Host dell'azienda (per il ritorno del cliente). Ogni errore = nessun host.
    Public Shared Function LoadCompanyHosts(ByVal connectionString As String, ByVal companyId As Integer) As List(Of String)
        Dim hosts As New List(Of String)()
        Try
            Using connection As New MySqlConnection(connectionString)
                connection.Open()
                Using command As New MySqlCommand("SELECT URL1, URL2 FROM aziende WHERE id=?id", connection)
                    command.Parameters.Add("?id", MySqlDbType.Int32).Value = companyId
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            If Not reader.IsDBNull(0) Then hosts.Add(Convert.ToString(reader(0), CultureInfo.InvariantCulture))
                            If Not reader.IsDBNull(1) Then hosts.Add(Convert.ToString(reader(1), CultureInfo.InvariantCulture))
                        End While
                    End Using
                End Using
            End Using
        Catch
            hosts.Clear()
        End Try
        Return hosts
    End Function

    ' ---------------------------------------------------------------- risposta della banca

    ' Chiamata dalla notifica server-to-server e dal ritorno del cliente, con gli stessi dati decifrati dalla banca. Ripetibile.
    Public Shared Function ProcessBankResult(ByVal connectionString As String, ByVal receivedLogin As String, ByVal fields As BancaSellaDecrypted) As CardPayFirstResult
        Dim key As String = String.Empty
        Dim site As String = String.Empty
        If fields Is Nothing OrElse Not TryParseCustomInfo(fields.CustomInfo, key, site) Then Return Rejected("riferimento del tentativo non valido")
        Dim attempt As CardPayFirstAttempt
        Dim verdict As CardPayFirstVerdict
        Dim secondCharge As Boolean = False
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Using transaction As MySqlTransaction = connection.BeginTransaction()
                attempt = LoadByKey(connection, transaction, key, True)
                If attempt Is Nothing Then Return Rejected("tentativo inesistente")
                Dim ofCompany As Boolean = BancaSellaCallback.ContainsLogin(BancaSellaCallback.LoadLogins(connection, transaction, attempt.CompanyId), receivedLogin)
                verdict = Judge(fields, attempt, receivedLogin, ofCompany)
                Dim code As String = Cut(If(fields.AuthorizationCode, String.Empty).Trim(), 50)
                Select Case verdict
                    Case CardPayFirstVerdict.Reject
                        Return Rejected("risposta non corrispondente al tentativo", attempt)
                    Case CardPayFirstVerdict.Refuse
                        Using command As New MySqlCommand("UPDATE bancasella_checkout_tentativi SET Stato=?nuovo, RiferimentoBanca=?banca WHERE Id=?id AND Stato=?da", connection, transaction)
                            command.Parameters.Add("?nuovo", MySqlDbType.VarChar, 16).Value = StateRefused
                            command.Parameters.Add("?banca", MySqlDbType.VarChar, 50).Value = Cut(If(fields.BankTransactionId, String.Empty).Trim(), 50)
                            command.Parameters.Add("?id", MySqlDbType.Int64).Value = attempt.Id
                            command.Parameters.Add("?da", MySqlDbType.VarChar, 16).Value = StateStarted
                            command.ExecuteNonQuery()
                        End Using
                        attempt.State = StateRefused
                    Case CardPayFirstVerdict.Paid, CardPayFirstVerdict.Mismatch
                        ' Un rifiuto gia segnalato al negozio: l'ordine puo essere stato inserito a mano, il sito non ne crea un altro.
                        Dim reason As String = If(verdict = CardPayFirstVerdict.Mismatch, "IMPORTO",
                                                  If(attempt.State = StateRefused AndAlso (attempt.Reason = MarkReserved OrElse attempt.Reason = MarkNotified), ReasonNotified, String.Empty))
                        SavePayment(connection, transaction, attempt, reason, code, Cut(If(fields.BankTransactionId, String.Empty).Trim(), 50))
                    Case CardPayFirstVerdict.SecondCharge
                        secondCharge = True
                        ' Con il documento gia creato l'incasso in piu si registra come fa il resto del sito (serve per il rimborso).
                        If attempt.State = StateOrdered AndAlso attempt.DocumentId > 0 Then
                            secondCharge = RecordPayment(connection, transaction, attempt.DocumentId, DocumentReference(connection, transaction, attempt.DocumentId), code)
                        End If
                End Select
                transaction.Commit()
            End Using
        End Using

        Dim result As CardPayFirstResult
        If attempt.State = StatePaid Then
            result = CreateOrder(connectionString, attempt.Id)
        Else
            result = FromState(attempt)
        End If
        result.SecondCharge = secondCharge
        Return result
    End Function

    ' SITE-CARD-STATUS-QUERY-1A: pagamento trovato chiedendo alla banca. Nothing = non registrato (la banca o il tentativo non danno certezza): decide il negozio.
    ' Qui la banca non restituisce la chiave del tentativo, quindi i controlli sono piu stretti di quelli della notifica.
    Public Shared Function ProcessBankAnswer(ByVal connectionString As String, ByVal companyId As Integer, ByVal attemptId As Long, ByVal answer As CardBankAnswer) As CardPayFirstResult
        If answer Is Nothing OrElse answer.Kind <> CardBankAnswerKind.Paid Then Return Nothing
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Using transaction As MySqlTransaction = connection.BeginTransaction()
                Dim attempt As CardPayFirstAttempt = LoadById(connection, transaction, attemptId, True)
                If attempt Is Nothing OrElse attempt.CompanyId <> companyId OrElse attempt.Reason.Length > 0 OrElse
                   (attempt.State <> StateStarted AndAlso attempt.State <> StateRefused) Then Return Nothing
                If Not HasUniqueReference(attempt.Key) OrElse Not String.Equals(answer.Reference, ShopTransactionId(attempt.Id, attempt.Key), StringComparison.Ordinal) OrElse
                   Not String.Equals(answer.Currency, attempt.Currency, StringComparison.Ordinal) OrElse answer.Amount <> attempt.Amount Then Return Nothing
                If Not BancaSellaCallback.ContainsLogin(BancaSellaCallback.LoadLogins(connection, transaction, companyId), attempt.ShopLogin) Then Return Nothing
                Using command As New MySqlCommand("SELECT COUNT(*) FROM bancasella_checkout_tentativi WHERE Id=?id AND DataAvvio >= DATE_SUB(NOW(), INTERVAL ?ore HOUR) " &
                                                  "AND ?pagato BETWEEN DATE_SUB(DataAvvio, INTERVAL 1 DAY) AND DATE_ADD(DataAvvio, INTERVAL 3 DAY)", connection, transaction)
                    command.Parameters.Add("?id", MySqlDbType.Int64).Value = attempt.Id
                    command.Parameters.Add("?ore", MySqlDbType.Int32).Value = QueryMaxHours
                    command.Parameters.Add("?pagato", MySqlDbType.DateTime).Value = answer.AuthorizedAt
                    If Convert.ToInt64(command.ExecuteScalar(), CultureInfo.InvariantCulture) <> 1L Then Return Nothing
                End Using
                SavePayment(connection, transaction, attempt, String.Empty, Cut(answer.AuthorizationCode, 50), Cut(answer.BankTransactionId, 50))
                transaction.Commit()
            End Using
        End Using
        Return CreateOrder(connectionString, attemptId)
    End Function

    ' reason vuoto = PAGATO (segue l'ordine), altrimenti SENZA_ORDINE con quel motivo.
    Private Shared Sub SavePayment(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal attempt As CardPayFirstAttempt,
                                   ByVal reason As String, ByVal code As String, ByVal bankReference As String)
        Dim newState As String = If(reason.Length = 0, StatePaid, StateNoOrder)
        Using command As New MySqlCommand("UPDATE bancasella_checkout_tentativi SET Stato=?nuovo, Motivo=?motivo, CodiceAutorizzazione=?codice, RiferimentoBanca=?banca, DataPagamento=NOW() " &
                                          "WHERE Id=?id AND Stato IN (?avviato, ?rifiutato)", connection, transaction)
            command.Parameters.Add("?nuovo", MySqlDbType.VarChar, 16).Value = newState
            command.Parameters.Add("?motivo", MySqlDbType.VarChar, 100).Value = reason
            command.Parameters.Add("?codice", MySqlDbType.VarChar, 50).Value = code
            command.Parameters.Add("?banca", MySqlDbType.VarChar, 50).Value = bankReference
            command.Parameters.Add("?id", MySqlDbType.Int64).Value = attempt.Id
            command.Parameters.Add("?avviato", MySqlDbType.VarChar, 16).Value = StateStarted
            command.Parameters.Add("?rifiutato", MySqlDbType.VarChar, 16).Value = StateRefused
            command.ExecuteNonQuery()
        End Using
        attempt.State = newState
        attempt.Reason = reason
    End Sub

    ' Crea il documento di un tentativo PAGATO: stessa sequenza e stessa routine del checkout, in una sola transazione. Non lancia mai.
    Public Shared Function CreateOrder(ByVal connectionString As String, ByVal attemptId As Long) As CardPayFirstResult
        Dim attempt As CardPayFirstAttempt = Nothing
        Try
            SyncLock CheckoutGate()
                Using connection As New MySqlConnection(connectionString)
                    connection.Open()
                    Using transaction As MySqlTransaction = connection.BeginTransaction(IsolationLevel.Serializable)
                        attempt = LoadById(connection, transaction, attemptId, True)
                        If attempt Is Nothing Then Return Rejected("tentativo inesistente")
                        If attempt.State <> StatePaid Then Return FromState(attempt)
                        Dim number As Long = 0
                        Dim documentId As Integer = WriteDocument(connection, transaction, attempt, number)
                        transaction.Commit()
                        Dim created As CardPayFirstResult = FromState(attempt)
                        created.Outcome = CardPayFirstOutcome.Created
                        created.DocumentId = documentId
                        created.DocumentNumber = number
                        Return created
                    End Using
                End Using
            End SyncLock
        Catch ex As NoOrderException
            Return MarkNoOrder(connectionString, attempt, ex.Message)
        Catch ex As OrderInventoryAvailabilityException
            Return MarkNoOrder(connectionString, attempt, "GIACENZA")
        Catch ex As MySqlException When ex.Number = 1644 AndAlso ex.Message.IndexOf(OrderInventoryAvailabilityService.CanonicalProcedureSignalPrefix, StringComparison.OrdinalIgnoreCase) >= 0
            Return MarkNoOrder(connectionString, attempt, "GIACENZA")
        Catch ex As Exception
            LogError("creazione ordine non riuscita tentativo=" & attemptId.ToString(CultureInfo.InvariantCulture), ex)
            Dim pending As CardPayFirstResult = If(attempt Is Nothing, New CardPayFirstResult(), FromState(attempt))
            pending.AttemptId = attemptId
            pending.Outcome = CardPayFirstOutcome.Pending
            Return pending
        End Try
    End Function

    ' Pagamenti rimasti senza ordine per un errore temporaneo (si riprova) e avvisi non ancora consegnati. Non lancia mai.
    Public Shared Function Sweep(ByVal connectionString As String, ByVal companyId As Integer) As List(Of CardPayFirstResult)
        Dim results As New List(Of CardPayFirstResult)()
        Try
            Dim retry As New List(Of Long)()
            Using connection As New MySqlConnection(connectionString)
                connection.Open()
                Using command As New MySqlCommand("SELECT Id FROM bancasella_checkout_tentativi WHERE Stato=?stato AND (?azienda=0 OR AziendeId=?azienda) AND DataPagamento < DATE_SUB(NOW(), INTERVAL ?minuti MINUTE) ORDER BY (Id>?ultimo) DESC, Id LIMIT 3", connection)
                    command.Parameters.Add("?ultimo", MySqlDbType.Int64).Value = LastSeen("ordine", companyId)
                    command.Parameters.Add("?stato", MySqlDbType.VarChar, 16).Value = StatePaid
                    command.Parameters.Add("?azienda", MySqlDbType.Int32).Value = companyId
                    command.Parameters.Add("?minuti", MySqlDbType.Int32).Value = RetryAfterMinutes
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            retry.Add(Convert.ToInt64(reader(0), CultureInfo.InvariantCulture))
                        End While
                    End Using
                End Using
                Using command As New MySqlCommand("SELECT " & Columns & " FROM bancasella_checkout_tentativi WHERE Stato=?stato AND (?azienda=0 OR AziendeId=?azienda) AND AvvisoInviato=0 ORDER BY (Id>?ultimo) DESC, Id LIMIT 3", connection)
                    command.Parameters.Add("?ultimo", MySqlDbType.Int64).Value = LastSeen("avviso", companyId)
                    command.Parameters.Add("?stato", MySqlDbType.VarChar, 16).Value = StateNoOrder
                    command.Parameters.Add("?azienda", MySqlDbType.Int32).Value = companyId
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            results.Add(FromState(Map(reader)))
                        End While
                    End Using
                End Using
            End Using
            If results.Count > 0 Then Remember("avviso", companyId, results(results.Count - 1).AttemptId)
            If retry.Count > 0 Then Remember("ordine", companyId, retry(retry.Count - 1))
            For Each id As Long In retry
                results.Add(CreateOrder(connectionString, id))
            Next
        Catch ex As MySqlException When ex.Number = 1146
        Catch ex As Exception
            LogError("ripresa dei pagamenti senza ordine non riuscita", ex)
        End Try
        Return results
    End Function

    ' SITE-STALLED-PAYMENTS-1A: ogni ripresa parte da dopo l'ultimo gia visto e poi ricomincia da capo: tre pagamenti sempre in errore non fermano gli altri.
    Private Shared ReadOnly SweepCursors As New Dictionary(Of String, Long)()

    Private Shared Function LastSeen(ByVal queue As String, ByVal companyId As Integer) As Long
        Dim value As Long = 0
        SyncLock SweepCursors
            SweepCursors.TryGetValue(queue & companyId.ToString(CultureInfo.InvariantCulture), value)
        End SyncLock
        Return value
    End Function

    Private Shared Sub Remember(ByVal queue As String, ByVal companyId As Integer, ByVal id As Long)
        SyncLock SweepCursors
            SweepCursors(queue & companyId.ToString(CultureInfo.InvariantCulture)) = id
        End SyncLock
    End Sub

    ' Un solo avviso per tentativo: True solo per chi lo prende. Con release = True l'avviso torna da consegnare (invio non riuscito).
    Public Shared Function ClaimNotice(ByVal connectionString As String, ByVal attemptId As Long, ByVal release As Boolean, Optional ByVal state As String = "") As Boolean
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Using command As New MySqlCommand("UPDATE bancasella_checkout_tentativi SET AvvisoInviato=?nuovo WHERE Id=?id AND AvvisoInviato=?da AND (?stato='' OR Stato=?stato)", connection)
                command.Parameters.Add("?stato", MySqlDbType.VarChar, 16).Value = state
                command.Parameters.Add("?nuovo", MySqlDbType.Int32).Value = If(release, 0, 1)
                command.Parameters.Add("?da", MySqlDbType.Int32).Value = If(release, 1, 0)
                command.Parameters.Add("?id", MySqlDbType.Int64).Value = attemptId
                Return command.ExecuteNonQuery() = 1
            End Using
        End Using
    End Function

    ' ---------------------------------------------------------------- documento

    ' Restituisce l'id del documento; ogni motivo definitivo esce come NoOrderException (la transazione si annulla da sola).
    Private Shared Function WriteDocument(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction,
                                          ByVal attempt As CardPayFirstAttempt, ByRef number As Long) As Integer
        Dim draft As CheckoutDraftState = DeserializeDraft(attempt.Data)
        If draft Is Nothing OrElse draft.CompanyId <> attempt.CompanyId OrElse draft.LoginId <> attempt.LoginId OrElse
           draft.UtentiId <> attempt.UtentiId OrElse draft.Total <> attempt.Amount Then Throw New NoOrderException("BOZZA")
        Dim identity As New OrderStorefrontIdentity() With {
            .DatabaseScopeKey = draft.DatabaseScopeKey,
            .CompanyId = draft.CompanyId,
            .LoginId = draft.LoginId,
            .UtentiId = draft.UtentiId
        }
        If Not OrderStorefrontContext.VerifyAccount(connection, transaction, identity) Then Throw New NoOrderException("ACCOUNT")
        Dim cart As String = OrderDurableIdempotencyService.ComputeCartFingerprint(connection, transaction, draft.LoginId, True)
        If Not String.Equals(cart, draft.CartFingerprint, StringComparison.Ordinal) Then Throw New NoOrderException("CARRELLO")
        Dim claim As OrderDurableIdempotencyRecord = OrderDurableIdempotencyService.TryClaim(
            connection, transaction, draft.RequestId, draft.LoginId, draft.CompanyId, draft.TipoDocumentiId, draft.PayloadFingerprint)
        If claim Is Nothing OrElse claim.Status <> OrderDurableClaimStatus.NewClaim Then Throw New NoOrderException("RICHIESTA")
        OrderInventoryAvailabilityService.InspectCurrentCart(connection, transaction, Convert.ToInt32(draft.LoginId))

        Dim statusId As Integer = 1
        Using command As New MySqlCommand("SELECT StatiId FROM tipodocumenti WHERE id=?id", connection, transaction)
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = draft.TipoDocumentiId
            Using reader As MySqlDataReader = command.ExecuteReader()
                If reader.Read() Then Integer.TryParse(Convert.ToString(reader(0), CultureInfo.InvariantCulture), statusId)
            End Using
        End Using

        Using command As New MySqlCommand("Carrello_Documento", connection, transaction)
            command.CommandType = CommandType.StoredProcedure
            command.Parameters.AddWithValue("?pLoginId", draft.LoginId)
            command.Parameters.AddWithValue("?pTipoDoc", draft.TipoDocumentiId)
            command.Parameters.AddWithValue("?pTipoPagamento", draft.PaymentMethodId)
            command.Parameters.AddWithValue("?pVettore", draft.DeliveryMethodId)
            command.Parameters.AddWithValue("?pBuonoScontoDescrizione", TextOrNull(draft.CouponDescription))
            command.Parameters.AddWithValue("?pBuonoScontoTotale", draft.CouponTaxableTotal)
            command.Parameters.AddWithValue("?pBuonoScontoCodice", TextOrNull(draft.CouponCode))
            command.Parameters.AddWithValue("?pBuonoScontoIdIVA", draft.CouponVatId)
            command.Parameters.AddWithValue("?pBuonoScontoValoreIVA", draft.CouponVatValue)
            command.Parameters.AddWithValue("?pUtentiInirizzoId", draft.ShippingAddressId)
            AddMoney(command, "?pCostoAssicurazione", draft.InsuranceCost)
            AddMoney(command, "?pCostoSpedizione", draft.ShippingCost)
            command.Parameters.AddWithValue("?pArrotondamento", draft.CouponRounding)
            AddMoney(command, "?pCostoPagamento", draft.PaymentCost)
            command.Parameters.AddWithValue("?pNoteSpedizione", draft.Notes)
            command.Parameters.AddWithValue("?pUtenteAbilitatoRC", draft.ReverseChargeVat)
            command.Parameters.AddWithValue("?pIvaVettore", draft.CarrierVat)
            command.Parameters.AddWithValue("?pStatiId", statusId)
            Dim output As New MySqlParameter("?DocumentoMemorizzato", MySqlDbType.Int64)
            output.Direction = ParameterDirection.Output
            output.Value = 0L
            command.Parameters.Add(output)
            command.ExecuteNonQuery()
            number = 0
            If output.Value IsNot Nothing AndAlso output.Value IsNot DBNull.Value Then Long.TryParse(Convert.ToString(output.Value, CultureInfo.InvariantCulture), number)
        End Using

        Dim documentId As Integer = 0
        Using command As New MySqlCommand("SELECT id FROM documenti WHERE UtentiId=?utente AND AziendeId=?azienda AND TipoDocumentiID=?tipo AND NDocumento=?numero AND YEAR(DataDocumento)=YEAR(CURRENT_TIMESTAMP) ORDER BY ID DESC LIMIT 2", connection, transaction)
            command.Parameters.Add("?utente", MySqlDbType.Int64).Value = draft.UtentiId
            command.Parameters.Add("?azienda", MySqlDbType.Int32).Value = draft.CompanyId
            command.Parameters.Add("?tipo", MySqlDbType.Int32).Value = draft.TipoDocumentiId
            command.Parameters.Add("?numero", MySqlDbType.Int64).Value = number
            Using reader As MySqlDataReader = command.ExecuteReader()
                If reader.Read() Then documentId = Convert.ToInt32(reader(0), CultureInfo.InvariantCulture)
                If documentId <= 0 OrElse reader.Read() Then Throw New DataException("Il documento creato non si individua in modo univoco.")
            End Using
        End Using

        Dim total As Decimal = -1D
        Using command As New MySqlCommand("SELECT TotaleDocumento FROM documentipie WHERE DocumentiId=?id", connection, transaction)
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            Dim value As Object = command.ExecuteScalar()
            If value IsNot Nothing AndAlso value IsNot DBNull.Value Then total = Math.Round(Convert.ToDecimal(value, CultureInfo.InvariantCulture), 2, MidpointRounding.AwayFromZero)
        End Using
        If total <> attempt.Amount Then Throw New NoOrderException("TOTALE")

        Using command As New MySqlCommand("UPDATE documenti SET OrigineOrdine='WEB', Pagato=1, StatoPagamentoWeb=2, DataStatoPagamentoWeb=CURRENT_TIMESTAMP, UltimoEsitoPagamentoWeb=?esito " &
                                          "WHERE id=?id AND AziendeId=?azienda AND UtentiId=?utente AND COALESCE(OrigineOrdine,'')=''", connection, transaction)
            command.Parameters.Add("?esito", MySqlDbType.VarChar, 255).Value = BancaSellaCallback.PaidOutcome
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            command.Parameters.Add("?azienda", MySqlDbType.Int32).Value = draft.CompanyId
            command.Parameters.Add("?utente", MySqlDbType.Int64).Value = draft.UtentiId
            If command.ExecuteNonQuery() <> 1 Then Throw New DataException("Origine e pagamento del documento non salvati.")
        End Using
        RecordPayment(connection, transaction, documentId, DocumentReference(connection, transaction, documentId), attempt.AuthorizationCode)
        ' Come dopo il checkout di oggi: spunte del piede e porto franco, qui dentro la stessa transazione.
        Using command As New MySqlCommand("UPDATE documentiplus SET Assicurazione=1, Spedizione=1, Pagamento=1 WHERE DocumentiId=?id", connection, transaction)
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            command.ExecuteNonQuery()
        End Using
        Using command As New MySqlCommand("UPDATE documentipie SET CausaliPortoId=2 WHERE DocumentiId=?id", connection, transaction)
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            command.ExecuteNonQuery()
        End Using
        Using command As New MySqlCommand("UPDATE bancasella_checkout_tentativi SET Stato=?nuovo, DocumentiId=?documento, DataOrdine=NOW() WHERE Id=?id AND Stato=?da", connection, transaction)
            command.Parameters.Add("?nuovo", MySqlDbType.VarChar, 16).Value = StateOrdered
            command.Parameters.Add("?documento", MySqlDbType.Int32).Value = documentId
            command.Parameters.Add("?id", MySqlDbType.Int64).Value = attempt.Id
            command.Parameters.Add("?da", MySqlDbType.VarChar, 16).Value = StatePaid
            If command.ExecuteNonQuery() <> 1 Then Throw New DataException("Il tentativo non e piu in attesa dell'ordine.")
        End Using
        OrderDurableIdempotencyService.Complete(connection, transaction, draft.RequestId, draft.LoginId, draft.CompanyId,
                                                draft.TipoDocumentiId, draft.PayloadFingerprint, number, documentId)
        Return documentId
    End Function

    ' AvvisoInviato torna a 0: l'avviso provvisorio («il sito riprova») non deve impedire quello definitivo.
    Private Shared Function MarkNoOrder(ByVal connectionString As String, ByVal attempt As CardPayFirstAttempt, ByVal reason As String) As CardPayFirstResult
        If attempt Is Nothing Then Return New CardPayFirstResult() With {.Outcome = CardPayFirstOutcome.Pending}
        Try
            Using connection As New MySqlConnection(connectionString)
                connection.Open()
                Using command As New MySqlCommand("UPDATE bancasella_checkout_tentativi SET Stato=?nuovo, Motivo=?motivo, AvvisoInviato=0 WHERE Id=?id AND Stato=?da", connection)
                    command.Parameters.Add("?nuovo", MySqlDbType.VarChar, 16).Value = StateNoOrder
                    command.Parameters.Add("?motivo", MySqlDbType.VarChar, 100).Value = Cut(reason, 100)
                    command.Parameters.Add("?id", MySqlDbType.Int64).Value = attempt.Id
                    command.Parameters.Add("?da", MySqlDbType.VarChar, 16).Value = StatePaid
                    command.ExecuteNonQuery()
                End Using
                Dim current As CardPayFirstAttempt = LoadById(connection, Nothing, attempt.Id, False)
                If current IsNot Nothing Then Return FromState(current)
            End Using
        Catch ex As Exception
            LogError("esito senza ordine non salvato tentativo=" & attempt.Id.ToString(CultureInfo.InvariantCulture), ex)
        End Try
        Dim pending As CardPayFirstResult = FromState(attempt)
        pending.Outcome = CardPayFirstOutcome.Pending
        Return pending
    End Function

    ' Una riga per coppia (documento, codice di autorizzazione): e la riga che il gestionale legge nella colonna E-Pay. True se aggiunta.
    Private Shared Function RecordPayment(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal documentId As Integer,
                                          ByVal reference As String, ByVal code As String) As Boolean
        Using check As New MySqlCommand("SELECT COUNT(*) FROM bancasella_ordini_pagati WHERE DocumentiId=?id AND codiceAutorizzazione=?codice", connection, transaction)
            check.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            check.Parameters.Add("?codice", MySqlDbType.VarChar, 50).Value = code
            If Convert.ToInt64(check.ExecuteScalar(), CultureInfo.InvariantCulture) > 0L Then Return False
        End Using
        Using insert As New MySqlCommand("INSERT INTO bancasella_ordini_pagati (DocumentiId,numeroDocumento,codiceAutorizzazione) VALUES (?id,?numero,?codice)", connection, transaction)
            insert.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            insert.Parameters.Add("?numero", MySqlDbType.VarChar, 20).Value = Cut(reference, 20)
            insert.Parameters.Add("?codice", MySqlDbType.VarChar, 50).Value = code
            insert.ExecuteNonQuery()
        End Using
        Return True
    End Function

    ' "numero/anno", come per i pagamenti di oggi.
    Private Shared Function DocumentReference(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal documentId As Integer) As String
        Using command As New MySqlCommand("SELECT CONCAT(COALESCE(NDocumento,0),'/',COALESCE(YEAR(DataDocumento),0)) FROM documenti WHERE id=?id", connection, transaction)
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            Return Convert.ToString(command.ExecuteScalar(), CultureInfo.InvariantCulture)
        End Using
    End Function

    ' ---------------------------------------------------------------- utilita

    ' Lo stesso blocco applicativo del checkout (ordine.aspx): una creazione di documento alla volta in questa applicazione.
    Private Shared Function CheckoutGate() As Object
        Dim context As HttpContext = HttpContext.Current
        If context Is Nothing Then Return LocalGate
        context.Application.Lock()
        Try
            If context.Application("Semaforo") Is Nothing Then context.Application("Semaforo") = New Object()
            Return context.Application("Semaforo")
        Finally
            context.Application.UnLock()
        End Try
    End Function

    Private Shared Function Rejected(ByVal reason As String, Optional ByVal attempt As CardPayFirstAttempt = Nothing) As CardPayFirstResult
        Dim result As New CardPayFirstResult() With {.Outcome = CardPayFirstOutcome.Rejected, .Reason = reason}
        If attempt IsNot Nothing Then
            result.AttemptId = attempt.Id
            result.CompanyId = attempt.CompanyId
        End If
        Return result
    End Function

    Private Shared Function FromState(ByVal attempt As CardPayFirstAttempt) As CardPayFirstResult
        Dim result As New CardPayFirstResult() With {
            .AttemptId = attempt.Id, .Reference = ShopTransactionId(attempt.Id, attempt.Key), .CompanyId = attempt.CompanyId, .LoginId = attempt.LoginId, .UtentiId = attempt.UtentiId,
            .Amount = attempt.Amount, .DocumentId = attempt.DocumentId, .Reason = attempt.Reason}
        Select Case attempt.State
            Case StateRefused
                result.Outcome = CardPayFirstOutcome.Refused
            Case StatePaid
                result.Outcome = CardPayFirstOutcome.Pending
            Case StateOrdered
                result.Outcome = CardPayFirstOutcome.AlreadyCreated
            Case StateNoOrder
                result.Outcome = CardPayFirstOutcome.NoOrder
            Case Else
                result.Outcome = CardPayFirstOutcome.Ignored
        End Select
        Return result
    End Function

    Private Shared Function ReadOne(ByVal command As MySqlCommand) As CardPayFirstAttempt
        Using reader As MySqlDataReader = command.ExecuteReader()
            If Not reader.Read() Then Return Nothing
            Return Map(reader)
        End Using
    End Function

    Private Shared Function Map(ByVal reader As MySqlDataReader) As CardPayFirstAttempt
        Dim culture As CultureInfo = CultureInfo.InvariantCulture
        Return New CardPayFirstAttempt() With {
            .Id = Convert.ToInt64(reader(0), culture),
            .Key = Convert.ToString(reader(1), culture),
            .RequestId = Convert.ToString(reader(2), culture),
            .CompanyId = Convert.ToInt32(reader(3), culture),
            .LoginId = Convert.ToInt64(reader(4), culture),
            .UtentiId = Convert.ToInt64(reader(5), culture),
            .ShopLogin = Convert.ToString(reader(6), culture),
            .Amount = Convert.ToDecimal(reader(7), culture),
            .Currency = Convert.ToString(reader(8), culture),
            .State = Convert.ToString(reader(9), culture),
            .Data = Convert.ToString(reader(10), culture),
            .AuthorizationCode = Convert.ToString(reader(11), culture),
            .DocumentId = Convert.ToInt32(reader(12), culture),
            .Reason = Convert.ToString(reader(13), culture),
            .BankReference = Convert.ToString(reader(14), culture)
        }
    End Function

    Private Shared Sub AddMoney(ByVal command As MySqlCommand, ByVal name As String, ByVal value As Decimal)
        Dim parameter As MySqlParameter = command.Parameters.Add(name, MySqlDbType.Decimal)
        parameter.Precision = 15
        parameter.Scale = 5
        parameter.Value = value
    End Sub

    Private Shared Function TextOrNull(ByVal value As String) As Object
        If value Is Nothing Then Return DBNull.Value
        Return value
    End Function

    Private Shared Function Cut(ByVal value As String, ByVal length As Integer) As String
        Dim text As String = If(value, String.Empty)
        Return If(text.Length > length, text.Substring(0, length), text)
    End Function

    Private Shared Sub LogError(ByVal message As String, ByVal failure As Exception)
        Try
            KeepStoreLog.[Error]("bancasella-payfirst", message & " type=" & failure.GetType().Name, failure, HttpContext.Current)
        Catch
        End Try
    End Sub
End Class
