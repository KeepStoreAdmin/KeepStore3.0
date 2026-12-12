Imports System.Data
Imports MySql.Data.MySqlClient
Imports it.sella.ecomms2s
Imports System.Xml
Imports System.Globalization

Partial Class BancaSella
    Inherits System.Web.UI.Page

    ' Usato dalla pagina .aspx per mostrare messaggi di errore/esito
    Public result As String

    ' BANCASELLA-START-CONFIG-1A: un solo testo per il cliente; codici e dettagli della banca restano nel registro (bancasella_log, KeepStoreLog).
    Private Const UnavailableMessage As String = "Pagamento con carta non disponibile in questo momento. Riprova piu tardi o contatta il negozio."
    Private Const CurrencyEuro As String = "242"

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load

        ' Solo il checkout WEB appena concluso oppure Paga ora per ordine INTERNO.
        ' La querystring non autorizza ne origine ne importo.
        Dim documentId As Integer
        Dim requestedAmount As Decimal
        If Not Integer.TryParse(Convert.ToString(Request.QueryString("idDocumento")), documentId) OrElse documentId <= 0 OrElse
           Not Decimal.TryParse(Convert.ToString(Request.QueryString("amount")), NumberStyles.Number, CultureInfo.InvariantCulture, requestedAmount) OrElse requestedAmount <= 0D Then
            result = "Pagamento non disponibile."
            Exit Sub
        End If
        Dim owner As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
        If owner Is Nothing OrElse Not owner.IsComplete Then result = "Pagamento non disponibile." : Exit Sub
        Dim document As PayPalPaymentDocumentInfo = PayPalPaymentState.LoadDocumentForUser(documentId, CInt(owner.UtentiId))
        If document Is Nothing OrElse Not document.Exists OrElse document.AziendeId <> owner.CompanyId OrElse document.PaymentOnline <> 3 OrElse document.Pagato <> 0 Then
            result = "Pagamento non disponibile."
            Exit Sub
        End If
        Dim expectedShopTransaction As String = document.DocumentNumber.ToString(CultureInfo.InvariantCulture) & "/" & document.DocumentDate.Year.ToString(CultureInfo.InvariantCulture)
        If Not String.Equals(Convert.ToString(Request.QueryString("currency")), CurrencyEuro, StringComparison.Ordinal) OrElse
           Not String.Equals(Convert.ToString(Request.QueryString("shopTransactionId")), expectedShopTransaction, StringComparison.Ordinal) Then
            result = "Pagamento non disponibile."
            Exit Sub
        End If
        If Session("AziendaId") Is Nothing OrElse
           Not String.Equals(Convert.ToString(Session("AziendaId")), owner.CompanyId.ToString(CultureInfo.InvariantCulture), StringComparison.Ordinal) Then
            result = UnavailableMessage
            Exit Sub
        End If

        ' BANCASELLA-START-CONFIG-1A: negozio della banca e host di ritorno scelti PRIMA di consumare il contesto di lancio e di prendere la guardia,
        ' cosi un rifiuto qui non brucia ne l'uno ne l'altra. Ogni errore = messaggio generico, dettaglio nel registro.
        Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        Dim shopLogin As String = Nothing
        Dim site As String = String.Empty
        Try
            shopLogin = BancaSellaCallback.SelectStartLogin(BancaSellaCallback.LoadStartRows(connectionString, owner.CompanyId), owner.CompanyId, document.PagamentiTipoId)
            Dim hosts As List(Of String) = BancaSellaCallback.LoadCompanyHosts(connectionString, documentId)
            site = BancaSellaCallback.ChooseReturnHost(Request.Url.Host, hosts)
            If site.Length = 0 Then site = BancaSellaCallback.ChooseReturnHost(Convert.ToString(Session("AziendaUrl")), hosts)
        Catch ex As Exception
            KeepStoreLog.[Error]("bancasella", "configurazione avvio documentId=" & documentId.ToString(CultureInfo.InvariantCulture), ex, HttpContext.Current)
            shopLogin = Nothing
        End Try
        If shopLogin Is Nothing Then
            SafeWriteBancaSellaLog("StartConfig", documentId.ToString(CultureInfo.InvariantCulture), expectedShopTransaction, String.Empty, CurrencyEuro, "NO_SHOP", "nessun negozio attivo univoco per azienda e metodo")
            result = UnavailableMessage
            Exit Sub
        End If

        ' ORDER-REMOTE-PAYMENT-1A: contesto di lancio valido (ordine del sito appena creato) = percorso web di sempre; altrimenti decisione completa sui fatti del documento
        ' (ordine del gestionale o metodo cambiato dal PO) e importo uguale al totale del documento.
        Dim viaLaunch As Boolean = String.Equals(document.OrigineOrdine, "WEB", StringComparison.OrdinalIgnoreCase) AndAlso
            PayPalWebLaunchContext.Consume(HttpContext.Current, documentId, owner, "SELLA", requestedAmount)
        If Not viaLaunch Then
            If Not InternalOrderRemotePaymentPolicy.CanPayNow(KeepStoreRemotePaymentStore.LoadFacts(documentId, owner.UtentiId, owner.CompanyId), True, True) OrElse
               requestedAmount <> Math.Round(document.TotalDocument, 2, MidpointRounding.AwayFromZero) Then
                result = "Pagamento non disponibile."
                Exit Sub
            End If
        End If

        ' Valori verso la banca: solo quelli gia controllati, mai la querystring grezza (la conferma rilegge customInfo e il numero ordine).
        Dim amount As String = requestedAmount.ToString("0.00", CultureInfo.InvariantCulture)
        Dim customInfo As String = "iddocumento=" & documentId.ToString(CultureInfo.InvariantCulture) & "*P1*sito=" & site
        Dim iddocumento As String = documentId.ToString(CultureInfo.InvariantCulture)

        ' ORDER-WEB-LATER-PAYMENT-1A: presa atomica dell'avvio carta (prima di chiamare il gateway) e suo rilascio se il link di pagamento non arriva.
        Dim sellaClaimed As Boolean = False
        Dim sellaRedirected As Boolean = False

        Try
            Dim PaymentTDetail As New PaymentTypeDetail()
            Dim ShipDetails As New ShippingDetails()
            Dim RedBilling As New RedBillingInfo()
            Dim RedCustomerData As New RedCustomerData()
            Dim RedCustomerInfo As New RedCustomerInfo()
            Dim RedItem As New RedItems()
            Dim RedShipping As New RedShippingInfo()
            Dim ConselCustomer As New ConselCustomerInfo()
            Dim PaymentTypes = New String() {""}
            Dim RedCustomInfo = New String() {""}
            Dim OrderDetail As New EcommGestpayPaymentDetails()
            Dim objCrypt As New WSCryptDecrypt()

            ' ORDER-WEB-LATER-PAYMENT-1A: una sola carta per volta. La presa riesce solo se nessun avvio carta e nella guardia (60 minuti) e l'ordine non e pagato;
            ' vale anche per il checkout appena concluso. Senza presa non si chiama il gateway. False anche per un errore tecnico: il testo non promette un pagamento in corso.
            If Not KeepStoreRemotePaymentStore.MarkSellaStarted(documentId, owner.UtentiId, owner.CompanyId) Then
                result = "Il pagamento con carta per questo ordine risulta gia avviato oppure non e disponibile ora. Se non lo hai completato potrai riprovare tra circa un'ora."
                Exit Sub
            End If
            sellaClaimed = True

            EnsureBancaSellaTls12()

            ' La banca verifica l'IP del server (errore 1142 se non autorizzato nel pannello Axerve).
            Dim xmlOut As String = objCrypt.Encrypt(
                shopLogin,
                CurrencyEuro,
                amount,
                expectedShopTransaction,
                "", "", "", "", "", "", "",
                customInfo,
                "", "",
                ShipDetails,
                PaymentTypes,
                PaymentTDetail,
                "",
                RedCustomerInfo,
                RedShipping,
                RedBilling,
                RedCustomerData,
                RedCustomInfo,
                RedItem,
                "",
                ConselCustomer,
                "",
                OrderDetail
            ).OuterXml

            Dim xmlReturn As New XmlDocument()
            xmlReturn.LoadXml(xmlOut)

            Dim nodeError As XmlNode = xmlReturn.SelectSingleNode("/GestPayCryptDecrypt/ErrorCode")
            If nodeError Is Nothing Then
                SafeWriteBancaSellaLog("EncryptResponse", iddocumento, expectedShopTransaction, amount, CurrencyEuro, "MISSING", "ErrorCode mancante")
                result = UnavailableMessage
                Exit Sub
            End If

            Dim errorCode As String = nodeError.InnerText.Trim()

            If errorCode = "0" Then
                Dim nodeCrypt As XmlNode = xmlReturn.SelectSingleNode("/GestPayCryptDecrypt/CryptDecryptString")
                Dim encryptedData As String = If(nodeCrypt Is Nothing, String.Empty, nodeCrypt.InnerText)
                If String.IsNullOrWhiteSpace(encryptedData) Then
                    SafeWriteBancaSellaLog("EncryptResponse", iddocumento, expectedShopTransaction, amount, CurrencyEuro, "MISSING", "CryptDecryptString mancante o vuota")
                    result = UnavailableMessage
                    Exit Sub
                End If

                Dim urlPagamento As String =
                    "https://ecomm.sella.it/pagam/pagam.aspx?a=" &
                    HttpUtility.UrlEncode(shopLogin) &
                    "&b=" &
                    HttpUtility.UrlEncode(encryptedData)

                ' Redirect "pulito": non solleviamo ThreadAbortException. Da qui il cliente e sulla pagina della banca: la presa resta.
                sellaRedirected = True
                Response.Redirect(urlPagamento, False)
                Context.ApplicationInstance.CompleteRequest()
            Else
                Dim errDescNode As XmlNode = xmlReturn.SelectSingleNode("/GestPayCryptDecrypt/ErrorDescription")
                Dim errDesc As String = If(errDescNode IsNot Nothing, errDescNode.InnerText.Trim(), "")
                SafeWriteBancaSellaLog("EncryptError", iddocumento, expectedShopTransaction, amount, CurrencyEuro, errorCode, errDesc)
                result = UnavailableMessage
            End If

        Catch ex As Exception
            SafeWriteBancaSellaLog("Exception", iddocumento, expectedShopTransaction, amount, CurrencyEuro, ex.GetType().Name, String.Empty)
            KeepStoreLog.[Error]("bancasella", "avvio documentId=" & iddocumento, ex, HttpContext.Current)
            result = UnavailableMessage
        Finally
            If sellaClaimed AndAlso Not sellaRedirected Then KeepStoreRemotePaymentStore.ReleaseSellaStart(documentId, owner.UtentiId, owner.CompanyId)
        End Try
    End Sub

    '=========================================================
    ' Logging diagnostico minimale (NO PII) su DB: bancasella_log
    ' - Non salva email/nome
    ' - Non salva CryptDecryptString
    ' - Troncamento a 1000 char per Log/XML
    '=========================================================
    Private Function TruncValue(ByVal s As String, ByVal maxLen As Integer) As String
        If s Is Nothing Then Return ""
        If s.Length <= maxLen Then Return s
        Return s.Substring(0, maxLen)
    End Function

    Private Sub EnsureBancaSellaTls12()
        ' TLS 1.2 is required by modern Axerve/GestPay endpoints. The numeric
        ' value keeps this compatible with older target-framework references.
        Const Tls12Value As Integer = 3072
        System.Net.ServicePointManager.SecurityProtocol =
            System.Net.ServicePointManager.SecurityProtocol Or
            CType(Tls12Value, System.Net.SecurityProtocolType)
    End Sub

    Private Sub SafeWriteBancaSellaLog(ByVal stepName As String,
                                      ByVal iddocumento As String,
                                      ByVal shopTransactionId As String,
                                      ByVal amount As String,
                                      ByVal currency As String,
                                      ByVal errorCode As String,
                                      ByVal errorDesc As String)
        Try
            Dim ipClient As String = Request.UserHostAddress
            If ipClient Is Nothing Then ipClient = ""
            If ipClient.Length > 20 Then ipClient = ipClient.Substring(0, 20)

            Dim localAddr As String = ""
            Try
                localAddr = (Request.ServerVariables("LOCAL_ADDR") & "").Trim()
            Catch
                localAddr = ""
            End Try

            Dim msg As String = stepName &
                                ": idDocumento=" & (iddocumento & "").Trim() &
                                "; shopTransactionId=" & (shopTransactionId & "").Trim() &
                                "; amount=" & (amount & "").Trim() &
                                "; currency=" & (currency & "").Trim() &
                                "; errorCode=" & (errorCode & "").Trim()
            If Not String.IsNullOrEmpty(localAddr) Then
                msg &= "; localAddr=" & localAddr
            End If

            msg = TruncValue(msg, 1000)

            Dim xmlMini As String = ""
            If Not String.IsNullOrEmpty(errorCode) OrElse Not String.IsNullOrEmpty(errorDesc) Then
                Dim escCode As String = System.Security.SecurityElement.Escape((errorCode & "").Trim())
                Dim escDesc As String = System.Security.SecurityElement.Escape((errorDesc & "").Trim())
                If Not String.IsNullOrEmpty(escCode) Then xmlMini &= "<ErrorCode>" & escCode & "</ErrorCode>"
                If Not String.IsNullOrEmpty(escDesc) Then xmlMini &= "<ErrorDescription>" & escDesc & "</ErrorDescription>"
            End If

            xmlMini = TruncValue(xmlMini, 1000)

            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                Using cmd As New MySqlCommand("INSERT INTO bancasella_log (IP, Log, XML) VALUES (?ip, ?log, ?xml)", conn)
                    cmd.Parameters.AddWithValue("?ip", ipClient)
                    cmd.Parameters.AddWithValue("?log", msg)
                    cmd.Parameters.AddWithValue("?xml", xmlMini)
                    cmd.ExecuteNonQuery()
                End Using
            End Using
        Catch
            ' Non interrompere mai il flusso pagamento per problemi di logging
        End Try
    End Sub

End Class
