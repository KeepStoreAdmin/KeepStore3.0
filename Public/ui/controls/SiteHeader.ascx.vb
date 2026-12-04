Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports System.IO
Imports System.Text
Imports System.Web
Imports System.Web.Hosting
Imports System.Web.UI
Imports System.Web.UI.HtmlControls
Imports System.Web.UI.WebControls
Imports MySql.Data.MySqlClient

Partial Class SiteHeader
    Inherits System.Web.UI.UserControl

    Private Const DefaultLogoVirtual As String = "~/Public/assets/images/logo/logo.svg"
    Private Const DefaultMobileLogoVirtual As String = "~/Public/assets/images/logo/logo.svg"
    Private Const DefaultFaviconVirtual As String = "~/Public/assets/images/favicons/entropic.ico"
    Private Const DefaultAppleTouchIconVirtual As String = "~/Public/assets/images/favicons/apple-touch-icon.png"
    Private Const DefaultFavicon32Virtual As String = "~/Public/assets/images/favicons/favicon-32x32.png"
    Private Const DefaultFavicon16Virtual As String = "~/Public/assets/images/favicons/favicon-16x16.png"
    Private Const DefaultPhoneText As String = ""
    Private Const DefaultEmailText As String = ""
    Private Const FreeShippingPromoCacheSeconds As Integer = 120
    Private _headerCurrentScope As CatalogTaxonomyContext

    Private Class HeaderLogoInfo
        Public Property DesktopLogoFile As String = String.Empty
        Public Property MobileLogoFile As String = String.Empty
        Public Property CompanyName As String = String.Empty
    End Class

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        BindLogo()
        BindAccountLinks()
        RegisterHeadIconsScript()

        If Not IsPostBack Then
            BindHeaderData()
            DispatchNativeMobileSearch()
            FillSearchBoxesFromQuery()
        End If
    End Sub

    ' Nei risultati del catalogo il campo mostra la parola cercata (stesso testo di articoli.aspx.vb: q, 80 caratteri, senza #up).
    ' Solo nel GET iniziale: nei postback il campo tiene cio che il cliente ha scritto. TextBox.Text codifica da se.
    Private Sub FillSearchBoxesFromQuery()
        If Not String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) OrElse
            Not String.Equals(Request.AppRelativeCurrentExecutionFilePath, "~/articoli.aspx", StringComparison.OrdinalIgnoreCase) Then Return
        Dim text As String = If(Request.QueryString("q"), String.Empty).Trim()
        If text.Length > 80 Then text = text.Substring(0, 80)
        text = text.Replace("%23up", "").Replace("#up", "")
        If text.Length = 0 Then Return
        tbCerca.Text = text
        tbCercaMobile.Text = text
    End Sub

    Private Sub DispatchNativeMobileSearch()
        If Not String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) OrElse
            Request.QueryString("ksms") <> "1" OrElse
            Not String.Equals(Request.AppRelativeCurrentExecutionFilePath, "~/articoli.aspx", StringComparison.OrdinalIgnoreCase) Then Return

        Dim selectedScope As String = Convert.ToString(Request.QueryString(product_cat_mobile.UniqueID))
        Dim target As String = ResolveUrl("~/articoli.aspx")
        Dim item As ListItem = product_cat_mobile.Items.FindByValue(selectedScope)
        If item IsNot Nothing AndAlso Not String.IsNullOrEmpty(item.Value) Then
            Dim candidate As String = item.Value
            Dim parsed As Uri = Nothing
            Dim path As String = candidate.Split("?"c)(0)
            If Not candidate.Contains("\") AndAlso Not candidate.Contains("#") AndAlso
                Not candidate.Contains("%") AndAlso Not candidate.Contains(":") AndAlso
                Uri.TryCreate(candidate, UriKind.Relative, parsed) AndAlso
                (String.Equals(path, "articoli.aspx", StringComparison.OrdinalIgnoreCase) OrElse
                 String.Equals(path, "~/articoli.aspx", StringComparison.OrdinalIgnoreCase) OrElse
                 String.Equals(path, ResolveUrl("~/articoli.aspx"), StringComparison.OrdinalIgnoreCase)) Then
                Dim queryIndex As Integer = candidate.IndexOf("?"c)
                Dim scopeQuery = HttpUtility.ParseQueryString(If(queryIndex >= 0, candidate.Substring(queryIndex + 1), String.Empty))
                scopeQuery.Remove("q")
                scopeQuery.Remove("ksms")
                Dim scopeSuffix As String = scopeQuery.ToString()
                If scopeSuffix.Length > 0 Then target &= "?" & scopeSuffix
            End If
        End If

        Dim text As String = Convert.ToString(Request.QueryString(tbCercaMobile.UniqueID)).Trim()
        If text.Length > 80 Then text = text.Substring(0, 80)
        If text.Length > 0 Then target &= If(target.Contains("?"), "&", "?") & "q=" & HttpUtility.UrlEncode(text)
        ' End the page lifecycle before catalog LoadComplete, not only the HTTP pipeline.
        Response.Redirect(target, True)
    End Sub

    Protected Sub Page_PreRender(ByVal sender As Object, ByVal e As EventArgs) Handles Me.PreRender
        BindAccountLinks()
        If IsPostBack Then
            Dim catalogMenu As List(Of CatalogMenuSector) = CatalogMenuProvider.LoadCatalogMenuCached()
            _headerCurrentScope = ResolveHeaderSearchScope(catalogMenu, Request.QueryString)
            BindDesktopCatalog(catalogMenu)
            ' Il menu mobile non salva piu il proprio testo nel ViewState (era il pezzo piu grande di ogni pagina):
            ' dopo un postback si ricostruisce qui, come il menu desktop.
            BindMobileCatalog(catalogMenu)
        End If
    End Sub

    Private Sub BindHeaderData()
        Dim catalogMenu As List(Of CatalogMenuSector) = CatalogMenuProvider.LoadCatalogMenuCached()

        BindSearchCategories(catalogMenu)
        BindDesktopCatalog(catalogMenu)
        BindMobileCatalog(catalogMenu)
        BindCompanyContacts()
        BindFreeShippingPromo()
    End Sub

    Private Sub BindSearchCategories(ByVal sectors As List(Of CatalogMenuSector))
        If product_cat Is Nothing OrElse product_cat_mobile Is Nothing Then
            Return
        End If

        Dim currentScope As CatalogTaxonomyContext = ResolveHeaderSearchScope(sectors, Request.QueryString)
        _headerCurrentScope = currentScope
        Dim selectedSectorId As Integer = currentScope.SectorId
        Dim selectedCategoryId As Integer = currentScope.CategoryId

        product_cat.Items.Clear()
        product_cat_mobile.Items.Clear()

        product_cat.Items.Add(New ListItem("Tutti i settori", String.Empty))
        product_cat_mobile.Items.Add(New ListItem("Tutti i settori", String.Empty))

        If selectedSectorId > 0 OrElse selectedCategoryId > 0 Then
            product_cat.ClearSelection()
            product_cat_mobile.ClearSelection()
        End If

        For Each sector As CatalogMenuSector In sectors
            Dim text As String = If(String.IsNullOrWhiteSpace(sector.Descrizione), "Settore " & sector.Id.ToString(), sector.Descrizione.Trim())
            Dim value As String = sector.DefaultUrl

            Dim desktopItem As New ListItem(text, value)
            Dim mobileItem As New ListItem(text, value)
            If selectedCategoryId <= 0 AndAlso selectedSectorId > 0 AndAlso sector.Id = selectedSectorId Then
                desktopItem.Selected = True
                mobileItem.Selected = True
            End If

            product_cat.Items.Add(desktopItem)
            product_cat_mobile.Items.Add(mobileItem)

            If sector.Categories Is Nothing Then
                Continue For
            End If

            For Each category As CatalogMenuCategory In sector.Categories
                If category Is Nothing Then
                    Continue For
                End If

                Dim categoryText As String = text & " / " & If(String.IsNullOrWhiteSpace(category.Descrizione), "Categoria " & category.Id.ToString(), category.Descrizione.Trim())
                Dim categoryDesktopItem As New ListItem(categoryText, category.DefaultUrl)
                Dim categoryMobileItem As New ListItem(categoryText, category.DefaultUrl)
                If selectedCategoryId > 0 AndAlso category.Id = selectedCategoryId AndAlso
                   category.SettoriId = selectedSectorId AndAlso sector.Id = selectedSectorId Then
                    categoryDesktopItem.Selected = True
                    categoryMobileItem.Selected = True
                End If

                product_cat.Items.Add(categoryDesktopItem)
                product_cat_mobile.Items.Add(categoryMobileItem)
            Next
        Next
    End Sub

    Private Shared Function ResolveHeaderSearchScope(ByVal sectors As List(Of CatalogMenuSector),
                                                      ByVal query As System.Collections.Specialized.NameValueCollection) As CatalogTaxonomyContext
        Dim neutral As New CatalogTaxonomyContext()
        If query Is Nothing Then Return neutral

        Dim ids(2) As Integer
        Dim keys As String() = {"st", "ct", "tp"}
        For index As Integer = 0 To keys.Length - 1
            Dim values As String() = query.GetValues(keys(index))
            If values Is Nothing Then Continue For
            If values.Length <> 1 OrElse
               Not Integer.TryParse(If(values(0), String.Empty).Trim(), NumberStyles.None, CultureInfo.InvariantCulture, ids(index)) OrElse
               ids(index) <= 0 Then Return neutral
        Next

        ' Reject unknown explicit parents before resolving a valid but discordant chain.
        ' All resolutions use the already-loaded tree: no additional provider/SQL calls.
        If ids(0) > 0 AndAlso Not CatalogTaxonomyResolver.Resolve(sectors, ids(0), 0, Nothing).HasSector Then Return neutral
        If ids(1) > 0 AndAlso Not CatalogTaxonomyResolver.Resolve(sectors, 0, ids(1), Nothing).HasCategory Then Return neutral
        Dim tipology As String = If(ids(2) > 0, ids(2).ToString(CultureInfo.InvariantCulture), Nothing)
        Dim resolved As CatalogTaxonomyContext = CatalogTaxonomyResolver.Resolve(sectors, ids(0), ids(1), tipology)
        If ids(2) > 0 AndAlso Not resolved.HasTipology Then Return neutral
        Return resolved
    End Function

    Private Sub BindMobileCatalog(ByVal sectors As List(Of CatalogMenuSector))
        If rptNavSettoriMobile Is Nothing Then
            Return
        End If

        rptNavSettoriMobile.DataSource = sectors
        rptNavSettoriMobile.DataBind()
    End Sub

    Private Sub BindDesktopCatalog(ByVal sectors As List(Of CatalogMenuSector))
        If litDepartmentsBar IsNot Nothing Then
            litDepartmentsBar.Text = BuildDepartmentsBarHtml(sectors)
        End If

        If litDesktopCatalogMegaMenu Is Nothing Then
            Return
        End If

        litDesktopCatalogMegaMenu.Text = BuildDesktopCatalogMegaMenuHtml(sectors)
    End Sub

    ' Barra dei reparti sempre visibile (solo desktop). Stessa sorgente del megamenu (provider unico, ordine del gestionale);
    ' il CSS ne mostra una riga, gli altri reparti restano nel menu Catalogo e dietro "Tutti i reparti".
    Private Function BuildDepartmentsBarHtml(ByVal sectors As List(Of CatalogMenuSector)) As String
        If sectors Is Nothing OrElse sectors.Count = 0 Then
            Return String.Empty
        End If

        Dim scope As CatalogTaxonomyContext = If(_headerCurrentScope, New CatalogTaxonomyContext())
        Dim items As New StringBuilder()
        Dim count As Integer = 0

        For Each sector As CatalogMenuSector In sectors
            If sector Is Nothing OrElse String.IsNullOrWhiteSpace(sector.Descrizione) Then
                Continue For
            End If

            Dim onPath As Boolean = scope.HasSector AndAlso sector.Id = scope.SectorId
            items.Append("<li class='ks-dept-item")
            If onPath Then items.Append(" is-current")
            items.Append("'><a class='ks-dept-link body-md-2' href='")
            items.Append(HttpUtility.HtmlAttributeEncode(sector.DefaultUrl))
            items.Append("'")
            AppendDesktopCatalogPathAttributes(items, onPath, onPath AndAlso Not scope.HasCategory)
            items.Append(">")
            items.Append(HttpUtility.HtmlEncode(sector.Descrizione))
            items.Append("</a></li>")
            count += 1
        Next

        If count = 0 Then
            Return String.Empty
        End If

        Return "<div id='ksDepartmentsBar' class='ks-departments-bar d-none d-xl-block'><div class='container'>" &
               "<nav class='ks-dept-nav' aria-label='Reparti'><ul class='ks-dept-list'>" & items.ToString() &
               "</ul><a class='ks-dept-all body-md-2' href='articoli.aspx'>Tutti i reparti</a></nav></div></div>"
    End Function

    ' KS-A04-NAV-ACTIVE-1A: la voce attiva del menu principale segue la pagina corrente (prima "Home" era scritta fissa come attiva su ogni pagina).
    ' "Guida agli acquisti" e un'ancora della HOME: non e mai la pagina corrente.
    Friend Shared Function ResolveMainNavCurrent(ByVal appRelativePath As String, ByVal inPromo As String) As String
        If String.IsNullOrEmpty(appRelativePath) Then Return String.Empty
        If String.Equals(appRelativePath, "~/Default.aspx", StringComparison.OrdinalIgnoreCase) Then Return "home"
        If String.Equals(appRelativePath, "~/articoli.aspx", StringComparison.OrdinalIgnoreCase) AndAlso String.Equals(inPromo, "1", StringComparison.Ordinal) Then Return "offers"
        If String.Equals(appRelativePath, "~/Contattaci.aspx", StringComparison.OrdinalIgnoreCase) Then Return "contact"
        Return String.Empty
    End Function

    Friend Shared Function NavActiveClass(ByVal current As String, ByVal key As String) As String
        If Not String.IsNullOrEmpty(key) AndAlso current = key Then Return " active"
        Return String.Empty
    End Function

    Friend Shared Function NavCurrentAttr(ByVal current As String, ByVal key As String) As String
        If Not String.IsNullOrEmpty(key) AndAlso current = key Then Return " aria-current=""page"""
        Return String.Empty
    End Function

    Private mainNavKeyCache As String

    Private Function MainNavKey() As String
        If mainNavKeyCache Is Nothing Then
            mainNavKeyCache = ResolveMainNavCurrent(Request.AppRelativeCurrentExecutionFilePath, Request.QueryString("inpromo"))
        End If
        Return mainNavKeyCache
    End Function

    Protected Function MainNavActive(ByVal key As String) As String
        Return NavActiveClass(MainNavKey(), key)
    End Function

    Protected Function MainNavCurrent(ByVal key As String) As String
        Return NavCurrentAttr(MainNavKey(), key)
    End Function
    ' HOME-MOBILE-MENU-1B: nel menu del telefono una voce senza sottolivelli e un collegamento diretto (come «Vedi la categoria» del menu grande),
    ' e il ramo della pagina corrente e segnato con gli stessi attributi del menu grande, dallo stesso scopo (_headerCurrentScope).
    Protected Function MobileHasChildren(ByVal item As Object) As Boolean
        Dim sector As CatalogMenuSector = TryCast(item, CatalogMenuSector)
        If sector IsNot Nothing Then Return sector.Categories IsNot Nothing AndAlso sector.Categories.Count > 0
        Dim category As CatalogMenuCategory = TryCast(item, CatalogMenuCategory)
        If category IsNot Nothing Then Return category.Children IsNot Nothing AndAlso category.Children.Count > 0
        Return False
    End Function

    ' Ruoli: "branch" = pulsante che apre il livello (solo «ancestor»); "all" = «Tutto in <nome>» (pagina corrente se lo scopo si ferma li);
    ' "leaf" = collegamento diretto o tipologia. Restituisce "", "ancestor" oppure "current": al piu un «current» per menu.
    Friend Shared Function ResolveMobilePathState(ByVal scope As CatalogTaxonomyContext, ByVal item As Object, ByVal role As String) As String
        If scope Is Nothing OrElse Not scope.HasSector OrElse item Is Nothing Then Return String.Empty
        Dim onPath As Boolean = False
        Dim atEnd As Boolean = False
        Dim sector As CatalogMenuSector = TryCast(item, CatalogMenuSector)
        Dim category As CatalogMenuCategory = TryCast(item, CatalogMenuCategory)
        Dim node As CatalogMenuNode = TryCast(item, CatalogMenuNode)
        If sector IsNot Nothing Then
            onPath = sector.Id = scope.SectorId
            atEnd = Not scope.HasCategory
        ElseIf category IsNot Nothing Then
            onPath = scope.HasCategory AndAlso category.Id = scope.CategoryId AndAlso category.SettoriId = scope.SectorId
            atEnd = Not scope.HasTipology
        ElseIf node IsNot Nothing Then
            onPath = scope.HasCategory AndAlso scope.HasTipology AndAlso node.Id = scope.TipologyId AndAlso node.ParentId = scope.CategoryId
            atEnd = True
        End If
        If Not onPath Then Return String.Empty
        If String.Equals(role, "branch", StringComparison.Ordinal) Then Return "ancestor"
        Return If(atEnd, "current", String.Empty)
    End Function

    Protected Function MobilePathAttributes(ByVal item As Object, ByVal role As String) As String
        Dim state As String = ResolveMobilePathState(_headerCurrentScope, item, role)
        If state.Length = 0 Then Return String.Empty
        Dim sb As New StringBuilder()
        AppendDesktopCatalogPathAttributes(sb, True, String.Equals(state, "current", StringComparison.Ordinal))
        Return sb.ToString()
    End Function

    Protected Function MobileSectorMediaClass(ByVal imgUrl As Object) As String
        Dim value As String = Convert.ToString(imgUrl)
        If String.IsNullOrWhiteSpace(value) Then
            Return "ks-mobile-nav-media is-empty"
        End If

        Return "ks-mobile-nav-media"
    End Function

    Protected Function RenderMobileSectorImage(ByVal imgUrl As Object, ByVal descrizione As Object) As String
        Dim src As String = Convert.ToString(imgUrl).Trim()
        If String.IsNullOrWhiteSpace(src) Then
            Return String.Empty
        End If

        Dim altText As String = HttpUtility.HtmlAttributeEncode(Convert.ToString(descrizione))
        Return "<img src='" & HttpUtility.HtmlAttributeEncode(src) & "' alt='" & altText & "' onerror=""this.style.display='none';this.parentNode.classList.add('is-empty');"" />"
    End Function

    Protected Sub rptNavSettoriMobile_ItemDataBound(ByVal sender As Object, ByVal e As RepeaterItemEventArgs)
        If e.Item Is Nothing OrElse (e.Item.ItemType <> ListItemType.Item AndAlso e.Item.ItemType <> ListItemType.AlternatingItem) Then
            Return
        End If

        Dim sector As CatalogMenuSector = TryCast(e.Item.DataItem, CatalogMenuSector)
        Dim rpt As Repeater = TryCast(e.Item.FindControl("rptNavCategorieMobile"), Repeater)
        If sector Is Nothing OrElse rpt Is Nothing Then
            Return
        End If

        rpt.DataSource = sector.Categories
        rpt.DataBind()
    End Sub

    Protected Sub rptNavCategorieMobile_ItemDataBound(ByVal sender As Object, ByVal e As RepeaterItemEventArgs)
        If e.Item Is Nothing OrElse (e.Item.ItemType <> ListItemType.Item AndAlso e.Item.ItemType <> ListItemType.AlternatingItem) Then
            Return
        End If

        Dim category As CatalogMenuCategory = TryCast(e.Item.DataItem, CatalogMenuCategory)
        Dim rpt As Repeater = TryCast(e.Item.FindControl("rptNavTipologieMobile"), Repeater)
        If category Is Nothing OrElse rpt Is Nothing Then
            Return
        End If

        rpt.DataSource = category.Children
        rpt.DataBind()
    End Sub

    Private Sub BindCompanyContacts()
        Dim phone As String = DefaultPhoneText
        Dim email As String = DefaultEmailText

        ' Telefono ed e-mail arrivano dall'identita dell'azienda gia in cache (nessuna connessione in piu al database);
        ' la lettura diretta resta come ripiego quando l'identita non e disponibile.
        Dim tenant As StorefrontSeoTenantIdentity = ResolveHeaderTenant()
        If tenant IsNot Nothing Then
            If Not String.IsNullOrWhiteSpace(tenant.SupportPhone) Then phone = tenant.SupportPhone.Trim()
            If Not String.IsNullOrWhiteSpace(tenant.SupportEmail) Then email = tenant.SupportEmail.Trim()
        Else
            Try
                Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                    conn.Open()
                    Using cmd As New MySqlCommand("SELECT telefono, email FROM aziende WHERE id=@companyId LIMIT 1", conn)
                        cmd.Parameters.AddWithValue("@companyId", ResolveHeaderCompanyId())
                        Using reader As MySqlDataReader = cmd.ExecuteReader()
                            If reader.Read() Then
                                Dim dbPhone As String = SafeString(reader, "telefono")
                                Dim dbEmail As String = SafeString(reader, "email")

                                If Not String.IsNullOrWhiteSpace(dbPhone) Then
                                    phone = dbPhone.Trim()
                                End If
                                If Not String.IsNullOrWhiteSpace(dbEmail) Then
                                    email = dbEmail.Trim()
                                End If
                            End If
                        End Using
                    End Using
                End Using
            Catch
            End Try
        End If

        SetPhoneLink(hlSupportPhoneTop, litSupportPhoneTop, phone)
        SetPhoneLink(hlSupportPhoneHeader, litSupportPhoneHeader, phone)
        SetMailLink(hlSupportEmailHeader, litSupportEmailHeader, email)
    End Sub

    Private Sub BindFreeShippingPromo()
        If phFreeShippingTop Is Nothing OrElse litFreeShippingTop Is Nothing Then
            Return
        End If

        phFreeShippingTop.Visible = False
        litFreeShippingTop.Text = String.Empty

        Dim minAmount As Decimal = 0D
        Dim hasPromo As Boolean = False

        Try
            If Session Is Nothing Then Return
            Dim rawListino As Object = Session("Listino")
            If rawListino Is Nothing Then rawListino = Session("listino")
            Dim listino As Integer = 0
            If Not Integer.TryParse(Convert.ToString(rawListino, CultureInfo.InvariantCulture), NumberStyles.Integer, CultureInfo.InvariantCulture, listino) OrElse listino <= 0 Then Return

            ' L'azienda e quella dell'host (mai la sola sessione): senza identita valida o con sessione discordante non si mostra nulla.
            Dim tenant As StorefrontSeoTenantIdentity = ResolveHeaderTenant()
            If tenant Is Nothing Then Return
            Dim companyId As Integer = tenant.CompanyId

            ' Cache breve per database + azienda + listino (la promozione dipende solo da questi). Ritardo massimo accettato: 120 s anche
            ' al cambio di giorno (testo informativo; il costo di spedizione reale lo calcola il carrello). Un errore tecnico non viene
            ' memorizzato come "nessuna promozione" (il loader fallito restituisce Nothing e si riprova alla richiesta successiva).
            Dim snapshot As FreeShippingPromoSnapshot = StorefrontTenantScopedCache.GetOrLoad(Of FreeShippingPromoSnapshot)(
                "HeaderFreeShipping",
                StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(),
                companyId,
                listino.ToString(CultureInfo.InvariantCulture),
                FreeShippingPromoCacheSeconds,
                Function() LoadFreeShippingPromoSnapshot(companyId, listino))
            If snapshot IsNot Nothing AndAlso snapshot.HasPromo Then
                minAmount = snapshot.MinAmount
                hasPromo = True
            End If
        Catch
            hasPromo = False
        End Try

        phFreeShippingTop.Visible = hasPromo
        If hasPromo Then
            litFreeShippingTop.Text = "Spedizione gratuita da <span class=""fw-semibold text-main"">" &
                                     HttpUtility.HtmlEncode(UiPriceFormatter.FormatStorefrontValue(minAmount)) &
                                     "</span> su ordini idonei"
        End If
    End Sub

    ' Lettura autorevole della promozione "spedizione gratuita" per azienda e listino. Lancia in caso di errore tecnico (non si memorizza).
    Private Shared Function LoadFreeShippingPromoSnapshot(ByVal companyId As Integer, ByVal listino As Integer) As FreeShippingPromoSnapshot
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()
            Using cmd As New MySqlCommand("SELECT MIN(v.CostoMinimo) FROM vettori v WHERE v.Id <> 0 AND v.AziendeID=@companyId AND v.Abilitato=1 AND v.Web=1 AND v.Promo=1 AND v.Promo_Data_Inizio <= CURDATE() AND v.Promo_Data_Fine >= CURDATE() AND LOCATE(CONCAT(';', @listino, ';'), CONCAT(';', COALESCE(v.Listini_Abilitati,''), ';')) > 0 AND v.CostoMinimo > 0 AND EXISTS (SELECT 1 FROM vettoricosti c WHERE c.VettoriId=v.Id AND c.CostoFisso=0 AND c.Costo_Percentuale=0 AND c.PesoMax > 0)", conn)
                cmd.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
                cmd.Parameters.Add("@listino", MySqlDbType.Int32).Value = listino
                Dim raw As Object = cmd.ExecuteScalar()
                If raw IsNot Nothing AndAlso raw IsNot DBNull.Value Then
                    Dim minAmount As Decimal = Convert.ToDecimal(raw, CultureInfo.InvariantCulture)
                    Return New FreeShippingPromoSnapshot(minAmount > 0D, minAmount)
                End If
            End Using
        End Using
        Return New FreeShippingPromoSnapshot(False, 0D)
    End Function

#Region "HeaderContactPure"
    ' Telefono ed e-mail di assistenza della testata. Dato vuoto = controllo nascosto; dato valido = link con l'href del validatore condiviso
    ' (KeepStoreContactLinks); dato non vuoto ma non valido (orari, due numeri, parametri) = solo il testo codificato, SENZA href. L'href si assegna
    ' sempre, anche vuoto: un valore precedente dello stesso controllo non sopravvive. Provato compilando questo stesso testo (Tools/Test-ContactLinks.ps1).
    Friend Shared Sub SetPhoneLink(ByVal link As HyperLink, ByVal literal As Literal, ByVal phone As String)
        If link Is Nothing OrElse literal Is Nothing Then
            Return
        End If

        Dim cleanPhone As String = If(phone, String.Empty).Trim()
        If String.IsNullOrWhiteSpace(cleanPhone) Then
            link.Visible = False
            literal.Text = String.Empty
            Return
        End If

        link.Visible = True
        link.NavigateUrl = KeepStoreContactLinks.BuildTelHref(cleanPhone)
        literal.Text = HttpUtility.HtmlEncode(cleanPhone)
    End Sub

    Friend Shared Sub SetMailLink(ByVal link As HyperLink, ByVal literal As Literal, ByVal email As String)
        If link Is Nothing OrElse literal Is Nothing Then
            Return
        End If

        Dim cleanEmail As String = If(email, String.Empty).Trim()
        If String.IsNullOrWhiteSpace(cleanEmail) Then
            link.Visible = False
            literal.Text = String.Empty
            Return
        End If

        link.Visible = True
        link.NavigateUrl = KeepStoreContactLinks.BuildMailtoHref(cleanEmail)
        literal.Text = HttpUtility.HtmlEncode(cleanEmail)
    End Sub
#End Region
    Private Sub BindAccountLinks()
        Dim isLogged As Boolean = False
        Dim loginIdVal As Integer = 0

        If Session("LoginId") IsNot Nothing AndAlso Integer.TryParse(Convert.ToString(Session("LoginId")), loginIdVal) AndAlso loginIdVal > 0 Then
            isLogged = True
        ElseIf Session("LoginID") IsNot Nothing AndAlso Integer.TryParse(Convert.ToString(Session("LoginID")), loginIdVal) AndAlso loginIdVal > 0 Then
            isLogged = True
        End If

        Dim accountUrl As String
        If isLogged Then
            accountUrl = ResolveUrl("~/myaccount.aspx")
        Else
            Dim currentTarget As String = PostLoginReturnUrlPolicy.NormalizeNavigableContext(HttpContext.Current, Request.Url)
            If currentTarget <> String.Empty Then
                PostLoginReturnUrlPolicy.RememberContext(HttpContext.Current, currentTarget)
            End If
            accountUrl = PostLoginReturnUrlPolicy.BuildLoginUrl(HttpContext.Current, currentTarget)
        End If
        If mvLogin IsNot Nothing Then
            mvLogin.ActiveViewIndex = If(isLogged, 1, 0)
        End If
        If lblUtente IsNot Nothing Then
            Dim displayName As String = Convert.ToString(Session("LoginNomeCognome")).Trim()
            If String.IsNullOrWhiteSpace(displayName) Then
                displayName = Convert.ToString(Session("LoginEmail")).Trim()
            End If
            If String.IsNullOrWhiteSpace(displayName) Then
                displayName = "cliente"
            End If
            lblUtente.Text = If(isLogged, displayName, String.Empty)
        End If

        If lnkAccount IsNot Nothing Then
            lnkAccount.HRef = accountUrl
            lnkAccount.Attributes("href") = accountUrl
        End If

        If lnkAccountMobile IsNot Nothing Then
            lnkAccountMobile.HRef = accountUrl
            lnkAccountMobile.Attributes("href") = accountUrl
        End If

        If lnkAccountMobileButton IsNot Nothing Then
            lnkAccountMobileButton.HRef = accountUrl
            lnkAccountMobileButton.Attributes("href") = accountUrl
        End If
    End Sub

    Private Sub BindLogo()
        Dim logoInfo As HeaderLogoInfo = LoadHeaderLogoInfo()
        Dim desktopLogo As String = BuildLogoAssetUrlFromFileName(logoInfo.DesktopLogoFile)
        If String.IsNullOrWhiteSpace(desktopLogo) Then
            desktopLogo = DefaultLogoVirtual
        End If

        desktopLogo = EnsureExistingLogoUrl(desktopLogo, DefaultLogoVirtual)

        Dim mobileLogo As String = BuildLogoAssetUrlFromFileName(logoInfo.MobileLogoFile)
        If String.IsNullOrWhiteSpace(mobileLogo) Then
            mobileLogo = desktopLogo
        End If
        mobileLogo = EnsureExistingLogoUrl(mobileLogo, desktopLogo)

        Dim desktopFallback As String = desktopLogo
        Dim desktopFallbackJs As String = HttpUtility.JavaScriptStringEncode(desktopFallback)
        Dim altText As String = If(String.IsNullOrWhiteSpace(logoInfo.CompanyName), "KeepStore", logoInfo.CompanyName.Trim())
        If imgLogo IsNot Nothing Then
            imgLogo.AlternateText = altText
            imgLogo.ImageUrl = desktopLogo
        End If
        If imgLogoMobile IsNot Nothing Then
            imgLogoMobile.AlternateText = altText
            imgLogoMobile.ImageUrl = mobileLogo
            imgLogoMobile.Attributes("onerror") = "this.onerror=null;this.src='" & desktopFallbackJs & "';"
        End If
        If imgLogoDrawer IsNot Nothing Then
            imgLogoDrawer.AlternateText = altText
            imgLogoDrawer.ImageUrl = mobileLogo
            imgLogoDrawer.Attributes("onerror") = "this.onerror=null;this.src='" & desktopFallbackJs & "';"
        End If
    End Sub

    Private Function LoadHeaderLogoInfo() As HeaderLogoInfo
        Dim info As New HeaderLogoInfo()

        ' Logo e nome arrivano dall'identita dell'azienda gia in cache (nessuna connessione in piu al database);
        ' la lettura diretta resta come ripiego quando l'identita non e disponibile.
        Dim tenant As StorefrontSeoTenantIdentity = ResolveHeaderTenant()
        If tenant IsNot Nothing Then
            info.DesktopLogoFile = tenant.LogoFileName
            info.MobileLogoFile = tenant.LogoFileName
            info.CompanyName = tenant.CompanyName
        Else
            Try
                Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                    conn.Open()
                    Using cmd As New MySqlCommand("SELECT LogoWeb, nome AS CompanyName FROM aziende WHERE id=@companyId LIMIT 1", conn)
                        cmd.Parameters.AddWithValue("@companyId", ResolveHeaderCompanyId())
                        Using reader As MySqlDataReader = cmd.ExecuteReader()
                            If reader.Read() Then
                                Dim logoWeb As String = SafeString(reader, "LogoWeb")
                                info.DesktopLogoFile = logoWeb
                                info.MobileLogoFile = logoWeb
                                info.CompanyName = SafeString(reader, "CompanyName")
                            End If
                        End Using
                    End Using
                End Using
            Catch
            End Try
        End If

        If String.IsNullOrWhiteSpace(info.CompanyName) AndAlso Session IsNot Nothing Then
            info.CompanyName = Convert.ToString(Session("AziendaNome"))
        End If

        Return info
    End Function

    ' Identita dell'azienda del SOLO host richiesto (selezione esatta host -> una riga, lista in cache per database). Se la sessione
    ' porta un'altra azienda (stato anomalo) non si usa nessuna delle due: il chiamante ricade sulla lettura diretta o non mostra nulla.
    Private Function ResolveHeaderTenant() As StorefrontSeoTenantIdentity
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return Nothing
        Dim sessionCompanyId As Integer = 0
        If Session IsNot Nothing Then Integer.TryParse(Convert.ToString(Session("AziendaID")), sessionCompanyId)
        If sessionCompanyId > 0 AndAlso sessionCompanyId <> tenant.CompanyId Then Return Nothing
        Return tenant
    End Function

    Private Function ResolveHeaderCompanyId() As Integer
        Dim companyId As Integer = 0

        If Session IsNot Nothing Then
            Integer.TryParse(Convert.ToString(Session("AziendaID")), companyId)
            If companyId > 0 Then
                Return companyId
            End If
        End If

        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
        If tenant IsNot Nothing Then Return tenant.CompanyId
        Return 0
    End Function

    Private Function BuildLogoAssetUrlFromFileName(ByVal rawFileName As String) As String
        Dim fileName As String = SafeLogoFileName(rawFileName)
        If String.IsNullOrWhiteSpace(fileName) Then
            Return String.Empty
        End If

        Return "/Public/assets/images/logo/" & fileName
    End Function

    Private Function SafeLogoFileName(ByVal rawFileName As String) As String
        Dim value As String = If(rawFileName, String.Empty).Trim()
        If String.IsNullOrWhiteSpace(value) Then
            Return String.Empty
        End If
        If value.StartsWith("http://", StringComparison.OrdinalIgnoreCase) OrElse
           value.StartsWith("https://", StringComparison.OrdinalIgnoreCase) OrElse
           value.StartsWith("//", StringComparison.OrdinalIgnoreCase) OrElse
           value.StartsWith("data:", StringComparison.OrdinalIgnoreCase) OrElse
           value.Contains("/") OrElse
           value.Contains("\") Then
            Return String.Empty
        End If

        Dim fileName As String = Path.GetFileName(value)
        If String.IsNullOrWhiteSpace(fileName) Then
            Return String.Empty
        End If
        If fileName.Contains("..") OrElse fileName.Contains("/") OrElse fileName.Contains("\") Then
            Return String.Empty
        End If

        Return fileName
    End Function

    Private Function EnsureExistingLogoUrl(ByVal candidate As String, ByVal fallback As String) As String
        Dim normalizedCandidate As String = NormalizeLogoUrl(candidate)
        If LogoUrlExists(normalizedCandidate) Then
            Return normalizedCandidate
        End If

        Dim normalizedFallback As String = NormalizeLogoUrl(fallback)
        If LogoUrlExists(normalizedFallback) Then
            Return normalizedFallback
        End If

        Return InlineLogoPlaceholder()
    End Function

    Private Function NormalizeLogoUrl(ByVal url As String) As String
        Dim u As String = If(url, String.Empty).Trim()
        If String.IsNullOrWhiteSpace(u) Then
            Return ResolveUrl(DefaultLogoVirtual)
        End If

        u = u.Replace("\", "/")
        u = u.Replace("images../", "images/")
        u = u.Replace("image../", "images/")
        u = u.Replace("images.../", "images/")
        u = u.Replace("image.../", "images/")
        u = u.Replace("/Public/assets/image/", "/Public/assets/images/")
        u = u.Replace("/public/assets/image/", "/public/assets/images/")

        If u.StartsWith("http://", StringComparison.OrdinalIgnoreCase) OrElse
           u.StartsWith("https://", StringComparison.OrdinalIgnoreCase) OrElse
           u.StartsWith("//", StringComparison.OrdinalIgnoreCase) Then
            Return u
        End If

        Dim lower As String = u.ToLowerInvariant()

        If lower.Contains("/public/assets/images/favicons/") Then
            Dim logoFile As String = Path.GetFileName(u)
            If Not String.IsNullOrWhiteSpace(logoFile) Then
                u = "/Public/assets/images/logo/" & logoFile
            End If
            lower = u.ToLowerInvariant()
        End If
        If lower.Contains("/public/assets/images/logo/") Then
            u = ReplaceInsensitive(u, "/Public/assets/images/logo/", "/Public/assets/images/logo/")
            lower = u.ToLowerInvariant()
        End If
        If lower.StartsWith("images/logo/", StringComparison.OrdinalIgnoreCase) OrElse
           lower.StartsWith("logo/", StringComparison.OrdinalIgnoreCase) OrElse
           lower.StartsWith("images/favicons/", StringComparison.OrdinalIgnoreCase) OrElse
           lower.StartsWith("favicons/", StringComparison.OrdinalIgnoreCase) Then
            Dim logoFile As String = Path.GetFileName(u)
            If Not String.IsNullOrWhiteSpace(logoFile) Then
                u = "/Public/assets/images/logo/" & logoFile
            End If
        End If
        If lower.Contains("/public/assets/images/") AndAlso Not lower.Contains("/public/assets/images/logo/") AndAlso Not lower.Contains("/public/assets/images/favicons/") Then
            Dim fileName As String = Path.GetFileName(u)
            If Not String.IsNullOrWhiteSpace(fileName) Then
                u = "/Public/assets/images/logo/" & fileName
            End If
        End If

        If Not u.Contains("/") AndAlso Not u.Contains("~") Then
            u = "/Public/assets/images/logo/" & u.TrimStart("/"c)
        End If

        If u.StartsWith("~", StringComparison.OrdinalIgnoreCase) Then
            Return ResolveUrl(u)
        End If

        If Not u.StartsWith("/", StringComparison.OrdinalIgnoreCase) Then
            u = "/" & u.TrimStart("/"c)
        End If

        Return u
    End Function

    Private Function LogoUrlExists(ByVal url As String) As Boolean
        If String.IsNullOrWhiteSpace(url) Then
            Return False
        End If

        If url.StartsWith("http://", StringComparison.OrdinalIgnoreCase) OrElse
           url.StartsWith("https://", StringComparison.OrdinalIgnoreCase) OrElse
           url.StartsWith("//", StringComparison.OrdinalIgnoreCase) Then
            Return True
        End If

        Try
            Dim candidate As String = url
            If candidate.StartsWith("~", StringComparison.OrdinalIgnoreCase) Then
                candidate = ResolveUrl(candidate)
            End If
            If Not candidate.StartsWith("/", StringComparison.OrdinalIgnoreCase) Then
                candidate = "/" & candidate.TrimStart("/"c)
            End If

            Dim physicalPath As String = HostingEnvironment.MapPath("~" & candidate)
            Return Not String.IsNullOrWhiteSpace(physicalPath) AndAlso File.Exists(physicalPath)
        Catch
            Return False
        End Try
    End Function

    Private Function InlineLogoPlaceholder() As String
        Return "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='240' height='80' viewBox='0 0 240 80'%3E%3Crect width='240' height='80' rx='10' fill='%23ffffff'/%3E%3Ctext x='20' y='48' font-family='Arial,sans-serif' font-size='30' font-weight='700' fill='%23111827'%3EKeepStore%3C/text%3E%3C/svg%3E"
    End Function

    Private Sub RegisterHeadIconsScript()
        If Page Is Nothing Then Return

        Dim script As String = BuildHeadIconsScript()
        If String.IsNullOrWhiteSpace(script) Then Return

        Dim sm As ScriptManager = ScriptManager.GetCurrent(Page)
        If sm IsNot Nothing Then
            ScriptManager.RegisterStartupScript(Page, Page.GetType(), "ksHeadIcons", script, True)
        Else
            Page.ClientScript.RegisterStartupScript(Page.GetType(), "ksHeadIcons", script, True)
        End If
    End Sub

    Private Function BuildHeadIconsScript() As String
        Dim links As New List(Of String)()

        If FileExistsVirtual(DefaultFaviconVirtual) Then
            links.Add(BuildHeadLinkScript("icon", ResolveUrl(DefaultFaviconVirtual), "", "image/x-icon"))
            links.Add(BuildHeadLinkScript("shortcut icon", ResolveUrl(DefaultFaviconVirtual), "", "image/x-icon"))
        End If

        If FileExistsVirtual(DefaultAppleTouchIconVirtual) Then
            links.Add(BuildHeadLinkScript("apple-touch-icon", ResolveUrl(DefaultAppleTouchIconVirtual), "", "image/png"))
        End If
        If FileExistsVirtual(DefaultFavicon32Virtual) Then
            links.Add(BuildHeadLinkScript("icon", ResolveUrl(DefaultFavicon32Virtual), "32x32", "image/png"))
        End If
        If FileExistsVirtual(DefaultFavicon16Virtual) Then
            links.Add(BuildHeadLinkScript("icon", ResolveUrl(DefaultFavicon16Virtual), "16x16", "image/png"))
        End If

        Dim sb As New StringBuilder()
        Dim hasCommands As Boolean = False
        sb.AppendLine("(function(){")
        sb.AppendLine("function ksUpsertHeadLink(rel, href, sizes, type){")
        sb.AppendLine("if(!href){return;}")
        sb.AppendLine("var head=document.head||document.getElementsByTagName('head')[0];")
        sb.AppendLine("if(!head){return;}")
        sb.AppendLine("var links=head.getElementsByTagName('link');")
        sb.AppendLine("var match=null;")
        sb.AppendLine("var desiredSizes=sizes||'';")
        sb.AppendLine("for(var i=0;i<links.length;i++){")
        sb.AppendLine("var current=links[i];")
        sb.AppendLine("var currentRel=(current.getAttribute('rel')||'').toLowerCase();")
        sb.AppendLine("var currentSizes=current.getAttribute('sizes')||'';")
        sb.AppendLine("if(currentRel===String(rel||'').toLowerCase() && currentSizes===desiredSizes){match=current;break;}")
        sb.AppendLine("}")
        sb.AppendLine("if(!match){match=document.createElement('link');head.appendChild(match);}")
        sb.AppendLine("match.setAttribute('rel', rel);")
        sb.AppendLine("match.setAttribute('href', href);")
        sb.AppendLine("if(desiredSizes){match.setAttribute('sizes', desiredSizes);}else{match.removeAttribute('sizes');}")
        sb.AppendLine("if(type){match.setAttribute('type', type);}else{match.removeAttribute('type');}")
        sb.AppendLine("}")
        For Each cmd As String In links
            If Not String.IsNullOrWhiteSpace(cmd) Then
                sb.AppendLine(cmd)
                hasCommands = True
            End If
        Next
        If Not hasCommands Then Return String.Empty
        sb.AppendLine("})();")
        Return sb.ToString()
    End Function

    Private Function BuildHeadLinkScript(ByVal rel As String, ByVal href As String, ByVal sizes As String, ByVal mimeType As String) As String
        If String.IsNullOrWhiteSpace(href) Then Return String.Empty
        Return "ksUpsertHeadLink('" & Js(rel) & "','" & Js(href) & "','" & Js(sizes) & "','" & Js(mimeType) & "');"
    End Function

    Private Function Js(ByVal value As String) As String
        Return HttpUtility.JavaScriptStringEncode(If(value, String.Empty))
    End Function

    Private Function FileExistsVirtual(ByVal virtualPath As String) As Boolean
        Try
            Dim physical As String = Server.MapPath(virtualPath)
            Return File.Exists(physical)
        Catch
            Return False
        End Try
    End Function

    Private Function ReplaceInsensitive(ByVal input As String, ByVal search As String, ByVal replacement As String) As String
        Dim idx As Integer = input.IndexOf(search, StringComparison.OrdinalIgnoreCase)
        If idx < 0 Then Return input
        Return input.Substring(0, idx) & replacement & input.Substring(idx + search.Length)
    End Function

    Private Function BuildDesktopCatalogMegaMenuHtml(ByVal sectors As List(Of CatalogMenuSector)) As String
        If sectors Is Nothing OrElse sectors.Count = 0 Then
            Return "<li class='menu-item ks-header-catalog-empty'>Nessun settore disponibile.</li>"
        End If

        Dim sb As New StringBuilder()
        Dim scope As CatalogTaxonomyContext = If(_headerCurrentScope, New CatalogTaxonomyContext())

        For Each sector As CatalogMenuSector In sectors
            If sector Is Nothing Then
                Continue For
            End If

            Dim sectorOnPath As Boolean = scope.HasSector AndAlso sector.Id = scope.SectorId
            sb.Append("<li class='menu-item ks-header-catalog-sector")
            If sectorOnPath Then sb.Append(" ks-header-catalog-current-sector")
            sb.Append("' data-sector-id='")
            sb.Append(sector.Id.ToString())
            sb.Append("'>")
            sb.Append("<a href='")
            sb.Append(HttpUtility.HtmlAttributeEncode(sector.DefaultUrl))
            sb.Append("' class='item-link body-text-3 ks-header-catalog-sector-link'")
            AppendDesktopCatalogPathAttributes(sb, sectorOnPath, sectorOnPath AndAlso Not scope.HasCategory)
            sb.Append(">")
            sb.Append("<span class='ks-header-catalog-media")
            If String.IsNullOrWhiteSpace(sector.ImgUrl) Then
                sb.Append(" is-empty")
            End If
            sb.Append("'>")
            If Not String.IsNullOrWhiteSpace(sector.ImgUrl) Then
                sb.Append("<img src='")
                sb.Append(HttpUtility.HtmlAttributeEncode(sector.ImgUrl))
                sb.Append("' alt='")
                sb.Append(HttpUtility.HtmlAttributeEncode(If(sector.Descrizione, String.Empty)))
                sb.Append("' onerror=""this.style.display='none';this.parentNode.classList.add('is-empty');"" />")
            Else
                sb.Append("<span class='ks-header-catalog-fallback'>")
                sb.Append(HttpUtility.HtmlEncode(SectorFallbackText(sector.Descrizione)))
                sb.Append("</span>")
            End If
            sb.Append("</span>")
            sb.Append("<span class='ks-header-catalog-sector-title'>")
            sb.Append(HttpUtility.HtmlEncode(If(sector.Descrizione, String.Empty)))
            sb.Append("</span>")
            sb.Append("<i class='icon icon-arrow-right'></i>")
            sb.Append("</a>")

            sb.Append("<div class='ks-header-sector-panel' aria-label='")
            sb.Append(HttpUtility.HtmlAttributeEncode(If(sector.Descrizione, String.Empty)))
            sb.Append("'>")
            sb.Append("<div class='ks-header-sector-panel-head'>")
            sb.Append("<span class='ks-header-sector-kicker'>Reparto</span>")
            sb.Append("<a href='")
            sb.Append(HttpUtility.HtmlAttributeEncode(sector.DefaultUrl))
            sb.Append("' class='ks-header-sector-title'>")
            sb.Append(HttpUtility.HtmlEncode(If(sector.Descrizione, String.Empty)))
            sb.Append("</a>")
            sb.Append("</div>")
            sb.Append("<div class='ks-header-catalog-menu-list'>")
            If sector.Categories IsNot Nothing AndAlso sector.Categories.Count > 0 Then
                For Each category As CatalogMenuCategory In sector.Categories
                    If category Is Nothing Then
                        Continue For
                    End If

                    sb.Append("<div class='ks-header-catalog-category-block'>")
                    sb.Append("<a href='")
                    sb.Append(HttpUtility.HtmlAttributeEncode(category.DefaultUrl))
                    Dim categoryOnPath As Boolean = sectorOnPath AndAlso scope.HasCategory AndAlso category.Id = scope.CategoryId AndAlso category.SettoriId = sector.Id
                    sb.Append("' class='menu-heading body-small link ks-header-catalog-category-link'")
                    AppendDesktopCatalogPathAttributes(sb, categoryOnPath, categoryOnPath AndAlso Not scope.HasTipology)
                    sb.Append("><span>")
                    sb.Append(HttpUtility.HtmlEncode(If(category.Descrizione, String.Empty)))
                    sb.Append("</span></a>")

                    If category.Children IsNot Nothing AndAlso category.Children.Count > 0 Then
                        sb.Append("<ul class='ks-header-catalog-tipology-list'>")
                        For Each tipologia As CatalogMenuNode In category.Children
                            If tipologia Is Nothing Then
                                Continue For
                            End If

                            sb.Append("<li class='ks-header-catalog-tipology'>")
                            sb.Append("<a href='")
                            sb.Append(HttpUtility.HtmlAttributeEncode(tipologia.DefaultUrl))
                            sb.Append("' class='body-md-2 link ks-header-catalog-tipology-link'")
                            Dim tipologyOnPath As Boolean = categoryOnPath AndAlso scope.HasTipology AndAlso tipologia.Id = scope.TipologyId
                            AppendDesktopCatalogPathAttributes(sb, tipologyOnPath, tipologyOnPath)
                            sb.Append(">")
                            sb.Append(HttpUtility.HtmlEncode(If(tipologia.Descrizione, String.Empty)))
                            sb.Append("</a>")
                            sb.Append("</li>")
                        Next
                        sb.Append("</ul>")
                    Else
                        sb.Append("<a href='")
                        sb.Append(HttpUtility.HtmlAttributeEncode(category.DefaultUrl))
                        sb.Append("' class='body-md-2 link ks-header-catalog-empty-link'><span>Vedi la categoria</span></a>")
                    End If

                    sb.Append("</div>")
                Next
            Else
                sb.Append("<a href='")
                sb.Append(HttpUtility.HtmlAttributeEncode(sector.DefaultUrl))
                sb.Append("' class='body-md-2 link ks-header-catalog-empty-link'><span>Vedi il settore</span></a>")
            End If
            sb.Append("</div>")
            sb.Append("</div>")
            sb.Append("</li>")
        Next

        Return sb.ToString()
    End Function

    Private Shared Sub AppendDesktopCatalogPathAttributes(ByVal sb As StringBuilder, ByVal onPath As Boolean, ByVal current As Boolean)
        If Not onPath Then Return
        sb.Append(" data-ks-current-path='")
        sb.Append(If(current, "current", "ancestor"))
        sb.Append("'")
        If current Then sb.Append(" aria-current='location'")
    End Sub

    Private Function SectorFallbackText(ByVal value As String) As String
        If String.IsNullOrWhiteSpace(value) Then
            Return "KS"
        End If

        Dim parts As String() = value.Trim().Split(New Char() {" "c, "-"c, "_"c}, StringSplitOptions.RemoveEmptyEntries)
        Dim result As New StringBuilder()

        For Each part As String In parts
            If String.IsNullOrWhiteSpace(part) Then
                Continue For
            End If

            result.Append(Char.ToUpperInvariant(part.Trim()(0)))
            If result.Length >= 2 Then
                Exit For
            End If
        Next

        If result.Length = 0 Then
            Return "KS"
        End If

        Return result.ToString()
    End Function

    Private Function SafeString(ByVal reader As IDataRecord, ByVal fieldName As String) As String
        Try
            Dim ordinal As Integer = reader.GetOrdinal(fieldName)
            If reader.IsDBNull(ordinal) Then Return String.Empty
            Return Convert.ToString(reader.GetValue(ordinal))
        Catch
            Return String.Empty
        End Try
    End Function
End Class
