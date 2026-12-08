Imports System
Imports System.Web

' Ponte di compatibilita (LEGACY-PROMO-PAGES-RETIRE-1A): la vecchia pagina non mostra piu nulla e rimanda alla vetrina delle offerte del catalogo.
' LEGACY-BRIDGE-QUERY-VALIDATION-1A: ProcessRequest senza MyBase, quindi il ciclo della pagina non parte (ne ViewState, ne master, ne controlli,
' ne la lettura della query convalidata che con "<script>" nella query o nel corpo portava alla pagina d'errore invece del rinvio).
' Request e Response si usano SOLO da context: quelli della pagina non sono inizializzati. Nessun accesso a database o sessione, nessun cookie.
Partial Class promozioni
    Inherits Page

    Public Overrides Sub ProcessRequest(ByVal context As HttpContext)
        ' La regola ammette solo le chiavi della vecchia pagina con valori interi: un valore con "<" porta a pid=invalid.
        Dim destination As String = LegacyPromotionRoutePolicy.BuildModernPath(
            context.Request.Unvalidated.QueryString,
            context.Request.ApplicationPath)

        Dim method As String = Convert.ToString(context.Request.HttpMethod)
        Dim permanentNavigation As Boolean =
            String.Equals(method, "GET", StringComparison.OrdinalIgnoreCase) OrElse
            String.Equals(method, "HEAD", StringComparison.OrdinalIgnoreCase)

        context.Response.Clear()
        context.Response.StatusCode = If(permanentNavigation, 301, 303)
        context.Response.RedirectLocation = destination
        context.Response.TrySkipIisCustomErrors = True
        context.Response.SuppressContent = True
        context.ApplicationInstance.CompleteRequest()
    End Sub
End Class
