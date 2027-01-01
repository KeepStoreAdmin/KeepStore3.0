Imports System.Data
Imports System.Xml
Imports it.sella.ecomms2s

' Ritorno del cliente dalla pagina della banca: registra l'esito e, se la notifica server-to-server si e persa, un pagamento riuscito e riconosciuto
' (SITE-STALLED-PAYMENTS-1A, regole in BancaSellaCallback.ProcessCustomerReturn),
' e riporta il cliente al dettaglio del suo ordine. Regole in App_Code/BancaSellaCallback.vb (BANCASELLA-CALLBACK-AUTH-1A): l'host indicato
' all'avvio vale solo se e un host dell'azienda del documento, altrimenti si resta sull'host corrente.
Partial Class BancaSella_responseClient
    Inherits System.Web.UI.Page
    Public shopTransactionID As String = ""
    Public errore As String = "Pagamento non completato. Puoi riprovare dall'ordine o contattare l'assistenza."

    ' BANCASELLA-PAY-FIRST-S2S-1A: messaggio senza «errore» quando il pagamento e riuscito o in attesa (la pagina lo mostra al posto della tabella).
    Public avviso As String = ""

    Private Sub BancaSella_responseClientError_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        Dim ipClient As String = Request.UserHostAddress
        Dim documentId As Integer = 0
        Dim site As String = ""
        Dim isCoupon As Boolean = False
        Dim parsed As Boolean = False
        Dim paid As Boolean = False
        Dim controlCode As String = ""
        Dim payFirst As CardPayFirstResult = Nothing
        Try
            Dim shopLogin As String = Request.QueryString("a")
            Dim encrypted As String = Request.QueryString("b")
            If Not String.IsNullOrWhiteSpace(shopLogin) AndAlso Not String.IsNullOrWhiteSpace(encrypted) Then
                shopLogin = shopLogin.Trim()
                If BancaSellaCallback.IsKnownLogin(connectionString, shopLogin) Then
                    Dim objCrypt As New WSCryptDecrypt()
                    Dim decryptedData As XmlNode = objCrypt.Decrypt(shopLogin, encrypted)
                    Dim fields As BancaSellaDecrypted = BancaSellaCallback.ReadFields(decryptedData)
                    Dim attemptKey As String = Nothing
                    Dim paySite As String = Nothing
                    If BancaSellaPayFirst.TryParseCustomInfo(fields.CustomInfo, attemptKey, paySite) Then
                        ' BANCASELLA-PAY-FIRST-S2S-1A: stessi dati cifrati dalla banca e stesso metodo ripetibile della notifica.
                        site = paySite
                        payFirst = BancaSellaPayFirst.ProcessBankResult(connectionString, shopLogin, fields)
                        BancaSellaCallback.WriteLog(connectionString, ipClient, BancaSellaCallback.DescribeForLog(
                            "ritorno del cliente tentativo=" & payFirst.AttemptId.ToString() & " stato=" & payFirst.Outcome.ToString(), Nothing, fields))
                        BancaSellaPayFirstEmail.Dispatch(connectionString, payFirst)
                    Else
                        parsed = BancaSellaCallback.TryParseCustomInfo(fields.CustomInfo, documentId, site, isCoupon)
                        paid = String.Equals(fields.TransactionResult, "OK", StringComparison.OrdinalIgnoreCase)
                        controlCode = fields.ShopTransactionId
                        Dim decision As New BancaSellaCallbackDecision() With {.Action = BancaSellaCallbackAction.NoChange, .DocumentId = documentId}
                        BancaSellaCallback.WriteLog(connectionString, ipClient, BancaSellaCallback.DescribeForLog("ritorno del cliente", decision, fields))
                        If paid AndAlso parsed AndAlso Not isCoupon Then RecordReturn(connectionString, ipClient, shopLogin, fields)
                    End If
                Else
                    BancaSellaCallback.WriteLog(connectionString, ipClient, "BancaSella ritorno del cliente rifiutato: negozio non configurato")
                End If
            End If
        Catch ex As Exception
            BancaSellaCallback.WriteLog(connectionString, ipClient, "Errore ResponseClient -> " & ex.GetType().Name & ": " & BancaSellaCallback.SanitizeOutcome(ex.Message))
            errore = "Non e' stato possibile completare la verifica del pagamento. Puoi riprovare dall'ordine o contattare l'assistenza."
            parsed = False
        End Try
        If payFirst IsNot Nothing Then
            ReturnFromPayFirst(connectionString, payFirst, site)
            Return
        End If
        If Not parsed Then Return

        If isCoupon Then
            ' Flusso dei coupon (in standby): stessa destinazione di sempre, ma sull'host corrente.
            Response.Redirect("~/pagamento.aspx?cod_controllo=" & HttpUtility.UrlEncode(controlCode) & "&bancasella=true", False)
        Else
            Dim host As String = BancaSellaCallback.ChooseReturnHost(site, BancaSellaCallback.LoadCompanyHosts(connectionString, documentId))
            Response.Redirect(BancaSellaCallback.BuildReturnUrl(host, documentId, paid), False)
        End If
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    ' Un errore qui non toglie al cliente il ritorno al suo ordine: la notifica della banca o il controllo dei pagamenti fermi fanno il resto.
    Private Shared Sub RecordReturn(ByVal connectionString As String, ByVal ipClient As String, ByVal shopLogin As String, ByVal fields As BancaSellaDecrypted)
        Try
            Dim decision As BancaSellaCallbackDecision = BancaSellaCallback.ProcessCustomerReturn(connectionString, shopLogin, fields)
            BancaSellaCallback.WriteLog(connectionString, ipClient, BancaSellaCallback.DescribeForLog("ritorno registrato", decision, fields))
            KeepStoreCardOrderEmail.TrySendAfterPayment(connectionString, decision)
            BancaSellaPayFirstEmail.TrySendCallbackNotice(connectionString, decision, fields)
        Catch ex As Exception
            BancaSellaCallback.WriteLog(connectionString, ipClient, "Errore ritorno non registrato -> " & ex.GetType().Name & ": " & BancaSellaCallback.SanitizeOutcome(ex.Message))
        End Try
    End Sub

    Private Sub ReturnFromPayFirst(ByVal connectionString As String, ByVal payFirst As CardPayFirstResult, ByVal site As String)
        Dim host As String = BancaSellaCallback.ChooseReturnHost(site, BancaSellaPayFirst.LoadCompanyHosts(connectionString, payFirst.CompanyId))
        Dim outcome As CardPayFirstOutcome = payFirst.Outcome
        If outcome = CardPayFirstOutcome.Created OrElse outcome = CardPayFirstOutcome.AlreadyCreated Then
            MarkPurchase(payFirst)
            Response.Redirect(BancaSellaCallback.BuildReturnUrl(host, payFirst.DocumentId, True), False)
            Context.ApplicationInstance.CompleteRequest()
        ElseIf outcome = CardPayFirstOutcome.Refused Then
            If host.Length > 0 AndAlso host <> BancaSellaCallback.NormalizeHost(Request.Url.Host) Then
                Response.Redirect("https://" & host & "/carrello.aspx", False)
            Else
                Session(CartPriceRevalidationHelper.SessionMessageKey) = "Pagamento non completato. Non e stato creato nessun ordine: la merce e ancora nel carrello."
                Session(CartPriceRevalidationHelper.SessionChangedKey) = 1
                Response.Redirect("~/carrello.aspx", False)
            End If
            Context.ApplicationInstance.CompleteRequest()
        ElseIf outcome = CardPayFirstOutcome.Pending OrElse outcome = CardPayFirstOutcome.NoOrder Then
            avviso = "Abbiamo ricevuto il tuo pagamento. Non pagare di nuovo: ti contattiamo noi per completare l'ordine."
        ElseIf outcome = CardPayFirstOutcome.Ignored Then
            avviso = "Il pagamento e in attesa di conferma dalla banca. L'ordine viene registrato appena arriva la conferma."
        End If
    End Sub

    ' Conversione per le misurazioni, solo se la sessione e dello stesso cliente.
    Private Sub MarkPurchase(ByVal payFirst As CardPayFirstResult)
        Try
            Dim owner As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
            If owner Is Nothing OrElse Not owner.IsComplete OrElse owner.CompanyId <> payFirst.CompanyId OrElse owner.UtentiId <> payFirst.UtentiId Then Return
            KeepStoreGoogleCustomerReviews.MarkPending(Session, payFirst.CompanyId, payFirst.UtentiId, payFirst.DocumentId)
            KeepStoreMetaPixelPurchase.MarkPending(Session, payFirst.CompanyId, payFirst.UtentiId, payFirst.DocumentId)
        Catch
        End Try
    End Sub

End Class
