Imports System
Imports System.Web

' Ponte di compatibilita (LEGACY-PROMO-PAGES-RETIRE-1A): la vecchia pagina non mostra piu nulla e rimanda alla vetrina delle offerte del catalogo.
' LEGACY-BRIDGE-QUERY-VALIDATION-1A: ProcessRequest senza MyBase, quindi il ciclo della pagina non parte (ne ViewState, ne master, ne controlli,
' ne la lettura della query convalidata che con "<script>" nella query o nel corpo portava alla pagina d'errore invece del rinvio).
' Request e Response si usano SOLO da context: quelli della pagina non sono inizializzati. Nessun accesso a database o sessione, nessun cookie.
Partial Class promo_in_scadenza
    Inherits Page

    Public Overrides Sub ProcessRequest(ByVal context As HttpContext)
        Dim destination As String = LegacyPromotionRoutePolicy.BuildModernPath(Nothing, context.Request.ApplicationPath)
        ' La vecchia pagina "in scadenza" filtrava per categoria (ct) e per finestra di scadenza: nessuna delle due e riproducibile
        ' in modo equivalente nel catalogo, quindi qualsiasi query string porta alla destinazione non valida (fail chiuso).
        If context.Request.Unvalidated.QueryString.Count > 0 Then destination = destination & "&pid=invalid"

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
