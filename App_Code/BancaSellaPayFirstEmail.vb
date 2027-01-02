Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' BANCASELLA-PAY-FIRST-S2S-1A: e-mail dopo la risposta della banca. Ordine creato = la conferma di sempre, una sola volta (solo chi lo crea);
' pagamento senza ordine = un avviso al negozio. Nessuna sessione. Non lancia mai: l'esito del pagamento e gia scritto.
Public NotInheritable Class BancaSellaPayFirstEmail
    Private Sub New()
    End Sub

    Public Shared Sub Dispatch(ByVal connectionString As String, ByVal result As CardPayFirstResult)
        If result Is Nothing Then Return
        Try
            If result.Outcome = CardPayFirstOutcome.Created Then SendConfirmation(connectionString, result)
            If result.Outcome = CardPayFirstOutcome.Pending OrElse result.Outcome = CardPayFirstOutcome.NoOrder Then
                ' Il segno vale per lo stato a cui si riferisce: provvisorio (PAGATO) e definitivo (SENZA_ORDINE) sono due avvisi diversi.
                Dim state As String = If(result.Outcome = CardPayFirstOutcome.Pending, BancaSellaPayFirst.StatePaid, BancaSellaPayFirst.StateNoOrder)
                If result.AttemptId > 0 AndAlso BancaSellaPayFirst.ClaimNotice(connectionString, result.AttemptId, False, state) Then
                    Dim sent As Boolean = False
                    Try
                        sent = SendShopNotice(connectionString, result, Explain(result))
                    Finally
                        If Not sent Then BancaSellaPayFirst.ClaimNotice(connectionString, result.AttemptId, True, state)
                    End Try
                End If
            End If
            If result.SecondCharge Then SendShopNotice(connectionString, result, "La banca ha confermato un secondo incasso sullo stesso pagamento: uno dei due va rimborsato.")
        Catch ex As Exception
            Log("result=failed code=PAYFIRST_EMAIL type=" & ex.GetType().Name, result)
        End Try
    End Sub

    ' Ripresa dei pagamenti rimasti senza ordine (anche di altri clienti) con le relative e-mail.
    Public Shared Sub SweepAndDispatch(ByVal connectionString As String, ByVal companyId As Integer)
        For Each result As CardPayFirstResult In BancaSellaPayFirst.Sweep(connectionString, companyId)
            Dispatch(connectionString, result)
        Next
    End Sub

    Public Shared Function Explain(ByVal result As CardPayFirstResult) As String
        If result.Outcome = CardPayFirstOutcome.Pending Then Return "L'ordine non e stato ancora registrato per un errore temporaneo: il sito riprova da solo. Se entro un'ora non lo vedi fra gli ordini, controlla."
        Select Case result.Reason
            Case "GIACENZA"
                Return "La merce non e piu disponibile."
            Case "CARRELLO"
                Return "Il carrello del cliente e cambiato mentre pagava."
            Case "TOTALE", "IMPORTO"
                Return "L'importo pagato non corrisponde al totale dell'ordine."
            Case BancaSellaPayFirst.ReasonNotified
                Return "Il pagamento e stato confermato dopo che ti avevamo gia segnalato questo riferimento. Se hai gia inserito l'ordine dal gestionale non inserirlo di nuovo."
            Case "ACCOUNT"
                Return "L'account del cliente non e piu valido."
            Case Else
                Return "L'ordine non puo essere registrato (" & result.Reason & ")."
        End Select
    End Function

    Private Shared Sub SendConfirmation(ByVal connectionString As String, ByVal result As CardPayFirstResult)
        Dim phase As String = "tenant-validation"
        Dim code As String = "ORDER_EMAIL_BUILD_FAILURE"
        Dim identity As New OrderStorefrontIdentity With {
            .DatabaseScopeKey = StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(),
            .CompanyId = result.CompanyId,
            .LoginId = result.LoginId,
            .UtentiId = result.UtentiId
        }
        Dim request As TenantEmailDeliveryRequest
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            If Not OrderStorefrontContext.VerifyAccount(connection, Nothing, identity) Then Log("result=failed code=ORDER_EMAIL_ACCOUNT_SCOPE_INVALID", result) : Return
            Dim inputs As OrderConfirmationEmailInputs = PayPalPayFirstOrderEmail.LoadInputs(connection, result.LoginId, result.DocumentId, result.CompanyId, result.UtentiId)
            If inputs Is Nothing Then Log("result=failed code=ORDER_EMAIL_COMPANY_SITE_MISSING", result) : Return
            request = OrderConfirmationEmail.Build(connection, result.DocumentId, "Ordine", result.DocumentNumber, String.Empty, identity, inputs, phase, code)
        End Using
        Dim delivery As EmailDeliveryResult = New TenantEmailDeliveryService().Deliver(request)
        KeepStoreLog.Info("ordine-email", OrderEmailDeliveryDiagnostics.BuildResultLog(request.AziendaId, result.DocumentId, delivery), HttpContext.Current)
    End Sub

    ' SITE-CARD-PAYMENTS-1A: avviso al negozio per l'ordine nato prima del pagamento (regole in BancaSellaCallback.ShopNotice). Non lancia mai.
    Public Shared Sub TrySendCallbackNotice(ByVal connectionString As String, ByVal decision As BancaSellaCallbackDecision, ByVal fields As BancaSellaDecrypted)
        Dim result As New CardPayFirstResult()
        Try
            Dim explanation As String = BancaSellaCallback.ShopNotice(decision, fields)
            If explanation.Length = 0 Then Return
            Dim noticeKey As String = BancaSellaCallback.UnlinkedNoticeKey(decision, fields)
            If BancaSellaCallback.NoticeAlreadySent(connectionString, noticeKey) Then Return
            result.CompanyId = decision.NoticeCompanyId
            result.DocumentId = decision.DocumentId
            Dim reference As String = BancaSellaCallback.SanitizeOutcome(fields.ShopTransactionId)
            Dim sent As Boolean = DeliverShopNotice(connectionString, result, reference, {
                "Un pagamento con carta richiede un tuo controllo.",
                explanation,
                "Ordine: " & reference,
                "Importo confermato dalla banca: " & BancaSellaCallback.SanitizeOutcome(fields.Amount) & " euro",
                "Operazione della banca: " & BancaSellaCallback.SanitizeOutcome(fields.BankTransactionId)})
            If sent AndAlso noticeKey.Length > 0 Then BancaSellaCallback.WriteLog(connectionString, String.Empty, noticeKey)
        Catch ex As Exception
            Log("result=failed code=CARD_NOTICE type=" & ex.GetType().Name, result)
        End Try
    End Sub

    Private Shared Function SendShopNotice(ByVal connectionString As String, ByVal result As CardPayFirstResult, ByVal explanation As String) As Boolean
        Dim reference As String = If(result.Reference.Length > 0, result.Reference, "PF" & result.AttemptId.ToString(CultureInfo.InvariantCulture))
        Return DeliverShopNotice(connectionString, result, reference, {
            "Un pagamento con carta richiede un tuo controllo.",
            explanation,
            "Riferimento del pagamento in Banca Sella: " & reference,
            "Importo: " & result.Amount.ToString("0.00", CultureInfo.InvariantCulture) & " euro",
            "Codice cliente: " & result.UtentiId.ToString(CultureInfo.InvariantCulture),
            "Se l'ordine non si puo evadere, rimborsa il pagamento dal pannello della banca; altrimenti inserisci l'ordine dal gestionale."})
    End Function

    Private Shared Function DeliverShopNotice(ByVal connectionString As String, ByVal result As CardPayFirstResult, ByVal reference As String, ByVal lines As String()) As Boolean
        Return SendToShop(connectionString, result.CompanyId, result.DocumentId, "Pagamento con carta " & reference & " da controllare", "cardpayfirst-" & reference, lines)
    End Function

    ' E-mail all'indirizzo del negozio (aziende.email). True solo se consegnata al server di posta.
    Public Shared Function SendToShop(ByVal connectionString As String, ByVal companyId As Integer, ByVal documentId As Integer, ByVal subject As String,
                                      ByVal correlation As String, ByVal lines As String()) As Boolean
        Dim shopAddress As String = String.Empty
        Using connection As New MySqlConnection(connectionString)
            connection.Open()
            Using command As New MySqlCommand("SELECT COALESCE(email,'') FROM aziende WHERE id=?id", connection)
                command.Parameters.Add("?id", MySqlDbType.Int32).Value = companyId
                shopAddress = Convert.ToString(command.ExecuteScalar(), CultureInfo.InvariantCulture).Trim()
            End Using
        End Using
        If shopAddress.Length = 0 Then
            KeepStoreLog.Info("ordine-email", "result=failed code=PAYFIRST_NOTICE_NO_ADDRESS aziendaId=" & companyId.ToString(CultureInfo.InvariantCulture), HttpContext.Current)
            Return False
        End If
        Dim request As New TenantEmailDeliveryRequest() With {
            .AziendaId = companyId,
            .CorrelationId = correlation & "-" & Guid.NewGuid().ToString("N"),
            .Classification = TenantEmailMessageClassifications.OrderConfirmation,
            .Subject = subject,
            .PlainTextBody = String.Join(Environment.NewLine, lines),
            .HtmlBody = "<p>" & String.Join("</p><p>", Array.ConvertAll(lines, Function(line) HttpUtility.HtmlEncode(line))) & "</p>"
        }
        request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = shopAddress, .DisplayName = shopAddress})
        Dim delivery As EmailDeliveryResult = New TenantEmailDeliveryService().Deliver(request)
        KeepStoreLog.Info("ordine-email", OrderEmailDeliveryDiagnostics.BuildResultLog(companyId, documentId, delivery), HttpContext.Current)
        Return delivery IsNot Nothing AndAlso delivery.Status = EmailTransportOperationStatus.Succeeded
    End Function

    Private Shared Sub Log(ByVal message As String, ByVal result As CardPayFirstResult)
        Try
            KeepStoreLog.Info("ordine-email", message & " aziendaId=" & result.CompanyId.ToString(CultureInfo.InvariantCulture) &
                              " tentativo=" & result.AttemptId.ToString(CultureInfo.InvariantCulture), HttpContext.Current)
        Catch
        End Try
    End Sub
End Class
