#If PAYPAL_WEBHOOK_RUNNER Then
Option Strict On
Option Explicit On

Imports System

Public Module WebhookFlowRunner
    Public Sub Main(ByVal arguments As String())
        If arguments Is Nothing OrElse arguments.Length <> 1 Then Throw New InvalidOperationException("WEBHOOK_APP_PATH_REQUIRED")
        Dim report As String = WebhookFlowBootstrap.Run(arguments(0))
        Console.WriteLine(report)
        If Not report.Contains("WEBHOOK_FLOW_FAILED_COUNT=0") Then Environment.ExitCode = 1
    End Sub
End Module
#Else
Option Strict On
Option Explicit On

' Compiled only by Test-PayPalWebhookFlow.ps1 into a disposable ASP.NET app.
' The page, repository, policy, PayPal client and payment state are the real
' production sources; this file supplies only the isolated host and boundaries.
Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.IO
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Threading
Imports System.Threading.Tasks
Imports System.Web
Imports System.Web.Hosting
Imports System.Web.Script.Serialization
Imports MySql.Data.MySqlClient

Public NotInheritable Class OrderStorefrontIdentity
    Public Property CompanyId As Integer
    Public Property UtentiId As Long
    Public Property LoginId As Long
    Public Property PriceListId As Integer
    Public Property DatabaseScopeKey As String = "KS_WEBHOOK_LAB"
    Public ReadOnly Property IsComplete As Boolean
        Get
            Return CompanyId > 0 AndAlso UtentiId > 0
        End Get
    End Property
End Class

Public NotInheritable Class OrderStorefrontContext
    ' Dettaglio ordine chiamato dal test fuori da una richiesta: identita di sessione fissata dal caso.
    Friend Shared DetailPageIdentity As OrderStorefrontIdentity

    Public Shared Function Resolve(ByVal context As HttpContext) As OrderStorefrontIdentity
        If DetailPageIdentity IsNot Nothing Then Return DetailPageIdentity
        ' Isolated session fixture for the actual paypalreturn.aspx.vb path.
        If context Is Nothing OrElse context.Session Is Nothing Then Return Nothing
        Dim userId As Integer = PayPalPaymentState.GetSessionInt("UtentiId")
        Dim loginId As Integer = PayPalPaymentState.GetSessionInt("LoginId")
        If userId <= 0 OrElse loginId <= 0 Then Return Nothing
        Return New OrderStorefrontIdentity With {
            .CompanyId = If(context.Request.Url.Host = "store-b.invalid", 2, 1),
            .UtentiId = userId, .LoginId = loginId}
    End Function

    ' PAYPAL-PAYFIRST-EMAIL-SERVER-1A: stessa regola del sorgente vero (riga vlogin dell'azienda), sulla tabella di prova.
    Public Shared Function VerifyAccount(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction,
                                         ByVal identity As OrderStorefrontIdentity) As Boolean
        Using command As New MySqlCommand("SELECT utentiid, listino FROM vlogin WHERE id=?loginId AND AziendeID=?aziendaId", connection, transaction)
            command.Parameters.AddWithValue("?loginId", identity.LoginId)
            command.Parameters.AddWithValue("?aziendaId", identity.CompanyId)
            Using reader As MySqlDataReader = command.ExecuteReader()
                If Not reader.Read() Then Return False
                If identity.UtentiId <> Convert.ToInt64(reader("utentiid"), CultureInfo.InvariantCulture) Then Return False
                identity.PriceListId = Convert.ToInt32(reader("listino"), CultureInfo.InvariantCulture)
                Return identity.IsComplete
            End Using
        End Using
    End Function
End Class

' Trasporto e-mail finto: registra le richieste, non invia nulla.
Public NotInheritable Class TenantEmailRecipient
    Public Property Address As String
    Public Property DisplayName As String
End Class

Public NotInheritable Class TenantEmailDeliveryRequest
    Public Property AziendaId As Integer
    Public Property CorrelationId As String
    Public Property Classification As String
    Public Property Subject As String
    Public Property HtmlBody As String
    Public Property PlainTextBody As String
    Public ReadOnly ToRecipients As New List(Of TenantEmailRecipient)()
End Class

Public NotInheritable Class TenantEmailDeliveryService
    Friend Shared ReadOnly Sent As New List(Of TenantEmailDeliveryRequest)()
    Friend Shared Fail As Boolean

    Public Function Deliver(ByVal request As TenantEmailDeliveryRequest) As EmailDeliveryResult
        SyncLock Sent
            Sent.Add(request)
        End SyncLock
        If Fail Then Throw New InvalidOperationException("LAB_TRANSPORT_FAILURE")
        Return New EmailDeliveryResult() With {.Status = EmailTransportOperationStatus.Succeeded, .Phase = "transport-send", .Code = "LAB_SENT", .CorrelationId = request.CorrelationId}
    End Function
End Class

' Percorso "Paga adesso" del gestionale: il checkout di prova passa sempre dal lancio web e non lo raggiunge.
Public Module KeepStoreRemotePaymentStore
    Public Function LoadFacts(ByVal documentId As Integer, ByVal utentiId As Integer, ByVal companyId As Integer) As Object
        Return Nothing
    End Function
End Module

Public Module InternalOrderRemotePaymentPolicy
    Public Function CanPayNow(ByVal facts As Object, ByVal online As Boolean, ByVal sameCompany As Boolean) As Boolean
        Return False
    End Function
End Module

Public NotInheritable Class PayPalWebLaunchContext
    ' Documenti il cui lancio web e stato chiuso: la gara persa deve chiuderlo come il percorso vinto.
    Friend Shared ReadOnly Finished As New List(Of Integer)()

    Public Shared Sub FinishPayPal(ByVal context As HttpContext, ByVal documentId As Integer,
                                   ByVal owner As OrderStorefrontIdentity)
        SyncLock Finished
            Finished.Add(documentId)
        End SyncLock
    End Sub

    ' Il checkout di prova segue sempre il percorso web (lancio valido).
    Public Shared Function BeginPayPal(ByVal context As HttpContext, ByVal documentId As Integer,
                                       ByVal owner As OrderStorefrontIdentity) As Boolean
        Return True
    End Function

    Public Shared Function BindPayPalAttempt(ByVal context As HttpContext, ByVal documentId As Integer,
                                             ByVal owner As OrderStorefrontIdentity, ByVal attemptNo As Integer,
                                             ByVal createRequestId As String, ByVal payload As String) As Boolean
        Return True
    End Function
End Class

' Bordi del pay-first compilati insieme ai sorgenti veri: il test del webhook non li esercita.
Public NotInheritable Class PayPalPayFirstService
    Public Const MsgNotStarted As String = ""
    Friend Shared Function ToInfo(ByVal attempt As PayPalAttemptRecord) As PayPalAttemptInfo
        Return Nothing
    End Function
    Public Shared Function VoidAuthorized(ByVal attempt As PayPalAttemptRecord, ByVal cfg As PayPalCheckoutConfig,
                                          ByVal client As PayPalOrdersV2Client) As Boolean
        Return False
    End Function
End Class

Public Enum PayFirstRoute
    Finish = 3
End Enum

Public NotInheritable Class PayPalPayFirstPolicy
    Public Const PayPalOnlineValue As Integer = 2
    Public Shared Function RouteFor(ByVal attempt As PayPalAttemptRecord) As PayFirstRoute
        ' L'incasso dal server a fine ordine lo prova Test-PayPalPayFirst.
        Throw New InvalidOperationException("SERVER_FINISH_NOT_EXPECTED")
    End Function
End Class

Public NotInheritable Class PayPalPayFirstGlue
    Public Shared Sub RunReturn(ByVal context As HttpContext, ByVal attemptKey As String,
                                ByVal actionName As String, ByVal orderId As String)
        ' Il ritorno pay-first (parametro k) non fa parte di questo test.
        Throw New InvalidOperationException("PAY_FIRST_RETURN_NOT_EXPECTED")
    End Sub
End Class

Public NotInheritable Class KeepStoreLog
    Public Shared Sub [Error](ByVal category As String, ByVal operation As String,
                              ByVal failure As Exception, ByVal context As HttpContext)
        ' Never persist lab payloads, identities or connection details.
        WebhookFlowHost.LastLogCategory = category
        WebhookFlowHost.LastLogException = If(failure Is Nothing, String.Empty, failure.GetType().Name)
    End Sub

    ' PayPalPaymentState.LogCheckoutFailure (PAYPAL-FAIL-DIAGNOSTICS-1A) e il webhook scrivono righe Info: il test non le persiste.
    Public Shared Sub Info(ByVal area As String, ByVal msg As String, Optional ByVal ctx As HttpContext = Nothing)
        ' no-op: non cambia la categoria registrata dai casi del test
    End Sub
End Class

Public NotInheritable Class WebhookFlowBootstrap
    Public Shared Function Run(ByVal appPath As String) As String
        Dim host As WebhookFlowHost = CType(ApplicationHost.CreateApplicationHost(GetType(WebhookFlowHost),
                                                                                  "/", appPath), WebhookFlowHost)
        Return host.Run()
    End Function
End Class

Public Class WebhookFlowHost
    Inherits MarshalByRefObject

    Friend Shared LastLogCategory As String = String.Empty
    Friend Shared LastLogException As String = String.Empty
    Private ReadOnly _lines As New List(Of String)()
    Private _failures As Integer
    Private _concurrentRawCaptureCalls As Integer
    Private ReadOnly _serializer As New JavaScriptSerializer()
    Private ReadOnly _connection As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString

    Public Overrides Function InitializeLifetimeService() As Object
        Return Nothing
    End Function

    Public Function Run() As String
        VerifyIsolatedDatabase()
        PayPalOrdersV2Client.WebhookHarnessTransportFactory = Function() New WebhookFakeTransport()
        CreateLabDatabase()
        Try
            CreateSchemaAndFixtures()
            VerifyDbDrivenConfiguration()
            CheckInvariant("sanitize_capture_id_nothing", PayPalPaymentState.SanitizeExternalId(Nothing) = String.Empty)
            CheckInvariant("sanitize_capture_id_empty", PayPalPaymentState.SanitizeExternalId(String.Empty) = String.Empty)
            CheckInvariant("sanitize_capture_id_whitespace", PayPalPaymentState.SanitizeExternalId("  " & vbTab) = String.Empty)
            CheckInvariant("sanitize_capture_id_valid", PayPalPaymentState.SanitizeExternalId(" CAPTURE-LAB_1001 ") = "CAPTURE-LAB_1001")
            Dim found As WebhookReply = Post(CaptureEvent("EVENT-LAB-FOUND", 1001, "COMPLETED"))
            Check("complete_fixture_handler", found.Status = 200 AndAlso State(1001).Paid = 1 AndAlso
                  State(1001).TransactionState = "COMPLETED" AndAlso State(1001).Events = 1, found)
            Dim duplicate As WebhookReply = Post(CaptureEvent("EVENT-LAB-FOUND", 1001, "COMPLETED"))
            Check("capture_duplicate", duplicate.Status = 200 AndAlso State(1001).Events = 1 AndAlso State(1001).Paid = 1, duplicate)

            InsertFixture(1003, 1)
            Dim retryEvent As String = CaptureEvent("EVENT-LAB-RETRY", 1003, "COMPLETED")
            Dim fakeBefore As Integer = WebhookFakeTransport.TotalCalls
            Execute("RENAME TABLE paypal_checkout_transazioni TO paypal_checkout_transazioni_hold")
            Dim unavailable As WebhookReply
            Try
                unavailable = Post(retryEvent)
            Finally
                Execute("RENAME TABLE paypal_checkout_transazioni_hold TO paypal_checkout_transazioni")
            End Try
            Check("lookup_failure_503_pretransport", unavailable.Status = 503 AndAlso
                  WebhookFakeTransport.TotalCalls = fakeBefore AndAlso State(1003).Events = 0 AndAlso State(1003).Paid = 0,
                  unavailable)
            Dim recovered As WebhookReply = Post(retryEvent)
            Check("same_event_recovery", recovered.Status = 200 AndAlso State(1003).Events = 1 AndAlso State(1003).Paid = 1,
                  recovered)
            Dim recoveredDuplicate As WebhookReply = Post(retryEvent)
            Check("same_event_recovery_duplicate", recoveredDuplicate.Status = 200 AndAlso State(1003).Events = 1 AndAlso State(1003).Paid = 1,
                  recoveredDuplicate)

            Dim missing As WebhookReply = Post(CaptureEvent("EVENT-LAB-UNKNOWN", 9999, "COMPLETED"))
            Check("true_not_found_202", missing.Status = 202 AndAlso State(9999).Events = 0, missing)

            InsertFixture(1004, 1)
            Execute("ALTER TABLE paypal_checkout_transazioni MODIFY Importo varchar(30) NOT NULL")
            Execute("UPDATE paypal_checkout_transazioni SET Importo='BROKEN' WHERE DocumentiId=1004")
            fakeBefore = WebhookFakeTransport.TotalCalls
            Dim mappingFailure As WebhookReply
            Try
                mappingFailure = Post(CaptureEvent("EVENT-LAB-MAPPING", 1004, "COMPLETED"))
            Finally
                Execute("UPDATE paypal_checkout_transazioni SET Importo='12.34' WHERE DocumentiId=1004")
                Execute("ALTER TABLE paypal_checkout_transazioni MODIFY Importo decimal(15,2) NOT NULL")
            End Try
            Check("partial_mapping_503", mappingFailure.Status = 503 AndAlso State(1004).Events = 0 AndAlso
                  State(1004).Paid = 0 AndAlso WebhookFakeTransport.TotalCalls = fakeBefore, mappingFailure)

            InsertFixture(1005, 1)
            Dim approved As WebhookReply = Post(ApprovedEvent("EVENT-LAB-APPROVED", 1005))
            Check("approved_without_browser_return", approved.Status = 200 AndAlso State(1005).Paid = 1 AndAlso
                  State(1005).Events = 1 AndAlso WebhookFakeTransport.LastCaptureRequestId = "CAPTURE-LAB-1005", approved)
            Dim priorCaptures As Integer = WebhookFakeTransport.CaptureCalls
            Dim approvedReplay As WebhookReply = Post(ApprovedEvent("EVENT-LAB-APPROVED", 1005))
            Check("approved_replay_no_second_capture", approvedReplay.Status = 200 AndAlso State(1005).Events = 1 AndAlso
                  State(1005).Paid = 1 AndAlso WebhookFakeTransport.CaptureCalls = priorCaptures, approvedReplay)

            InsertFixture(1006, 1)
            Dim pending As WebhookReply = Post(CaptureEvent("EVENT-LAB-PENDING", 1006, "PENDING"))
            Check("capture_pending", pending.Status = 200 AndAlso State(1006).TransactionState = "PENDING" AndAlso
                  State(1006).Paid = 0 AndAlso State(1006).Events = 1, pending)
            Dim laterCompleted As WebhookReply = Post(CaptureEvent("EVENT-LAB-COMPLETE-LATER", 1006, "COMPLETED"))
            Check("pending_then_completed", laterCompleted.Status = 200 AndAlso State(1006).TransactionState = "COMPLETED" AndAlso
                  State(1006).Paid = 1 AndAlso State(1006).Events = 2, laterCompleted)
            Dim lateDenied As WebhookReply = Post(CaptureEvent("EVENT-LAB-LATE-DENIED", 1006, "DENIED"))
            Check("late_denied_monotonic", lateDenied.Status = 200 AndAlso State(1006).TransactionState = "COMPLETED" AndAlso
                  State(1006).Paid = 1 AndAlso State(1006).Events = 3, lateDenied)
            Dim paidBeforeReversal As WebhookLabState = State(1006)
            Dim captureBeforeReversal As String = PayPalCheckoutRepository.LoadTransactionForDocument(1006).PayPalCaptureId
            priorCaptures = WebhookFakeTransport.CaptureCalls
            Dim lateReversed As WebhookReply = Post(ReversedEvent("EVENT-LAB-LATE-REVERSED", 1006))
            Dim paidAfterReversal As WebhookLabState = State(1006)
            Check("late_reversal_preserves_completed", lateReversed.Status = 200 AndAlso
                  paidBeforeReversal.Paid = 1 AndAlso paidBeforeReversal.PaymentState = 2 AndAlso
                  paidBeforeReversal.DocumentMarker = PayPalPaymentState.BuildCaptureMarker("CAPTURE-LAB-1006") AndAlso
                  captureBeforeReversal = "CAPTURE-LAB-1006" AndAlso
                  paidAfterReversal.Paid = paidBeforeReversal.Paid AndAlso
                  paidAfterReversal.PaymentState = paidBeforeReversal.PaymentState AndAlso
                  paidAfterReversal.DocumentMarker = paidBeforeReversal.DocumentMarker AndAlso
                  paidAfterReversal.TransactionState = "COMPLETED" AndAlso paidAfterReversal.Events = 3 AndAlso
                  PayPalCheckoutRepository.LoadTransactionForDocument(1006).PayPalCaptureId = captureBeforeReversal AndAlso
                  WebhookFakeTransport.CaptureCalls = priorCaptures, lateReversed)

            InsertFixture(1007, 1)
            Dim denied As WebhookReply = Post(CaptureEvent("EVENT-LAB-DENIED", 1007, "DENIED"))
            Check("capture_denied", denied.Status = 200 AndAlso State(1007).TransactionState = "DECLINED" AndAlso
                  State(1007).Paid = 0 AndAlso State(1007).Events = 1, denied)
            InsertFixture(1008, 1)
            priorCaptures = WebhookFakeTransport.CaptureCalls
            Dim reversed As WebhookReply = Post(ReversedEvent("EVENT-LAB-REVERSED", 1008))
            Dim reversedState As WebhookLabState = State(1008)
            Check("approval_reversed_without_capture_id", reversed.Status = 200 AndAlso
                  reversedState.TransactionState = "FAILED" AndAlso reversedState.Paid = 0 AndAlso
                  reversedState.PaymentState = 3 AndAlso reversedState.Events = 1 AndAlso
                  reversedState.DocumentMarker = PayPalPaymentState.BuildOrderMarker("ORDER-LAB-1008") AndAlso
                  EventCaptureIdIsNull("EVENT-LAB-REVERSED") AndAlso TransactionCaptureIdIsNull(1008) AndAlso
                  ReversalFixtureRowsUnchanged(1008) AndAlso
                  WebhookFakeTransport.CaptureCalls = priorCaptures, reversed)
            Dim reversedDuplicate As WebhookReply = Post(ReversedEvent("EVENT-LAB-REVERSED", 1008))
            Check("approval_reversed_duplicate_idempotent", reversedDuplicate.Status = 200 AndAlso
                  State(1008).Events = 1 AndAlso State(1008).TransactionState = "FAILED" AndAlso
                  State(1008).Paid = 0 AndAlso WebhookFakeTransport.CaptureCalls = priorCaptures,
                  reversedDuplicate)

            InsertFixture(1023, 1)
            Dim withoutCapture As IDictionary(Of String, Object) =
                CType(_serializer.DeserializeObject(CaptureEvent("EVENT-LAB-MISSING-CAPTURE-ID", 1023, "COMPLETED")), IDictionary(Of String, Object))
            CType(withoutCapture("resource"), IDictionary(Of String, Object)).Remove("id")
            priorCaptures = WebhookFakeTransport.CaptureCalls
            Dim missingCaptureId As WebhookReply = Post(_serializer.Serialize(withoutCapture))
            Check("completed_without_capture_id_rejected", missingCaptureId.Status = 409 AndAlso
                  State(1023).Paid = 0 AndAlso State(1023).Events = 0 AndAlso
                  State(1023).TransactionState = "CREATED" AndAlso TransactionCaptureIdIsNull(1023) AndAlso
                  WebhookFakeTransport.CaptureCalls = priorCaptures, missingCaptureId)

            InsertFixture(1009, 1)
            Dim wrongAmount As WebhookReply = Post(CaptureEvent("EVENT-LAB-WRONG-AMOUNT", 1009, "COMPLETED", "99.99"))
            Check("amount_mismatch", wrongAmount.Status = 409 AndAlso State(1009).Events = 0 AndAlso State(1009).Paid = 0,
                  wrongAmount)
            Dim wrongCurrency As WebhookReply = Post(CaptureEvent("EVENT-LAB-WRONG-CURRENCY", 1009, "COMPLETED", "12.34", "USD"))
            Check("currency_mismatch", wrongCurrency.Status = 409 AndAlso State(1009).Events = 0 AndAlso State(1009).Paid = 0,
                  wrongCurrency)
            Dim wrongMerchant As WebhookReply = Post(CaptureEvent("EVENT-LAB-WRONG-MERCHANT", 1009, "COMPLETED", "12.34", "EUR", "WRONG"))
            Check("merchant_mismatch", wrongMerchant.Status = 409 AndAlso State(1009).Events = 0 AndAlso State(1009).Paid = 0,
                  wrongMerchant)
            Dim wrongPayee As WebhookReply = Post(CaptureEvent("EVENT-LAB-WRONG-PAYEE", 1009, "COMPLETED", "12.34", "EUR", Nothing, "wrong@example.invalid"))
            Check("payee_mismatch", wrongPayee.Status = 409 AndAlso State(1009).Events = 0 AndAlso State(1009).Paid = 0,
                  wrongPayee)

            InsertFixture(1010, 1)
            Dim badSignature As WebhookReply = Post(CaptureEvent("EVENT-LAB-BAD-SIG", 1010, "COMPLETED"), signature:="LAB_BAD")
            Check("signature_failure", badSignature.Status = 400 AndAlso State(1010).Events = 0 AndAlso State(1010).Paid = 0,
                  badSignature)
            Dim noSignature As WebhookReply = Post(CaptureEvent("EVENT-LAB-NO-HEADERS", 1010, "COMPLETED"), signature:=Nothing)
            Check("missing_signature_headers", noSignature.Status = 400 AndAlso State(1010).Events = 0 AndAlso State(1010).Paid = 0,
                  noSignature)
            fakeBefore = WebhookFakeTransport.TotalCalls
            Dim badJson As WebhookReply = Post("{not-json")
            Check("malformed_json", badJson.Status = 400 AndAlso WebhookFakeTransport.TotalCalls = fakeBefore AndAlso
                  State(1010).Events = 0, badJson)

            Dim ingressEvent As String = CaptureEvent("EVENT-LAB-INGRESS", 1010, "COMPLETED")
            fakeBefore = WebhookFakeTransport.TotalCalls
            Dim insecure As WebhookReply = Post(ingressEvent, secure:=False)
            Check("http_ingress_pretransport", insecure.Status = 403 AndAlso WebhookFakeTransport.TotalCalls = fakeBefore, insecure)
            Dim localhost As WebhookReply = Post(ingressEvent, host:="localhost", remoteAddress:="127.0.0.1")
            Check("localhost_ingress_pretransport", localhost.Status = 403 AndAlso WebhookFakeTransport.TotalCalls = fakeBefore, localhost)
            Dim unknownHost As WebhookReply = Post(ingressEvent, host:="unlisted.invalid")
            Check("unknown_host_pretransport", unknownHost.Status = 403 AndAlso WebhookFakeTransport.TotalCalls = fakeBefore AndAlso
                  State(1010).Events = 0, unknownHost)

            Dim sharedIngress As WebhookReply = Post(CaptureEvent("EVENT-LAB-SHARED", 2001, "COMPLETED"), host:="store-a.invalid")
            Check("shared_webhook_tenant_b_on_host_a", sharedIngress.Status = 200 AndAlso State(2001).Paid = 1 AndAlso
                  State(2001).Events = 1 AndAlso State(1010).Paid = 0, sharedIngress)
            InsertFixture(2002, 2)
            Dim hostB As WebhookReply = Post(CaptureEvent("EVENT-LAB-HOST-B", 2002, "COMPLETED"), host:="store-b.invalid")
            Check("tenant_b_ingress", hostB.Status = 200 AndAlso State(2002).Paid = 1 AndAlso State(2002).Events = 1,
                  hostB)

            Dim crossOrder As String = CaptureEvent("EVENT-LAB-CROSS-ORDER", 1009, "COMPLETED").Replace(
                "ORDER-LAB-1009", "ORDER-LAB-2001")
            Dim crossReply As WebhookReply = Post(crossOrder)
            Check("order_tenant_mismatch", crossReply.Status = 409 AndAlso State(1009).Paid = 0 AndAlso
                  State(1009).Events = 0 AndAlso State(2001).Events = 1, crossReply)

            InsertFixture(1014, 1)
            Execute("UPDATE paypal_checkout_transazioni SET CurrentSlot=NULL WHERE DocumentiId=1014")
            priorCaptures = WebhookFakeTransport.CaptureCalls
            Dim historic As WebhookReply = Post(ApprovedEvent("EVENT-LAB-HISTORIC", 1014))
            Check("historic_attempt_no_new_capture", historic.Status = 200 AndAlso State(1014).Paid = 0 AndAlso
                  State(1014).Events = 0 AndAlso WebhookFakeTransport.CaptureCalls = priorCaptures, historic)

            InsertFixture(1015, 1)
            Dim verifyRetryEvent As String = CaptureEvent("EVENT-LAB-VERIFY-RETRY", 1015, "COMPLETED")
            WebhookFakeTransport.VerifyTransportFailure = True
            Dim verifyUnavailable As WebhookReply = Post(verifyRetryEvent)
            WebhookFakeTransport.VerifyTransportFailure = False
            Observe("transient_verify_no_false_success", verifyUnavailable.Status = 400 AndAlso State(1015).Events = 0 AndAlso
                    State(1015).Paid = 0, verifyUnavailable)
            Dim verifyRecovered As WebhookReply = Post(verifyRetryEvent)
            Check("transient_verify_same_event_recovered", verifyRecovered.Status = 200 AndAlso State(1015).Events = 1 AndAlso
                  State(1015).Paid = 1, verifyRecovered)

            InsertFixture(1016, 1)
            Dim oauthRetryEvent As String = CaptureEvent("EVENT-LAB-OAUTH-RETRY", 1016, "COMPLETED")
            WebhookFakeTransport.OAuthFailure = True
            Dim oauthUnavailable As WebhookReply = Post(oauthRetryEvent)
            WebhookFakeTransport.OAuthFailure = False
            Observe("transient_oauth_no_false_success", oauthUnavailable.Status = 400 AndAlso State(1016).Events = 0 AndAlso
                    State(1016).Paid = 0, oauthUnavailable)
            Dim oauthRecovered As WebhookReply = Post(oauthRetryEvent)
            Check("transient_oauth_same_event_recovered", oauthRecovered.Status = 200 AndAlso State(1016).Events = 1 AndAlso
                  State(1016).Paid = 1, oauthRecovered)

            InsertFixture(1017, 1)
            Dim getRetryEvent As String = ApprovedEvent("EVENT-LAB-GET-RETRY", 1017)
            WebhookFakeTransport.GetFailure = True
            Dim getUnavailable As WebhookReply = Post(getRetryEvent)
            WebhookFakeTransport.GetFailure = False
            Observe("transient_get_no_false_success", getUnavailable.Status = 409 AndAlso State(1017).Events = 0 AndAlso
                    State(1017).Paid = 0, getUnavailable)
            Dim getRecovered As WebhookReply = Post(getRetryEvent)
            Check("transient_get_same_event_recovered", getRecovered.Status = 200 AndAlso State(1017).Events = 1 AndAlso
                  State(1017).Paid = 1, getRecovered)

            InsertFixture(1018, 1)
            Dim captureRetryEvent As String = ApprovedEvent("EVENT-LAB-CAPTURE-RETRY", 1018)
            WebhookFakeTransport.CaptureFailure = True
            Dim captureUnavailable As WebhookReply = Post(captureRetryEvent)
            WebhookFakeTransport.CaptureFailure = False
            Observe("transient_capture_no_false_success", captureUnavailable.Status = 409 AndAlso
                    State(1018).TransactionState = "CAPTURING" AndAlso State(1018).Events = 0 AndAlso State(1018).Paid = 0,
                    captureUnavailable)
            Dim captureRecovered As WebhookReply = Post(captureRetryEvent)
            Check("transient_capture_same_request_recovered", captureRecovered.Status = 200 AndAlso
                  State(1018).TransactionState = "COMPLETED" AndAlso State(1018).Events = 1 AndAlso State(1018).Paid = 1 AndAlso
                  WebhookFakeTransport.LastCaptureRequestId = "CAPTURE-LAB-1018", captureRecovered)

            Dim seeded As WebhookReply = GetPage("seed.aspx", String.Empty, String.Empty)
            Observe("return_session_seed", seeded.Status = 200 AndAlso Not String.IsNullOrWhiteSpace(seeded.SetCookie), seeded)
            If seeded.Status = 200 AndAlso Not String.IsNullOrWhiteSpace(seeded.SetCookie) Then
                InsertFixture(1019, 1)
                Dim sessionCookie As String = seeded.SetCookie.Split(";"c)(0)
                Dim browserReturn As WebhookReply = GetPage("paypalreturn.aspx",
                    "id=1019&action=return&token=ORDER-LAB-1019", sessionCookie)
                Observe("actual_return_page_capture", browserReturn.Status = 302 AndAlso
                        browserReturn.Location.Contains("payreturn=ok") AndAlso State(1019).Paid = 1 AndAlso
                        State(1019).TransactionState = "COMPLETED", browserReturn)

                InsertFixture(1020, 1)
                Dim captureCountBefore As Integer = WebhookFakeTransport.CaptureCalls
                Dim logicalBefore As Integer = WebhookFakeTransport.LogicalCaptureCount()
                Dim gate As New ManualResetEvent(False)
                Dim competingWebhook As Task(Of WebhookReply) = Task.Factory.StartNew(
                    Function()
                        gate.WaitOne()
                        Return Post(ApprovedEvent("EVENT-LAB-CONCURRENT", 1020))
                    End Function)
                Dim competingReturn As Task(Of WebhookReply) = Task.Factory.StartNew(
                    Function()
                        gate.WaitOne()
                        Return GetPage("paypalreturn.aspx", "id=1020&action=return&token=ORDER-LAB-1020", sessionCookie)
                    End Function)
                gate.Set()
                Task.WaitAll(competingWebhook, competingReturn)
                Dim concurrentPaid As WebhookLabState = State(1020)
                _concurrentRawCaptureCalls = WebhookFakeTransport.CaptureCalls - captureCountBefore
                Observe("approved_webhook_return_concurrent", competingWebhook.Result.Status = 200 AndAlso
                        competingReturn.Result.Status = 302 AndAlso competingReturn.Result.Location.Contains("payreturn=ok") AndAlso
                        concurrentPaid.Paid = 1 AndAlso concurrentPaid.TransactionState = "COMPLETED" AndAlso
                        concurrentPaid.Events = 1 AndAlso Not WebhookFakeTransport.CaptureRequestConflict AndAlso
                        _concurrentRawCaptureCalls >= 1 AndAlso _concurrentRawCaptureCalls <= 2 AndAlso
                        WebhookFakeTransport.LogicalCaptureCount() - logicalBefore = 1,
                        competingWebhook.Result)
            End If

            If seeded.Status = 200 AndAlso Not String.IsNullOrWhiteSpace(seeded.SetCookie) Then
                VerifyCaptureRace(seeded.SetCookie.Split(";"c)(0))
            End If

            InsertFixture(1021, 1)
            Execute("UPDATE paypal_checkout_transazioni SET CurrentSlot=NULL WHERE DocumentiId=1021")
            Execute("INSERT INTO paypal_checkout_transazioni (Id,DocumentiId,TentativoNo,CurrentSlot,AziendeId,PagamentiTipoId,PayPalAccountId,PayPalOrderId,Stato,Importo,Valuta,PayeeEmail,MerchantId,CreateRequestId,CaptureRequestId) VALUES (3021,1021,2,1,1,19,1,'ORDER-CURRENT-1021','CREATED',12.34,'EUR','a@example.invalid','MERCHANT_A','CREATE-CURRENT-1021','CAPTURE-CURRENT-1021')")
            Dim oldCapture As WebhookReply = Post(CaptureEvent("EVENT-LAB-OLD-COMPLETED", 1021, "COMPLETED"))
            Dim currentTx As PayPalCheckoutTransactionInfo = PayPalCheckoutRepository.LoadTransactionForDocument(1021)
            Observe("historic_completed_reconciles_once", oldCapture.Status = 200 AndAlso State(1021).Paid = 1 AndAlso
                    State(1021).Events = 1 AndAlso TransactionState(1021) = "COMPLETED" AndAlso
                    TransactionState(3021) = "CREATED" AndAlso Not PayPalCheckoutRepository.TryBeginCapture(currentTx), oldCapture)

            InsertFixture(1022, 1)
            Dim applyRetryEvent As String = CaptureEvent("EVENT-LAB-APPLY-RETRY", 1022, "COMPLETED")
            Execute("RENAME TABLE paypal_checkout_eventi TO paypal_checkout_eventi_hold")
            Dim applyUnavailable As WebhookReply
            Try
                applyUnavailable = Post(applyRetryEvent)
            Finally
                Execute("RENAME TABLE paypal_checkout_eventi_hold TO paypal_checkout_eventi")
            End Try
            Observe("transient_apply_no_false_success", applyUnavailable.Status = 500 AndAlso State(1022).Paid = 0 AndAlso
                    State(1022).Events = 0 AndAlso State(1022).TransactionState = "CREATED", applyUnavailable)
            Dim applyRecovered As WebhookReply = Post(applyRetryEvent)
            Check("transient_apply_same_event_recovered", applyRecovered.Status = 200 AndAlso State(1022).Paid = 1 AndAlso
                  State(1022).Events = 1 AndAlso State(1022).TransactionState = "COMPLETED", applyRecovered)
            VerifyCaptureEventsAgainstOrder()
            Return String.Join(Environment.NewLine, _lines.ToArray()) & Environment.NewLine &
                "WEBHOOK_FLOW_TOTAL=" & _lines.Count.ToString(CultureInfo.InvariantCulture) & Environment.NewLine &
                "WEBHOOK_FLOW_FAILED_COUNT=" & _failures.ToString(CultureInfo.InvariantCulture) & Environment.NewLine &
                "CONCURRENT_RAW_CAPTURE_CALLS=" & _concurrentRawCaptureCalls.ToString(CultureInfo.InvariantCulture) & Environment.NewLine &
                "WEBHOOK_SIGNATURE_BOUNDARY=FAKE_HTTP"
        Finally
            PayPalOrdersV2Client.WebhookHarnessTransportFactory = Nothing
            DropLabDatabase()
        End Try
    End Function

    ' PAYPAL-WEBHOOK-CAPTURE-EVENT-1A: l'evento senza payee si riconcilia solo rileggendo l'ordine su PayPal.
    Private Sub VerifyCaptureEventsAgainstOrder()
        InsertFixture(1030, 1)
        Dim reads As Integer = WebhookFakeTransport.GetCalls
        Dim captures As Integer = WebhookFakeTransport.CaptureCalls
        Dim official As WebhookReply = Post(OfficialEvent("EVENT-W-OFFICIAL", 1030, "COMPLETED"))
        Observe("official_event_without_payee_reconciles", official.Status = 200 AndAlso State(1030).Paid = 1 AndAlso
                State(1030).TransactionState = "COMPLETED" AndAlso State(1030).Events = 1 AndAlso
                State(1030).DocumentMarker = PayPalPaymentState.BuildCaptureMarker("CAPTURE-LAB-1030") AndAlso
                WebhookFakeTransport.GetCalls = reads + 1 AndAlso WebhookFakeTransport.CaptureCalls = captures, official)

        InsertFixture(1031, 1)
        reads = WebhookFakeTransport.GetCalls
        Dim amount As WebhookReply = Post(OfficialEvent("EVENT-W-AMOUNT", 1031, "COMPLETED", "99.99"))
        Observe("official_event_wrong_amount_refused", amount.Status = 409 AndAlso NothingApplied(1031) AndAlso
                WebhookFakeTransport.GetCalls = reads, amount)

        InsertFixture(1032, 1)
        Remote(1032).CaptureId = "CAPTURE-OTHER-1032"
        Dim otherCapture As WebhookReply = Post(OfficialEvent("EVENT-W-CAPTURE-ID", 1032, "COMPLETED"))
        Observe("order_with_other_capture_refused", otherCapture.Status = 409 AndAlso NothingApplied(1032), otherCapture)

        InsertFixture(1033, 1)
        Remote(1033).Payee = "wrong@example.invalid"
        Dim otherPayee As WebhookReply = Post(OfficialEvent("EVENT-W-PAYEE", 1033, "COMPLETED"))
        Observe("order_with_other_payee_refused", otherPayee.Status = 409 AndAlso NothingApplied(1033), otherPayee)

        InsertFixture(1034, 1)
        Remote(1034).Merchant = "MERCHANT_B"
        Dim otherMerchant As WebhookReply = Post(OfficialEvent("EVENT-W-MERCHANT", 1034, "COMPLETED"))
        Observe("order_with_other_merchant_refused", otherMerchant.Status = 409 AndAlso NothingApplied(1034), otherMerchant)

        InsertFixture(1035, 1)
        Remote(1035).CustomId = "KS-DOC-2-1035"
        Dim otherTenant As WebhookReply = Post(OfficialEvent("EVENT-W-TENANT", 1035, "COMPLETED"))
        Observe("order_of_other_company_refused", otherTenant.Status = 409 AndAlso NothingApplied(1035), otherTenant)

        InsertFixture(1036, 1)
        Dim readRetry As String = OfficialEvent("EVENT-W-GET-RETRY", 1036, "COMPLETED")
        WebhookFakeTransport.GetFailure = True
        Dim unread As WebhookReply = Post(readRetry)
        WebhookFakeTransport.GetFailure = False
        Observe("order_unreadable_is_retried", unread.Status = 503 AndAlso NothingApplied(1036), unread)
        Dim read As WebhookReply = Post(readRetry)
        Observe("order_unreadable_then_reconciled", read.Status = 200 AndAlso State(1036).Paid = 1 AndAlso State(1036).Events = 1, read)

        InsertFixture(1037, 1)
        Remote(1037).CaptureStatus = "PENDING"
        Dim early As String = OfficialEvent("EVENT-W-BEHIND", 1037, "COMPLETED")
        Dim behind As WebhookReply = Post(early)
        Observe("completed_event_with_pending_order_is_retried", behind.Status = 503 AndAlso NothingApplied(1037), behind)
        Remote(1037)
        Dim caughtUp As WebhookReply = Post(early)
        Observe("completed_event_applied_when_order_catches_up", caughtUp.Status = 200 AndAlso State(1037).Paid = 1 AndAlso
                State(1037).Events = 1, caughtUp)

        InsertFixture(1038, 1)
        Remote(1038).CaptureStatus = "PENDING"
        Dim deniedEarly As WebhookReply = Post(OfficialEvent("EVENT-W-DENIED-BEHIND", 1038, "DENIED"))
        Observe("denied_event_with_pending_order_is_retried", deniedEarly.Status = 503 AndAlso NothingApplied(1038), deniedEarly)

        InsertFixture(1039, 1)
        Remote(1039)
        Dim late As WebhookReply = Post(OfficialEvent("EVENT-W-LATE-PENDING", 1039, "PENDING"))
        Observe("pending_event_takes_completed_order", late.Status = 200 AndAlso State(1039).Paid = 1 AndAlso
                State(1039).TransactionState = "COMPLETED", late)

        InsertFixture(1040, 1)
        Dim declined As WebhookReply = Post(OfficialEvent("EVENT-W-DECLINED", 1040, "DENIED"))
        Observe("denied_event_takes_declined_order", declined.Status = 200 AndAlso State(1040).Paid = 0 AndAlso
                State(1040).PaymentState = 3 AndAlso State(1040).TransactionState = "DECLINED", declined)

        InsertFixture(1041, 1)
        Remote(1041).CaptureStatus = Nothing
        Dim invisible As WebhookReply = Post(OfficialEvent("EVENT-W-NO-CAPTURE", 1041, "COMPLETED"))
        Observe("completed_order_without_capture_is_retried", invisible.Status = 503 AndAlso NothingApplied(1041), invisible)

        InsertFixture(1042, 1)
        Dim approvedOnly As WebhookRemoteOrder = Remote(1042)
        approvedOnly.CaptureStatus = Nothing
        approvedOnly.OrderStatus = "APPROVED"
        Dim notYet As WebhookReply = Post(OfficialEvent("EVENT-W-APPROVED-ONLY", 1042, "COMPLETED"))
        Observe("approved_order_without_capture_is_retried", notYet.Status = 503 AndAlso NothingApplied(1042), notYet)

        InsertFixture(1043, 1)
        Remote(1043).CaptureStatus = "REFUNDED"
        Dim refunded As WebhookReply = Post(OfficialEvent("EVENT-W-REFUNDED", 1043, "COMPLETED"))
        Observe("refunded_capture_is_not_applied", refunded.Status = 409 AndAlso NothingApplied(1043), refunded)

        InsertFixture(1044, 1)
        Remote(1044).Intent = "AUTHORIZE"
        Dim authorizeOrder As WebhookReply = Post(OfficialEvent("EVENT-W-INTENT", 1044, "COMPLETED"))
        Observe("authorize_order_without_attempt_refused", authorizeOrder.Status = 409 AndAlso NothingApplied(1044), authorizeOrder)

        VerifyPayFirstCaptureEvents()
    End Sub

    ' PAYPAL-WEBHOOK-CAPTURE-PAYFIRST-1A: ordine con tentativo (intent AUTHORIZE). Stessa rilettura, validatore AUTHORIZE, documento prima del tentativo, e-mail non persa.
    Private Sub VerifyPayFirstCaptureEvents()
        InsertPayFirst(1045, "CAPTURING")
        PayFirstRemote(1045)
        Dim reads As Integer = WebhookFakeTransport.GetCalls
        Dim captures As Integer = WebhookFakeTransport.CaptureCalls
        Dim authCaptures As Integer = WebhookFakeTransport.AuthorizationCaptureCalls
        Dim voids As Integer = WebhookFakeTransport.VoidCalls
        Dim payFirstEvent As String = OfficialEvent("EVENT-PF-OFFICIAL", 1045, "COMPLETED")
        Dim official As WebhookReply = Post(payFirstEvent)
        Observe("pay_first_official_event_reconciles", official.Status = 200 AndAlso State(1045).Paid = 1 AndAlso
                State(1045).TransactionState = "COMPLETED" AndAlso State(1045).Events = 1 AndAlso
                State(1045).DocumentMarker = PayPalPaymentState.BuildCaptureMarker("CAPTURE-LAB-1045") AndAlso
                AttemptText(1045, "Stato") = "COMPLETED" AndAlso AttemptText(1045, "PayPalCaptureId") = "CAPTURE-LAB-1045" AndAlso
                WebhookFakeTransport.GetCalls = reads + 1 AndAlso WebhookFakeTransport.CaptureCalls = captures AndAlso
                WebhookFakeTransport.AuthorizationCaptureCalls = authCaptures AndAlso WebhookFakeTransport.VoidCalls = voids, official)
        Dim replay As WebhookReply = Post(payFirstEvent)
        Observe("pay_first_event_replay_idempotent", replay.Status = 200 AndAlso State(1045).Events = 1 AndAlso
                State(1045).Paid = 1 AndAlso AttemptText(1045, "Stato") = "COMPLETED", replay)
        Observe("pay_first_email_sent_once_by_webhook", Mails(1045) = 1 AndAlso Not ClaimEmail(1045, 1), replay)

        ' Rifiuti: nulla si scrive, ne sul documento ne sul tentativo.
        InsertPayFirst(1046, "CAPTURING")
        reads = WebhookFakeTransport.GetCalls
        Dim eventAmount As WebhookReply = Post(OfficialEvent("EVENT-PF-EVENT-AMOUNT", 1046, "COMPLETED", "99.99"))
        Observe("pay_first_event_wrong_amount_refused", eventAmount.Status = 409 AndAlso Untouched(1046) AndAlso WebhookFakeTransport.GetCalls = reads, eventAmount)
        RefusedOrder("amount", 1047, Sub(o) o.OrderAmount = "99.99")
        RefusedOrder("payee", 1048, Sub(o) o.Payee = "wrong@example.invalid")
        RefusedOrder("merchant", 1049, Sub(o) o.Merchant = "MERCHANT_B")
        RefusedOrder("company", 1050, Sub(o) o.CustomId = "KS-ATT-2-" & AttemptId(1050))
        RefusedOrder("invoice", 1051, Sub(o) o.InvoiceId = "KS-AINV-1-9999")
        RefusedOrder("authorization_id", 1052, Sub(o) o.AuthorizationId = "AUTH-OTHER-1052")
        RefusedOrder("capture_id", 1053, Sub(o) o.CaptureId = "CAPTURE-OTHER-1053")
        RefusedOrder("intent", 1054, Sub(o) o.Intent = "CAPTURE")
        RefusedOrder("refunded", 1055, Sub(o) o.CaptureStatus = "REFUNDED")
        InsertPayFirst(1056, "CAPTURING")
        PayFirstRemote(1056)
        Execute("UPDATE paypal_checkout_tentativi SET PayPalAccountId=2 WHERE Id=" & AttemptId(1056))
        Dim rowMismatch As WebhookReply = Post(OfficialEvent("EVENT-PF-ROW", 1056, "COMPLETED"))
        Observe("pay_first_attempt_not_matching_row_refused", rowMismatch.Status = 409 AndAlso Untouched(1056), rowMismatch)

        InsertPayFirst(1057, "CAPTURING")
        Dim unreadEvent As String = OfficialEvent("EVENT-PF-GET", 1057, "COMPLETED")
        WebhookFakeTransport.GetFailure = True
        Dim unread As WebhookReply = Post(unreadEvent)
        WebhookFakeTransport.GetFailure = False
        Observe("pay_first_order_unreadable_is_retried", unread.Status = 503 AndAlso Untouched(1057), unread)

        InsertPayFirst(1058, "CAPTURING")
        PayFirstRemote(1058).CaptureStatus = "PENDING"
        Dim behind As WebhookReply = Post(OfficialEvent("EVENT-PF-BEHIND", 1058, "COMPLETED"))
        Observe("pay_first_order_behind_is_retried", behind.Status = 503 AndAlso Untouched(1058), behind)
        PayFirstRemote(1058).CaptureStatus = Nothing
        Dim invisible As WebhookReply = Post(OfficialEvent("EVENT-PF-NO-CAPTURE", 1058, "COMPLETED"))
        Observe("pay_first_capture_not_visible_is_retried", invisible.Status = 503 AndAlso Untouched(1058), invisible)

        InsertPayFirst(1059, "CAPTURING")
        PayFirstRemote(1059).CaptureStatus = "PENDING"
        Dim pending As WebhookReply = Post(OfficialEvent("EVENT-PF-PENDING", 1059, "PENDING"))
        Observe("pay_first_pending_keeps_attempt_open", pending.Status = 200 AndAlso State(1059).Paid = 0 AndAlso
                State(1059).TransactionState = "PENDING" AndAlso AttemptText(1059, "Stato") = "CAPTURING" AndAlso Mails(1059) = 0 AndAlso Not ClaimEmail(1059, 1), pending)
        PayFirstRemote(1059)
        Dim later As WebhookReply = Post(OfficialEvent("EVENT-PF-PENDING-DONE", 1059, "COMPLETED"))
        Observe("pay_first_pending_then_completed", later.Status = 200 AndAlso State(1059).Paid = 1 AndAlso AttemptText(1059, "Stato") = "COMPLETED" AndAlso Mails(1059) = 1, later)

        InsertPayFirst(1060, "CAPTURING")
        PayFirstRemote(1060).CaptureStatus = "DECLINED"
        voids = WebhookFakeTransport.VoidCalls
        Dim denied As WebhookReply = Post(OfficialEvent("EVENT-PF-DENIED", 1060, "DENIED"))
        Observe("pay_first_denied_marks_refused", denied.Status = 200 AndAlso State(1060).Paid = 0 AndAlso State(1060).PaymentState = 3 AndAlso
                State(1060).TransactionState = "DECLINED" AndAlso AttemptText(1060, "Stato") = "CAPTURE_REFUSED" AndAlso
                WebhookFakeTransport.VoidCalls = voids, denied)

        ' Il tentativo si allinea solo dopo il documento pagato.
        InsertPayFirst(1061, "CAPTURING")
        PayFirstRemote(1061)
        Dim applyEvent As String = OfficialEvent("EVENT-PF-APPLY", 1061, "COMPLETED")
        Execute("RENAME TABLE paypal_checkout_eventi TO paypal_checkout_eventi_hold")
        Dim notApplied As WebhookReply
        Try
            notApplied = Post(applyEvent)
        Finally
            Execute("RENAME TABLE paypal_checkout_eventi_hold TO paypal_checkout_eventi")
        End Try
        Observe("pay_first_attempt_waits_for_document", notApplied.Status = 500 AndAlso State(1061).Paid = 0 AndAlso
                AttemptText(1061, "Stato") = "CAPTURING", notApplied)

        InsertPayFirst(1062, "CAPTURING")
        PayFirstRemote(1062)
        Execute("INSERT INTO paypal_checkout_eventi (EventId,TransazioniId,EventType,Stato) VALUES ('EVENT-PF-SEEN',1,'WEBHOOK','PENDING')")
        Dim seen As WebhookReply = Post(OfficialEvent("EVENT-PF-SEEN", 1062, "COMPLETED"))
        Observe("pay_first_unpaid_document_never_aligns", seen.Status = 500 AndAlso State(1062).Paid = 0 AndAlso
                AttemptText(1062, "Stato") = "CAPTURING", seen)

        InsertPayFirst(1063, "CAPTURING")
        PayFirstRemote(1063)
        Dim alignEvent As String = OfficialEvent("EVENT-PF-ALIGN", 1063, "COMPLETED")
        Execute("CREATE TRIGGER lab_block_attempt BEFORE UPDATE ON paypal_checkout_tentativi FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='LAB'")
        Dim unaligned As WebhookReply
        Try
            unaligned = Post(alignEvent)
        Finally
            Execute("DROP TRIGGER lab_block_attempt")
        End Try
        Observe("pay_first_alignment_failure_is_retried", unaligned.Status = 500 AndAlso State(1063).Paid = 1 AndAlso
                AttemptText(1063, "Stato") = "CAPTURING", unaligned)
        Dim aligned As WebhookReply = Post(alignEvent)
        Observe("pay_first_alignment_done_on_redelivery", aligned.Status = 200 AndAlso AttemptText(1063, "Stato") = "COMPLETED" AndAlso Mails(1063) = 1, aligned)

        ' Il webhook arriva mentre la conclusione sta incassando: la conclusione non fa la transizione ma prende la e-mail.
        InsertPayFirst(1064, "DOC_COMMITTED")
        PayFirstRemote(1064)
        authCaptures = WebhookFakeTransport.AuthorizationCaptureCalls
        voids = WebhookFakeTransport.VoidCalls
        Dim during As WebhookReply = Nothing
        WebhookFakeTransport.DuringAuthorizationCapture =
            Sub()
                Dim body As String = OfficialEvent("EVENT-PF-DURING", 1064, "COMPLETED")
                Dim posted As Task(Of WebhookReply) = Task.Factory.StartNew(Function() Post(body))
                posted.Wait()
                during = posted.Result
            End Sub
        Dim early As PayFirstFinishResult = RunFinish(1064)
        WebhookFakeTransport.DuringAuthorizationCapture = Nothing
        Observe("webhook_before_conclusion_keeps_the_email", during IsNot Nothing AndAlso during.Status = 200 AndAlso
                early.Outcome = PayFirstFinishOutcome.Completed AndAlso Not early.FirstCompletion AndAlso State(1064).Paid = 1 AndAlso
                AttemptText(1064, "Stato") = "COMPLETED" AndAlso WebhookFakeTransport.AuthorizationCaptureCalls = authCaptures + 1 AndAlso
                WebhookFakeTransport.VoidCalls = voids AndAlso Mails(1064) = 1 AndAlso Not ClaimEmail(1064, 1), If(during, New WebhookReply()))

        InsertPayFirst(1065, "DOC_COMMITTED")
        PayFirstRemote(1065)
        Dim first As PayFirstFinishResult = RunFinish(1065)
        Dim afterwards As WebhookReply = Post(OfficialEvent("EVENT-PF-AFTER", 1065, "COMPLETED"))
        Observe("conclusion_before_webhook_sends_once", first.Outcome = PayFirstFinishOutcome.Completed AndAlso first.FirstCompletion AndAlso
                afterwards.Status = 200 AndAlso State(1065).Paid = 1 AndAlso AttemptText(1065, "Stato") = "COMPLETED" AndAlso Mails(1065) = 1 AndAlso Not ClaimEmail(1065, 1), afterwards)

        ' Un'altra azienda non puo prendere la e-mail.
        InsertPayFirst(1066, "COMPLETED")
        PaidByAttempt(1066, "'EMAIL_DUE'")
        Observe("email_claim_is_scoped_to_company", Not ClaimEmail(1066, 2) AndAlso ClaimEmail(1066, 1), New WebhookReply())

        ' Gara: la riga PayPal non era ancora leggibile ma il documento del tentativo c'e gia. Non si conclude senza pagarlo.
        InsertPayFirst(1067, "DOC_COMMITTED")
        Execute("DELETE FROM paypal_checkout_transazioni WHERE DocumentiId=1067")
        Dim raced As WebhookReply = Post(OfficialEvent("EVENT-PF-RACE", 1067, "COMPLETED"))
        Observe("orderless_event_never_closes_a_document_attempt", raced.Status = 500 AndAlso State(1067).Paid = 0 AndAlso
                AttemptText(1067, "Stato") = "DOC_COMMITTED", raced)

        ' Senza documento resta l'incasso orfano di prima.
        InsertPayFirst(1068, "AUTHORIZED")
        Execute("DELETE FROM paypal_checkout_transazioni WHERE DocumentiId=1068")
        Execute("UPDATE paypal_checkout_tentativi SET DocumentiId=NULL WHERE Id=" & AttemptId(1068))
        Dim orphan As WebhookReply = Post(OfficialEvent("EVENT-PF-ORPHAN", 1068, "COMPLETED"))
        Observe("orderless_event_without_document_records_orphan", orphan.Status = 200 AndAlso AttemptText(1068, "Stato") = "CAPTURED_ORPHAN", orphan)

        ' Evento in ritardo "PENDING" ma l'ordine riletto e gia incassato: conta cio che si legge.
        InsertPayFirst(1069, "CAPTURING")
        PayFirstRemote(1069)
        Dim stale As WebhookReply = Post(OfficialEvent("EVENT-PF-STALE", 1069, "PENDING"))
        Observe("pay_first_stale_pending_event_uses_read_state", stale.Status = 200 AndAlso State(1069).Paid = 1 AndAlso
                AttemptText(1069, "Stato") = "COMPLETED", stale)

        ' La presa della e-mail vuole il documento pagato con QUEL capture.
        InsertPayFirst(1070, "COMPLETED")
        Execute("UPDATE paypal_checkout_tentativi SET UltimoEsito='WEBHOOK',PayPalCaptureId='CAPTURE-LAB-1070' WHERE Id=" & AttemptId(1070))
        Dim unpaid As Boolean = ClaimEmail(1070, 1)
        Execute("UPDATE documenti SET Pagato=1,IdTransazione='" & PayPalPaymentState.BuildCaptureMarker("CAPTURE-OTHER") & "' WHERE Id=1070")
        Dim otherCapture As Boolean = ClaimEmail(1070, 1)
        Execute("UPDATE documenti SET IdTransazione='" & PayPalPaymentState.BuildCaptureMarker("CAPTURE-LAB-1070") & "' WHERE Id=1070")
        Observe("email_claim_requires_the_paid_document", Not unpaid AndAlso Not otherCapture AndAlso ClaimEmail(1070, 1), New WebhookReply())

        VerifyPayFirstServerEmail()
        VerifyAttemptLookupFailure()
    End Sub

    ' PAYPAL-WEBHOOK-DB-ERROR-1A: un errore del database sulla tabella dei tentativi non e "nessun tentativo". PayPal deve ripetere l'evento (non 2xx)
    ' e la riconsegna, a database tornato, fa il lavoro.
    Private Sub VerifyAttemptLookupFailure()
        ' Incasso su un tentativo senza ordine: tabella dei tentativi illeggibile per tutta la richiesta.
        InsertOrderlessAttempt(1120, "AUTHORIZED")
        Dim orphanEvent As String = OfficialEvent("EVENT-DB-ORPHAN", 1120, "COMPLETED")
        Dim orphanDown As WebhookReply = WithoutAttemptTable(Function() Post(orphanEvent))
        Observe("db_error_orderless_capture_is_retried", orphanDown.Status = 503 AndAlso AttemptText(1120, "Stato") = "AUTHORIZED", orphanDown)
        Dim orphanUp As WebhookReply = Post(orphanEvent)
        Observe("db_error_orderless_capture_recorded_on_redelivery", orphanUp.Status = 200 AndAlso AttemptText(1120, "Stato") = "CAPTURED_ORPHAN", orphanUp)

        ' Annullo dell'autorizzazione su un tentativo senza ordine: stesso guasto.
        InsertOrderlessAttempt(1121, "VOIDING")
        Dim voidEvent As String = AuthorizationVoidedEvent("EVENT-DB-VOID", 1121)
        Dim voidDown As WebhookReply = WithoutAttemptTable(Function() Post(voidEvent))
        Observe("db_error_orderless_void_is_retried", voidDown.Status = 503 AndAlso AttemptText(1121, "Stato") = "VOIDING", voidDown)
        Dim voidUp As WebhookReply = Post(voidEvent)
        Observe("db_error_orderless_void_recorded_on_redelivery", voidUp.Status = 200 AndAlso AttemptText(1121, "Stato") = "VOIDED", voidUp)

        ' Prima lettura riuscita, guasto durante la verifica della firma: la seconda lettura (registrazione dell'incasso orfano) non e "nessun tentativo".
        InsertOrderlessAttempt(1122, "AUTHORIZED")
        Dim lateEvent As String = OfficialEvent("EVENT-DB-LATE", 1122, "COMPLETED")
        Dim lateDown As WebhookReply
        WebhookFakeTransport.DuringVerify = Sub() Execute("RENAME TABLE paypal_checkout_tentativi TO paypal_checkout_tentativi_hold")
        Try
            lateDown = Post(lateEvent)
        Finally
            WebhookFakeTransport.DuringVerify = Nothing
            RestoreAttemptTable()
        End Try
        Observe("db_error_after_first_read_is_retried", lateDown.Status >= 500 AndAlso AttemptText(1122, "Stato") = "AUTHORIZED", lateDown)
        Dim lateUp As WebhookReply = Post(lateEvent)
        Observe("db_error_after_first_read_recorded_on_redelivery", lateUp.Status = 200 AndAlso AttemptText(1122, "Stato") = "CAPTURED_ORPHAN", lateUp)

        ' ORDER.APPROVED di un ordine pay-first (intent AUTHORIZE): con il guasto si riprova, mai la capture dell'ordine.
        InsertPayFirst(1123, "DOC_COMMITTED")
        PayFirstRemote(1123)
        Dim captures As Integer = WebhookFakeTransport.CaptureCalls
        Dim approvedBody As String = ApprovedEvent("EVENT-DB-APPROVED", 1123)
        Dim approvedDown As WebhookReply = WithoutAttemptTable(Function() Post(approvedBody))
        Observe("db_error_pay_first_approved_is_retried", approvedDown.Status = 503 AndAlso WebhookFakeTransport.CaptureCalls = captures AndAlso
                State(1123).Paid = 0 AndAlso AttemptText(1123, "Stato") = "DOC_COMMITTED", approvedDown)

        ' Stesso evento con la prima lettura riuscita e il guasto subito dopo: il tentativo gia letto basta, nessuna seconda lettura che lo perda.
        InsertPayFirst(1124, "DOC_COMMITTED")
        PayFirstRemote(1124)
        captures = WebhookFakeTransport.CaptureCalls
        Dim approvedLate As WebhookReply
        WebhookFakeTransport.DuringVerify = Sub() Execute("RENAME TABLE paypal_checkout_tentativi TO paypal_checkout_tentativi_hold")
        Try
            approvedLate = Post(ApprovedEvent("EVENT-DB-APPROVED-LATE", 1124))
        Finally
            WebhookFakeTransport.DuringVerify = Nothing
            RestoreAttemptTable()
        End Try
        Observe("db_error_pay_first_approved_uses_first_read", approvedLate.Status = 200 AndAlso WebhookFakeTransport.CaptureCalls = captures AndAlso
                State(1124).Paid = 0 AndAlso AttemptText(1124, "Stato") = "DOC_COMMITTED", approvedLate)

        ' Annullo con tentativo UNKNOWN (era VOIDING): la risoluzione riesce ma la rilettura non trova la riga. L'annullo non e registrato: errore, non 200.
        InsertOrderlessAttempt(1125, "VOIDING")
        Execute("UPDATE paypal_checkout_tentativi SET Stato='UNKNOWN',StatoPrecedente='VOIDING' WHERE Id=" & AttemptId(1125))
        Dim unknownVoid As String = AuthorizationVoidedEvent("EVENT-DB-UNKNOWN-VOID", 1125)
        Execute("CREATE TRIGGER lab_move_attempt BEFORE UPDATE ON paypal_checkout_tentativi FOR EACH ROW " &
                "BEGIN IF OLD.Stato='UNKNOWN' AND NEW.Stato='VOIDING' THEN SET NEW.LoginId=OLD.LoginId+1000000; END IF; END")
        Dim reloadLost As WebhookReply
        Try
            reloadLost = Post(unknownVoid)
        Finally
            Execute("DROP TRIGGER lab_move_attempt")
        End Try
        Observe("unknown_void_lost_reload_is_retried", reloadLost.Status = 500 AndAlso AttemptText(1125, "Stato") = "VOIDING", reloadLost)
        Dim reloadUp As WebhookReply = Post(unknownVoid)
        Observe("unknown_void_recorded_on_redelivery", reloadUp.Status = 200 AndAlso AttemptText(1125, "Stato") = "VOIDED", reloadUp)

        ' Ordine con documento: il documento si paga, poi la lettura del tentativo per allinearlo fallisce. Errore (PayPal ripete), mai 200 con il tentativo aperto.
        InsertPayFirst(1126, "CAPTURING")
        PayFirstRemote(1126)
        Dim alignBody As String = OfficialEvent("EVENT-DB-ALIGN", 1126, "COMPLETED")
        Dim alignDown As WebhookReply
        WebhookFakeTransport.DuringOrderGet = Sub() Execute("RENAME TABLE paypal_checkout_tentativi TO paypal_checkout_tentativi_hold")
        Try
            alignDown = Post(alignBody)
        Finally
            WebhookFakeTransport.DuringOrderGet = Nothing
            RestoreAttemptTable()
        End Try
        Observe("db_error_alignment_lookup_is_retried", alignDown.Status = 500 AndAlso State(1126).Paid = 1 AndAlso AttemptText(1126, "Stato") = "CAPTURING", alignDown)
        Dim alignUp As WebhookReply = Post(alignBody)
        Observe("db_error_alignment_done_on_redelivery", alignUp.Status = 200 AndAlso AttemptText(1126, "Stato") = "COMPLETED", alignUp)

        ' ORDER.APPROVED di un ordine sconosciuto che coincide con la capture di un'altra riga: non si incassa l'ordine di quella riga.
        InsertFixture(1127, 1)
        Execute("UPDATE paypal_checkout_transazioni SET PayPalCaptureId='ORDER-LAB-1128' WHERE DocumentiId=1127")
        captures = WebhookFakeTransport.CaptureCalls
        Dim crossed As WebhookReply = Post(ApprovedEvent("EVENT-DB-CROSSED", 1128))
        Observe("approved_event_for_other_row_refused", crossed.Status = 409 AndAlso WebhookFakeTransport.CaptureCalls = captures AndAlso State(1127).Paid = 0, crossed)
    End Sub

    ' Tentativo pay-first senza documento e senza riga PayPal (pagamento aperto prima dell'ordine).
    Private Sub InsertOrderlessAttempt(ByVal docId As Integer, ByVal state As String)
        InsertPayFirst(docId, state)
        Execute("DELETE FROM paypal_checkout_transazioni WHERE DocumentiId=" & docId)
        Execute("UPDATE paypal_checkout_tentativi SET DocumentiId=NULL WHERE Id=" & AttemptId(docId))
    End Sub

    Private Function WithoutAttemptTable(ByVal action As Func(Of WebhookReply)) As WebhookReply
        Execute("RENAME TABLE paypal_checkout_tentativi TO paypal_checkout_tentativi_hold")
        Try
            Return action()
        Finally
            RestoreAttemptTable()
        End Try
    End Function

    Private Sub RestoreAttemptTable()
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Using command As New MySqlCommand("SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='paypal_checkout_tentativi_hold'", connection)
                If Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 0 Then Return
            End Using
        End Using
        Execute("RENAME TABLE paypal_checkout_tentativi_hold TO paypal_checkout_tentativi")
    End Sub

    Private Function AuthorizationVoidedEvent(ByVal eventId As String, ByVal docId As Integer) As String
        Dim related As New Dictionary(Of String, Object) From {{"order_id", "ORDER-LAB-" & docId}}
        Dim payload As New Dictionary(Of String, Object) From {
            {"id", eventId}, {"event_type", "PAYMENT.AUTHORIZATION.VOIDED"},
            {"resource", New Dictionary(Of String, Object) From {
                {"id", "AUTH-LAB-" & docId}, {"status", "VOIDED"},
                {"supplementary_data", New Dictionary(Of String, Object) From {{"related_ids", related}}}}}}
        Return _serializer.Serialize(payload)
    End Function

    ' PAYPAL-PAYFIRST-EMAIL-SERVER-1A: l'e-mail parte dal server anche se il cliente non torna, una volta sola, con i dati del documento.
    Private Sub VerifyPayFirstServerEmail()
        InsertEmailOrder(1080, "CAPTURING")
        PayFirstRemote(1080).CaptureStatus = "PENDING"
        Dim waiting As WebhookReply = Post(OfficialEvent("EVENT-EM-PENDING", 1080, "PENDING"))
        Observe("email_not_sent_while_pending", waiting.Status = 200 AndAlso Mails(1080) = 0, waiting)
        PayFirstRemote(1080)
        Dim doneEvent As String = OfficialEvent("EVENT-EM-DONE", 1080, "COMPLETED")
        Dim done As WebhookReply = Post(doneEvent, "store-b.invalid")
        Observe("email_sent_without_customer_return", done.Status = 200 AndAlso Mails(1080) = 1, done)
        Dim mail As TenantEmailDeliveryRequest = LastMail(1080)
        Dim html As String = If(mail Is Nothing, String.Empty, mail.HtmlBody)
        Observe("email_company_from_document", mail IsNot Nothing AndAlso mail.AziendaId = 1 AndAlso mail.Classification = "ORDER_CONFIRMATION" AndAlso
                mail.Subject.Contains("Azienda Lab A") AndAlso mail.ToRecipients.Count = 1 AndAlso mail.ToRecipients(0).Address = "cliente@example.invalid", done)
        Observe("email_shipping_address_from_document", html.Contains("Via Salvata 33") AndAlso Not html.Contains("Via Scelta 22") AndAlso Not html.Contains("Via Predefinita 1"), done)
        Observe("email_note_from_document_encoded", html.Contains("Citofono &lt;B&gt;") AndAlso Not html.Contains("Citofono <B>"), done)
        Observe("email_links_use_company_site", html.Contains("https://store-a.invalid/login.aspx") AndAlso
                html.Contains("https://store-a.invalid/Public/assets/images/articoli/ks-lab.jpg") AndAlso Not html.Contains("store-b.invalid"), done)
        Observe("email_states_payment_received", html.Contains("Pagamento online ricevuto."), done)
        Dim again As WebhookReply = Post(doneEvent)
        Observe("email_not_repeated_on_redelivery", again.Status = 200 AndAlso Mails(1080) = 1, again)

        ' Ricontrollo che conclude il pagamento.
        InsertEmailOrder(1081, "DOC_COMMITTED")
        PayFirstRemote(1081)
        Dim cfg As PayPalCheckoutConfig = PayPalCheckoutRepository.LoadConfigForCompanyPayment(1, 19)
        Dim attempt As PayPalAttemptRecord = PayPalPaymentAttempts.LoadForSystemByDocumentId(1081)
        Dim rechecked As PayPalPendingRecheckResult = PayPalPayFirstRecovery.RecheckDocument(attempt, cfg, New PayPalOrdersV2Client(cfg))
        Observe("email_sent_by_recheck", rechecked.Success AndAlso rechecked.Outcome = "COMPLETED" AndAlso Mails(1081) = 1, New WebhookReply())

        ' Conclusione senza invio (arresto prima dell'e-mail): il ricontrollo di un ordine gia pagato la recupera.
        InsertEmailOrder(1082, "DOC_COMMITTED")
        PayFirstRemote(1082)
        RunFinish(1082)
        Dim before As Integer = Mails(1082)
        OrderStorefrontContext.DetailPageIdentity = New OrderStorefrontIdentity With {.CompanyId = 1, .UtentiId = 101, .LoginId = 501}
        Dim paid As PayPalPendingRecheckResult = PayPalPaymentState.RecheckPendingPayment(1082, 101)
        PayPalPaymentState.RecheckPendingPayment(1082, 101)
        Observe("email_due_sent_by_recheck_of_paid_order", before = 0 AndAlso paid.Outcome = "ALREADY_COMPLETED" AndAlso Mails(1082) = 1, New WebhookReply())

        ' I tentativi conclusi prima di questo task non ricevono nulla a posteriori.
        InsertEmailOrder(1083, "COMPLETED")
        PaidByAttempt(1083, "NULL")
        Dim oldChecked As PayPalPendingRecheckResult = PayPalPaymentState.RecheckPendingPayment(1083, 101)
        InsertEmailOrder(1084, "COMPLETED")
        PaidByAttempt(1084, "'EMAIL_AFTER_WEBHOOK'")
        PayPalPaymentState.RecheckPendingPayment(1084, 101)
        OrderStorefrontContext.DetailPageIdentity = Nothing
        Observe("email_never_resent_for_old_attempts", oldChecked.Outcome = "ALREADY_COMPLETED" AndAlso Mails(1083) = 0 AndAlso Mails(1084) = 0, New WebhookReply())

        ' Account non piu valido: nessuna e-mail e la presa resta libera; alla consegna successiva, con l'account di nuovo valido, parte.
        InsertEmailOrder(1085, "CAPTURING")
        PayFirstRemote(1085)
        Dim goneEvent As String = OfficialEvent("EVENT-EM-ACCOUNT", 1085, "COMPLETED")
        Execute("UPDATE vlogin SET AziendeID=99 WHERE id=501")
        Dim gone As WebhookReply
        Try
            gone = Post(goneEvent)
        Finally
            Execute("UPDATE vlogin SET AziendeID=1 WHERE id=501")
        End Try
        Dim heldFree As Boolean = gone.Status = 200 AndAlso Mails(1085) = 0 AndAlso AttemptText(1085, "UltimoEsito") = "WEBHOOK"
        Dim back As WebhookReply = Post(goneEvent)
        Observe("email_claim_taken_only_when_message_is_ready", heldFree AndAlso back.Status = 200 AndAlso Mails(1085) = 1, back)

        ' L'errore del trasporto non cambia la risposta a PayPal e non provoca un secondo invio.
        InsertEmailOrder(1086, "CAPTURING")
        PayFirstRemote(1086)
        Dim failingEvent As String = OfficialEvent("EVENT-EM-FAIL", 1086, "COMPLETED")
        TenantEmailDeliveryService.Fail = True
        Dim failed As WebhookReply = Post(failingEvent)
        TenantEmailDeliveryService.Fail = False
        Dim retried As WebhookReply = Post(failingEvent)
        Observe("email_transport_failure_keeps_webhook_ok", failed.Status = 200 AndAlso retried.Status = 200 AndAlso State(1086).Paid = 1 AndAlso Mails(1086) = 1, failed)

        ' Indirizzo vuoto sul documento (FaxA nullo nella procedura): si usa l'indirizzo scelto con l'ordine, poi il predefinito.
        InsertEmailOrder(1087, "CAPTURING")
        Execute("UPDATE documenti SET DestinazioneMerci=NULL WHERE Id=1087")
        PayFirstRemote(1087)
        Post(OfficialEvent("EVENT-EM-ADDR-ID", 1087, "COMPLETED"))
        InsertEmailOrder(1088, "CAPTURING")
        Execute("UPDATE documenti SET DestinazioneMerci=NULL,UtentiIndirizziId=0 WHERE Id=1088")
        PayFirstRemote(1088)
        Dim fallback As WebhookReply = Post(OfficialEvent("EVENT-EM-ADDR-DEF", 1088, "COMPLETED"))
        Observe("email_address_fallback_follows_the_document", LastHtml(1087).Contains("Via Scelta 22") AndAlso Not LastHtml(1087).Contains("Via Predefinita 1") AndAlso
                LastHtml(1088).Contains("Via Predefinita 1"), fallback)

        ' Il modo IVA e quello dell'account (IvaTipo 1 = prezzi senza IVA).
        InsertEmailOrder(1089, "CAPTURING")
        PayFirstRemote(1089)
        Execute("UPDATE vlogin SET IvaTipo=1 WHERE id=501")
        Dim excluded As WebhookReply
        Try
            excluded = Post(OfficialEvent("EVENT-EM-VAT", 1089, "COMPLETED"))
        Finally
            Execute("UPDATE vlogin SET IvaTipo=2 WHERE id=501")
        End Try
        Observe("email_prices_follow_account_vat_mode", LastHtml(1089).Contains("7,07") AndAlso Not LastHtml(1080).Contains("7,07"), excluded)
    End Sub

    Private Sub InsertEmailOrder(ByVal docId As Integer, ByVal state As String)
        InsertPayFirst(docId, state)
        Execute("UPDATE documenti SET NDocumento=" & docId & ",DestinazioneMerci=CONCAT('Magazzino Scelto Anna',CHAR(13),CHAR(10),'Via Salvata 33',CHAR(13),CHAR(10),'20100 Milano MI')," &
                "NoteEsterne='Citofono <B> & piano 2',UtentiIndirizziId=902 WHERE Id=" & docId)
    End Sub

    ' Tentativo concluso e documento pagato con quella capture.
    Private Sub PaidByAttempt(ByVal docId As Integer, ByVal outcomeSql As String)
        Dim capture As String = "CAPTURE-LAB-" & docId
        Execute("UPDATE paypal_checkout_tentativi SET UltimoEsito=" & outcomeSql & ",PayPalCaptureId='" & capture & "' WHERE Id=" & AttemptId(docId))
        Execute("UPDATE documenti SET Pagato=1,IdTransazione='" & PayPalPaymentState.BuildCaptureMarker(capture) & "' WHERE Id=" & docId)
    End Sub

    Private Shared Function MailsOf(ByVal docId As Integer) As List(Of TenantEmailDeliveryRequest)
        SyncLock TenantEmailDeliveryService.Sent
            Return TenantEmailDeliveryService.Sent.FindAll(Function(m) m.CorrelationId.StartsWith("order-" & docId.ToString(CultureInfo.InvariantCulture) & "-", StringComparison.Ordinal))
        End SyncLock
    End Function

    Private Shared Function Mails(ByVal docId As Integer) As Integer
        Return MailsOf(docId).Count
    End Function

    Private Shared Function LastMail(ByVal docId As Integer) As TenantEmailDeliveryRequest
        Dim found As List(Of TenantEmailDeliveryRequest) = MailsOf(docId)
        If found.Count = 0 Then Return Nothing
        Return found(found.Count - 1)
    End Function

    Private Shared Function LastHtml(ByVal docId As Integer) As String
        Dim mail As TenantEmailDeliveryRequest = LastMail(docId)
        If mail Is Nothing Then Return String.Empty
        Return mail.HtmlBody
    End Function

    ' Id del tentativo diverso dall'Id del documento: uno scambio fra i due non passa inosservato.
    Private Shared Function AttemptId(ByVal docId As Integer) As Integer
        Return docId + 7000
    End Function

    Private Sub RefusedOrder(ByVal name As String, ByVal docId As Integer, ByVal change As Action(Of WebhookRemoteOrder))
        InsertPayFirst(docId, "CAPTURING")
        change(PayFirstRemote(docId))
        Dim reply As WebhookReply = Post(OfficialEvent("EVENT-PF-R-" & docId, docId, "COMPLETED"))
        Observe("pay_first_order_" & name & "_refused", reply.Status = 409 AndAlso Untouched(docId), reply)
    End Sub

    Private Function Untouched(ByVal docId As Integer) As Boolean
        Return NothingAppliedPayFirst(docId) AndAlso AttemptText(docId, "Stato") = "CAPTURING"
    End Function

    Private Function NothingAppliedPayFirst(ByVal docId As Integer) As Boolean
        Dim current As WebhookLabState = State(docId)
        Return current.Paid = 0 AndAlso current.Events = 0 AndAlso current.TransactionState = "APPROVED"
    End Function

    ' Documento e riga PayPal come li lascia ordine.aspx nel pay-first, piu il tentativo (Id = documento, per leggere i riferimenti nel finto PayPal).
    Private Sub InsertPayFirst(ByVal docId As Integer, ByVal state As String)
        InsertFixture(docId, 1)
        Execute("UPDATE paypal_checkout_transazioni SET Stato='APPROVED' WHERE DocumentiId=" & docId)
        Dim key As String = docId.ToString("00000000000000000000000000000000", CultureInfo.InvariantCulture)
        Execute("INSERT INTO paypal_checkout_tentativi (Id,AttemptKey,AziendeId,LoginId,UtentiId,PagamentiTipoId,PayPalAccountId,DatabaseScopeKey,DraftRequestId,PayloadFingerprint,DraftExpiresAt,TentativoNo,CurrentSlot,Stato,Importo,Valuta,PayeeEmail,MerchantId,CreateRequestId,AuthorizeRequestId,CaptureRequestId,VoidRequestId,PayPalOrderId,PayPalAuthorizationId,DocumentiId) VALUES (" &
                AttemptId(docId) & ",'" & key & "',1,501,101,19,1,'KS_WEBHOOK_LAB','" & key & "','LAB',CURRENT_TIMESTAMP,1,1,'" & state & "',12.34,'EUR','a@example.invalid','MERCHANT_A','PF-CREATE-" & docId & "','PF-AUTH-" & docId & "','PF-CAPTURE-" & docId & "','PF-VOID-" & docId & "','ORDER-LAB-" & docId & "','AUTH-LAB-" & docId & "'," & docId & ")")
    End Sub

    Private Function PayFirstRemote(ByVal docId As Integer) As WebhookRemoteOrder
        Dim order As WebhookRemoteOrder = Remote(docId)
        order.Intent = "AUTHORIZE"
        order.CustomId = "KS-ATT-1-" & AttemptId(docId)
        order.InvoiceId = "KS-AINV-1-" & AttemptId(docId)
        order.ReferenceId = "KS-A-1-" & AttemptId(docId)
        order.AuthorizationId = "AUTH-LAB-" & docId
        Return order
    End Function

    Private Function AttemptText(ByVal docId As Integer, ByVal column As String) As String
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Using command As New MySqlCommand("SELECT COALESCE(" & column & ",'') FROM paypal_checkout_tentativi WHERE Id=@id", connection)
                command.Parameters.Add("@id", MySqlDbType.Int32).Value = AttemptId(docId)
                Return Convert.ToString(command.ExecuteScalar(), CultureInfo.InvariantCulture)
            End Using
        End Using
    End Function

    Private Function RunFinish(ByVal docId As Integer) As PayFirstFinishResult
        Dim cfg As PayPalCheckoutConfig = PayPalCheckoutRepository.LoadConfigForCompanyPayment(1, 19)
        Dim attempt As PayPalAttemptRecord = PayPalPaymentAttempts.LoadForOwner(docId.ToString("00000000000000000000000000000000", CultureInfo.InvariantCulture), 1, 501)
        Return PayPalPayFirstFinishService.Run(attempt, cfg, New PayPalOrdersV2Client(cfg))
    End Function

    ' Per nome: il test resta compilabile (e rosso nei casi giusti) anche sui sorgenti senza la presa della e-mail.
    Private Shared Function ClaimEmail(ByVal docId As Integer, ByVal company As Integer) As Boolean
        Dim method As System.Reflection.MethodInfo = GetType(PayPalPaymentAttempts).GetMethod("ClaimOrderEmail")
        If method Is Nothing Then Return False
        Return CBool(method.Invoke(Nothing, New Object() {CLng(AttemptId(docId)), company}))
    End Function

    Private Function NothingApplied(ByVal docId As Integer) As Boolean
        Dim current As WebhookLabState = State(docId)
        Return current.Paid = 0 AndAlso current.Events = 0 AndAlso current.TransactionState = "CREATED"
    End Function

    Private Sub VerifyIsolatedDatabase()
        Dim settings As New MySqlConnectionStringBuilder(_connection)
        If Not settings.Database.StartsWith("ks_paypal_webhook_", StringComparison.Ordinal) OrElse
           Not String.Equals(settings.Server, "localhost", StringComparison.OrdinalIgnoreCase) OrElse
           Not _connection.Contains("Protocol=pipe") OrElse
           Not _connection.Contains("Pipe Name=KS_PAYPAL_WEBHOOK_PIPE") Then
            Throw New InvalidOperationException("ISOLATED_DATABASE_REQUIRED")
        End If
    End Sub

    Private Sub CreateLabDatabase()
        Dim settings As New MySqlConnectionStringBuilder(_connection)
        Dim labName As String = settings.Database
        settings.Database = "mysql"
        Using connection As New MySqlConnection(settings.ConnectionString)
            connection.Open()
            Using check As New MySqlCommand("SELECT COUNT(*) FROM information_schema.SCHEMATA WHERE SCHEMA_NAME=@name", connection)
                check.Parameters.Add("@name", MySqlDbType.VarChar, 64).Value = labName
                If Convert.ToInt32(check.ExecuteScalar(), CultureInfo.InvariantCulture) <> 0 Then Throw New InvalidOperationException("LAB_DATABASE_ALREADY_EXISTS")
            End Using
            Sql(connection, "CREATE DATABASE `" & labName & "` CHARACTER SET utf8mb4")
        End Using
    End Sub

    Private Sub DropLabDatabase()
        Dim settings As New MySqlConnectionStringBuilder(_connection)
        Dim labName As String = settings.Database
        settings.Database = "mysql"
        Using connection As New MySqlConnection(settings.ConnectionString)
            connection.Open()
            Sql(connection, "DROP DATABASE IF EXISTS `" & labName & "`")
        End Using
    End Sub

    Private Sub CreateSchemaAndFixtures()
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Sql(connection, "CREATE TABLE aziende (Id int PRIMARY KEY, Nome varchar(100), Descrizione varchar(100), url1 varchar(255), url2 varchar(255), LogoWeb varchar(255), ListinoDefault int, telefono varchar(50), email varchar(100)) ENGINE=InnoDB")
            Sql(connection, "CREATE TABLE pagamentitipo (Id int PRIMARY KEY, OnLine int, PermettiPagamentoSuccessivo int) ENGINE=InnoDB")
            Sql(connection, "CREATE TABLE tipodocumenti (Id int PRIMARY KEY, Web int, Abilitato int, ImpegnaQnt int) ENGINE=InnoDB")
            Sql(connection, "CREATE TABLE bancasella_ordini_pagati (DocumentiId int, codiceAutorizzazione varchar(100)) ENGINE=InnoDB")
            Sql(connection, "CREATE TABLE documenti (Id int PRIMARY KEY, UtentiId int, AziendeId int, PagamentiTipoId int, TipoDocumentiId int, OrigineOrdine varchar(16), StatiId int, NDocumento int, DataDocumento datetime, Pagato int, StatoPagamentoWeb int, IdTransazione varchar(150), DataStatoPagamentoWeb datetime, UltimoEsitoPagamentoWeb varchar(255)) ENGINE=InnoDB")
            Sql(connection, "CREATE TABLE documentipie (DocumentiId int PRIMARY KEY, TotaleDocumento decimal(15,2)) ENGINE=InnoDB")
            Sql(connection, "CREATE TABLE paypal_checkout_account (Id int PRIMARY KEY, NomeProfilo varchar(100), CredentialKey varchar(64), MerchantId varchar(128), ClientId varchar(255) NULL, ClientSecret varchar(512) NULL, WebhookId varchar(128) NULL, Attivo int) ENGINE=InnoDB")
            Sql(connection, "CREATE TABLE paypal_checkout_azienda (Id int PRIMARY KEY, AziendeId int, PagamentiTipoId int, PayPalAccountId int, PayeeEmail varchar(254), BrandName varchar(127), CurrencyCode char(3), Attivo int, UNIQUE KEY UX_company_method(AziendeId,PagamentiTipoId)) ENGINE=InnoDB")
            Sql(connection, "CREATE TABLE paypal_checkout_transazioni (Id bigint PRIMARY KEY, DocumentiId int, TentativoNo int, CurrentSlot int NULL, AziendeId int, PagamentiTipoId int, PayPalAccountId int, PayPalOrderId varchar(100), PayPalCaptureId varchar(100), Stato varchar(40), Importo decimal(15,2), Valuta char(3), PayeeEmail varchar(254), MerchantId varchar(128), CreateRequestId varchar(80), CaptureRequestId varchar(80), UltimoEsito varchar(255), UpdatedAt timestamp DEFAULT CURRENT_TIMESTAMP, UNIQUE KEY UX_tx_attempt(DocumentiId,TentativoNo), UNIQUE KEY UX_tx_current(DocumentiId,CurrentSlot), UNIQUE KEY UX_tx_order(PayPalOrderId), UNIQUE KEY UX_tx_capture(PayPalCaptureId), UNIQUE KEY UX_tx_create_request(CreateRequestId), UNIQUE KEY UX_tx_capture_request(CaptureRequestId)) ENGINE=InnoDB")
            Sql(connection, "CREATE TABLE paypal_checkout_eventi (Id bigint AUTO_INCREMENT PRIMARY KEY, EventId varchar(100) NOT NULL UNIQUE, TransazioniId bigint, EventType varchar(80), CaptureId varchar(100), Stato varchar(40)) ENGINE=InnoDB")
            ' Tabella dei tentativi: stessa DDL consegnata dalla pagina del database (blocco forward), estratta dal test.
            Sql(connection, File.ReadAllText(Path.Combine(HttpRuntime.AppDomainAppPath, "tentativi.sql")))
            Sql(connection, "INSERT INTO aziende VALUES (1,'Lab A','','https://store-a.invalid','','',1,'',''),(2,'Lab B','','https://store-b.invalid','','',1,'','')")
            Sql(connection, "INSERT INTO pagamentitipo VALUES (19,2,1)")
            Sql(connection, "INSERT INTO tipodocumenti VALUES (4,1,1,1)")
            Sql(connection, "INSERT INTO paypal_checkout_account VALUES (1,'Lab A','PAYPAL_LAB_A','MERCHANT_A','LAB_A_CLIENT','LAB_A_SYNTHETIC','LAB-WEBHOOK-A',1),(2,'Lab B','PAYPAL_LAB_B','MERCHANT_B','LAB_B_CLIENT','LAB_B_SYNTHETIC','LAB-WEBHOOK-B',1)")
            Sql(connection, "INSERT INTO paypal_checkout_azienda VALUES (1,1,19,1,'a@example.invalid','Lab A','EUR',1),(2,2,19,2,'b@example.invalid','Lab B','EUR',1)")
            CreateOrderEmailSchema(connection)
        End Using
        InsertFixture(1001, 1)
        InsertFixture(2001, 2)
    End Sub

    ' Sole colonne lette dalla composizione dell'e-mail, con i nomi del database vero (verificati sul LAB).
    Private Shared Sub CreateOrderEmailSchema(ByVal connection As MySqlConnection)
        Sql(connection, "ALTER TABLE aziende ADD RagioneSociale varchar(100), ADD Indirizzo varchar(100), ADD Cap varchar(10), ADD Citta varchar(60), ADD Provincia varchar(10), ADD Piva varchar(20), ADD CodiceFiscale varchar(20), ADD email_pec varchar(100), ADD codice_sdi varchar(20), ADD Iban varchar(40), ADD SwiftCode varchar(20), ADD NomeBanca varchar(60), ADD IvaTipo int")
        Sql(connection, "UPDATE aziende SET RagioneSociale=CONCAT('Azienda ', Nome), IvaTipo=2")
        Sql(connection, "ALTER TABLE documenti ADD DestinazioneMerci varchar(255), ADD NoteEsterne text, ADD UtentiIndirizziId int")
        Sql(connection, "CREATE TABLE vlogin (id int, AziendeID int, listino int, utentiid int, IvaTipo int) ENGINE=InnoDB")
        Sql(connection, "INSERT INTO vlogin VALUES (501,1,1,101,2)")
        Sql(connection, "CREATE TABLE utentiindirizzi (id int PRIMARY KEY, UtenteId int, RagioneSocialeA varchar(100), NomeA varchar(100), IndirizzoA varchar(100), CittaA varchar(60), CapA varchar(10), ProvinciaA varchar(10), Predefinito int) ENGINE=InnoDB")
        Sql(connection, "INSERT INTO utentiindirizzi VALUES (901,101,'Predefinito Spa','Mario','Via Predefinita 1','Roma','00100','RM',1),(902,101,'Magazzino Scelto','Anna','Via Scelta 22','Milano','20100','MI',0)")
        Sql(connection, "CREATE VIEW vdocumenticompleta AS SELECT d.Id AS id, d.AziendeId, d.UtentiId, d.TipoDocumentiId, d.NDocumento, d.DataDocumento, d.DestinazioneMerci, d.NoteEsterne, " &
            "'Cliente Lab' AS CognomeNome, 'Cliente Srl' AS RagioneSociale, 'cliente@example.invalid' AS Email, 'Via Fatturazione 5' AS Indirizzo, 'Napoli' AS Citta, '80100' AS Cap, 'NA' AS Provincia, " &
            "'C001' AS Codice, '' AS Piva, '' AS CodiceFiscale, '' AS Telefono, '' AS Fax, '' AS Cellulare, 'Ricevuto' AS StatiDescrizione1, '' AS StatiDescrizione2, " &
            "'Corriere' AS VettoriDescrizione, '' AS VettoriInformazioni, 'PayPal' AS PagamentiTipoDescrizione, 'Pagamento online' AS PagamentiTipoInformazioni, " &
            "10.11 AS TotImponibile, 0.00 AS CostoSpedizione, 0.00 AS CostoAssicurazione, 0.00 AS CostoPagamento, 2.23 AS TotIva, 12.34 AS TotaleDocumento FROM documenti d")
        Sql(connection, "CREATE VIEW vdocumentirighe AS SELECT d.Id AS DocumentiId, 1 AS ArticoliId, 0 AS TCId, 'COD-LAB' AS Codice, '' AS Ean, 'Prodotto di prova' AS Descrizione1, 1 AS Qnt, " &
            "7.07 AS Prezzo, 7.07 AS Importo, 12.34 AS PrezzoIvato, 12.34 AS ImportoIvato, 'Marca' AS MarcheDescrizione, 22 AS ValoreIva, 'IVA 22' AS DescrizioneIva, 'ks-lab.jpg' AS Img1 FROM documenti d")
        Sql(connection, "CREATE TABLE articoli (id int PRIMARY KEY, Img1 varchar(100), Img2 varchar(100), Img3 varchar(100), Img4 varchar(100), Img5 varchar(100), Img6 varchar(100)) ENGINE=InnoDB")
        Sql(connection, "INSERT INTO articoli (id,Img1) VALUES (1,'ks-lab.jpg')")
        Sql(connection, "CREATE TABLE articoli_tagliecolori (id int PRIMARY KEY, ArticoliId int, TagliaId int, ColoreId int, immaginiId int) ENGINE=InnoDB")
        Sql(connection, "CREATE TABLE taglie (id int PRIMARY KEY, Descrizione varchar(45)) ENGINE=InnoDB")
        Sql(connection, "CREATE TABLE colori (id int PRIMARY KEY, Descrizione varchar(45)) ENGINE=InnoDB")
        Sql(connection, "CREATE TABLE immagini (id int PRIMARY KEY, Immagine1 varchar(100), Immagine2 varchar(100), Immagine3 varchar(100), Immagine4 varchar(100), Immagine5 varchar(100), Immagine6 varchar(100)) ENGINE=InnoDB")
    End Sub

    Private Sub VerifyDbDrivenConfiguration()
        Dim a As PayPalCheckoutConfig = PayPalCheckoutRepository.LoadConfigForCompanyPayment(1, 19)
        Dim b As PayPalCheckoutConfig = PayPalCheckoutRepository.LoadConfigForCompanyPayment(2, 19)
        CheckInvariant("db_account_complete", a IsNot Nothing AndAlso a.IsConfigured AndAlso a.IsWebhookConfigured)
        CheckInvariant("db_separate_accounts", b IsNot Nothing AndAlso b.IsConfigured AndAlso b.IsWebhookConfigured AndAlso
                       a.AccountId <> b.AccountId AndAlso a.ClientId <> b.ClientId AndAlso a.ClientSecret <> b.ClientSecret AndAlso
                       a.WebhookId <> b.WebhookId)
        CheckInvariant("db_document_mapping", PayPalCheckoutRepository.LoadConfigForDocument(1001).AccountId = a.AccountId AndAlso
                       PayPalCheckoutRepository.LoadConfigForDocument(2001).AccountId = b.AccountId)
        Execute("UPDATE paypal_checkout_azienda SET PayPalAccountId=1 WHERE AziendeId=2")
        Dim sharedAccount As PayPalCheckoutConfig = PayPalCheckoutRepository.LoadConfigForCompanyPayment(2, 19)
        CheckInvariant("db_shared_account_distinct_tenant", sharedAccount IsNot Nothing AndAlso sharedAccount.IsConfigured AndAlso
                       sharedAccount.AccountId = a.AccountId AndAlso sharedAccount.ClientId = a.ClientId AndAlso
                       sharedAccount.ClientSecret = a.ClientSecret AndAlso sharedAccount.WebhookId = a.WebhookId AndAlso
                       sharedAccount.AziendeId <> a.AziendeId AndAlso sharedAccount.PayeeEmail <> a.PayeeEmail)
        Execute("UPDATE paypal_checkout_azienda SET PayPalAccountId=2 WHERE AziendeId=2")
        Execute("UPDATE paypal_checkout_account SET ClientId=NULL WHERE Id=1")
        CheckInvariant("db_missing_client_id_closed", Not PayPalCheckoutRepository.LoadConfigForCompanyPayment(1, 19).IsConfigured)
        Execute("UPDATE paypal_checkout_account SET ClientId='LAB_A_CLIENT',ClientSecret=NULL WHERE Id=1")
        CheckInvariant("db_missing_client_secret_closed", Not PayPalCheckoutRepository.LoadConfigForCompanyPayment(1, 19).IsConfigured)
        Execute("UPDATE paypal_checkout_account SET ClientSecret='LAB_A_SYNTHETIC',WebhookId=NULL WHERE Id=1")
        Dim noWebhook As PayPalCheckoutConfig = PayPalCheckoutRepository.LoadConfigForCompanyPayment(1, 19)
        CheckInvariant("db_missing_webhook_only", noWebhook.IsConfigured AndAlso Not noWebhook.IsWebhookConfigured)
        Execute("UPDATE paypal_checkout_account SET WebhookId='LAB-WEBHOOK-A' WHERE Id=1")
        CheckInvariant("db_no_cross_tenant_fallback", PayPalCheckoutRepository.LoadConfigForCompanyPayment(3, 19) Is Nothing)
    End Sub

    Private Shared Sub Sql(ByVal connection As MySqlConnection, ByVal statement As String)
        Using command As New MySqlCommand(statement, connection)
            command.ExecuteNonQuery()
        End Using
    End Sub

    Private Sub Execute(ByVal statement As String)
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Sql(connection, statement)
        End Using
    End Sub

    Private Sub InsertFixture(ByVal docId As Integer, ByVal company As Integer)
        Dim merchant As String = If(company = 1, "MERCHANT_A", "MERCHANT_B")
        Dim payee As String = If(company = 1, "a@example.invalid", "b@example.invalid")
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Sql(connection, "INSERT INTO documenti (Id,UtentiId,AziendeId,PagamentiTipoId,TipoDocumentiId,OrigineOrdine,StatiId,NDocumento,DataDocumento,Pagato,StatoPagamentoWeb,IdTransazione) VALUES (" & docId & ",101," & company & ",19,4,'WEB',1," & docId & ",CURRENT_TIMESTAMP,0,1,'')")
            Sql(connection, "INSERT INTO documentipie VALUES (" & docId & ",12.34)")
            Sql(connection, "INSERT INTO paypal_checkout_transazioni (Id,DocumentiId,TentativoNo,CurrentSlot,AziendeId,PagamentiTipoId,PayPalAccountId,PayPalOrderId,Stato,Importo,Valuta,PayeeEmail,MerchantId,CreateRequestId,CaptureRequestId) VALUES (" & docId & "," & docId & ",1,1," & company & ",19," & company & ",'ORDER-LAB-" & docId & "','CREATED',12.34,'EUR','" & payee & "','" & merchant & "','CREATE-LAB-" & docId & "','CAPTURE-LAB-" & docId & "')")
        End Using
    End Sub

    Private Function State(ByVal docId As Integer) As WebhookLabState
        Dim current As New WebhookLabState()
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Using command As New MySqlCommand("SELECT COALESCE(Pagato,0),COALESCE(StatoPagamentoWeb,0),COALESCE(IdTransazione,'') FROM documenti WHERE Id=@id", connection)
                command.Parameters.Add("@id", MySqlDbType.Int32).Value = docId
                Using reader As MySqlDataReader = command.ExecuteReader()
                    If reader.Read() Then
                        current.Paid = Convert.ToInt32(reader(0), CultureInfo.InvariantCulture)
                        current.PaymentState = Convert.ToInt32(reader(1), CultureInfo.InvariantCulture)
                        current.DocumentMarker = Convert.ToString(reader(2), CultureInfo.InvariantCulture)
                    End If
                End Using
            End Using
            Using command As New MySqlCommand("SELECT Stato FROM paypal_checkout_transazioni WHERE DocumentiId=@id", connection)
                command.Parameters.Add("@id", MySqlDbType.Int32).Value = docId
                current.TransactionState = Convert.ToString(command.ExecuteScalar())
            End Using
            Using command As New MySqlCommand("SELECT COUNT(*) FROM paypal_checkout_eventi WHERE TransazioniId=@id", connection)
                command.Parameters.Add("@id", MySqlDbType.Int32).Value = docId
                current.Events = Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture)
            End Using
        End Using
        Return current
    End Function

    Private Function EventCaptureIdIsNull(ByVal eventId As String) As Boolean
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Using command As New MySqlCommand("SELECT COUNT(*) FROM paypal_checkout_eventi WHERE EventId=@id AND CaptureId IS NULL", connection)
                command.Parameters.Add("@id", MySqlDbType.VarChar, 100).Value = eventId
                Return Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 1
            End Using
        End Using
    End Function

    Private Function TransactionCaptureIdIsNull(ByVal docId As Integer) As Boolean
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Using command As New MySqlCommand("SELECT COUNT(*) FROM paypal_checkout_transazioni WHERE DocumentiId=@id AND PayPalCaptureId IS NULL", connection)
                command.Parameters.Add("@id", MySqlDbType.Int32).Value = docId
                Return Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 1
            End Using
        End Using
    End Function

    Private Function ReversalFixtureRowsUnchanged(ByVal docId As Integer) As Boolean
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Using command As New MySqlCommand("SELECT (SELECT COUNT(*) FROM documenti WHERE Id=@id AND StatiId=1)," &
                                             "(SELECT COUNT(*) FROM paypal_checkout_transazioni WHERE DocumentiId=@id)", connection)
                command.Parameters.Add("@id", MySqlDbType.Int32).Value = docId
                Using reader As MySqlDataReader = command.ExecuteReader()
                    Return reader.Read() AndAlso Convert.ToInt32(reader(0), CultureInfo.InvariantCulture) = 1 AndAlso
                        Convert.ToInt32(reader(1), CultureInfo.InvariantCulture) = 1
                End Using
            End Using
        End Using
    End Function

    Private Function TransactionState(ByVal transactionId As Integer) As String
        Using connection As New MySqlConnection(_connection)
            connection.Open()
            Using command As New MySqlCommand("SELECT Stato FROM paypal_checkout_transazioni WHERE Id=@id", connection)
                command.Parameters.Add("@id", MySqlDbType.Int32).Value = transactionId
                Return Convert.ToString(command.ExecuteScalar())
            End Using
        End Using
    End Function

    Private Function CaptureEvent(ByVal eventId As String, ByVal docId As Integer, ByVal state As String,
                                  Optional ByVal amount As String = "12.34", Optional ByVal currency As String = "EUR",
                                  Optional ByVal merchantOverride As String = Nothing,
                                  Optional ByVal payeeOverride As String = Nothing) As String
        Dim company As Integer = If(docId < 2000, 1, 2)
        Dim merchant As String = If(company = 1, "MERCHANT_A", "MERCHANT_B")
        Dim payee As String = If(company = 1, "a@example.invalid", "b@example.invalid")
        If merchantOverride IsNot Nothing Then merchant = merchantOverride
        If payeeOverride IsNot Nothing Then payee = payeeOverride
        Dim related As New Dictionary(Of String, Object) From {{"order_id", "ORDER-LAB-" & docId}}
        Dim resource As New Dictionary(Of String, Object) From {
            {"id", "CAPTURE-LAB-" & docId}, {"status", state},
            {"amount", New Dictionary(Of String, Object) From {{"value", amount}, {"currency_code", currency}}},
            {"payee", New Dictionary(Of String, Object) From {{"email_address", payee}, {"merchant_id", merchant}}},
            {"supplementary_data", New Dictionary(Of String, Object) From {{"related_ids", related}}}
        }
        Dim payload As New Dictionary(Of String, Object) From {
            {"id", eventId}, {"event_type", "PAYMENT.CAPTURE." & state}, {"resource", resource}
        }
        SyncLock WebhookFakeTransport.RemoteOrders
            Dim known As WebhookRemoteOrder = Nothing
            If Not WebhookFakeTransport.RemoteOrders.TryGetValue(docId, known) OrElse
               (Not known.Explicit AndAlso known.CaptureStatus <> "COMPLETED") Then
                Dim seen As WebhookRemoteOrder = WebhookFakeTransport.DefaultRemote(docId)
                seen.CaptureStatus = If(state = "DENIED", "DECLINED", state)
                WebhookFakeTransport.RemoteOrders(docId) = seen
            End If
        End SyncLock
        Return _serializer.Serialize(payload)
    End Function

    ' Forma documentata dell'evento di capture: nessun payee (PayPal non lo mette nella risorsa della capture).
    Private Function OfficialEvent(ByVal eventId As String, ByVal docId As Integer, ByVal state As String,
                                   Optional ByVal amount As String = "12.34") As String
        Dim payload As IDictionary(Of String, Object) =
            CType(_serializer.DeserializeObject(CaptureEvent(eventId, docId, state, amount)), IDictionary(Of String, Object))
        CType(payload("resource"), IDictionary(Of String, Object)).Remove("payee")
        Return _serializer.Serialize(payload)
    End Function

    ' Dice che cosa risponde PayPal al GET, qualunque cosa porti l'evento.
    Private Function Remote(ByVal docId As Integer) As WebhookRemoteOrder
        Dim order As WebhookRemoteOrder = WebhookFakeTransport.DefaultRemote(docId)
        order.Explicit = True
        SyncLock WebhookFakeTransport.RemoteOrders
            WebhookFakeTransport.RemoteOrders(docId) = order
        End SyncLock
        Return order
    End Function

    Private Function ApprovedEvent(ByVal eventId As String, ByVal docId As Integer) As String
        Dim payload As New Dictionary(Of String, Object) From {
            {"id", eventId}, {"event_type", "CHECKOUT.ORDER.APPROVED"},
            {"resource", New Dictionary(Of String, Object) From {{"id", "ORDER-LAB-" & docId}}}}
        Return _serializer.Serialize(payload)
    End Function

    Private Function ReversedEvent(ByVal eventId As String, ByVal docId As Integer) As String
        Dim company As Integer = If(docId < 2000, 1, 2)
        Dim unit As New Dictionary(Of String, Object) From {
            {"reference_id", "KS-" & company & "-" & docId},
            {"custom_id", "KS-DOC-" & company & "-" & docId},
            {"invoice_id", "KS-INV-" & company & "-" & docId}}
        Dim payload As New Dictionary(Of String, Object) From {
            {"id", eventId}, {"event_type", "CHECKOUT.PAYMENT-APPROVAL.REVERSED"},
            {"resource", New Dictionary(Of String, Object) From {
                {"order_id", "ORDER-LAB-" & docId}, {"purchase_units", New Object() {unit}}}}}
        Return _serializer.Serialize(payload)
    End Function

    Private Function Post(ByVal body As String, Optional ByVal host As String = "store-a.invalid",
                          Optional ByVal signature As String = "LAB_GOOD",
                          Optional ByVal secure As Boolean = True,
                          Optional ByVal remoteAddress As String = "198.51.100.20") As WebhookReply
        Dim worker As New WebhookWorkerRequest(body, host, signature, secure, remoteAddress)
        HttpRuntime.ProcessRequest(worker)
        Return New WebhookReply With {.Status = worker.ResponseStatus, .Body = worker.ResponseBody}
    End Function

    Private Function GetPage(ByVal path As String, ByVal query As String, ByVal cookie As String,
                         Optional ByVal host As String = "store-a.invalid") As WebhookReply
        Dim worker As New WebhookWorkerRequest(String.Empty, host, String.Empty, True, "198.51.100.20",
                                               path, query, "GET", cookie)
        HttpRuntime.ProcessRequest(worker)
        Return New WebhookReply With {.Status = worker.ResponseStatus, .Body = worker.ResponseBody,
                                      .SetCookie = worker.ResponseCookie, .Location = worker.ResponseLocation}
    End Function

    ' PAYPAL-WEBHOOK-RETURN-RACE-1A: webhook ORDER.APPROVED e pagina del cliente sullo stesso ordine, con l'ordine delle operazioni forzato.
    ' Chi perde la gara non deve dire che il pagamento e fallito; senza un incasso concluso nessuno deve rispondere che e riuscito.
    Private Sub VerifyCaptureRace(ByVal cookie As String)
        ' Il ritorno conclude mentre il webhook ha gia letto l'ordine APPROVED.
        Dim inner As WebhookReply = Nothing
        InsertFixture(1095, 1)
        WebhookFakeTransport.DuringOrderGet = Sub() inner = OnOtherThread(Function() ReturnPage(1095, cookie))
        Dim outer As WebhookReply = Post(ApprovedEvent("EVENT-RACE-1095", 1095))
        Observe("race_return_wins_webhook", Done(outer) AndAlso Concluded(1095, 1), outer)
        Observe("race_return_wins_return", Outcome(inner, "ok"), inner)

        ' Il webhook conclude mentre il ritorno ha gia letto l'ordine APPROVED.
        inner = Nothing
        InsertFixture(1096, 1)
        WebhookFakeTransport.DuringOrderGet = Sub() inner = OnOtherThread(Function() Post(ApprovedEvent("EVENT-RACE-1096", 1096)))
        outer = ReturnPage(1096, cookie)
        Observe("race_webhook_wins_return", Outcome(outer, "ok") AndAlso Concluded(1096, 1) AndAlso LaunchClosed(1096), outer)
        Observe("race_webhook_wins_webhook", Done(inner), inner)

        ' La stessa gara sulla pagina di avvio del pagamento (ordine PayPal gia approvato).
        inner = Nothing
        InsertFixture(1097, 1)
        WebhookFakeTransport.DuringOrderGet = Sub() inner = OnOtherThread(Function() Post(ApprovedEvent("EVENT-RACE-1097", 1097)))
        outer = GetPage("paypalcheckout.aspx", "id=1097", cookie)
        Observe("race_webhook_wins_checkout", Outcome(outer, "ok") AndAlso Concluded(1097, 1) AndAlso LaunchClosed(1097), outer)

        ' La seconda capture e rifiutata da PayPal dopo che l'altro percorso ha concluso.
        inner = Nothing
        InsertFixture(1098, 1)
        WebhookFakeTransport.DuringOrderCapture = Sub() inner = OnOtherThread(Function() Post(ApprovedEvent("EVENT-RACE-1098", 1098)))
        outer = ReturnPage(1098, cookie)
        Observe("race_refused_capture_return", Outcome(outer, "ok") AndAlso Concluded(1098, 1) AndAlso LaunchClosed(1098), outer)

        inner = Nothing
        InsertFixture(1099, 1)
        WebhookFakeTransport.DuringOrderCapture = Sub() inner = OnOtherThread(Function() ReturnPage(1099, cookie))
        outer = Post(ApprovedEvent("EVENT-RACE-1099", 1099))
        Observe("race_refused_capture_webhook", Done(outer) AndAlso Concluded(1099, 1), outer)

        inner = Nothing
        InsertFixture(1100, 1)
        WebhookFakeTransport.DuringOrderCapture = Sub() inner = OnOtherThread(Function() Post(ApprovedEvent("EVENT-RACE-1100", 1100)))
        outer = GetPage("paypalcheckout.aspx", "id=1100", cookie)
        Observe("race_refused_capture_checkout", Outcome(outer, "ok") AndAlso Concluded(1100, 1) AndAlso LaunchClosed(1100), outer)

        ' Negativo: il tentativo non e incassabile e nessuno ha pagato.
        InsertFixture(1101, 1)
        WebhookFakeTransport.DuringOrderGet = Sub() Execute("UPDATE paypal_checkout_transazioni SET Stato='PENDING' WHERE DocumentiId=1101")
        outer = ReturnPage(1101, cookie)
        Observe("race_unpaid_return_stays_ko", Outcome(outer, "ko") AndAlso State(1101).Paid = 0 AndAlso Not LaunchClosed(1101), outer)
        InsertFixture(1102, 1)
        WebhookFakeTransport.DuringOrderGet = Sub() Execute("UPDATE paypal_checkout_transazioni SET Stato='PENDING' WHERE DocumentiId=1102")
        outer = Post(ApprovedEvent("EVENT-RACE-1102", 1102))
        Observe("race_unpaid_webhook_stays_409", outer.Status = 409 AndAlso State(1102).Paid = 0 AndAlso State(1102).Events = 0, outer)
        InsertFixture(1103, 1)
        WebhookFakeTransport.DuringOrderGet = Sub() Execute("UPDATE paypal_checkout_transazioni SET Stato='PENDING' WHERE DocumentiId=1103")
        outer = GetPage("paypalcheckout.aspx", "id=1103", cookie)
        Observe("race_unpaid_checkout_stays_ko", Outcome(outer, "ko") AndAlso State(1103).Paid = 0 AndAlso Not LaunchClosed(1103), outer)

        ' Negativo: documento saldato da un altro incasso; il webhook non conferma una capture che PayPal non ha.
        InsertFixture(1104, 1)
        WebhookFakeTransport.DuringOrderGet = Sub() Execute("UPDATE documenti SET Pagato=1,IdTransazione='ALTRO-INCASSO' WHERE Id=1104")
        outer = Post(ApprovedEvent("EVENT-RACE-1104", 1104))
        Observe("race_paid_elsewhere_webhook_stays_409", outer.Status = 409 AndAlso State(1104).Events = 0 AndAlso
                State(1104).DocumentMarker = "ALTRO-INCASSO" AndAlso State(1104).TransactionState <> "COMPLETED", outer)
        ' Negativo: nemmeno la rilettura riesce (documento per la pagina, ordine PayPal per il webhook).
        InsertFixture(1105, 1)
        WebhookFakeTransport.DuringOrderGet = Sub() Execute("RENAME TABLE documenti TO documenti_hold")
        Try
            outer = ReturnPage(1105, cookie)
        Finally
            Execute("RENAME TABLE documenti_hold TO documenti")
        End Try
        Observe("race_unreadable_return_stays_ko", Outcome(outer, "ko") AndAlso State(1105).Paid = 0 AndAlso Not LaunchClosed(1105), outer)
        InsertFixture(1106, 1)
        WebhookFakeTransport.DuringOrderGet = Sub()
                                                  Execute("UPDATE paypal_checkout_transazioni SET Stato='PENDING' WHERE DocumentiId=1106")
                                                  WebhookFakeTransport.GetFailure = True
                                              End Sub
        Try
            outer = Post(ApprovedEvent("EVENT-RACE-1106", 1106))
        Finally
            WebhookFakeTransport.GetFailure = False
        End Try
        Observe("race_unreadable_webhook_stays_409", outer.Status = 409 AndAlso State(1106).Paid = 0 AndAlso State(1106).Events = 0, outer)
        WebhookFakeTransport.DuringOrderGet = Nothing
        WebhookFakeTransport.DuringOrderCapture = Nothing
    End Sub

    Private Shared Function OnOtherThread(ByVal work As Func(Of WebhookReply)) As WebhookReply
        Dim running As Task(Of WebhookReply) = Task.Factory.StartNew(work)
        If Not running.Wait(60000) Then Throw New InvalidOperationException("RACE_INNER_TIMEOUT")
        Return running.Result
    End Function

    Private Function ReturnPage(ByVal docId As Integer, ByVal cookie As String) As WebhookReply
        Return GetPage("paypalreturn.aspx", "id=" & docId & "&action=return&token=ORDER-LAB-" & docId, cookie)
    End Function

    Private Shared Function Done(ByVal reply As WebhookReply) As Boolean
        Return reply IsNot Nothing AndAlso reply.Status = 200
    End Function

    Private Shared Function Outcome(ByVal reply As WebhookReply, ByVal expected As String) As Boolean
        Return reply IsNot Nothing AndAlso reply.Status = 302 AndAlso reply.Location.EndsWith("payreturn=" & expected, StringComparison.Ordinal)
    End Function

    Private Function Concluded(ByVal docId As Integer, ByVal events As Integer) As Boolean
        Dim current As WebhookLabState = State(docId)
        Return current.Paid = 1 AndAlso current.TransactionState = "COMPLETED" AndAlso current.Events = events
    End Function

    Private Shared Function LaunchClosed(ByVal docId As Integer) As Boolean
        SyncLock PayPalWebLaunchContext.Finished
            Return PayPalWebLaunchContext.Finished.Contains(docId)
        End SyncLock
    End Function

    Private Sub Check(ByVal name As String, ByVal passed As Boolean, ByVal reply As WebhookReply)
        If Not passed Then Throw New InvalidOperationException("WEBHOOK_CASE_FAILED_" & name & "_HTTP_" & reply.Status.ToString(CultureInfo.InvariantCulture) &
                                                           "_LOG_" & LastLogCategory & "_" & LastLogException)
        _lines.Add(name & "=PASS HTTP=" & reply.Status.ToString(CultureInfo.InvariantCulture))
    End Sub

    Private Sub CheckInvariant(ByVal name As String, ByVal passed As Boolean)
        If Not passed Then Throw New InvalidOperationException("WEBHOOK_CASE_FAILED_" & name)
        _lines.Add(name & "=PASS")
    End Sub

    Private Sub Observe(ByVal name As String, ByVal passed As Boolean, ByVal reply As WebhookReply)
        If passed Then
            _lines.Add(name & "=PASS HTTP=" & reply.Status.ToString(CultureInfo.InvariantCulture))
        Else
            _failures += 1
            _lines.Add(name & "=FAIL HTTP=" & reply.Status.ToString(CultureInfo.InvariantCulture) &
                       " LOG=" & LastLogCategory & "/" & LastLogException)
        End If
    End Sub
End Class

Public Class WebhookReply
    Public Property Status As Integer
    Public Property Body As String
    Public Property SetCookie As String
    Public Property Location As String
End Class

Public Class WebhookLabState
    Public Property Paid As Integer
    Public Property PaymentState As Integer
    Public Property DocumentMarker As String
    Public Property TransactionState As String
    Public Property Events As Integer
End Class

Public Class WebhookWorkerRequest
    Inherits SimpleWorkerRequest

    Private ReadOnly _body As Byte()
    Private ReadOnly _host As String
    Private ReadOnly _signature As String
    Private ReadOnly _secure As Boolean
    Private ReadOnly _remote As String
    Private ReadOnly _verb As String
    Private ReadOnly _cookie As String
    Private ReadOnly _response As New MemoryStream()
    Public Property ResponseStatus As Integer = 200
    Public Property ResponseCookie As String = String.Empty
    Public Property ResponseLocation As String = String.Empty

    Public Sub New(ByVal body As String, ByVal host As String, ByVal signature As String,
                   ByVal secure As Boolean, ByVal remote As String,
                   Optional ByVal path As String = "paypalwebhook.aspx",
                   Optional ByVal query As String = "",
                   Optional ByVal verb As String = "POST",
                   Optional ByVal cookie As String = "")
        MyBase.New(path, query, New StringWriter(CultureInfo.InvariantCulture))
        _body = Encoding.UTF8.GetBytes(body)
        _host = host
        _signature = signature
        _secure = secure
        _remote = remote
        _verb = verb
        _cookie = cookie
    End Sub

    Public ReadOnly Property ResponseBody As String
        Get
            Return Encoding.UTF8.GetString(_response.ToArray())
        End Get
    End Property

    Public Overrides Function GetHttpVerbName() As String
        Return _verb
    End Function
    Public Overrides Function GetServerName() As String
        Return _host
    End Function
    Public Overrides Function GetLocalPort() As Integer
        Return If(_secure, 443, 80)
    End Function
    Public Overrides Function GetRemoteAddress() As String
        Return _remote
    End Function
    Public Overrides Function GetLocalAddress() As String
        Return "192.0.2.10"
    End Function
    Public Overrides Function IsSecure() As Boolean
        Return _secure
    End Function
    Public Overrides Function GetServerVariable(ByVal name As String) As String
        If String.Equals(name, "HTTPS", StringComparison.OrdinalIgnoreCase) Then Return If(_secure, "on", "off")
        If String.Equals(name, "LOCAL_ADDR", StringComparison.OrdinalIgnoreCase) Then Return GetLocalAddress()
        Return MyBase.GetServerVariable(name)
    End Function
    Public Overrides Function GetKnownRequestHeader(ByVal index As Integer) As String
        If index = HeaderContentType Then Return "application/json"
        If index = HeaderContentLength Then Return _body.Length.ToString(CultureInfo.InvariantCulture)
        If index = HeaderHost Then Return _host
        If index = HeaderCookie Then Return _cookie
        Return MyBase.GetKnownRequestHeader(index)
    End Function
    Public Overrides Function GetUnknownRequestHeaders() As String()()
        Return New String()() {
            New String() {"PAYPAL-TRANSMISSION-ID", "LAB-TRANSMISSION"},
            New String() {"PAYPAL-TRANSMISSION-TIME", "2026-09-22T12:00:00Z"},
            New String() {"PAYPAL-CERT-URL", "https://api-m.paypal.com/certs/lab"},
            New String() {"PAYPAL-AUTH-ALGO", "SHA256withRSA"},
            New String() {"PAYPAL-TRANSMISSION-SIG", _signature}}
    End Function
    Public Overrides Function GetPreloadedEntityBody() As Byte()
        Return _body
    End Function
    Public Overrides Function IsEntireEntityBodyIsPreloaded() As Boolean
        Return True
    End Function
    Public Overrides Function GetTotalEntityBodyLength() As Integer
        Return _body.Length
    End Function
    Public Overrides Sub SendStatus(ByVal statusCode As Integer, ByVal statusDescription As String)
        ResponseStatus = statusCode
    End Sub
    Public Overrides Sub SendResponseFromMemory(ByVal data As Byte(), ByVal length As Integer)
        _response.Write(data, 0, length)
    End Sub
    Public Overrides Sub SendKnownResponseHeader(ByVal index As Integer, ByVal value As String)
        CaptureResponseHeader(GetKnownResponseHeaderName(index), value)
    End Sub
    Public Overrides Sub SendUnknownResponseHeader(ByVal name As String, ByVal value As String)
        CaptureResponseHeader(name, value)
    End Sub
    Private Sub CaptureResponseHeader(ByVal name As String, ByVal value As String)
        If String.Equals(name, "Set-Cookie", StringComparison.OrdinalIgnoreCase) Then ResponseCookie = value
        If String.Equals(name, "Location", StringComparison.OrdinalIgnoreCase) Then ResponseLocation = value
    End Sub
    Public Overrides Sub SendResponseFromFile(ByVal filename As String, ByVal offset As Long, ByVal length As Long)
        Throw New InvalidOperationException("FILE_RESPONSE_NOT_EXPECTED")
    End Sub
    Public Overrides Sub SendResponseFromFile(ByVal handle As IntPtr, ByVal offset As Long, ByVal length As Long)
        Throw New InvalidOperationException("FILE_RESPONSE_NOT_EXPECTED")
    End Sub
End Class

' Ordine come lo vede PayPal quando lo si rilegge: e separato dall'evento. L'evento non e la prova, il GET si.
Public Class WebhookRemoteOrder
    Public Property Explicit As Boolean
    Public Property OrderStatus As String = "COMPLETED"
    Public Property Intent As String = "CAPTURE"
    Public Property CaptureStatus As String
    Public Property CaptureId As String
    Public Property Payee As String
    Public Property Merchant As String
    Public Property CustomId As String
    Public Property ReferenceId As String
    Public Property InvoiceId As String
    Public Property AuthorizationId As String
    Public Property OrderAmount As String = "12.34"
End Class

Public Class WebhookFakeTransport
    Implements IPayPalHttpTransport

    Public Shared ReadOnly RemoteOrders As New Dictionary(Of Integer, WebhookRemoteOrder)()

    Public Shared Function DefaultRemote(ByVal docId As Integer) As WebhookRemoteOrder
        Dim company As String = If(docId < 2000, "A", "B")
        Return New WebhookRemoteOrder With {
            .CaptureStatus = "COMPLETED", .CaptureId = "CAPTURE-LAB-" & docId,
            .Payee = If(company = "A", "a@example.invalid", "b@example.invalid"), .Merchant = "MERCHANT_" & company,
            .CustomId = "KS-DOC-" & If(company = "A", 1, 2) & "-" & docId}
    End Function

    Public Shared TotalCalls As Integer
    Public Shared VerifyCalls As Integer
    Public Shared GetCalls As Integer
    Public Shared CaptureCalls As Integer
    Public Shared AuthorizationCaptureCalls As Integer
    Public Shared VoidCalls As Integer
    Public Shared DuringAuthorizationCapture As Action
    ' PAYPAL-WEBHOOK-RETURN-RACE-1A: ganci eseguiti una volta sola per forzare l'ordine delle due richieste.
    ' GET: lo stato dell'ordine e gia stato letto, l'altro percorso gira prima della risposta. Capture: l'altro percorso gira e questa capture e rifiutata.
    Public Shared DuringOrderGet As Action
    Public Shared DuringVerify As Action
    Public Shared DuringOrderCapture As Action
    Public Shared LastCaptureRequestId As String = String.Empty
    Public Shared OAuthFailure As Boolean
    Public Shared VerifyTransportFailure As Boolean
    Public Shared GetFailure As Boolean
    Public Shared CaptureFailure As Boolean
    Private Shared ReadOnly CapturedOrders As New HashSet(Of Integer)()
    Private Shared ReadOnly CaptureRequestByDocument As New Dictionary(Of Integer, String)()
    Public Shared CaptureRequestConflict As Boolean
    Private _account As String = String.Empty

    Public Function Send(ByVal request As PayPalHttpRequestData) As PayPalHttpResponseData Implements IPayPalHttpTransport.Send
        TotalCalls += 1
        If request.Url.EndsWith("/v1/oauth2/token", StringComparison.Ordinal) Then
            If OAuthFailure Then Return New PayPalHttpResponseData With {.StatusCode = 503, .Body = "{}"}
            Dim basic As String = If(request.Authorization, String.Empty)
            If Not basic.StartsWith("Basic ", StringComparison.Ordinal) Then Return New PayPalHttpResponseData With {.StatusCode = 401, .Body = "{}"}
            Dim decoded As String = Encoding.UTF8.GetString(Convert.FromBase64String(basic.Substring(6)))
            If decoded.StartsWith("LAB_A_CLIENT:", StringComparison.Ordinal) Then _account = "A"
            If decoded.StartsWith("LAB_B_CLIENT:", StringComparison.Ordinal) Then _account = "B"
            If _account = String.Empty Then Return New PayPalHttpResponseData With {.StatusCode = 401, .Body = "{}"}
            Return New PayPalHttpResponseData With {.StatusCode = 200, .Body = "{""access_token"":""LAB_ACCESS_" & _account & """}"}
        End If
        If request.Url.EndsWith("/v1/notifications/verify-webhook-signature", StringComparison.Ordinal) Then
            VerifyCalls += 1
            Dim verifyHook As Action = DuringVerify
            If verifyHook IsNot Nothing Then verifyHook.Invoke()
            If VerifyTransportFailure Then Return New PayPalHttpResponseData With {.StatusCode = 503, .Body = "{}"}
            Dim data As IDictionary(Of String, Object) = TryCast(New JavaScriptSerializer().DeserializeObject(request.Body), IDictionary(Of String, Object))
            Dim valid As Boolean = _account <> String.Empty AndAlso request.Authorization = "Bearer LAB_ACCESS_" & _account AndAlso
                Value(data, "transmission_id") <> String.Empty AndAlso Value(data, "transmission_time") <> String.Empty AndAlso
                Value(data, "cert_url") <> String.Empty AndAlso Value(data, "auth_algo") <> String.Empty AndAlso
                Value(data, "transmission_sig") = "LAB_GOOD" AndAlso
                Value(data, "webhook_id") = "LAB-WEBHOOK-" & _account AndAlso
                TypeOf data("webhook_event") Is IDictionary(Of String, Object)
            Return New PayPalHttpResponseData With {.StatusCode = 200, .Body = If(valid, "{""verification_status"":""SUCCESS""}", "{""verification_status"":""FAILURE""}")}
        End If
        Dim payment As Match = Regex.Match(request.Url, "/v2/payments/authorizations/AUTH-LAB-(\d+)/(capture|void)$", RegexOptions.CultureInvariant)
        If payment.Success Then
            If payment.Groups(2).Value = "void" Then
                VoidCalls += 1
                Return New PayPalHttpResponseData With {.StatusCode = 204, .Body = String.Empty}
            End If
            Dim paidDoc As Integer = Integer.Parse(payment.Groups(1).Value, CultureInfo.InvariantCulture)
            AuthorizationCaptureCalls += 1
            If DuringAuthorizationCapture IsNot Nothing Then DuringAuthorizationCapture.Invoke()
            Return New PayPalHttpResponseData With {.StatusCode = 201, .Body = "{""id"":""CAPTURE-LAB-" & paidDoc & """,""status"":""COMPLETED"",""final_capture"":true,""amount"":{""value"":""12.34"",""currency_code"":""EUR""}}"}
        End If
        Dim orderMatch As Match = Regex.Match(request.Url, "/v2/checkout/orders/(ORDER-LAB-(\d+))(/capture)?$", RegexOptions.CultureInvariant)
        If orderMatch.Success Then
            Dim docId As Integer = Integer.Parse(orderMatch.Groups(2).Value, CultureInfo.InvariantCulture)
            Dim company As String = If(docId < 2000, "A", "B")
            If _account <> company OrElse request.Authorization <> "Bearer LAB_ACCESS_" & company Then
                Return New PayPalHttpResponseData With {.StatusCode = 403, .Body = "{}"}
            End If
            Dim capture As Boolean = orderMatch.Groups(3).Success
            If capture Then
                Interlocked.Increment(CaptureCalls)
                Dim captureHook As Action = DuringOrderCapture
                If captureHook IsNot Nothing Then
                    DuringOrderCapture = Nothing
                    captureHook.Invoke()
                    Return New PayPalHttpResponseData With {.StatusCode = 422, .Body = "{""name"":""UNPROCESSABLE_ENTITY"",""details"":[{""issue"":""PREVIOUS_REQUEST_IN_PROGRESS""}]}"}
                End If
                SyncLock CapturedOrders
                    Dim priorRequest As String = Nothing
                    If CaptureRequestByDocument.TryGetValue(docId, priorRequest) Then
                        If Not String.Equals(priorRequest, request.RequestId, StringComparison.Ordinal) Then
                            CaptureRequestConflict = True
                            Return New PayPalHttpResponseData With {.StatusCode = 409, .Body = "{}"}
                        End If
                    Else
                        CaptureRequestByDocument(docId) = request.RequestId
                    End If
                    LastCaptureRequestId = request.RequestId
                End SyncLock
                If CaptureFailure Then Return New PayPalHttpResponseData With {.StatusCode = 503, .Body = "{}"}
                SyncLock CapturedOrders
                    CapturedOrders.Add(docId)
                End SyncLock
                Return New PayPalHttpResponseData With {.StatusCode = 201, .Body = OrderRepresentation(docId, True)}
            End If
            GetCalls += 1
            If GetFailure Then Return New PayPalHttpResponseData With {.StatusCode = 503, .Body = "{}"}
            Dim previouslyCaptured As Boolean
            SyncLock CapturedOrders
                previouslyCaptured = CapturedOrders.Contains(docId)
            End SyncLock
            Dim orderBody As String = OrderRepresentation(docId, previouslyCaptured)
            Dim getHook As Action = DuringOrderGet
            If getHook IsNot Nothing Then
                DuringOrderGet = Nothing
                getHook.Invoke()
            End If
            Return New PayPalHttpResponseData With {.StatusCode = 200, .Body = orderBody}
        End If
        Return New PayPalHttpResponseData With {.StatusCode = 503, .Body = "{}"}
    End Function

    Public Shared Function LogicalCaptureCount() As Integer
        SyncLock CapturedOrders
            Return CapturedOrders.Count
        End SyncLock
    End Function

    Private Shared Function Value(ByVal data As IDictionary(Of String, Object), ByVal key As String) As String
        If data Is Nothing OrElse Not data.ContainsKey(key) OrElse data(key) Is Nothing Then Return String.Empty
        Return Convert.ToString(data(key), CultureInfo.InvariantCulture).Trim()
    End Function

    Private Shared Function OrderRepresentation(ByVal docId As Integer, ByVal captured As Boolean) As String
        Dim company As String = If(docId < 2000, "A", "B")
        Dim companyId As Integer = If(company = "A", 1, 2)
        Dim orderId As String = "ORDER-LAB-" & docId.ToString(CultureInfo.InvariantCulture)
        Dim remote As WebhookRemoteOrder = Nothing
        SyncLock RemoteOrders
            RemoteOrders.TryGetValue(docId, remote)
        End SyncLock
        If remote IsNot Nothing Then Return RemoteRepresentation(docId, remote)
        Dim unit As New Dictionary(Of String, Object) From {
            {"reference_id", "KS-" & companyId & "-" & docId},
            {"custom_id", "KS-DOC-" & companyId & "-" & docId},
            {"invoice_id", "KS-INV-" & companyId & "-" & docId},
            {"amount", New Dictionary(Of String, Object) From {{"value", "12.34"}, {"currency_code", "EUR"}}},
            {"payee", New Dictionary(Of String, Object) From {
                {"email_address", If(company = "A", "a@example.invalid", "b@example.invalid")},
                {"merchant_id", "MERCHANT_" & company}}}
        }
        If captured Then
            unit("payments") = New Dictionary(Of String, Object) From {
                {"captures", New Object() {New Dictionary(Of String, Object) From {
                    {"id", "CAPTURE-LAB-" & docId}, {"status", "COMPLETED"},
                    {"amount", New Dictionary(Of String, Object) From {{"value", "12.34"}, {"currency_code", "EUR"}}}}}}
            }
        End If
        Dim root As New Dictionary(Of String, Object) From {
            {"id", orderId}, {"status", If(captured, "COMPLETED", "APPROVED")},
            {"intent", "CAPTURE"}, {"purchase_units", New Object() {unit}}
        }
        Return New JavaScriptSerializer().Serialize(root)
    End Function

    Private Shared Function RemoteRepresentation(ByVal docId As Integer, ByVal remote As WebhookRemoteOrder) As String
        Dim companyId As Integer = If(docId < 2000, 1, 2)
        Dim unit As New Dictionary(Of String, Object) From {
            {"reference_id", If(remote.ReferenceId, "KS-" & companyId & "-" & docId)},
            {"custom_id", remote.CustomId},
            {"invoice_id", If(remote.InvoiceId, "KS-INV-" & companyId & "-" & docId)},
            {"amount", New Dictionary(Of String, Object) From {{"value", remote.OrderAmount}, {"currency_code", "EUR"}}},
            {"payee", New Dictionary(Of String, Object) From {{"email_address", remote.Payee}, {"merchant_id", remote.Merchant}}}
        }
        Dim payments As New Dictionary(Of String, Object)()
        If remote.AuthorizationId IsNot Nothing Then
            payments("authorizations") = New Object() {New Dictionary(Of String, Object) From {
                {"id", remote.AuthorizationId}, {"status", If(remote.CaptureStatus Is Nothing, "CREATED", "CAPTURED")},
                {"amount", New Dictionary(Of String, Object) From {{"value", "12.34"}, {"currency_code", "EUR"}}}}}
        End If
        If remote.CaptureStatus IsNot Nothing Then
            payments("captures") = New Object() {New Dictionary(Of String, Object) From {
                {"id", remote.CaptureId}, {"status", remote.CaptureStatus},
                {"amount", New Dictionary(Of String, Object) From {{"value", "12.34"}, {"currency_code", "EUR"}}}}}
        End If
        If payments.Count > 0 Then unit("payments") = payments
        Dim root As New Dictionary(Of String, Object) From {
            {"id", "ORDER-LAB-" & docId}, {"status", remote.OrderStatus},
            {"intent", remote.Intent}, {"purchase_units", New Object() {unit}}
        }
        Return New JavaScriptSerializer().Serialize(root)
    End Function
End Class
#End If
