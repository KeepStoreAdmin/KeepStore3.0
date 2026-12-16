Option Strict On
Option Explicit On

Imports System
Imports System.Configuration
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' PAYPAL-PAYFIRST-EMAIL-SERVER-1A: conferma d'ordine del pay-first inviata dal server, anche se il cliente non torna. La chiamano il webhook,
' il ricontrollo del pagamento e il ritorno del cliente: la presa sul tentativo la rende unica. Nessun dato viene da sessione o richiesta.
Public NotInheritable Class PayPalPayFirstOrderEmail
    Private Sub New()
    End Sub

    ' Non lancia mai: l'esito del pagamento non dipende dall'e-mail. True solo se questa chiamata ha preso l'invio e lo ha passato al trasporto.
    Public Shared Function TrySend(ByVal documentId As Integer) As Boolean
        Dim companyId As Integer = 0
        Dim emailPhase As String = "tenant-validation"
        Dim emailFailureCode As String = "ORDER_EMAIL_BUILD_FAILURE"
        Try
            Dim attempt As PayPalAttemptRecord = PayPalPaymentAttempts.LoadForSystemByDocumentId(documentId)
            If attempt Is Nothing OrElse Not PayPalPaymentAttempts.IsOrderEmailDue(attempt) Then Return False
            companyId = attempt.AziendeId
            Dim doc As PayPalPaymentDocumentInfo = PayPalPaymentState.LoadDocumentForPayment(documentId)
            If doc Is Nothing OrElse Not doc.Exists OrElse doc.Pagato <> 1 Then Return False

            Dim identity As New OrderStorefrontIdentity With {
                .DatabaseScopeKey = attempt.DatabaseScopeKey,
                .CompanyId = attempt.AziendeId,
                .LoginId = attempt.LoginId,
                .UtentiId = attempt.UtentiId
            }
            Dim request As TenantEmailDeliveryRequest
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                ' Account non piu valido per l'azienda: nessuna e-mail e la presa resta libera.
                If Not OrderStorefrontContext.VerifyAccount(conn, Nothing, identity) Then
                    Log("result=failed phase=" & emailPhase & " code=ORDER_EMAIL_ACCOUNT_SCOPE_INVALID", companyId, documentId)
                    Return False
                End If
                Dim inputs As OrderConfirmationEmailInputs = LoadInputs(conn, attempt.LoginId, attempt.DocumentiId, attempt.AziendeId, attempt.UtentiId)
                If inputs Is Nothing Then
                    Log("result=failed phase=" & emailPhase & " code=ORDER_EMAIL_COMPANY_SITE_MISSING", companyId, documentId)
                    Return False
                End If
                request = OrderConfirmationEmail.Build(conn, documentId, If(doc.TipoDocumentiId = 2, "Preventivo", "Ordine"), doc.DocumentNumber,
                                                       String.Empty, identity, inputs, emailPhase, emailFailureCode)
            End Using

            ' La presa solo a messaggio pronto: un errore di composizione non brucia l'invio. Dopo la presa c'e un solo tentativo.
            If Not PayPalPaymentAttempts.ClaimOrderEmail(attempt.Id, attempt.AziendeId) Then Return False
            emailPhase = "transport-send"
            emailFailureCode = "ORDER_EMAIL_DELIVERY_FAILURE"
            Dim deliveryResult As EmailDeliveryResult = New TenantEmailDeliveryService().Deliver(request)
            KeepStoreLog.Info("ordine-email", OrderEmailDeliveryDiagnostics.BuildResultLog(request.AziendaId, documentId, deliveryResult), HttpContext.Current)
            Return True
        Catch ex As Exception
            Log("result=failed phase=" & emailPhase & " code=" & emailFailureCode & " type=" & ex.GetType().Name, companyId, documentId)
            Return False
        End Try
    End Function

    ' Ingressi dal documento e dall'account; il modo IVA con la stessa regola di Page.master. La usa anche la carta (BANCASELLA-EMAIL-AFTER-PAYMENT-1A).
    Public Shared Function LoadInputs(ByVal conn As MySqlConnection, ByVal loginId As Long, ByVal documentId As Integer,
                                      ByVal companyId As Integer, ByVal utentiId As Long) As OrderConfirmationEmailInputs
        ' Senza il sito dell'azienda i collegamenti userebbero l'indirizzo della richiesta, che puo essere di un'altra azienda: non si invia.
        Const sql As String =
            "SELECT COALESCE(d.UtentiIndirizziId,0) AS IndirizzoId, a.IvaTipo AS IvaAzienda, v.IvaTipo AS IvaAccount " &
            "FROM documenti d INNER JOIN aziende a ON a.id=d.AziendeId INNER JOIN vlogin v ON v.id=?loginId AND v.AziendeID=d.AziendeId " &
            "WHERE d.Id=?id AND d.AziendeId=?aziendaId AND d.UtentiId=?utentiId AND (COALESCE(a.URL1,'')<>'' OR COALESCE(a.URL2,'')<>'') LIMIT 1"
        Using command As New MySqlCommand(sql, conn)
            command.Parameters.Add("?loginId", MySqlDbType.Int64).Value = loginId
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = companyId
            command.Parameters.Add("?utentiId", MySqlDbType.Int64).Value = utentiId
            Using reader As MySqlDataReader = command.ExecuteReader()
                If Not reader.Read() Then Return Nothing
                Dim addressId As Integer = Convert.ToInt32(reader("IndirizzoId"), CultureInfo.InvariantCulture)
                Dim tenantMode As StorefrontVatDisplayMode = StorefrontPriceDisplayContextProvider.NormalizeTenantDisplayMode(reader("IvaAzienda"), HttpContext.Current)
                Return New OrderConfirmationEmailInputs() With {
                    .FromDocument = True,
                    .IvaTipo = CInt(StorefrontPriceDisplayContextProvider.ResolveDisplayMode(reader("IvaAccount"), tenantMode)),
                    .AddressId = If(addressId > 0, CObj(addressId), Nothing),
                    .AddressUtentiId = utentiId
                }
            End Using
        End Using
    End Function

    Private Shared Sub Log(ByVal message As String, ByVal companyId As Integer, ByVal documentId As Integer)
        KeepStoreLog.Info("ordine-email", message & " aziendaId=" & companyId.ToString(CultureInfo.InvariantCulture) &
                          " documentId=" & documentId.ToString(CultureInfo.InvariantCulture), HttpContext.Current)
    End Sub
End Class
