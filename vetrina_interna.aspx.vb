Imports System.Data
Imports System.Globalization
Imports MySql.Data.MySqlClient

Partial Class vetrina_interna
    Inherits System.Web.UI.Page

    ' VETRINA-INTERNA-TOTEM-1A. Prima la pagina mostrava a chiunque i prezzi del listino scritto in ?n=. Decisione del PO (02/12/2026): senza chiave
    ' solo il listino pubblico dell'azienda del sito (quello che vede gia chiunque); un altro listino solo con la chiave dell'azienda in ?k=
    ' (tabella vetrina_interna_chiavi, docs/VETRINA_INTERNA_DB_SCRIPTS.md). Altrimenti pagina vuota con 404, senza leggere gli articoli.
    ' VETRINA-INTERNA-DESIGN-1A: azienda del sito per il colore (data-ks-company, come Page.master) e per il marchio della testata.
    Protected CompanyAttribute As String = String.Empty

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        Response.Cache.SetCacheability(HttpCacheability.Private)
        Response.Cache.SetNoStore()
        RenderBrand(StorefrontSeoTenantContext.Resolve(Context))
        Dim allowedPriceListId As Integer = ResolveAllowedPriceList()
        If allowedPriceListId <= 0 Then
            Repeater1.DataSourceID = String.Empty
            Repeater1.Visible = False
            Response.StatusCode = 404
            Response.TrySkipIisCustomErrors = True
            Return
        End If
        SqlData_ArticoliVetrina.SelectParameters("NListino").DefaultValue = allowedPriceListId.ToString(CultureInfo.InvariantCulture)
    End Sub

    ' Logo solo se il nome salvato e gia valido cosi com'e (SafeLogoFileName sostituirebbe un nome non valido con logo.svg, cioe il marchio
    ' di un'altra vetrina) e il file esiste; altrimenti il nome dell'azienda codificato. Azienda non risolta: testata senza marchio.
    Private Sub RenderBrand(ByVal tenant As StorefrontSeoTenantIdentity)
        If tenant Is Nothing Then Return
        CompanyAttribute = tenant.CompanyId.ToString(CultureInfo.InvariantCulture)
        Dim logoName As String = If(tenant.LogoFileName, String.Empty).Trim()
        If logoName.Length > 0 AndAlso String.Equals(KeepStoreEmailLogo.SafeLogoFileName(logoName), logoName, StringComparison.Ordinal) AndAlso IO.File.Exists(Server.MapPath(KeepStoreEmailLogo.BuildLogoPath(logoName))) Then
            ltMarchio.Text = "<img class=""ks-vetrina-testata__logo"" src=""" & HttpUtility.HtmlAttributeEncode(KeepStoreEmailLogo.BuildLogoPath(logoName)) & """ alt=""" & HttpUtility.HtmlAttributeEncode(If(tenant.CompanyName, String.Empty).Trim()) & """ />"
        ElseIf Not String.IsNullOrWhiteSpace(tenant.CompanyName) Then
            ltMarchio.Text = "<span class=""ks-vetrina-testata__nome"">" & HttpUtility.HtmlEncode(tenant.CompanyName.Trim()) & "</span>"
        End If
    End Sub

    Private Function ResolveAllowedPriceList() As Integer
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(Context)
        If tenant Is Nothing Then Return 0
        Dim publicPriceListId As Integer = StorefrontCommercialIsolationPolicy.ResolveAnonymousPriceList(tenant.CompanyId, tenant.DefaultPriceListId)
        Dim requested As Integer = KeepStoreVetrinaInterna.ParsePriceList(Request.QueryString.GetValues("n"))
        If publicPriceListId <= 0 OrElse requested < 0 Then Return 0
        Dim keyRequired As Boolean = KeepStorePriceVisibility.HiddenForCompany(tenant.CompanyId)
        If Not keyRequired AndAlso (requested = 0 OrElse requested = publicPriceListId) Then Return publicPriceListId
        Dim keyGiven As String = KeepStoreVetrinaInterna.ParseKey(Request.QueryString.GetValues("k"))
        If keyGiven Is Nothing Then Return 0
        Return KeepStoreVetrinaInterna.AllowedPriceList(requested, publicPriceListId, keyGiven, ReadCompanyKey(tenant.CompanyId), keyRequired)
    End Function

    ' Chiave dell'azienda; tabella assente (database non ancora allineato), riga assente o errore = Nothing (solo il listino pubblico).
    Private Shared Function ReadCompanyKey(ByVal companyId As Integer) As String
        Try
            Dim settings As System.Configuration.ConnectionStringSettings = System.Configuration.ConfigurationManager.ConnectionStrings("EntropicConnectionString")
            If settings Is Nothing OrElse String.IsNullOrWhiteSpace(settings.ConnectionString) Then Return Nothing
            Using connection As New MySqlConnection(settings.ConnectionString)
                connection.Open()
                Using command As New MySqlCommand("SELECT ChiaveAccesso FROM vetrina_interna_chiavi WHERE AziendeId = @AziendeId LIMIT 1", connection)
                    command.Parameters.Add("@AziendeId", MySqlDbType.Int32).Value = companyId
                    Dim value As Object = command.ExecuteScalar()
                    If value Is Nothing OrElse Convert.IsDBNull(value) Then Return Nothing
                    Return Convert.ToString(value, CultureInfo.InvariantCulture)
                End Using
            End Using
        Catch ex As MySqlException
            Return Nothing
        End Try
    End Function

    ' VETRINA-INTERNA-REFRESH-1A. Ogni scheda: marca e titolo codificati, prezzo in testo (stesso valore e arrotondamento di prima: promozionale
    ' se InOfferta=1 e quantita minima 1, altrimenti PrezzoIvato), "Offerta" con il prezzo precedente barrato solo con la regola dello sconto
    ' del sito (StorefrontPriceState.ShowsDiscount), nessun prezzo = "Prezzo su richiesta"; bollino solo da /Public/assets/images/bollini/.
    Protected Sub Repeater1_ItemDataBound(ByVal sender As Object, ByVal e As System.Web.UI.WebControls.RepeaterItemEventArgs) Handles Repeater1.ItemDataBound
        If e.Item.ItemType <> ListItemType.Item AndAlso e.Item.ItemType <> ListItemType.AlternatingItem Then Return
        Dim row As Object = e.Item.DataItem

        CType(e.Item.FindControl("ltMarca"), Literal).Text = Convert.ToString(DataBinder.Eval(row, "MarcheDescrizione"), CultureInfo.InvariantCulture).Trim()
        CType(e.Item.FindControl("ltTitolo"), Literal).Text = Convert.ToString(DataBinder.Eval(row, "Descrizione1"), CultureInfo.InvariantCulture).Trim()

        Dim inOffer As Boolean = Convert.ToString(DataBinder.Eval(row, "InOfferta"), CultureInfo.InvariantCulture) = "1" AndAlso
            Convert.ToString(DataBinder.Eval(row, "OfferteQntMinima"), CultureInfo.InvariantCulture) = "1"
        Dim baseCents As Long = KeepStoreVetrinaInterna.PriceCents(DataBinder.Eval(row, "PrezzoIvato"))
        Dim shownCents As Long = If(inOffer, KeepStoreVetrinaInterna.PriceCents(DataBinder.Eval(row, "PrezzoPromoIvato")), baseCents)
        Dim discount As Boolean = inOffer AndAlso baseCents > 0 AndAlso shownCents > 0 AndAlso
            StorefrontPriceState.ShowsDiscount(baseCents / 100D, shownCents / 100D)
        CType(e.Item.FindControl("ltPrezzo"), Literal).Text = PriceHtml(shownCents, baseCents, discount)

        ' VETRINA-INTERNA-DESIGN-1A: codice dell'articolo nell'invito (gia pubblico nella scheda prodotto), codificato, nascosto se vuoto.
        Dim codice As String = Convert.ToString(DataBinder.Eval(row, "Codice"), CultureInfo.InvariantCulture).Trim()
        CType(e.Item.FindControl("ltCodice"), Literal).Text = If(codice.Length = 0, String.Empty, "<p class=""ks-invito__codice"">Codice <strong>" & HttpUtility.HtmlEncode(codice) & "</strong></p>")

        ' Bollini di offerta solo con lo sconto vero (decisione del PO 03/12/2026); versione = data del file, perche i nomi restano gli stessi.
        Dim bollino As String = KeepStoreVetrinaInterna.BollinoFileName(DataBinder.Eval(row, "path"))
        If bollino IsNot Nothing AndAlso KeepStoreVetrinaInterna.ShowsBollino(bollino, discount) Then
            Dim bollinoPath As String = Server.MapPath(BollinoFolder & bollino)
            If IO.File.Exists(bollinoPath) Then
                Dim img As Image = CType(e.Item.FindControl("imgBollino"), Image)
                img.ImageUrl = BollinoFolder & Uri.EscapeDataString(bollino) & "?v=" & IO.File.GetLastWriteTimeUtc(bollinoPath).Ticks.ToString(CultureInfo.InvariantCulture)
                img.Visible = True
            End If
        End If
    End Sub

    Private Const BollinoFolder As String = "/Public/assets/images/bollini/"

    Private Shared Function PriceHtml(ByVal shownCents As Long, ByVal baseCents As Long, ByVal discount As Boolean) As String
        If shownCents <= 0 Then
            Return "<div class=""ks-prezzo ks-prezzo--richiesta""><span class=""ks-prezzo__importo"">Prezzo su richiesta</span></div>"
        End If
        Dim text As String = KeepStoreVetrinaInterna.PriceText(shownCents)
        Dim css As String = "ks-prezzo" & If(discount, " ks-prezzo--offerta", "") & If(text.Length > 9, " ks-prezzo--lungo", "")
        Dim html As New Text.StringBuilder()
        html.Append("<div class=""").Append(css).Append(""" data-ks-cents=""").Append(shownCents.ToString(CultureInfo.InvariantCulture)).Append(""">")
        If discount Then
            html.Append("<span class=""ks-prezzo__etichetta"">Offerta</span>")
            html.Append("<span class=""ks-prezzo__prima""><span class=""ks-prezzo__nascosto"">Prima </span>").Append(HttpUtility.HtmlEncode(KeepStoreVetrinaInterna.PriceText(baseCents))).Append("</span>")
        End If
        html.Append("<span class=""ks-prezzo__importo"">").Append(HttpUtility.HtmlEncode(text)).Append("</span></div>")
        Return html.ToString()
    End Function
End Class
