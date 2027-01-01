Imports MySql.Data.MySqlClient
Imports System.Data
Imports System.Globalization
Imports System.Collections.Generic
Imports System.Net
Imports System.Text
Imports System.IO
Imports BancaSella
Imports System.Security.Authentication
Imports System.Web
Imports System.Security.Cryptography
Imports OrderConfirmationEmail

Partial Class ordine
    Inherits AntiCsrfPage

    Private Const PAYMENT_ONLINE_PAYPAL As Integer = 2

' =========================
' REDIRECT SAFE (avoid ThreadAbortException)
' =========================
Private Sub SafeRedirect(ByVal url As String)
    Try
        Response.Redirect(url, False)
        Context.ApplicationInstance.CompleteRequest()
    Catch
    End Try
End Sub


    Const _Tls12 As SslProtocols = DirectCast(&HC00, SslProtocols)
    Const Tls12 As SecurityProtocolType = DirectCast(_Tls12, SecurityProtocolType)



    ' PAYPAL-VOID-ON-STOCK-1A: tentativo pay-first esatto (chiave) della richiesta e, se la giacenza lo rifiuta dopo il rollback, tentativo da annullare fuori dal lock.
    Private payFirstAttemptKey As String = String.Empty
    Private payFirstSweepCompanyId As Integer = 0
    Private payFirstVoidKey As String = String.Empty
    Private payFirstVoidCompanyId As Integer = 0
    Private payFirstVoidLoginId As Long = 0
    Private payFirstFinishKey As String = String.Empty
    Private payFirstFinishCompanyId As Integer = 0
    Private payFirstFinishLoginId As Long = 0

    Public redirect As String = ""

' === HARDENING: durable checkout token from carrello -> ordine (VB2012 safe) ===
Private Const CHECKOUT_TOKEN_PURPOSE As String = "KeepStore.OrderCheckout.Idempotency.V1"
Private Const CHECKOUT_TOKEN_QS_KEY As String = "t"
Private Const ORDER_CONFIRMATION_TOKEN_QS_KEY As String = "c"
Private Const OrderNotesMaxLength As Integer = 255
Private Shared ReadOnly CHECKOUT_TOKEN_MAX_AGE As TimeSpan = TimeSpan.FromMinutes(30)

Private Function GetQueryString(ByVal key As String, Optional ByVal maxLen As Integer = 200) As String
    Try
        Dim v As String = Convert.ToString(Request.QueryString(key))
        If v Is Nothing Then Return ""
        v = v.Trim()
        If v.Length > maxLen Then v = v.Substring(0, maxLen)
        Return v
    Catch
        Return ""
    End Try
End Function

Private Function OrderNotesAreTooLong(ByVal note As String) As Boolean
    If note Is Nothing Then Return False
    Return note.Length > OrderNotesMaxLength
End Function

Private Function TryValidateCheckoutToken(ByVal identity As OrderStorefrontIdentity,
                                          ByRef requestId As String,
                                          ByRef payloadFingerprint As String,
                                          ByRef draftFingerprint As String,
                                          ByRef isLegacyToken As Boolean) As Boolean
    requestId = String.Empty
    payloadFingerprint = String.Empty
    draftFingerprint = String.Empty
    isLegacyToken = False
    If identity Is Nothing OrElse Not identity.IsComplete Then Return False

    Dim token As String = GetQueryString(CHECKOUT_TOKEN_QS_KEY, 1024)
    If String.IsNullOrEmpty(token) Then Return False

    Dim protectedBytes() As Byte = Nothing
    Dim clearBytes() As Byte = Nothing
    Try
        Dim encoded As String = token.Replace("-"c, "+"c).Replace("_"c, "/"c)
        Select Case encoded.Length Mod 4
            Case 0
            Case 2
                encoded &= "=="
            Case 3
                encoded &= "="
            Case Else
                Return False
        End Select

        protectedBytes = Convert.FromBase64String(encoded)
        clearBytes = System.Web.Security.MachineKey.Unprotect(protectedBytes, CHECKOUT_TOKEN_PURPOSE)
        If clearBytes Is Nothing OrElse clearBytes.Length = 0 Then Return False

        Dim parts() As String = Encoding.UTF8.GetString(clearBytes).Split("|"c)
        If parts.Length <> 8 OrElse Not String.Equals(parts(0), "v4", StringComparison.Ordinal) Then Return False
        Dim requestIndex As Integer = 1
        Dim databaseIndex As Integer = 2
        Dim companyIndex As Integer = 3
        Dim loginIndex As Integer = 4
        Dim ticksIndex As Integer = 5
        If Not OrderDurableIdempotencyService.TryNormalizePayloadFingerprint(parts(6), payloadFingerprint) Then Return False
        If Not OrderDurableIdempotencyService.TryNormalizePayloadFingerprint(parts(7), draftFingerprint) Then Return False

        Dim tokenDatabaseScope As String = String.Empty
        If Not OrderDurableIdempotencyService.TryNormalizePayloadFingerprint(parts(databaseIndex), tokenDatabaseScope) OrElse
           Not String.Equals(tokenDatabaseScope, identity.DatabaseScopeKey, StringComparison.Ordinal) Then Return False

        Dim tokenCompanyId As Integer = 0
        If Not Integer.TryParse(parts(companyIndex), NumberStyles.None, CultureInfo.InvariantCulture, tokenCompanyId) OrElse
           tokenCompanyId <> identity.CompanyId Then Return False

        Dim normalized As String = String.Empty
        If Not OrderDurableIdempotencyService.TryNormalizeRequestId(parts(requestIndex), normalized) Then Return False

        Dim tokenLoginId As Long = 0
        If Not Long.TryParse(parts(loginIndex), NumberStyles.None, CultureInfo.InvariantCulture, tokenLoginId) OrElse tokenLoginId <> identity.LoginId Then Return False

        Dim issuedTicks As Long = 0
        If Not Long.TryParse(parts(ticksIndex), NumberStyles.None, CultureInfo.InvariantCulture, issuedTicks) Then Return False
        Dim issuedUtc As New DateTime(issuedTicks, DateTimeKind.Utc)
        Dim age As TimeSpan = DateTime.UtcNow.Subtract(issuedUtc)
        If age < TimeSpan.FromMinutes(-1) OrElse age > CHECKOUT_TOKEN_MAX_AGE Then Return False

        requestId = normalized
        Return True
    Catch
        Return False
    Finally
        If protectedBytes IsNot Nothing Then Array.Clear(protectedBytes, 0, protectedBytes.Length)
        If clearBytes IsNot Nothing Then Array.Clear(clearBytes, 0, clearBytes.Length)
    End Try
End Function

Private Function TryExtractCheckoutRequestIdForRetirement(ByRef requestId As String) As Boolean
    requestId = String.Empty
    Dim token As String = GetQueryString(CHECKOUT_TOKEN_QS_KEY, 1024)
    If String.IsNullOrEmpty(token) Then Return False

    Dim protectedBytes() As Byte = Nothing
    Dim clearBytes() As Byte = Nothing
    Try
        Dim encoded As String = token.Replace("-"c, "+"c).Replace("_"c, "/"c)
        Select Case encoded.Length Mod 4
            Case 0
            Case 2
                encoded &= "=="
            Case 3
                encoded &= "="
            Case Else
                Return False
        End Select

        protectedBytes = Convert.FromBase64String(encoded)
        clearBytes = System.Web.Security.MachineKey.Unprotect(protectedBytes, CHECKOUT_TOKEN_PURPOSE)
        If clearBytes Is Nothing OrElse clearBytes.Length = 0 Then Return False

        Dim parts() As String = Encoding.UTF8.GetString(clearBytes).Split("|"c)
        If parts.Length <> 8 OrElse Not String.Equals(parts(0), "v4", StringComparison.Ordinal) Then Return False
        Return OrderDurableIdempotencyService.TryNormalizeRequestId(parts(1), requestId)
    Catch
        requestId = String.Empty
        Return False
    Finally
        If protectedBytes IsNot Nothing Then Array.Clear(protectedBytes, 0, protectedBytes.Length)
        If clearBytes IsNot Nothing Then Array.Clear(clearBytes, 0, clearBytes.Length)
    End Try
End Function

Private Function GetExactCaseQueryString(ByVal key As String, Optional ByVal maxLen As Integer = 200) As String
    Try
        If String.IsNullOrEmpty(key) OrElse Request Is Nothing OrElse Request.QueryString Is Nothing Then Return ""
        For index As Integer = 0 To Request.QueryString.Count - 1
            Dim actualKey As String = Request.QueryString.GetKey(index)
            If Not String.Equals(actualKey, key, StringComparison.Ordinal) Then Continue For

            Dim value As String = Convert.ToString(Request.QueryString.Get(index))
            If value Is Nothing Then Return ""
            value = value.Trim()
            If value.Length > maxLen Then value = value.Substring(0, maxLen)
            Return value
        Next
        Return ""
    Catch
        Return ""
    End Try
End Function

Private Sub ReturnToCartAfterPayloadMismatch(ByVal requestId As String)
    CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, requestId)
    ReturnToCartWithReviewMessage(
        "Il carrello è cambiato rispetto alla richiesta precedente. Rivedi articoli e quantità e conferma nuovamente l'ordine.")
End Sub

Private Sub ReturnToCartAfterCompletedReplay(ByVal requestId As String)
    CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, requestId)
    Session("ks_cart_recovery_code") = "order_already_registered"
    Session("ks_cart_recovery_created_utc") = DateTime.UtcNow.ToString("o", CultureInfo.InvariantCulture)
    CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.CartReview)
End Sub

Private Sub ReturnToCartWithReviewMessage(ByVal message As String)
    Session(CartPriceRevalidationHelper.SessionMessageKey) = If(
        String.IsNullOrWhiteSpace(message),
        "Non è stato possibile confermare l'ordine. Rivedi il carrello e riprova.",
        message.Trim())
    Session(CartPriceRevalidationHelper.SessionChangedKey) = 1
    CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.CartReview)
End Sub

Private Sub RedirectToStockFailure(Optional ByVal requestId As String = "")
    CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, requestId)
    CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.StockFailure)
End Sub

' ===== PAYPAL-PAY-FIRST-ORDER-1A (P3a2): l'ordine nasce solo dopo l'autorizzazione PayPal; l'incasso segue il commit, fuori dal lock =====

' True = si prosegue con la creazione dell'ordine (tentativo AUTHORIZED e coerente con la bozza). False = la risposta e gia stata data (redirect o messaggio).
' Instradamento unico per stato (la bozza resta in sessione dopo il commit: «indietro» o un rinfresco rientrano qui e non devono mai aprire un secondo pagamento).
Private Function RoutePayFirst(ByVal identity As OrderStorefrontIdentity,
                               ByVal requestId As String,
                               ByVal payloadFingerprint As String,
                               ByVal draft As CheckoutDraftState,
                               ByRef attemptId As Long) As Boolean
    attemptId = 0
    Dim latest As PayPalAttemptRecord = PayPalPaymentAttempts.LoadLatestForDraft(identity.CompanyId, identity.LoginId, requestId)
    Select Case PayPalPayFirstPolicy.RouteFor(latest)
        Case PayFirstRoute.CreateOrder
            If String.Equals(latest.PayloadFingerprint, payloadFingerprint, StringComparison.Ordinal) AndAlso
               latest.Importo = Math.Round(draft.Total, 2, MidpointRounding.AwayFromZero) AndAlso latest.PagamentiTipoId = draft.PaymentMethodId AndAlso
               latest.UtentiId = identity.UtentiId Then
                attemptId = latest.Id
                payFirstAttemptKey = latest.AttemptKey
                Return True
            End If
            ' Stessa bozza con contenuto cambiato: paypalpay annulla la vecchia autorizzazione e ne apre una nuova.
            StartPayFirst(identity, requestId, payloadFingerprint, draft)
        Case PayFirstRoute.Finish, PayFirstRoute.Confirmation
            RedirectToPayFirstFinish(identity, latest.AttemptKey)
        Case PayFirstRoute.Busy
            ReturnToCartWithReviewMessage(PayPalPayFirstService.MsgBusy)
        Case PayFirstRoute.Manual
            ReturnToCartWithReviewMessage(PayPalPayFirstService.MsgManual)
        Case Else
            StartPayFirst(identity, requestId, payloadFingerprint, draft)
    End Select
    Return False
End Function

' SITE-SALES-MODE-1A: il permesso di ordinare si controlla qui, prima di aprire un pagamento o scrivere un documento nuovo; mai per un pagamento gia
' autorizzato o incassato, che deve sempre arrivare al suo ordine. False = la risposta e gia stata data. Se non si riesce a leggere non si apre nulla.
Private Function AccountMayOrder(ByVal identity As OrderStorefrontIdentity) As Boolean
    Dim message As String = "Il tuo account non è ancora abilitato a ordinare. Il carrello resta salvato: contattaci e ti diciamo quando puoi procedere."
    Try
        Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            connection.Open()
            If OrderStorefrontContext.CanPlaceOrder(connection, identity) Then Return True
        End Using
    Catch ex As Exception
        KeepStoreLog.Error("checkout", "Permesso di ordinare non leggibile: " & ex.GetType().Name, Nothing, HttpContext.Current)
        message = "In questo momento non riusciamo a confermare l'ordine. Non è stato creato nessun ordine e nessun pagamento: riprova fra qualche minuto."
    End Try
    ReturnToCartWithReviewMessage(message)
    Return False
End Function

Private Sub StartPayFirst(ByVal identity As OrderStorefrontIdentity,
                          ByVal requestId As String,
                          ByVal payloadFingerprint As String,
                          ByVal draft As CheckoutDraftState)
    If Not AccountMayOrder(identity) Then Return
    If StopForOpenPayment(identity, requestId) Then Return
    Dim context As New PayPalPayFirstContext With {
        .DraftRequestId = requestId, .PayloadFingerprint = payloadFingerprint, .CheckoutToken = GetQueryString(CHECKOUT_TOKEN_QS_KEY, 1024),
        .DatabaseScopeKey = identity.DatabaseScopeKey, .AziendeId = identity.CompanyId, .LoginId = identity.LoginId, .UtentiId = identity.UtentiId,
        .PagamentiTipoId = draft.PaymentMethodId, .Amount = Math.Round(draft.Total, 2, MidpointRounding.AwayFromZero), .DraftExpiresUtc = draft.ExpiresUtc}
    If Not PayPalPayFirstContext.Issue(New HttpSessionStateWrapper(Session), context) Then
        ReturnToCartWithReviewMessage(PayPalPayFirstService.MsgNotStarted)
        Return
    End If
    Me.SafeRedirect("/paypalpay.aspx?r=" & HttpUtility.UrlEncode(requestId))
End Sub

' BANCASELLA-PAY-FIRST-S2S-1A: negozio della banca scelto come nell'avvio di sempre; senza negozio non si salva nulla.
Private Sub StartCardPayFirst(ByVal identity As OrderStorefrontIdentity, ByVal connectionString As String, ByVal draft As CheckoutDraftState)
    If StopForOpenPayment(identity, draft.RequestId) Then Return
    Dim shopLogin As String = BancaSellaCallback.SelectStartLogin(BancaSellaCallback.LoadStartRows(connectionString, identity.CompanyId), identity.CompanyId, draft.PaymentMethodId)
    Dim attempt As CardPayFirstAttempt = Nothing
    If shopLogin IsNot Nothing Then attempt = BancaSellaPayFirst.StartOrReuse(connectionString, draft, shopLogin)
    If attempt Is Nothing Then
        ReturnToCartWithReviewMessage("Pagamento con carta non disponibile in questo momento. Non e stato creato nessun ordine: riprova piu tardi o scegli un altro metodo.")
        Return
    End If
    ' SITE-ACCESS-HISTORY-1A: qui il cliente c'e; l'ordine lo creera la risposta della banca.
    KeepStoreAccessHistory.Record(HttpContext.Current, KeepStoreAccessHistory.EventCardStart, identity.CompanyId, identity.LoginId, identity.UtentiId)
    Me.SafeRedirect("/bancasella.aspx?pf=" & HttpUtility.UrlEncode(attempt.Key))
End Sub

Private Sub RedirectToPayFirstFinish(ByVal identity As OrderStorefrontIdentity, ByVal attemptKey As String)
    ' SITE-PAYPAL-FINISH-1A: l'incasso parte comunque a fine richiesta, anche se il cliente chiude il browser prima di seguire il rinvio.
    payFirstFinishKey = attemptKey
    payFirstFinishCompanyId = identity.CompanyId
    payFirstFinishLoginId = identity.LoginId
    Dim token As String = PayPalPayFirstToken.Create(attemptKey, identity)
    Me.SafeRedirect(VirtualPathUtility.ToAbsolute("~/ordine.aspx") & "?" & PayPalPayFirstToken.QueryKey & "=" & HttpUtility.UrlEncode(token))
End Sub

' Dopo il commit (replay, riconciliazione, errore negli effetti): con il pay-first si riprende l'incasso, mai la sola conferma dell'ordine.
Private Sub RedirectAfterCommit(ByVal requestId As String, ByVal identity As OrderStorefrontIdentity, ByVal payFirst As Boolean)
    If payFirst Then
        Dim latest As PayPalAttemptRecord = PayPalPaymentAttempts.LoadLatestForDraft(identity.CompanyId, identity.LoginId, requestId)
        If latest IsNot Nothing Then
            RedirectToPayFirstFinish(identity, latest.AttemptKey)
            Return
        End If
    ElseIf TryLaunchPaymentForCompletedOrder(requestId, identity) Then
        Return
    End If
    RedirectToOrderConfirmation(requestId, identity)
End Sub

' SITE-CARD-PAYMENTS-1A: ordine gia registrato ma pagamento non ancora avviato (doppio invio, errore dopo il commit): si va alla banca o a PayPal, non alla sola conferma.
' Fatti riletti per cliente e azienda. Niente banca se l'ordine e pagato, annullato, gia avviato da poco, un preventivo o un coupon.
Private Function TryLaunchPaymentForCompletedOrder(ByVal requestId As String, ByVal identity As OrderStorefrontIdentity) As Boolean
    If PayPalPayFirstPolicy.HasCoupon(Convert.ToString(Session("Coupon_Codice_Controllo"), CultureInfo.InvariantCulture), GetSessionInt("Coupon_idArticolo", 0)) Then Return False
    Dim target As String = String.Empty
    Try
        Dim completed As OrderDurableIdempotencyRecord = Nothing
        Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            connection.Open()
            completed = OrderDurableIdempotencyService.TryReadCompleted(connection, requestId, identity.LoginId, identity.CompanyId)
        End Using
        If completed Is Nothing OrElse completed.Status <> OrderDurableClaimStatus.CompletedReplay OrElse completed.DocumentiId <= 0 Then Return False
        Dim documentId As Integer = Convert.ToInt32(completed.DocumentiId)
        Dim facts As RemotePaymentFacts = KeepStoreRemotePaymentStore.LoadFacts(documentId, identity.UtentiId, identity.CompanyId)
        If facts Is Nothing OrElse (facts.OnlineMethod <> BancaSellaCallback.CardOnlineValue AndAlso facts.OnlineMethod <> PAYMENT_ONLINE_PAYPAL) Then Return False
        ' Nel giorno dell'ordine e ancora il primo pagamento, non un pagamento successivo.
        If facts.DocumentDate.Date = facts.Today.Date Then facts.AllowLater = 1
        If Not InternalOrderRemotePaymentPolicy.CanPayNow(facts, True, True) Then Return False
        If facts.OnlineMethod = PAYMENT_ONLINE_PAYPAL Then
            ' paypalcheckout.aspx riusa il primo tentativo ancora aperto: nessun secondo ordine PayPal. Dopo un annullo, un rifiuto o un altro tentativo si passa dal dettaglio ordine.
            Dim open As PayPalCheckoutTransactionInfo = PayPalCheckoutRepository.LoadTransactionForDocument(documentId)
            If open.LoadStatus = PayPalTransactionLookupStatus.TechnicalError Then Return False
            If open.Exists AndAlso (open.TentativoNo <> 1 OrElse (open.Stato <> "CREATING" AndAlso open.Stato <> "CREATED")) Then Return False
            PayPalWebLaunchContext.Issue(HttpContext.Current, documentId, identity, requestId)
            target = "/paypalcheckout.aspx?id=" & documentId.ToString(CultureInfo.InvariantCulture)
        Else
            target = BuildCardLaunchUrl(documentId, completed.DocumentoMemorizzato, facts.DocumentDate.Year, facts.Total, identity, requestId)
        End If
    Catch ex As Exception
        LogDurableCheckoutFailure(ex, "card-launch-after-commit")
        Return False
    End Try
    Me.SafeRedirect(target)
    Return True
End Function

' Unico indirizzo di avvio della carta: importo = totale del documento, uguale nell'indirizzo e nel contesto di lancio.
Private Function BuildCardLaunchUrl(ByVal documentId As Integer, ByVal documentNumber As Long, ByVal documentYear As Integer, ByVal total As Decimal,
                                    ByVal identity As OrderStorefrontIdentity, ByVal requestId As String) As String
    Dim amount As Decimal = Math.Round(total, 2, MidpointRounding.AwayFromZero)
    PayPalWebLaunchContext.Issue(HttpContext.Current, documentId, identity, requestId, "SELLA", amount)
    Return "/bancasella.aspx?currency=" & BancaSellaCallback.CurrencyEuro &
           "&amount=" & HttpUtility.UrlEncode(amount.ToString("0.00", CultureInfo.InvariantCulture)) &
           "&shopTransactionId=" & HttpUtility.UrlEncode(documentNumber.ToString(CultureInfo.InvariantCulture) & "/" & documentYear.ToString(CultureInfo.InvariantCulture)) &
           "&iddocumento=" & documentId.ToString(CultureInfo.InvariantCulture) &
           "&sitoweb=" & HttpUtility.UrlEncode(If(TryCast(Me.Session("AziendaUrl"), String), ""))
End Function

' LockForDocument ha trovato un tentativo non utilizzabile (o diverso dalla bozza): mai un annullo qui, si riprende dallo stato.
Private Sub RedirectPayFirstAfterLockFailure(ByVal identity As OrderStorefrontIdentity, ByVal attempt As PayPalAttemptRecord)
    If attempt IsNot Nothing Then
        Select Case PayPalPayFirstPolicy.RouteFor(attempt)
            Case PayFirstRoute.Finish, PayFirstRoute.Confirmation
                RedirectToPayFirstFinish(identity, attempt.AttemptKey)
                Return
            Case PayFirstRoute.CreateOrder
                ReturnToCartWithReviewMessage(PayPalPayFirstService.MsgChanged)
                Return
        End Select
    End If
    ReturnToCartWithReviewMessage(PayPalPayFirstService.MsgNotStarted)
End Sub

Private Sub SetPayFirstDocumentStatus(ByVal conn As MySqlConnection, ByVal trns As MySqlTransaction, ByVal documentId As Integer)
    Using cmd As New MySqlCommand("UPDATE documenti SET StatoPagamentoWeb=1, DataStatoPagamentoWeb=CURRENT_TIMESTAMP, UltimoEsitoPagamentoWeb=@esito WHERE id=@id", conn, trns)
        cmd.Parameters.Add("@esito", MySqlDbType.VarChar, 255).Value = "PayPal: autorizzato, incasso in corso"
        cmd.Parameters.Add("@id", MySqlDbType.Int32).Value = documentId
        If cmd.ExecuteNonQuery() <> 1 Then Throw New DataException("Pay-first: stato di pagamento non impostato.")
    End Using
End Sub

' Giacenza rifiutata DOPO l'autorizzazione PayPal (rollback riuscito, nessun documento): si segna soltanto; l'annullo parte a fine richiesta, fuori dal lock.
Private Sub MarkPayFirstVoidAfterStock(ByVal payFirst As Boolean, ByVal rollbackSucceeded As Boolean, ByVal identity As OrderStorefrontIdentity)
    If Not payFirst OrElse Not rollbackSucceeded OrElse String.IsNullOrEmpty(payFirstAttemptKey) OrElse identity Is Nothing Then Return
    payFirstVoidKey = payFirstAttemptKey
    payFirstVoidCompanyId = identity.CompanyId
    payFirstVoidLoginId = identity.LoginId
End Sub

' Testo neutro: non promette il rilascio (l'annullo puo non riuscire), dice solo che non c'e stato addebito.
Private Function PayFirstStockNote(ByVal payFirst As Boolean) As String
    If Not payFirst Then Return String.Empty
    Return " Nessun importo è stato addebitato su PayPal: una eventuale somma riservata viene annullata o scade da sola."
End Function

' Fine richiesta (fuori dal SyncLock, il redirect e gia stato impostato): annulla l'autorizzazione del tentativo ESATTO, solo se ancora AUTHORIZED e senza documento.
' RecordVoidingUnbound e BindDocument sono UPDATE condizionati a Stato='AUTHORIZED': un secondo invio concorrente vince oppure perde in modo sicuro.
Private Sub ReleasePayFirstAfterStockFailure(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Unload
    If String.IsNullOrEmpty(payFirstVoidKey) Then Return
    Dim key As String = payFirstVoidKey
    payFirstVoidKey = String.Empty
    Dim attempt As PayPalAttemptRecord = Nothing
    Try
        attempt = PayPalPaymentAttempts.LoadForOwner(key, payFirstVoidCompanyId, payFirstVoidLoginId)
        If attempt Is Nothing OrElse attempt.DocumentiId > 0 OrElse attempt.Stato <> PayPalPaymentAttemptStates.Authorized Then Return
        Dim cfg As PayPalCheckoutConfig = PayPalCheckoutConfig.LoadForCompanyPayment(attempt.AziendeId, attempt.PagamentiTipoId)
        If cfg Is Nothing OrElse Not PayPalCheckoutSafetyPolicy.CanUseLiveCheckout(HttpContext.Current, cfg) Then Return
        PayPalPayFirstService.VoidAuthorized(attempt, cfg, New PayPalOrdersV2Client(cfg))
    Catch ex As Exception
        Try
            ' Un'eccezione dopo il passaggio a VOIDING non deve lasciare lo stato muto: si segna incerto (il webhook VOIDED o il ricontrollo lo risolvono).
            Dim again As PayPalAttemptRecord = If(attempt Is Nothing, Nothing, PayPalPaymentAttempts.LoadForOwner(key, payFirstVoidCompanyId, payFirstVoidLoginId))
            If again IsNot Nothing AndAlso again.Stato = PayPalPaymentAttemptStates.Voiding Then PayPalPaymentAttempts.RecordUnknown(again.Id, again.AziendeId, "VOID_EXCEPTION")
            PayPalPaymentState.LogCheckoutFailure("paypal-payfirst", 0, "Annullo dopo giacenza non riuscito", ex.GetType().Name)
        Catch
        End Try
    End Try
End Sub

' SITE-PAYPAL-FINISH-1A: fine richiesta, fuori dal SyncLock e con il rinvio gia impostato. Conclude l'incasso dell'ordine appena creato; quando non ce n'e uno,
' riprende un incasso della stessa azienda rimasto a meta. Il protocollo e quello di sempre (stato durevole e locazione): il ritorno del cliente non ripete nulla.
Private Sub CompletePayFirstAfterRequest(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Unload
    Try
        If Not String.IsNullOrEmpty(payFirstFinishKey) Then
            Dim attempt As PayPalAttemptRecord = PayPalPaymentAttempts.LoadForOwner(payFirstFinishKey, payFirstFinishCompanyId, payFirstFinishLoginId)
            payFirstFinishKey = String.Empty
            PayPalPayFirstRecovery.CompleteOnServer(attempt, AddressOf LoadPayFirstConfig, Function(cfg) New PayPalOrdersV2Client(cfg))
        ElseIf payFirstSweepCompanyId > 0 Then
            PayPalPayFirstRecovery.ResumeStalled(payFirstSweepCompanyId, AddressOf LoadPayFirstConfig, Function(cfg) New PayPalOrdersV2Client(cfg))
        End If
    Catch ex As Exception
        PayPalPaymentState.LogCheckoutFailure("paypal-payfirst", 0, "Incasso a fine richiesta non riuscito", ex.GetType().Name)
    End Try
End Sub

' Solo per l'azienda del sito che risponde: la politica confronta l'azienda del tentativo con quella dell'host.
Private Function LoadPayFirstConfig(ByVal attempt As PayPalAttemptRecord) As PayPalCheckoutConfig
    Dim cfg As PayPalCheckoutConfig = PayPalCheckoutConfig.LoadForCompanyPayment(attempt.AziendeId, attempt.PagamentiTipoId)
    If cfg Is Nothing OrElse Not PayPalCheckoutSafetyPolicy.CanUseLiveCheckout(HttpContext.Current, cfg) Then Return Nothing
    Return cfg
End Function

' Un altro pagamento aperto da poco (altra scheda o altro dispositivo): si avvisa una volta e decide il cliente, confermando di nuovo dal carrello.
Private Function StopForOpenPayment(ByVal identity As OrderStorefrontIdentity, ByVal requestId As String) As Boolean
    If Not OpenPaymentNotice.ShouldWarn(New HttpSessionStateWrapper(Session), OpenPaymentNotice.FindOpen(
        ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString, identity.CompanyId, identity.LoginId, requestId)) Then Return False
    ReturnToCartWithReviewMessage(OpenPaymentNotice.Message)
    Return True
End Function

' Ripresa dell'incasso (GET, fuori dal lock). Riprendibile: un rinfresco, «indietro» o un secondo invio ricadono qui e l'incasso non si ripete mai.
Private Sub HandlePayFirstFinishGet(ByVal identity As OrderStorefrontIdentity)
    Dim attemptKey As String = String.Empty
    If Not String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) OrElse
       Not PayPalPayFirstToken.TryValidate(GetExactCaseQueryString(PayPalPayFirstToken.QueryKey, 1024), identity, attemptKey) Then
        ReturnToCartWithReviewMessage(PayPalPayFirstService.MsgNotStarted)
        Return
    End If
    Dim documentId As Integer = 0
    Try
        Dim attempt As PayPalAttemptRecord = PayPalPaymentAttempts.LoadForOwner(attemptKey, identity.CompanyId, identity.LoginId)
        If attempt Is Nothing OrElse attempt.UtentiId <> identity.UtentiId Then
            ReturnToCartWithReviewMessage(PayPalPayFirstService.MsgNotStarted)
            Return
        End If
        documentId = attempt.DocumentiId
        If PayPalPayFirstPolicy.RouteFor(attempt) = PayFirstRoute.Confirmation Then
            ' Concluso senza il cliente: l'e-mail la invia il server; qui si riprova solo se e ancora dovuta.
            PayPalPayFirstOrderEmail.TrySend(attempt.DocumentiId)
            RedirectToOrderConfirmation(attempt.DraftRequestId, identity)
            Return
        End If
        Dim cfg As PayPalCheckoutConfig = PayPalCheckoutConfig.LoadForCompanyPayment(attempt.AziendeId, attempt.PagamentiTipoId)
        If cfg Is Nothing OrElse Not PayPalCheckoutSafetyPolicy.CanUseLiveCheckout(HttpContext.Current, cfg) Then
            PayPalPaymentState.LogCheckoutFailure("paypal-payfirst", documentId, "Configurazione PayPal Checkout non disponibile")
            RedirectToPayFirstDocument(documentId)
            Return
        End If
        Dim outcome As PayFirstFinishResult = PayPalPayFirstFinishService.Run(attempt, cfg, New PayPalOrdersV2Client(cfg))
        ' Il webhook puo aver concluso il tentativo mentre il servizio lavorava: allora la conferma vale anche se l'esito di questa richiesta e un altro.
        If outcome.Outcome = PayFirstFinishOutcome.Completed OrElse
           PayPalPayFirstPolicy.RouteFor(PayPalPaymentAttempts.LoadForOwner(attemptKey, identity.CompanyId, identity.LoginId)) = PayFirstRoute.Confirmation Then
            ' Una sola e-mail: la presa sul tentativo vale anche fra questa richiesta, il webhook e il ricontrollo.
            PayPalPayFirstOrderEmail.TrySend(attempt.DocumentiId)
            RedirectToOrderConfirmation(attempt.DraftRequestId, identity)
        Else
            PayPalPaymentState.LogCheckoutFailure("paypal-payfirst", outcome.DocumentId, "Incasso non completato", outcome.Reason)
            RedirectToPayFirstDocument(outcome.DocumentId)
        End If
    Catch ex As Exception
        LogDurableCheckoutFailure(ex, "pay-first-finish")
        RedirectToPayFirstDocument(documentId)
    End Try
End Sub

Private Sub RedirectToPayFirstDocument(ByVal documentId As Integer)
    If documentId > 0 Then
        Me.SafeRedirect("/documentidettaglio.aspx?id=" & documentId.ToString(CultureInfo.InvariantCulture) & "&payreturn=ko")
    Else
        Me.SafeRedirect("/documenti.aspx")
    End If
End Sub

Private Sub RedirectToOrderConfirmation(ByVal requestId As String, ByVal identity As OrderStorefrontIdentity)
    Dim token As String = OrderConfirmationTokenService.CreateToken(requestId, identity)
    CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.OrderConfirmation, token)
End Sub



    Private ReadOnly Property Semaforo As Object
        Get
            Dim o As Object = Application("Semaforo")
            If o Is Nothing Then
                Application.Lock()
                Try
                    If Application("Semaforo") Is Nothing Then
                        Application("Semaforo") = New Object()
                    End If
                    o = Application("Semaforo")
                Finally
                    Application.UnLock()
                End Try
            End If
            Return o
        End Get
    End Property

    Private Function GetSessionInt(ByVal key As String, Optional ByVal defaultValue As Integer = 0) As Integer
        Try
            Dim o As Object = Session(key)
            If o Is Nothing Then Return defaultValue
            Dim s As String = o.ToString()
            Dim v As Integer
            If Integer.TryParse(s, v) Then Return v
        Catch
        End Try
        Return defaultValue
    End Function

    Private Function GetSessionLong(ByVal key As String, Optional ByVal defaultValue As Long = 0) As Long
        Try
            Dim o As Object = Session(key)
            If o Is Nothing Then Return defaultValue
            Dim s As String = o.ToString()
            Dim v As Long
            If Long.TryParse(s, v) Then Return v
        Catch
        End Try
        Return defaultValue
    End Function

    Private Function GetSessionDouble(ByVal key As String, Optional ByVal defaultValue As Double = 0) As Double
        Try
            Dim o As Object = Session(key)
            If o Is Nothing Then Return defaultValue
            Dim s As String = o.ToString()
            Dim v As Double
            If Double.TryParse(s, NumberStyles.Any, CultureInfo.CurrentCulture, v) Then Return v
            If Double.TryParse(s, NumberStyles.Any, CultureInfo.InvariantCulture, v) Then Return v
        Catch
        End Try
        Return defaultValue
    End Function

    Private Sub AddDecimalParameter(ByVal command As MySqlCommand, ByVal name As String, ByVal value As Decimal)
        Dim parameter As MySqlParameter = command.Parameters.Add(name, MySqlDbType.Decimal)
        parameter.Precision = 15
        parameter.Scale = 8
        parameter.Value = value
    End Sub

    Private Function DbVal(ByVal o As Object) As Object
        If o Is Nothing Then Return DBNull.Value
        Return o
    End Function

    Private Function ResolveCurrentUtentiId(ByVal conn As MySqlConnection, ByVal loginId As Long, ByVal sessionUtentiId As Long) As Long
        If sessionUtentiId > 0 Then Return sessionUtentiId

        Dim candidate As Long = GetSessionLong("UtentIId", 0)
        If candidate <= 0 Then candidate = GetSessionLong("UTENTIID", 0)
        If candidate <= 0 Then candidate = GetSessionLong("UtentiID", 0)
        If candidate > 0 Then Return candidate

        Return ResolveUtentiIdForLogin(conn, loginId)
    End Function

    Private Function ResolveUtentiIdForLogin(ByVal conn As MySqlConnection, ByVal loginId As Long) As Long
        If conn Is Nothing OrElse loginId <= 0 Then Return 0

        Dim candidate As Long = 0
        Using cmd As New MySqlCommand("SELECT utentiid FROM vlogin WHERE id=?LoginId LIMIT 1", conn)
            cmd.CommandType = CommandType.Text
            cmd.Parameters.AddWithValue("?LoginId", loginId)
            Dim raw As Object = cmd.ExecuteScalar()
            If raw IsNot Nothing AndAlso raw IsNot DBNull.Value Then
                Long.TryParse(raw.ToString(), candidate)
            End If
        End Using

        Return candidate
    End Function

    Private Function TryReadSelectedShippingAddressId(ByRef selectedAddressId As Integer) As Boolean
        selectedAddressId = 0

        Dim raw As Object = Session("SCEGLIINDIRIZZO")
        If raw Is Nothing OrElse raw Is DBNull.Value Then Return True

        Dim value As String = Convert.ToString(raw).Trim()
        If value = "" Then Return True

        Dim parsed As Integer = 0
        If Not Integer.TryParse(value, parsed) Then Return False
        If parsed < 0 Then Return False

        selectedAddressId = parsed
        Return True
    End Function

    Private Function ShippingAddressBelongsToUser(ByVal conn As MySqlConnection, ByVal addressId As Integer, ByVal utentiId As Long) As Boolean
        If addressId <= 0 OrElse utentiId <= 0 Then Return False

        Using cmd As New MySqlCommand("SELECT COUNT(*) FROM utentiindirizzi WHERE Id=?Id AND UtenteId=?UtentiId", conn)
            cmd.CommandType = CommandType.Text
            cmd.Parameters.AddWithValue("?Id", addressId)
            cmd.Parameters.AddWithValue("?UtentiId", utentiId)
            Dim raw As Object = cmd.ExecuteScalar()
            Return raw IsNot Nothing AndAlso Convert.ToInt32(raw) > 0
        End Using
    End Function

    Private Function ValidateSelectedShippingAddressForOrder(ByVal conn As MySqlConnection, ByVal loginId As Long, ByVal sessionUtentiId As Long, ByRef selectedAddressId As Integer) As Boolean
        If Not TryReadSelectedShippingAddressId(selectedAddressId) Then Return False
        If selectedAddressId <= 0 Then Return True

        Dim utentiId As Long = ResolveCurrentUtentiId(conn, loginId, sessionUtentiId)
        If utentiId <= 0 Then Return False

        Return ShippingAddressBelongsToUser(conn, selectedAddressId, utentiId)
    End Function

    Private Sub BlockInvalidShippingAddress(ByVal requestId As String)
        DispatchDurableCheckoutFailure(
            requestId,
            CheckoutFailureReason.ShippingAddressInvalid,
            "05-shipping-address")
    End Sub

    Private Function TryReadInventoryFailureAfterRollback(ByVal conn As MySqlConnection,
                                                            ByVal loginId As Long,
                                                            ByRef message As String,
                                                            ByRef lineKeys As String) As Boolean
        message = ""
        lineKeys = ""
        If conn Is Nothing OrElse conn.State <> ConnectionState.Open OrElse loginId <= 0 Then Return False

        Dim refreshTransaction As MySqlTransaction = Nothing
        Try
            refreshTransaction = conn.BeginTransaction(IsolationLevel.ReadCommitted)
            OrderInventoryAvailabilityService.InspectCurrentCart(conn, refreshTransaction, Convert.ToInt32(loginId))
            refreshTransaction.Rollback()
            refreshTransaction.Dispose()
            refreshTransaction = Nothing
            Return False
        Catch ex As OrderInventoryAvailabilityException
            Try
                If refreshTransaction IsNot Nothing Then refreshTransaction.Rollback()
            Catch
            End Try
            If refreshTransaction IsNot Nothing Then refreshTransaction.Dispose()
            message = ex.BuildUserMessage()
            lineKeys = ex.BuildLineKeys()
            Return True
        Catch
            Try
                If refreshTransaction IsNot Nothing Then refreshTransaction.Rollback()
            Catch
            End Try
            If refreshTransaction IsNot Nothing Then refreshTransaction.Dispose()
            Return False
        End Try
    End Function

    Private Sub InitializeWebPaymentStatus(ByVal conn As MySqlConnection,
                                           ByVal trns As MySqlTransaction,
                                           ByVal documentiId As Integer,
                                           ByVal pagamentoOnline As Integer,
                                           ByVal confermaOrdinePrimaPagamento As Integer,
                                           ByVal permettiPagamentoSuccessivo As Integer)
        If documentiId <= 0 Then Return

        Dim statoPagamentoWeb As Integer = 0
        Dim ultimoEsito As String = "Pagamento non online/non richiesto"

        If pagamentoOnline <> 0 Then
            If confermaOrdinePrimaPagamento = 0 Then
                statoPagamentoWeb = 1
                ultimoEsito = "In attesa pagamento online (preventivo o coupon)"
            ElseIf permettiPagamentoSuccessivo = 1 Then
                statoPagamentoWeb = 5
                ultimoEsito = "Pagamento online successivo disponibile"
            Else
                statoPagamentoWeb = 1
                ultimoEsito = "In attesa pagamento online"
            End If
        End If

        Try
            Using cmdStatus As New MySqlCommand("UPDATE documenti SET StatoPagamentoWeb=@stato, DataStatoPagamentoWeb=CURRENT_TIMESTAMP, UltimoEsitoPagamentoWeb=@esito WHERE id=@id", conn, trns)
                cmdStatus.Parameters.Add("@stato", MySqlDbType.Int16).Value = statoPagamentoWeb
                cmdStatus.Parameters.Add("@esito", MySqlDbType.VarChar, 255).Value = ultimoEsito
                cmdStatus.Parameters.Add("@id", MySqlDbType.Int32).Value = documentiId
                Dim rowsAffected As Integer = cmdStatus.ExecuteNonQuery()
                If rowsAffected <> 1 Then
                    KeepStoreLog.Error("ordine.aspx",
                                       "InitializeWebPaymentStatus rowsAffected anomalo: " &
                                       BuildWebPaymentStatusLogContext(documentiId,
                                                                       statoPagamentoWeb,
                                                                       ultimoEsito,
                                                                       rowsAffected,
                                                                       pagamentoOnline,
                                                                       confermaOrdinePrimaPagamento,
                                                                       permettiPagamentoSuccessivo),
                                       Nothing,
                                       HttpContext.Current)
                End If
            End Using
        Catch ex As Exception
            Try
                Dim context As String = BuildWebPaymentStatusLogContext(documentiId,
                                                                        statoPagamentoWeb,
                                                                        ultimoEsito,
                                                                        -1,
                                                                        pagamentoOnline,
                                                                        confermaOrdinePrimaPagamento,
                                                                        permettiPagamentoSuccessivo)
                KeepStoreLog.Error("ordine.aspx",
                                   "InitializeWebPaymentStatus exception: " & context & " | " & ex.ToString(),
                                   ex,
                                   HttpContext.Current)
                System.Diagnostics.Trace.TraceError("ordine.aspx.vb [InitializeWebPaymentStatus] - " & context & " - " & ex.ToString())
            Catch
            End Try
        End Try
    End Sub

    Private Function BuildWebPaymentStatusLogContext(ByVal documentiId As Integer,
                                                     ByVal statoPagamentoWeb As Integer,
                                                     ByVal ultimoEsito As String,
                                                     ByVal rowsAffected As Integer,
                                                     ByVal pagamentoOnline As Integer,
                                                     ByVal confermaOrdinePrimaPagamento As Integer,
                                                     ByVal permettiPagamentoSuccessivo As Integer) As String
        Return "documentId=" & documentiId.ToString(CultureInfo.InvariantCulture) &
               " stato=" & statoPagamentoWeb.ToString(CultureInfo.InvariantCulture) &
               " esito=" & If(ultimoEsito, "") &
               " rowsAffected=" & rowsAffected.ToString(CultureInfo.InvariantCulture) &
               " pagamentoOnline=" & pagamentoOnline.ToString(CultureInfo.InvariantCulture) &
               " confermaPrimaPagamento=" & confermaOrdinePrimaPagamento.ToString(CultureInfo.InvariantCulture) &
               " permettiPagamentoSuccessivo=" & permettiPagamentoSuccessivo.ToString(CultureInfo.InvariantCulture)
    End Function

    Private Sub ShowDurableCheckoutTechnicalFailure()
        Me.Panel1.Visible = False
        Me.Panel2.Visible = True
        ScriptManager.RegisterStartupScript(
            Me,
            Me.GetType(),
            "focusDurableCheckoutFailure",
            "setTimeout(function(){var e=document.getElementById('Panel2');if(e){e.focus();}},0);",
            True)
    End Sub

    Private Sub ShowCompletedOrderReceiptUnavailable()
        Me.Panel1.Visible = False
        Me.Panel2.Controls.Clear()
        Me.Panel2.Controls.Add(New LiteralControl(
            "<div class=""ks-alert ks-alert-warning""><div style=""font-weight:700; margin-bottom:6px;"">" &
            "Ordine già registrato.</div><div>La ricevuta non è temporaneamente disponibile. " &
            "Controlla la sezione I miei ordini oppure contatta l'assistenza.</div></div>"))
        Me.Panel2.Controls.Add(New LiteralControl(
            "<div class=""ks-order-actions""><a class=""tf-btn ks-order-btn-secondary"" href=""" &
            HttpUtility.HtmlAttributeEncode(ResolveUrl("~/documenti.aspx?t=4")) &
            """>I miei ordini</a></div>"))
        Me.Panel2.Visible = True
    End Sub

    Private Sub ShowIndeterminateOrderOutcome()
        Me.Panel1.Visible = False
        Me.Panel2.Controls.Clear()
        Me.Panel2.Controls.Add(New LiteralControl(
            "<div class=""ks-alert ks-alert-warning""><div style=""font-weight:700; margin-bottom:6px;"">" &
            "Esito dell'ordine in verifica.</div><div>Non ripetere l'invio. Aggiorna questa pagina: " &
            "se l'ordine è stato registrato verrà mostrata la ricevuta; in caso contrario controlla " &
            "la sezione I miei ordini o contatta l'assistenza.</div></div>"))
        Me.Panel2.Controls.Add(New LiteralControl(
            "<div class=""ks-order-actions""><a class=""tf-btn ks-order-btn-secondary"" href=""" &
            HttpUtility.HtmlAttributeEncode(ResolveUrl("~/documenti.aspx?t=4")) &
            """>I miei ordini</a></div>"))
        Me.Panel2.Visible = True
    End Sub

    Private Sub DispatchDurableCheckoutFailure(ByVal requestId As String,
                                               ByVal reason As CheckoutFailureReason,
                                               ByVal phase As String,
                                               Optional ByVal failure As Exception = Nothing)
        If Not CheckoutFailureRecoveryService.RetireAndDispatch(
            HttpContext.Current, requestId, reason, phase, failure) Then
            ' Fail closed if an HTTP destination was already selected or the
            ' session is unavailable. Never continue into document creation.
            ShowDurableCheckoutTechnicalFailure()
        End If
    End Sub

    Private Sub LogDurableCheckoutFailure(ByVal failure As Exception, ByVal phase As String)
        Try
            Dim effective As Exception = failure
            While effective IsNot Nothing AndAlso effective.InnerException IsNot Nothing
                effective = effective.InnerException
            End While
            Dim errorType As String = If(effective Is Nothing, "Exception", effective.GetType().Name)
            Dim safePhase As String = If(String.IsNullOrWhiteSpace(phase), "unknown", phase.Trim())
            KeepStoreLog.Error(
                "ordine.aspx",
                "Checkout confirmation failed. phase=" & safePhase & "; errorType=" & errorType & ".",
                Nothing,
                HttpContext.Current)
        Catch
        End Try
    End Sub

    Private Function RenderCompletedOrder(ByVal conn As MySqlConnection,
                                          ByVal record As OrderDurableIdempotencyRecord,
                                          ByVal identity As OrderStorefrontIdentity) As Boolean
        If conn Is Nothing OrElse record Is Nothing OrElse
           identity Is Nothing OrElse Not identity.IsComplete OrElse
           record.Status <> OrderDurableClaimStatus.CompletedReplay OrElse
           record.AziendaId <> identity.CompanyId OrElse
           record.DocumentiId <= 0 OrElse record.DocumentoMemorizzato <= 0 Then Return False

        Dim documentId As Integer = 0
        Dim documentNumber As Long = 0
        Dim documentType As Integer = 0
        Dim documentDate As String = String.Empty
        Dim ownerUtentiId As Long = ResolveUtentiIdForLogin(conn, record.LoginId)
        If ownerUtentiId <= 0 Then Return False
        Using command As New MySqlCommand(
            "SELECT id, TipoDocumentiId, NDocumento, DataDocumento FROM documenti " &
            "WHERE id=?id AND UtentiId=?utentiId AND AziendeId=?aziendaId LIMIT 1", conn)
            command.Parameters.Add("?id", MySqlDbType.Int64).Value = record.DocumentiId
            command.Parameters.Add("?utentiId", MySqlDbType.Int64).Value = ownerUtentiId
            command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = identity.CompanyId
            Using reader As MySqlDataReader = command.ExecuteReader()
                If Not reader.Read() Then Return False
                documentId = Convert.ToInt32(reader("id"), CultureInfo.InvariantCulture)
                documentType = Convert.ToInt32(reader("TipoDocumentiId"), CultureInfo.InvariantCulture)
                documentNumber = Convert.ToInt64(reader("NDocumento"), CultureInfo.InvariantCulture)
                documentDate = KeepStoreDates.IsoText(reader("DataDocumento"))
            End Using
        End Using

        If documentId <= 0 OrElse documentType <> record.TipoDocumentiId OrElse
           documentNumber <> record.DocumentoMemorizzato Then Return False

        Dim documentLabel As String = "Documento"
        If documentType = 4 Then
            documentLabel = "Ordine"
        ElseIf documentType = 2 Then
            documentLabel = "Preventivo"
        End If

        Me.Label1.Text = documentNumber.ToString(CultureInfo.InvariantCulture)
        Me.Label2.Text = documentLabel
        Me.Label3.Text = FormatDocumentDate(documentDate)
        If lblOrderReceiptStatus IsNot Nothing Then lblOrderReceiptStatus.Text = "Ordine ricevuto"
        If HyperLink1 IsNot Nothing Then
            HyperLink1.NavigateUrl = ResolveUrl("~/documenti.aspx")
            HyperLink1.Text = "I miei ordini"
        End If
        If litOrderReceipt IsNot Nothing Then
            litOrderReceipt.Text = BuildOrderReceiptHtml(conn, documentId, documentLabel, documentNumber, documentDate, String.Empty, identity)
        End If
        ' META-PIXEL-1D: i dati del sondaggio di Google si caricano e si depositano soltanto; consenso, CSP e consumo del marcatore sono del master.
        If documentType = KeepStoreGoogleCustomerReviews.OrderDocumentType Then
            KeepStoreGoogleCustomerReviews.TryDeposit(conn, HttpContext.Current, documentId, ownerUtentiId, identity.CompanyId)
        End If
        ' META-PIXEL-1C: dati dell'evento Purchase dal database (ordine offline o online pagato); il master decide se emetterlo e consuma il marcatore.
        If documentType = KeepStoreMetaPixel.OrderDocumentType Then
            KeepStoreMetaPixelPurchase.TryDeposit(conn, HttpContext.Current, documentId, ownerUtentiId, identity.CompanyId)
        End If
        Me.Panel2.Visible = False
        Me.Panel1.Visible = True
        Return True
    End Function

    Private Function FindInventoryAvailabilityException(ByVal failure As Exception) As OrderInventoryAvailabilityException
        Dim current As Exception = failure
        Dim depth As Integer = 0
        While current IsNot Nothing AndAlso depth < 16
            Dim availabilityFailure As OrderInventoryAvailabilityException = TryCast(current, OrderInventoryAvailabilityException)
            If availabilityFailure IsNot Nothing Then Return availabilityFailure
            current = current.InnerException
            depth += 1
        End While
        Return Nothing
    End Function

    Private Function IsCanonicalInventoryFailure(ByVal failure As Exception) As Boolean
        Dim current As Exception = failure
        Dim depth As Integer = 0
        While current IsNot Nothing AndAlso depth < 16
            Dim mysqlFailure As MySqlException = TryCast(current, MySqlException)
            If mysqlFailure IsNot Nothing AndAlso
               mysqlFailure.Number = 1644 AndAlso
               mysqlFailure.Message IsNot Nothing AndAlso
               mysqlFailure.Message.IndexOf(OrderInventoryAvailabilityService.CanonicalProcedureSignalPrefix, StringComparison.OrdinalIgnoreCase) >= 0 Then
                Return True
            End If
            current = current.InnerException
            depth += 1
        End While
        Return False
    End Function

    Private Sub StoreInventoryFailure(ByVal message As String, ByVal lineKeys As String)
        Session(OrderInventoryAvailabilityService.SessionMessageKey) = message
        Session(OrderInventoryAvailabilityService.SessionLineKeysKey) = lineKeys
    End Sub

    Private Function RouteCurrentInventoryFailureToCart(ByVal conn As MySqlConnection,
                                                        ByVal loginId As Long,
                                                        ByVal requestId As String) As Boolean
        Dim refreshedMessage As String = ""
        Dim refreshedLineKeys As String = ""
        If Not TryReadInventoryFailureAfterRollback(conn, loginId, refreshedMessage, refreshedLineKeys) Then Return False

        StoreInventoryFailure(refreshedMessage, refreshedLineKeys)
        RedirectToStockFailure(requestId)
        Return True
    End Function

    Private Function TryReconcileCompletedOrder(ByVal connectionString As String,
                                                 ByVal requestId As String,
                                                 ByVal identity As OrderStorefrontIdentity,
                                                 ByVal payloadFingerprint As String) As Boolean
        Dim normalizedFingerprint As String = String.Empty
        If Not OrderDurableIdempotencyService.TryNormalizePayloadFingerprint(payloadFingerprint, normalizedFingerprint) Then Return False
        Try
            Using reconcileConnection As New MySqlConnection(connectionString)
                reconcileConnection.Open()
                If Not OrderStorefrontContext.VerifyAccount(reconcileConnection, Nothing, identity) Then Return False
                Dim record As OrderDurableIdempotencyRecord =
                    OrderDurableIdempotencyService.TryReadCompleted(
                        reconcileConnection, requestId, identity.LoginId, identity.CompanyId)
                Return record IsNot Nothing AndAlso
                    record.Status = OrderDurableClaimStatus.CompletedReplay AndAlso
                    String.Equals(record.PayloadFingerprint, normalizedFingerprint, StringComparison.Ordinal) AndAlso
                    record.DocumentiId > 0 AndAlso record.DocumentoMemorizzato > 0
            End Using
        Catch
            Return False
        End Try
    End Function

    Private Sub HandleOrderConfirmationGet(ByVal identity As OrderStorefrontIdentity)
        If Not String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) Then
            ReturnToCartWithReviewMessage("La richiesta di conferma non è valida. Rivedi il carrello e riprova.")
            Return
        End If

        Dim requestId As String = String.Empty
        If Not OrderConfirmationTokenService.TryValidate(
            GetExactCaseQueryString(ORDER_CONFIRMATION_TOKEN_QS_KEY, 1024),
            identity,
            requestId) Then
            ReturnToCartWithReviewMessage("La conferma dell'ordine non è più valida. Rivedi il carrello e riprova.")
            Return
        End If

        Try
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                If Not OrderStorefrontContext.VerifyAccount(conn, Nothing, identity) Then
                    ReturnToCartWithReviewMessage("Non è stato possibile verificare l'ordine completato. Rivedi il carrello e riprova.")
                    Return
                End If
                Dim record As OrderDurableIdempotencyRecord =
                    OrderDurableIdempotencyService.TryReadCompleted(
                        conn, requestId, identity.LoginId, identity.CompanyId)
                If record Is Nothing OrElse
                   record.Status <> OrderDurableClaimStatus.CompletedReplay OrElse
                   Not RenderCompletedOrder(conn, record, identity) Then
                    ReturnToCartWithReviewMessage("La conferma richiesta non è disponibile per questo account. Rivedi il carrello e riprova.")
                    Return
                End If
            End Using

            Response.Cache.SetCacheability(HttpCacheability.Private)
            Response.Cache.SetNoStore()
        Catch ex As Exception
            LogDurableCheckoutFailure(ex, "confirmation-receipt")
            ShowCompletedOrderReceiptUnavailable()
        End Try
    End Sub

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load

        If Me.Session("LoginId") Is Nothing Then
            Dim expiredRequestId As String = String.Empty
            If TryExtractCheckoutRequestIdForRetirement(expiredRequestId) Then
                CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, expiredRequestId)
            End If
            ' Mantengo la tua variabile originale (Page) e aggiungo anche Pagina_visitata (pattern standard)
            Me.Session("Page") = Me.Request.Url.ToString()
            Me.Session("Pagina_visitata") = Me.Request.Url.ToString()
            CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.LoginRequired)
            Exit Sub
        End If

' Durable idempotency token issued by carrello and protected with MachineKey.
Dim authenticatedLoginId As Long = GetSessionLong("LoginId", 0)
Dim orderIdentity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
If orderIdentity Is Nothing OrElse Not orderIdentity.IsComplete OrElse
   orderIdentity.LoginId <> authenticatedLoginId Then
    Dim invalidIdentityRequestId As String = String.Empty
    If TryExtractCheckoutRequestIdForRetirement(invalidIdentityRequestId) Then
        CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, invalidIdentityRequestId)
    End If
    CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.LoginRequired)
    Exit Sub
End If
' PAYPAL-PAY-FIRST-ORDER-1A (P3a2): ripresa dell'incasso dopo il commit dell'ordine (token proprio, GET, fuori dal lock applicativo).
If Not String.IsNullOrEmpty(GetExactCaseQueryString(PayPalPayFirstToken.QueryKey, 1024)) Then
    HandlePayFirstFinishGet(orderIdentity)
    Exit Sub
End If
If Not String.IsNullOrEmpty(GetExactCaseQueryString(ORDER_CONFIRMATION_TOKEN_QS_KEY, 1024)) Then
    HandleOrderConfirmationGet(orderIdentity)
    Exit Sub
End If

Dim checkoutRequestId As String = String.Empty
Dim checkoutPayloadFingerprint As String = String.Empty
Dim checkoutDraftFingerprint As String = String.Empty
Dim isLegacyCheckoutToken As Boolean = False
If Not TryValidateCheckoutToken(orderIdentity, checkoutRequestId, checkoutPayloadFingerprint, checkoutDraftFingerprint, isLegacyCheckoutToken) Then
    Dim invalidTokenRequestId As String = String.Empty
    If TryExtractCheckoutRequestIdForRetirement(invalidTokenRequestId) Then
        CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, invalidTokenRequestId)
    End If
    ReturnToCartWithReviewMessage("La sessione di conferma non è più valida. Rivedi il carrello e invia nuovamente l'ordine.")
    Exit Sub
End If
CheckoutFailureRecoveryService.TracePhase(
    HttpContext.Current, checkoutRequestId, "06-token-fingerprint", "validated")
CheckoutFailureRecoveryService.TracePhase(
    HttpContext.Current, checkoutRequestId, "07-request-id", "validated")
CheckoutFailureRecoveryService.TracePhase(
    HttpContext.Current, checkoutRequestId, "08-storefront-context", "resolved")


        ' PAYPAL-PAY-FIRST-ORDER-1A (P3a2): politica bloccante PayPal (ConfermaOrdinePrimaPagamento = 0). Il gate sta PRIMA del lock applicativo: nessuna chiamata
        ' HTTP dentro il lock. Con flag 1, preventivo, coupon o un altro metodo di pagamento questo blocco non fa nulla e il percorso resta quello di sempre.
        ' Nessun parametro della richiesta (pp=1 o simili) decide: conta solo lo stato durevole del tentativo.
        Dim payFirst As Boolean = False
        Dim payFirstAttemptId As Long = 0
        Dim payFirstDraft As CheckoutDraftState = Nothing
        If CheckoutDraftService.TryRead(HttpContext.Current, orderIdentity, checkoutRequestId, checkoutDraftFingerprint, payFirstDraft) AndAlso
           PayPalPayFirstPolicy.Applies(payFirstDraft.PaymentOnline, payFirstDraft.ConfirmBeforePayment, payFirstDraft.TipoDocumentiId,
               PayPalPayFirstPolicy.HasCoupon(Convert.ToString(Session("Coupon_Codice_Controllo")), GetSessionInt("Coupon_idArticolo", 0))) Then
            payFirst = True
            ' Richiesta ritirata (es. giacenza rifiutata e autorizzazione annullata): un replay non deve aprire un nuovo pagamento per una richiesta che non puo piu creare l'ordine.
            If CheckoutFailureRecoveryService.IsRetiredRequest(HttpContext.Current, checkoutRequestId) Then
                DispatchDurableCheckoutFailure(checkoutRequestId, CheckoutFailureReason.Collision, "11-retired-request")
                Exit Sub
            End If
            If Not RoutePayFirst(orderIdentity, checkoutRequestId, checkoutPayloadFingerprint, payFirstDraft, payFirstAttemptId) Then Exit Sub
        End If

        ' BANCASELLA-PAY-FIRST-S2S-1A: pagamenti con carta riusciti e rimasti senza ordine (errore temporaneo) si completano qui, prima di leggere il carrello.
        payFirstSweepCompanyId = orderIdentity.CompanyId
        BancaSellaPayFirstEmail.SweepAndDispatch(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString, orderIdentity.CompanyId)

        SyncLock Semaforo

            Dim LoginId As Long = authenticatedLoginId
            Dim UtentiId As Long = GetSessionLong("UtentiId", 0)
            Dim checkoutDraft As CheckoutDraftState = Nothing
            Dim TipoDoc As Integer = 0
            Dim Documento As String = String.Empty
            Dim Pagamento As Integer = 0
            Dim Vettore As Integer = 0
            Dim SpeseSped As Decimal = 0D
            Dim SpeseAss As Decimal = 0D
            Dim SpesePag As Decimal = 0D
            Dim PagamentoOnLine As Integer = 0
            Dim ConfermaOrdinePrimaPagamento As Integer = 1
            Dim PermettiPagamentoSuccessivo As Integer = 1
            Dim InviaEmailOrdinePrimaPagamento As Integer = 1

            Dim documento_memorizzato As Long = 0
            Dim id As Integer = 0
            Dim DataDoc As String = ""
            Dim documentYear As Integer = 0
            Dim documentTotal As Decimal = 0D
            Dim Note As String = String.Empty

            Dim NumDoc As Long = 0
            Dim numDoc_tracking As String = "1"
            Dim isLegacyCouponFlow As Boolean = String.Equals(Documento, "Coupon", StringComparison.OrdinalIgnoreCase)

            Dim checkoutConnectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            Dim conn As New MySqlConnection(checkoutConnectionString)

            Dim trns As MySqlTransaction = Nothing
            Dim payloadFingerprint As String = String.Empty
            Dim claimCreated As Boolean = False
            Dim commitAttempted As Boolean = False
            Dim commitCompleted As Boolean = False

            Try
                conn.Open()
                If Not OrderStorefrontContext.VerifyAccount(conn, Nothing, orderIdentity) Then
                    CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, checkoutRequestId)
                    CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.LoginRequired)
                    Exit Sub
                End If
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "09-account-verification", "passed")

                ' A completed durable request is resolved before reading order
                ' session data, which may already have been cleared by success.
                Dim completedBeforeWork As OrderDurableIdempotencyRecord =
                    OrderDurableIdempotencyService.TryReadCompleted(
                        conn, checkoutRequestId, LoginId, orderIdentity.CompanyId)
                If completedBeforeWork IsNot Nothing Then
                    If completedBeforeWork.Status = OrderDurableClaimStatus.CompletedReplay AndAlso
                       completedBeforeWork.DocumentiId > 0 AndAlso
                       completedBeforeWork.DocumentoMemorizzato > 0 Then
                        ' I token legacy non contengono il fingerprint del carrello:
                        ' non possono quindi provare che un POST tardivo rappresenti
                        ' lo stesso checkout completato. Il replay positivo resta
                        ' disponibile tramite il token di conferma owner-scoped.
                        If Not isLegacyCheckoutToken AndAlso
                           String.Equals(completedBeforeWork.PayloadFingerprint, checkoutPayloadFingerprint, StringComparison.Ordinal) Then
                            CheckoutFailureRecoveryService.TracePhase(
                                HttpContext.Current, checkoutRequestId, "11-state-reconciliation", "completed")
                            RedirectAfterCommit(checkoutRequestId, orderIdentity, payFirst)
                        Else
                            ReturnToCartAfterCompletedReplay(checkoutRequestId)
                        End If
                        Exit Sub
                    End If
                    If completedBeforeWork.Status = OrderDurableClaimStatus.RetryRequired Then
                        If Not isLegacyCheckoutToken AndAlso
                           String.Equals(completedBeforeWork.PayloadFingerprint, checkoutPayloadFingerprint, StringComparison.Ordinal) Then
                            DispatchDurableCheckoutFailure(
                                checkoutRequestId, CheckoutFailureReason.RetryRequired, "11-state-reconciliation")
                        Else
                            ReturnToCartAfterPayloadMismatch(checkoutRequestId)
                        End If
                        Exit Sub
                    End If
                    DispatchDurableCheckoutFailure(
                        checkoutRequestId, CheckoutFailureReason.Collision, "11-state-reconciliation")
                    Exit Sub
                End If

                If CheckoutFailureRecoveryService.IsRetiredRequest(HttpContext.Current, checkoutRequestId) Then
                    DispatchDurableCheckoutFailure(
                        checkoutRequestId, CheckoutFailureReason.Collision, "11-retired-request")
                    Exit Sub
                End If
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "11-state-reconciliation", "new")

                Dim draftFailure As CheckoutFailureReason = CheckoutFailureReason.CartInvalid
                If Not CheckoutDraftService.TryRead(
                    HttpContext.Current, orderIdentity, checkoutRequestId,
                    checkoutDraftFingerprint, checkoutDraft) Then
                    DispatchDurableCheckoutFailure(
                        checkoutRequestId, CheckoutFailureReason.CartChanged, "ValidateDraft")
                    Exit Sub
                End If
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "ValidateDraft", "passed", Nothing,
                    "not-claimed", "none", "ValidateDraft")
                If Not CheckoutDraftService.ValidateAuthoritativeSelections(
                    conn, Nothing, orderIdentity, checkoutDraft, draftFailure) Then
                    If draftFailure = CheckoutFailureReason.ShippingAddressInvalid Then
                        BlockInvalidShippingAddress(checkoutRequestId)
                    Else
                        DispatchDurableCheckoutFailure(checkoutRequestId, draftFailure, "ValidateDraft")
                    End If
                    Exit Sub
                End If

                ' PAYMENT-PAY-FIRST-BY-FLAG-1A: il flag del metodo decide. Qui arrivano solo le creazioni nuove (i replay completati sono gia riconciliati sopra) e non
                ' c'e nessuna chiamata HTTP. Lettura autorevole per id e azienda: errore = rifiuto; valori diversi dalla bozza = nuova conferma; flag 0 su un metodo
                ' per cui il sito non sa pagare prima = nessun documento. Con un tentativo PayPal gia autorizzato (payFirst) la bozza e gia eseguita nella forma piu stretta.
                ' BANCASELLA-EMAIL-AFTER-PAYMENT-1A: carta con InviaEmailOrdinePrimaPagamento = 0 = nessuna conferma adesso, la invia la notifica della banca.
                Dim deferCardEmail As Boolean = False
                ' BANCASELLA-PAY-FIRST-S2S-1A: carta con ConfermaOrdinePrimaPagamento = 0 = stessi controlli di sempre, poi banca al posto del documento.
                Dim cardPayFirst As Boolean = False
                If Not payFirst Then
                    Dim paymentPolicy As PaymentPolicySnapshot = Nothing
                    Dim paymentPolicyRead As Boolean = KeepStoreOrderBeforePaymentPolicy.TryRead(conn, Nothing, orderIdentity.CompanyId, checkoutDraft.PaymentMethodId, paymentPolicy)
                    Dim paymentPolicyOutcome As PaymentPolicyGateOutcome = KeepStoreOrderBeforePaymentPolicy.Evaluate(
                        paymentPolicyRead, paymentPolicy, checkoutDraft.PaymentOnline, checkoutDraft.ConfirmBeforePayment, checkoutDraft.TipoDocumentiId,
                        PayPalPayFirstPolicy.HasCoupon(Convert.ToString(Session("Coupon_Codice_Controllo"), CultureInfo.InvariantCulture), GetSessionInt("Coupon_idArticolo", 0)))
                    cardPayFirst = (paymentPolicyOutcome = PaymentPolicyGateOutcome.PayFirstCard)
                    If paymentPolicyOutcome <> PaymentPolicyGateOutcome.Allowed AndAlso Not cardPayFirst Then
                        Dim paymentPolicyReason As CheckoutFailureReason = CheckoutFailureReason.TechnicalTransient
                        If paymentPolicyOutcome = PaymentPolicyGateOutcome.NotAllowed Then paymentPolicyReason = CheckoutFailureReason.PaymentMethodNotAllowed
                        If paymentPolicyOutcome = PaymentPolicyGateOutcome.Changed Then paymentPolicyReason = CheckoutFailureReason.CartChanged
                        DispatchDurableCheckoutFailure(checkoutRequestId, paymentPolicyReason, "ValidatePaymentPolicy")
                        Exit Sub
                    End If
                    deferCardEmail = KeepStoreCardOrderEmailPolicy.DefersConfirmation(
                        paymentPolicy.OnLine, paymentPolicy.SendEmailBeforePayment, checkoutDraft.TipoDocumentiId,
                        PayPalPayFirstPolicy.HasCoupon(Convert.ToString(Session("Coupon_Codice_Controllo"), CultureInfo.InvariantCulture), GetSessionInt("Coupon_idArticolo", 0)))
                End If

                ' Un incasso riuscito il cui ordine non e ancora registrato: mai un secondo pagamento.
                If cardPayFirst AndAlso BancaSellaPayFirst.HasPendingPayment(checkoutConnectionString, orderIdentity.CompanyId, LoginId) Then
                    ReturnToCartWithReviewMessage("Abbiamo gia ricevuto il tuo pagamento e stiamo registrando l'ordine. Non pagare di nuovo: ti contattiamo noi.")
                    Exit Sub
                End If

                If Not payFirst AndAlso Not AccountMayOrder(orderIdentity) Then Exit Sub

                Dim currentCommercialProfile As String = CheckoutDraftService.ComputeCommercialProfileFingerprint(
                    StorefrontPriceDisplayContextProvider.GetCurrent(HttpContext.Current), orderIdentity)
                If String.IsNullOrEmpty(currentCommercialProfile) OrElse
                   Not String.Equals(currentCommercialProfile, checkoutDraft.CommercialProfileFingerprint, StringComparison.Ordinal) Then
                    DispatchDurableCheckoutFailure(
                        checkoutRequestId, CheckoutFailureReason.CartChanged, "ValidateCommercialProfile")
                    Exit Sub
                End If

                TipoDoc = checkoutDraft.TipoDocumentiId
                Documento = If(TipoDoc = 2, "Preventivo", "Ordine")
                Pagamento = checkoutDraft.PaymentMethodId
                Vettore = checkoutDraft.DeliveryMethodId
                SpeseSped = checkoutDraft.ShippingCost
                SpeseAss = checkoutDraft.InsuranceCost
                SpesePag = checkoutDraft.PaymentCost
                PagamentoOnLine = checkoutDraft.PaymentOnline
                ConfermaOrdinePrimaPagamento = checkoutDraft.ConfirmBeforePayment
                PermettiPagamentoSuccessivo = checkoutDraft.AllowLaterPayment
                InviaEmailOrdinePrimaPagamento = checkoutDraft.SendEmailBeforePayment
                Note = checkoutDraft.Notes
                UtentiId = checkoutDraft.UtentiId
                Session("SCEGLIINDIRIZZO") = If(checkoutDraft.ShippingAddressId > 0,
                    CType(checkoutDraft.ShippingAddressId, Object), Nothing)
                Session("Ordine_DescrizioneBuonoSconto") = checkoutDraft.CouponDescription
                Session("Ordine_TotaleBuonoScontoImponibile") = checkoutDraft.CouponTaxableTotal
                Session("Ordine_CodiceBuonoSconto") = checkoutDraft.CouponCode
                Session("Ordine_BuonoScontoIdIva") = checkoutDraft.CouponVatId
                Session("Ordine_BuonoScontoValoreIva") = checkoutDraft.CouponVatValue
                Session("Coupon_Arrotondamento") = checkoutDraft.CouponRounding
                Session("AbilitatoIvaReverseCharge") = checkoutDraft.ReverseChargeVat
                Session("Iva_Vettori") = checkoutDraft.CarrierVat

                If TipoDoc <= 0 Then
                    ' A missing checkout-session field must not mask an owner-scoped
                    ' stock failure with the generic document-history redirect.
                    If RouteCurrentInventoryFailureToCart(conn, LoginId, checkoutRequestId) Then Exit Sub
                    CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, checkoutRequestId)
                    ReturnToCartWithReviewMessage("I dati necessari per confermare l'ordine sono incompleti. Rivedi spedizione e pagamento e riprova.")
                    Exit Sub
                End If

                If OrderNotesAreTooLong(Note) Then
                    Dim notesRetryPersisted As Boolean = OrderDurableIdempotencyService.RecordRetryRequired(
                        conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                        TipoDoc, checkoutPayloadFingerprint)
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "11-retry-state",
                        If(notesRetryPersisted, "persisted", "session-tombstone"))
                    DispatchDurableCheckoutFailure(
                        checkoutRequestId,
                        CheckoutFailureReason.OrderNotesInvalid,
                        "04-order-notes")
                    Exit Sub
                End If

                If Vettore = 0 Then
                    Dim shippingRetryPersisted As Boolean = OrderDurableIdempotencyService.RecordRetryRequired(
                        conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                        TipoDoc, checkoutPayloadFingerprint)
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "11-retry-state",
                        If(shippingRetryPersisted, "persisted", "session-tombstone"))
                    DispatchDurableCheckoutFailure(
                        checkoutRequestId, CheckoutFailureReason.ShippingMethodMissing, "05-shipping-method")
                    Exit Sub
                End If
                If Pagamento <= 0 Then
                    Dim paymentRetryPersisted As Boolean = OrderDurableIdempotencyService.RecordRetryRequired(
                        conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                        TipoDoc, checkoutPayloadFingerprint)
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "11-retry-state",
                        If(paymentRetryPersisted, "persisted", "session-tombstone"))
                    DispatchDurableCheckoutFailure(
                        checkoutRequestId, CheckoutFailureReason.PaymentMethodMissing, "05-payment-method")
                    Exit Sub
                End If

                ' --- Tracking numero documento (solo lettura, robusto) ---
                Using cmdMax As New MySqlCommand("SELECT COALESCE(MAX(ndocumento),0) + 1 AS nmax FROM documenti WHERE YEAR(datadocumento)=YEAR(CURRENT_TIMESTAMP) AND tipodocumentiid = ?TipoDoc", conn)
                    cmdMax.Parameters.AddWithValue("?TipoDoc", TipoDoc)
                    Try
                        Dim o As Object = cmdMax.ExecuteScalar()
                        If o IsNot Nothing Then numDoc_tracking = o.ToString()
                    Catch
                    End Try
                End Using

                Dim selectedShippingAddressId As Integer = checkoutDraft.ShippingAddressId
                Dim selectedAddress As CheckoutAddressSnapshot = Nothing
                If Not CheckoutAddressService.TryResolve(
                    conn, Nothing, orderIdentity, selectedShippingAddressId, selectedAddress) Then
                    Dim addressRetryPersisted As Boolean = OrderDurableIdempotencyService.RecordRetryRequired(
                        conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                        TipoDoc, checkoutPayloadFingerprint)
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "11-retry-state",
                        If(addressRetryPersisted, "persisted", "session-tombstone"))
                    BlockInvalidShippingAddress(checkoutRequestId)
                    Exit Sub
                End If
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "ValidateAddress", "passed", Nothing,
                    "not-claimed", "none", "ValidateAddress")

                Dim optionsFingerprint As String = checkoutDraft.OptionsFingerprint

                ' Lock, rivalidazione commerciale e creazione documento condividono
                ' la stessa connessione e la stessa transazione.
                trns = conn.BeginTransaction(IsolationLevel.Serializable)
                Dim payAttempt As PayPalAttemptRecord = Nothing
                If payFirst Then
                    ' LockForDocument e il PRIMO comando della transazione: un doppio invio aspetta qui, prima di tenere i documenti. Uno stato diverso da AUTHORIZED
                    ' (un concorrente ha gia creato l'ordine, o l'autorizzazione non e piu valida) NON annulla nulla: rollback e si riprende dallo stato.
                    payAttempt = PayPalPaymentAttempts.LockForDocument(conn, trns, payFirstAttemptId, orderIdentity.CompanyId, LoginId)
                    If payAttempt Is Nothing OrElse payAttempt.Stato <> PayPalPaymentAttemptStates.Authorized OrElse
                       Not String.Equals(payAttempt.PayloadFingerprint, checkoutPayloadFingerprint, StringComparison.Ordinal) OrElse
                       payAttempt.Importo <> Math.Round(checkoutDraft.Total, 2, MidpointRounding.AwayFromZero) OrElse payAttempt.PagamentiTipoId <> Pagamento Then
                        trns.Rollback()
                        trns.Dispose()
                        trns = Nothing
                        RedirectPayFirstAfterLockFailure(orderIdentity, payAttempt)
                        Exit Sub
                    End If
                End If
                Dim cartFingerprint As String = OrderDurableIdempotencyService.ComputeCartFingerprint(
                    conn, trns, LoginId, True)
                payloadFingerprint = OrderStorefrontContext.BuildCheckoutFingerprint(
                    orderIdentity, TipoDoc, optionsFingerprint, cartFingerprint)
                If isLegacyCheckoutToken OrElse
                   Not String.Equals(cartFingerprint, checkoutDraft.CartFingerprint, StringComparison.Ordinal) OrElse
                   Not String.Equals(payloadFingerprint, checkoutPayloadFingerprint, StringComparison.Ordinal) Then
                    trns.Rollback()
                    trns.Dispose()
                    trns = Nothing
                    Dim mismatchRetryPersisted As Boolean = False
                    If Not isLegacyCheckoutToken Then
                        mismatchRetryPersisted = OrderDurableIdempotencyService.RecordRetryRequired(
                            conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                            TipoDoc, checkoutPayloadFingerprint)
                    End If
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "11-retry-state",
                        If(mismatchRetryPersisted, "persisted", "session-tombstone"))
                    ReturnToCartAfterPayloadMismatch(checkoutRequestId)
                    Exit Sub
                End If
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "10-idempotency-claim", "entered")
                Dim durableClaim As OrderDurableIdempotencyRecord =
                    OrderDurableIdempotencyService.TryClaim(
                        conn, trns, checkoutRequestId, LoginId, orderIdentity.CompanyId, TipoDoc, payloadFingerprint)
                If durableClaim Is Nothing OrElse durableClaim.Status = OrderDurableClaimStatus.Rejected Then
                    trns.Rollback()
                    trns.Dispose()
                    trns = Nothing
                    DispatchDurableCheckoutFailure(
                        checkoutRequestId, CheckoutFailureReason.Collision, "10-idempotency-claim")
                    Exit Sub
                End If
                If durableClaim.Status = OrderDurableClaimStatus.CompletedReplay Then
                    trns.Rollback()
                    trns.Dispose()
                    trns = Nothing
                    If durableClaim.DocumentiId > 0 AndAlso durableClaim.DocumentoMemorizzato > 0 Then
                        RedirectAfterCommit(checkoutRequestId, orderIdentity, payFirst)
                    Else
                        DispatchDurableCheckoutFailure(
                            checkoutRequestId, CheckoutFailureReason.Collision, "10-idempotency-claim")
                    End If
                    Exit Sub
                End If
                If durableClaim.Status = OrderDurableClaimStatus.RetryRequired Then
                    trns.Rollback()
                    trns.Dispose()
                    trns = Nothing
                    DispatchDurableCheckoutFailure(
                        checkoutRequestId, CheckoutFailureReason.RetryRequired, "10-idempotency-claim")
                    Exit Sub
                End If
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "10-idempotency-claim", "created")
                claimCreated = True

                If Not isLegacyCouponFlow Then
                    Dim priceContext As StorefrontPriceDisplayContext = StorefrontPriceDisplayContextProvider.GetCurrent(HttpContext.Current)
                    Dim priceRevalidation As CartPriceRevalidationResult = Nothing
                    If priceContext IsNot Nothing AndAlso priceContext.PriceListId > 0 AndAlso
                       priceContext.CompanyId = orderIdentity.CompanyId AndAlso priceContext.IsAuthenticated AndAlso
                       priceContext.PriceListId = orderIdentity.PriceListId Then
                        priceRevalidation = CartPriceRevalidationHelper.RevalidateCurrentCart(
                            HttpContext.Current, conn, trns, Convert.ToInt32(LoginId), String.Empty, priceContext.PriceListId, True, True, Nothing)
                    End If
                    If priceRevalidation Is Nothing OrElse priceRevalidation.HasBlockingError Then
                        If priceRevalidation Is Nothing Then
                            priceRevalidation = New CartPriceRevalidationResult() With {
                                .HasBlockingError = True,
                                .HasTechnicalError = True,
                                .ErrorMessage = CartPriceRevalidationHelper.GenericTechnicalErrorMessage
                            }
                        End If
                        trns.Rollback()
                        trns.Dispose()
                        trns = Nothing
                        Dim priceRetryPersisted As Boolean = OrderDurableIdempotencyService.RecordRetryRequired(
                            conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                            TipoDoc, payloadFingerprint)
                        CheckoutFailureRecoveryService.TracePhase(
                            HttpContext.Current, checkoutRequestId, "11-retry-state",
                            If(priceRetryPersisted, "persisted", "session-tombstone"))
                        CartPriceRevalidationHelper.StoreResultInSession(HttpContext.Current, priceRevalidation)
                        CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, checkoutRequestId)
                        CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.PriceChanged)
                        Exit Sub
                    End If
                    If priceRevalidation.HasChanges Then
                        OrderDurableIdempotencyService.MarkRetryRequired(
                            conn, trns, checkoutRequestId, LoginId, orderIdentity.CompanyId, TipoDoc, payloadFingerprint)
                        trns.Commit()
                        trns.Dispose()
                        trns = Nothing
                        CartPriceRevalidationHelper.StoreResultInSession(HttpContext.Current, priceRevalidation)
                        CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, checkoutRequestId)
                        CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.PriceChanged)
                        Exit Sub
                    End If
                End If
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "12-commercial-revalidation", "passed")

                Using cmdCart As New MySqlCommand("SELECT ArticoliId FROM carrello WHERE LoginId=?LoginId ORDER BY ID FOR UPDATE", conn, trns)
                    cmdCart.Parameters.Add("?LoginId", MySqlDbType.Int64).Value = LoginId
                    Using drCart As MySqlDataReader = cmdCart.ExecuteReader()
                        If Not drCart.HasRows Then
                            trns.Rollback()
                            trns.Dispose()
                            trns = Nothing
                            Dim emptyCartRetryPersisted As Boolean = OrderDurableIdempotencyService.RecordRetryRequired(
                                conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                                TipoDoc, payloadFingerprint)
                            CheckoutFailureRecoveryService.TracePhase(
                                HttpContext.Current, checkoutRequestId, "11-retry-state",
                                If(emptyCartRetryPersisted, "persisted", "session-tombstone"))
                            CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, checkoutRequestId)
                            ReturnToCartWithReviewMessage("Il carrello è vuoto. Aggiungi almeno un articolo prima di inviare l'ordine.")
                            Exit Sub
                        End If

                        While drCart.Read()
                        End While
                    End Using
                End Using

                ' Lock and inspect warehouse-1 availability before the canonical
                ' procedure. The procedure remains the only reservation owner.
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "13-inventory", "entered")
                OrderInventoryAvailabilityService.InspectCurrentCart(conn, trns, Convert.ToInt32(LoginId))
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "13-inventory", "passed")

                ' BANCASELLA-PAY-FIRST-S2S-1A: controlli superati, ma il documento nasce solo dopo il pagamento. Si annulla tutto (anche la presa della
                ' richiesta, che la creazione ripetera) e si salva il tentativo con la bozza.
                If cardPayFirst Then
                    trns.Rollback()
                    trns.Dispose()
                    trns = Nothing
                    claimCreated = False
                    StartCardPayFirst(orderIdentity, checkoutConnectionString, checkoutDraft)
                    Exit Sub
                End If

                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "14-canonical-procedure", "entered")
                Using cmd As New MySqlCommand("Carrello_Documento", conn, trns)
                    cmd.CommandType = CommandType.StoredProcedure

                    cmd.Parameters.AddWithValue("?pLoginId", LoginId)
                    cmd.Parameters.AddWithValue("?pTipoDoc", TipoDoc)
                    cmd.Parameters.AddWithValue("?pTipoPagamento", Pagamento)
                    cmd.Parameters.AddWithValue("?pVettore", Vettore)

                    ' Parametri BuonoSconto
                    cmd.Parameters.AddWithValue("?pBuonoScontoDescrizione", DbVal(Session("Ordine_DescrizioneBuonoSconto")))
                    cmd.Parameters.AddWithValue("?pBuonoScontoTotale", DbVal(Session("Ordine_TotaleBuonoScontoImponibile")))
                    cmd.Parameters.AddWithValue("?pBuonoScontoCodice", DbVal(Session("Ordine_CodiceBuonoSconto")))
                    cmd.Parameters.AddWithValue("?pBuonoScontoIdIVA", DbVal(Session("Ordine_BuonoScontoIdIva")))
                    cmd.Parameters.AddWithValue("?pBuonoScontoValoreIVA", DbVal(Session("Ordine_BuonoScontoValoreIva")))

                    cmd.Parameters.AddWithValue("?pUtentiInirizzoId", selectedShippingAddressId)

                    ' Se è coupon azzero i costi
                    Dim isCoupon As Boolean = (Not (Session("Coupon_idArticolo") Is Nothing) AndAlso GetSessionInt("Coupon_idArticolo", 0) > 0)

                    AddDecimalParameter(cmd, "?pCostoAssicurazione", If(isCoupon, 0D, SpeseAss))
                    AddDecimalParameter(cmd, "?pCostoSpedizione", If(isCoupon, 0D, SpeseSped))
                    cmd.Parameters.AddWithValue("?pArrotondamento", If(Session("Coupon_Arrotondamento") Is Nothing, 0, DbVal(Session("Coupon_Arrotondamento"))))
                    AddDecimalParameter(cmd, "?pCostoPagamento", If(isCoupon, 0D, SpesePag))
                    cmd.Parameters.AddWithValue("?pNoteSpedizione", Note)
                    cmd.Parameters.AddWithValue("?pUtenteAbilitatoRC", DbVal(Session("AbilitatoIvaReverseCharge")))
                    cmd.Parameters.AddWithValue("?pIvaVettore", DbVal(Session("Iva_Vettori")))
                    cmd.Parameters.AddWithValue("?pStatiId", recupera_stato_default_Documento(TipoDoc, conn, trns))

                    Dim pOut As New MySqlParameter("?DocumentoMemorizzato", MySqlDbType.Int64)
                    pOut.Direction = ParameterDirection.Output
                    pOut.Value = documento_memorizzato
                    cmd.Parameters.Add(pOut)

                    cmd.ExecuteNonQuery()

                    NumDoc = 0
                    If pOut.Value IsNot Nothing AndAlso pOut.Value IsNot DBNull.Value Then
                        Long.TryParse(pOut.Value.ToString(), NumDoc)
                    End If
                End Using
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "14-canonical-procedure", "completed")

                ' Resolve the exact document created by the canonical procedure.
                Using cmdDoc As New MySqlCommand("SELECT id, DataDocumento FROM documenti WHERE UtentiId=?UtentiId AND AziendeId=?AziendaId AND TipoDocumentiID=?TipoDoc AND NDocumento=?NumDoc AND YEAR(DataDocumento)=YEAR(CURRENT_TIMESTAMP) ORDER BY ID DESC LIMIT 2", conn, trns)
                    cmdDoc.Parameters.AddWithValue("?UtentiId", UtentiId)
                    cmdDoc.Parameters.AddWithValue("?AziendaId", orderIdentity.CompanyId)
                    cmdDoc.Parameters.AddWithValue("?TipoDoc", TipoDoc)
                    cmdDoc.Parameters.Add("?NumDoc", MySqlDbType.Int64).Value = NumDoc
                    Using dr As MySqlDataReader = cmdDoc.ExecuteReader()
                        Dim matchedDocuments As Integer = 0
                        If dr.Read() Then
                            matchedDocuments += 1
                            id = Convert.ToInt32(dr("id"))
                            DataDoc = KeepStoreDates.IsoText(dr("DataDocumento"))
                            documentYear = Convert.ToDateTime(dr("DataDocumento"), CultureInfo.InvariantCulture).Year
                        End If
                        If dr.Read() Then matchedDocuments += 1
                        If matchedDocuments <> 1 OrElse id <= 0 Then
                            Throw New DataException("Canonical checkout document could not be resolved uniquely.")
                        End If
                    End Using
                End Using
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "15-document-resolution", "completed")

                ' Provenienza autorevole nello stesso commit del documento e del claim idempotente.
                Using cmdOrigin As New MySqlCommand("UPDATE documenti SET OrigineOrdine='WEB' WHERE id=?id AND AziendeId=?azienda AND UtentiId=?utente AND TipoDocumentiId=?tipo AND COALESCE(OrigineOrdine,'')=''", conn, trns)
                    cmdOrigin.Parameters.Add("?id", MySqlDbType.Int32).Value = id
                    cmdOrigin.Parameters.Add("?azienda", MySqlDbType.Int32).Value = orderIdentity.CompanyId
                    cmdOrigin.Parameters.Add("?utente", MySqlDbType.Int64).Value = orderIdentity.UtentiId
                    cmdOrigin.Parameters.Add("?tipo", MySqlDbType.Int32).Value = TipoDoc
                    If cmdOrigin.ExecuteNonQuery() <> 1 Then Throw New DataException("Origine ordine WEB non persistita")
                End Using

                If payFirst Then
                    ' Il documento nasce gia legato al tentativo: BindDocument rilegge documento e totale da se (al centesimo, half-up) e INSERT della riga PayPal nella
                    ' stessa transazione. Qualunque falso o eccezione = rollback, carrello intatto, nessun addebito (l'autorizzazione resta e si riusa al nuovo invio).
                    SetPayFirstDocumentStatus(conn, trns, id)
                    If Not PayPalPaymentAttempts.BindDocument(conn, trns, payAttempt.Id, orderIdentity.CompanyId, LoginId, id) Then
                        Throw New DataException("Pay-first: il tentativo non si lega al documento (totale o proprietario diversi).")
                    End If
                    PayPalCheckoutRepository.InsertAuthorizedTransaction(conn, trns, id, payAttempt)
                Else
                    InitializeWebPaymentStatus(conn, trns, id, PagamentoOnLine, ConfermaOrdinePrimaPagamento, PermettiPagamentoSuccessivo)
                    If PagamentoOnLine = PAYMENT_ONLINE_PAYPAL Then
                        PayPalPaymentState.MarkPending(id, "PayPal: in attesa di avvio pagamento", conn, trns)
                    End If
                End If

                ' SITE-CARD-PAYMENTS-1A: la carta incassa il totale del documento, che deve essere quello confermato dal cliente: altrimenti nessun ordine.
                Dim cardAfterOrder As Boolean = Not payFirst AndAlso PagamentoOnLine = BancaSellaCallback.CardOnlineValue
                If cardAfterOrder Then documentTotal = ReadDocumentTotal(conn, trns, id)
                If cardAfterOrder AndAlso
                   Not PayPalPayFirstPolicy.HasCoupon(Convert.ToString(Session("Coupon_Codice_Controllo"), CultureInfo.InvariantCulture), GetSessionInt("Coupon_idArticolo", 0)) AndAlso
                   documentTotal <> Math.Round(checkoutDraft.Total, 2, MidpointRounding.AwayFromZero) Then
                    trns.Rollback()
                    trns.Dispose()
                    trns = Nothing
                    Dim totalRetryPersisted As Boolean = OrderDurableIdempotencyService.RecordRetryRequired(
                        conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                        TipoDoc, payloadFingerprint)
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "11-retry-state",
                        If(totalRetryPersisted, "persisted", "session-tombstone"))
                    CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, checkoutRequestId)
                    ReturnToCartWithReviewMessage("Il totale dell'ordine è cambiato. Non è stato creato nessun ordine e non hai pagato nulla: controlla il carrello e conferma di nuovo.")
                    Exit Sub
                End If

                ' Spunte del piede e porto sempre franco (2): nella stessa transazione dell'ordine, come nel pagamento anticipato.
                set_check_documento_pie(conn, trns, id)
                set_porto_spedizione(conn, trns, id, 2)

                OrderDurableIdempotencyService.Complete(
                    conn, trns, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                    TipoDoc, payloadFingerprint, NumDoc, id)
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "16-idempotency-complete", "completed")

                Me.Label1.Text = NumDoc.ToString()
                Me.Label2.Text = Documento
                Me.Label3.Text = FormatDocumentDate(DataDoc)

                commitAttempted = True
                trns.Commit()
                commitCompleted = True
                ' GCR-OPTIN-1A: un ordine appena creato puo mostrare l'attivazione di Recensioni dei clienti su Google (ricevuta o ritorno dal gateway). Mai per un preventivo.
                If TipoDoc = KeepStoreGoogleCustomerReviews.OrderDocumentType Then
                    KeepStoreGoogleCustomerReviews.MarkPending(Me.Session, orderIdentity.CompanyId, orderIdentity.UtentiId, id)
                End If
                ' META-PIXEL-1C: marcatore dell'evento Purchase (solo con l'interruttore acceso); lo consuma il master dopo aver emesso lo snippet.
                If TipoDoc = KeepStoreMetaPixel.OrderDocumentType Then
                    KeepStoreMetaPixelPurchase.MarkPending(Me.Session, orderIdentity.CompanyId, orderIdentity.UtentiId, id)
                End If
                trns.Dispose()
                trns = Nothing
                CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "17-commit", "completed")
                ' SITE-ACCESS-HISTORY-1A: ordine gia confermato; un errore qui non lo tocca.
                KeepStoreAccessHistory.RecordOn(conn, HttpContext.Current,
                    If(TipoDoc = KeepStoreGoogleCustomerReviews.OrderDocumentType, KeepStoreAccessHistory.EventOrder, KeepStoreAccessHistory.EventQuote),
                    orderIdentity.CompanyId, CInt(LoginId), orderIdentity.UtentiId, id)

                If Not payFirst AndAlso lblOrderReceiptStatus IsNot Nothing Then
                    lblOrderReceiptStatus.Text = "Ordine ricevuto"
                End If
                If Not payFirst AndAlso HyperLink1 IsNot Nothing Then
                    HyperLink1.NavigateUrl = ResolveUrl("~/documenti.aspx")
                    HyperLink1.Text = "I miei ordini"
                End If
                If Not payFirst AndAlso litOrderReceipt IsNot Nothing Then
                    litOrderReceipt.Text = BuildOrderReceiptHtml(conn, id, Documento, NumDoc, DataDoc, If(TryCast(Session("Coupon_Codice_Controllo"), String), ""), orderIdentity)
                End If

                ' Email (ordine normale vs coupon)
                Dim orderEmailSent As Boolean = False
                If payFirst Then
                    ' L'e-mail dell'ordine parte SOLO dopo l'incasso COMPLETED (ramo pf), mai prima.
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "19-order-email", "deferred-until-paid")
                ElseIf deferCardEmail Then
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "19-order-email", "deferred-until-paid")
                ElseIf (If(TryCast(Session("Coupon_Codice_Controllo"), String), "")) = "" Then
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "19-order-email", "entered")
                    orderEmailSent = SendEmail(NumDoc, Documento, id, "", orderIdentity)
                Else
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "19-order-email", "entered")
                    orderEmailSent = SendEmail(NumDoc, Documento, id, If(TryCast(Session("NoteDocumento"), String), ""), orderIdentity)
                End If
                If Not payFirst AndAlso Not deferCardEmail Then CheckoutFailureRecoveryService.TracePhase(
                    HttpContext.Current, checkoutRequestId, "19-order-email", If(orderEmailSent, "completed", "failed"))

                ' Reset session ordine
                Me.Session("Ordine_TipoDoc") = Nothing
                Me.Session("Ordine_Documento") = Nothing
                Me.Session("Ordine_Pagamento") = Nothing
                Me.Session("Ordine_Vettore") = Nothing
                Me.Session("Ordine_SpeseSped") = Nothing
                Me.Session("Ordine_SpeseAss") = Nothing
                Me.Session("Ordine_SpesePag") = Nothing
                Me.Session("Ordine_Pagamento_OnLine") = Nothing
                Me.Session("Ordine_ConfermaOrdinePrimaPagamento") = Nothing
                Me.Session("Ordine_PermettiPagamentoSuccessivo") = Nothing
                Me.Session("Ordine_InviaEmailOrdinePrimaPagamento") = Nothing

                ' Coupon flow
                If (If(TryCast(Session("Coupon_Codice_Controllo"), String), "")) <> "" Then
                    Dim codice_controllo As String = If(TryCast(Session("Coupon_Codice_Controllo"), String), "")
                    Dim idCoupon As Integer = GetSessionInt("Coupon_idCoupon", 0)
                    Dim NumeroOpzioneCoupon As Integer = GetSessionInt("Coupon_NumeroOpzione", 0)
                    Dim idTransazione As String = If(TryCast(Session("Coupon_IdTransazione"), String), "")

                    ' Azzero session coupon
                    Session("Coupon_Codice_Controllo") = ""
                    Session("Coupon_idTransazione") = ""
                    Session("Coupon_idCoupon") = 0
                    Session("Coupon_NumeroOpzione") = 0

                    Using conn_coupon As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                        conn_coupon.Open()

                        Using cmd_coupon As New MySqlCommand("UPDATE documenti SET Pagato=1, Coupon_idCoupon=?idCoupon, Coupon_NumeroOpzione=?NumeroOpzioneCoupon, Coupon_CodControllo=?codice_controllo, idTransazione=?idTransazione WHERE id=?id", conn_coupon)
                            cmd_coupon.Parameters.AddWithValue("?idCoupon", idCoupon)
                            cmd_coupon.Parameters.AddWithValue("?NumeroOpzioneCoupon", NumeroOpzioneCoupon)
                            cmd_coupon.Parameters.AddWithValue("?codice_controllo", codice_controllo)
                            cmd_coupon.Parameters.AddWithValue("?idTransazione", idTransazione)
                            cmd_coupon.Parameters.AddWithValue("?id", id)
                            cmd_coupon.ExecuteNonQuery()
                        End Using

                        Using cmd_coupon2 As New MySqlCommand("UPDATE coupon_inserzione SET NumeroAcquisti=NumeroAcquisti+?qnt WHERE idCoupon=?idCoupon", conn_coupon)
                            cmd_coupon2.Parameters.AddWithValue("?idCoupon", idCoupon)
                            cmd_coupon2.Parameters.AddWithValue("?qnt", GetSessionInt("Coupon_Qnt_Coupon", 0))
                            cmd_coupon2.ExecuteNonQuery()
                        End Using
                    End Using

                    Session("Coupon_Qnt_Coupon") = 0
                    redirect = "coupon_esito_acquisto.aspx?id=" & idCoupon & "&cod=" & HttpUtility.UrlEncode(codice_controllo)

                Else
                    ' Ordine normale: banca sella, PayPal o dettaglio documento
                    If payFirst Then
                        RedirectToPayFirstFinish(orderIdentity, payAttempt.AttemptKey)
                        Exit Sub
                    ElseIf PagamentoOnLine = PAYMENT_ONLINE_PAYPAL Then
                        PayPalWebLaunchContext.Issue(HttpContext.Current, id, orderIdentity, checkoutRequestId)
                        Me.SafeRedirect("/paypalcheckout.aspx?id=" & id.ToString(CultureInfo.InvariantCulture))
                        Exit Sub
                    ElseIf documentTotal > 0D AndAlso (If(TryCast(Me.Session("Ordine_BancaSellaGestPay_ShopId"), String), "")) <> "" Then
                        ServicePointManager.SecurityProtocol = Tls12

                        Me.Session("Ordine_Totale_Documento") = 0

                        ' Log diagnostico minimale (no PII): init chiamata GestPay/Banca Sella.
                        ' Salva su DB (bancasella_log) solo dati tecnici utili (idDocumento, shopTransactionId, amount, currency).
                        Try
                            Using cmdLog As New MySql.Data.MySqlClient.MySqlCommand("INSERT INTO bancasella_log (IP, Log, XML) VALUES (?ip, ?log, ?xml)", conn)
                                Dim ipClient As String = Request.UserHostAddress
                                If ipClient Is Nothing Then ipClient = ""
                                If ipClient.Length > 20 Then ipClient = ipClient.Substring(0, 20)

                                Dim logMsg As String = "INIT GestPay: idDocumento=" & id.ToString() &
                                                       "; shopTransactionId=" & NumDoc.ToString(CultureInfo.InvariantCulture) & "/" & documentYear.ToString(CultureInfo.InvariantCulture) &
                                                       "; amount=" & documentTotal.ToString("0.00", CultureInfo.InvariantCulture) &
                                                       "; currency=" & BancaSellaCallback.CurrencyEuro
                                If logMsg.Length > 1000 Then logMsg = logMsg.Substring(0, 1000)

                                cmdLog.Parameters.AddWithValue("?ip", ipClient)
                                cmdLog.Parameters.AddWithValue("?log", logMsg)
                                cmdLog.Parameters.AddWithValue("?xml", "")
                                cmdLog.ExecuteNonQuery()
                            End Using
                        Catch
                            ' non bloccare il checkout per problemi di logging
                        End Try

                        redirect = BuildCardLaunchUrl(id, NumDoc, documentYear, documentTotal, orderIdentity, checkoutRequestId)
                    Else
                        redirect = ""
                    End If
                End If

                If String.IsNullOrEmpty(redirect) Then
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "18-confirmation-redirect", "entered")
                    RedirectToOrderConfirmation(checkoutRequestId, orderIdentity)
                    Exit Sub
                End If

            Catch ex As Exception
                Dim rollbackSucceeded As Boolean = False
                Try
                    If trns IsNot Nothing Then
                        trns.Rollback()
                        rollbackSucceeded = True
                    End If
                Catch rollbackError As Exception
                    Try
                        KeepStoreLog.Error("ordine.aspx", "Rollback conferma ordine non riuscito. Error type: " & rollbackError.GetType().Name & ".", Nothing, HttpContext.Current)
                    Catch logError As Exception
                        System.Diagnostics.Trace.TraceError("ordine.aspx rollback logging failed. Error type: " & logError.GetType().Name & ".")
                    End Try
                End Try
                Try
                    If trns IsNot Nothing Then trns.Dispose()
                Catch
                End Try
                trns = Nothing

                If commitCompleted Then
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "19-post-commit-effects", "failed-order-confirmed", ex)
                    LogDurableCheckoutFailure(ex, "post-commit-effects")
                    RedirectAfterCommit(checkoutRequestId, orderIdentity, payFirst)
                    Return
                End If

                If TryReconcileCompletedOrder(checkoutConnectionString, checkoutRequestId, orderIdentity, payloadFingerprint) Then
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "17-commit", "reconciled-completed")
                    RedirectAfterCommit(checkoutRequestId, orderIdentity, payFirst)
                    Return
                End If

                Dim availabilityError As OrderInventoryAvailabilityException = FindInventoryAvailabilityException(ex)
                If availabilityError IsNot Nothing Then
                    Dim availabilityRetryPersisted As Boolean = False
                    If claimCreated AndAlso rollbackSucceeded Then
                        availabilityRetryPersisted = OrderDurableIdempotencyService.RecordRetryRequired(
                            conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                            TipoDoc, payloadFingerprint)
                    End If
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "11-retry-state",
                        If(availabilityRetryPersisted, "persisted", "session-tombstone"))
                    MarkPayFirstVoidAfterStock(payFirst, rollbackSucceeded, orderIdentity)
                    StoreInventoryFailure(availabilityError.BuildUserMessage() & PayFirstStockNote(payFirst), availabilityError.BuildLineKeys())
                    RedirectToStockFailure(checkoutRequestId)
                    Exit Sub
                End If

                If IsCanonicalInventoryFailure(ex) Then
                    Dim canonicalRetryPersisted As Boolean = False
                    If claimCreated AndAlso rollbackSucceeded Then
                        canonicalRetryPersisted = OrderDurableIdempotencyService.RecordRetryRequired(
                            conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                            TipoDoc, payloadFingerprint)
                    End If
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "11-retry-state",
                        If(canonicalRetryPersisted, "persisted", "session-tombstone"))
                    Dim refreshedMessage As String = ""
                    Dim refreshedLineKeys As String = ""
                    If Not TryReadInventoryFailureAfterRollback(conn, LoginId, refreshedMessage, refreshedLineKeys) Then
                        refreshedMessage = OrderInventoryAvailabilityService.TechnicalErrorMessage
                    End If
                    MarkPayFirstVoidAfterStock(payFirst, rollbackSucceeded, orderIdentity)
                    StoreInventoryFailure(refreshedMessage & PayFirstStockNote(payFirst), refreshedLineKeys)
                    RedirectToStockFailure(checkoutRequestId)
                    Exit Sub
                End If

                If commitAttempted AndAlso Not commitCompleted AndAlso Not rollbackSucceeded Then
                    ' The commit result is unknown. Preserve the same RequestId:
                    ' a later GET can only reconcile it, never create a fresh order.
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "17-commit", "indeterminate", ex)
                    CheckoutFailureRecoveryService.RetireRequest(HttpContext.Current, checkoutRequestId)
                    ShowIndeterminateOrderOutcome()
                    LogDurableCheckoutFailure(ex, "commit-indeterminate")
                    Exit Sub
                End If

                Dim retryStatePersisted As Boolean = False
                If claimCreated AndAlso rollbackSucceeded Then
                    retryStatePersisted = OrderDurableIdempotencyService.RecordRetryRequired(
                        conn, checkoutRequestId, LoginId, orderIdentity.CompanyId,
                        TipoDoc, payloadFingerprint)
                    CheckoutFailureRecoveryService.TracePhase(
                        HttpContext.Current, checkoutRequestId, "11-retry-state",
                        If(retryStatePersisted, "persisted", "session-tombstone"))
                End If

                LogDurableCheckoutFailure(ex, "transaction")
                DispatchDurableCheckoutFailure(
                    checkoutRequestId,
                    If(retryStatePersisted, CheckoutFailureReason.RetryRequired, CheckoutFailureReason.TechnicalTransient),
                    "transaction",
                    ex)
                Exit Sub

            Finally
                If trns IsNot Nothing Then trns.Dispose()
                If conn.State = ConnectionState.Open Then conn.Close()
                conn.Dispose()
            End Try

        End SyncLock

    End Sub

    Protected Sub Page_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreRender
        Me.Title = Me.Title & " - Ordine"
    End Sub

    Public Function SendEmail(ByVal n As Long,
                              ByVal documento As String,
                              ByVal id As Integer,
                              ByVal Descrizione_Coupon As String,
                              ByVal identity As OrderStorefrontIdentity) As Boolean
        Dim conn As New MySqlConnection
        Dim emailPhase As String = "tenant-validation"
        Dim emailFailureCode As String = "ORDER_EMAIL_IDENTITY_INVALID"
        Try
            If identity Is Nothing OrElse Not identity.IsComplete Then Throw New InvalidOperationException(emailFailureCode)
            emailFailureCode = "ORDER_EMAIL_BUILD_FAILURE"
            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            conn.Open()

            ' La composizione sta in App_Code/OrderConfirmationEmail.vb: qui gli ingressi vengono dalla sessione del checkout.
            Dim inputs As New OrderConfirmationEmailInputs() With {
                .IvaTipo = GetSessionInt("IvaTipo", 0),
                .AddressId = Session("SCEGLIINDIRIZZO"),
                .AddressUtentiId = Session("UtentIId"),
                .NoteText = Convert.ToString(Session("NoteDocumento")),
                .LegacyNoteHtml = Convert.ToString(Session("NoteDocumento")),
                .CouponId = Session("Coupon_idCoupon"),
                .CouponCode = Session("Coupon_Codice_Controllo")
            }
            Dim emailRequest As TenantEmailDeliveryRequest =
                OrderConfirmationEmail.Build(conn, id, documento, n, Descrizione_Coupon, identity, inputs, emailPhase, emailFailureCode)

            emailPhase = "transport-send"
            emailFailureCode = "ORDER_EMAIL_TRANSPORT_FAILURE"
            Dim deliveryResult As EmailDeliveryResult = New TenantEmailDeliveryService().Deliver(emailRequest)
            KeepStoreLog.Info("ordine-email", OrderEmailDeliveryDiagnostics.BuildResultLog(emailRequest.AziendaId, id, deliveryResult), HttpContext.Current)
            Return deliveryResult IsNot Nothing AndAlso deliveryResult.Status = EmailTransportOperationStatus.Succeeded

        Catch ex As Exception
            Try
                KeepStoreLog.Error("ordine-email",
                                   "result=failed phase=" & emailPhase & " code=" & emailFailureCode & " type=" & ex.GetType().Name,
                                   Nothing,
                                   HttpContext.Current)
            Catch
            End Try
            Return False
        Finally
            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If
        End Try
    End Function

    Private Function BuildOrderReceiptHtml(ByVal conn As MySqlConnection,
                                           ByVal idDocumento As Integer,
                                           ByVal documento As String,
                                           ByVal numeroDocumento As Long,
                                           ByVal dataDocumento As String,
                                           ByVal descrizioneCoupon As String,
                                           ByVal identity As OrderStorefrontIdentity) As String
        Dim sb As New StringBuilder()
        Try
            Dim numeroDocumentoTesto As String = numeroDocumento.ToString(CultureInfo.InvariantCulture)
            Dim dataDisplay As String = FormatDocumentDate(dataDocumento)
            Dim statoDocumento As String = ""
            Dim imponibile As String = ""
            Dim spedizione As String = ""
            Dim assicurazione As String = ""
            Dim pagamentoCosto As String = ""
            Dim iva As String = ""
            Dim totale As String = ""
            Dim sconto As String = ""
            Dim pagamentoDescrizione As String = ""
            Dim pagamentoInformazioni As String = ""
            Dim spedizioneDescrizione As String = ""
            Dim spedizioneInformazioni As String = ""
            Dim receiptAziendaId As Integer = 0
            Dim receiptIvaTipo As Integer = 2
            Dim billingName As String = ""
            Dim billingAddress As String = ""
            Dim billingTax As String = ""
            Dim billingContacts As String = ""
            Dim shippingName As String = ""
            Dim shippingAddress As String = ""
            Dim shippingContacts As String = ""
            Dim brand As OrderEmailBrandData = Nothing
            Dim lines As New List(Of OrderEmailLine)()

            Using cmdTestata As New MySqlCommand(
                "SELECT vd.*, COALESCE((SELECT u.IvaTipo FROM utenti u WHERE u.Id=vd.UtentiId LIMIT 1),2) AS ReceiptIvaTipo " &
                "FROM vdocumenticompleta vd WHERE vd.id=?id AND vd.AziendeId=?aziendaId AND vd.UtentiId=?utentiId", conn)
                cmdTestata.Parameters.AddWithValue("?id", idDocumento)
                cmdTestata.Parameters.AddWithValue("?aziendaId", identity.CompanyId)
                cmdTestata.Parameters.AddWithValue("?utentiId", identity.UtentiId)
                Using dr As MySqlDataReader = cmdTestata.ExecuteReader()
                    If dr.Read() Then
                        If String.IsNullOrWhiteSpace(numeroDocumentoTesto) OrElse numeroDocumentoTesto = "0" Then
                            numeroDocumentoTesto = DbText(dr, "NDocumento")
                        End If
                        If String.IsNullOrWhiteSpace(dataDisplay) Then
                            dataDisplay = FormatDocumentDate(KeepStoreDates.IsoText(dr.Item("DataDocumento")))
                        End If
                        statoDocumento = JoinNonEmpty(" - ", DbText(dr, "StatiDescrizione1"), DbText(dr, "StatiDescrizione2"))
                        receiptAziendaId = Convert.ToInt32(dr("AziendeId"), CultureInfo.InvariantCulture)
                        receiptIvaTipo = Convert.ToInt32(dr("ReceiptIvaTipo"), CultureInfo.InvariantCulture)
                        billingName = DbText(dr, "Utente")
                        billingAddress = CleanField(DbText(dr, "SedeLegale"))
                        billingTax = JoinNonEmpty(" - ",
                                                  If(String.IsNullOrWhiteSpace(DbText(dr, "Piva")), "", "P.IVA " & DbText(dr, "Piva")),
                                                  If(String.IsNullOrWhiteSpace(DbText(dr, "CodiceFiscale")), "", "C.F. " & DbText(dr, "CodiceFiscale")))
                        billingContacts = JoinNonEmpty(" - ",
                                                       If(String.IsNullOrWhiteSpace(DbText(dr, "Email")), "", DbText(dr, "Email")),
                                                       If(String.IsNullOrWhiteSpace(DbText(dr, "Telefono")), "", "Tel. " & DbText(dr, "Telefono")),
                                                       If(String.IsNullOrWhiteSpace(DbText(dr, "Cellulare")), "", "Cell. " & DbText(dr, "Cellulare")))
                        shippingAddress = CleanField(DbText(dr, "DestinazioneMerci"))
                        spedizioneDescrizione = DbText(dr, "VettoriDescrizione")
                        spedizioneInformazioni = DbText(dr, "VettoriInformazioni")
                        pagamentoDescrizione = DbText(dr, "PagamentiTipoDescrizione")
                        pagamentoInformazioni = DbText(dr, "PagamentiTipoInformazioni")
                        imponibile = MoneyDisplay(dr("totimponibile"))
                        spedizione = MoneyDisplay(dr("costospedizione"))
                        assicurazione = MoneyDisplay(dr("costoassicurazione"))
                        pagamentoCosto = MoneyDisplay(dr("costopagamento"))
                        sconto = MoneyDisplay(dr("totsconto"))
                        iva = MoneyDisplay(dr("totiva"))
                        totale = MoneyDisplay(dr("totaledocumento"))
                    End If
                End Using
            End Using

            brand = LoadOrderEmailBrandData(conn, receiptAziendaId)
            If String.IsNullOrWhiteSpace(shippingAddress) Then
                shippingName = billingName
                shippingAddress = billingAddress
                shippingContacts = billingContacts
            End If

            Using cmdRighe As New MySqlCommand("SELECT vr.*, " &
                                                "img.Immagine1 AS VarianteImmagine1, img.Immagine2 AS VarianteImmagine2, img.Immagine3 AS VarianteImmagine3, img.Immagine4 AS VarianteImmagine4, img.Immagine5 AS VarianteImmagine5, img.Immagine6 AS VarianteImmagine6, " &
                                                "a.Img1 AS ArticoloImg1, a.Img2 AS ArticoloImg2, a.Img3 AS ArticoloImg3, a.Img4 AS ArticoloImg4, a.Img5 AS ArticoloImg5, a.Img6 AS ArticoloImg6, vt.Descrizione AS VarianteTaglia, vc.Descrizione AS VarianteColore " &
                                                "FROM vdocumentirighe vr " &
                                                "LEFT JOIN articoli a ON vr.ArticoliId = a.id " &
                                                "LEFT JOIN articoli_tagliecolori atc ON atc.id = vr.TCId AND atc.ArticoliId = vr.ArticoliId " &
                                                "LEFT JOIN taglie vt ON vt.id = atc.TagliaId " &
                                                "LEFT JOIN colori vc ON vc.id = atc.ColoreId " &
                                                "LEFT JOIN immagini img ON img.id = atc.immaginiId " &
                                                "WHERE vr.DocumentiId=?id", conn)
                cmdRighe.Parameters.AddWithValue("?id", idDocumento)
                Using drRighe As MySqlDataReader = cmdRighe.ExecuteReader()
                    While drRighe.Read()
                        Dim line As New OrderEmailLine()
                        line.Code = DbText(drRighe, "codice")
                        line.Ean = DbText(drRighe, "ean")
                        line.Description = DbText(drRighe, "descrizione1")
                        line.VariantLabel = KeepStoreVariantChoice.LabelFromData(drRighe("VarianteTaglia"), drRighe("VarianteColore"))
                        line.Quantity = FormatQuantity(drRighe.Item("qnt"))
                        line.ImageUrl = ResolveOrderProductImageUrl("", BuildOrderProductImageCandidates(drRighe))
                        line.ImageAlt = JoinNonEmpty(" - ", line.Code, line.Description)
                        If receiptIvaTipo = 1 Then
                            line.UnitPrice = MoneyDisplay(drRighe("prezzo"))
                            line.LineTotal = MoneyDisplay(drRighe("importo"))
                        Else
                            line.UnitPrice = MoneyDisplay(drRighe("prezzoivato"))
                            line.LineTotal = MoneyDisplay(drRighe("importoivato"))
                        End If
                        lines.Add(line)
                    End While
                End Using
            End Using

            sb.Append(BuildOrderCompanyHeaderHtml(brand, documento, numeroDocumentoTesto, dataDisplay))

            sb.Append("<div class=""ks-order-grid"">")
            sb.Append("<div class=""ks-order-main"">")

            sb.Append("<div class=""ks-order-card""><h5>Articoli ordinati</h5><div class=""ks-order-table-wrap""><table class=""ks-order-table""><thead><tr><th>Prodotto</th><th>Q.t&agrave;</th><th>Prezzo</th><th>Totale</th></tr></thead><tbody>")
            If lines.Count = 0 Then
                sb.Append("<tr><td colspan=""4"">Le righe ordine non sono disponibili in questa vista.</td></tr>")
            Else
                For Each line As OrderEmailLine In lines
                    sb.Append("<tr><td><div class=""ks-order-product"">")
                    If Not String.IsNullOrWhiteSpace(line.ImageUrl) Then
                        sb.Append("<img src=""").Append(H(line.ImageUrl)).Append(""" alt=""").Append(H(line.ImageAlt)).Append(""" />")
                    Else
                        sb.Append("<span></span>")
                    End If
                    sb.Append("<div><div class=""ks-order-product-title"">").Append(H(line.Description)).Append("</div>")
                    If line.VariantLabel <> String.Empty Then sb.Append("<div class=""ks-order-product-meta"">").Append(H(line.VariantLabel)).Append("</div>")
                    sb.Append("<div class=""ks-order-product-meta"">").Append(H(JoinNonEmpty(" - ", line.Code, If(String.IsNullOrWhiteSpace(line.Ean), "", "EAN " & line.Ean)))).Append("</div></div></div></td>")
                    sb.Append("<td>").Append(H(line.Quantity)).Append("</td><td>").Append(H(line.UnitPrice)).Append("</td><td><strong>").Append(H(line.LineTotal)).Append("</strong></td></tr>")
                Next
            End If
            sb.Append("</tbody></table></div></div>")

            sb.Append("<div class=""ks-order-card""><h5>Cliente e indirizzi</h5><div class=""ks-order-info-grid"">")
            AppendReceiptInfo(sb, "Intestatario", billingName, False)
            AppendReceiptInfo(sb, "Recapiti", billingContacts, False)
            AppendReceiptInfo(sb, "P.IVA / C.F.", billingTax, False)
            AppendReceiptInfo(sb, "Fatturazione", billingAddress, True)
            AppendReceiptInfo(sb, "Spedizione", JoinNonEmpty(" - ", shippingName, shippingAddress, shippingContacts), True)
            sb.Append("</div></div>")

            sb.Append("<div class=""ks-order-card""><h5>Metodo e prossimi passi</h5><div class=""ks-order-info-grid"">")
            AppendReceiptInfo(sb, "Spedizione", JoinNonEmpty(" - ", spedizioneDescrizione, CleanDistinctField(spedizioneInformazioni, spedizioneDescrizione)), True)
            AppendReceiptInfo(sb, "Pagamento", JoinNonEmpty(" - ", pagamentoDescrizione, CleanDistinctField(pagamentoInformazioni, pagamentoDescrizione)), True)
            sb.Append("</div><ol class=""ks-order-next-steps"">")
            If IsBankTransferPayment(pagamentoDescrizione, pagamentoInformazioni) Then
                sb.Append("<li>Effettua il bonifico usando la causale: <strong>").Append(H(BuildBankTransferCause(numeroDocumentoTesto, dataDisplay))).Append("</strong>.</li>")
                If brand IsNot Nothing AndAlso Not String.IsNullOrWhiteSpace(brand.Iban) Then
                    sb.Append("<li>IBAN: <strong>").Append(H(brand.Iban)).Append("</strong></li>")
                End If
                sb.Append("<li>Verificheremo il pagamento dopo l'accredito.</li>")
            Else
                sb.Append("<li>Abbiamo registrato la richiesta e verificheremo pagamento e disponibilit&agrave; secondo il metodo scelto.</li>")
            End If
            sb.Append("<li>Per assistenza indica sempre il numero ordine.</li>")
            sb.Append("</ol></div>")

            sb.Append("</div>")
            sb.Append("<aside class=""ks-order-side"">")
            sb.Append("<div class=""ks-order-card""><h5>Riepilogo importi</h5><div class=""ks-order-total-list"">")
            AppendTotalRow(sb, "Imponibile", imponibile, False)
            AppendTotalRow(sb, "Spedizione", spedizione, False)
            AppendTotalRow(sb, "Assicurazione", assicurazione, False)
            AppendTotalRow(sb, "Pagamento", pagamentoCosto, False)
            AppendTotalRow(sb, "Sconto", sconto, False)
            AppendTotalRow(sb, "IVA", iva, False)
            AppendTotalRow(sb, "Totale ordine", totale, True)
            sb.Append("</div></div>")
            sb.Append("<div class=""ks-order-card""><h5>Assistenza</h5><div class=""ks-order-info-grid"">")
            If brand IsNot Nothing Then
                AppendReceiptInfo(sb, "Email", brand.SupportEmail, True)
                AppendReceiptInfo(sb, "Telefono", brand.Phone, True)
            End If
            AppendReceiptInfo(sb, "Riferimento", JoinNonEmpty(" ", documento, "n.", numeroDocumentoTesto, If(String.IsNullOrWhiteSpace(dataDisplay), "", "del " & dataDisplay)), True)
            sb.Append("</div></div>")
            sb.Append("</aside></div>")

            If Not String.IsNullOrWhiteSpace(statoDocumento) AndAlso lblOrderReceiptStatus IsNot Nothing Then
                lblOrderReceiptStatus.Text = statoDocumento
            End If
        Catch
            Return "<div class=""ks-order-card""><h5>Riepilogo ordine</h5><p>Il riepilogo dettagliato non e disponibile in questa vista. Usa il numero ordine per assistenza.</p></div>"
        End Try

        Return sb.ToString()
    End Function

    Private Sub AppendReceiptInfo(ByVal sb As StringBuilder, ByVal label As String, ByVal value As String, ByVal wide As Boolean)
        If String.IsNullOrWhiteSpace(value) Then Return
        sb.Append("<div class=""ks-order-info")
        If wide Then sb.Append(" ks-order-info-wide")
        sb.Append("""><span class=""ks-order-label"">").Append(H(label)).Append("</span><strong>").Append(H(value)).Append("</strong></div>")
    End Sub

    Private Sub AppendTotalRow(ByVal sb As StringBuilder, ByVal label As String, ByVal value As String, ByVal isFinal As Boolean)
        sb.Append("<div class=""ks-order-total-row")
        If isFinal Then sb.Append(" ks-order-total-row-final")
        sb.Append("""><span>").Append(H(label)).Append("</span><strong>").Append(H(value)).Append("</strong></div>")
    End Sub

    Private Function BuildOrderCompanyHeaderHtml(ByVal brand As OrderEmailBrandData,
                                                 ByVal documento As String,
                                                 ByVal numeroDocumento As String,
                                                 ByVal dataDocumentoDisplay As String) As String
        If brand Is Nothing Then
            brand = New OrderEmailBrandData()
        End If

        Dim companyName As String = brand.CompanyName
        Dim siteUrl As String = FirstNonEmpty(brand.SiteUrl, BuildSiteHomeUrl())
        Dim logoUrl As String = KeepStoreEmailLogo.BuildLogoUrl(siteUrl, brand.LogoWeb)
        Dim fiscalCode As String = brand.FiscalCode
        If String.Equals(fiscalCode, brand.VatNumber, StringComparison.OrdinalIgnoreCase) Then
            fiscalCode = ""
        End If

        Dim orderReference As String = JoinNonEmpty(" ",
                                                    documento,
                                                    "n.",
                                                    numeroDocumento,
                                                    If(String.IsNullOrWhiteSpace(dataDocumentoDisplay), "", "del " & dataDocumentoDisplay))

        Dim sb As New StringBuilder()
        sb.Append("<section class=""ks-order-company-header"">")
        If Not String.IsNullOrWhiteSpace(logoUrl) Then
            sb.Append("<div class=""ks-order-company-logo"">")
            sb.Append("<img src=""").Append(H(logoUrl)).Append(""" alt=""").Append(H(FirstNonEmpty(companyName, "Logo azienda"))).Append(""" />")
            sb.Append("</div>")
        End If
        sb.Append("<div class=""ks-order-company-title"">")
        If Not String.IsNullOrWhiteSpace(companyName) Then
            sb.Append("<h4>").Append(H(companyName)).Append("</h4>")
        End If
        sb.Append("<div class=""ks-order-company-lines"">")
        AppendCompanyHeaderLine(sb, JoinNonEmpty(" - ", brand.AddressLine, brand.CityLine))
        AppendCompanyHeaderLine(sb, JoinNonEmpty(" - ",
                                                If(String.IsNullOrWhiteSpace(brand.SupportEmail), "", "Email: " & brand.SupportEmail),
                                                If(String.IsNullOrWhiteSpace(brand.Phone), "", "Tel: " & brand.Phone)))
        AppendCompanyHeaderLine(sb, JoinNonEmpty(" - ",
                                                If(String.IsNullOrWhiteSpace(brand.VatNumber), "", "P.IVA " & brand.VatNumber),
                                                If(String.IsNullOrWhiteSpace(fiscalCode), "", "C.F. " & fiscalCode)))
        AppendCompanyHeaderLine(sb, JoinNonEmpty(" - ",
                                                If(String.IsNullOrWhiteSpace(brand.Pec), "", "PEC: " & brand.Pec),
                                                If(String.IsNullOrWhiteSpace(brand.Sdi), "", "SDI: " & brand.Sdi)))
        AppendCompanyHeaderLine(sb, If(String.IsNullOrWhiteSpace(siteUrl), "", "Web: " & siteUrl))
        sb.Append("</div></div>")
        sb.Append("<div class=""ks-order-company-ref""><span>Riferimento</span><strong>").Append(H(orderReference)).Append("</strong></div>")
        sb.Append("</section>")

        Return sb.ToString()
    End Function

    Private Sub AppendCompanyHeaderLine(ByVal sb As StringBuilder, ByVal value As String)
        If sb Is Nothing OrElse String.IsNullOrWhiteSpace(value) Then
            Return
        End If

        sb.Append("<p>").Append(H(value)).Append("</p>")
    End Sub

    Private Function MoneyDisplay(ByVal value As Object) As String
        Try
            If value Is Nothing OrElse Convert.IsDBNull(value) Then Return String.Format(CultureInfo.GetCultureInfo("it-IT"), "{0:C}", 0D)
            Dim d As Decimal
            If Decimal.TryParse(Convert.ToString(value), NumberStyles.Any, CultureInfo.CurrentCulture, d) OrElse Decimal.TryParse(Convert.ToString(value), NumberStyles.Any, CultureInfo.InvariantCulture, d) Then
                Return String.Format(CultureInfo.GetCultureInfo("it-IT"), "{0:C}", d)
            End If
        Catch
        End Try
        Return String.Format(CultureInfo.GetCultureInfo("it-IT"), "{0:C}", 0D)
    End Function

    Private Function H(ByVal value As String) As String
        If value Is Nothing Then Return ""
        Return HttpUtility.HtmlEncode(value)
    End Function

    Private Sub set_check_documento_pie(ByVal conn As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal idDocumento As Integer)
        Using cmd As New MySqlCommand("UPDATE documentiplus SET Assicurazione=1, Spedizione=1, Pagamento=1 WHERE DocumentiId=?id", conn, transaction)
            cmd.Parameters.Add("?id", MySqlDbType.Int32).Value = idDocumento
            cmd.ExecuteNonQuery()
        End Using
    End Sub

    Private Sub set_porto_spedizione(ByVal conn As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal idDocumento As Integer, ByVal porto As Integer)
        Using cmd As New MySqlCommand("UPDATE documentipie SET CausaliPortoId=?porto WHERE DocumentiId=?id", conn, transaction)
            cmd.Parameters.Add("?porto", MySqlDbType.Int32).Value = porto
            cmd.Parameters.Add("?id", MySqlDbType.Int32).Value = idDocumento
            cmd.ExecuteNonQuery()
        End Using
    End Sub

    ' Totale del documento appena scritto, al centesimo (mezzo centesimo verso l'alto). Senza totale l'ordine non si registra.
    Private Function ReadDocumentTotal(ByVal conn As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal idDocumento As Integer) As Decimal
        Using cmd As New MySqlCommand("SELECT TotaleDocumento FROM documentipie WHERE DocumentiId=?id", conn, transaction)
            cmd.Parameters.Add("?id", MySqlDbType.Int32).Value = idDocumento
            Dim value As Object = cmd.ExecuteScalar()
            If value Is Nothing OrElse value Is DBNull.Value Then Throw New DataException("Totale del documento non disponibile.")
            Return Math.Round(Convert.ToDecimal(value, CultureInfo.InvariantCulture), 2, MidpointRounding.AwayFromZero)
        End Using
    End Function

    Function recupera_stato_default_Documento(ByVal TipoDocumento As Integer,
                                               ByVal conn As MySqlConnection,
                                               ByVal transaction As MySqlTransaction) As Integer
        Dim esito As Integer = 1
        If conn Is Nothing OrElse conn.State <> ConnectionState.Open OrElse transaction Is Nothing Then
            Throw New InvalidOperationException("La transazione ordine non è disponibile per la lettura dello stato documento.")
        End If
        Using cmd As New MySqlCommand("SELECT StatiId FROM tipodocumenti WHERE id=?id", conn, transaction)
            cmd.Parameters.Add("?id", MySqlDbType.Int32).Value = TipoDocumento
            Using dr As MySqlDataReader = cmd.ExecuteReader()
                If dr.Read() Then Integer.TryParse(dr("StatiId").ToString(), esito)
            End Using
        End Using
        Return esito
    End Function

End Class
