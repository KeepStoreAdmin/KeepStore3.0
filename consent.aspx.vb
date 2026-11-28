' META-PIXEL-1A, 1D. Endpoint della scelta del consenso (banner e "Gestisci cookie"). Nessun ciclo della pagina (ProcessRequest senza MyBase: niente ViewState, validazione
' ne eventi), nessuna sessione, nessun accesso al database. Dormiente (404) finche nessuno dei tre interruttori (KeepStore.MetaPixel.Enabled,
' KeepStore.GoogleStoreWidget.Enabled, KeepStore.GoogleSurvey.Enabled) e acceso. Il campo s porta gli ambiti mostrati dal banner (m, s, w in ordine alfabetico).
' Solo POST con Origin presente e uguale all'host (altrimenti 403: una scelta non si puo indurre da un altro sito); campo c = 1 (accetta), 0 (rifiuta) o x (chiudi = rifiuta),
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
            If Not String.Equals(context.Request.HttpMethod, "POST", System.StringComparison.OrdinalIgnoreCase) Then
                r.AddHeader("Allow", "POST")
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
            KeepStoreConsent.WriteChoice(context, choice = 1, scopes)
            r.StatusCode = 303
            r.StatusDescription = "See Other"
            r.AddHeader("Location", KeepStoreConsent.SafeReturnPath(context.Request.Form("r")))
        Catch
            r.StatusCode = 500
            r.Write("Errore")
        End Try
    End Sub

    Private Shared Sub Reply(ByVal r As System.Web.HttpResponse, ByVal status As Integer, ByVal text As String)
        r.StatusCode = status
        r.Write(text)
    End Sub
End Class
