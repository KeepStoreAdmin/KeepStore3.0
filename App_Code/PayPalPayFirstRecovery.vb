Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization

' PAYPAL-PAY-FIRST-RECOVERY-1A (P3b del progetto pay-first, docs/PAYPAL_PAY_FIRST_DESIGN.md): recupero. Il tentativo si allinea agli eventi del webhook,
' il dettaglio dell'ordine puo riprendere un incasso fermo e le autorizzazioni abbandonate si annullano. Nessuna funzione usa HttpContext (client e configurazione
' sono parametri) e nessuna annulla un'autorizzazione di un ordine gia creato: l'annullo parte solo da AUTHORIZED (RecordVoidingUnbound).
' Regole: un evento non e una prova per perdere un'autorizzazione (si rilegge PayPal); un incasso su un tentativo senza ordine non si perde (CAPTURED_ORPHAN);
' un tentativo con documento non si tocca mai da qui tranne per registrare l'incasso.
Public NotInheritable Class PayPalPayFirstRecovery
    Private Sub New()
    End Sub

    ' Minuti oltre la scadenza della bozza dopo i quali un tentativo non concluso e considerato abbandonato.
    Public Const AbandonedAfterMinutes As Integer = 5

    Private Shared Sub Log(ByVal text As String)
        Try
            KeepStoreLog.Info("paypal-payfirst", PayPalPaymentAttempts.SanitizeOutcome(text), System.Web.HttpContext.Current)
        Catch
        End Try
    End Sub

    ' ----- webhook: eventi di capture (dopo il percorso esistente, che aggiorna documento e riga PayPal) -----
    ' Restituisce un codice per il registro. Nessuna chiamata a PayPal: l'evento e gia firmato e verificato dal chiamante.
    ' orderlessOnly: il chiamante non ha trovato la riga PayPal del documento; se il tentativo ha gia un documento non si tocca nulla (HAS_DOCUMENT).
    ' PAYPAL-WEBHOOK-DB-ERROR-1A: una lettura del tentativo non riuscita e LOOKUP_FAILED (il webhook risponde errore e PayPal ripete), mai NO_ATTEMPT.
    Public Shared Function SyncAfterCaptureEvent(ByVal orderId As String, ByVal captureId As String, ByVal captureStatus As String, Optional ByVal orderlessOnly As Boolean = False) As String
        Dim attempt As PayPalAttemptRecord = Nothing
        If Not PayPalPaymentAttempts.TryLoadForSystemByOrderId(orderId, attempt) Then Return "LOOKUP_FAILED"
        If attempt Is Nothing Then Return "NO_ATTEMPT"
        If orderlessOnly AndAlso attempt.DocumentiId > 0 Then Return "HAS_DOCUMENT"
        Dim status As String = Convert.ToString(captureStatus).Trim().ToUpperInvariant()
        Select Case status
            Case "COMPLETED"
                If String.IsNullOrWhiteSpace(captureId) Then Return "NO_CAPTURE_ID"
                If attempt.Stato = PayPalPaymentAttemptStates.Unknown AndAlso (attempt.StatoPrecedente = PayPalPaymentAttemptStates.DocCommitted OrElse attempt.StatoPrecedente = PayPalPaymentAttemptStates.Capturing OrElse
                   attempt.StatoPrecedente = PayPalPaymentAttemptStates.Authorized OrElse attempt.StatoPrecedente = PayPalPaymentAttemptStates.Voiding) Then
                    ' UNKNOWN esce solo verso lo stato precedente: poi la capture si registra normalmente.
                    If Not PayPalPaymentAttempts.ResolveUnknown(attempt.Id, attempt.AziendeId, attempt.StatoPrecedente, "WEBHOOK_CAPTURE") Then Return "UNKNOWN_NOT_RESOLVED"
                    ' Appena risolto, il tentativo c'e: non trovarlo e un errore, non un'assenza.
                    If Not PayPalPaymentAttempts.TryLoadForSystemByOrderId(orderId, attempt) OrElse attempt Is Nothing Then Return "LOOKUP_FAILED"
                End If
                ' Autorizzato e incassato su PayPal senza che il sito lo abbia registrato: si chiude e si registra l'incasso (se si ferma a meta, PayPal ripete l'evento).
                If attempt.Stato = PayPalPaymentAttemptStates.Created Then
                    If Not PayPalPaymentAttempts.RecordFailed(attempt.Id, attempt.AziendeId, "WEBHOOK_CAPTURE") Then Return "NOT_RECORDED"
                    attempt.Stato = PayPalPaymentAttemptStates.Failed
                End If
                Select Case attempt.Stato
                    Case PayPalPaymentAttemptStates.DocCommitted, PayPalPaymentAttemptStates.Capturing, PayPalPaymentAttemptStates.CaptureRefused
                        Return If(PayPalPaymentAttempts.RecordCaptureResult(attempt.Id, attempt.AziendeId, captureId, True, "WEBHOOK"), "COMPLETED", "NOT_RECORDED")
                    Case PayPalPaymentAttemptStates.Completed
                        Return "ALREADY_COMPLETED"
                    Case PayPalPaymentAttemptStates.Authorized, PayPalPaymentAttemptStates.Voiding, PayPalPaymentAttemptStates.Voided, PayPalPaymentAttemptStates.Failed, PayPalPaymentAttemptStates.Canceled
                        ' Incasso (dal pannello PayPal o tardivo) su un tentativo SENZA ordine: non si perde, si registra per la riconciliazione manuale.
                        Log("ORPHAN_CAPTURE attempt=" & attempt.Id.ToString(CultureInfo.InvariantCulture) & " capture=" & PayPalPaymentState.SanitizeExternalId(captureId))
                        Return If(PayPalPaymentAttempts.RecordOrphanCapture(attempt.Id, attempt.AziendeId, captureId), "ORPHAN_CAPTURE", "NOT_RECORDED")
                End Select
            Case "DENIED", "DECLINED", "FAILED"
                ' Un incasso rifiutato conta solo se e stato avviato (CAPTURING): su DOC_COMMITTED nulla e stato tentato.
                If attempt.Stato = PayPalPaymentAttemptStates.Capturing Then
                    Return If(PayPalPaymentAttempts.RecordCaptureResult(attempt.Id, attempt.AziendeId, String.Empty, False, "WEBHOOK_" & status), "REFUSED", "NOT_RECORDED")
                End If
        End Select
        Return "NO_CHANGE"
    End Function

    ' ----- webhook: eventi di autorizzazione (anche senza riga PayPal: l'ordine puo non esistere ancora) -----
    Public Shared Function HandleAuthorizationEvent(ByVal attempt As PayPalAttemptRecord, ByVal eventType As String, ByVal cfg As PayPalCheckoutConfig, ByVal client As PayPalOrdersV2Client) As String
        If attempt Is Nothing Then Return "NO_ATTEMPT"
        Dim type As String = Convert.ToString(eventType).Trim().ToUpperInvariant()
        If type = "PAYMENT.AUTHORIZATION.CREATED" Then Return "IGNORED"
        If type <> "PAYMENT.AUTHORIZATION.VOIDED" Then Return "UNSUPPORTED"
        If attempt.Stato = PayPalPaymentAttemptStates.Unknown AndAlso attempt.StatoPrecedente = PayPalPaymentAttemptStates.Voiding Then
            If Not PayPalPaymentAttempts.ResolveUnknown(attempt.Id, attempt.AziendeId, PayPalPaymentAttemptStates.Voiding, "WEBHOOK_VOIDED") Then Return "UNKNOWN_NOT_RESOLVED"
            attempt = PayPalPaymentAttempts.LoadForOwner(attempt.AttemptKey, attempt.AziendeId, attempt.LoginId)
            ' PAYPAL-WEBHOOK-DB-ERROR-1A: appena risolto il tentativo c'e; se non si rilegge l'annullo non e registrato (PayPal ripete l'evento).
            If attempt Is Nothing Then Return "NOT_RECORDED"
        End If
        Select Case attempt.Stato
            Case PayPalPaymentAttemptStates.Voiding
                Return If(PayPalPaymentAttempts.RecordVoided(attempt.Id, attempt.AziendeId), "VOIDED", "NOT_RECORDED")
            Case PayPalPaymentAttemptStates.Authorized
                ' L'evento non e una prova: si rilegge l'autorizzazione su PayPal prima di dichiarare persa.
                If client Is Nothing OrElse cfg Is Nothing OrElse String.IsNullOrEmpty(attempt.PayPalAuthorizationId) Then Return "NO_CHANGE"
                Dim read As PayPalPaymentsResult = client.GetAuthorization(attempt.PayPalAuthorizationId)
                If read Is Nothing OrElse Not read.Success OrElse read.Authorization Is Nothing Then Return "NO_CHANGE"
                Dim remote As String = Convert.ToString(read.Authorization.Status).ToUpperInvariant()
                If remote = "VOIDED" OrElse remote = "EXPIRED" OrElse remote = "DENIED" Then
                    Return If(PayPalPaymentAttempts.RecordAuthorizationLost(attempt.Id, attempt.AziendeId, remote), "AUTHORIZATION_LOST", "NOT_RECORDED")
                End If
        End Select
        Return "NO_CHANGE"
    End Function

    ' ----- SITE-PAYPAL-FINISH-1A: l'incasso lo conclude il server, senza aspettare il ritorno del cliente -----
    ' Nothing = niente da fare (nessun ordine legato, gia concluso, configurazione non disponibile). L'e-mail resta unica: la presa sta in TrySend.
    Public Shared Function CompleteOnServer(ByVal attempt As PayPalAttemptRecord, ByVal configFor As Func(Of PayPalAttemptRecord, PayPalCheckoutConfig),
                                            ByVal clientFor As Func(Of PayPalCheckoutConfig, PayPalOrdersV2Client)) As PayFirstFinishResult
        If attempt Is Nothing OrElse attempt.DocumentiId <= 0 OrElse PayPalPayFirstPolicy.RouteFor(attempt) <> PayFirstRoute.Finish Then Return Nothing
        Dim cfg As PayPalCheckoutConfig = configFor(attempt)
        If cfg Is Nothing Then Return Nothing
        Dim outcome As PayFirstFinishResult = PayPalPayFirstFinishService.Run(attempt, cfg, clientFor(cfg))
        If outcome.Outcome = PayFirstFinishOutcome.Completed Then
            PayPalPayFirstOrderEmail.TrySend(attempt.DocumentiId)
        Else
            Log("server finish attempt=" & attempt.Id.ToString(CultureInfo.InvariantCulture) & " reason=" & outcome.Reason)
        End If
        Return outcome
    End Function

    ' Un incasso rimasto a meta (processo fermato, risposta persa): uno per richiesta. Restituisce quanti ne ha conclusi.
    Public Shared Function ResumeStalled(ByVal aziendeId As Integer, ByVal configFor As Func(Of PayPalAttemptRecord, PayPalCheckoutConfig),
                                         ByVal clientFor As Func(Of PayPalCheckoutConfig, PayPalOrdersV2Client)) As Integer
        Dim outcome As PayFirstFinishResult = CompleteOnServer(PayPalPaymentAttempts.LoadStalledCapture(aziendeId), configFor, clientFor)
        Return If(outcome IsNot Nothing AndAlso outcome.Outcome = PayFirstFinishOutcome.Completed, 1, 0)
    End Function

    ' ----- dettaglio ordine: ricontrollo di un ordine pay-first (riprende un incasso fermo) -----
    ' Il ricontrollo si offre solo se c'e qualcosa da ricontrollare: PayPal, non pagato, non annullato, da confermare (1) o da completare (5), pagamento avviato.
    Public Shared Function CanOfferRecheck(ByVal documentId As Integer, ByVal paymentOnline As Integer, ByVal paid As Integer, ByVal orderStatus As Integer, ByVal paymentState As Integer) As Boolean
        If documentId <= 0 OrElse paymentOnline <> PayPalPayFirstPolicy.PayPalOnlineValue OrElse paid = 1 OrElse orderStatus = 3 OrElse (paymentState <> 1 AndAlso paymentState <> 5) Then Return False
        If PayPalPaymentAttempts.LoadForSystemByDocumentId(documentId) IsNot Nothing Then Return True
        Dim tx As PayPalCheckoutTransactionInfo = PayPalCheckoutRepository.LoadTransactionForDocument(documentId)
        Return tx IsNot Nothing AndAlso tx.Exists AndAlso Not String.IsNullOrWhiteSpace(tx.PayPalOrderId)
    End Function

    Public Shared Function RecheckDocument(ByVal attempt As PayPalAttemptRecord, ByVal cfg As PayPalCheckoutConfig, ByVal client As PayPalOrdersV2Client) As PayPalPendingRecheckResult
        Dim result As New PayPalPendingRecheckResult With {.DocumentId = If(attempt Is Nothing, 0, attempt.DocumentiId)}
        Dim run As PayFirstFinishResult = PayPalPayFirstFinishService.Run(attempt, cfg, client)
        Select Case run.Outcome
            Case PayFirstFinishOutcome.Completed
                PayPalPayFirstOrderEmail.TrySend(attempt.DocumentiId)
                result.Success = True
                result.Outcome = "COMPLETED"
                result.PayReturn = "ok"
                Dim reloaded As PayPalAttemptRecord = PayPalPaymentAttempts.LoadForOwner(attempt.AttemptKey, attempt.AziendeId, attempt.LoginId)
                result.TransactionId = If(reloaded Is Nothing, String.Empty, reloaded.PayPalCaptureId)
            Case PayFirstFinishOutcome.InVerification
                If run.Reason = "CAPTURE_PENDING" Then
                    result.Success = True
                    result.Outcome = "PENDING"
                    result.PayReturn = "ok"
                Else
                    result.Outcome = "NOT_COMPLETED"
                    result.PayReturn = "ko"
                End If
            Case Else
                result.Outcome = "NOT_COMPLETED"
                result.PayReturn = "ko"
        End Select
        Return result
    End Function

    ' ----- autorizzazioni abbandonate di un proprietario (chiamato quando il cliente torna a pagare) -----
    ' Un tentativo vivo con la bozza scaduta da piu di AbandonedAfterMinutes e senza ordine: AUTHORIZED = annullo dell'autorizzazione (fondi liberati),
    ' CREATING/CREATED = chiuso. Non si tocca la bozza corrente, un tentativo con documento, un altro proprietario o un altro metodo di pagamento.
    Public Shared Function SweepOwner(ByVal aziendeId As Integer, ByVal loginId As Long, ByVal currentDraftRequestId As String, ByVal cfg As PayPalCheckoutConfig,
                                      ByVal client As PayPalOrdersV2Client, ByVal nowUtc As DateTime) As Integer
        If aziendeId <= 0 OrElse loginId <= 0 OrElse cfg Is Nothing OrElse client Is Nothing Then Return 0
        Dim swept As Integer = 0
        Dim reads As Integer = 0
        For Each a As PayPalAttemptRecord In PayPalPaymentAttempts.ListLiveByOwner(aziendeId, loginId)
            If String.Equals(a.DraftRequestId, currentDraftRequestId, StringComparison.Ordinal) Then Continue For
            If a.DocumentiId > 0 Then Continue For
            If a.AziendeId <> cfg.AziendeId OrElse a.PagamentiTipoId <> cfg.PagamentiTipoId Then Continue For
            If a.DraftExpiresUtc > nowUtc.AddMinutes(-AbandonedAfterMinutes) Then Continue For
            Select Case a.Stato
                Case PayPalPaymentAttemptStates.Authorized
                    If PayPalPayFirstService.VoidAuthorized(a, cfg, client) Then swept += 1
                Case PayPalPaymentAttemptStates.Created
                    ' Il cliente sta aspettando: una sola lettura per volta, gli altri li prende il controllo dei pagamenti fermi.
                    If reads = 0 Then
                        reads = 1
                        If IsReleased(ReleaseAbandoned(a, cfg, client)) Then swept += 1
                    End If
                Case PayPalPaymentAttemptStates.Creating
                    If PayPalPaymentAttempts.RecordFailed(a.Id, a.AziendeId, "DRAFT_EXPIRED") Then swept += 1
            End Select
        Next
        Return swept
    End Function

    ' ----- SITE-STALLED-PAYMENTS-1A: un pagamento abbandonato si chiude solo dopo aver letto PayPal -----
    ' Stati in cui PayPal non trattiene piu fondi.
    Public Shared Function HoldsNoFunds(ByVal remoteStatus As String) As Boolean
        Dim status As String = Convert.ToString(remoteStatus).Trim().ToUpperInvariant()
        Return status = "VOIDED" OrElse status = "EXPIRED" OrElse status = "DENIED"
    End Function

    Public Shared Function IsReleased(ByVal outcome As String) As Boolean
        Return outcome = "CLOSED" OrElse outcome = "VOIDED"
    End Function

    ' CLOSED = nessun fondo trattenuto; VOIDED = fondi liberati ora; ORPHAN_CAPTURE = incassato senza ordine; ogni altro codice = si riprova.
    ' Mai su un tentativo con ordine, di un'altra azienda o di un altro conto PayPal. Una lettura non riuscita non cambia nulla.
    Public Shared Function ReleaseAbandoned(ByVal attempt As PayPalAttemptRecord, ByVal cfg As PayPalCheckoutConfig, ByVal client As PayPalOrdersV2Client) As String
        If attempt Is Nothing OrElse cfg Is Nothing OrElse client Is Nothing Then Return "NOT_AVAILABLE"
        If attempt.DocumentiId > 0 Then Return "HAS_DOCUMENT"
        If cfg.AziendeId <> attempt.AziendeId OrElse cfg.PagamentiTipoId <> attempt.PagamentiTipoId OrElse cfg.AccountId <> attempt.PayPalAccountId Then Return "CONFIGURATION_CHANGED"
        Dim isUnknown As Boolean = attempt.Stato = PayPalPaymentAttemptStates.Unknown
        Dim state As String = If(isUnknown, attempt.StatoPrecedente, attempt.Stato)

        If state = PayPalPaymentAttemptStates.Created Then
            Dim order As PayPalOrdersV2Result = client.GetOrder(attempt.PayPalOrderId)
            If order Is Nothing Then Return "READ_UNAVAILABLE"
            Dim gone As Boolean = Not order.Success AndAlso order.StatusCode = 404
            If Not gone AndAlso (Not order.Success OrElse order.Snapshot Is Nothing OrElse Not String.Equals(order.Snapshot.OrderId, attempt.PayPalOrderId, StringComparison.Ordinal)) Then Return "READ_UNAVAILABLE"
            Dim empty As Boolean = gone OrElse (order.Snapshot.AuthorizationCount = 0 AndAlso order.Snapshot.CaptureCount = 0 AndAlso
                Not String.Equals(order.Snapshot.Status, "COMPLETED", StringComparison.OrdinalIgnoreCase))
            If Not empty AndAlso PayPalOrdersV2Client.CheckApprovedAuthorizeOrder(PayPalPayFirstService.ToInfo(attempt), cfg, attempt.PayPalOrderId, order.Snapshot).Length > 0 Then Return "ORDER_UNEXPECTED"
            If isUnknown AndAlso Not PayPalPaymentAttempts.ResolveUnknown(attempt.Id, attempt.AziendeId, state, "RELEASE") Then Return "NOT_RECORDED"
            If empty Then Return If(PayPalPaymentAttempts.RecordFailed(attempt.Id, attempt.AziendeId, "DRAFT_EXPIRED"), "CLOSED", "NOT_RECORDED")
            ' L'autorizzazione c'era e il sito non l'aveva registrata: ora si registra e si libera.
            If Not PayPalPaymentAttempts.RecordAuthorized(attempt.Id, attempt.AziendeId, attempt.LoginId, attempt.PayPalOrderId, order.Snapshot.Authorization.Id, DateTime.UtcNow.AddDays(3)) Then Return "NOT_RECORDED"
            attempt = PayPalPaymentAttempts.LoadForOwner(attempt.AttemptKey, attempt.AziendeId, attempt.LoginId)
            If attempt Is Nothing OrElse attempt.Stato <> PayPalPaymentAttemptStates.Authorized Then Return "NOT_RECORDED"
            isUnknown = False
            state = attempt.Stato
        End If
        If state <> PayPalPaymentAttemptStates.Authorized AndAlso state <> PayPalPaymentAttemptStates.Voiding Then Return "NO_CHANGE"

        Dim read As PayPalPaymentsResult = client.GetAuthorization(attempt.PayPalAuthorizationId)
        If read Is Nothing OrElse Not read.Success OrElse read.Authorization Is Nothing Then Return "READ_UNAVAILABLE"
        Dim remote As String = Convert.ToString(read.Authorization.Status).Trim().ToUpperInvariant()
        ' Un'autorizzazione oltre la scadenza puo risultare ancora CREATED: non trattiene piu nulla e l'annullo verrebbe sempre rifiutato.
        Dim expiration As DateTime
        If remote = "CREATED" AndAlso DateTime.TryParse(read.Authorization.ExpirationTime, CultureInfo.InvariantCulture,
               DateTimeStyles.AdjustToUniversal Or DateTimeStyles.AssumeUniversal, expiration) AndAlso expiration <= DateTime.UtcNow Then remote = "EXPIRED"
        Dim captureId As String = String.Empty
        If remote = "CAPTURED" OrElse remote = "PARTIALLY_CAPTURED" Then
            Dim captured As PayPalOrdersV2Result = client.GetOrder(attempt.PayPalOrderId)
            If captured Is Nothing OrElse Not captured.Success OrElse captured.Snapshot Is Nothing OrElse Not String.Equals(captured.Snapshot.OrderId, attempt.PayPalOrderId, StringComparison.Ordinal) Then Return "READ_UNAVAILABLE"
            If Not String.Equals(captured.Snapshot.CaptureStatus, "COMPLETED", StringComparison.OrdinalIgnoreCase) OrElse String.IsNullOrWhiteSpace(captured.Snapshot.CaptureId) Then Return "CAPTURE_NOT_FINAL"
            captureId = captured.Snapshot.CaptureId
        ElseIf Not HoldsNoFunds(remote) AndAlso remote <> "CREATED" Then
            Return "AUTHORIZATION_" & remote
        End If
        If isUnknown Then
            If Not PayPalPaymentAttempts.ResolveUnknown(attempt.Id, attempt.AziendeId, state, "RELEASE") Then Return "NOT_RECORDED"
            attempt.Stato = state
        End If
        If captureId.Length > 0 Then
            Log("ORPHAN_CAPTURE attempt=" & attempt.Id.ToString(CultureInfo.InvariantCulture) & " capture=" & PayPalPaymentState.SanitizeExternalId(captureId))
            Return If(PayPalPaymentAttempts.RecordOrphanCapture(attempt.Id, attempt.AziendeId, captureId), "ORPHAN_CAPTURE", "NOT_RECORDED")
        End If
        If HoldsNoFunds(remote) Then
            Dim closed As Boolean = If(state = PayPalPaymentAttemptStates.Voiding, PayPalPaymentAttempts.RecordVoided(attempt.Id, attempt.AziendeId),
                                       PayPalPaymentAttempts.RecordAuthorizationLost(attempt.Id, attempt.AziendeId, remote))
            Return If(closed, "CLOSED", "NOT_RECORDED")
        End If
        Return If(PayPalPayFirstService.VoidAuthorized(attempt, cfg, client), "VOIDED", "VOID_UNCERTAIN")
    End Function
End Class
