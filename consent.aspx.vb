' META-PIXEL-1A, 1D, PRIVACY-COOKIE-BANNER-1A. Endpoint della scelta del consenso (banner, "Configura i cookie", "Gestisci cookie"). Nessun ciclo della pagina
' (ProcessRequest senza MyBase: niente ViewState, validazione ne eventi), nessuna sessione. Le finalita attive si calcolano QUI sul server per l'azienda dell'host
' (stesse regole del master: ID pixel valido con l'interruttore di Meta, ID Merchant con l'interruttore del widget o del sondaggio; letture dalle cache di 10 minuti):
' il campo s del modulo vale solo per la parte comune con quelle. Nessuna finalita attiva = 404.
' GET: pagina minima "Gestisci cookie" (no-store, noindex, nessuno script) con il pannello aperto e la scelta registrata: la scelta si cambia anche senza JavaScript.
' POST: solo con Origin presente e uguale all'host (altrimenti 403); campo c = 1 (accetta tutti), 0 (solo tecnici), x (chiudi = solo tecnici) o p (salva le caselle a);
' campo r = percorso locale di ritorno (validato, altrimenti la HOME). Risposta 303, no-store. Il cookie lo scrive KeepStoreConsent.WriteChoice.
Partial Class consent
    Inherits System.Web.UI.Page

    Public Overrides Sub ProcessRequest(ByVal context As System.Web.HttpContext)
        Dim r As System.Web.HttpResponse = context.Response
        r.Clear()
        r.TrySkipIisCustomErrors = True
        r.Cache.SetCacheability(System.Web.HttpCacheability.NoCache)
        r.Cache.SetNoStore()
        r.ContentType = "text/plain"
        r.Charset = "utf-8"
        Try
            If Not KeepStoreConsent.IsAnyScopeInUse(KeepStoreMetaPixel.IsEnabled(), KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled()) Then
                Reply(r, 404, "Non trovato")
                Return
            End If
            Dim active As String = ActiveScopesForHost(context)
            If active.Length = 0 Then
                Reply(r, 404, "Non trovato")
                Return
            End If
            If String.Equals(context.Request.HttpMethod, "GET", System.StringComparison.OrdinalIgnoreCase) Then
                r.ContentType = "text/html"
                r.AddHeader("X-Robots-Tag", "noindex, nofollow")
                Dim css As String = ThemeManager.Asset("css/ks-consent.css") & "?v=20261129-cookie-1a"
                r.Write(KeepStoreConsent.BuildManagePageHtml(context.Request.QueryString("r"), System.Web.VirtualPathUtility.ToAbsolute("~/consent.aspx"), System.Web.VirtualPathUtility.ToAbsolute("~/privacy.aspx"), active, KeepStoreConsent.ReadAcceptedScopes(context.Request), css))
                Return
            End If
            If Not String.Equals(context.Request.HttpMethod, "POST", System.StringComparison.OrdinalIgnoreCase) Then
                r.AddHeader("Allow", "GET, POST")
                Reply(r, 405, "Metodo non ammesso")
                Return
            End If
            Dim url As System.Uri = context.Request.Url
            If Not KeepStoreConsent.IsSameOrigin(context.Request.Headers("Origin"), url.Scheme, url.Host, url.Port) Then
                Reply(r, 403, "Richiesta non ammessa")
                Return
            End If
            Dim choice As Integer = KeepStoreConsent.ChoiceFromField(context.Request.Form("c"))
            If choice < 0 Then
                Reply(r, 400, "Richiesta non valida")
                Return
            End If
            Dim scopes As String = context.Request.Form("s")
            If Not KeepStoreConsent.IsCanonicalScopes(scopes) Then
                Reply(r, 400, "Richiesta non valida")
                Return
            End If
            ' Solo le finalita mostrate dal modulo E attive per l'azienda dell'host: un modulo vecchio o alterato non registra finalita che il sito non usa.
            Dim shown As String = KeepStoreConsent.IntersectScopes(scopes, active)
            If shown.Length > 0 Then
                Dim ok As Boolean = False
                Dim accepted As String = KeepStoreConsent.AcceptedForChoice(choice, shown, context.Request.Form.GetValues("a"), ok)
                If Not ok Then
                    Reply(r, 400, "Richiesta non valida")
                    Return
                End If
                KeepStoreConsent.WriteChoice(context, shown, accepted)
            End If
            r.StatusCode = 303
            r.StatusDescription = "See Other"
            r.AddHeader("Location", KeepStoreConsent.SafeReturnPath(context.Request.Form("r")))
        Catch
            r.StatusCode = 500
            r.Write("Errore")
        End Try
    End Sub

    ' Le finalita attive per l'azienda dell'host, con le stesse regole del master (KeepStoreConsent.ScopesFor).
    Private Shared Function ActiveScopesForHost(ByVal context As System.Web.HttpContext) As String
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty
        Dim pixelId As String = String.Empty
        If KeepStoreMetaPixel.IsEnabled() Then pixelId = KeepStoreMetaPixelData.PixelIdForCompany(tenant.CompanyId)
        Dim merchantId As String = String.Empty
        If KeepStoreGoogleStoreWidget.IsEnabled() OrElse KeepStoreGoogleCustomerReviews.IsEnabled() Then merchantId = KeepStoreGoogleStoreWidgetData.MerchantIdForCompany(tenant.CompanyId)
        Return KeepStoreConsent.ScopesFor(pixelId, merchantId, KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled())
    End Function

    Private Shared Sub Reply(ByVal r As System.Web.HttpResponse, ByVal status As Integer, ByVal text As String)
        r.StatusCode = status
        r.Write(text)
    End Sub
End Class
