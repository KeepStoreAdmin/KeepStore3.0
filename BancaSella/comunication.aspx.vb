Imports System.Data
Imports System.Xml
Imports it.sella.ecomms2s

' Chiamata server-to-server della banca: l'unica che scrive lo stato del pagamento. Le regole stanno in App_Code/BancaSellaCallback.vb
' (BANCASELLA-CALLBACK-AUTH-1A): negozio configurato e dell'azienda del documento, una sola transazione, mai un passo indietro.
Partial Class BancaSella_comunication
    Inherits System.Web.UI.Page

    Private Sub form1_Load(sender As Object, e As EventArgs) Handles form1.Load
        Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        Dim ipClient As String = Request.UserHostAddress
        Try
            Dim shopLogin As String = Request.QueryString("a")
            Dim encrypted As String = Request.QueryString("b")
            If String.IsNullOrWhiteSpace(shopLogin) OrElse String.IsNullOrWhiteSpace(encrypted) Then Exit Sub
            shopLogin = shopLogin.Trim()

            ' SITE-CARD-PAYMENTS-1A: finche l'esito non e registrato la risposta e 500, cosi un errore temporaneo (database, servizio della banca) non passa
            ' per "ricevuto" e la notifica si puo ripetere. 200 = registrato, gia registrato o rifiutato in modo definitivo.
            Response.StatusCode = 500

            ' Il servizio della banca si chiama solo per un negozio configurato: nessuna decifratura per conto di altri.
            If Not BancaSellaCallback.LoginIsConfigured(connectionString, shopLogin) Then
                Response.StatusCode = 200
                BancaSellaCallback.WriteLog(connectionString, ipClient, "BancaSella S2S rifiutato: negozio non configurato")
                Exit Sub
            End If

            Dim objCrypt As New WSCryptDecrypt()
            Dim decryptedData As XmlNode = objCrypt.Decrypt(shopLogin, encrypted)
            Dim fields As BancaSellaDecrypted = BancaSellaCallback.ReadFields(decryptedData)
            If Not BancaSellaCallback.HasPaymentData(fields) Then
                BancaSellaCallback.WriteLog(connectionString, ipClient, BancaSellaCallback.DescribeForLog("S2S risposta della banca senza dati del pagamento", Nothing, fields))
                Exit Sub
            End If
            Dim noticeCompany As Integer = 0
            ' BANCASELLA-PAY-FIRST-S2S-1A: pagamento avviato senza documento: la conferma della banca crea l'ordine.
            Dim attemptKey As String = Nothing
            Dim site As String = Nothing
            If BancaSellaPayFirst.TryParseCustomInfo(fields.CustomInfo, attemptKey, site) Then
                ' Resta 500 se la registrazione fallisce o l'ordine e da riprovare.
                Dim payFirst As CardPayFirstResult = BancaSellaPayFirst.ProcessBankResult(connectionString, shopLogin, fields)
                BancaSellaCallback.WriteLog(connectionString, ipClient, BancaSellaCallback.DescribeForLog(
                    "S2S ordine dopo il pagamento tentativo=" & payFirst.AttemptId.ToString() & " stato=" & payFirst.Outcome.ToString() & " " & payFirst.Reason, Nothing, fields))
                BancaSellaPayFirstEmail.Dispatch(connectionString, payFirst)
                If payFirst.Outcome <> CardPayFirstOutcome.Pending Then Response.StatusCode = 200
                noticeCompany = payFirst.CompanyId
            Else
                Dim decision As BancaSellaCallbackDecision = BancaSellaCallback.ProcessServerCallback(connectionString, shopLogin, fields)
                Response.StatusCode = 200
                BancaSellaCallback.WriteLog(connectionString, ipClient, BancaSellaCallback.DescribeForLog("S2S", decision, fields))
                ' BANCASELLA-EMAIL-AFTER-PAYMENT-1A: conferma d'ordine rinviata al pagamento (solo sulla transizione a pagato, non lancia mai).
                KeepStoreCardOrderEmail.TrySendAfterPayment(connectionString, decision)
                BancaSellaPayFirstEmail.TrySendCallbackNotice(connectionString, decision, fields)
                noticeCompany = decision.NoticeCompanyId
            End If
            ' A ogni notifica si riprovano i pagamenti rimasti senza ordine della stessa azienda (non lancia mai).
            If noticeCompany > 0 Then BancaSellaPayFirstEmail.SweepAndDispatch(connectionString, noticeCompany)
        Catch ex As Exception
            ' Solo il tipo e il messaggio dell'errore, mai lo stack ne i dati della richiesta.
            BancaSellaCallback.WriteLog(connectionString, ipClient, "Errore comunication -> " & ex.GetType().Name & ": " & BancaSellaCallback.SanitizeOutcome(ex.Message))
        End Try
    End Sub

End Class
