Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization
Imports System.Xml
Imports MySql.Data.MySqlClient

' BANCASELLA-CALLBACK-AUTH-1A: regole uniche per le due chiamate di ritorno della banca (server-to-server e browser).
' - Il negozio che parla deve essere configurato, e deve essere un negozio dell'azienda del documento: altrimenti nessuna scrittura.
' - Un pagamento riuscito segna "pagato" una volta sola; un esito negativo non torna mai indietro su un documento pagato; un esito non definitivo non scrive.
' - Ogni incasso autentico lascia la sua riga (documento, codice di autorizzazione), anche su un documento gia pagato: serve per un eventuale rimborso.
' - Valuta, numero dell'ordine e metodo diversi dall'atteso sono solo AVVISI: un falso rifiuto lascerebbe non pagato un ordine pagato davvero.
' - SITE-CARD-PAYMENTS-1A (decisione PO 31/12/2026): un importo diverso dal totale del documento registra l'incasso ma non segna pagato: il documento
'   resta da verificare e il negozio riceve un avviso. L'avviso parte anche per un secondo incasso e per un pagamento riuscito che non si collega all'ordine.
' - BANCASELLA-ATTEMPTS-1A: ogni avvio e una riga di bancasella_tentativi e la banca riceve il suo numero (terza parte di customInfo). Con il tentativo:
'   un OK con importo e valuta del tentativo segna pagato, altrimenti l'incasso si registra e il documento resta da verificare (mai pagato); un KO vale
'   solo da AVVIATO e solo per il tentativo piu recente senza altri avvii aperti; OK e finale. Gli avvii precedenti ai tentativi seguono la regola di prima,
'   ma un loro KO non tocca il documento se c'e un tentativo aperto. Ordine dei blocchi: documenti, bancasella_tentativi, bancasella_ordini_pagati.
' Il modulo non usa sessione, contesto web ne configurazione: la stringa di connessione arriva da chi chiama. Nessun dato del cliente nel registro.

Public NotInheritable Class BancaSellaDecrypted
    Public Property TransactionResult As String = String.Empty
    Public Property ShopTransactionId As String = String.Empty
    Public Property AuthorizationCode As String = String.Empty
    Public Property BankTransactionId As String = String.Empty
    Public Property Currency As String = String.Empty
    Public Property Amount As String = String.Empty
    Public Property ErrorCode As String = String.Empty
    Public Property ErrorDescription As String = String.Empty
    Public Property CustomInfo As String = String.Empty
End Class

Public NotInheritable Class BancaSellaDocumentFacts
    Public Property Exists As Boolean
    Public Property DocumentId As Integer
    Public Property AziendeId As Integer
    Public Property Pagato As Integer
    Public Property PaymentOnline As Integer
    Public Property DocumentNumber As Long
    Public Property DocumentYear As Integer
    Public Property TotalDocument As Decimal
    ' BANCASELLA-ATTEMPTS-1A: riferimento ricevuto (0 = avvio precedente ai tentativi, -1 = presente ma non valido, >0 = id) e fatti del tentativo riletti nella transazione.
    Public Property AttemptRef As Long
    Public Property AttemptFound As Boolean
    Public Property AttemptState As String = String.Empty
    Public Property AttemptShopMatches As Boolean
    Public Property AttemptAmount As Decimal
    Public Property AttemptCurrency As String = String.Empty
    Public Property AttemptIsLatest As Boolean
    ' Un altro tentativo AVVIATO del documento dentro la guardia.
    Public Property OtherOpenAttempt As Boolean
    ' Il documento ha gia un incasso registrato (bancasella_ordini_pagati con codice).
    Public Property PaymentRecorded As Boolean
    ' SITE-STALLED-PAYMENTS-1A: ordine annullato (StatiId 3).
    Public Property Cancelled As Boolean
End Class

Public Enum BancaSellaCallbackAction
    Rejected = 0
    MarkPaid = 1
    RecordOnlyAlreadyPaid = 2
    MarkFailed = 3
    NoChange = 4
    ' Incasso autentico che non corrisponde al tentativo (o tentativo non riconosciuto): riga dell'incasso, documento da verificare, mai pagato.
    RecordForReview = 5
    ' KO di un tentativo non piu attuale: cambia solo il tentativo.
    AttemptOnly = 6
End Enum

Public NotInheritable Class BancaSellaCallbackDecision
    Public Property Action As BancaSellaCallbackAction = BancaSellaCallbackAction.Rejected
    Public Property Reason As String = String.Empty
    Public Property DocumentId As Integer
    ' SITE-CARD-PAYMENTS-1A: riga di incasso scritta adesso (una notifica ripetuta la trova gia) e azienda a cui mandare l'eventuale avviso.
    Public Property NewCharge As Boolean
    Public Property NoticeCompanyId As Integer
    Public ReadOnly Warnings As New List(Of String)()
End Class

Public NotInheritable Class BancaSellaStartRow
    Public Property AziendeId As Integer
    Public Property PagamentiTipoId As Integer
    Public Property ShopLogin As String
    Public Property Attivo As Integer
End Class

Public NotInheritable Class BancaSellaCallback
    Private Sub New()
    End Sub

    Public Const CardOnlineValue As Integer = 3
    Public Const CurrencyEuro As String = "242"
    Public Const PaidOutcome As String = "BancaSella pagamento autorizzato"
    Public Const ReviewOutcome As String = "BancaSella incasso da verificare"
    Public Const AttemptStarted As String = "AVVIATO"
    Private Const CancelledReason As String = "ordine annullato"
    Private Const PartSeparator As String = "*P1*"

    ' ---------------------------------------------------------------- funzioni pure

    Public Shared Function ReadFields(ByVal decrypted As XmlNode) As BancaSellaDecrypted
        Dim fields As New BancaSellaDecrypted()
        If decrypted Is Nothing Then Return fields
        fields.TransactionResult = NodeText(decrypted, "TransactionResult")
        fields.ShopTransactionId = NodeText(decrypted, "ShopTransactionID")
        fields.AuthorizationCode = NodeText(decrypted, "AuthorizationCode")
        fields.BankTransactionId = NodeText(decrypted, "BankTransactionID")
        fields.Currency = NodeText(decrypted, "Currency")
        fields.Amount = NodeText(decrypted, "Amount")
        fields.ErrorCode = NodeText(decrypted, "ErrorCode")
        fields.ErrorDescription = NodeText(decrypted, "ErrorDescription")
        fields.CustomInfo = NodeText(decrypted, "CustomInfo")
        Return fields
    End Function

    Private Shared Function NodeText(ByVal parent As XmlNode, ByVal name As String) As String
        Try
            Dim node As XmlNode = parent.SelectSingleNode(name)
            If node Is Nothing OrElse node.InnerText Is Nothing Then Return String.Empty
            Return node.InnerText.Trim()
        Catch
            Return String.Empty
        End Try
    End Function

    ' CustomInfo = "iddocumento=<id>*P1*sito=<host>" (chiavi senza distinzione fra maiuscole e minuscole). L'id e fatto di sole cifre, senza zeri iniziali;
    ' "coupon-<cifre>" e il vecchio flusso dei coupon (isCoupon). Ogni altra forma = False.
    Public Shared Function TryParseCustomInfo(ByVal customInfo As String, ByRef documentId As Integer, ByRef site As String, ByRef isCoupon As Boolean) As Boolean
        Dim attemptId As Long
        Return TryParseCustomInfo(customInfo, documentId, site, isCoupon, attemptId)
    End Function

    ' BANCASELLA-ATTEMPTS-1A: terza parte facoltativa "tentativo=<id>". attemptId = 0 senza terza parte, -1 se la terza parte non e un id valido
    ' (cifre, senza zeri iniziali, al massimo 18), altrimenti l'id. Quattro parti o piu = False.
    Public Shared Function TryParseCustomInfo(ByVal customInfo As String, ByRef documentId As Integer, ByRef site As String, ByRef isCoupon As Boolean, ByRef attemptId As Long) As Boolean
        documentId = 0
        site = String.Empty
        isCoupon = False
        attemptId = 0
        If String.IsNullOrEmpty(customInfo) Then Return False
        Dim parts As String() = customInfo.Split(New String() {PartSeparator}, StringSplitOptions.None)
        If parts.Length < 1 OrElse parts.Length > 3 Then Return False
        Dim idValue As String = Nothing
        If Not TryReadPair(parts(0), "iddocumento", idValue) Then Return False
        If idValue.StartsWith("coupon-", StringComparison.OrdinalIgnoreCase) Then
            isCoupon = True
            idValue = idValue.Substring(7)
        End If
        If idValue.Length = 0 OrElse idValue.Length > 9 OrElse idValue.Chars(0) = "0"c Then Return False
        For Each ch As Char In idValue
            If ch < "0"c OrElse ch > "9"c Then Return False
        Next
        documentId = Integer.Parse(idValue, NumberStyles.None, CultureInfo.InvariantCulture)
        If parts.Length >= 2 Then
            Dim siteValue As String = Nothing
            If TryReadPair(parts(1), "sito", siteValue) Then site = siteValue
        End If
        If parts.Length = 3 Then attemptId = ParseAttemptId(parts(2))
        Return documentId > 0
    End Function

    Private Shared Function ParseAttemptId(ByVal text As String) As Long
        Dim value As String = Nothing
        If Not TryReadPair(text, "tentativo", value) Then Return -1L
        If value.Length = 0 OrElse value.Length > 18 OrElse value.Chars(0) = "0"c Then Return -1L
        For Each ch As Char In value
            If ch < "0"c OrElse ch > "9"c Then Return -1L
        Next
        Return Long.Parse(value, NumberStyles.None, CultureInfo.InvariantCulture)
    End Function

    ' L'incasso corrisponde al tentativo: tentativo trovato, stesso negozio, importo e valuta restituiti uguali a quelli inviati.
    Private Shared Function AttemptMatches(ByVal fields As BancaSellaDecrypted, ByVal facts As BancaSellaDocumentFacts) As Boolean
        If Not facts.AttemptFound OrElse Not facts.AttemptShopMatches Then Return False
        Dim amount As Decimal
        If Not Decimal.TryParse(If(fields.Amount, String.Empty).Trim(), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, amount) Then Return False
        Return amount = facts.AttemptAmount AndAlso String.Equals(If(fields.Currency, String.Empty).Trim(), facts.AttemptCurrency, StringComparison.Ordinal)
    End Function

    Private Shared Function TryReadPair(ByVal text As String, ByVal key As String, ByRef value As String) As Boolean
        value = String.Empty
        If text Is Nothing Then Return False
        Dim index As Integer = text.IndexOf("="c)
        If index <= 0 Then Return False
        If Not String.Equals(text.Substring(0, index).Trim(), key, StringComparison.OrdinalIgnoreCase) Then Return False
        value = text.Substring(index + 1).Trim()
        Return True
    End Function

    Public Shared Function SameLogin(ByVal first As String, ByVal second As String) As Boolean
        Dim a As String = If(first, String.Empty).Trim()
        Dim b As String = If(second, String.Empty).Trim()
        Return a.Length > 0 AndAlso String.Equals(a, b, StringComparison.OrdinalIgnoreCase)
    End Function

    Public Shared Function ContainsLogin(ByVal logins As IEnumerable(Of String), ByVal login As String) As Boolean
        If logins Is Nothing Then Return False
        For Each current As String In logins
            If SameLogin(current, login) Then Return True
        Next
        Return False
    End Function

    ' Decisione sui fatti riletti dentro la transazione. loginKnown = il negozio e fra quelli configurati; loginOfDocumentCompany = e un negozio
    ' dell'azienda del documento. Solo questi due, l'esistenza del documento, l'esito e il codice di autorizzazione possono impedire una scrittura.
    Public Shared Function Decide(ByVal loginKnown As Boolean, ByVal loginOfDocumentCompany As Boolean, ByVal fields As BancaSellaDecrypted,
                                  ByVal facts As BancaSellaDocumentFacts) As BancaSellaCallbackDecision
        Dim decision As New BancaSellaCallbackDecision()
        If facts IsNot Nothing Then decision.DocumentId = facts.DocumentId
        If fields Is Nothing Then decision.Reason = "risposta assente" : Return decision
        If Not loginKnown Then decision.Reason = "negozio non configurato" : Return decision
        If facts Is Nothing OrElse Not facts.Exists Then decision.Reason = "documento inesistente" : Return decision
        If Not loginOfDocumentCompany Then decision.Reason = "negozio di un'altra azienda" : Return decision

        If facts.PaymentOnline <> CardOnlineValue Then decision.Warnings.Add("metodo del documento non carta")
        Dim expectedTransaction As String = facts.DocumentNumber.ToString(CultureInfo.InvariantCulture) & "/" & facts.DocumentYear.ToString(CultureInfo.InvariantCulture)
        If Not String.Equals(If(fields.ShopTransactionId, String.Empty).Trim(), expectedTransaction, StringComparison.Ordinal) Then decision.Warnings.Add("numero ordine diverso dal documento")
        Dim currency As String = If(fields.Currency, String.Empty).Trim()
        If currency.Length > 0 AndAlso Not String.Equals(currency, CurrencyEuro, StringComparison.Ordinal) Then decision.Warnings.Add("valuta diversa da euro")
        Dim amount As Decimal
        Dim amountRead As Boolean = Decimal.TryParse(If(fields.Amount, String.Empty).Trim(), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, amount)
        Dim amountDiffers As Boolean = amountRead AndAlso amount <> Math.Round(facts.TotalDocument, 2, MidpointRounding.AwayFromZero)
        If amountDiffers Then decision.Warnings.Add("importo diverso dal totale del documento")

        Select Case If(fields.TransactionResult, String.Empty).Trim().ToUpperInvariant()
            Case "OK"
                If If(fields.AuthorizationCode, String.Empty).Trim().Length = 0 Then
                    decision.Action = BancaSellaCallbackAction.NoChange
                    decision.Reason = "esito OK senza codice di autorizzazione"
                ElseIf facts.Pagato = 0 Then
                    If facts.AttemptRef <> 0 AndAlso Not AttemptMatches(fields, facts) Then
                        decision.Action = BancaSellaCallbackAction.RecordForReview
                        decision.Reason = "incasso diverso dal tentativo o tentativo non riconosciuto"
                    ElseIf amountDiffers OrElse Not amountRead Then
                        decision.Action = BancaSellaCallbackAction.RecordForReview
                        decision.Reason = "importo diverso dal totale dell'ordine"
                    ElseIf facts.Cancelled Then
                        decision.Action = BancaSellaCallbackAction.RecordForReview
                        decision.Reason = CancelledReason
                    Else
                        decision.Action = BancaSellaCallbackAction.MarkPaid
                    End If
                Else
                    decision.Action = BancaSellaCallbackAction.RecordOnlyAlreadyPaid
                    decision.Warnings.Add("incasso su documento gia pagato")
                End If
            Case "KO"
                If facts.Pagato = 0 Then
                    If facts.PaymentRecorded Then
                        decision.Action = BancaSellaCallbackAction.NoChange
                        decision.Reason = "incasso gia registrato"
                    ElseIf facts.AttemptRef = 0 Then
                        If facts.OtherOpenAttempt Then
                            decision.Action = BancaSellaCallbackAction.NoChange
                            decision.Reason = "avvio precedente ai tentativi con un tentativo aperto"
                        Else
                            decision.Action = BancaSellaCallbackAction.MarkFailed
                        End If
                    ElseIf Not facts.AttemptFound OrElse Not facts.AttemptShopMatches Then
                        decision.Action = BancaSellaCallbackAction.NoChange
                        decision.Reason = "tentativo non riconosciuto"
                    ElseIf Not String.Equals(facts.AttemptState, AttemptStarted, StringComparison.Ordinal) Then
                        decision.Action = BancaSellaCallbackAction.NoChange
                        decision.Reason = "tentativo gia concluso"
                    ElseIf facts.AttemptIsLatest AndAlso Not facts.OtherOpenAttempt Then
                        decision.Action = BancaSellaCallbackAction.MarkFailed
                    Else
                        decision.Action = BancaSellaCallbackAction.AttemptOnly
                        decision.Reason = "tentativo non piu attuale"
                    End If
                Else
                    decision.Action = BancaSellaCallbackAction.NoChange
                    decision.Reason = "esito negativo su documento non in attesa"
                End If
            Case Else
                decision.Action = BancaSellaCallbackAction.NoChange
                decision.Reason = "esito non definitivo"
        End Select
        Return decision
    End Function

    ' La banca ha risposto con i dati di un pagamento. Una risposta di solo errore (servizio, decifratura) non li contiene: la notifica va ripetuta.
    Public Shared Function HasPaymentData(ByVal fields As BancaSellaDecrypted) As Boolean
        If fields Is Nothing OrElse String.IsNullOrWhiteSpace(fields.TransactionResult) Then Return False
        Return Not String.IsNullOrWhiteSpace(fields.ShopTransactionId) OrElse Not String.IsNullOrWhiteSpace(fields.CustomInfo)
    End Function

    ' Testo dell'avviso al negozio; stringa vuota = nessun avviso. Solo pagamenti riusciti: un incasso ripetuto (stesso codice) non avvisa due volte.
    ' Coupon e riferimenti non del sito hanno DocumentId = 0 e non avvisano.
    Public Shared Function ShopNotice(ByVal decision As BancaSellaCallbackDecision, ByVal fields As BancaSellaDecrypted) As String
        If decision Is Nothing OrElse fields Is Nothing OrElse decision.DocumentId <= 0 Then Return String.Empty
        If Not String.Equals(If(fields.TransactionResult, String.Empty).Trim(), "OK", StringComparison.OrdinalIgnoreCase) Then Return String.Empty
        Select Case decision.Action
            Case BancaSellaCallbackAction.RecordForReview
                If decision.NewCharge AndAlso decision.Reason = CancelledReason Then Return "La banca ha incassato un ordine che era stato annullato. L'ordine non risulta pagato: rimborsa il pagamento oppure riattiva l'ordine."
                If decision.NewCharge Then Return "La banca ha incassato un importo che non corrisponde all'ordine. L'ordine non risulta pagato: controllalo prima di spedire."
            Case BancaSellaCallbackAction.RecordOnlyAlreadyPaid
                If decision.NewCharge Then Return "La banca ha confermato un incasso su un ordine che risultava gia pagato: controlla se va rimborsato."
            Case BancaSellaCallbackAction.Rejected, BancaSellaCallbackAction.NoChange
                Return "La banca ha confermato un pagamento che il sito non ha potuto collegare all'ordine: controlla l'ordine e il pannello della banca."
        End Select
        Return String.Empty
    End Function

    ' Un pagamento non collegato all'ordine non lascia una riga d'incasso: l'avviso gia partito si riconosce dal registro, per azienda e operazione della banca.
    Public Shared Function UnlinkedNoticeKey(ByVal decision As BancaSellaCallbackDecision, ByVal fields As BancaSellaDecrypted) As String
        If decision.Action <> BancaSellaCallbackAction.Rejected AndAlso decision.Action <> BancaSellaCallbackAction.NoChange Then Return String.Empty
        Return "BancaSella avviso al negozio inviato: azienda=" & decision.NoticeCompanyId.ToString(CultureInfo.InvariantCulture) &
            " documento=" & decision.DocumentId.ToString(CultureInfo.InvariantCulture) & " operazione=" & SanitizeOutcome(fields.BankTransactionId)
    End Function

    Public Shared Function NoticeAlreadySent(ByVal connectionString As String, ByVal key As String) As Boolean
        If String.IsNullOrEmpty(key) Then Return False
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Using command As New MySqlCommand("SELECT EXISTS(SELECT 1 FROM bancasella_log WHERE Log=?chiave)", connection)
                command.Parameters.Add("?chiave", MySqlDbType.VarChar, 1000).Value = key
                Return Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) <> 0
            End Using
        End Using
    End Function

    Public Shared Function SanitizeOutcome(ByVal value As String) As String
        If value Is Nothing Then Return String.Empty
        Dim sanitized As String = value.Replace(Convert.ToChar(13), " "c).Replace(Convert.ToChar(10), " "c).Replace(Convert.ToChar(9), " "c).Trim()
        While sanitized.Contains("  ")
            sanitized = sanitized.Replace("  ", " ")
        End While
        If sanitized.Length > 255 Then sanitized = sanitized.Substring(0, 255)
        Return sanitized
    End Function

    Public Shared Function BuildFailedOutcome(ByVal errorCode As String, ByVal errorDescription As String) As String
        Dim outcome As String = "BancaSella pagamento non autorizzato"
        Dim code As String = SanitizeOutcome(errorCode)
        Dim description As String = SanitizeOutcome(errorDescription)
        If code.Length > 0 Then outcome &= " - Codice " & code
        If description.Length > 0 Then outcome &= " - " & description
        Return SanitizeOutcome(outcome)
    End Function

    ' Host di ritorno: quello indicato all'avvio vale solo se e uno degli host dell'azienda del documento; altrimenti stringa vuota (ritorno relativo).
    Public Shared Function ChooseReturnHost(ByVal site As String, ByVal companyHosts As IEnumerable(Of String)) As String
        Dim wanted As String = NormalizeHost(site)
        If wanted.Length = 0 OrElse companyHosts Is Nothing Then Return String.Empty
        For Each host As String In companyHosts
            If String.Equals(NormalizeHost(host), wanted, StringComparison.Ordinal) Then Return wanted
        Next
        Return String.Empty
    End Function

    Public Shared Function NormalizeHost(ByVal value As String) As String
        Dim host As String = If(value, String.Empty).Trim().ToLowerInvariant()
        If host.StartsWith("https://", StringComparison.Ordinal) Then host = host.Substring(8)
        If host.StartsWith("http://", StringComparison.Ordinal) Then host = host.Substring(7)
        host = host.TrimEnd("/"c)
        If host.Length = 0 OrElse host.Length > 253 Then Return String.Empty
        For Each ch As Char In host
            If Not ((ch >= "a"c AndAlso ch <= "z"c) OrElse (ch >= "0"c AndAlso ch <= "9"c) OrElse ch = "."c OrElse ch = "-"c OrElse ch = ":"c) Then Return String.Empty
        Next
        Return host
    End Function

    Public Shared Function BuildReturnUrl(ByVal host As String, ByVal documentId As Integer, ByVal paid As Boolean) As String
        Dim path As String = "documentidettaglio.aspx?id=" & documentId.ToString(CultureInfo.InvariantCulture) & "&payreturn=" & If(paid, "ok", "ko")
        If String.IsNullOrEmpty(host) Then Return "~/" & path
        Return "https://" & host & "/" & path
    End Function

    ' ---------------------------------------------------------------- accesso ai dati

    Public Shared Function LoadLogins(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal companyId As Integer) As List(Of String)
        Dim logins As New List(Of String)()
        Dim sql As String = "SELECT shopLogin FROM bancasella_impostazioni_azienda WHERE COALESCE(TRIM(shopLogin),'')<>''"
        If companyId > 0 Then sql &= " AND AziendeId=?aziendaId"
        Using command As New MySqlCommand(sql, connection, transaction)
            If companyId > 0 Then command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = companyId
            Using reader As MySqlDataReader = command.ExecuteReader()
                While reader.Read()
                    logins.Add(Convert.ToString(reader(0), CultureInfo.InvariantCulture))
                End While
            End Using
        End Using
        Return logins
    End Function

    ' Prima di chiamare il servizio della banca: il negozio ricevuto deve essere uno di quelli configurati. Ogni errore = False.
    Public Shared Function IsKnownLogin(ByVal connectionString As String, ByVal login As String) As Boolean
        Try
            Return LoginIsConfigured(connectionString, login)
        Catch
            Return False
        End Try
    End Function

    ' Come IsKnownLogin, ma un errore di lettura esce a chi chiama: per la notifica "non lo so" non e "negozio sconosciuto".
    Public Shared Function LoginIsConfigured(ByVal connectionString As String, ByVal login As String) As Boolean
        If String.IsNullOrWhiteSpace(connectionString) OrElse String.IsNullOrWhiteSpace(login) Then Return False
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Return ContainsLogin(LoadLogins(connection, Nothing, 0), login)
        End Using
    End Function

    ' Azienda del negozio che ha incassato, solo se e una sola: serve all'avviso quando il documento non si riconosce.
    Private Shared Function CompanyOfLogin(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal login As String) As Integer
        Using command As New MySqlCommand("SELECT CASE WHEN COUNT(DISTINCT AziendeId)=1 THEN MAX(AziendeId) ELSE 0 END FROM bancasella_impostazioni_azienda WHERE UPPER(TRIM(shopLogin))=UPPER(?negozio)", connection, transaction)
            command.Parameters.Add("?negozio", MySqlDbType.VarChar, 50).Value = If(login, String.Empty).Trim()
            Return Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture)
        End Using
    End Function

    ' Blocca la riga del documento per chiave primaria e ne legge i fatti. I dati di contorno (metodo, totale) servono solo agli avvisi.
    Public Shared Function LoadFactsForUpdate(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal documentId As Integer) As BancaSellaDocumentFacts
        Dim facts As New BancaSellaDocumentFacts() With {.DocumentId = documentId}
        Dim paymentTypeId As Integer = 0
        Using command As New MySqlCommand("SELECT COALESCE(AziendeId,0), COALESCE(Pagato,0), COALESCE(NDocumento,0), COALESCE(YEAR(DataDocumento),0), COALESCE(PagamentiTipoId,0), COALESCE(StatiId,0) FROM documenti WHERE id=?id FOR UPDATE", connection, transaction)
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            Using reader As MySqlDataReader = command.ExecuteReader()
                If Not reader.Read() Then Return facts
                facts.Exists = True
                facts.AziendeId = Convert.ToInt32(reader(0), CultureInfo.InvariantCulture)
                facts.Pagato = Convert.ToInt32(reader(1), CultureInfo.InvariantCulture)
                facts.DocumentNumber = Convert.ToInt64(reader(2), CultureInfo.InvariantCulture)
                facts.DocumentYear = Convert.ToInt32(reader(3), CultureInfo.InvariantCulture)
                paymentTypeId = Convert.ToInt32(reader(4), CultureInfo.InvariantCulture)
                facts.Cancelled = Convert.ToInt32(reader(5), CultureInfo.InvariantCulture) = 3
            End Using
        End Using
        Using command As New MySqlCommand("SELECT COALESCE((SELECT MAX(COALESCE(OnLine,0)) FROM pagamentitipo WHERE id=?pagamento),0), COALESCE((SELECT MAX(TotaleDocumento) FROM documentipie WHERE DocumentiId=?id),0)", connection, transaction)
            command.Parameters.Add("?pagamento", MySqlDbType.Int32).Value = paymentTypeId
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            Using reader As MySqlDataReader = command.ExecuteReader()
                If reader.Read() Then
                    facts.PaymentOnline = Convert.ToInt32(reader(0), CultureInfo.InvariantCulture)
                    facts.TotalDocument = Convert.ToDecimal(reader(1), CultureInfo.InvariantCulture)
                End If
            End Using
        End Using
        Return facts
    End Function

    ' Chiamata server-to-server. Una transazione: blocco del documento, decisione sui fatti riletti, riga dell'incasso e stato
    ' del documento insieme. Il servizio della banca e gia stato chiamato PRIMA (mai dentro la transazione). Le eccezioni escono a chi chiama.
    Public Shared Function ProcessServerCallback(ByVal connectionString As String, ByVal receivedLogin As String, ByVal fields As BancaSellaDecrypted) As BancaSellaCallbackDecision
        Return ProcessResult(connectionString, receivedLogin, fields, False)
    End Function

    ' SITE-STALLED-PAYMENTS-1A: ritorno del cliente, se la notifica della banca si e persa. Stessi dati cifrati dalla banca, stessa transazione e stesse regole;
    ' in piu scrive solo un pagamento riuscito di un tentativo riconosciuto (id, documento, azienda, negozio). Un rifiuto lo registra solo la notifica.
    ' La notifica che arriva dopo trova lo stesso codice: nessuna seconda riga, nessuna seconda conferma.
    Public Shared Function ProcessCustomerReturn(ByVal connectionString As String, ByVal receivedLogin As String, ByVal fields As BancaSellaDecrypted) As BancaSellaCallbackDecision
        Return ProcessResult(connectionString, receivedLogin, fields, True)
    End Function

    Private Shared Function ProcessResult(ByVal connectionString As String, ByVal receivedLogin As String, ByVal fields As BancaSellaDecrypted, ByVal customerReturn As Boolean) As BancaSellaCallbackDecision
        Dim documentId As Integer = 0
        Dim site As String = String.Empty
        Dim isCoupon As Boolean = False
        Dim attemptRef As Long = 0
        If fields Is Nothing OrElse Not TryParseCustomInfo(fields.CustomInfo, documentId, site, isCoupon, attemptRef) OrElse isCoupon Then
            Return New BancaSellaCallbackDecision() With {.Reason = "riferimento del documento non valido"}
        End If
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Dim transaction As MySqlTransaction = connection.BeginTransaction()
            Try
                Dim facts As BancaSellaDocumentFacts = LoadFactsForUpdate(connection, transaction, documentId)
                Dim known As Boolean = ContainsLogin(LoadLogins(connection, transaction, 0), receivedLogin)
                Dim ofCompany As Boolean = facts.Exists AndAlso ContainsLogin(LoadLogins(connection, transaction, facts.AziendeId), receivedLogin)
                facts.AttemptRef = attemptRef
                If facts.Exists Then LoadAttemptFacts(connection, transaction, facts, receivedLogin)
                Dim decision As BancaSellaCallbackDecision = Decide(known, ofCompany, fields, facts)
                If customerReturn AndAlso Not (facts.AttemptFound AndAlso facts.AttemptShopMatches AndAlso String.Equals(If(fields.TransactionResult, String.Empty).Trim(), "OK", StringComparison.OrdinalIgnoreCase)) Then
                    decision.Action = BancaSellaCallbackAction.NoChange
                    decision.Reason = "ritorno senza un pagamento riuscito e riconosciuto"
                    decision.DocumentId = 0
                    Return decision
                End If
                decision.DocumentId = documentId
                decision.NoticeCompanyId = If(ofCompany, facts.AziendeId, CompanyOfLogin(connection, transaction, receivedLogin))
                Select Case decision.Action
                    Case BancaSellaCallbackAction.MarkPaid
                        RecordPayment(connection, transaction, documentId, fields)
                        If UpdateDocument(connection, transaction, facts, "pagato=1, StatoPagamentoWeb=2", PaidOutcome) <> 1 Then
                            Throw New DataException("Banca Sella: il documento non e stato aggiornato.")
                        End If
                        CloseAttempt(connection, transaction, facts, True, fields.AuthorizationCode)
                    Case BancaSellaCallbackAction.RecordOnlyAlreadyPaid
                        decision.NewCharge = RecordPayment(connection, transaction, documentId, fields)
                        CloseAttempt(connection, transaction, facts, True, fields.AuthorizationCode)
                    Case BancaSellaCallbackAction.RecordForReview
                        decision.NewCharge = RecordPayment(connection, transaction, documentId, fields)
                        UpdateDocument(connection, transaction, facts, "StatoPagamentoWeb=1", ReviewOutcome)
                        CloseAttempt(connection, transaction, facts, True, fields.AuthorizationCode)
                    Case BancaSellaCallbackAction.MarkFailed
                        UpdateDocument(connection, transaction, facts, "StatoPagamentoWeb=3", BuildFailedOutcome(fields.ErrorCode, fields.ErrorDescription))
                        CloseAttempt(connection, transaction, facts, False, String.Empty)
                    Case BancaSellaCallbackAction.AttemptOnly
                        CloseAttempt(connection, transaction, facts, False, String.Empty)
                End Select
                transaction.Commit()
                Return decision
            Catch
                Try
                    transaction.Rollback()
                Catch
                End Try
                Throw
            Finally
                transaction.Dispose()
            End Try
        End Using
    End Function

    ' Una riga per coppia (documento, codice di autorizzazione): la stessa conferma ripetuta non raddoppia, un incasso diverso si aggiunge. True = riga nuova.
    Private Shared Function RecordPayment(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal documentId As Integer, ByVal fields As BancaSellaDecrypted) As Boolean
        Dim code As String = If(fields.AuthorizationCode, String.Empty).Trim()
        If code.Length > 50 Then code = code.Substring(0, 50)
        Dim number As String = If(fields.ShopTransactionId, String.Empty).Trim()
        If number.Length > 20 Then number = number.Substring(0, 20)
        Using check As New MySqlCommand("SELECT COUNT(*) FROM bancasella_ordini_pagati WHERE DocumentiId=?id AND codiceAutorizzazione=?codice", connection, transaction)
            check.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            check.Parameters.Add("?codice", MySqlDbType.VarChar, 50).Value = code
            If Convert.ToInt64(check.ExecuteScalar(), CultureInfo.InvariantCulture) > 0L Then Return False
        End Using
        Using insert As New MySqlCommand("INSERT INTO bancasella_ordini_pagati (DocumentiId,numeroDocumento,codiceAutorizzazione) VALUES (?id,?numero,?codice)", connection, transaction)
            insert.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            insert.Parameters.Add("?numero", MySqlDbType.VarChar, 20).Value = number
            insert.Parameters.Add("?codice", MySqlDbType.VarChar, 50).Value = code
            insert.ExecuteNonQuery()
        End Using
        Return True
    End Function

    ' Lo stato cambia solo su un documento della stessa azienda ancora in attesa (Pagato = 0): mai un passo indietro.
    Private Shared Function UpdateDocument(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal facts As BancaSellaDocumentFacts,
                                           ByVal assignments As String, ByVal outcome As String) As Integer
        Using update As New MySqlCommand("UPDATE documenti SET " & assignments & ", DataStatoPagamentoWeb=CURRENT_TIMESTAMP, UltimoEsitoPagamentoWeb=?esito " &
                                         "WHERE id=?id AND AziendeId=?aziendaId AND COALESCE(Pagato,0)=0", connection, transaction)
            update.Parameters.Add("?esito", MySqlDbType.VarChar, 255).Value = SanitizeOutcome(outcome)
            update.Parameters.Add("?id", MySqlDbType.Int32).Value = facts.DocumentId
            update.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = facts.AziendeId
            Return update.ExecuteNonQuery()
        End Using
    End Function

    ' Fatti del tentativo, riletti con il documento gia bloccato. Tabella assente (1146): nessun tentativo, valgono le regole degli avvii precedenti.
    Private Shared Sub LoadAttemptFacts(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal facts As BancaSellaDocumentFacts, ByVal receivedLogin As String)
        Try
            Using command As New MySqlCommand("SELECT COUNT(*) FROM bancasella_tentativi WHERE DocumentiId=?id AND Stato='AVVIATO' AND id<>?tentativo AND DataAvvio > DATE_SUB(NOW(), INTERVAL ?minuti MINUTE) FOR UPDATE", connection, transaction)
                command.Parameters.Add("?id", MySqlDbType.Int32).Value = facts.DocumentId
                command.Parameters.Add("?tentativo", MySqlDbType.Int64).Value = facts.AttemptRef
                command.Parameters.Add("?minuti", MySqlDbType.Int32).Value = KeepStoreRemotePayment.SellaStartGuardMinutes
                facts.OtherOpenAttempt = Convert.ToInt64(command.ExecuteScalar(), CultureInfo.InvariantCulture) > 0L
            End Using
            If facts.AttemptRef > 0L Then
                Using command As New MySqlCommand("SELECT t.Stato, t.ShopLogin, t.Importo, t.Valuta, (SELECT COUNT(*) FROM bancasella_tentativi n WHERE n.DocumentiId=t.DocumentiId AND n.id>t.id) " &
                                                  "FROM bancasella_tentativi t WHERE t.id=?tentativo AND t.DocumentiId=?id AND t.AziendeId=?aziendaId FOR UPDATE", connection, transaction)
                    command.Parameters.Add("?tentativo", MySqlDbType.Int64).Value = facts.AttemptRef
                    command.Parameters.Add("?id", MySqlDbType.Int32).Value = facts.DocumentId
                    command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = facts.AziendeId
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        If reader.Read() Then
                            facts.AttemptFound = True
                            facts.AttemptState = Convert.ToString(reader(0), CultureInfo.InvariantCulture)
                            facts.AttemptShopMatches = SameLogin(Convert.ToString(reader(1), CultureInfo.InvariantCulture), receivedLogin)
                            facts.AttemptAmount = Convert.ToDecimal(reader(2), CultureInfo.InvariantCulture)
                            facts.AttemptCurrency = Convert.ToString(reader(3), CultureInfo.InvariantCulture)
                            facts.AttemptIsLatest = Convert.ToInt64(reader(4), CultureInfo.InvariantCulture) = 0L
                        End If
                    End Using
                End Using
            End If
        Catch ex As MySqlException When ex.Number = 1146
            facts.AttemptFound = False
            facts.OtherOpenAttempt = False
        End Try
        Using command As New MySqlCommand("SELECT COUNT(*) FROM bancasella_ordini_pagati WHERE DocumentiId=?id AND COALESCE(codiceAutorizzazione,'')<>''", connection, transaction)
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = facts.DocumentId
            facts.PaymentRecorded = Convert.ToInt64(command.ExecuteScalar(), CultureInfo.InvariantCulture) > 0L
        End Using
    End Sub

    ' Esito sul tentativo: OK da AVVIATO, KO o RILASCIATO (finale); KO solo da AVVIATO.
    Private Shared Sub CloseAttempt(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal facts As BancaSellaDocumentFacts, ByVal ok As Boolean, ByVal code As String)
        If Not facts.AttemptFound Then Return
        Dim sql As String
        If ok Then
            sql = "UPDATE bancasella_tentativi SET Stato='OK', DataEsito=NOW(), CodiceAutorizzazione=?codice WHERE id=?tentativo AND DocumentiId=?id AND Stato IN ('AVVIATO','KO','RILASCIATO')"
        Else
            sql = "UPDATE bancasella_tentativi SET Stato='KO', DataEsito=NOW() WHERE id=?tentativo AND DocumentiId=?id AND Stato='AVVIATO'"
        End If
        Dim value As String = If(code, String.Empty).Trim()
        If value.Length > 50 Then value = value.Substring(0, 50)
        Using command As New MySqlCommand(sql, connection, transaction)
            command.Parameters.Add("?codice", MySqlDbType.VarChar, 50).Value = value
            command.Parameters.Add("?tentativo", MySqlDbType.Int64).Value = facts.AttemptRef
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = facts.DocumentId
            command.ExecuteNonQuery()
        End Using
    End Sub

    ' BANCASELLA-ATTEMPTS-1A: avvio della carta in una transazione. Restituisce l'id del tentativo, 0 se l'avvio non e ammesso (documento non del cliente
    ' o dell'azienda, pagato, stato non ammesso, avvio precedente ancora nella guardia, tentativo aperto, incasso gia registrato). Le eccezioni, anche la
    ' tabella dei tentativi assente, escono a chi chiama: la carta non si lancia.
    Public Shared Function StartAttempt(ByVal connectionString As String, ByVal documentId As Integer, ByVal utentiId As Long, ByVal aziendaId As Integer,
                                        ByVal shopLogin As String, ByVal amount As Decimal, ByVal currency As String) As Long
        If documentId <= 0 OrElse utentiId <= 0 OrElse aziendaId <= 0 OrElse Not IsValidStartLogin(shopLogin) OrElse amount <= 0D OrElse String.IsNullOrEmpty(currency) Then Return 0L
        Dim minutes As Integer = KeepStoreRemotePayment.SellaStartGuardMinutes
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Dim transaction As MySqlTransaction = connection.BeginTransaction()
            Try
                Dim admitted As Boolean
                Using command As New MySqlCommand("SELECT CASE WHEN COALESCE(Pagato,0)=0 AND COALESCE(StatoPagamentoWeb,0) IN (0,1,3,4,5) AND NOT (COALESCE(UltimoEsitoPagamentoWeb,'')=?avviato " &
                                                  "AND (DataStatoPagamentoWeb IS NULL OR DataStatoPagamentoWeb > DATE_SUB(NOW(), INTERVAL ?minuti MINUTE))) THEN 1 ELSE 0 END " &
                                                  "FROM documenti WHERE id=?id AND UtentiId=?utente AND AziendeId=?aziendaId FOR UPDATE", connection, transaction)
                    command.Parameters.Add("?avviato", MySqlDbType.VarChar, 255).Value = KeepStoreRemotePayment.SellaStartedOutcome
                    command.Parameters.Add("?minuti", MySqlDbType.Int32).Value = minutes
                    command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                    command.Parameters.Add("?utente", MySqlDbType.Int64).Value = utentiId
                    command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = aziendaId
                    Dim value As Object = command.ExecuteScalar()
                    admitted = value IsNot Nothing AndAlso Not Convert.IsDBNull(value) AndAlso Convert.ToInt32(value, CultureInfo.InvariantCulture) = 1
                End Using
                If admitted Then
                    Using command As New MySqlCommand("SELECT COUNT(*) FROM bancasella_tentativi WHERE DocumentiId=?id AND Stato='AVVIATO' AND DataAvvio > DATE_SUB(NOW(), INTERVAL ?minuti MINUTE) FOR UPDATE", connection, transaction)
                        command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                        command.Parameters.Add("?minuti", MySqlDbType.Int32).Value = minutes
                        admitted = Convert.ToInt64(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 0L
                    End Using
                End If
                If admitted Then
                    Using command As New MySqlCommand("SELECT COUNT(*) FROM bancasella_ordini_pagati WHERE DocumentiId=?id AND COALESCE(codiceAutorizzazione,'')<>''", connection, transaction)
                        command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                        admitted = Convert.ToInt64(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 0L
                    End Using
                End If
                Dim attemptId As Long = 0L
                If admitted Then
                    Using command As New MySqlCommand("INSERT INTO bancasella_tentativi (DocumentiId,AziendeId,UtentiId,ShopLogin,Importo,Valuta,Stato) VALUES (?id,?aziendaId,?utente,?negozio,?importo,?valuta,'AVVIATO')", connection, transaction)
                        command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                        command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = aziendaId
                        command.Parameters.Add("?utente", MySqlDbType.Int64).Value = utentiId
                        command.Parameters.Add("?negozio", MySqlDbType.VarChar, 20).Value = shopLogin.Trim()
                        command.Parameters.Add("?importo", MySqlDbType.Decimal).Value = amount
                        command.Parameters.Add("?valuta", MySqlDbType.VarChar, 3).Value = currency
                        command.ExecuteNonQuery()
                        attemptId = command.LastInsertedId
                    End Using
                    Using command As New MySqlCommand("UPDATE documenti SET DataStatoPagamentoWeb=CURRENT_TIMESTAMP, UltimoEsitoPagamentoWeb=?avviato WHERE id=?id", connection, transaction)
                        command.Parameters.Add("?avviato", MySqlDbType.VarChar, 255).Value = KeepStoreRemotePayment.SellaStartedOutcome
                        command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                        command.ExecuteNonQuery()
                    End Using
                End If
                transaction.Commit()
                Return attemptId
            Catch
                Try
                    transaction.Rollback()
                Catch
                End Try
                Throw
            Finally
                transaction.Dispose()
            End Try
        End Using
    End Function

    ' La banca non ha dato il link: si rilascia SOLO questo tentativo e solo se ancora AVVIATO; il testo di avvio sul documento si toglie solo se non resta
    ' nessun altro tentativo aperto. Le eccezioni escono a chi chiama.
    Public Shared Sub ReleaseAttempt(ByVal connectionString As String, ByVal attemptId As Long, ByVal documentId As Integer, ByVal utentiId As Long, ByVal aziendaId As Integer)
        If attemptId <= 0L OrElse documentId <= 0 OrElse utentiId <= 0 OrElse aziendaId <= 0 Then Return
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Dim transaction As MySqlTransaction = connection.BeginTransaction()
            Try
                Dim released As Integer = 0
                Using command As New MySqlCommand("SELECT COUNT(*) FROM documenti WHERE id=?id AND UtentiId=?utente AND AziendeId=?aziendaId FOR UPDATE", connection, transaction)
                    command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                    command.Parameters.Add("?utente", MySqlDbType.Int64).Value = utentiId
                    command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = aziendaId
                    If Convert.ToInt64(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 1L Then
                        Using release As New MySqlCommand("UPDATE bancasella_tentativi SET Stato='RILASCIATO', DataEsito=NOW() WHERE id=?tentativo AND DocumentiId=?id AND Stato='AVVIATO'", connection, transaction)
                            release.Parameters.Add("?tentativo", MySqlDbType.Int64).Value = attemptId
                            release.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                            released = release.ExecuteNonQuery()
                        End Using
                    End If
                End Using
                If released = 1 Then
                    Dim open As Long
                    Using command As New MySqlCommand("SELECT COUNT(*) FROM bancasella_tentativi WHERE DocumentiId=?id AND Stato='AVVIATO' AND DataAvvio > DATE_SUB(NOW(), INTERVAL ?minuti MINUTE)", connection, transaction)
                        command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                        command.Parameters.Add("?minuti", MySqlDbType.Int32).Value = KeepStoreRemotePayment.SellaStartGuardMinutes
                        open = Convert.ToInt64(command.ExecuteScalar(), CultureInfo.InvariantCulture)
                    End Using
                    If open = 0L Then
                        Using command As New MySqlCommand("UPDATE documenti SET UltimoEsitoPagamentoWeb=?rilasciato WHERE id=?id AND COALESCE(Pagato,0)=0 AND COALESCE(UltimoEsitoPagamentoWeb,'')=?avviato", connection, transaction)
                            command.Parameters.Add("?rilasciato", MySqlDbType.VarChar, 255).Value = KeepStoreRemotePayment.SellaReleasedOutcome
                            command.Parameters.Add("?avviato", MySqlDbType.VarChar, 255).Value = KeepStoreRemotePayment.SellaStartedOutcome
                            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                            command.ExecuteNonQuery()
                        End Using
                    End If
                End If
                transaction.Commit()
            Catch
                Try
                    transaction.Rollback()
                Catch
                End Try
                Throw
            Finally
                transaction.Dispose()
            End Try
        End Using
    End Sub

    ' Host dell'azienda del documento (canonico e alias). Ogni errore = lista vuota (ritorno relativo).
    Public Shared Function LoadCompanyHosts(ByVal connectionString As String, ByVal documentId As Integer) As List(Of String)
        Dim hosts As New List(Of String)()
        If String.IsNullOrWhiteSpace(connectionString) OrElse documentId <= 0 Then Return hosts
        Try
            Using connection As New MySqlConnection(connectionString)
                connection.Open()
                Using command As New MySqlCommand("SELECT a.URL1, a.URL2 FROM documenti d INNER JOIN aziende a ON a.id=d.AziendeId WHERE d.id=?id", connection)
                    command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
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

    ' Riga di registro senza dati del cliente: esito della decisione, documento, esito e codici tecnici della banca, avvisi.
    Public Shared Function DescribeForLog(ByVal channel As String, ByVal decision As BancaSellaCallbackDecision, ByVal fields As BancaSellaDecrypted) As String
        Dim text As String = "BancaSella " & SanitizeOutcome(channel)
        If decision IsNot Nothing Then
            text &= " azione=" & decision.Action.ToString() & " documento=" & decision.DocumentId.ToString(CultureInfo.InvariantCulture)
            If decision.Reason.Length > 0 Then text &= " motivo=" & SanitizeOutcome(decision.Reason)
            If decision.Warnings.Count > 0 Then text &= " avvisi=" & SanitizeOutcome(String.Join("; ", decision.Warnings))
        End If
        If fields IsNot Nothing Then
            text &= " esito=" & SanitizeOutcome(fields.TransactionResult) & " ordine=" & SanitizeOutcome(fields.ShopTransactionId) &
                    " banca=" & SanitizeOutcome(fields.BankTransactionId) & " importo=" & SanitizeOutcome(fields.Amount) & " valuta=" & SanitizeOutcome(fields.Currency) &
                    " codice=" & If(If(fields.AuthorizationCode, String.Empty).Trim().Length > 0, "presente", "assente")
        End If
        If text.Length > 1000 Then text = text.Substring(0, 1000)
        Return text
    End Function

    ' Il registro usa una connessione propria, cosi resta anche se la transazione del pagamento viene annullata. Non interrompe mai il flusso.
    Public Shared Sub WriteLog(ByVal connectionString As String, ByVal ip As String, ByVal text As String)
        TryWriteLog(connectionString, ip, text)
    End Sub

    ' True solo se la riga e scritta: serve a chi usa il registro per ricordare un avviso gia inviato.
    Public Shared Function TryWriteLog(ByVal connectionString As String, ByVal ip As String, ByVal text As String) As Boolean
        Try
            Dim safeIp As String = If(ip, String.Empty)
            If safeIp.Length > 20 Then safeIp = safeIp.Substring(0, 20)
            Dim safeText As String = If(text, String.Empty)
            If safeText.Length > 1000 Then safeText = safeText.Substring(0, 1000)
            Using connection As New MySqlConnection(connectionString)
                connection.Open()
                Using command As New MySqlCommand("INSERT INTO bancasella_log (IP, Log, XML) VALUES (?ip, ?log, '')", connection)
                    command.Parameters.Add("?ip", MySqlDbType.VarChar, 20).Value = safeIp
                    command.Parameters.Add("?log", MySqlDbType.VarChar, 1000).Value = safeText
                    Return command.ExecuteNonQuery() = 1
                End Using
            End Using
        Catch
            Return False
        End Try
    End Function

    ' ---------------------------------------------------------------- avvio della carta (BANCASELLA-START-CONFIG-1A)

    ' Login utilizzabile all'avvio: stessa regola del pie di pagina (token di lettere, cifre, _ e -; mai il segnaposto GESPAY).
    Public Shared Function IsValidStartLogin(ByVal login As String) As Boolean
        Dim value As String = If(login, String.Empty).Trim()
        If value.Length = 0 Then Return False
        If String.Equals(value, "GESPAY", StringComparison.OrdinalIgnoreCase) Then Return False
        Return System.Text.RegularExpressions.Regex.IsMatch(value, "^[A-Za-z0-9_-]+$")
    End Function

    ' Negozio da lanciare per un documento: solo righe dell'azienda del documento (la conferma della banca accetta solo quelle). Se esistono righe per il
    ' metodo del documento decidono loro (un solo login attivo distinto, altrimenti Nothing: un negozio spento resta spento). Se nessuna riga per quel
    ' metodo (ordini del gestionale col metodo carta di un'altra azienda), l'unico login attivo dell'azienda. Ambiguita o niente = Nothing (fail-closed).
    Public Shared Function SelectStartLogin(ByVal rows As IEnumerable(Of BancaSellaStartRow), ByVal companyId As Integer, ByVal methodId As Integer) As String
        If rows Is Nothing OrElse companyId <= 0 Then Return Nothing
        Dim hasMethodRow As Boolean = False
        Dim methodLogins As New List(Of String)()
        Dim companyLogins As New List(Of String)()
        For Each row As BancaSellaStartRow In rows
            If row Is Nothing OrElse row.AziendeId <> companyId Then Continue For
            If row.PagamentiTipoId = methodId Then hasMethodRow = True
            If row.Attivo <> 1 Then Continue For
            If Not IsValidStartLogin(row.ShopLogin) Then Continue For
            Dim login As String = row.ShopLogin.Trim()
            If row.PagamentiTipoId = methodId AndAlso Not ContainsLogin(methodLogins, login) Then methodLogins.Add(login)
            If Not ContainsLogin(companyLogins, login) Then companyLogins.Add(login)
        Next
        If methodLogins.Count = 1 Then Return methodLogins(0)
        If hasMethodRow Then Return Nothing
        If companyLogins.Count = 1 Then Return companyLogins(0)
        Return Nothing
    End Function

    ' Righe di configurazione della sola azienda. Gli errori escono al chiamante (che rifiuta con un messaggio generico).
    Public Shared Function LoadStartRows(ByVal connectionString As String, ByVal companyId As Integer) As List(Of BancaSellaStartRow)
        Dim rows As New List(Of BancaSellaStartRow)()
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Using command As New MySqlCommand("SELECT AziendeId, COALESCE(PagamentiTipoId,0), shopLogin, CAST(COALESCE(Attivo,0) AS SIGNED) FROM bancasella_impostazioni_azienda WHERE AziendeId=?aziendaId", connection)
                command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = companyId
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        rows.Add(New BancaSellaStartRow With {
                            .AziendeId = Convert.ToInt32(reader(0), CultureInfo.InvariantCulture),
                            .PagamentiTipoId = Convert.ToInt32(reader(1), CultureInfo.InvariantCulture),
                            .ShopLogin = If(reader.IsDBNull(2), Nothing, Convert.ToString(reader(2), CultureInfo.InvariantCulture)),
                            .Attivo = Convert.ToInt32(reader(3), CultureInfo.InvariantCulture)})
                    End While
                End Using
            End Using
        End Using
        Return rows
    End Function
End Class
