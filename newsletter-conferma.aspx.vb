Imports System.Configuration

' NEWSLETTER-DOUBLE-OPTIN-1A. Pagina del link di conferma della newsletter. GET: solo il pulsante (nessuna scrittura). POST del pulsante: conferma nel
' database per l'azienda dell'host (un codice di un'altra azienda non vale), poi redirect senza il codice nell'indirizzo. Messaggi generici:
' nessuna informazione sull'indirizzo. Pagina non indicizzabile e senza cache (StorefrontCanonicalHostPolicy), senza banner (KeepStoreConsent),
' referrer solo origine (KeepStoreContentSecurityPolicy). Classe Page semplice: il potere di confermare sta nel codice segreto del link.
Partial Class newsletter_conferma
    Inherits System.Web.UI.Page

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If IsPostBack Then Return
        Dim esito As String = Convert.ToString(Request.QueryString("esito"))
        If String.Equals(esito, "ok", StringComparison.Ordinal) Then
            ShowOnly(pnlDone)
        ElseIf String.Equals(esito, "gia", StringComparison.Ordinal) Then
            ShowOnly(pnlAlready)
        ElseIf NewsletterConfirmationService.IsWellFormedToken(CurrentToken()) Then
            ShowOnly(pnlConfirm)
        Else
            ShowOnly(pnlInvalid)
        End If
    End Sub

    Protected Sub btnConfirm_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnConfirm.Click
        Dim token As String = CurrentToken()
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 OrElse Not NewsletterConfirmationService.IsWellFormedToken(token) Then
            ShowOnly(pnlInvalid)
            Return
        End If

        Dim outcome As Integer = NewsletterConfirmationService.Confirm(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString, tenant.CompanyId, token)
        If outcome > 0 Then
            Response.Redirect(ResolveUrl("~/newsletter-conferma.aspx?esito=ok"), False)
            Context.ApplicationInstance.CompleteRequest()
        ElseIf outcome = -2 Then
            Response.Redirect(ResolveUrl("~/newsletter-conferma.aspx?esito=gia"), False)
            Context.ApplicationInstance.CompleteRequest()
        ElseIf outcome = NewsletterConfirmationService.ConfirmTechnicalError Then
            ShowOnly(pnlRetry)
        Else
            ShowOnly(pnlInvalid)
        End If
    End Sub

    Private Function CurrentToken() As String
        Dim raw As String = Convert.ToString(Request.QueryString(NewsletterConfirmationService.TokenParameter))
        Return raw.Trim()
    End Function

    Private Sub ShowOnly(ByVal visible As Panel)
        For Each p As Panel In New Panel() {pnlConfirm, pnlDone, pnlAlready, pnlInvalid, pnlRetry}
            p.Visible = (p Is visible)
        Next
    End Sub
End Class
