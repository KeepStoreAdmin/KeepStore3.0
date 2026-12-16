Option Strict On
Option Explicit On

Imports System
Imports System.Configuration
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' BANCASELLA-EMAIL-AFTER-PAYMENT-1A: invio della conferma rinviata, dalla notifica server-to-server della banca (nessuna sessione).
' Parte solo sulla transizione a pagato, che avviene una volta per documento. Regole in KeepStoreCardOrderEmailPolicy.vb.
Public NotInheritable Class KeepStoreCardOrderEmail
    Private Sub New()
    End Sub

    ' Non lancia mai: l'esito del pagamento, gia scritto, non dipende dall'e-mail. Un solo tentativo, come la conferma alla creazione.
    Public Shared Sub TrySendAfterPayment(ByVal connectionString As String, ByVal decision As BancaSellaCallbackDecision)
        If decision Is Nothing OrElse decision.Action <> BancaSellaCallbackAction.MarkPaid Then Return
        Dim companyId As Integer = 0
        Dim emailPhase As String = "tenant-validation"
        Dim emailFailureCode As String = "ORDER_EMAIL_BUILD_FAILURE"
        Try
            Dim request As TenantEmailDeliveryRequest
            Using conn As New MySqlConnection(connectionString)
                conn.Open()
                Dim facts As CardOrderEmailFacts = KeepStoreCardOrderEmailPolicy.LoadDue(conn, Nothing, decision.DocumentId)
                If facts Is Nothing Then Return
                companyId = facts.CompanyId

                Dim identity As New OrderStorefrontIdentity With {
                    .DatabaseScopeKey = StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(),
                    .CompanyId = facts.CompanyId,
                    .LoginId = facts.LoginId,
                    .UtentiId = facts.UtentiId
                }
                If Not OrderStorefrontContext.VerifyAccount(conn, Nothing, identity) Then
                    Log("result=failed phase=" & emailPhase & " code=ORDER_EMAIL_ACCOUNT_SCOPE_INVALID", companyId, decision.DocumentId)
                    Return
                End If
                Dim inputs As OrderConfirmationEmailInputs = PayPalPayFirstOrderEmail.LoadInputs(conn, facts.LoginId, facts.DocumentId, facts.CompanyId, facts.UtentiId)
                If inputs Is Nothing Then
                    Log("result=failed phase=" & emailPhase & " code=ORDER_EMAIL_COMPANY_SITE_MISSING", companyId, decision.DocumentId)
                    Return
                End If
                request = OrderConfirmationEmail.Build(conn, facts.DocumentId, "Ordine", facts.DocumentNumber, String.Empty, identity, inputs, emailPhase, emailFailureCode)
            End Using

            emailPhase = "transport-send"
            emailFailureCode = "ORDER_EMAIL_DELIVERY_FAILURE"
            Dim deliveryResult As EmailDeliveryResult = New TenantEmailDeliveryService().Deliver(request)
            KeepStoreLog.Info("ordine-email", OrderEmailDeliveryDiagnostics.BuildResultLog(request.AziendaId, decision.DocumentId, deliveryResult), HttpContext.Current)
        Catch ex As Exception
            Log("result=failed phase=" & emailPhase & " code=" & emailFailureCode & " type=" & ex.GetType().Name, companyId, decision.DocumentId)
        End Try
    End Sub

    Private Shared Sub Log(ByVal message As String, ByVal companyId As Integer, ByVal documentId As Integer)
        Try
            KeepStoreLog.Info("ordine-email", message & " aziendaId=" & companyId.ToString(CultureInfo.InvariantCulture) &
                              " documentId=" & documentId.ToString(CultureInfo.InvariantCulture), HttpContext.Current)
        Catch
        End Try
    End Sub
End Class
