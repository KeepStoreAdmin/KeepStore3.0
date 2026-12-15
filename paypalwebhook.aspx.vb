Imports System
Imports System.Collections
Imports System.Collections.Generic
Imports System.Globalization
Imports System.IO
Imports System.Web
Imports System.Web.Script.Serialization

Partial Class paypalwebhook
    Inherits System.Web.UI.Page

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        Response.ContentType = "text/plain"
        If Not String.Equals(Request.HttpMethod, "POST", StringComparison.OrdinalIgnoreCase) Then Finish(405, "METHOD_NOT_ALLOWED") : Return
        If Not Request.IsSecureConnection OrElse Request.Url Is Nothing OrElse Not String.Equals(Request.Url.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase) Then Finish(403, "HTTPS_REQUIRED") : Return
        If Not PayPalCheckoutSafetyPolicy.CanUseLiveWebhook(HttpContext.Current) Then Finish(403, "INGRESS_NOT_ALLOWED") : Return
        Dim raw As String
        Using reader As New StreamReader(Request.InputStream)
            raw = reader.ReadToEnd()
        End Using
        If raw.Length = 0 OrElse raw.Length > 1048576 Then Finish(400, "INVALID_EVENT") : Return
        Dim serializer As New JavaScriptSerializer()
        Dim eventData As IDictionary(Of String, Object)
        Try
            eventData = TryCast(serializer.DeserializeObject(raw), IDictionary(Of String, Object))
        Catch
            Finish(400, "INVALID_EVENT") : Return
        End Try
        If eventData Is Nothing Then Finish(400, "INVALID_EVENT") : Return
        Dim eventId As String = SafeExternal(ReadString(eventData, "id"))
        Dim eventType As String = ReadString(eventData, "event_type").ToUpperInvariant()
        If eventId = String.Empty OrElse Not IsSupportedEvent(eventType) Then Finish(202, "IGNORED") : Return
        Dim resource As IDictionary(Of String, Object) = ReadDictionary(eventData, "resource")
        If resource Is Nothing Then Finish(400, "INVALID_RESOURCE") : Return
        Dim captureId As String = String.Empty
        Dim orderId As String = ResolveOrderId(eventType, resource, captureId)
        If orderId = String.Empty Then Finish(400, "ORDER_ID_REQUIRED") : Return
        ' PAYPAL-PAY-FIRST-RECOVERY-1A (P3b): un ordine PayPal puo appartenere a un pagamento aperto PRIMA dell'ordine (tentativo): gli eventi di autorizzazione e quelli
        ' di un ordine non ancora creato non hanno una riga PayPal del documento. Il tentativo si cerca per primo e la firma si verifica comunque prima di agire.
        ' PAYPAL-WEBHOOK-DB-ERROR-1A: un errore del database non e "nessun tentativo" (darebbe 202 e PayPal non ripeterebbe l'evento).
        Dim payFirstAttempt As PayPalAttemptRecord = Nothing
        If Not PayPalPaymentAttempts.TryLoadForSystemByOrderId(orderId, payFirstAttempt) Then Finish(503, "LOOKUP_UNAVAILABLE") : Return
        Dim tx As PayPalCheckoutTransactionInfo = PayPalCheckoutRepository.LoadTransactionForExternalReference(If(orderId <> String.Empty, orderId, captureId))
        If tx IsNot Nothing AndAlso tx.LoadStatus = PayPalTransactionLookupStatus.TechnicalError Then Finish(503, "LOOKUP_UNAVAILABLE") : Return
        Dim hasTransaction As Boolean = tx IsNot Nothing AndAlso tx.Exists
        If Not hasTransaction AndAlso payFirstAttempt Is Nothing Then Finish(202, "UNKNOWN_TRANSACTION") : Return
        Dim cfg As PayPalCheckoutConfig = If(hasTransaction, PayPalCheckoutConfig.LoadForDocument(tx.DocumentiId), PayPalCheckoutConfig.LoadForCompanyPayment(payFirstAttempt.AziendeId, payFirstAttempt.PagamentiTipoId))
        Dim eventCompanyId As Integer = If(hasTransaction, tx.AziendeId, payFirstAttempt.AziendeId)
        Dim eventAccountId As Integer = If(hasTransaction, tx.PayPalAccountId, payFirstAttempt.PayPalAccountId)
        If cfg Is Nothing OrElse cfg.AziendeId <> eventCompanyId OrElse cfg.AccountId <> eventAccountId OrElse Not cfg.IsWebhookConfigured Then Finish(403, "CONFIGURATION_UNAVAILABLE") : Return
        Dim verification As PayPalWebhookVerificationResult = New PayPalOrdersV2Client(cfg).VerifyWebhookSignature(
            Request.Headers("PAYPAL-TRANSMISSION-ID"), Request.Headers("PAYPAL-TRANSMISSION-TIME"), Request.Headers("PAYPAL-CERT-URL"),
            Request.Headers("PAYPAL-AUTH-ALGO"), Request.Headers("PAYPAL-TRANSMISSION-SIG"), raw)
        If verification Is Nothing OrElse Not verification.Success Then Finish(400, "SIGNATURE_REJECTED") : Return

        ' Eventi di autorizzazione: riguardano solo i tentativi, mai il percorso di sempre (BuildSnapshot li scambierebbe per un incasso rifiutato).
        If eventType.StartsWith("PAYMENT.AUTHORIZATION.", StringComparison.Ordinal) Then
            Dim authorizationOutcome As String = PayPalPayFirstRecovery.HandleAuthorizationEvent(payFirstAttempt, eventType, cfg, New PayPalOrdersV2Client(cfg))
            raw = String.Empty
            If authorizationOutcome = "NOT_RECORDED" OrElse authorizationOutcome = "UNKNOWN_NOT_RESOLVED" Then Finish(500, "STATE_UPDATE_FAILED") : Return
            Finish(200, "OK")
            Return
        End If

        ' Ordine senza documento (pay-first prima dell'ordine): un incasso si registra sul tentativo (anche orfano), il resto non richiede nulla.
        If Not hasTransaction Then
            If eventType = "PAYMENT.CAPTURE.COMPLETED" OrElse eventType = "PAYMENT.CAPTURE.PENDING" OrElse eventType = "PAYMENT.CAPTURE.DENIED" OrElse eventType = "PAYMENT.CAPTURE.DECLINED" Then
                ' La riga PayPal e letta prima della firma: se nel frattempo l'ordine e nato, non si conclude il tentativo senza pagare il documento (si ripete).
                Dim orderlessOutcome As String = PayPalPayFirstRecovery.SyncAfterCaptureEvent(orderId, captureId, BuildSnapshot(resource, orderId, captureId, eventType).CaptureStatus, True)
                If orderlessOutcome = "NOT_RECORDED" OrElse orderlessOutcome = "UNKNOWN_NOT_RESOLVED" OrElse orderlessOutcome = "HAS_DOCUMENT" OrElse orderlessOutcome = "LOOKUP_FAILED" Then Finish(500, "STATE_UPDATE_FAILED") : Return
            End If
            raw = String.Empty
            Finish(200, "OK")
            Return
        End If

        If eventType = "CHECKOUT.ORDER.APPROVED" Then
            ' La riga si cerca anche per capture: l'ordine dell'evento deve essere proprio quello della riga (e del tentativo letto sopra).
            If Not String.Equals(tx.PayPalOrderId, orderId, StringComparison.Ordinal) Then Finish(409, "EVENT_MISMATCH") : Return
            ProcessApprovedOrder(tx, cfg, eventId, payFirstAttempt)
            raw = String.Empty
            Return
        End If

        If eventType = "CHECKOUT.PAYMENT-APPROVAL.REVERSED" Then
            Dim reversedDoc As PayPalPaymentDocumentInfo = PayPalPaymentState.LoadDocumentForPayment(tx.DocumentiId)
            If Not MatchesOrderResource(tx, cfg, reversedDoc, resource) Then Finish(409, "EVENT_MISMATCH") : Return
            Dim reversed As New PayPalOrderSnapshot With {.OrderId = orderId, .Status = "FAILED"}
            If Not PayPalCheckoutRepository.ApplyAuthoritativeState(tx, reversed, eventId) Then Finish(500, "STATE_UPDATE_FAILED") : Return
            raw = String.Empty
            Finish(200, "OK")
            Return
        End If

        ' Ordine con documento: PayPal non mette il payee nella risorsa della capture, quindi l'evento non e la prova. Si rilegge l'ordine; con un
        ' tentativo pay-first (intent AUTHORIZE) cambia il validatore e, dopo il documento, si allinea il tentativo.
        Dim snapshot As PayPalOrderSnapshot = BuildSnapshot(resource, orderId, captureId, eventType)
        ReconcileCaptureEvent(tx, cfg, payFirstAttempt, eventId, orderId, snapshot, resource)
        raw = String.Empty
    End Sub
    Private Sub ProcessApprovedOrder(ByVal tx As PayPalCheckoutTransactionInfo,
                                     ByVal cfg As PayPalCheckoutConfig,
                                     ByVal eventId As String,
                                     ByVal payFirstAttempt As PayPalAttemptRecord)
        ' Un ordine PayPal con tentativo (intent AUTHORIZE) non passa MAI dal percorso CAPTURE di sempre: nessuna capture dell'ordine da qui.
        ' Il tentativo e quello letto all'ingresso (lettura riuscita): una seconda lettura potrebbe fallire e sembrare un ordine senza tentativo.
        If payFirstAttempt IsNot Nothing Then Finish(200, "OK") : Return
        Dim doc As PayPalPaymentDocumentInfo = PayPalPaymentState.LoadDocumentForPayment(tx.DocumentiId)
        If doc Is Nothing OrElse Not doc.Exists OrElse doc.AziendeId <> tx.AziendeId OrElse doc.PagamentiTipoId <> tx.PagamentiTipoId Then Finish(409, "DOCUMENT_MISMATCH") : Return
        Dim client As New PayPalOrdersV2Client(cfg)
        Dim details As PayPalOrdersV2Result = client.GetOrder(tx.PayPalOrderId)
        If details Is Nothing OrElse Not details.Success OrElse Not PayPalOrdersV2Client.ValidateSnapshotAgainstAttempt(doc, cfg, tx.PayPalOrderId, details.Snapshot, tx.Importo, tx.Valuta) Then Finish(409, "ORDER_MISMATCH") : Return
        Dim authoritative As PayPalOrderSnapshot = details.Snapshot
        If Not tx.IsCurrent AndAlso Not String.Equals(authoritative.CaptureStatus, "COMPLETED", StringComparison.OrdinalIgnoreCase) Then
            Finish(200, "OK") : Return
        End If
        If Not String.Equals(authoritative.CaptureStatus, "COMPLETED", StringComparison.OrdinalIgnoreCase) AndAlso
           Not String.Equals(authoritative.CaptureStatus, "PENDING", StringComparison.OrdinalIgnoreCase) Then
            If Not String.Equals(authoritative.Status, "APPROVED", StringComparison.OrdinalIgnoreCase) Then Finish(409, "ORDER_NOT_APPROVED") : Return
            ' PAYPAL-WEBHOOK-RETURN-RACE-1A: la pagina del cliente puo concludere lo stesso incasso nel frattempo (prenotazione rifiutata o capture respinta).
            ' Il documento pagato non basta per rispondere 200: si registra solo cio che PayPal conferma ora sull'ordine riletto e validato.
            If Not PayPalCheckoutRepository.TryBeginCapture(tx) Then
                authoritative = ReadCapturedOrder(client, doc, cfg, tx)
                If authoritative Is Nothing Then Finish(409, "CAPTURE_NOT_CURRENT") : Return
            Else
                Dim capture As PayPalOrdersV2Result = client.CaptureOrderVerified(doc, tx.PayPalOrderId, tx.CaptureRequestId, tx.Importo, tx.Valuta)
                If capture Is Nothing OrElse Not capture.Success OrElse Not PayPalOrdersV2Client.ValidateSnapshotAgainstAttempt(doc, cfg, tx.PayPalOrderId, capture.Snapshot, tx.Importo, tx.Valuta) Then
                    ' Il motivo resta nel registro (codice sicuro, nessun corpo).
                    PayPalPaymentState.LogCheckoutFailure("paypal-webhook", tx.DocumentiId, "Capture PayPal non verificata", PayPalOrdersV2Client.DescribeFailure(capture))
                    authoritative = ReadCapturedOrder(client, doc, cfg, tx)
                    If authoritative Is Nothing Then Finish(409, "CAPTURE_MISMATCH") : Return
                Else
                    authoritative = capture.Snapshot
                End If
            End If
        End If
        If Not PayPalCheckoutRepository.ApplyAuthoritativeState(tx, authoritative, eventId) Then Finish(500, "STATE_UPDATE_FAILED") : Return
        Finish(200, "OK")
    End Sub

    ' Ordine riletto su PayPal e validato con un incasso gia presente (COMPLETED o PENDING); Nothing in ogni altro caso, lettura non riuscita compresa.
    Private Shared Function ReadCapturedOrder(ByVal client As PayPalOrdersV2Client, ByVal doc As PayPalPaymentDocumentInfo,
                                              ByVal cfg As PayPalCheckoutConfig, ByVal tx As PayPalCheckoutTransactionInfo) As PayPalOrderSnapshot
        Dim latest As PayPalOrdersV2Result = client.GetOrder(tx.PayPalOrderId)
        If latest Is Nothing OrElse Not latest.Success OrElse Not PayPalOrdersV2Client.ValidateSnapshotAgainstAttempt(doc, cfg, tx.PayPalOrderId, latest.Snapshot, tx.Importo, tx.Valuta) Then Return Nothing
        If Not String.Equals(latest.Snapshot.CaptureStatus, "COMPLETED", StringComparison.OrdinalIgnoreCase) AndAlso
           Not String.Equals(latest.Snapshot.CaptureStatus, "PENDING", StringComparison.OrdinalIgnoreCase) Then Return Nothing
        Return latest.Snapshot
    End Function

    ' L'evento (firmato) dice solo quale ordine e quale capture guardare: lo stato si applica dall'ordine riletto su PayPal e validato come per ORDER.APPROVED
    ' (senza tentativo) o come alla conclusione del pay-first (con tentativo). Un rifiuto o una lettura incompleta non scrive nulla: PayPal rimanda l'evento.
    ' Il solo 500 dopo l'aggiornamento del documento riguarda l'allineamento del tentativo, che si ripete alla consegna successiva.
    Private Sub ReconcileCaptureEvent(ByVal tx As PayPalCheckoutTransactionInfo,
                                      ByVal cfg As PayPalCheckoutConfig,
                                      ByVal attempt As PayPalAttemptRecord,
                                      ByVal eventId As String,
                                      ByVal orderId As String,
                                      ByVal announced As PayPalOrderSnapshot,
                                      ByVal resource As IDictionary(Of String, Object))
        Dim doc As PayPalPaymentDocumentInfo = PayPalPaymentState.LoadDocumentForPayment(tx.DocumentiId)
        If Not MatchesIdentity(tx, cfg, doc) OrElse orderId <> tx.PayPalOrderId OrElse
           Not PayPalOrdersV2Client.HasMatchingCapture(announced, tx.Importo, tx.Valuta) OrElse ContradictsPayee(tx, resource) Then Finish(409, "EVENT_MISMATCH") : Return
        If attempt IsNot Nothing AndAlso Not MatchesAttempt(tx, attempt) Then Finish(409, "ATTEMPT_MISMATCH") : Return
        Dim client As New PayPalOrdersV2Client(cfg)
        Dim details As PayPalOrdersV2Result = client.GetOrder(tx.PayPalOrderId)
        If details Is Nothing OrElse Not details.Success OrElse details.Snapshot Is Nothing Then Finish(503, "ORDER_UNAVAILABLE") : Return
        Dim authoritative As PayPalOrderSnapshot = details.Snapshot
        Dim reason As String = If(attempt Is Nothing,
                                  PayPalOrdersV2Client.CheckOrderAgainstAttempt(doc, cfg, tx.PayPalOrderId, authoritative, tx.Importo, tx.Valuta),
                                  CheckPayFirstOrder(attempt, cfg, tx, authoritative))
        ' "CAPTURE" con zero capture e una lettura ancora incompleta (ordine COMPLETED senza capture visibile), non un ordine sbagliato.
        If reason.Length > 0 AndAlso Not (reason = "CAPTURE" AndAlso authoritative.CaptureCount = 0) Then Finish(409, "ORDER_MISMATCH_" & reason) : Return
        If authoritative.CaptureCount = 0 Then Finish(503, "CAPTURE_NOT_VISIBLE") : Return
        If Not String.Equals(authoritative.CaptureId, announced.CaptureId, StringComparison.Ordinal) Then Finish(409, "CAPTURE_ID_MISMATCH") : Return
        ' PayPal ancora indietro rispetto all'evento (esito annunciato, ordine ancora in attesa): si riprova piu tardi.
        If String.Equals(authoritative.CaptureStatus, "PENDING", StringComparison.OrdinalIgnoreCase) AndAlso announced.CaptureStatus <> "PENDING" Then Finish(503, "CAPTURE_STILL_PENDING") : Return
        If Not PayPalCheckoutRepository.ApplyAuthoritativeState(tx, authoritative, eventId) Then Finish(500, "STATE_UPDATE_FAILED") : Return
        If attempt IsNot Nothing Then
            Dim failure As String = AlignPayFirstAttempt(tx, orderId, authoritative)
            If failure.Length > 0 Then Finish(500, failure) : Return
            ' Il cliente puo non tornare: la conferma parte da qui, se il pagamento e concluso (non cambia la risposta a PayPal).
            PayPalPayFirstOrderEmail.TrySend(tx.DocumentiId)
        End If
        Finish(200, "OK")
    End Sub

    ' Riga PayPal del documento e tentativo da cui e nata devono essere la stessa operazione.
    Private Shared Function MatchesAttempt(ByVal tx As PayPalCheckoutTransactionInfo, ByVal attempt As PayPalAttemptRecord) As Boolean
        Return attempt.AziendeId = tx.AziendeId AndAlso attempt.DocumentiId = tx.DocumentiId AndAlso attempt.PagamentiTipoId = tx.PagamentiTipoId AndAlso
            attempt.PayPalAccountId = tx.PayPalAccountId AndAlso String.Equals(attempt.PayPalOrderId, tx.PayPalOrderId, StringComparison.Ordinal) AndAlso
            attempt.Importo = tx.Importo AndAlso String.Equals(attempt.Valuta, tx.Valuta, StringComparison.OrdinalIgnoreCase) AndAlso
            String.Equals(attempt.PayeeEmail, tx.PayeeEmail, StringComparison.OrdinalIgnoreCase) AndAlso
            String.Equals(attempt.MerchantId, tx.MerchantId, StringComparison.Ordinal)
    End Function

    ' Ordine AUTHORIZE riletto: azienda, riferimenti, importo e payee con il validatore della conclusione; in piu l'autorizzazione deve essere quella
    ' registrata e l'incasso, se c'e, deve avere importo e valuta del documento. Vuoto = valido.
    Private Shared Function CheckPayFirstOrder(ByVal attempt As PayPalAttemptRecord, ByVal cfg As PayPalCheckoutConfig,
                                               ByVal tx As PayPalCheckoutTransactionInfo, ByVal order As PayPalOrderSnapshot) As String
        Dim info As New PayPalAttemptInfo With {.AziendeId = attempt.AziendeId, .PagamentiTipoId = attempt.PagamentiTipoId, .AttemptId = attempt.Id, .Amount = attempt.Importo}
        Dim reason As String = PayPalOrdersV2Client.CheckApprovedAuthorizeOrder(info, cfg, tx.PayPalOrderId, order)
        If reason.Length > 0 Then Return reason
        If order.AuthorizationCount <> 0 AndAlso (order.Authorization Is Nothing OrElse Not String.Equals(order.Authorization.Id, attempt.PayPalAuthorizationId, StringComparison.Ordinal)) Then Return "AUTHORIZATION_ID"
        If order.CaptureCount <> 0 AndAlso Not PayPalOrdersV2Client.HasMatchingCapture(order, tx.Importo, tx.Valuta) Then Return "CAPTURE"
        Return String.Empty
    End Function

    ' Il tentativo si allinea dopo il documento. Un incasso COMPLETED lo conclude solo se il documento risulta pagato proprio con quella capture
    ' (ApplyAuthoritativeState risponde True anche per un evento gia visto, senza scrivere). Vuoto = fatto; altrimenti PayPal ripete l'evento.
    Private Shared Function AlignPayFirstAttempt(ByVal tx As PayPalCheckoutTransactionInfo, ByVal orderId As String, ByVal authoritative As PayPalOrderSnapshot) As String
        Dim doc As PayPalPaymentDocumentInfo = PayPalPaymentState.LoadDocumentForPayment(tx.DocumentiId)
        If doc Is Nothing OrElse Not doc.Exists Then Return "STATE_UPDATE_FAILED"
        Dim completed As Boolean = String.Equals(authoritative.CaptureStatus, "COMPLETED", StringComparison.OrdinalIgnoreCase)
        If completed AndAlso (doc.Pagato <> 1 OrElse Not String.Equals(doc.TransactionId, PayPalPaymentState.BuildCaptureMarker(authoritative.CaptureId), StringComparison.Ordinal)) Then Return "DOCUMENT_NOT_PAID"
        ' Un documento gia pagato non riporta indietro il tentativo per un esito in attesa o rifiutato letto in ritardo.
        If Not completed AndAlso doc.Pagato = 1 Then Return String.Empty
        Dim syncOutcome As String = PayPalPayFirstRecovery.SyncAfterCaptureEvent(orderId, authoritative.CaptureId, authoritative.CaptureStatus)
        If syncOutcome = "NOT_RECORDED" OrElse syncOutcome = "UNKNOWN_NOT_RESOLVED" OrElse syncOutcome = "NO_ATTEMPT" OrElse syncOutcome = "NO_CAPTURE_ID" OrElse syncOutcome = "LOOKUP_FAILED" Then Return "STATE_UPDATE_FAILED"
        Return String.Empty
    End Function

    ' Nell'evento il payee di norma manca (ammesso); se c'e, anche vuoto o non leggibile, deve coincidere con quello del tentativo.
    Private Shared Function ContradictsPayee(ByVal tx As PayPalCheckoutTransactionInfo, ByVal resource As IDictionary(Of String, Object)) As Boolean
        If Not resource.ContainsKey("payee") Then Return False
        Dim payee As IDictionary(Of String, Object) = ReadDictionary(resource, "payee")
        If payee Is Nothing Then Return True
        Return (payee.ContainsKey("email_address") AndAlso Not String.Equals(ReadString(payee, "email_address"), tx.PayeeEmail, StringComparison.OrdinalIgnoreCase)) OrElse
               (payee.ContainsKey("merchant_id") AndAlso Not String.Equals(ReadString(payee, "merchant_id"), tx.MerchantId, StringComparison.Ordinal))
    End Function

    Private Shared Function IsSupportedEvent(ByVal eventType As String) As Boolean
        Return eventType = "CHECKOUT.ORDER.APPROVED" OrElse eventType = "CHECKOUT.PAYMENT-APPROVAL.REVERSED" OrElse
               eventType = "PAYMENT.CAPTURE.COMPLETED" OrElse eventType = "PAYMENT.CAPTURE.PENDING" OrElse eventType = "PAYMENT.CAPTURE.DENIED" OrElse
               eventType = "PAYMENT.CAPTURE.DECLINED" OrElse eventType = "PAYMENT.AUTHORIZATION.CREATED" OrElse eventType = "PAYMENT.AUTHORIZATION.VOIDED"
    End Function

    Private Shared Function ResolveOrderId(ByVal eventType As String,
                                           ByVal resource As IDictionary(Of String, Object),
                                           ByRef captureId As String) As String
        If eventType = "CHECKOUT.ORDER.APPROVED" Then Return SafeExternal(ReadString(resource, "id"))
        If eventType = "CHECKOUT.PAYMENT-APPROVAL.REVERSED" Then Return SafeExternal(ReadString(resource, "order_id"))
        captureId = SafeExternal(ReadString(resource, "id"))
        Dim related As IDictionary(Of String, Object) = ReadDictionary(ReadDictionary(resource, "supplementary_data"), "related_ids")
        Return SafeExternal(ReadString(related, "order_id"))
    End Function

    Private Shared Function MatchesOrderResource(ByVal tx As PayPalCheckoutTransactionInfo,
                                                  ByVal cfg As PayPalCheckoutConfig,
                                                  ByVal doc As PayPalPaymentDocumentInfo,
                                                  ByVal resource As IDictionary(Of String, Object)) As Boolean
        If tx Is Nothing OrElse cfg Is Nothing OrElse doc Is Nothing OrElse Not doc.Exists OrElse
           tx.AziendeId <> cfg.AziendeId OrElse tx.AziendeId <> doc.AziendeId OrElse tx.PagamentiTipoId <> doc.PagamentiTipoId OrElse
           Not String.Equals(SafeExternal(ReadString(resource, "order_id")), tx.PayPalOrderId, StringComparison.Ordinal) Then Return False
        Dim units As IList = ReadList(resource, "purchase_units")
        If units Is Nothing OrElse units.Count <> 1 Then Return False
        Dim unit As IDictionary(Of String, Object) = TryCast(units(0), IDictionary(Of String, Object))
        Return unit IsNot Nothing AndAlso
               String.Equals(ReadString(unit, "reference_id"), PayPalOrdersV2Client.ExpectedReferenceId(doc), StringComparison.Ordinal) AndAlso
               String.Equals(ReadString(unit, "custom_id"), PayPalOrdersV2Client.ExpectedCustomId(doc), StringComparison.Ordinal) AndAlso
               String.Equals(ReadString(unit, "invoice_id"), PayPalOrdersV2Client.ExpectedInvoiceId(doc), StringComparison.Ordinal)
    End Function

    Private Shared Function BuildSnapshot(ByVal resource As IDictionary(Of String, Object), ByVal orderId As String, ByVal captureId As String, ByVal eventType As String) As PayPalOrderSnapshot
        Dim amount As IDictionary(Of String, Object) = ReadDictionary(resource, "amount")
        Dim payee As IDictionary(Of String, Object) = ReadDictionary(resource, "payee")
        Dim value As Decimal = 0D
        Dim validAmount As Boolean = Decimal.TryParse(ReadString(amount, "value"),
            NumberStyles.AllowLeadingSign Or NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, value) AndAlso
            value > 0D AndAlso Decimal.Round(value, 2) = value
        Dim currency As String = ReadString(amount, "currency_code").ToUpperInvariant()
        validAmount = validAmount AndAlso currency.Length = 3
        Dim state As String = If(eventType.EndsWith("COMPLETED", StringComparison.Ordinal), "COMPLETED", If(eventType.EndsWith("PENDING", StringComparison.Ordinal), "PENDING", "DENIED"))
        Return New PayPalOrderSnapshot With {.OrderId = orderId, .CaptureId = captureId, .CaptureStatus = state,
            .CaptureCount = 1, .CaptureAmount = value, .CaptureCurrencyCode = currency, .CaptureAmountValid = validAmount,
            .PayeeEmail = ReadString(payee, "email_address"), .MerchantId = ReadString(payee, "merchant_id")}
    End Function

    ' Documento, azienda, metodo, totale e configurazione coerenti con il tentativo.
    Private Shared Function MatchesIdentity(ByVal tx As PayPalCheckoutTransactionInfo, ByVal cfg As PayPalCheckoutConfig,
                                            ByVal doc As PayPalPaymentDocumentInfo) As Boolean
        Return tx IsNot Nothing AndAlso cfg IsNot Nothing AndAlso doc IsNot Nothing AndAlso doc.Exists AndAlso
            doc.DocumentId = tx.DocumentiId AndAlso doc.AziendeId = tx.AziendeId AndAlso
            doc.PagamentiTipoId = tx.PagamentiTipoId AndAlso
            Math.Round(doc.TotalDocument, 2, MidpointRounding.AwayFromZero) = tx.Importo AndAlso
            cfg.AziendeId = tx.AziendeId AndAlso cfg.PagamentiTipoId = tx.PagamentiTipoId AndAlso
            String.Equals(cfg.PayeeEmail, tx.PayeeEmail, StringComparison.OrdinalIgnoreCase) AndAlso
            String.Equals(cfg.MerchantId, tx.MerchantId, StringComparison.Ordinal)
    End Function

    Private Shared Function ReadDictionary(ByVal data As IDictionary(Of String, Object), ByVal key As String) As IDictionary(Of String, Object)
        If data Is Nothing OrElse Not data.ContainsKey(key) Then Return Nothing
        Return TryCast(data(key), IDictionary(Of String, Object))
    End Function

    Private Shared Function ReadList(ByVal data As IDictionary(Of String, Object), ByVal key As String) As IList
        If data Is Nothing OrElse Not data.ContainsKey(key) Then Return Nothing
        Return TryCast(data(key), IList)
    End Function

    Private Shared Function ReadString(ByVal data As IDictionary(Of String, Object), ByVal key As String) As String
        If data Is Nothing OrElse Not data.ContainsKey(key) OrElse data(key) Is Nothing Then Return String.Empty
        Return Convert.ToString(data(key), CultureInfo.InvariantCulture).Trim()
    End Function

    Private Shared Function SafeExternal(ByVal value As String) As String
        Return PayPalPaymentState.SanitizeExternalId(value)
    End Function

    Private Sub Finish(ByVal statusCode As Integer, ByVal value As String)
        ' Ogni esito diverso da 200 lascia una riga (codice e motivo, nessun corpo ne firma): prima un webhook respinto non lasciava traccia.
        If statusCode <> 200 Then
            Try
                KeepStoreLog.Info("paypal-webhook", "status=" & statusCode.ToString(System.Globalization.CultureInfo.InvariantCulture) & " code=" & PayPalPaymentState.SanitizeOutcome(value), HttpContext.Current)
            Catch
            End Try
        End If
        Response.StatusCode = statusCode
        Response.Write(value)
        Context.ApplicationInstance.CompleteRequest()
    End Sub
End Class
