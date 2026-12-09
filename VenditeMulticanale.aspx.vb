Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Specialized
Imports System.Data
Imports System.Globalization
Imports System.Security.Cryptography
Imports System.Text
Imports System.Web
Imports System.Web.Security

' U02: login, host e utente sono validati da Page.master
' durante Init; qui si richiede la stessa attestazione della richiesta e poi il permesso server.
Partial Class KeepStoreMarketplaceSalesPage
    Inherits System.Web.UI.Page

    Private Const ValidatedScopeKey As String = "KeepStore.Authentication.ValidatedScope"
    Private Const MatchActionKey As String = "ksOfferMatchAction"
    Private Const MatchTokenPurpose As String = "KeepStore.MarketplaceSales.ConfirmOffer.v1"
    Private Const PublishTokenKey As String = "ksOfferPublishToken"
    Private Const PublishTokenPurpose As String = "KeepStore.MarketplaceSales.SetOfferPublication.v1"
    Protected MatchArticleValue As String = String.Empty
    Protected MatchVariantValue As String = String.Empty
    Protected MatchTokenValue As String = String.Empty
    Protected PublishPriceToken As String = String.Empty
    Protected PublishStockToken As String = String.Empty
    Protected PublishPriceAction As String = String.Empty
    Protected PublishStockAction As String = String.Empty

    Protected Overrides Sub OnPreInit(ByVal e As EventArgs)
        SetPrivateResponse()
        MyBase.OnPreInit(e)
    End Sub

    Protected Overrides Sub OnError(ByVal e As EventArgs)
        Dim rejected As HttpException = TryCast(Server.GetLastError(), HttpException)
        Dim status As Integer = If(rejected Is Nothing, 500, rejected.GetHttpCode())
        If status <> 403 AndAlso status <> 421 Then
            MyBase.OnError(e)
            Return
        End If

        Response.Clear()
        SetPrivateResponse()
        Response.StatusCode = status
        Response.ContentType = "text/plain"
        Response.Write(If(status = 421, "Sito non configurato per l'host richiesto.", "Sessione non valida. Accedi nuovamente."))
        Server.ClearError()
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    Private Sub SetPrivateResponse()
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()
        Response.TrySkipIisCustomErrors = True
        Response.SuppressFormsAuthenticationRedirect = True
    End Sub

    Protected Overrides Sub OnLoad(ByVal e As EventArgs)
        If Response.StatusCode = 421 Then Return

        Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(Context)
        If identity Is Nothing OrElse Not identity.IsComplete Then
            Show(401, AccessRequired)
            Return
        End If

        ' Stesso formato di PageMaster.CurrentAuthenticatedScopeKey: DB, azienda, login, utente, azienda autenticata, listino.
        Dim company As String = identity.CompanyId.ToString()
        Dim expectedScope As String = String.Join(":", New String() {
            identity.DatabaseScopeKey, company, identity.LoginId.ToString(), identity.UtentiId.ToString(),
            company, identity.PriceListId.ToString()})
        Dim validated As Boolean = TypeOf Master Is PageMaster AndAlso
            String.Equals(TryCast(Context.Items(ValidatedScopeKey), String), expectedScope, StringComparison.Ordinal)
        If Not validated Then
            Show(403, AccessDenied)
            Return
        End If

        Dim secureSession As Boolean = Request.IsSecureConnection AndAlso Session IsNot Nothing
        Dim summary As MarketplaceSalesSummary = MarketplaceSalesReader.Read(identity, secureSession)
        If Not ShowSummaryOutcome(summary) Then Return

        If String.Equals(Request.HttpMethod, "POST", StringComparison.OrdinalIgnoreCase) Then
            If Request.Form(PublishTokenKey) IsNot Nothing Then
                If Request.Form(MatchActionKey) IsNot Nothing Then
                    Show(403, PublishDenied)
                    Return
                End If
                summary = ApplyPublication(identity, expectedScope, secureSession, summary)
            ElseIf Request.Form(MatchActionKey) IsNot Nothing Then
                summary = ApplyMatch(identity, expectedScope, secureSession, summary)
            End If
            If summary Is Nothing OrElse Not ShowSummaryOutcome(summary) Then Return
        ElseIf String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) AndAlso Request.QueryString("mhInvii") IsNot Nothing Then
            Dim offer As DataRow = RequestedOffer(summary, "mhInvii", secureSession)
            If offer Is Nothing OrElse Not (CBool(offer("CanPublishPrice")) OrElse CBool(offer("CanPublishStock"))) Then
                Show(403, PublishDenied)
            Else
                OpenPublicationEditor(identity, offer, expectedScope)
            End If
        ElseIf String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) AndAlso Request.QueryString("mhOfferta") IsNot Nothing Then
            Dim offer As DataRow = RequestedOffer(summary, "mhOfferta", secureSession)
            If offer Is Nothing OrElse Not CBool(offer("CanConfirm")) Then
                Show(403, MatchDenied)
            Else
                OpenMatchEditor(offer, expectedScope)
            End If
        End If

        Results.BindSales(summary)
        Results.Visible = True
        MyBase.OnLoad(e)
    End Sub

    Private Function RequestedOffer(ByVal summary As MarketplaceSalesSummary, ByVal key As String, ByVal secureSession As Boolean) As DataRow
        Dim offerId As Long
        If Not secureSession OrElse Not Long.TryParse(SingleValue(Request.QueryString, key), NumberStyles.None,
                                                       CultureInfo.InvariantCulture, offerId) OrElse offerId <= 0 Then Return Nothing
        Return FindOffer(summary, offerId)
    End Function

    Private Function ShowSummaryOutcome(ByVal summary As MarketplaceSalesSummary) As Boolean
        Select Case summary.Outcome
            Case MarketplaceSalesOutcome.Disabled
                Show(503, FeatureDisabled)
            Case MarketplaceSalesOutcome.NotGranted
                Show(403, AccessDenied)
            Case MarketplaceSalesOutcome.Ready
                Return True
            Case MarketplaceSalesOutcome.ContractUnavailable
                Show(503, ContractUnavailable)
            Case Else
                Show(503, ReadUnavailable)
        End Select
        Return False
    End Function

    Private Function ApplyMatch(ByVal identity As OrderStorefrontIdentity, ByVal scope As String,
                                ByVal secureSession As Boolean, ByVal summary As MarketplaceSalesSummary) As MarketplaceSalesSummary
        Dim accountId As Integer
        Dim offerId As Long
        Dim revision As Long
        If Not secureSession OrElse SingleValue(Request.Form, MatchActionKey) <> "confirm" OrElse
           ReadOfferToken(SingleValue(Request.Form, "ksOfferMatchToken"), scope, MatchTokenPurpose, 3,
                          accountId, offerId, revision) Is Nothing Then
            Show(403, MatchDenied)
            Return Nothing
        End If

        Dim offer As DataRow = FindOffer(summary, offerId)
        If offer Is Nothing OrElse Not CBool(offer("CanConfirm")) OrElse CInt(offer("AccountId")) <> accountId Then
            Show(403, MatchDenied)
            Return Nothing
        End If
        If CLng(offer("MatchRevision")) <> revision Then
            Show(409, MatchRejected)
            Return summary
        End If

        Dim articleId As Integer
        Dim variantId As Integer = -1
        Dim submittedVariant As String = SingleValue(Request.Form, "ksOfferMatchVariant")
        If Not Integer.TryParse(SingleValue(Request.Form, "ksOfferMatchArticle"), NumberStyles.None,
                                CultureInfo.InvariantCulture, articleId) OrElse articleId <= 0 OrElse submittedVariant Is Nothing OrElse
           (submittedVariant.Length > 0 AndAlso (Not Integer.TryParse(submittedVariant, NumberStyles.None,
                                                                      CultureInfo.InvariantCulture, variantId) OrElse variantId <= 0)) Then
            Show(400, MatchInvalid)
            OpenMatchEditor(offer, scope)
            Return summary
        End If

        Select Case MarketplaceSalesReader.ConfirmOffer(identity, accountId, offerId, revision, articleId, variantId)
            Case MarketplaceOfferWriteOutcome.Applied
                MatchConfirmed.Visible = True
            Case MarketplaceOfferWriteOutcome.Rejected
                Show(409, MatchRejected)
            Case Else
                Show(503, MatchUnavailable)
        End Select
        Return MarketplaceSalesReader.Read(identity, secureSession)
    End Function

    Private Function ApplyPublication(ByVal identity As OrderStorefrontIdentity, ByVal scope As String,
                                      ByVal secureSession As Boolean, ByVal summary As MarketplaceSalesSummary) As MarketplaceSalesSummary
        Dim accountId As Integer
        Dim offerId As Long
        Dim mappingRevision As Long
        Dim policyRevision As Long
        Dim fields As String() = If(secureSession, ReadOfferToken(SingleValue(Request.Form, PublishTokenKey),
                                    scope, PublishTokenPurpose, 6, accountId, offerId, mappingRevision), Nothing)
        If fields Is Nothing OrElse Not Long.TryParse(fields(3), NumberStyles.None, CultureInfo.InvariantCulture, policyRevision) OrElse
           (fields(4) <> "price" AndAlso fields(4) <> "stock") OrElse (fields(5) <> "1" AndAlso fields(5) <> "0") Then
            Show(403, PublishDenied)
            Return Nothing
        End If

        Dim offer As DataRow = FindOffer(summary, offerId)
        Dim permission As String = If(fields(4) = "price", "CanPublishPrice", "CanPublishStock")
        If offer Is Nothing OrElse CInt(offer("AccountId")) <> accountId OrElse Not CBool(offer(permission)) Then
            Show(403, PublishDenied)
            Return Nothing
        End If
        If CLng(offer("MatchRevision")) <> mappingRevision Then
            Show(409, PublishRejected)
            Return summary
        End If

        Select Case MarketplaceSalesReader.SetOfferPublication(identity, accountId, offerId, mappingRevision, policyRevision,
                                                               fields(4), fields(5) = "1")
            Case MarketplaceOfferWriteOutcome.Applied
                PublishSaved.Visible = True
            Case MarketplaceOfferWriteOutcome.Rejected
                Show(409, PublishRejected)
            Case Else
                Show(503, PublishUnavailable)
        End Select
        Return MarketplaceSalesReader.Read(identity, secureSession)
    End Function

    Private Sub OpenPublicationEditor(ByVal identity As OrderStorefrontIdentity, ByVal offer As DataRow, ByVal scope As String)
        Dim policy As DataRow = MarketplaceSalesReader.ReadPublicationPolicy(identity, CInt(offer("AccountId")), CLng(offer("OfferId")))
        If policy Is Nothing Then
            Show(503, PublishUnavailable)
            Return
        End If
        If CLng(policy("MappingRevision")) <> CLng(offer("MatchRevision")) Then
            Show(409, PublishRejected)
            Return
        End If
        If Not (CBool(policy("CanPublishPrice")) OrElse CBool(policy("CanPublishStock"))) Then
            Show(403, PublishDenied)
            Return
        End If

        PublishOfferContext.InnerText = OfferContext(offer) & " · Articolo " & CStr(offer("ArticleId")) &
            " · Variante KeepStore " & CStr(offer("LocalVariant"))
        Dim policyRevision As String = CLng(policy("PolicyRevision")).ToString(CultureInfo.InvariantCulture)
        If CBool(policy("CanPublishPrice")) Then
            Dim enabled As Boolean = CBool(policy("SyncPrice"))
            PublishPriceAction = If(enabled, "Sospendi prezzo", "Attiva prezzo")
            PublishPriceToken = ProtectOfferToken(offer, scope, PublishTokenPurpose, ":" & policyRevision & ":price:" & If(enabled, "0", "1"))
            PublishPriceCommand.Visible = True
        End If
        If CBool(policy("CanPublishStock")) Then
            Dim enabled As Boolean = CBool(policy("SyncStock"))
            PublishStockAction = If(enabled, "Sospendi scorte", "Attiva scorte")
            PublishStockToken = ProtectOfferToken(offer, scope, PublishTokenPurpose, ":" & policyRevision & ":stock:" & If(enabled, "0", "1"))
            PublishStockCommand.Visible = True
        End If
        PublishEditor.Visible = True
    End Sub

    Private Sub OpenMatchEditor(ByVal offer As DataRow, ByVal scope As String)
        MatchOfferContext.InnerText = OfferContext(offer)
        MatchArticleValue = If(offer.IsNull("MatchArticle"), String.Empty, Convert.ToString(offer("MatchArticle"), CultureInfo.InvariantCulture))
        MatchVariantValue = If(offer.IsNull("MatchVariant") OrElse CInt(offer("MatchVariant")) = -1, String.Empty,
                               Convert.ToString(offer("MatchVariant"), CultureInfo.InvariantCulture))
        MatchTokenValue = ProtectOfferToken(offer, scope, MatchTokenPurpose, String.Empty)
        MatchEditor.Visible = True
    End Sub

    Private Shared Function OfferContext(ByVal offer As DataRow) As String
        Return CStr(offer("ChannelName")) & " · Account " & CStr(offer("AccountId")) &
            " · Inserzione " & CStr(offer("ListingKey")) & " · Variante " & CStr(offer("RemoteVariant"))
    End Function

    Private Function ProtectOfferToken(ByVal offer As DataRow, ByVal scope As String, ByVal purpose As String,
                                       ByVal suffix As String) As String
        Dim payload As String = CStr(offer("AccountId")) & ":" & CLng(offer("OfferId")).ToString(CultureInfo.InvariantCulture) &
            ":" & CLng(offer("MatchRevision")).ToString(CultureInfo.InvariantCulture) & suffix
        Return HttpServerUtility.UrlTokenEncode(MachineKey.Protect(Encoding.UTF8.GetBytes(payload), purpose, Session.SessionID, scope))
    End Function

    Private Function ReadOfferToken(ByVal supplied As String, ByVal scope As String, ByVal purpose As String, ByVal fieldCount As Integer,
                                    ByRef accountId As Integer, ByRef offerId As Long, ByRef revision As Long) As String()
        If String.IsNullOrEmpty(supplied) OrElse supplied.Length > 512 Then Return Nothing
        Try
            Dim protectedBytes As Byte() = HttpServerUtility.UrlTokenDecode(supplied)
            If protectedBytes Is Nothing Then Return Nothing
            Dim clearBytes As Byte() = MachineKey.Unprotect(protectedBytes, purpose, Session.SessionID, scope)
            If clearBytes Is Nothing Then Return Nothing
            Dim fields As String() = Encoding.UTF8.GetString(clearBytes).Split(":"c)
            Dim valid As Boolean = fields.Length = fieldCount AndAlso
                Integer.TryParse(fields(0), NumberStyles.None, CultureInfo.InvariantCulture, accountId) AndAlso accountId > 0 AndAlso
                Long.TryParse(fields(1), NumberStyles.None, CultureInfo.InvariantCulture, offerId) AndAlso offerId > 0 AndAlso
                Long.TryParse(fields(2), NumberStyles.None, CultureInfo.InvariantCulture, revision) AndAlso revision > 0
            Return If(valid, fields, Nothing)
        Catch failure As Exception When TypeOf failure Is CryptographicException OrElse TypeOf failure Is FormatException OrElse
                                        TypeOf failure Is ArgumentException
            Return Nothing
        End Try
    End Function

    Private Shared Function FindOffer(ByVal summary As MarketplaceSalesSummary, ByVal offerId As Long) As DataRow
        For Each offer As DataRow In summary.LinkedOffers.Rows
            If CLng(offer("OfferId")) = offerId Then Return offer
        Next
        Return Nothing
    End Function

    Private Shared Function SingleValue(ByVal parameters As NameValueCollection, ByVal key As String) As String
        Dim values As String() = parameters.GetValues(key)
        Return If(values IsNot Nothing AndAlso values.Length = 1, values(0), Nothing)
    End Function

    Private Sub Show(ByVal status As Integer, ByVal panel As System.Web.UI.WebControls.PlaceHolder)
        Response.StatusCode = status
        panel.Visible = True
    End Sub
End Class
