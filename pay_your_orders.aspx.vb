Option Strict On
Option Explicit On

Imports System
Imports System.Web

' Vecchio indirizzo dei pagamenti (collegato dal footer): 302 verso <applicazione>/documenti.aspx?t=4, mai in cache e mai indicizzato.
' QUERY-VALIDATION-OTHER-PAGES-1A: ProcessRequest senza MyBase (nessun ciclo di pagina ne master): una query o un corpo con "<script>" non portano
' piu alla pagina di errore della convalida, e la risposta non porta piu la pagina intera dietro al rinvio. Prova: Tools\Test-QueryValidationBridges.ps1.
Partial Class pay_your_orders
    Inherits System.Web.UI.Page

    Public Overrides Sub ProcessRequest(ByVal context As HttpContext)
        KeepStoreBridgeRedirect.Send(context, 302, KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, "documenti.aspx") & "?t=4")
        context.Response.Cache.SetCacheability(HttpCacheability.NoCache)
        context.Response.Cache.SetNoStore()
        context.Response.Cache.SetRevalidation(HttpCacheRevalidation.AllCaches)
        context.Response.Cache.SetExpires(DateTime.UtcNow.AddMinutes(-1))
        context.Response.Cache.SetMaxAge(TimeSpan.Zero)
        context.Response.Cache.AppendCacheExtension("must-revalidate, proxy-revalidate")
        context.Response.AddHeader("X-Robots-Tag", "noindex, nofollow")
    End Sub
End Class
