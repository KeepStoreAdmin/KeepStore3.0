Imports MySql.Data.MySqlClient
Partial Class logout
    Inherits System.Web.UI.Page

    ' LOGOUT-POST-ONLY-1A: si esce SOLO con un POST che porta il gettone anti-falsificazione della sessione (campo csrfToken del form
    ' ksLogoutForm del master, inviato dai pulsanti <button form="ksLogoutForm"> della barra dell'account, del riquadro Esci e della
    ' conferma qui sotto). Prima ogni GET faceva uscire: un link o un rinvio da un altro sito bastava. Prima il metodo, poi la query:
    ' - POST: mai il ciclo della pagina (niente ViewState di altre pagine); gettone letto senza convalida; valido = 303 verso logout.aspx,
    '   no-store, poi uscita (il cookie del dispositivo cancellato resta sul 303); non valido = lo stesso 303 senza uscita;
    ' - GET e HEAD con una query: 303 verso logout.aspx senza query e senza uscita (LOGOUT-QUERY-VALIDATION-1A: la query non si convalida);
    ' - altri metodi: 405 (sul LAB IIS li respinge gia prima); GET e HEAD senza query: la pagina, che non fa uscire. Prova: Tools\Test-LogoutPostOnly.ps1.
    Public Overrides Sub ProcessRequest(ByVal context As HttpContext)
        If context Is Nothing Then Return
        Dim method As String = context.Request.HttpMethod
        If String.Equals(method, "POST", StringComparison.Ordinal) Then
            Dim valid As Boolean = CatalogAsyncCartSupport.ValidateCsrfToken(context, context.Request.Unvalidated.Form("csrfToken"))
            SendToCleanPage(context)
            If valid Then SignOutNow(context)
            Return
        End If
        If Not String.Equals(method, "GET", StringComparison.Ordinal) AndAlso Not String.Equals(method, "HEAD", StringComparison.Ordinal) Then
            Dim r As HttpResponse = context.Response
            r.Clear()
            r.StatusCode = 405
            r.AppendHeader("Allow", "GET, HEAD, POST")
            r.Cache.SetCacheability(HttpCacheability.NoCache)
            r.Cache.SetNoStore()
            r.TrySkipIisCustomErrors = True
            r.SuppressContent = True
            Return
        End If
        If context.Request.Url.Query.Length > 0 Then
            SendToCleanPage(context)
            Return
        End If
        MyBase.ProcessRequest(context)
    End Sub

    Private Shared Sub SendToCleanPage(ByVal context As HttpContext)
        KeepStoreBridgeRedirect.Send(context, 303, KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, "logout.aspx"))
        context.Response.Cache.SetCacheability(HttpCacheability.NoCache)
        context.Response.Cache.SetNoStore()
    End Sub

    ' Uscita senza il ciclo della pagina: dispositivo ricordato (cookie e revoca), poi la sessione.
    Private Shared Sub SignOutNow(ByVal context As HttpContext)
        KeepStoreStaySignedInWeb.SignOut(context)
        Try
            Dim session As System.Web.SessionState.HttpSessionState = context.Session
            If session IsNot Nothing Then
                session.Clear()
                session.Abandon()
            End If
        Catch
        End Try
    End Sub

    ' La pagina non fa uscire: chiede conferma se c'e un accesso (LoginId in sessione) o un dispositivo ricordato (il cookie puo essere gia
    ' revocato, quindi un testo neutro); altrimenti conferma l'uscita. Il carrello autenticato resta persistente tra uscita e accesso.
    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        Dim loginId As Integer = 0
        Try
            If Session IsNot Nothing Then Integer.TryParse(Convert.ToString(Session("LoginId")), loginId)
        Catch
            loginId = 0
        End Try
        Dim hasDevice As Boolean = KeepStoreStaySignedInWeb.ReadCookie(HttpContext.Current).Length > 0
        phConfirm.Visible = loginId > 0 OrElse hasDevice
        phDone.Visible = Not phConfirm.Visible
        If loginId > 0 Then
            litConfirmTitle.Text = "Vuoi uscire dal tuo account?"
            litConfirmLead.Text = "Chiudi la sessione su questo dispositivo."
        Else
            litConfirmTitle.Text = "Vuoi scollegare questo dispositivo?"
            litConfirmLead.Text = "Il dispositivo non resterà collegato al tuo account."
        End If
    End Sub

End Class
