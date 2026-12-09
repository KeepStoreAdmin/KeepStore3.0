Imports MySql.Data.MySqlClient
Partial Class logout
    Inherits System.Web.UI.Page

    ' LOGOUT-QUERY-VALIDATION-1A: con una query che la convalida di ASP.NET rifiuta (`<script>`, `&#`) il ciclo della pagina andava alla pagina
    ' di errore prima di PreInit, e l'utente restava collegato. Con una query qualsiasi (al logout non serve) la richiesta non entra nel ciclo
    ' della pagina: 303 verso logout.aspx senza query, poi uscita completa; la pagina pulita mostra il messaggio. La query si guarda solo da
    ' Request.Url.Query, senza convalida, e non si inoltra. Senza query tutto resta come prima. Prova: Tools\Test-LogoutQueryValidation.ps1.
    Public Overrides Sub ProcessRequest(ByVal context As HttpContext)
        If context IsNot Nothing AndAlso context.Request.Url.Query.Length > 0 Then
            KeepStoreBridgeRedirect.Send(context, 303, KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, "logout.aspx"))
            context.Response.Cache.SetCacheability(HttpCacheability.NoCache)
            context.Response.Cache.SetNoStore()
            SignOutNow(context)
            Return
        End If
        MyBase.ProcessRequest(context)
    End Sub

    ' Uscita senza il ciclo della pagina: dispositivo ricordato (cookie e revoca), poi la sessione. Dopo Send, cosi i cookie restano sul 303.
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

    ' AUTH-STAY-SIGNED-IN-2B: l'uscita scollega anche il dispositivo ricordato. Avviene qui, prima del master, perche il master puo
    ' rifiutare la richiesta (account disabilitato, errore) prima che la pagina arrivi a Page_Load.
    Protected Sub Page_PreInit(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreInit
        KeepStoreStaySignedInWeb.SignOut(HttpContext.Current)
    End Sub

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not IsPostBack Then
            EseguiLogout()
        End If
    End Sub

    Private Sub EseguiLogout()
        ' Il carrello autenticato resta persistente tra logout e login.
        Try
            Session.Clear()
            Session.Abandon()
        Catch
            ' Se per qualche motivo fa storie, non blocco la pagina di logout.
        End Try

        ' Nessun redirect qui: viene renderizzata logout.aspx
        ' con il messaggio "Sei stato disconnesso correttamente."
    End Sub

End Class
