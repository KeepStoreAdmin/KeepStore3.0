
Partial Class coupon_stampa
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

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        'Seleziono il coupon da visualizzare
        SqlData_CouponInserzioni.SelectCommand = "SELECT * FROM coupon_inserzione JOIN coupon_partners ON coupon_inserzione.idPartner=coupon_partners.idPartner JOIN coupon_tabella_temporanea ON coupon_inserzione.idCoupon=coupon_tabella_temporanea.idCoupon WHERE (coupon_tabella_temporanea.idCoupon=" & Request.QueryString("id") & ") AND (cod_controllo='" & Request.QueryString("cod") & "') AND (StatoPagamento=1)"
    End Sub
End Class
