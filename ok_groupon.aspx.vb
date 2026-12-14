Option Strict On

Partial Class ok_groupon
    Inherits System.Web.UI.Page

    ' SITE-COUPON-PAGES-HALT-1A (decisione del PO 15/12/2026, coupon in STANDBY): pagina FERMA. Sempre 503 con testo fisso; MyBase NON si chiama:
    ' niente ciclo della pagina, ne code-behind ne SqlDataSource aprono connessioni. Per riattivarla si toglie questo metodo.
    ' Tools\Test-CouponPagesHalted.ps1 fissa l'elenco chiuso delle righe.
    Public Overrides Sub ProcessRequest(ByVal context As System.Web.HttpContext)
        Dim r As System.Web.HttpResponse = context.Response
        r.Clear()
        r.StatusCode = 503
        r.StatusDescription = "Service Unavailable"
        r.TrySkipIisCustomErrors = True
        r.Cache.SetCacheability(System.Web.HttpCacheability.NoCache)
        r.Cache.SetNoStore()
        r.ContentType = "text/plain"
        r.Charset = "utf-8"
        r.Write("Pagina temporaneamente ferma")
    End Sub
End Class
