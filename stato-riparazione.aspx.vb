Imports System.Data
Imports System.Globalization
Imports MySql.Data.MySqlClient

' GESTIONALE-ASSISTENZA-3E. Il cliente apre il QR del tagliando o il link e vede a che punto e la sua riparazione. Sola lettura, senza accesso.
' Codice sbagliato, scaduto o di un altro negozio: sempre la stessa risposta 404. Database fermo o non ancora aggiornato: 503, mai letture diverse.
Partial Class stato_riparazione
    Inherits System.Web.UI.Page

    Protected CompanyAttribute As String = String.Empty

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()
        Response.AppendHeader("X-Robots-Tag", "noindex, nofollow")

        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(Context)
        Dim code As String = AssistenzaStatoWeb.ParseCode(Request.QueryString.GetValues("c"))
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then
            ShowMissing()
            Return
        End If
        RenderBrand(tenant)
        ltRecapiti.Text = AssistenzaStatoWeb.Contacts(tenant.SupportPhone, tenant.SupportEmail)
        If code Is Nothing Then
            ShowMissing()
            Return
        End If

        Try
            Using data As DataSet = AssistenzaStatoWeb.Read(System.Configuration.ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString, tenant.CompanyId, code)
                If data.Tables.Count < 2 OrElse data.Tables(0).Rows.Count <> 1 Then
                    ShowMissing()
                    Return
                End If
                ltRiparazione.Text = AssistenzaStatoWeb.Render(data.Tables(0).Rows(0), data.Tables(1), Date.Today)
            End Using
        Catch ex As MySqlException
            KeepStoreLog.Info("stato-riparazione", "result=failed code=" & ex.Number.ToString(CultureInfo.InvariantCulture))
            ShowMessage(503, "Riprova fra poco", "In questo momento non riusciamo a mostrarti la riparazione. Riprova fra qualche minuto o contatta il negozio.")
        End Try
    End Sub

    Private Sub ShowMissing()
        ShowMessage(404, "Riparazione non trovata", "Il link non è valido oppure è scaduto. Chiedi al negozio: possono mandartene uno nuovo.")
    End Sub

    Private Sub ShowMessage(ByVal status As Integer, ByVal title As String, ByVal text As String)
        phMessaggio.Visible = True
        ltTitolo.Text = title
        ltTesto.Text = text
        Response.StatusCode = status
        Response.TrySkipIisCustomErrors = True
    End Sub

    ' Come vetrina_interna: il logo solo se il nome salvato e gia valido e il file esiste, altrimenti il nome del negozio.
    Private Sub RenderBrand(ByVal tenant As StorefrontSeoTenantIdentity)
        CompanyAttribute = tenant.CompanyId.ToString(CultureInfo.InvariantCulture)
        Dim nome As String = If(tenant.CompanyName, String.Empty).Trim()
        Dim logo As String = If(tenant.LogoFileName, String.Empty).Trim()
        If logo.Length > 0 AndAlso String.Equals(KeepStoreEmailLogo.SafeLogoFileName(logo), logo, StringComparison.Ordinal) AndAlso IO.File.Exists(Server.MapPath(KeepStoreEmailLogo.BuildLogoPath(logo))) Then
            ltMarchio.Text = "<img class=""ks-rip-testata__logo"" src=""" & HttpUtility.HtmlAttributeEncode(KeepStoreEmailLogo.BuildLogoPath(logo)) & """ alt=""" & HttpUtility.HtmlAttributeEncode(nome) & """ />"
        ElseIf nome.Length > 0 Then
            ltMarchio.Text = "<span class=""ks-rip-testata__nome"">" & HttpUtility.HtmlEncode(nome) & "</span>"
        End If
    End Sub
End Class
