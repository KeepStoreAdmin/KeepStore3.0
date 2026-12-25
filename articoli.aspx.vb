Imports MySql.Data.MySqlClient
Imports System.Data
Imports System.Text
Imports System.Web
Imports System.Text.RegularExpressions
Imports System.Collections
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Web.UI
Imports System.Web.UI.HtmlControls
Imports System.Web.UI.WebControls

Partial Class Articoli
    Inherits AntiCsrfPage

    Protected ReadOnly Property CatalogAsyncCartToken As String
        Get
            Return CatalogAsyncCartSupport.GetOrCreateCsrfToken(HttpContext.Current)
        End Get
    End Property

    Private _priceDisplayContext As StorefrontPriceDisplayContext
    Private _catalogTaxonomyContext As CatalogTaxonomyContext
    Private catalogPriceDisplayContextFailed As Boolean = False
    Dim DispoTipo As Integer
    Dim DispoMinima As Integer
    Dim filters As New Dictionary(Of String, String)
    Dim oldUrl As String
    Private productCardPreviewRendered As Boolean = False
    Private productCardReplaceRenderedCount As Integer = 0
    Private ReadOnly catalogPromotionCache As New Dictionary(Of String, ProductPromotionDisplayModel)(StringComparer.Ordinal)
    Private catalogPromotionActive As Boolean = False
    Private catalogPromotionCampaignId As Integer = 0
    Private catalogPromotionRequestInvalid As Boolean = False
    Private catalogPromotionTechnicalError As Boolean = False
    Private catalogQuantityOnePriceRequired As Boolean = False
    Private catalogPagedListingSql As String = Nothing
    Private catalogListingPagingDisabled As Boolean = False
    Private catalogListingPagedBound As Boolean = False
    Private catalogListingPagedFailed As Boolean = False
    Private catalogPagedListingSource As String = Nothing
    Private catalogQuantityOnePriceFailed As Boolean = False
    Private catalogEligibilityContext As ProductPromotionEligibilityContext
    Private catalogEligibilityPreloaded As Boolean = False
    Private catalogEligibilityStatus As ProductPromotionEligibilityLoadStatus
    Private Const UseNewCatalogProductCard As Boolean = True
    Private Const ProductCardReplaceMaxCount As Integer = 3
    Private Const CatalogNavInitialSectors As Integer = 12
    Private Const CatalogNavInitialCategories As Integer = 10
    Private Const CatalogNavColumnCategories As Integer = 6
    Private Const CatalogDepartmentTilesVisible As Integer = 12
    Private Const DefaultCatalogPageSize As Integer = 12
    Private catalogSideFiltersDeferred As Boolean = False
    Private catalogSideFiltersBound As Boolean = False
    ' CATALOG-SEARCH-FACET-COUNT-1A: con la ricerca le query dei filtri filtrano per gli id trovati, letti una volta per richiesta.
    Private Const CatalogSearchIdsMarker As String = "/*ks-catalog-search-ids*/"
    Private catalogSearchIdsSql As String = String.Empty
    Private catalogSearchIdsCache As String = Nothing
    ' SITE-PERF-2C5: quando la ricerca e l'unico filtro, la query dei risultati si restringe agli id gia letti per i filtri laterali
    ' (stessa condizione, stesso listino): il WHERE della ricerca resta e gira solo su quelle righe. Commento SQL: se nessuno lo
    ' sostituisce la query e quella di prima.
    Private Const CatalogSearchIdFilterMarker As String = "/*ks-catalog-search-id-filter*/"
    Private Const MaximumCatalogSearchIdFilter As Integer = 5000
    Private catalogSearchIdsCount As Integer = 0
    ' SITE-SEARCH-LEARNING-1A: risultato pronto della ricerca letto per questa richiesta (Nothing = percorso di sempre), calcolo da accodare,
    ' frase e ammissione della richiesta per registro e calcolo (KeepStoreSearchReady).
    Private catalogReady As KeepStoreSearchReady.ReadyResult = Nothing
    Private catalogReadyCompute As KeepStoreSearchReady.ComputeRequest = Nothing
    Private catalogSearchPhrase As String = String.Empty
    Private catalogSearchEligible As Boolean = False
    ' SITE-PERF-2C3: aggiunta al carrello riuscita, la risposta e solo il redirect (vedi EndCatalogPageAfterCartRedirect).
    Private catalogCartRedirected As Boolean = False
    Private multiSelectFeedbackShown As Boolean = False
    ' CATALOG-MULTISELECT-KEEP-1A: selezione inviata con «Aggiungi selezionati» (chiave articolo|TCId), riapplicata alle schede
    ' quando la pagina si ridisegna dopo un rifiuto; Nothing quando non va ripristinata (esito ignoto, gia aggiornato).
    Private catalogMultiSelectPosted As Dictionary(Of String, CatalogMultiSelectPostedRow) = Nothing

    Private NotInheritable Class CatalogMultiSelectPostedRow
        Public Selected As Boolean
        Public QuantityText As String
    End Class
    Private catalogTagliaCandidateSql As String = String.Empty
    Private catalogColoreCandidateSql As String = String.Empty
    Private catalogPagerSettingsApplying As Boolean = False

    Private Class ActiveFilterItem
        Public Property Key As String
        Public Property Label As String
        Public Property RemoveUrl As String
    End Class

    Protected ClearCatalogFiltersUrl As String = "articoli.aspx"

    ' SITE-HIDDEN-PRICES-1A: chi guarda non e entrato e l'azienda mostra i prezzi solo dopo l'accesso. Una sola lettura per richiesta.
    Private _catalogPricesReserved As Nullable(Of Boolean)
    Protected ReadOnly Property CatalogPricesReserved As Boolean
        Get
            If Not _catalogPricesReserved.HasValue Then _catalogPricesReserved = KeepStorePriceVisibility.HiddenForVisitor(HttpContext.Current)
            Return _catalogPricesReserved.Value
        End Get
    End Property

    ' Filtro e ordinamenti che direbbero qualcosa sui prezzi: tolti al visitatore e ignorati se scritti nell'indirizzo.
    Private Sub HidePriceControls()
        If Not CatalogPricesReserved Then Return
        pnlCatalogPriceFilter.Visible = False
        For Each value As String In New String() {"P_basso", "P_alto", "P_offerta"}
            Drop_Ordinamento.Items.Remove(Drop_Ordinamento.Items.FindByValue(value))
        Next
    End Sub

    Protected Function CatalogLoginUrl(ByVal dataItem As Object) As String
        Return HA(KeepStorePriceVisibility.LoginUrlForArticle(HttpContext.Current, UiData.Int(dataItem, "id"),
                                                              If(CatalogNeedsChoice(dataItem), -1, CatalogTcId(dataItem, False))))
    End Function

    ' Al posto del pulsante «Acquista» c'e un collegamento: all'accesso se i prezzi sono riservati, alla scheda se si sceglie taglia e colore.
    Protected Function CatalogBuyLinks(ByVal dataItem As Object) As Boolean
        Return CatalogPricesReserved OrElse CatalogChooses(dataItem)
    End Function

    Protected Function CatalogBuyLinkUrl(ByVal dataItem As Object) As String
        Return If(CatalogPricesReserved, CatalogLoginUrl(dataItem), CatalogProductUrl(dataItem))
    End Function

    Protected ReadOnly Property CatalogBuyLinkText As String
        Get
            Return If(CatalogPricesReserved, KeepStorePriceVisibility.LoginActionText, "Scegli taglia e colore")
        End Get
    End Property

    Protected ReadOnly Property CatalogShoppingGuideUrl As String
        Get
            Dim taxonomy As CatalogTaxonomyContext = GetCatalogTaxonomyContext()
            Dim sectorId As Integer = If(taxonomy IsNot Nothing AndAlso taxonomy.IsCoherent, taxonomy.SectorId, 0)
            Return BuildCatalogGuideHandoffUrl(ResolveUrl("~/Default.aspx"), Request.QueryString, sectorId, Request.RawUrl)
        End Get
    End Property

    Private Shared Function BuildCatalogGuideHandoffUrl(ByVal homeUrl As String,
                                                       ByVal values As System.Collections.Specialized.NameValueCollection,
                                                       ByVal resolvedSectorId As Integer,
                                                       ByVal rawQuery As String) As String
        Dim fallback As String = homeUrl & "#KsLocalAiSearch130"
        If values Is Nothing OrElse values.GetValues(CType(Nothing, String)) IsNot Nothing OrElse Regex.IsMatch(If(rawQuery, ""), "%(?![0-9a-fA-F]{2})") Then Return fallback
        Dim queries As String() = values.GetValues("q")
        If queries Is Nothing OrElse queries.Length <> 1 Then Return fallback
        Dim query As String = If(queries(0), "")
        If query.Length > 1024 OrElse Regex.IsMatch(query, "[\u0000-\u001f\u007f\ufffd]") Then Return fallback
        Try
            query = Regex.Replace(query.Normalize(NormalizationForm.FormC), "\s+", " ").Trim()
        Catch ex As ArgumentException
            Return fallback
        End Try
        If query.Length < 2 OrElse query.Length > 80 Then Return fallback
        Dim sector As Integer = 0
        Dim sectors As String() = values.GetValues("st")
        If sectors IsNot Nothing Then
            If sectors.Length <> 1 OrElse Not Regex.IsMatch(sectors(0), "^[1-9][0-9]{0,9}$") OrElse
                Not Integer.TryParse(sectors(0), NumberStyles.None, CultureInfo.InvariantCulture, sector) OrElse
                sector <> resolvedSectorId Then Return fallback
        End If
        Dim target As String = homeUrl & "?guide=catalog-v1&guide_q=" & HttpUtility.UrlEncode(query)
        If sector > 0 Then target &= "&guide_st=" & sector.ToString(CultureInfo.InvariantCulture)
        Return target & "#KsLocalAiSearch130"
    End Function

    Private Class ProductCardModel
        Public Property ProductId As Integer
        Public Property TCId As Integer
        Public Property ProductName As String
        Public Property ProductCode As String
        Public Property ProductUrl As String
        Public Property ImageUrl As String
        Public Property HoverImageUrl As String
        Public Property BrandName As String
        Public Property CategoryName As String
        Public Property PriceText As String
        Public Property OldPriceText As String
        Public Property PriceStateClass As String
        Public Property BadgeText As String
        Public Property PromoSummaryHtml As String
        Public Property IsOnSale As Boolean
        Public Property IsAvailable As Boolean
        Public Property AvailabilityText As String
        Public Property AvailabilityHtml As String
        Public Property IsDemoMode As Boolean
        Public Property CartUrl As String
        Public Property WishlistUrl As String
        Public Property QuickViewTarget As String
        Public Property CompareTarget As String
        Public Property DescriptionText As String
        Public Property AvailabilityCss As String
        Public Property IsRefurbished As Boolean
        Public Property RefurbishedText As String
        Public Property ShowQuickActions As Boolean
        Public Property ShowWishlist As Boolean
        Public Property ShowCompare As Boolean
        Public Property ShowQuickView As Boolean
        Public Property ShowAddToCart As Boolean
        Public Property ShowMultiSelect As Boolean
        Public Property QuantityText As String
        Public Property ActionDataAttributes As String
        Public Property Availability As AvailabilityDisplayModel
        Public Property IsArticleLevelRow As Boolean
        Public Property ChooseVariant As Boolean
        Public Property LoginUrl As String
        Public Property Purchasable As Boolean = True
    End Class

    ' CATALOG-DEAL-PROGRESS-1B: schede in offerta raccolte durante il legame della lista; i venduti si leggono una volta sola.
    Private Class CatalogSalesCandidate
        Public Property Card As Public_ui_controls_ProductCard
        Public Property ArticleId As Integer
        Public Property Availability As AvailabilityDisplayModel
        Public Property ProductName As String
    End Class

    Private ReadOnly catalogSalesCandidates As New List(Of CatalogSalesCandidate)()

    Protected Function CatalogEmptySearchHasQuery() As Boolean
        Return CatalogEmptySearchQueryRaw() <> ""
    End Function

    Protected Function CatalogEmptySearchQueryText() As String
        Return Server.HtmlEncode(CatalogEmptySearchQueryRaw())
    End Function

    Protected Function CatalogEmptySearchLinksHtml() As String
        Dim links As New List(Of KeyValuePair(Of String, String))()
        Dim seen As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)

        For Each token As String In CatalogEmptySearchTokens()
            AddCatalogEmptySearchLink(links, seen, "Cerca " & token, "articoli.aspx?q=" & HttpUtility.UrlEncode(token))
            If links.Count >= 2 Then Exit For
        Next

        Dim html As New StringBuilder()
        Dim renderedLinks As Integer = 0
        For Each link As KeyValuePair(Of String, String) In links
            If renderedLinks >= 4 Then Exit For
            html.Append("<a class=""badge rounded-pill text-bg-light text-decoration-none"" href=""")
            html.Append(Server.HtmlEncode(link.Value))
            html.Append(""">")
            html.Append(Server.HtmlEncode(link.Key))
            html.Append("</a>")
            renderedLinks += 1
        Next
        Return html.ToString()
    End Function

    Private Function CatalogEmptySearchQueryRaw() As String
        Dim raw As String = Convert.ToString(Request.QueryString("q"))
        If String.IsNullOrWhiteSpace(raw) Then Return String.Empty
        raw = Regex.Replace(raw, "\s+", " ").Trim()
        If raw.Length > 80 Then raw = raw.Substring(0, 80).Trim()
        Return raw
    End Function

    Private Function CatalogEmptySearchTokens() As List(Of String)
        Dim output As New List(Of String)()
        Dim seen As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        Dim query As String = CatalogEmptySearchQueryRaw()
        If query = "" Then Return output

        For Each match As Match In Regex.Matches(query, "[A-Za-z0-9]{3,}")
            Dim token As String = match.Value.Trim()
            If token.Length > 24 Then token = token.Substring(0, 24)
            If Not seen.Contains(token) Then
                seen.Add(token)
                output.Add(token)
            End If
            If output.Count >= 2 Then Exit For
        Next

        Return output
    End Function

    Private Sub AddCatalogEmptySearchLink(ByVal links As List(Of KeyValuePair(Of String, String)), ByVal seen As HashSet(Of String), ByVal label As String, ByVal url As String)
        If links Is Nothing OrElse seen Is Nothing Then Exit Sub
        label = If(label, String.Empty).Trim()
        url = If(url, String.Empty).Trim()
        If label = "" OrElse url = "" Then Exit Sub
        If seen.Contains(label) Then Exit Sub
        seen.Add(label)
        links.Add(New KeyValuePair(Of String, String)(label, url))
    End Sub

    Function sostituisci_caratteri_speciali(ByRef stringa As String) As String
        stringa = Server.HtmlEncode(stringa)

        'Espressione Regolare per sostituire i caratteri speciali
        Dim pattern As String = "\s+"
        Dim stringaReplace As String = " "
        Dim rgx As New Regex(pattern)
        stringa = rgx.Replace(stringa, stringaReplace)

        stringa = stringa.Replace("&", "")
        stringa = stringa.Replace("!", "")
        stringa = stringa.Trim

        Return stringa
    End Function

    Private Function AreArraysEqual(Of T)(ByVal a As T(), ByVal b() As T) As Boolean
        If a Is Nothing AndAlso b Is Nothing Then Return True
        If a Is Nothing Or b Is Nothing Then Return False
        If a.Length <> b.Length Then Return False

        For i As Integer = 0 To b.GetUpperBound(0)
            If Not Array.IndexOf(a, b(i)) >= 0 Then Return False
        Next

        Return True
    End Function

    ' SITE-SEARCH-LEARNING-1A: dopo il binding (il numero di articoli trovati e noto) registro della ricerca, una volta per sessione e frase,
    ' e calcolo del risultato pronto se mancava. Solo richieste ammesse (GET, sessione esistente, nessun programma automatico); tutto in coda.
    Protected Sub CatalogSearchReady_SaveStateComplete(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.SaveStateComplete
        If Not catalogSearchEligible OrElse catalogSearchPhrase.Length = 0 Then Return
        Try
            Const catalogSearchLogged As String = "KeepStore:SearchLoggedPhrases"
            Dim logged As HashSet(Of String) = TryCast(Session(catalogSearchLogged), HashSet(Of String))
            If logged Is Nothing Then logged = New HashSet(Of String)(StringComparer.Ordinal)
            Dim phraseKey As String = KeepStoreSearchReady.LogPhrase(catalogSearchPhrase)
            Dim firstInSession As Boolean = logged.Add(phraseKey)
            If Not firstInSession AndAlso catalogReadyCompute Is Nothing Then Return
            Session(catalogSearchLogged) = logged
            Dim resultCount As Integer = If(catalogSearchIdsCache IsNot Nothing AndAlso catalogSearchIdsCache.Length > 0, catalogSearchIdsCount, -1)
            KeepStoreSearchReady.QueueAfterSearch(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString,
                If(firstInSession, CurrentAziendaId(), 0), catalogSearchPhrase, resultCount, catalogReadyCompute)
        Catch ex As Exception
            KeepStoreLog.Error("catalog-search-ready", "Registro o calcolo della ricerca non accodato. Error type: " & ex.GetType().Name & ".", Nothing, HttpContext.Current)
        End Try
    End Sub

    Protected Sub Page_PreRenderComplete(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreRenderComplete
        If catalogCartRedirected Then Return
        If Not EnsureCatalogPriceDisplayContext() Then Return
        Dim newUrl As String = oldUrl
        Dim mrAreEquals As Boolean = True
        Dim tpAreEquals As Boolean = True
        Dim grAreEquals As Boolean = True
        Dim sgAreEquals As Boolean = True

        If filters.ContainsKey("mr") Then
            mrAreEquals = AreArraysEqual(QSSplit("mr"), filters.Item("mr").Split("|"c))
            newUrl = changeUrlGetParam(newUrl, "mr", filters.Item("mr"))
        End If
        If filters.ContainsKey("tp") Then
            tpAreEquals = AreArraysEqual(QSSplit("tp"), filters.Item("tp").Split("|"c))
            newUrl = changeUrlGetParam(newUrl, "tp", filters.Item("tp"))
        End If
        If filters.ContainsKey("gr") Then
            grAreEquals = AreArraysEqual(QSSplit("gr"), filters.Item("gr").Split("|"c))
            newUrl = changeUrlGetParam(newUrl, "gr", filters.Item("gr"))
        End If
        If filters.ContainsKey("sg") Then
            sgAreEquals = AreArraysEqual(QSSplit("sg"), filters.Item("sg").Split("|"c))
            newUrl = changeUrlGetParam(newUrl, "sg", filters.Item("sg"))
        End If

        If Not (mrAreEquals And tpAreEquals And grAreEquals And sgAreEquals) Then RedirectIfChanged(ThemeManager.CatalogResultsUrl(newUrl))
    End Sub

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not EnsureCatalogPriceDisplayContext() Then Return
        ' Non ereditare dal ViewState la visibilita del contenitore: il facet corrente decide in PreRender.
        facetMarche.Visible = True
        facetTipologie.Visible = True
        facetGruppi.Visible = True
        facetSottogruppi.Visible = True
        If NormalizeCatalogPromotionNavigation() Then Return
        SyncCatalogPriceRangeNavigation()
        ksCatalogPriceError.Visible = False
        txtCatalogPriceMin.Attributes.Remove("aria-invalid")
        txtCatalogPriceMax.Attributes.Remove("aria-invalid")
        txtCatalogPriceMin.Attributes("aria-describedby") = "ksCatalogPriceHint"
        txtCatalogPriceMax.Attributes("aria-describedby") = "ksCatalogPriceHint"
        ' Step 1: se presente ScriptManager, disabilita partial rendering (rimozione AJAX)
        Dim sm = System.Web.UI.ScriptManager.GetCurrent(Me.Page)
        If sm IsNot Nothing Then sm.EnablePartialRendering = False
        oldUrl = HttpContext.Current.Request.Url.AbsoluteUri
        If IsProductCardPreviewEnabled() OrElse IsProductCardPreviewRealEnabled() OrElse IsProductCardReplaceAllEnabled() OrElse GetProductCardReplaceCount() > 0 OrElse IsProductCardFeatureEnabled() Then AddHandler Me.lvProdotti.ItemDataBound, AddressOf lvProdotti_ItemDataBound

        DeferCatalogSideFiltersForSearch()

        If Not String.IsNullOrEmpty(Request.QueryString("rimuovi")) Then
            Dim filtersToRemove As String = Request.QueryString("rimuovi")
            Dim cleanFilterUrl As String = RemoveActiveFilterFromUrl(GetSafeReturnUrl(), filtersToRemove)
            RedirectIfChanged(ThemeManager.CatalogResultsUrl(cleanFilterUrl))
        End If

        

        '==========================================================
        ' STEP 3 (CATALOGO): Normalizzazione parametri st/ct/tp e Session
        ' - Garantisce che i SqlDataSource basati su Session (st/ct) funzionino sempre
        ' - Se arriva solo st o solo ct, completa i parametri mancanti in modo coerente
        '==========================================================
        If Not Me.IsPostBack Then
            hfCartMutationRequestId.Value = Guid.NewGuid().ToString("N")
            EnsureCatalogQueryDefaults()
        End If

        HidePriceControls()
        SyncCatalogSessionFromQuery()
        ' CATALOG-SEARCH-SCOPE-1A: con una ricerca il titolo dice che cosa si e cercato; senza, resta il nome del reparto.
        Dim searchHeadingText As String = CatalogSearchDisplayText()
        litCatalogHeading.Text = If(searchHeadingText.Length > 0, CatalogSearchHeading(searchHeadingText), GetCatalogTaxonomyContext().MostSpecificName)
        Breadcrumb1.Bind(GetCatalogTaxonomyContext().BreadcrumbItems())

        If Me.IsPostBack = False Then
            txtCatalogPriceMin.Text = ReadCatalogPriceBound("pmin")
            txtCatalogPriceMax.Text = ReadCatalogPriceBound("pmax")
            InitializeCatalogControlsFromRequest()
        End If

        BindCatalogCategoryNavigation()

        'Redirect nel caso c'è la presenza di #up
        If Request.Url.AbsoluteUri.Contains("%23up") Or (Request.Url.AbsoluteUri.Contains("#23up")) Then
            Dim cleanAnchorUrl As String = Request.Url.AbsoluteUri.Replace("%23up", "").Replace("#23up", "")
            RedirectIfChanged(cleanAnchorUrl)
        End If

        '==========================================================
        ' STEP 27 (SEO): policy indicizzazione (st/ct/tp/gr/sg/mr)
        ' - Decide quali combinazioni possono essere indicizzate
        ' - Imposta Canonical e Robots (meta + X-Robots-Tag)
        '==========================================================
        ApplySeoIndexPolicy()

        Session.Item("Pagina_visitata_Articoli") = Me.Request.Url.ToString 'Aggiorno l'ultima pagina visitata in Articoli
        Me.Session("Carrello_Pagina") = "articoli.aspx"

        DispoTipo = Me.Session("DispoTipo")
        DispoMinima = Me.Session("DispoMinima")
    End Sub

    
    ' ==========================================================
    '  PAGER HELPERS (ListView + DataPager)
    ' ==========================================================
    Private Sub ApplyPagerSettings(ByVal doDataBind As Boolean)
        Dim pageSize As Integer = GetCatalogPageSize()

        If Me.dpProdotti IsNot Nothing Then
            catalogPagerSettingsApplying = True
            Try
                Me.dpProdotti.PageSize = pageSize

                Dim pageIndex As Integer = GetCatalogPageIndex(pageSize)
                Session("Articoli_PageIndex") = pageIndex

                Dim startRow As Integer = pageIndex * pageSize
                Me.dpProdotti.SetPageProperties(startRow, pageSize, doDataBind)
            Finally
                catalogPagerSettingsApplying = False
            End Try
        End If

        If Me.lblLinee IsNot Nothing Then Me.lblLinee.Text = pageSize.ToString()
        SelectDropDownValueSafe(Me.Drop_Righe, pageSize.ToString())
    End Sub

    Protected Sub lvProdotti_PagePropertiesChanging(ByVal sender As Object, ByVal e As PagePropertiesChangingEventArgs)
        If catalogPagerSettingsApplying Then Exit Sub

        ' Mantengo la Session come mirror, mentre l'URL resta la fonte dello stato pagina.
        Dim pageIndex As Integer = 0
        If e.MaximumRows > 0 Then pageIndex = CInt(Math.Floor(e.StartRowIndex / e.MaximumRows))
        Session("Articoli_PageIndex") = pageIndex

        Dim newUrl As String = BuildCatalogPageUrl(pageIndex)
        RedirectIfChanged(newUrl, False)
    End Sub

    Private Sub BindCatalogCategoryNavigation()
        If pnlCatalogDepartmentTiles IsNot Nothing Then pnlCatalogDepartmentTiles.Visible = False
        If litCatalogDepartmentTiles IsNot Nothing Then litCatalogDepartmentTiles.Text = String.Empty

        If pnlCatalogCategoryNav Is Nothing OrElse litCatalogCategoryNav Is Nothing OrElse
            pnlCatalogDepartmentsMobile Is Nothing OrElse litCatalogCategoryNavMobile Is Nothing Then Exit Sub

        pnlCatalogCategoryNav.Visible = False
        pnlCatalogDepartmentsMobile.Visible = False
        litCatalogCategoryNav.Text = String.Empty
        litCatalogCategoryNavMobile.Text = String.Empty

        Dim sectors As List(Of CatalogMenuSector) = CatalogMenuProvider.LoadCatalogMenuCached()
        If sectors Is Nothing OrElse sectors.Count = 0 Then Exit Sub

        Dim taxonomy As CatalogTaxonomyContext = GetCatalogTaxonomyContext()
        Dim activeSectorId As Integer = taxonomy.SectorId
        Dim activeCategoryId As Integer = taxonomy.CategoryId

        BindCatalogDepartmentTiles(sectors, taxonomy)

        Dim sectorItems As New List(Of String)()
        Dim activeSectorIndex As Integer = -1
        ' CATALOG-FILTERS-LAYOUT-1A: per la colonna dei filtri, i soli link dei settori e le categorie del settore attivo.
        Dim sectorLinkItems As New List(Of String)()
        Dim columnCategoryItems As New List(Of String)()
        Dim columnActiveCategoryIndex As Integer = -1

        For Each sector As CatalogMenuSector In sectors
            If sector Is Nothing Then Continue For
            Dim isActiveSector As Boolean = (sector.Id > 0 AndAlso sector.Id = activeSectorId)

            Dim sectorLabel As String = CatalogNavText(sector.Descrizione, 42)
            If sectorLabel = "" Then Continue For

            If isActiveSector Then activeSectorIndex = sectorItems.Count
            Dim html As New StringBuilder()
            html.Append("<li class=""ks-category-nav-item")
            If isActiveSector Then html.Append(" active")
            html.Append(""">")
            html.Append("<a class=""ks-category-nav-link")
            If isActiveSector Then html.Append(" active")
            html.Append(""" href=""")
            html.Append(HA(BuildCatalogCategoryUrl(sector.Id, 0)))
            html.Append("""><span>")
            html.Append(Server.HtmlEncode(sectorLabel))
            html.Append("</span><i class=""icon-arrow-right"" aria-hidden=""true""></i></a>")
            sectorLinkItems.Add(html.ToString() & "</li>")

            If isActiveSector AndAlso sector.Categories IsNot Nothing AndAlso sector.Categories.Count > 0 Then
                Dim categoryItems As New List(Of String)()
                Dim activeCategoryIndex As Integer = -1

                For Each category As CatalogMenuCategory In sector.Categories
                    If category Is Nothing Then Continue For
                    Dim isActiveCategory As Boolean = (category.Id > 0 AndAlso category.Id = activeCategoryId)

                    Dim categoryLabel As String = CatalogNavText(category.Descrizione, 46)
                    If categoryLabel = "" Then Continue For

                    If isActiveCategory Then activeCategoryIndex = categoryItems.Count
                    Dim categoryHtml As New StringBuilder()
                    categoryHtml.Append("<li class=""ks-category-nav-subitem")
                    If isActiveCategory Then categoryHtml.Append(" active")
                    categoryHtml.Append(""">")
                    categoryHtml.Append("<a class=""ks-category-nav-sublink")
                    If isActiveCategory Then categoryHtml.Append(" active")
                    categoryHtml.Append(""" href=""")
                    categoryHtml.Append(HA(BuildCatalogCategoryUrl(sector.Id, category.Id)))
                    categoryHtml.Append("""><span>")
                    categoryHtml.Append(Server.HtmlEncode(categoryLabel))
                    categoryHtml.Append("</span><i class=""icon-arrow-right"" aria-hidden=""true""></i></a></li>")
                    categoryItems.Add(categoryHtml.ToString())
                Next

                If categoryItems.Count > 0 Then
                    columnCategoryItems = categoryItems
                    columnActiveCategoryIndex = activeCategoryIndex
                    html.Append("<ul class=""ks-category-nav-sublist"">")
                    AppendCatalogNavItems(html, categoryItems, CatalogNavInitialCategories, activeCategoryIndex, True)
                    html.Append("</ul>")
                End If
            End If

            html.Append("</li>")
            sectorItems.Add(html.ToString())
        Next

        If sectorItems.Count = 0 Then Exit Sub

        Dim navigationHtml As New StringBuilder()
        navigationHtml.Append("<ul class=""ks-category-nav-list"">")
        AppendCatalogNavItems(navigationHtml, sectorItems, CatalogNavInitialSectors, activeSectorIndex, False)
        navigationHtml.Append("</ul>")

        ' Il blocco mobile «Esplora i reparti» resta l'albero completo.
        litCatalogCategoryNavMobile.Text = navigationHtml.ToString()

        ' Colonna dei filtri: prima sezione, a fisarmonica come le altre. Nella pagina di un settore con categorie: «Categorie»
        ' (6, poi la tendina, aperta se l'attiva e nascosta) e «Altri reparti» chiusi; altrimenti «Reparti». Con una ricerca la
        ' sezione parte chiusa: i reparti restringono la ricerca e non hanno conteggi.
        Dim navOpen As Boolean = String.IsNullOrWhiteSpace(Convert.ToString(Request.QueryString("q")))
        Dim columnHtml As New StringBuilder()
        columnHtml.Append("<details class=""widget-facet ks-facet-details ks-facet-nav""")
        If navOpen Then columnHtml.Append(" open")
        columnHtml.Append("><summary class=""ks-facet-summary""><span class=""facet-title title-sidebar fw-semibold"">")
        If columnCategoryItems.Count > 0 Then
            columnHtml.Append("Categorie</span></summary><ul class=""ks-category-nav-list ks-category-nav-column"">")
            AppendCatalogNavItems(columnHtml, columnCategoryItems, CatalogNavColumnCategories, columnActiveCategoryIndex, True)
            AppendCatalogNavItems(columnHtml, sectorLinkItems, 0, -1, False, "Altri reparti")
            columnHtml.Append("</ul>")
        Else
            columnHtml.Append("Reparti</span></summary><ul class=""ks-category-nav-list"">")
            AppendCatalogNavItems(columnHtml, sectorItems, CatalogNavInitialSectors, activeSectorIndex, False)
            columnHtml.Append("</ul>")
        End If
        columnHtml.Append("</details>")
        litCatalogCategoryNav.Text = columnHtml.ToString()
        pnlCatalogCategoryNav.Visible = True
        pnlCatalogDepartmentsMobile.Visible = True
    End Sub

    ' Riquadri delle categorie nella pagina di un reparto: settore scelto, nessuna categoria, nessuna ricerca o filtro, prima pagina.
    ' Stessi dati e stessi URL dell'albero laterale (un solo provider, nessuna query in piu); contenuti reali, nessuna immagine inventata.
    Private Sub BindCatalogDepartmentTiles(ByVal sectors As List(Of CatalogMenuSector), ByVal taxonomy As CatalogTaxonomyContext)
        If pnlCatalogDepartmentTiles Is Nothing OrElse litCatalogDepartmentTiles Is Nothing Then Return
        If taxonomy Is Nothing OrElse Not taxonomy.HasSector OrElse taxonomy.HasCategory Then Return
        If HasCatalogRefinement() Then Return

        Dim sector As CatalogMenuSector = Nothing
        For Each candidate As CatalogMenuSector In sectors
            If candidate IsNot Nothing AndAlso candidate.Id = taxonomy.SectorId Then
                sector = candidate
                Exit For
            End If
        Next
        If sector Is Nothing OrElse sector.Categories Is Nothing Then Return

        Dim tiles As New List(Of String)()
        For Each category As CatalogMenuCategory In sector.Categories
            If category Is Nothing Then Continue For
            Dim label As String = CatalogNavText(category.Descrizione, 46)
            If label = "" Then Continue For

            Dim html As New StringBuilder()
            html.Append("<li><a class=""ks-dept-tile"" href=""")
            html.Append(HA(BuildCatalogCategoryUrl(sector.Id, category.Id)))
            html.Append("""><span class=""ks-dept-tile-name"">")
            html.Append(Server.HtmlEncode(label))
            html.Append("</span>")
            Dim typologies As Integer = If(category.Children Is Nothing, 0, category.Children.Count)
            If typologies > 0 Then
                html.Append("<span class=""ks-dept-tile-meta"">")
                html.Append(typologies.ToString(CultureInfo.InvariantCulture))
                html.Append(If(typologies = 1, " tipologia", " tipologie"))
                html.Append("</span>")
            End If
            html.Append("<i class=""icon-arrow-right"" aria-hidden=""true""></i></a></li>")
            tiles.Add(html.ToString())
        Next
        If tiles.Count < 2 Then Return

        Dim output As New StringBuilder()
        output.Append("<section class=""ks-dept-tiles-section"" aria-labelledby=""ksDeptTilesTitle"">")
        output.Append("<h2 id=""ksDeptTilesTitle"" class=""ks-dept-tiles-title"">Categorie in ")
        output.Append(Server.HtmlEncode(CatalogNavText(sector.Descrizione, 60)))
        output.Append("</h2><ul class=""ks-dept-tile-grid"">")

        Dim visibleCount As Integer = Math.Min(CatalogDepartmentTilesVisible, tiles.Count)
        For index As Integer = 0 To visibleCount - 1
            output.Append(tiles(index))
        Next

        Dim extraCount As Integer = tiles.Count - visibleCount
        If extraCount > 0 Then
            output.Append("<li class=""ks-dept-tile-more""><details class=""ks-dept-more""><summary class=""ks-dept-more-summary"">")
            output.Append("<span class=""ks-dept-more-closed"">")
            output.Append(Server.HtmlEncode(If(extraCount = 1, "Mostra 1 altra categoria",
                                               "Mostra altre " & extraCount.ToString(CultureInfo.InvariantCulture) & " categorie")))
            output.Append("</span><span class=""ks-dept-more-open"">Mostra meno</span>")
            output.Append("<i class=""icon-arrow-down"" aria-hidden=""true""></i></summary><ul class=""ks-dept-tile-grid"">")
            For index As Integer = visibleCount To tiles.Count - 1
                output.Append(tiles(index))
            Next
            output.Append("</ul></details></li>")
        End If
        output.Append("</ul></section>")

        litCatalogDepartmentTiles.Text = output.ToString()
        pnlCatalogDepartmentTiles.Visible = True
    End Sub

    ' Vero se l'utente sta gia raffinando (ricerca, filtri, prezzo, pagina oltre la prima): in quel caso i riquadri non si disegnano.
    Private Function HasCatalogRefinement() As Boolean
        For Each key As String In New String() {"q", "mr", "tp", "gr", "sg", "inpromo", "ricondizionato", "disponibile", "pmin", "pmax", "taglia", "colore"}
            If Not String.IsNullOrWhiteSpace(Request.QueryString(key)) Then Return True
        Next
        Dim pg As Integer = 0
        Return Integer.TryParse(Request.QueryString("pg"), pg) AndAlso pg > 1
    End Function

    Private Sub AppendCatalogNavItems(ByVal html As StringBuilder, ByVal items As List(Of String),
                                     ByVal initialCount As Integer, ByVal activeIndex As Integer,
                                     ByVal categories As Boolean, Optional ByVal closedLabelOverride As String = Nothing)
        Dim visibleCount As Integer = Math.Min(initialCount, items.Count)
        For index As Integer = 0 To visibleCount - 1
            html.Append(items(index))
        Next

        Dim extraCount As Integer = items.Count - visibleCount
        If extraCount <= 0 Then Return

        Dim closedLabel As String
        If categories Then
            closedLabel = If(extraCount = 1, "Mostra 1 altra categoria",
                             "Mostra altre " & extraCount.ToString(CultureInfo.InvariantCulture) & " categorie")
        Else
            closedLabel = If(extraCount = 1, "Mostra 1 altro settore",
                             "Mostra altri " & extraCount.ToString(CultureInfo.InvariantCulture) & " settori")
        End If

        If Not String.IsNullOrEmpty(closedLabelOverride) Then closedLabel = closedLabelOverride
        html.Append("<li class=""ks-category-nav-disclosure-item""><details class=""ks-taxonomy-disclosure ")
        html.Append(If(categories, "ks-taxonomy-disclosure-categories", "ks-taxonomy-disclosure-sectors"))
        html.Append("""")
        If activeIndex >= visibleCount Then html.Append(" open")
        html.Append("><summary class=""ks-taxonomy-disclosure-summary"">")
        html.Append("<span class=""ks-taxonomy-disclosure-label-closed"">")
        html.Append(Server.HtmlEncode(closedLabel))
        html.Append("</span><span class=""ks-taxonomy-disclosure-label-open"">Mostra meno</span>")
        html.Append("<i class=""icon-arrow-down"" aria-hidden=""true""></i></summary>")
        html.Append("<ul class=""ks-category-nav-more-list"">")
        For index As Integer = visibleCount To items.Count - 1
            html.Append(items(index))
        Next
        html.Append("</ul>")
        html.Append("</details></li>")
    End Sub

    Private Function CatalogNavText(ByVal value As Object, ByVal maxLength As Integer) As String
        Dim text As String = HttpUtility.HtmlDecode(Convert.ToString(value)).Trim()
        If text = "" Then Return String.Empty
        text = Regex.Replace(text, "\s+", " ")
        Return ThemeManager.CompactText(text, maxLength)
    End Function

    Private Function BuildCatalogCategoryUrl(ByVal sectorId As Integer, ByVal categoryId As Integer) As String
        Dim parts As New List(Of String)()
        If sectorId > 0 Then parts.Add("st=" & HttpUtility.UrlEncode(sectorId.ToString()))
        If categoryId > 0 Then parts.Add("ct=" & HttpUtility.UrlEncode(categoryId.ToString()))
        Dim search As String = Convert.ToString(Request.QueryString("q"))
        If Not String.IsNullOrWhiteSpace(search) Then parts.Add("q=" & HttpUtility.UrlEncode(search))
        If String.Equals(Convert.ToString(Request.QueryString("inpromo")), "1", StringComparison.Ordinal) Then
            parts.Add("inpromo=1")
            Dim campaignId As Integer = 0
            If TryReadPromotionCampaignId(campaignId) AndAlso campaignId > 0 Then
                parts.Add("pid=" & HttpUtility.UrlEncode(campaignId.ToString(CultureInfo.InvariantCulture)))
            End If
        End If

        If parts.Count = 0 Then Return "articoli.aspx"
        Return "articoli.aspx?" & String.Join("&", parts.ToArray())
    End Function

    Protected Sub Page_LoadComplete(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.LoadComplete
        If catalogCartRedirected Then Return
        If Not EnsureCatalogPriceDisplayContext() Then Return
        Me.lblPrezzi.Text = _priceDisplayContext.DisplayLabel
        If CatalogPricesReserved Then Me.lblPrezzi.Visible = False

        ' Page.master puo aggiornare valori legacy durante Load: riallineo il mirror
        ' alla QueryString corrente prima del binding effettivo del catalogo.
        SyncCatalogSessionFromQuery()
        CaricaArticoli()
        BindActiveFilters()

        ApplyPagerSettings(False)

        ' Catalog binding must not record search events: GET, refresh and paging
        ' are reads, not explicit analytics submissions.
    End Sub

    'FILTRI TAGLIA COLORE AGGIUNTI DA ANGELO IL 15/12/2017
    'INIZIO
    Public Sub showFilters(ByVal conn As MySqlConnection, ByVal tagliaCandidates As String, ByVal coloreCandidates As String)
        If IsTcEnabled() Then
            Try
            filtritagliaecolore.Visible = True
            Dim TagliaValue As String = String.Empty
            Dim ColoreValue As String = String.Empty

            If Me.IsPostBack = False And Request.QueryString("taglia") <> String.Empty Then
                Dim rawTaglia As String = QS("taglia", 40)
                If Not IsValidIndexAndValue(rawTaglia) Then rawTaglia = ""
                Dim tagliaIndexAndValue As String() = If(String.IsNullOrEmpty(rawTaglia), New String() {}, rawTaglia.Split("|"c))
                If tagliaIndexAndValue.Length >= 2 Then
                    TagliaValue = tagliaIndexAndValue(1)
                End If
            Else
                TagliaValue = Drop_Filtra_Taglia.SelectedValue
            End If

            If Me.IsPostBack = False And Request.QueryString("colore") <> String.Empty Then
                Dim rawColore As String = QS("colore", 40)
                If Not IsValidIndexAndValue(rawColore) Then rawColore = ""
                Dim coloreIndexAndValue As String() = If(String.IsNullOrEmpty(rawColore), New String() {}, rawColore.Split("|"c))
                If coloreIndexAndValue.Length >= 2 Then
                    ColoreValue = coloreIndexAndValue(1)
                End If
            Else
                ColoreValue = Drop_Filtra_Colore.SelectedValue
            End If

            PopulateFilterTCDropdownlist(conn, "taglie", TagliaValue, Drop_Filtra_Taglia, "Tutte", tagliaCandidates)
            PopulateFilterTCDropdownlist(conn, "colori", ColoreValue, Drop_Filtra_Colore, "Tutti", coloreCandidates)
            filtritagliaecolore.Visible = (Drop_Filtra_Taglia.Items.Count > 1 OrElse Drop_Filtra_Colore.Items.Count > 1)
            Catch
                Drop_Filtra_Taglia.Items.Clear()
                Drop_Filtra_Colore.Items.Clear()
                filtritagliaecolore.Visible = False
            End Try
        Else
            filtritagliaecolore.Visible = False
        End If
    End Sub

    Public Sub PopulateFilterTCDropdownlist(ByVal conn As MySqlConnection,
                                            ByVal tableName As String,
                                            ByVal dropdownlistValue As String,
                                            ByVal list As DropDownList,
                                            ByVal allValueString As String,
                                            ByVal articoliFiltrati As String)

        list.Items.Clear()
        If conn Is Nothing OrElse String.IsNullOrWhiteSpace(articoliFiltrati) Then
            list.Items.Insert(0, New ListItem(allValueString, "0"))
            Return
        End If

        Dim safeTable As String = ""
        If String.Equals(tableName, "taglie", StringComparison.OrdinalIgnoreCase) Then
            safeTable = "taglie"
        ElseIf String.Equals(tableName, "colori", StringComparison.OrdinalIgnoreCase) Then
            safeTable = "colori"
        Else
            list.Items.Insert(0, New ListItem(allValueString, "0"))
            Return
        End If

        Dim sqlString As String
        Dim candidateColumn As String = If(safeTable = "taglie", "CatalogTagliaId", "CatalogColoreId")
        sqlString = "SELECT DISTINCT tc_ref.id, tc_ref.descrizione FROM " & safeTable & " tc_ref" &
                    " INNER JOIN (" & articoliFiltrati & ") tc_candidates ON tc_candidates." & candidateColumn & "=tc_ref.id" &
                    " WHERE COALESCE(tc_ref.abilitato,1)=1 ORDER BY tc_ref.id"
        ' The nested listing SELECT uses the same named parameters, including
        ' the decimal VAT override. Do not interpolate them into the TC facet.
        Using cmdDrop As New MySqlCommand(sqlString, conn)
            Dim values As System.Collections.Specialized.IOrderedDictionary =
                sdsArticoli.SelectParameters.GetValues(HttpContext.Current, Me)
            For Each parameter As Parameter In sdsArticoli.SelectParameters
                Dim value As Object = values(parameter.Name)
                cmdDrop.Parameters.AddWithValue("?" & parameter.Name, If(value, DBNull.Value))
            Next
            PopulateDropdownlist(conn, cmdDrop, list, "descrizione", "id")
        End Using

list.Items.Insert(0, New ListItem(allValueString, "0"))
        SelectDropDownValueSafe(list, dropdownlistValue)
        If list.SelectedIndex < 0 Then list.SelectedIndex = 0
    End Sub

    Public Sub PopulateDropdownlist(ByVal conn As MySqlConnection,
                                    ByVal sqlString As String,
                                    ByVal list As DropDownList,
                                    ByVal textField As String,
                                    ByVal valueField As String)
        Dim dt As New DataTable
        Using cmd = conn.CreateCommand()
            cmd.CommandType = CommandType.Text
            cmd.CommandText = sqlString
            Using da As New MySqlDataAdapter(cmd)
                da.Fill(dt)
            End Using
        End Using
        list.DataSource = dt
        list.DataTextField = textField
        list.DataValueField = valueField
        list.DataBind()

	End Sub

' Overload: usa MySqlCommand già parametrizzato (VB2012-safe)
    Public Sub PopulateDropdownlist(ByVal conn As MySqlConnection,
                                ByVal cmd As MySqlCommand,
                                ByVal list As DropDownList,
                                ByVal textField As String,
                                ByVal valueField As String)
    Dim dt As New DataTable
    cmd.Connection = conn
    cmd.CommandType = CommandType.Text
    Using da As New MySqlDataAdapter(cmd)
        da.Fill(dt)
    End Using
    list.DataSource = dt
    list.DataTextField = textField
    list.DataValueField = valueField
    list.DataBind()
End Sub

    Private Function IsTcEnabled() As Boolean
        Dim tc As Integer = 0
        If Session("TC") IsNot Nothing Then
            Integer.TryParse(Convert.ToString(Session("TC")), tc)
        End If
        Return tc = 1
    End Function

    'FILTRI TAGLIA COLORE - FINE

    Public Sub CaricaArticoli()
        If Not EnsureCatalogPriceDisplayContext() Then Return
        Dim NListino As Integer = _priceDisplayContext.PriceListId

        Dim SettoriId As Integer = 0
        Dim CategorieId As Integer = 0
        Dim TipologieId As String = String.Empty
        Dim GruppiId As String = String.Empty
        Dim SottogruppiId As String = String.Empty
        Dim MarcheId As String = String.Empty
        Dim OfferteId As Integer = 0
        Dim strCerca As String = ""
        Dim SpedizioneGratis As Integer = 0

        ' Lo stato di navigazione della listing deriva esclusivamente dalla request corrente.
        Dim rawSt As String = Me.Request.QueryString("st")
        If Not String.IsNullOrEmpty(rawSt) Then
            Integer.TryParse(rawSt, SettoriId)
        End If
        If SettoriId < 0 Then SettoriId = 0

        Dim rawCt As String = Me.Request.QueryString("ct")
        If Not String.IsNullOrEmpty(rawCt) Then
            Integer.TryParse(rawCt, CategorieId)
        End If
        If CategorieId < 0 Then CategorieId = 0
        If SettoriId <= 0 AndAlso CategorieId > 0 Then
            Dim taxonomy As CatalogTaxonomyContext = GetCatalogTaxonomyContext()
            ' Preserve the existing category ancestor constraint for search/legacy requests.
            ' A multi-selection never gains an inferred filtering parent.
            If Not taxonomy.IsMultiTipology AndAlso taxonomy.CategoryId = CategorieId Then SettoriId = taxonomy.SectorId
        End If

        Dim promoActive As Boolean = ResolvePromotionCatalogActive()
        catalogPromotionActive = promoActive
        If promoActive Then
            If Not TryReadPromotionCampaignId(catalogPromotionCampaignId) Then
                catalogPromotionRequestInvalid = True
                catalogPromotionCampaignId = 0
                ShowPromotionCatalogMessage("La campagna promozionale richiesta non è disponibile.")
            Else
                OfferteId = catalogPromotionCampaignId
            End If
        Else
            Dim rawPid As String = Me.Request.QueryString("pid")
            If Not String.IsNullOrEmpty(rawPid) Then
                Integer.TryParse(rawPid, OfferteId)
            End If
        End If

        Dim rawSped As String = Me.Request.QueryString("spedgratis")
        If Not String.IsNullOrEmpty(rawSped) Then
            Integer.TryParse(rawSped, SpedizioneGratis)
        End If

        Me.sdsArticoli.SelectParameters.Clear()
        Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter("NListino", TypeCode.Int32, NListino.ToString()))
        Me.sdsArticoli.SelectParameters.Add(New Parameter("ksRcEnabled", TypeCode.Int32, If(_priceDisplayContext.ReverseChargeEnabled, "1", "0")))
        Me.sdsArticoli.SelectParameters.Add(New Parameter("ksHasVatOverride", TypeCode.Int32, If(_priceDisplayContext.VatOverride.HasValue, "1", "0")))
        ' Parameter.GetValues parses Decimal defaults with the request culture.
        ' The database still receives a typed Decimal, never a SQL literal.
        Me.sdsArticoli.SelectParameters.Add(New Parameter("ksVatOverride", TypeCode.Decimal, _priceDisplayContext.VatOverride.GetValueOrDefault().ToString(CultureInfo.CurrentCulture)))

        Dim promotionMainJoin As String = String.Empty
        Dim promotionFacetJoin As String = String.Empty
        Dim promotionTcSelect As String = "-1 AS PromotionTCId,"
        If promoActive AndAlso Not catalogPromotionRequestInvalid Then
            Try
                If Not EnsureCatalogPromotionEligibility(NListino) Then
                    catalogPromotionTechnicalError = True
                    ShowPromotionCatalogMessage("Le offerte non sono temporaneamente disponibili. Riprova tra poco.")
                Else
                    StorefrontPromotionCatalogProvider.AddParameters(Me.sdsArticoli.SelectParameters, catalogEligibilityContext)
                    promotionMainJoin = StorefrontPromotionCatalogProvider.BuildMainCatalogJoin()
                    promotionFacetJoin = StorefrontPromotionCatalogProvider.BuildFacetCatalogJoin()
                    promotionTcSelect = StorefrontPromotionCatalogProvider.MainPreferredTCSelect()
                End If
            Catch
                catalogPromotionTechnicalError = True
                ShowPromotionCatalogMessage("Le offerte non sono temporaneamente disponibili. Riprova tra poco.")
            End Try
        End If

        ' Filtri multipli (tipologie, gruppi, sottogruppi, marche) da QueryString: accetto solo ID numerici
        TipologieId = SafeIdListFromQuery("tp")
        GruppiId = SafeIdListFromQuery("gr")
        SottogruppiId = SafeIdListFromQuery("sg")
        MarcheId = SafeIdListFromQuery("mr")

        strCerca = QS("q", 80).Replace("%23up", "").Replace("#up", "")

        If Not strCerca Is Nothing Then
            strCerca = strCerca.Replace("'", "").Replace("*", "").Replace("&", "").Replace("#", "")
        Else
            strCerca = ""
        End If

        Dim userCerca As String = ""
        Dim searchScoreSql As String = "0 AS SearchScore"
        Dim searchWhereMain As String = ""
        Dim searchWhereFilters As String = ""

        If Not String.IsNullOrEmpty(Convert.ToString(strCerca)) Then
            userCerca = NormalizeQuery(Convert.ToString(strCerca), 120)
        End If

        If userCerca <> "" Then
            Dim exactTerm As String = userCerca.ToLowerInvariant()
            Dim likeTerm As String = "%" & SqlEscapeLike(userCerca).ToLowerInvariant() & "%"
            Dim prefixTerm As String = SqlEscapeLike(userCerca).ToLowerInvariant() & "%"
            Dim searchTokens As List(Of String) = IntelligentSearch.ExpandSearchTokens(userCerca, 10)
            Dim scoreBuilder As New StringBuilder()

            Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter("qExact", TypeCode.String, exactTerm))
            Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter("qLike", TypeCode.String, likeTerm))
            Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter("qPrefix", TypeCode.String, prefixTerm))

            scoreBuilder.Append("((CASE ")
            scoreBuilder.Append("WHEN LOWER(TRIM(COALESCE(Codice,'')))=?qExact THEN 10000000 ")
            scoreBuilder.Append("WHEN LOWER(TRIM(COALESCE(Ean,'')))=?qExact THEN 9900000 ")
            scoreBuilder.Append("WHEN LOWER(TRIM(COALESCE(Descrizione1,'')))=?qExact THEN 9800000 ")
            scoreBuilder.Append("WHEN LOWER(TRIM(COALESCE(Codice,''))) LIKE ?qPrefix OR LOWER(CONCAT(' ',COALESCE(Codice,''))) LIKE CONCAT('% ',?qExact,'%') THEN 8800000 ")
            scoreBuilder.Append("WHEN LOWER(TRIM(COALESCE(Ean,''))) LIKE ?qPrefix OR LOWER(CONCAT(' ',COALESCE(Ean,''))) LIKE CONCAT('% ',?qExact,'%') THEN 8700000 ")
            scoreBuilder.Append("WHEN LOWER(TRIM(COALESCE(Descrizione1,''))) LIKE ?qPrefix OR LOWER(CONCAT(' ',COALESCE(Descrizione1,''))) LIKE CONCAT('% ',?qExact,'%') THEN 8600000 ")
            scoreBuilder.Append("WHEN LOWER(CONCAT(' ',COALESCE(MarcheDescrizione,''),' ',COALESCE(Descrizione1,''))) LIKE CONCAT('% ',?qExact,'%') THEN 8200000 ")
            scoreBuilder.Append("WHEN LOWER(CONCAT(' ',COALESCE(MarcheDescrizione,''),' ',COALESCE(Descrizione1,''),' ',COALESCE(Descrizione2,''))) LIKE ?qLike THEN 4300000 ")
            scoreBuilder.Append("WHEN LOWER(CONCAT(' ',COALESCE(SettoriDescrizione,''),' ',COALESCE(CategorieDescrizione,''),' ',COALESCE(TipologieDescrizione,''),' ',COALESCE(Descrizione1,''))) LIKE ?qLike THEN 3900000 ")
            scoreBuilder.Append("WHEN LOWER(COALESCE(Descrizione1,'')) LIKE ?qLike THEN 3600000 ")
            scoreBuilder.Append("WHEN LOWER(COALESCE(DescrizioneLunga,'')) LIKE ?qLike THEN 2600000 ")
            scoreBuilder.Append("WHEN LOWER(COALESCE(MarcheDescrizione,'')) LIKE ?qLike THEN 2400000 ")
            scoreBuilder.Append("WHEN LOWER(COALESCE(Descrizione2,'')) LIKE ?qLike THEN 1800000 ")
            scoreBuilder.Append("WHEN LOWER(COALESCE(DescrizioneHTML,'')) LIKE ?qLike THEN 1200000 ")
            scoreBuilder.Append("ELSE 0 END)")

            For i As Integer = 0 To searchTokens.Count - 1
                Dim token As String = searchTokens(i).ToLowerInvariant()
                Dim tokenName As String = "qt" & i.ToString()
                Dim tokenLikeName As String = "qtLike" & i.ToString()
                Dim tokenPrefixName As String = "qtPrefix" & i.ToString()

                Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter(tokenName, TypeCode.String, token))
                Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter(tokenLikeName, TypeCode.String, "%" & SqlEscapeLike(token) & "%"))
                Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter(tokenPrefixName, TypeCode.String, SqlEscapeLike(token) & "%"))

                scoreBuilder.Append(" + (CASE ")
                scoreBuilder.Append("WHEN LOWER(Codice)=?").Append(tokenName).Append(" THEN 9000 ")
                scoreBuilder.Append("WHEN LOWER(Ean)=?").Append(tokenName).Append(" THEN 8800 ")
                scoreBuilder.Append("WHEN LOWER(Descrizione1)=?").Append(tokenName).Append(" THEN 8600 ")
                scoreBuilder.Append("WHEN LOWER(Codice) LIKE ?").Append(tokenPrefixName).Append(" OR LOWER(CONCAT(' ',COALESCE(Codice,''))) LIKE CONCAT('% ',?").Append(tokenName).Append(",'%') THEN 6200 ")
                scoreBuilder.Append("WHEN LOWER(Ean) LIKE ?").Append(tokenPrefixName).Append(" OR LOWER(CONCAT(' ',COALESCE(Ean,''))) LIKE CONCAT('% ',?").Append(tokenName).Append(",'%') THEN 6000 ")
                scoreBuilder.Append("WHEN LOWER(Descrizione1) LIKE ?").Append(tokenPrefixName).Append(" OR LOWER(CONCAT(' ',COALESCE(Descrizione1,''))) LIKE CONCAT('% ',?").Append(tokenName).Append(",'%') THEN 5800 ")
                scoreBuilder.Append("WHEN LOWER(CONCAT(IFNULL(MarcheDescrizione,''),' ',IFNULL(Descrizione1,''))) LIKE ?").Append(tokenLikeName).Append(" THEN 5200 ")
                scoreBuilder.Append("WHEN LOWER(CONCAT(IFNULL(SettoriDescrizione,''),' ',IFNULL(CategorieDescrizione,''),' ',IFNULL(TipologieDescrizione,''),' ',IFNULL(Descrizione1,''))) LIKE ?").Append(tokenLikeName).Append(" THEN 5000 ")
                scoreBuilder.Append("WHEN LOWER(CONCAT(IFNULL(MarcheDescrizione,''),' ',IFNULL(Descrizione1,''),' ',IFNULL(Descrizione2,''))) LIKE ?").Append(tokenLikeName).Append(" THEN 3600 ")
                scoreBuilder.Append("WHEN LOWER(Descrizione1) LIKE ?").Append(tokenLikeName).Append(" THEN 2600 ")
                scoreBuilder.Append("WHEN LOWER(DescrizioneLunga) LIKE ?").Append(tokenLikeName).Append(" THEN 1800 ")
                scoreBuilder.Append("WHEN LOWER(MarcheDescrizione) LIKE ?").Append(tokenLikeName).Append(" THEN 1600 ")
                scoreBuilder.Append("WHEN LOWER(CONCAT(IFNULL(SettoriDescrizione,''),' ',IFNULL(CategorieDescrizione,''),' ',IFNULL(TipologieDescrizione,''),' ',IFNULL(GruppiDescrizione,''),' ',IFNULL(SottogruppiDescrizione,''))) LIKE ?").Append(tokenLikeName).Append(" THEN 1500 ")
                scoreBuilder.Append("WHEN LOWER(DescrizioneHTML) LIKE ?").Append(tokenLikeName).Append(" THEN 1200 ")
                scoreBuilder.Append("WHEN LOWER(Descrizione2) LIKE ?").Append(tokenLikeName).Append(" THEN 1000 ")
                scoreBuilder.Append("ELSE 0 END)")
            Next

            ' CATALOG-SEARCH-AVAILABILITY-SCORE-1A: premio sul netto da 1 pezzo (come card, sfaccettature e suggerimenti); la colonna
            ' memorizzata Disponibilita il gestionale la scrive sempre a 0 e il premio non scattava mai.
            ' SITE-SEARCH-LEARNING-1A: la parte del punteggio che dipende solo dal testo (sopra) si separa da quella variabile (qui sotto:
            ' giacenza, esportazione, offerta, vetrina, visite), che resta sempre calcolata dal vivo. Il percorso di sempre usa lo stesso SQL di prima.
            Dim searchLiveScoreSql As String =
                " + (CASE WHEN ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1 THEN 600 ELSE 0 END)" &
                " + (CASE WHEN COALESCE(Export,1)<>0 THEN 500 ELSE 0 END)" &
                " + (CASE WHEN COALESCE(InOfferta,0)<>0 THEN 450 ELSE 0 END)" &
                " + (CASE WHEN COALESCE(Vetrina,0)<>0 THEN 250 ELSE 0 END)" &
                " + LEAST(COALESCE(visite,0),999)"

            Dim searchTextScoreSql As String = scoreBuilder.ToString() & ")"
            scoreBuilder.Append(searchLiveScoreSql).Append(")")

            searchScoreSql = scoreBuilder.ToString() & " AS SearchScore"
            ' HOME-TOP-SEARCH-2A: chiavi della ricerca (KeepStoreSearchHeadRank) proiettate come colonne e usate solo dall'ordine per
            ' rilevanza: codice esatto, codice, parole della richiesta in marchio + titolo, titolo che inizia con la parola. Parametri propri
            ' (hk*), LIKE protetto; fuori dal ROW_NUMBER della variante e dalle faccette.
            Dim searchHeadSql As String = KeepStoreSearchHeadRank.Projection("vsuperarticoli.Codice", "vsuperarticoli.Ean", "vsuperarticoli.MarcheDescrizione", "vsuperarticoli.Descrizione1", exactTerm, KeepStoreSearchHeadRank.Tokens(userCerca), "Search",
                Function(name As String, value As String) As String
                    Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter(name, TypeCode.String, value))
                    Return "?" & name
                End Function)
            searchScoreSql &= searchHeadSql
            ' CATALOG-SEARCH-FACET-COUNT-1A: i filtri vedono gli stessi articoli dei risultati (prima cercavano solo in codice, EAN e titolo):
            ' gli id trovati dalla stessa condizione si leggono una volta in CatalogSearchIdList, al posto del segnaposto.
            ' SITE-SEARCH-LEARNING-1A: se per questa frase e questo listino c'e un risultato pronto valido (firma del catalogo uguale), gli id e le
            ' chiavi testuali vengono da li: niente ricerca nel testo, niente espressioni testuali; prezzi, giacenze, offerte e listino dal vivo.
            Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            Dim readyKey As String = KeepStoreSearchReady.Key(NListino, userCerca)
            If KeepStoreSearchReady.Enabled() Then catalogReady = KeepStoreSearchReady.TryRead(connectionString, readyKey)
            catalogSearchPhrase = userCerca
            catalogSearchEligible = KeepStoreSearchReady.Enabled() AndAlso KeepStoreSearchReady.IsEligibleRequest(HttpContext.Current, IsPostBack)
            If catalogReady IsNot Nothing Then
                Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter("ksReady", TypeCode.String, catalogReady.Json))
                searchScoreSql = "(ks_ready.KsReadyText" & searchLiveScoreSql & ") AS SearchScore, ks_ready.KsReadyExact AS SearchExactId, ks_ready.KsReadyTier AS SearchIdTier, ks_ready.KsReadyCoverage AS SearchCoverage, ks_ready.KsReadyHead AS SearchHeadRank "
                searchWhereMain = String.Empty
                catalogSearchIdsCount = catalogReady.Ids.Count
                catalogSearchIdsCache = If(catalogReady.Ids.Count = 0, "NULL", String.Join(",", catalogReady.Ids))
            Else
                searchWhereMain = BuildCatalogSearchWhere(searchTokens.Count)
                ' CATALOG-SEARCH-MATCH-1A: con almeno due parole valgono gli articoli che le contengono tutte (ogni parola con le sue forme,
                ' mai i sinonimi, che restano nel punteggio). Si decide una volta, qui, sui soli id di listino + ricerca (mai i filtri scelti):
                ' id trovati -> tutte le parole; zero accertato -> condizione di sempre (qualunque parola); errore di lettura -> tutte le parole
                ' e filtri nascosti come oggi. Prima del calcolo in coda, che copia i parametri e la condizione scelta.
                Dim allWordsWhere As String = BuildCatalogAllWordsWhere(KeepStoreSearchHeadRank.Tokens(userCerca),
                    Function(name As String, value As String) As String
                        Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter(name, TypeCode.String, value))
                        Return "?" & name
                    End Function)
                If allWordsWhere.Length > 0 Then
                    Dim allWordsIds As List(Of String) = ReadCatalogSearchIds("SELECT DISTINCT vsuperarticoli.id FROM vsuperarticoli WHERE Nlistino=?NListino " & allWordsWhere)
                    If allWordsIds Is Nothing Then
                        searchWhereMain = allWordsWhere
                        catalogSearchIdsCache = String.Empty
                    ElseIf allWordsIds.Count > 0 Then
                        searchWhereMain = allWordsWhere
                        catalogSearchIdsCount = allWordsIds.Count
                        catalogSearchIdsCache = String.Join(",", allWordsIds)
                    End If
                End If
                If catalogSearchEligible Then
                    ' Calcolo in coda: stesse espressioni testuali e stesso WHERE di oggi, una riga per articolo (testi uguali su tutte le righe
                    ' della vista), colonne nell'ordine del JSON. Valori dei parametri copiati qui: la coda non tocca la pagina.
                    Dim computeSql As String =
                        "SELECT id, MAX(SearchExactId), MAX(SearchIdTier), MAX(SearchCoverage), MAX(SearchHeadRank), MAX(ks_text) FROM (SELECT vsuperarticoli.id, " &
                        searchTextScoreSql & " AS ks_text" & searchHeadSql & " FROM vsuperarticoli WHERE Nlistino=?NListino " & searchWhereMain & ") ks_t GROUP BY id ORDER BY id"

                    Dim values As System.Collections.Specialized.IOrderedDictionary = Me.sdsArticoli.SelectParameters.GetValues(HttpContext.Current, Me)
                    Dim computeParameters As New List(Of KeyValuePair(Of String, Object))()
                    For Each parameter As System.Web.UI.WebControls.Parameter In Me.sdsArticoli.SelectParameters
                        computeParameters.Add(New KeyValuePair(Of String, Object)("?" & parameter.Name, values(parameter.Name)))
                    Next
                    catalogReadyCompute = New KeepStoreSearchReady.ComputeRequest With {.Key = readyKey, .NListino = NListino, .Sql = computeSql, .Parameters = computeParameters}
                End If
            End If
            catalogSearchIdsSql = "SELECT DISTINCT vsuperarticoli.id FROM vsuperarticoli WHERE Nlistino=?NListino " & searchWhereMain
            searchWhereFilters = " AND varticolibase.id IN (" & CatalogSearchIdsMarker & ") "
        End If

        Dim effectiveBaseGrossSql As String = StorefrontEffectivePriceSqlBuilder.BuildEffectiveGrossExpression(
            "vsuperarticoli.Prezzo", "vsuperarticoli.PrezzoIvato", "vsuperarticoli.IdIvaRC", "vsuperarticoli.ValoreIvaRC",
            "?ksRcEnabled", "?ksHasVatOverride", "?ksVatOverride")
        Dim effectivePromoGrossSql As String = StorefrontEffectivePriceSqlBuilder.BuildEffectiveGrossExpression(
            "vsuperarticoli.PrezzoPromo", "vsuperarticoli.PrezzoPromoIvato", "vsuperarticoli.IdIvaRC", "vsuperarticoli.ValoreIvaRC",
            "?ksRcEnabled", "?ksHasVatOverride", "?ksVatOverride")

        Dim strSelect As String =
            "SELECT vsuperarticoli.id, vsuperarticoli.DataCreazione AS CatalogCreatedDate, Codice, Ean, Descrizione1, Descrizione2, DescrizioneLunga, Prezzo," &
            " " & effectiveBaseGrossSql & " AS PrezzoIvato, vsuperarticoli.IdIvaRC, vsuperarticoli.ValoreIvaRC," &
            " vsuperarticoli.Img1, vsuperarticoli.Img2, vsuperarticoli.Img3, vsuperarticoli.Img4, extraImages.Img5, extraImages.Img6, MarcheDescrizione, Disponibilita, Giacenza, InOrdine, Impegnata, InOfferta," &
            " " & promotionTcSelect &
            " SettoriDescrizione, CategorieDescrizione, TipologieDescrizione, GruppiDescrizione, SottogruppiDescrizione," &
            " Marche_img, PrezzoPromo," &
            " " & effectivePromoGrossSql & " AS PrezzoPromoIvato," &
            " MarcheId, CategorieId, TipologieId," &
            " IF(PrezzoPromo IS NULL,Prezzo,PrezzoPromo) AS Ord_PrezzoPromo," &
            " IF(vsuperarticoli.PrezzoPromoIvato IS NULL," & effectiveBaseGrossSql & "," & effectivePromoGrossSql & ") AS Ord_PrezzoPromoIvato," &
            " COALESCE(NULLIF(vsuperarticoli.TCid,0), atc_default.DefaultTCid, -1) AS TCid," &
            " IF(COALESCE(vsuperarticoli.TCid,0)>0 OR atc_default.DefaultTCid IS NULL,1,0) AS StockIdentityExact," &
            " COALESCE(vsuperarticoli.Ricondizionato,0) AS Ricondizionato, IF(COALESCE(vsuperarticoli.Ricondizionato,0) = 1, 'visible', 'hidden') as refurbished," &
            " IFNULL(taglie.descrizione,'') as taglia," &
            " CONVERT(CONCAT('<table style=""width:100%;"" border=""1""><tr style=""background-color:#00FF99;""><td>Data di arrivo</td><td>Quantit&agrave;</td></tr><tr style=""background-color:#00FFFF;""><td>'," &
            "       arrivi.arrivi,'</td></tr></table>'),CHAR) as arrivi," &
            " IFNULL(colori.descrizione,'') as colore," &
            " IF(vsuperarticoli.PrezzoPromoIvato IS NULL," & effectiveBaseGrossSql & "," & effectivePromoGrossSql & ") AS PrezzoOldIvato," &
            " " & searchScoreSql & ",vsuperarticoli.visite,vsuperarticoli.Vetrina," &
            " tc_lookup.TagliaId AS CatalogTagliaId,tc_lookup.ColoreId AS CatalogColoreId," &
            CatalogVariantRankSql(BuildCatalogRowRankSql(), "vsuperarticoli") &
            " FROM vsuperarticoli " & If(catalogReady IsNot Nothing, KeepStoreSearchReady.ReadyJoinSql, String.Empty) &
            " LEFT JOIN (SELECT id AS ImageArticleId, Img5, Img6 FROM articoli) extraImages ON extraImages.ImageArticleId=vsuperarticoli.id " &
            " LEFT OUTER JOIN (SELECT ArticoliId, MIN(id) AS DefaultTCid FROM articoli_tagliecolori GROUP BY ArticoliId) atc_default ON atc_default.ArticoliId=vsuperarticoli.id" &
            promotionMainJoin &
            " LEFT OUTER JOIN articoli_tagliecolori tc_lookup ON tc_lookup.id=COALESCE(NULLIF(vsuperarticoli.TCid,0), atc_default.DefaultTCid)" &
            " LEFT OUTER JOIN taglie ON tc_lookup.tagliaid = taglie.id" &
            " LEFT OUTER JOIN colori ON tc_lookup.coloreid = colori.id" &
            BuildCatalogArrivalsJoinSql()

        Dim strWhere As String = ""
        Dim strWhere2 As String = "WHERE 1=1 "

        If ResolveCatalogRefurbishedActive() Then
            strWhere &= " AND COALESCE(vsuperarticoli.Ricondizionato,0) = 1 "
            strWhere2 &= " AND COALESCE(vsuperarticoli.Ricondizionato,0) = 1 "
        End If

        
        ' placeholders IN-lists (VB2012-safe)
        Dim inMr As String = ""
        Dim inTp As String = ""
        Dim inGr As String = ""
        Dim inSg As String = ""
        ' Il settore selezionato deve restringere sia i prodotti sia i conteggi
        ' dei facet. Entrambe le query usano la stessa riga/listino autorevole.
        If SettoriId > 0 Then
            strWhere &= " AND (vsuperarticoli.SettoriId=?SettoriId) "
            strWhere2 &= " AND (vsuperarticoli.SettoriId=?SettoriId) "
            Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter("SettoriId", TypeCode.Int32, SettoriId.ToString()))
        End If

        If CategorieId > 0 Then
            If (Session("ct") <> 30000) Then
                strWhere &= " AND (CategorieId=?CategorieId) "
                Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter("CategorieId", TypeCode.Int32, CategorieId.ToString()))
                strWhere2 = strWhere2 & " AND (varticolibase.CategorieId=?CategorieId) "
            End If
        ElseIf OfferteId > 0 AndAlso Not promoActive Then
            strWhere &= " AND (OfferteId=?OfferteId) "
            Me.sdsArticoli.SelectParameters.Add(New System.Web.UI.WebControls.Parameter("OfferteId", TypeCode.Int32, OfferteId.ToString()))
            strWhere2 = strWhere2 & " AND (varticolibase.OfferteId=?OfferteId) "
            Me.tNavig.Visible = False
        End If

        If Not String.IsNullOrEmpty(MarcheId) Then
            inMr = BuildInParamsForSds(MarcheId, "mr", Me.sdsArticoli.SelectParameters)
            If inMr <> "" Then
                strWhere &= " AND MarcheId IN (" & inMr & ") "
                strWhere2 &= " AND varticolibase.MarcheId IN (" & inMr & ") "
            End If
        End If

        If Not String.IsNullOrEmpty(TipologieId) Then
            inTp = BuildInParamsForSds(TipologieId, "tp", Me.sdsArticoli.SelectParameters)
            If inTp <> "" Then
                strWhere &= " AND TipologieId IN (" & inTp & ") "
                strWhere2 &= " AND varticolibase.TipologieId IN (" & inTp & ") "
            End If
        End If

       If Not String.IsNullOrEmpty(GruppiId) Then
            inGr = BuildInParamsForSds(GruppiId, "gr", Me.sdsArticoli.SelectParameters)
            If inGr <> "" Then
                strWhere &= " AND GruppiId IN (" & inGr & ") "
                strWhere2 &= " AND varticolibase.GruppiId IN (" & inGr & ") "
            End If
        End If

       If Not String.IsNullOrEmpty(SottogruppiId) Then
            inSg = BuildInParamsForSds(SottogruppiId, "sg", Me.sdsArticoli.SelectParameters)
            If inSg <> "" Then
                strWhere &= " AND SottogruppiId IN (" & inSg & ") "
                strWhere2 &= " AND varticolibase.SottogruppiId IN (" & inSg & ") "
            End If
        End If

         If SpedizioneGratis = 1 Then
            strWhere = strWhere &
                " AND (SpedizioneGratis_Listini LIKE CONCAT('%', ?NListino, ';%'))" &
                " AND (SpedizioneGratis_Data_Inizio <= CURDATE())" &
                " AND (SpedizioneGratis_Data_Fine >= CURDATE())"
            strWhere2 = strWhere2 &
                " AND (SpedizioneGratis_Listini LIKE CONCAT('%', ?NListino, ';%'))" &
                " AND (SpedizioneGratis_Data_Inizio <= CURDATE())" &
                " AND (SpedizioneGratis_Data_Fine >= CURDATE())"
        Else
            Me.Session("SpedGratis") = 0
        End If

        ' Il join set-based del provider e l'unica fonte di appartenenza promo.
        ' Input pid invalido o contesto tecnico non disponibile falliscono chiusi.
        If promoActive AndAlso (catalogPromotionRequestInvalid OrElse catalogPromotionTechnicalError) Then
            strWhere &= " AND 1=0 "
            strWhere2 &= " AND 1=0 "
        End If

        If CheckBox_Disponibile.Checked = True Then
            Session.Item("Disp") = 0
            strWhere = strWhere & " AND (ROUND(Giacenza-Impegnata,5)>=1)"
            strWhere2 = strWhere2 & " AND (ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1)"
        End If

' Applica filtro prezzo con parametri (Pmin/Pmax) se valorizzato
Dim hasPmin As Boolean = False
Dim hasPmax As Boolean = False
Dim pminVal As Decimal = 0D
Dim pmaxVal As Decimal = 0D
Dim sMin As String = ReadCatalogPriceBound("pmin")
Dim sMax As String = ReadCatalogPriceBound("pmax")
hasPmin = Decimal.TryParse(sMin, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, pminVal) AndAlso pminVal > 0D
hasPmax = Decimal.TryParse(sMax, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, pmaxVal) AndAlso pmaxVal > 0D

' Resolve only for price sort/range; ordinary listing/facets retain their SQL.
Dim sortValue As String = Convert.ToString(Drop_Ordinamento.SelectedValue).ToLowerInvariant()
If sortValue.StartsWith("p_popolar") Then sortValue = "p_popolarita"
Dim hasPriceRange As Boolean = hasPmin OrElse hasPmax
catalogQuantityOnePriceRequired = hasPriceRange OrElse sortValue = "p_basso" OrElse sortValue = "p_alto"
Dim quantityOneFacetJoin As String = String.Empty
Dim displayPriceSql As String = String.Empty
If catalogQuantityOnePriceRequired Then
    If catalogPromotionRequestInvalid OrElse Not EnsureCatalogPromotionEligibility(NListino) Then
        FailCatalogQuantityOnePrices()
        Return
    End If
    If Not promoActive Then
        StorefrontPromotionCatalogProvider.AddParameters(sdsArticoli.SelectParameters, catalogEligibilityContext)
    End If
    Dim quantityOneJoin As String = StorefrontPromotionCatalogProvider.BuildQuantityOnePriceJoin()
    Dim rawDisplayPriceSql As String = BuildCatalogQuantityOneDisplayPriceSql(effectiveBaseGrossSql)
    ' Resolve commerce at full precision first; range, facets and price sorting
    ' then share the same two-decimal amount presented by UiPriceFormatter.
    ' The final DECIMAL cast keeps MySQL ROUND on its exact-value money path.
    displayPriceSql = "ROUND(CAST(" & rawDisplayPriceSql & " AS DECIMAL(38,16)),2)"
    strSelect = "SELECT " & displayPriceSql & " AS CatalogDisplayPrice," & strSelect.Substring(7) & quantityOneJoin
    If hasPriceRange Then
        quantityOneFacetJoin =
            " LEFT OUTER JOIN (SELECT ArticoliId, MIN(id) AS DefaultTCid FROM articoli_tagliecolori GROUP BY ArticoliId) atc_default ON atc_default.ArticoliId=vsuperarticoli.id" &
            quantityOneJoin
        Dim pricePredicate As String = " AND (" & displayPriceSql & ")>0 AND (" & displayPriceSql & ")"
        If hasPmin AndAlso hasPmax Then
            pricePredicate &= " BETWEEN ?Pmin AND ?Pmax"
        ElseIf hasPmin Then
            pricePredicate &= " >= ?Pmin"
        Else
            pricePredicate &= " <= ?Pmax"
        End If
        strWhere &= pricePredicate
        strWhere2 &= pricePredicate
    End If
End If

' Parametri prezzo per SqlDataSource (aggiunti solo se necessari)
If hasPmin Then sdsArticoli.SelectParameters.Add(New Parameter("Pmin", TypeCode.Decimal, pminVal.ToString(CultureInfo.CurrentCulture)))
If hasPmax Then sdsArticoli.SelectParameters.Add(New Parameter("Pmax", TypeCode.Decimal, pmaxVal.ToString(CultureInfo.CurrentCulture)))

        Dim TC As Integer = If(IsTcEnabled(), 1, 0)
        If TC = 1 Then
            ' GET precede il binding dei menu: l'identita e il valore, non l'indice UI.
            Dim readVariantId As Func(Of String, DropDownList, Integer) =
                Function(key As String, control As DropDownList) As Integer
                    Dim value As String = String.Empty
                    If Me.IsPostBack Then
                        value = control.SelectedValue
                    Else
                        Dim values As String() = Request.QueryString.GetValues(key)
                        If values Is Nothing OrElse values.Length <> 1 OrElse values(0) Is Nothing OrElse values(0).Length > 40 Then Return 0
                        Dim raw As String = QS(key, 40)
                        If Not IsValidIndexAndValue(raw) Then Return 0
                        Dim parts As String() = raw.Split("|"c)
                        If parts.Length <> 2 Then Return 0
                        value = parts(1)
                    End If
                    Dim id As Integer = 0
                    If Not Integer.TryParse(value, NumberStyles.None, CultureInfo.InvariantCulture, id) OrElse id <= 0 Then Return 0
                    Return id
                End Function
            Dim tagliaId As Integer = readVariantId("taglia", Drop_Filtra_Taglia)
            Dim coloreId As Integer = readVariantId("colore", Drop_Filtra_Colore)
            If tagliaId > 0 OrElse coloreId > 0 Then
                ' Il range dichiara gia questo aggregato uno-a-uno: mai duplicarlo.
                If Not hasPriceRange Then
                    quantityOneFacetJoin = " LEFT OUTER JOIN (SELECT ArticoliId, MIN(id) AS DefaultTCid FROM articoli_tagliecolori GROUP BY ArticoliId) atc_default ON atc_default.ArticoliId=vsuperarticoli.id "
                End If
                Dim variantPredicate As String = " AND EXISTS (SELECT 1 FROM articoli_tagliecolori atc WHERE atc.ArticoliId=vsuperarticoli.id AND atc.id=COALESCE(NULLIF(vsuperarticoli.TCid,0),atc_default.DefaultTCid)"
                If tagliaId > 0 Then
                    strWhere &= " AND tc_lookup.TagliaId=?TagliaId"
                    variantPredicate &= " AND atc.TagliaId=?TagliaId"
                    Me.sdsArticoli.SelectParameters.Add(New Parameter("TagliaId", TypeCode.Int32, tagliaId.ToString(CultureInfo.InvariantCulture)))
                End If
                If coloreId > 0 Then
                    strWhere &= " AND tc_lookup.ColoreId=?ColoreId"
                    variantPredicate &= " AND atc.ColoreId=?ColoreId"
                    Me.sdsArticoli.SelectParameters.Add(New Parameter("ColoreId", TypeCode.Int32, coloreId.ToString(CultureInfo.InvariantCulture)))
                End If
                strWhere2 &= variantPredicate & ")"
            End If
        End If
        ' --- Ricerca potenziata marketplace ---
        If userCerca <> "" Then
            ' SITE-PERF-2C5: solo senza altri filtri e senza campagna (altrimenti un risultato vuoto costerebbe la lettura degli id).
            Dim searchOnly As Boolean = (strWhere.Length = 0 AndAlso Not promoActive)
            strWhere &= searchWhereMain
            If searchOnly Then strWhere &= CatalogSearchIdFilterMarker
            strWhere2 &= searchWhereFilters
            Me.lblRicerca.Visible = True
            Me.lblRisultati.Text = H(userCerca)
        End If

        ' Basi alternative per richiesta: niente rank=1, ordine o paginazione.
        If TC = 1 AndAlso catalogTagliaCandidateSql.Length = 0 AndAlso catalogColoreCandidateSql.Length = 0 Then
            Dim withoutOwnPredicate As Func(Of String, Boolean, String) =
                Function(predicate As String, active As Boolean) As String
                    If Not active Then Return strWhere
                    Dim index As Integer = strWhere.IndexOf(predicate, StringComparison.Ordinal)
                    If index < 0 OrElse index <> strWhere.LastIndexOf(predicate, StringComparison.Ordinal) Then
                        Throw New InvalidOperationException("Catalog variant candidate predicate mismatch.")
                    End If
                    Return strWhere.Remove(index, predicate.Length)
                End Function
            Dim tagliaWhere As String = withoutOwnPredicate(" AND tc_lookup.TagliaId=?TagliaId", sdsArticoli.SelectParameters("TagliaId") IsNot Nothing)
            Dim coloreWhere As String = withoutOwnPredicate(" AND tc_lookup.ColoreId=?ColoreId", sdsArticoli.SelectParameters("ColoreId") IsNot Nothing)
            catalogTagliaCandidateSql = strSelect & " WHERE Nlistino=?NListino " & tagliaWhere
            catalogColoreCandidateSql = strSelect & " WHERE Nlistino=?NListino " & coloreWhere
        End If
        Dim sortSql As String = String.Empty

        ' Ordinamento (whitelist)
        Select Case sortValue
            Case "p_offerta"
                sortSql &= " ORDER BY InOfferta DESC, PrezzoPromo ASC, PrezzoPromoIvato ASC, PrezzoIvato ASC, Prezzo ASC, (Giacenza-Impegnata) DESC"
            Case "p_basso"
                sortSql &= " ORDER BY CASE WHEN CatalogDisplayPrice>0 THEN 0 ELSE 1 END ASC, CatalogDisplayPrice ASC, (Giacenza-Impegnata) DESC, id ASC"
            Case "p_alto"
                sortSql &= " ORDER BY CASE WHEN CatalogDisplayPrice>0 THEN 0 ELSE 1 END ASC, CatalogDisplayPrice DESC, (Giacenza-Impegnata) DESC, id ASC"
            Case "p_popolarita"
                sortSql &= " ORDER BY visite DESC, " & If(CatalogPricesReserved, "", "PrezzoPromo ASC, PrezzoPromoIvato ASC, PrezzoIvato ASC, Prezzo ASC, ") & "(Giacenza-Impegnata) DESC, id DESC"
            Case "p_recenti"
                sortSql &= " ORDER BY (CatalogCreatedDate IS NULL OR CatalogCreatedDate > CURDATE()) ASC, CatalogCreatedDate DESC, id DESC"
            Case "p_codice"
                sortSql &= " ORDER BY Codice ASC, (Giacenza-Impegnata) DESC"
            Case "p_descrizione"
                sortSql &= " ORDER BY Descrizione1 ASC, (Giacenza-Impegnata) DESC"
            Case "p_disponibilita"
                ' CATALOG-SEARCH-AVAILABILITY-SCORE-1A: disponibili, offerte, poi piu pezzi (la chiave Disponibilita era sempre 0).
                sortSql &= " ORDER BY (ROUND(Giacenza-Impegnata,5)>=1) DESC, InOfferta DESC, (Giacenza-Impegnata) DESC, id DESC"
            Case Else
                ' Default: rilevanza (stabile)
                If userCerca <> "" Then
                    sortSql &= " ORDER BY SearchExactId DESC, SearchIdTier DESC, SearchCoverage DESC, SearchHeadRank DESC, SearchScore DESC, (ROUND(Giacenza-Impegnata,5)>=1) DESC, InOfferta DESC, COALESCE(Vetrina,0) DESC, visite DESC, id DESC"
                Else
                    sortSql &= " ORDER BY (Giacenza-Impegnata) DESC, id DESC"
                End If
        End Select

        If TC = 1 Then
            sortSql &= " ,CatalogTagliaId, CatalogColoreId"
        End If
        sortSql = CatalogListingPageSql.AppendIdTieBreak(sortSql)

        Me.sdsArticoli.SelectCommand = BuildCatalogListingSql(strSelect, strWhere, sortSql)
        ' SITE-CATALOG-LIST-PAGING-1A: same filters, row and order; full columns only for the page (window set in Selecting).
        Dim listingKeysSql As String =
            "SELECT vsuperarticoli.id, " & If(displayPriceSql <> "", displayPriceSql & " AS CatalogDisplayPrice, ", "") &
            "vsuperarticoli.DataCreazione AS CatalogCreatedDate, Codice, Descrizione1, Prezzo, " & effectiveBaseGrossSql & " AS PrezzoIvato," &
            " Giacenza, Impegnata, InOfferta, PrezzoPromo, " & effectivePromoGrossSql & " AS PrezzoPromoIvato, " & searchScoreSql & "," &
            " vsuperarticoli.visite, vsuperarticoli.Vetrina, tc_lookup.TagliaId AS CatalogTagliaId, tc_lookup.ColoreId AS CatalogColoreId," &
            CatalogVariantRankSql(BuildCatalogRowRankSql(), "vsuperarticoli")
        ' Offers page and price range: measured no faster on the LAB (the promotion and quantity-one joins run twice): full SQL.
        If Not (promoActive OrElse hasPriceRange) Then
            catalogPagedListingSql = CatalogListingPageSql.Build(strSelect, listingKeysSql, strWhere, sortSql)
            catalogPagedListingSource = Me.sdsArticoli.SelectCommand
        End If

        ' SITE-CATALOG-BRAND-FACET-1A / SITE-CATALOG-FACET-LISTINO-1A: the four facet counts are built by CatalogBrandFacetSql from the
        ' filter before the shared composition; they read the price list from articoli_listini when the other filters allow it.
        Dim brandFacetWhere2 As String = strWhere2

        Me.sdsMarche.SelectCommand = CatalogBrandFacetSql.BuildSelectCommand(brandFacetWhere2, promotionFacetJoin, quantityOneFacetJoin)

        Me.sdsTipologie.SelectCommand = CatalogBrandFacetSql.BuildTipologieCommand(brandFacetWhere2, promotionFacetJoin, quantityOneFacetJoin)
        Me.sdsGruppo.SelectCommand = CatalogBrandFacetSql.BuildGruppiCommand(brandFacetWhere2, promotionFacetJoin, quantityOneFacetJoin)
        Me.sdsSottogruppo.SelectCommand = CatalogBrandFacetSql.BuildSottogruppiCommand(brandFacetWhere2, promotionFacetJoin, quantityOneFacetJoin)

        ' SITE-CATALOG-FACET-CACHE-1A: a facet on the fast path (CatalogBrandFacetSql.IsCacheableCommand) gets only the parameters its
        ' SQL uses and stays 120 s in the ASP.NET cache (key = connection + SQL + parameters); every other facet gets all the parameters
        ' as before (the search id query reuses them) and is not cached. Reached only with a valid price context (exits above).
        For Each facetSource As SqlDataSource In New SqlDataSource() {Me.sdsMarche, Me.sdsTipologie, Me.sdsGruppo, Me.sdsSottogruppo}
            If CatalogFacetCacheEnabled() AndAlso CatalogBrandFacetSql.IsCacheableCommand(facetSource.SelectCommand) Then
                CopyUsedParams(Me.sdsArticoli.SelectParameters, facetSource)
                facetSource.EnableCaching = True
                facetSource.CacheDuration = CatalogBrandFacetSql.CacheSeconds
                facetSource.CacheExpirationPolicy = DataSourceCacheExpiry.Absolute
            Else
                CopyParams(Me.sdsArticoli.SelectParameters, facetSource.SelectParameters)
            End If
        Next

        If ShouldDeferCatalogSideFilters() Then
            If filtritagliaecolore IsNot Nothing Then filtritagliaecolore.Visible = False
        Else
            Dim conn As New MySqlConnection
            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            Try
                conn.Open()
                showFilters(conn, catalogTagliaCandidateSql, catalogColoreCandidateSql)
            Finally
                conn.Close()
            End Try
        End If

        Dim sdsArticoliToShow = Me.sdsArticoli.SelectCommand.Replace("'", """").ToUpper
    End Sub

    Private Shared Function BuildCatalogRowRankSql() As String
        ' Same positive-TC/default priority as the catalog's recently viewed rows.
        ' Rank complete matching rows; never aggregate a price or stock from another variant.
        Return " ROW_NUMBER() OVER (PARTITION BY vsuperarticoli.id ORDER BY" &
               " CASE WHEN COALESCE(vsuperarticoli.TCid,0)>0 THEN 0 ELSE 1 END," &
               " COALESCE(vsuperarticoli.TCid,-1),COALESCE(vsuperarticoli.ArticoliListiniId,0)," &
               " COALESCE(vsuperarticoli.OfferteDettagliId,0)) AS CatalogRowRank"
    End Function

    ' TAGLIE-COLORI-SITO-1A: con taglie e colori l'elenco mostra per prima una variante con almeno un pezzo netto, poi le varianti
    ' esaurite, poi la riga senza variante. Con taglie e colori spenti il criterio di sempre, senza modifiche.
    Private Function CatalogVariantRankSql(ByVal rankSql As String, ByVal tableName As String) As String
        If Not IsTcEnabled() Then Return rankSql
        Return rankSql.Replace("CASE WHEN COALESCE(" & tableName & ".TCid,0)>0 THEN 0 ELSE 1 END",
                               "CASE WHEN COALESCE(" & tableName & ".TCid,0)<=0 THEN 2 WHEN ROUND(COALESCE(" & tableName & ".Giacenza,0)-COALESCE(" &
                               tableName & ".Impegnata,0),5)>=1 THEN 0 ELSE 1 END")
    End Function

    ' CATALOG-SEARCH-FACET-COUNT-1A: condizione della ricerca dei risultati (colonne di vsuperarticoli, il FROM), usata anche per
    ' gli id dei filtri (catalogSearchIdsSql). Solo testo: i parametri qLike, qExact e qt/qtLike/qtPrefix<i> li aggiunge chi la chiama.
    ' DescrizioneHTML resta solo nel punteggio. Vedi Tools/Test-CatalogSearchFacetCount.ps1 (testo uguale a prima, carattere per carattere).
    Private Shared Function BuildCatalogSearchWhere(ByVal tokenCount As Integer) As String
        Dim sb As New StringBuilder()
        sb.Append(" AND (")
        sb.Append("LOWER(COALESCE(Codice,'')) LIKE ?qLike ")
        sb.Append("OR LOWER(COALESCE(Ean,'')) LIKE ?qLike ")
        sb.Append("OR LOWER(COALESCE(Descrizione1,'')) LIKE ?qLike ")
        sb.Append("OR LOWER(COALESCE(Descrizione2,'')) LIKE ?qLike ")
        sb.Append("OR LOWER(COALESCE(DescrizioneLunga,'')) LIKE ?qLike ")
        sb.Append("OR LOWER(COALESCE(MarcheDescrizione,'')) LIKE ?qLike ")
        sb.Append("OR LOWER(CONCAT(' ',COALESCE(MarcheDescrizione,''),' ',COALESCE(Descrizione1,''))) LIKE CONCAT('% ',?qExact,'%') ")
        sb.Append("OR LOWER(CONCAT(COALESCE(MarcheDescrizione,''),' ',COALESCE(Descrizione1,''))) LIKE ?qLike ")
        sb.Append("OR LOWER(CONCAT(COALESCE(MarcheDescrizione,''),' ',COALESCE(Descrizione2,''))) LIKE ?qLike ")
        For i As Integer = 0 To tokenCount - 1
            Dim tokenName As String = "qt" & i.ToString()
            Dim tokenLikeName As String = "qtLike" & i.ToString()
            Dim tokenPrefixName As String = "qtPrefix" & i.ToString()
            sb.Append("OR LOWER(Codice)=?").Append(tokenName).Append(" ")
            sb.Append("OR LOWER(Ean)=?").Append(tokenName).Append(" ")
            sb.Append("OR LOWER(Codice) LIKE ?").Append(tokenPrefixName).Append(" ")
            sb.Append("OR LOWER(Ean) LIKE ?").Append(tokenPrefixName).Append(" ")
            sb.Append("OR LOWER(Descrizione1) LIKE ?").Append(tokenLikeName).Append(" ")
            sb.Append("OR LOWER(Descrizione2) LIKE ?").Append(tokenLikeName).Append(" ")
            sb.Append("OR LOWER(DescrizioneLunga) LIKE ?").Append(tokenLikeName).Append(" ")
            sb.Append("OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''),' ',IFNULL(Descrizione1,''))) LIKE ?").Append(tokenLikeName).Append(" ")
            sb.Append("OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''),' ',IFNULL(Descrizione2,''))) LIKE ?").Append(tokenLikeName).Append(" ")
            sb.Append("OR LOWER(CONCAT(IFNULL(SettoriDescrizione,''),' ',IFNULL(CategorieDescrizione,''),' ',IFNULL(TipologieDescrizione,''),' ',IFNULL(GruppiDescrizione,''),' ',IFNULL(SottogruppiDescrizione,''))) LIKE ?").Append(tokenLikeName).Append(" ")
        Next
        sb.Append(")")
        Return sb.ToString()
    End Function

    ' CATALOG-SEARCH-MATCH-1A: condizione "tutte le parole": la frase intera di BuildCatalogSearchWhere(0) OR (gruppo1 AND gruppo2 ...),
    ' dentro la stessa parentesi esterna. Un gruppo = una parola con le sue forme (KeepStoreSearchHeadRank.WordForms), ognuna sugli stessi
    ' campi di un token di oggi. Meno di due parole: stringa vuota (resta la condizione di sempre). Valori solo come parametri (bind).
    Private Shared Function BuildCatalogAllWordsWhere(ByVal words As List(Of String), ByVal bind As Func(Of String, String, String)) As String
        If words Is Nothing OrElse words.Count < 2 Then Return String.Empty
        Dim groups As New List(Of String)()
        For g As Integer = 0 To words.Count - 1
            Dim forms As New List(Of String)()
            Dim forms0 As List(Of String) = KeepStoreSearchHeadRank.WordForms(words(g))
            For k As Integer = 0 To forms0.Count - 1
                Dim form As String = forms0(k)
                Dim n As String = "qw" & g.ToString(CultureInfo.InvariantCulture) & "_" & k.ToString(CultureInfo.InvariantCulture)
                Dim eq As String = bind(n & "e", form)
                Dim prefix As String = bind(n & "p", KeepStoreSearchHeadRank.EscapeLike(form) & "%")
                Dim likeTerm As String = bind(n & "f", "%" & KeepStoreSearchHeadRank.EscapeLike(form) & "%")
                forms.Add("LOWER(Codice)=" & eq & " OR LOWER(Ean)=" & eq & " OR LOWER(Codice) LIKE " & prefix & " OR LOWER(Ean) LIKE " & prefix &
                          " OR LOWER(Descrizione1) LIKE " & likeTerm & " OR LOWER(Descrizione2) LIKE " & likeTerm & " OR LOWER(DescrizioneLunga) LIKE " & likeTerm &
                          " OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''),' ',IFNULL(Descrizione1,''))) LIKE " & likeTerm &
                          " OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''),' ',IFNULL(Descrizione2,''))) LIKE " & likeTerm &
                          " OR LOWER(CONCAT(IFNULL(SettoriDescrizione,''),' ',IFNULL(CategorieDescrizione,''),' ',IFNULL(TipologieDescrizione,''),' ',IFNULL(GruppiDescrizione,''),' ',IFNULL(SottogruppiDescrizione,''))) LIKE " & likeTerm)
            Next
            If forms.Count = 0 Then Return String.Empty
            groups.Add("(" & String.Join(" OR ", forms) & ")")
        Next
        Dim phraseWhere As String = BuildCatalogSearchWhere(0)
        Return phraseWhere.Substring(0, phraseWhere.Length - 1) & "OR (" & String.Join(" AND ", groups) & "))"
    End Function

    ' CATALOG-SEARCH-MATCH-1A: id della condizione "tutte le parole" con i parametri gia aggiunti (stessa lettura di CatalogSearchIdList).
    ' Nothing = errore (mai scambiato per zero risultati); lista vuota = zero accertato.
    Private Function ReadCatalogSearchIds(ByVal sql As String) As List(Of String)
        Try
            Dim ids As New List(Of String)()
            Dim values As System.Collections.Specialized.IOrderedDictionary = Me.sdsArticoli.SelectParameters.GetValues(HttpContext.Current, Me)
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                Using cmd As New MySqlCommand(sql, conn)
                    For Each parameter As System.Web.UI.WebControls.Parameter In Me.sdsArticoli.SelectParameters
                        cmd.Parameters.AddWithValue("?" & parameter.Name, values(parameter.Name))
                    Next
                    conn.Open()
                    Using reader As MySqlDataReader = cmd.ExecuteReader()
                        While reader.Read()
                            ids.Add(Convert.ToInt64(reader.GetValue(0), CultureInfo.InvariantCulture).ToString(CultureInfo.InvariantCulture))
                        End While
                    End Using
                End Using
            End Using
            Return ids
        Catch ex As Exception
            KeepStoreLog.Error("catalog-search-match", "Unable to load the ids of the all-words search. Error type: " & ex.GetType().Name & ".", Nothing, HttpContext.Current)
            Return Nothing
        End Try
    End Function

    Private Shared Function BuildCatalogListingSql(ByVal selectSql As String,
                                                   ByVal whereSql As String,
                                                   ByVal sortSql As String) As String
        ' Filters and the price list apply before choosing one coherent row per article.
        Return "SELECT catalog.* FROM (" & selectSql & " WHERE Nlistino=?NListino " & whereSql &
               ") catalog WHERE catalog.CatalogRowRank=1" & sortSql
    End Function

    Private Shared Function BuildCatalogArrivalsJoinSql() As String
        Return " LEFT JOIN (SELECT daily.articoliid," &
               " GROUP_CONCAT(daily.arrivi ORDER BY daily.dataArrivo SEPARATOR '</td></tr><tr style=""background-color:#00FFFF;""><td>') AS arrivi" &
               " FROM (SELECT articoliid,dataArrivo," &
               " CONCAT(DATE_FORMAT(dataArrivo, '%d/%m/%Y'),'</td><td>'," &
               " TRIM(TRAILING '.' FROM CAST(TRIM(TRAILING '0' FROM SUM(arrivi)) AS CHAR))) AS arrivi" &
               " FROM articoli_arrivi WHERE dataArrivo>NOW() AND arrivi>0 GROUP BY articoliid,dataArrivo) daily" &
               " GROUP BY daily.articoliid) arrivi ON arrivi.articoliid=vsuperarticoli.id"
    End Function

    Public Sub SetSelectedIndex(ByVal dl As DataList, ByVal val As Integer)
        Dim Index As Integer = -1
        Dim hl As HyperLink

        dl.SelectedIndex = 0

        For i As Integer = 0 To dl.Items.Count - 1
            hl = dl.Items(i).FindControl("HyperLink1")
            If hl.TabIndex = val Then
                Index = i
                Me.Title = Me.Title & " > " & hl.Text
            End If
        Next
    End Sub

    Protected Sub sdsArticoli_Selected(ByVal sender As Object, ByVal e As System.Web.UI.WebControls.SqlDataSourceStatusEventArgs) Handles sdsArticoli.Selected
        ' SITE-CATALOG-LIST-PAGING-1A: the paged SQL failed: no error page, DataBound binds the full SQL of before.
        If e IsNot Nothing AndAlso e.Exception IsNot Nothing AndAlso catalogListingPagedBound AndAlso Not catalogListingPagingDisabled Then
            e.ExceptionHandled = True
            catalogListingPagedFailed = True
            System.Diagnostics.Trace.TraceWarning("SITE-CATALOG-LIST-PAGING-1A: paged listing failed, full listing used")
            Exit Sub
        End If
        If e IsNot Nothing AndAlso e.Exception IsNot Nothing AndAlso (catalogPromotionActive OrElse catalogQuantityOnePriceRequired) Then
            e.ExceptionHandled = True
            If catalogQuantityOnePriceRequired Then
                FailCatalogQuantityOnePrices()
                Exit Sub
            End If
            catalogPromotionTechnicalError = True
            SetCatalogCountText(0, False)
            ShowPromotionCatalogMessage("Le offerte non sono temporaneamente disponibili. Riprova tra poco.")
            Exit Sub
        End If
        If e IsNot Nothing AndAlso e.AffectedRows >= 0 Then
            SetCatalogCountText(e.AffectedRows)
        End If
    End Sub

    Protected Sub sdsPromotionFacet_Selected(ByVal sender As Object,
                                             ByVal e As System.Web.UI.WebControls.SqlDataSourceStatusEventArgs) Handles sdsMarche.Selected,
                                                                                                                   sdsTipologie.Selected,
                                                                                                                   sdsGruppo.Selected,
                                                                                                                   sdsSottogruppo.Selected
        If e Is Nothing OrElse e.Exception Is Nothing OrElse Not (catalogPromotionActive OrElse catalogQuantityOnePriceRequired) Then Exit Sub

        e.ExceptionHandled = True
        If catalogQuantityOnePriceRequired Then
            FailCatalogQuantityOnePrices()
            Exit Sub
        End If
        catalogPromotionTechnicalError = True
        ShowPromotionCatalogMessage("Le offerte non sono temporaneamente disponibili. Riprova tra poco.")
    End Sub
    Function controlla_promo_articolo(ByVal cod_articolo As Integer, ByVal listino As Integer) As Integer
        Dim params As New Dictionary(Of String, Object)
        params.Add("@Listino", listino)
        params.Add("@CodArticolo", cod_articolo)
        Dim dr = ExecuteQueryGetDataReader("id", "vsuperarticoli",
                                           "where (ID=@CodArticolo AND NListino=@Listino) AND (OfferteDataInizio <= CURDATE() AND OfferteDataFine >= CURDATE()) AND InOfferta=1 ORDER BY PrezzoPromo DESC",
                                           params)
        If (dr.Count > 0) Then
            Return 1
        Else
            Return 0
        End If
    End Function
    ' *** LISTVIEW PreRender (UI adjustments) ***
    Protected Sub lvProdotti_PreRender(ByVal sender As Object, ByVal e As System.EventArgs)
        If Not EnsureCatalogPriceDisplayContext() Then Return
        ' SITE-CATALOG-LIST-PAGING-1A: degraded path (see lvProdotti_DataBound): bind again with the full SQL of before.
        If catalogListingPagedFailed AndAlso Not catalogListingPagingDisabled Then
            catalogListingPagingDisabled = True
            Me.lvProdotti.DataBind()
        End If
        ' Nascondo il bottone Wishlist se l'utente non è loggato
        Dim idUtente As Integer = 0
        If Session.Item("UtentiId") IsNot Nothing Then Integer.TryParse(Session.Item("UtentiId").ToString(), idUtente)
        For Each it As ListViewDataItem In Me.lvProdotti.Items
            Dim lbWishlist As LinkButton = TryCast(it.FindControl("LB_wishlist"), LinkButton)
            If lbWishlist IsNot Nothing AndAlso idUtente <= 0 Then lbWishlist.Visible = False

            ApplyMultiSelectCheckboxMicrocopy(it)
        Next

        ' Footer multi-selezione: con risultati completo; senza risultati solo il messaggio di "Aggiungi selezionati", se c'e
        ' (CATALOG-MULTISELECT-REST-1A; mai lblMultiSelectFeedback.Visible, che e False quando il pannello e nascosto).
        Dim hasItems As Boolean = (Me.lvProdotti.Items.Count > 0)
        If Me.ksMultiFooter IsNot Nothing Then Me.ksMultiFooter.Visible = (hasItems OrElse multiSelectFeedbackShown) AndAlso Not CatalogPricesReserved
        If Me.phMultiFooterIntro IsNot Nothing Then Me.phMultiFooterIntro.Visible = hasItems
        If Me.btnAggiungiSelezionati IsNot Nothing Then Me.btnAggiungiSelezionati.Visible = hasItems
        If catalogSideFiltersDeferred Then
            If hasItems Then
                BindDeferredCatalogSideFilters()
                ApplyDeferredCatalogSideFilterState()
            Else
                HideDeferredCatalogSideFilters()
            End If
        End If
        If Not hasItems Then BindCatalogEmptySearchState()

        If Me.dpProdotti IsNot Nothing AndAlso Me.dpProdotti.TotalRowCount >= 0 Then
            SetCatalogCountText(Me.dpProdotti.TotalRowCount)
            HideUselessSingleValueFacets(Me.dpProdotti.TotalRowCount)

            Dim pageIndex As Integer = GetCatalogPageIndex(Me.dpProdotti.PageSize)
            If Not hasItems AndAlso Me.dpProdotti.TotalRowCount > 0 AndAlso pageIndex > 0 Then
                Session("Articoli_PageIndex") = 0
                Dim resetPageUrl As String = BuildCatalogPageUrl(0)
                RedirectIfChanged(resetPageUrl, False)
            End If
        End If

        RenderCatalogPager(hasItems)
    End Sub

    Private Sub RenderCatalogPager(ByVal hasItems As Boolean)
        If Me.ksPagerWrap Is Nothing OrElse Me.litCatalogPager Is Nothing Then Exit Sub

        Me.ksPagerWrap.Visible = False
        Me.litCatalogPager.Text = String.Empty

        If Not hasItems OrElse Me.dpProdotti Is Nothing Then Exit Sub

        Dim pageSize As Integer = Me.dpProdotti.PageSize
        Dim totalRows As Integer = Me.dpProdotti.TotalRowCount
        If pageSize <= 0 OrElse totalRows <= 0 Then Exit Sub

        Dim totalPages As Integer = CInt(Math.Ceiling(CDbl(totalRows) / CDbl(pageSize)))
        If totalPages <= 1 Then Exit Sub

        Dim currentPageIndex As Integer = GetCatalogPageIndex(pageSize)
        If currentPageIndex < 0 Then currentPageIndex = 0
        If currentPageIndex >= totalPages Then currentPageIndex = totalPages - 1

        Dim builder As New StringBuilder()
        builder.Append("<nav class=""ks-catalog-pager"" aria-label=""Paginazione catalogo"">")
        builder.Append("<div class=""ks-catalog-pager__items"">")

        AppendCatalogPagerControl(builder,
                                  "ks-catalog-pager__first",
                                  "Prima pagina",
                                  "<span class=""ks-catalog-pager__symbol"" aria-hidden=""true"">&laquo;</span>",
                                  0,
                                  currentPageIndex = 0)
        AppendCatalogPagerControl(builder,
                                  "ks-catalog-pager__previous ks-catalog-pager__control--wide",
                                  "Pagina precedente",
                                  "<span class=""ks-catalog-pager__symbol"" aria-hidden=""true"">&lsaquo;</span><span>Precedente</span>",
                                  currentPageIndex - 1,
                                  currentPageIndex = 0)

        builder.Append("<span class=""ks-catalog-pager__summary"">Pagina ")
        builder.Append("<span class=""ks-catalog-pager__current"" aria-current=""page"">")
        builder.Append((currentPageIndex + 1).ToString())
        builder.Append("</span> di <span class=""ks-catalog-pager__total"">")
        builder.Append(totalPages.ToString())
        builder.Append("</span></span>")

        AppendCatalogPagerControl(builder,
                                  "ks-catalog-pager__next ks-catalog-pager__control--wide",
                                  "Pagina successiva",
                                  "<span>Prossimo</span><span class=""ks-catalog-pager__symbol"" aria-hidden=""true"">&rsaquo;</span>",
                                  currentPageIndex + 1,
                                  currentPageIndex = totalPages - 1)
        AppendCatalogPagerControl(builder,
                                  "ks-catalog-pager__last",
                                  "Ultima pagina",
                                  "<span class=""ks-catalog-pager__symbol"" aria-hidden=""true"">&raquo;</span>",
                                  totalPages - 1,
                                  currentPageIndex = totalPages - 1)

        builder.Append("</div></nav>")

        Me.litCatalogPager.Text = builder.ToString()
        Me.ksPagerWrap.Visible = True
    End Sub

    Private Sub AppendCatalogPagerControl(ByVal builder As StringBuilder,
                                          ByVal modifierClass As String,
                                          ByVal ariaLabel As String,
                                          ByVal contentHtml As String,
                                          ByVal targetPageIndex As Integer,
                                          ByVal disabled As Boolean)
        Dim cssClass As String = "ks-catalog-pager__control " & modifierClass
        Dim safeAriaLabel As String = HttpUtility.HtmlAttributeEncode(ariaLabel)

        If disabled Then
            builder.Append("<span class=""")
            builder.Append(cssClass)
            builder.Append(" is-disabled"" role=""link"" aria-disabled=""true"" aria-label=""")
            builder.Append(safeAriaLabel)
            builder.Append(""">")
            builder.Append(contentHtml)
            builder.Append("</span>")
            Exit Sub
        End If

        builder.Append("<a class=""")
        builder.Append(cssClass)
        builder.Append(""" href=""")
        builder.Append(HttpUtility.HtmlAttributeEncode(BuildCatalogPageUrl(targetPageIndex)))
        builder.Append(""" aria-label=""")
        builder.Append(safeAriaLabel)
        builder.Append(""">")
        builder.Append(contentHtml)
        builder.Append("</a>")
    End Sub

    Private Sub BindCatalogEmptySearchState()
        Dim queryPlaceholder As PlaceHolder = TryCast(FindControlRecursive(Me.lvProdotti, "phEmptySearchQuery"), PlaceHolder)
        Dim queryLiteral As Literal = TryCast(FindControlRecursive(Me.lvProdotti, "litEmptySearchQuery"), Literal)
        Dim linksLiteral As Literal = TryCast(FindControlRecursive(Me.lvProdotti, "litEmptySearchLinks"), Literal)

        If queryPlaceholder IsNot Nothing Then queryPlaceholder.Visible = CatalogEmptySearchHasQuery()
        If queryLiteral IsNot Nothing Then queryLiteral.Text = CatalogEmptySearchQueryText()
        If linksLiteral IsNot Nothing Then linksLiteral.Text = CatalogEmptySearchLinksHtml()
    End Sub

    Private Function ShouldDeferCatalogSideFilters() As Boolean
        Return Not String.IsNullOrWhiteSpace(Convert.ToString(Request.QueryString("q")))
    End Function

    Private Sub DeferCatalogSideFiltersForSearch()
        If Not ShouldDeferCatalogSideFilters() Then Exit Sub
        catalogSideFiltersDeferred = True
        catalogSideFiltersBound = False

        If ksFilters IsNot Nothing Then ksFilters.Visible = False
        If filtritagliaecolore IsNot Nothing Then filtritagliaecolore.Visible = False
    End Sub

    Private Sub BindDeferredCatalogSideFilters()
        If catalogSideFiltersBound Then Exit Sub
        catalogSideFiltersBound = True

        If ksFilters IsNot Nothing Then ksFilters.Visible = True
        If DataList1 IsNot Nothing Then DataList1.DataBind()
        If DataList2 IsNot Nothing Then DataList2.DataBind()
        If DataList3 IsNot Nothing Then DataList3.DataBind()
        If DataList4 IsNot Nothing Then DataList4.DataBind()

        Dim conn As New MySqlConnection
        Try
            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            conn.Open()
            showFilters(conn, catalogTagliaCandidateSql, catalogColoreCandidateSql)
        Finally
            If conn.State = ConnectionState.Open Then conn.Close()
            conn.Dispose()
        End Try
    End Sub

    Private Sub HideDeferredCatalogSideFilters()
        If ksFilters IsNot Nothing Then ksFilters.Visible = False
        If filtritagliaecolore IsNot Nothing Then filtritagliaecolore.Visible = False
    End Sub

    Private Function FindControlRecursive(ByVal root As Control, ByVal controlId As String) As Control
        If root Is Nothing OrElse String.IsNullOrEmpty(controlId) Then Return Nothing
        Dim direct As Control = root.FindControl(controlId)
        If direct IsNot Nothing Then Return direct

        For Each child As Control In root.Controls
            Dim found As Control = FindControlRecursive(child, controlId)
            If found IsNot Nothing Then Return found
        Next

        Return Nothing
    End Function

    Private Function IsProductCardDebugModeAllowed() As Boolean
        Try
            Dim context As System.Web.HttpContext = System.Web.HttpContext.Current
            If context Is Nothing OrElse context.Request Is Nothing Then Return False
            Return context.Request.IsLocal
        Catch
            Return False
        End Try
    End Function

    Private Function IsProductCardPreviewEnabled() As Boolean
        If Not IsProductCardDebugModeAllowed() Then Return False
        Return String.Equals(Convert.ToString(Request.QueryString("ksCardPreview")), "1", StringComparison.Ordinal)
    End Function

    Private Function IsProductCardPreviewRealEnabled() As Boolean
        If Not IsProductCardDebugModeAllowed() Then Return False
        Return String.Equals(Convert.ToString(Request.QueryString("ksCardPreviewReal")), "1", StringComparison.Ordinal)
    End Function

    Private Function IsProductCardReplaceOneEnabled() As Boolean
        If Not IsProductCardDebugModeAllowed() Then Return False
        Return String.Equals(Convert.ToString(Request.QueryString("ksCardReplaceOne")), "1", StringComparison.Ordinal)
    End Function

    Private Function IsProductCardReplaceAllEnabled() As Boolean
        If Not IsProductCardDebugModeAllowed() Then Return False
        Return String.Equals(Convert.ToString(Request.QueryString("ksCardReplaceAll")), "1", StringComparison.Ordinal)
    End Function

    Private Function IsProductCardFeatureEnabled() As Boolean
        Return UseNewCatalogProductCard
    End Function

    Private Function GetProductCardReplaceCount() As Integer
        If Not IsProductCardDebugModeAllowed() Then Return 0

        Dim rawCount As String = Convert.ToString(Request.QueryString("ksCardReplaceCount"))
        If Not String.IsNullOrEmpty(rawCount) Then
            Dim count As Integer
            If Integer.TryParse(rawCount, count) AndAlso count > 0 Then
                If count > ProductCardReplaceMaxCount Then Return ProductCardReplaceMaxCount
                Return count
            End If

            Return 0
        End If

        If IsProductCardReplaceOneEnabled() Then Return 1

        Return 0
    End Function

    Private Sub lvProdotti_ItemDataBound(ByVal sender As Object, ByVal e As ListViewItemEventArgs)
        Dim isPreview As Boolean = IsProductCardPreviewEnabled()
        Dim isRealPreview As Boolean = IsProductCardPreviewRealEnabled()
        Dim debugReplaceCount As Integer = If(isPreview OrElse isRealPreview, 0, GetProductCardReplaceCount())
        Dim isDebugReplace As Boolean = (IsProductCardReplaceAllEnabled() OrElse debugReplaceCount > 0)
        Dim isReplaceAll As Boolean = Not (isPreview OrElse isRealPreview) AndAlso (IsProductCardReplaceAllEnabled() OrElse (Not isDebugReplace AndAlso IsProductCardFeatureEnabled()))
        Dim replaceCount As Integer = If(isPreview OrElse isRealPreview OrElse isReplaceAll, 0, GetProductCardReplaceCount())
        Dim isReplaceEnabled As Boolean = (isReplaceAll OrElse replaceCount > 0)
        If Not (isPreview OrElse isRealPreview OrElse isReplaceEnabled) Then Exit Sub
        If (isPreview OrElse isRealPreview) AndAlso productCardPreviewRendered Then Exit Sub
        If Not isReplaceAll AndAlso isReplaceEnabled AndAlso productCardReplaceRenderedCount >= replaceCount Then Exit Sub
        If e Is Nothing OrElse e.Item Is Nothing Then Exit Sub
        If e.Item.ItemType <> ListViewItemType.DataItem Then Exit Sub

        Dim dataItem As ListViewDataItem = TryCast(e.Item, ListViewDataItem)
        If dataItem Is Nothing OrElse dataItem.DataItem Is Nothing Then Exit Sub
        If (isPreview OrElse isRealPreview) AndAlso Me.phProductCardPreview Is Nothing Then Exit Sub

        Dim model As ProductCardModel = BuildProductCardModel(dataItem.DataItem)
        Dim card As Public_ui_controls_ProductCard = TryCast(LoadControl("~/Public/ui/controls/ProductCard.ascx"), Public_ui_controls_ProductCard)
        If card Is Nothing Then Exit Sub

        card.ProductId = model.ProductId
        card.TCId = model.TCId
        card.ProductName = model.ProductName
        card.ProductCode = model.ProductCode
        card.ProductUrl = model.ProductUrl
        card.ImageUrl = model.ImageUrl
        card.HoverImageUrl = model.HoverImageUrl
        card.BrandName = model.BrandName
        card.CategoryName = model.CategoryName
        card.PriceText = model.PriceText
        card.OldPriceText = model.OldPriceText
        card.PriceStateClass = model.PriceStateClass
        card.BadgeText = model.BadgeText
        card.PromoSummaryHtml = model.PromoSummaryHtml
        card.IsOnSale = model.IsOnSale
        card.IsAvailable = model.IsAvailable
        card.AvailabilityText = model.AvailabilityText
        card.AvailabilityHtml = model.AvailabilityHtml
        card.CartUrl = model.CartUrl
        card.WishlistUrl = model.WishlistUrl
        card.QuickViewTarget = model.QuickViewTarget
        card.CompareTarget = model.CompareTarget
        card.DescriptionText = model.DescriptionText
        card.AvailabilityCss = model.AvailabilityCss
        card.IsRefurbished = model.IsRefurbished
        card.RefurbishedText = model.RefurbishedText
        card.ShowQuickActions = model.ShowQuickActions
        card.ShowWishlist = model.ShowWishlist
        card.ShowCompare = model.ShowCompare
        card.ShowQuickView = model.ShowQuickView
        card.ShowAddToCart = model.ShowAddToCart
        card.Purchasable = model.Purchasable
        card.ChooseVariant = model.ChooseVariant
        card.LoginUrl = model.LoginUrl
        card.ShowMultiSelect = model.ShowMultiSelect
        card.QuantityText = model.QuantityText
        Dim cartQty As Decimal = GetCatalogCartQuantity(model.ProductId, model.TCId)
        If cartQty > 0D Then card.QuantityText = FormatCatalogCartQuantity(cartQty)
        ApplyCatalogMultiSelectPostedState(card, dataItem)
        card.ExistingCartQuantity = cartQty
        card.ActionDataAttributes = model.ActionDataAttributes
        card.IsDemoMode = Not isRealPreview
        ApplyMultiSelectCheckboxMicrocopy(card)
        ApplyCatalogCartQuantityState(card, model.ProductId, model.TCId, cartQty)

        If isPreview OrElse isRealPreview Then
            Me.phProductCardPreview.Controls.Add(card)
            Me.phProductCardPreview.Visible = True
            productCardPreviewRendered = True
        ElseIf isReplaceEnabled Then
            Dim replacement As PlaceHolder = TryCast(dataItem.FindControl("phReplacementProductCard"), PlaceHolder)
            Dim inlineCard As PlaceHolder = TryCast(dataItem.FindControl("phInlineProductCard"), PlaceHolder)
            If replacement Is Nothing OrElse inlineCard Is Nothing Then Exit Sub

            card.IsDemoMode = False
            card.EnableLegacyServerControls = True
            replacement.Controls.Add(card)
            inlineCard.Visible = False
            productCardReplaceRenderedCount += 1
            ' Barra delle vendite: solo schede con un'offerta attiva e a livello di articolo (venduti per articolo, disponibilita della riga).
            If model.IsOnSale AndAlso model.IsArticleLevelRow AndAlso model.ProductId > 0 AndAlso model.Availability IsNot Nothing Then
                catalogSalesCandidates.Add(New CatalogSalesCandidate() With {.Card = card, .ArticleId = model.ProductId, .Availability = model.Availability, .ProductName = model.ProductName})
            End If
        End If
    End Sub

    ' Ogni legame della lista riparte da una raccolta vuota (la lista puo legarsi piu volte nella stessa richiesta).
    Protected Sub lvProdotti_DataBinding(ByVal sender As Object, ByVal e As EventArgs)
        catalogSalesCandidates.Clear()
    End Sub

    Protected Sub lvProdotti_DataBound(ByVal sender As Object, ByVal e As EventArgs)
        ' SITE-CATALOG-LIST-PAGING-1A: paged SQL failed, or a bound card without data (window did not match): the cards are
        ' never shown; lvProdotti_PreRender binds the full SQL of before (a DataBind from here does not select again).
        If catalogListingPagedFailed AndAlso Not catalogListingPagingDisabled Then Return
        If catalogListingPagedBound AndAlso Not catalogListingPagingDisabled Then
            For Each item As ListViewDataItem In Me.lvProdotti.Items
                Dim row As System.Data.DataRowView = TryCast(item.DataItem, System.Data.DataRowView)
                If row IsNot Nothing AndAlso IsDBNull(row("id")) Then
                    System.Diagnostics.Trace.TraceWarning("SITE-CATALOG-LIST-PAGING-1A: listing window mismatch, full listing used")
                    catalogListingPagedFailed = True
                    Return
                End If
            Next
        End If
        ApplyCatalogSalesProgress()
    End Sub

    ' UNA lettura per legame, solo per le schede in offerta ancora nella pagina. Nessuna scheda, promozioni in errore o lettura
    ' fallita: nessuna barra, la pagina resta com'e.
    Private Sub ApplyCatalogSalesProgress()
        Try
            If catalogSalesCandidates.Count = 0 OrElse catalogPromotionTechnicalError Then Exit Sub
            If Not EnsureCatalogPriceDisplayContext() Then Exit Sub
            Dim ids As New List(Of Integer)()
            For Each candidate As CatalogSalesCandidate In catalogSalesCandidates
                If candidate.Card IsNot Nothing AndAlso candidate.Card.Parent IsNot Nothing Then ids.Add(candidate.ArticleId)
            Next
            If ids.Count = 0 Then Exit Sub
            Dim sold As Dictionary(Of Integer, Decimal) = StorefrontSoldUnitsReader.Load(
                ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString,
                _priceDisplayContext.CompanyId, ids, HttpContext.Current)
            If sold.Count = 0 Then Exit Sub
            For Each candidate As CatalogSalesCandidate In catalogSalesCandidates
                Dim units As Decimal = 0D
                If candidate.Card Is Nothing OrElse candidate.Card.Parent Is Nothing Then Continue For
                If Not sold.TryGetValue(candidate.ArticleId, units) OrElse units <= 0D Then Continue For
                candidate.Card.SalesProgressHtml = StorefrontSoldUnits.RenderCompact(units, Math.Max(0D, candidate.Availability.AvailableQty), candidate.Availability.DisplayMode = 2, candidate.ProductName)
            Next
        Finally
            catalogSalesCandidates.Clear()
        End Try
    End Sub

    Private Sub ApplyMultiSelectCheckboxMicrocopy(ByVal root As Control)
        Dim cbMultiSelect As CheckBox = TryCast(FindControlRecursive(root, "CheckBox_SelezioneMultipla"), CheckBox)
        If cbMultiSelect Is Nothing Then Exit Sub

        cbMultiSelect.Text = "Seleziona"
        cbMultiSelect.TextAlign = TextAlign.Right
        cbMultiSelect.ToolTip = "Seleziona prodotto per acquisto multiplo"
    End Sub

    Private Sub ApplyCatalogCartQuantityState(ByVal root As Control, ByVal articleId As Integer, ByVal tcId As Integer, Optional ByVal knownQty As Decimal = -1D)
        If root Is Nothing Then Exit Sub

        Dim qty As Decimal = knownQty
        If qty < 0D Then qty = GetCatalogCartQuantity(articleId, tcId)
        If qty <= 0D Then Exit Sub

        Dim qtyBox As TextBox = TryCast(FindControlRecursive(root, "tbQuantita"), TextBox)
        If qtyBox Is Nothing Then Exit Sub

        Dim qtyText As String = FormatCatalogCartQuantity(qty)
        Dim label As String = "Nel carrello: " & qtyText
        Dim productCard As Public_ui_controls_ProductCard = TryCast(root, Public_ui_controls_ProductCard)
        If productCard IsNot Nothing Then
            productCard.CardStateCssClass = AddCatalogCssClass(productCard.CardStateCssClass, "ks-card-in-cart")
            productCard.LegacyQuantityStateCssClass = AddCatalogCssClass(productCard.LegacyQuantityStateCssClass, "ks-cart-qty-present")
            productCard.LegacyQuantityStateText = label
        End If

        qtyBox.Text = qtyText
        qtyBox.CssClass = AddCatalogCssClass(qtyBox.CssClass, "ks-cart-qty-input-present")
        qtyBox.ToolTip = label
        qtyBox.Attributes("aria-label") = "Quantita da aggiungere. " & label
        qtyBox.Attributes("data-ks-existing-cart-qty") = qtyText

        Dim wrapper As HtmlGenericControl = TryCast(qtyBox.Parent, HtmlGenericControl)
        If wrapper Is Nothing Then Exit Sub

        wrapper.Attributes("class") = AddCatalogCssClass(wrapper.Attributes("class"), "ks-cart-qty-present")
        wrapper.Attributes("title") = label
        wrapper.Attributes("aria-label") = label
    End Sub

    ' CLICK SU ICONA "CARRELLO" PER SINGOLO ARTICOLO
    Protected Sub ImageButton1_Click(ByVal sender As Object, ByVal e As System.Web.UI.ImageClickEventArgs)
        Dim img As ImageButton = TryCast(sender, ImageButton)
        If img Is Nothing Then Exit Sub

        Dim item As ListViewDataItem = TryCast(img.NamingContainer, ListViewDataItem)
        If item Is Nothing Then Exit Sub

        AddToCartFromItem(item)
    End Sub
    Protected Sub LB_AddToCart_Click(ByVal sender As Object, ByVal e As System.EventArgs)
        Dim lb As LinkButton = TryCast(sender, LinkButton)
        If lb Is Nothing Then Exit Sub

        Dim item As ListViewDataItem = TryCast(lb.NamingContainer, ListViewDataItem)
        If item Is Nothing Then Exit Sub

        AddToCartFromItem(item)
    End Sub

    Private Sub AddToCartFromItem(ByVal item As ListViewDataItem)
        If item Is Nothing Then Exit Sub

        ' Listino corrente (default 1)
        Dim listino As Integer = 1
        Dim rawListino As String = Convert.ToString(Session("Listino"))
        Dim tmpListino As Integer
        If Integer.TryParse(rawListino, tmpListino) AndAlso tmpListino > 0 Then
            listino = tmpListino
        End If

        ' 1) ID ARTICOLO (usando gli helper)
        Dim idVal As Integer = GetArticoloIdFromContainer(item)
        If idVal <= 0 Then
            ' Non riesco a capire che articolo sia, torno semplicemente alla lista
            Response.Redirect("articoli.aspx")
            Return
        End If

        ' 2) QUANTITÀ
        Dim tcIdVal As Integer = GetTCIdFromContainer(item)

        Dim qta As Integer = GetQuantityToAddFromContainer(item, idVal, tcIdVal)
        If qta = 0 Then
            Dim existingQty As Integer = GetExistingCatalogCartQuantityAsInteger(idVal, tcIdVal)
            Dim itemLabel As String = If(existingQty = 1, " pezzo.", " pezzi.")
            ShowMultiSelectFeedback("Nel carrello sono già presenti " & existingQty.ToString(System.Globalization.CultureInfo.GetCultureInfo("it-IT")) & itemLabel)
            Return
        End If

        ' 5) CONTROLLO SETTORE
        If controlla_abilitazione_settore(idVal) = 1 Then
            ' Preparo le variabili che legge aggiungi.aspx.vb
            Session("Carrello_ArticoloId") = idVal.ToString()
            Session("Carrello_TCId") = tcIdVal.ToString()
            Session("Carrello_Quantita") = qta.ToString()
            Session("Carrello_Pagina") = Request.RawUrl
            Session("Carrello_SelezioneMultipla") = Nothing

            Dim requestId As String = EnsureCatalogCartRequestId()
            If Not RegisterCatalogCartIntent(requestId, "catalog-single") Then Return
            Dim payload As String = CartMutationIdempotencyService.BuildSessionPayload(Session)
            If Not BeginCatalogCartIntent(requestId, "catalog-single", payload) Then Return

            Dim result As CartStandardMutationResult = CartMutationService.AddStandardProductForCurrentOwner(
                HttpContext.Current, idVal, tcIdVal, qta)
            If result Is Nothing OrElse Not result.Succeeded Then
                CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)
                ShowMultiSelectFeedback("Il prodotto non è stato aggiunto. Verifica disponibilità e prezzo.")
                Return
            End If

            CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)
            StoreCatalogCartFeedback(1, result.ProductName, result.ArticleId, result.TCId)
            ClearCatalogCartMutationSession()
            EndCatalogPageAfterCartRedirect()
        Else
            Response.Redirect("settore_disabilitato.aspx")
        End If
    End Sub

    Protected Sub DataList1_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles DataList1.PreRender
        ApplyFacetSection(Me.DataList1, Me.facetGruppi, Me.litFacetStateGr, "gr", "Gruppi")
    End Sub

    Protected Sub DataList2_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles DataList2.PreRender
        ApplyFacetSection(Me.DataList2, Me.facetMarche, Me.litFacetStateMr, "mr", "Marche")
    End Sub

    Protected Sub DataList3_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles DataList3.PreRender
        ApplyFacetSection(Me.DataList3, Me.facetTipologie, Me.litFacetStateTp, "tp", "tipologie")
    End Sub

    Protected Sub DataList4_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles DataList4.PreRender
        ApplyFacetSection(Me.DataList4, Me.facetSottogruppi, Me.litFacetStateSg, "sg", "SottoGruppi")
    End Sub

    ' Un riquadro dei filtri: visibile solo con voci, poi apertura, classe e titolo (ApplyFacetState). Lo chiamano i PreRender
    ' degli elenchi e, con la ricerca, ApplyDeferredCatalogSideFilterState: li' i PreRender non girano (SITE-PERF-2C2).
    ' "tipologie" resta minuscolo: e' il nome che LookupCatalogDescriptions riconosce per le etichette.
    Private Sub ApplyFacetSection(ByVal list As DataList, ByVal section As HtmlGenericControl, ByVal stateLiteral As Literal, ByVal key As String, ByVal tableName As String)
        If list Is Nothing OrElse section Is Nothing Then Exit Sub
        Dim count As Integer = list.Items.Count
        list.Visible = (count > 0)
        section.Visible = (count > 0)
        ApplyFacetState(section, stateLiteral, key, tableName, count)
    End Sub

    ' Ricerca (q): i filtri laterali si legano in lvProdotti_PreRender, quando il PreRender ha gia superato ksFilters invisibile.
    ' Qui si fa quello che i PreRender saltati avrebbero fatto: stato dei quattro riquadri e registrazione di «Solo disponibili»
    ' (CheckBox.OnPreRender la registra per il postback; senza, togliere la spunta non arriva al server).
    Private Sub ApplyDeferredCatalogSideFilterState()
        ApplyFacetSection(Me.DataList1, Me.facetGruppi, Me.litFacetStateGr, "gr", "Gruppi")
        ApplyFacetSection(Me.DataList2, Me.facetMarche, Me.litFacetStateMr, "mr", "Marche")
        ApplyFacetSection(Me.DataList3, Me.facetTipologie, Me.litFacetStateTp, "tp", "tipologie")
        ApplyFacetSection(Me.DataList4, Me.facetSottogruppi, Me.litFacetStateSg, "sg", "SottoGruppi")
        If CheckBox_Disponibile IsNot Nothing AndAlso CheckBox_Disponibile.Visible AndAlso CheckBox_Disponibile.Enabled Then
            Page.RegisterRequiresPostBack(CheckBox_Disponibile)
        End If
    End Sub

    ' CATALOG-LIST-UX-2A (richiesta del PO 04/12/2026): menu laterale piu leggibile. Le sezioni a elenco sono <details> scritte dal
    ' server (aperte se hanno una scelta, un genitore evidenziato, sono Marche/Tipologie o sono corte), il titolo ha il numero delle
    ' scelte e, a sezione chiusa, i loro nomi; la tipologia del gruppo scelto e il gruppo del sottogruppo scelto restano in evidenza
    ' (percorso della scelta, voluto dal PO); un nome ripetuto nello stesso elenco mostra accanto il suo genitore.
    Private Const FacetShortListLimit As Integer = 8
    Private Const FacetParentLookupLimit As Integer = 50
    Private facetParentIds As Dictionary(Of String, HashSet(Of Integer))
    Private ReadOnly facetChosenLabels As New Dictionary(Of String, Dictionary(Of Integer, String))(StringComparer.Ordinal)

    Private Sub ApplyFacetState(ByVal section As HtmlGenericControl, ByVal stateLiteral As Literal, ByVal key As String, ByVal tableName As String, ByVal itemCount As Integer)
        If section Is Nothing OrElse stateLiteral Is Nothing Then Exit Sub

        Dim chosen As List(Of Integer) = FacetIdsFromQuery(key)
        Dim labels As Dictionary(Of Integer, String) = CachedFacetLabels(key, tableName)
        Dim names As New List(Of String)()
        For Each id As Integer In chosen
            If labels IsNot Nothing AndAlso labels.ContainsKey(id) Then names.Add(labels(id))
        Next

        Dim hasParent As Boolean = False
        If key = "tp" OrElse key = "gr" Then
            EnsureFacetParents()
            hasParent = facetParentIds(key).Count > 0
        End If

        Dim isOpen As Boolean = chosen.Count > 0 OrElse hasParent OrElse key = "mr" OrElse key = "tp" OrElse itemCount <= FacetShortListLimit
        If isOpen Then section.Attributes("open") = "open" Else section.Attributes.Remove("open")

        Dim css As String = Convert.ToString(section.Attributes("class"))
        If chosen.Count > 0 AndAlso Not (" " & css & " ").Contains(" ks-facet-active ") Then section.Attributes("class") = (css & " ks-facet-active").Trim()
        section.Attributes("data-ks-server-active") = If(chosen.Count > 0, "1", "0")

        Dim countText As String = If(chosen.Count > 0, "(" & chosen.Count.ToString(CultureInfo.InvariantCulture) & ")", String.Empty)
        Dim chosenText As String = If(names.Count > 0, ThemeManager.CompactText("Scelti: " & String.Join(", ", names.ToArray()), 120), String.Empty)
        stateLiteral.Text =
            "<span class='ks-facet-count' data-ks-facet-count data-ks-server='" & HttpUtility.HtmlAttributeEncode(countText) & "'" & If(countText = "", " hidden", "") & ">" &
            HttpUtility.HtmlEncode(countText) & "</span>" &
            "<span class='ks-facet-chosen' data-ks-facet-chosen data-ks-server='" & HttpUtility.HtmlAttributeEncode(chosenText) & "'" & If(chosenText = "", " hidden", "") & ">" &
            HttpUtility.HtmlEncode(chosenText) & "</span>"
    End Sub

    Protected Function FacetContextHtml(ByVal dataItem As Object) As String
        Dim drv As DataRowView = TryCast(dataItem, DataRowView)
        If drv Is Nothing OrElse Not drv.Row.Table.Columns.Contains("OmonimiNumero") OrElse Not drv.Row.Table.Columns.Contains("ContestoDescrizione") Then Return String.Empty

        Dim omonimi As Long = 0
        Long.TryParse(Convert.ToString(drv("OmonimiNumero"), CultureInfo.InvariantCulture), omonimi)
        Dim contesto As String = Convert.ToString(drv("ContestoDescrizione")).Trim()
        If omonimi < 2 OrElse contesto = "" Then Return String.Empty
        Return "<em class='ks-filter-context'>" & HttpUtility.HtmlEncode(contesto) & "</em>"
    End Function

    Protected Function FacetParentCss(ByVal key As String, ByVal dataItem As Object) As String
        Return If(IsFacetParent(key, dataItem), " ks-filter-parent", String.Empty)
    End Function

    Protected Function FacetParentNote(ByVal key As String, ByVal dataItem As Object) As String
        Return If(IsFacetParent(key, dataItem), "<span class='visually-hidden'> (contiene la tua scelta)</span>", String.Empty)
    End Function

    Private Function IsFacetParent(ByVal key As String, ByVal dataItem As Object) As Boolean
        If key <> "tp" AndAlso key <> "gr" Then Return False
        If ThemeManager.CatalogFilterSelected(key, dataItem) Then Return False

        Dim id As Integer = 0
        If Not Integer.TryParse(ThemeManager.CatalogFilterId(key, dataItem), id) OrElse id <= 0 Then Return False
        EnsureFacetParents()
        Return facetParentIds(key).Contains(id)
    End Function

    ' CATALOG-FILTERS-LAYOUT-1A: una sezione con una sola voce che vale tutti i risultati non restringe nulla e non si mostra.
    ' Si decide qui, dopo il totale dell'elenco prodotti (nei PreRender dei facet, sulle pagine di reparto, non c'e ancora).
    ' Numero conta articoli distinti e il totale conta le righe (piu righe con le varianti): Numero >= totale vale solo se la
    ' voce c'e in ogni risultato. Mai una voce scelta o un genitore evidenziato; le Varianti restano (tendine senza conteggi).
    Private ReadOnly facetFirstNumero As New Dictionary(Of String, Integer)(StringComparer.Ordinal)

    Protected Sub FacetList_ItemDataBound(ByVal sender As Object, ByVal e As DataListItemEventArgs) Handles DataList1.ItemDataBound, DataList2.ItemDataBound, DataList3.ItemDataBound, DataList4.ItemDataBound
        If e.Item Is Nothing OrElse e.Item.ItemIndex <> 0 Then Exit Sub
        Dim list As DataList = TryCast(sender, DataList)
        Dim drv As DataRowView = TryCast(e.Item.DataItem, DataRowView)
        If list Is Nothing OrElse drv Is Nothing OrElse Not drv.Row.Table.Columns.Contains("Numero") Then Exit Sub
        Dim numero As Integer
        If Integer.TryParse(Convert.ToString(drv("Numero"), CultureInfo.InvariantCulture), NumberStyles.Integer, CultureInfo.InvariantCulture, numero) Then
            facetFirstNumero(list.ID) = numero
        End If
    End Sub

    Private Sub HideUselessSingleValueFacets(ByVal total As Integer)
        If total <= 0 OrElse catalogPromotionTechnicalError OrElse catalogQuantityOnePriceFailed Then Exit Sub
        HideUselessSingleValueFacet(Me.DataList2, Me.facetMarche, "mr", total)
        HideUselessSingleValueFacet(Me.DataList3, Me.facetTipologie, "tp", total)
        HideUselessSingleValueFacet(Me.DataList1, Me.facetGruppi, "gr", total)
        HideUselessSingleValueFacet(Me.DataList4, Me.facetSottogruppi, "sg", total)
    End Sub

    Private Sub HideUselessSingleValueFacet(ByVal list As DataList, ByVal section As HtmlGenericControl, ByVal key As String, ByVal total As Integer)
        If list Is Nothing OrElse section Is Nothing OrElse Not section.Visible OrElse list.Items.Count <> 1 Then Exit Sub
        If FacetIdsFromQuery(key).Count > 0 Then Exit Sub
        If key = "tp" OrElse key = "gr" Then
            EnsureFacetParents()
            If facetParentIds(key).Count > 0 Then Exit Sub
        End If
        Dim numero As Integer
        If Not facetFirstNumero.TryGetValue(list.ID, numero) OrElse numero < total Then Exit Sub
        section.Visible = False
    End Sub

    Private Sub EnsureFacetParents()
        If facetParentIds IsNot Nothing Then Exit Sub
        facetParentIds = New Dictionary(Of String, HashSet(Of Integer))(StringComparer.Ordinal)
        facetParentIds("tp") = New HashSet(Of Integer)()
        facetParentIds("gr") = New HashSet(Of Integer)()

        Dim parentGroups As List(Of Integer) = LookupCatalogParentIds("SottoGruppi", FacetIdsFromQuery("sg"))
        For Each id As Integer In parentGroups
            facetParentIds("gr").Add(id)
        Next

        Dim groups As List(Of Integer) = FacetIdsFromQuery("gr")
        For Each id As Integer In parentGroups
            If Not groups.Contains(id) Then groups.Add(id)
        Next
        For Each id As Integer In LookupCatalogParentIds("Gruppi", groups)
            facetParentIds("tp").Add(id)
        Next
    End Sub

    Private Function FacetIdsFromQuery(ByVal key As String) As List(Of Integer)
        Dim result As New List(Of Integer)()
        For Each rawId As String In SafeIdListFromQuery(key).Split(","c)
            Dim id As Integer = 0
            If Integer.TryParse(rawId, id) AndAlso id > 0 AndAlso Not result.Contains(id) Then result.Add(id)
            If result.Count >= FacetParentLookupLimit Then Exit For
        Next
        Return result
    End Function

    Private Function CachedFacetLabels(ByVal key As String, ByVal tableName As String) As Dictionary(Of Integer, String)
        Dim labels As Dictionary(Of Integer, String) = Nothing
        If facetChosenLabels.TryGetValue(key, labels) Then Return labels
        labels = LookupCatalogDescriptions(tableName, SafeIdListFromQuery(key))
        facetChosenLabels(key) = labels
        Return labels
    End Function

    Private Function LookupCatalogParentIds(ByVal tableName As String, ByVal ids As List(Of Integer)) As List(Of Integer)
        Dim result As New List(Of Integer)()
        If ids Is Nothing OrElse ids.Count = 0 Then Return result

        Dim safeTable As String
        Select Case tableName
            Case "Gruppi"
                safeTable = "Gruppi"
            Case "SottoGruppi"
                safeTable = "SottoGruppi"
            Case Else
                Return result
        End Select

        Dim placeholders As New List(Of String)()
        Dim params As New Dictionary(Of String, Object)()
        For i As Integer = 0 To Math.Min(ids.Count, FacetParentLookupLimit) - 1
            Dim pName As String = "@pid" & i.ToString(CultureInfo.InvariantCulture)
            placeholders.Add(pName)
            params.Add(pName, ids(i))
        Next

        Try
            For Each row As Dictionary(Of String, Object) In ExecuteQueryGetDataReader("IdPadre", safeTable, "WHERE id IN (" & String.Join(",", placeholders.ToArray()) & ")", params)
                Dim parentId As Integer = 0
                If row.ContainsKey("IdPadre") Then Integer.TryParse(Convert.ToString(row("IdPadre"), CultureInfo.InvariantCulture), parentId)
                If parentId > 0 AndAlso Not result.Contains(parentId) Then result.Add(parentId)
            Next
        Catch
            ' Evidenziare il genitore non deve mai bloccare il catalogo.
        End Try
        Return result
    End Function

    Protected Sub rPromo_ItemDataBound(ByVal sender As Object, ByVal e As System.Web.UI.WebControls.RepeaterItemEventArgs)
        ' Rimane qui per compatibilità, ma con il nuovo markup non viene più usato.
        ' Se in futuro ripristini il repeater delle promo, questa logica andrà riallineata al layout.
    End Sub

    Protected Sub Selezione_Multipla_Click(ByVal sender As Object, ByVal e As System.Web.UI.ImageClickEventArgs)
        ProcessSelezioneMultipla()
    End Sub

    Protected Sub Selezione_Multipla_Button_Click(ByVal sender As Object, ByVal e As EventArgs)
        ProcessSelezioneMultipla()
    End Sub

    Private Sub ProcessSelezioneMultipla()
        CaptureCatalogMultiSelectState()
        Dim listaArticoli As New ArrayList()
        Dim batchItems As New List(Of CartStandardBatchMutationRequest)()
        Dim selectedCount As Integer = 0
        Dim invalidSelection As Boolean = False

        ' Listino corrente (default 1)
        Dim listino As Integer = 1
        Dim rawListino As String = Convert.ToString(Session("Listino"))
        Dim tmpList As Integer
        If Integer.TryParse(rawListino, tmpList) AndAlso tmpList > 0 Then
            listino = tmpList
        End If

        For Each it As ListViewDataItem In Me.lvProdotti.Items
            Dim temp_check As CheckBox = TryCast(it.FindControl("CheckBox_SelezioneMultipla"), CheckBox)
            Dim isSelected As Boolean = (temp_check IsNot Nothing AndAlso (temp_check.Checked OrElse IsPostedCheckboxChecked(temp_check, it)))
            If temp_check Is Nothing Then
                Dim replacementCard As Public_ui_controls_ProductCard = FindReplacementProductCard(it)
                isSelected = (replacementCard IsNot Nothing AndAlso replacementCard.SelectedForMultiAdd)
            End If

            If isSelected Then
                selectedCount += 1

                Dim idVal As Integer = GetArticoloIdFromContainer(it)
                If idVal <= 0 Then
                    invalidSelection = True
                    Continue For
                End If

                ' Controllo settore per ogni articolo selezionato
                If controlla_abilitazione_settore(idVal) <> 1 Then
                    Response.Redirect("settore_disabilitato.aspx")
                    Return
                End If

                Dim tcIdVal As Integer = GetTCIdFromContainer(it)
                Dim qta As Integer = 0
                If Not TryGetQuantityToAddFromContainer(it, idVal, tcIdVal, qta) Then
                    invalidSelection = True
                    Continue For
                End If
                If qta = 0 Then Continue For
                If qta < -9999 OrElse qta > 9999 Then
                    invalidSelection = True
                    Continue For
                End If
                listaArticoli.Add(String.Format(System.Globalization.CultureInfo.InvariantCulture, "{0},{1},{2}", idVal, tcIdVal, qta))
                batchItems.Add(New CartStandardBatchMutationRequest With {
                    .ArticleId = idVal,
                    .RequestedTCId = tcIdVal,
                    .QuantityDelta = Convert.ToDecimal(qta, System.Globalization.CultureInfo.InvariantCulture)
                })
            End If
        Next

        If invalidSelection OrElse selectedCount > CartMutationIdempotencyService.MaxStandardBatchItems Then
            ShowMultiSelectFeedback("La selezione contiene dati non validi o troppi prodotti.")
            Return
        End If

        If listaArticoli.Count = 0 Then
            If selectedCount > 0 Then
                ShowMultiSelectFeedback("Le quantità indicate sono già presenti nel carrello.")
            Else
                ShowMultiSelectFeedback("Seleziona almeno un prodotto prima di aggiungerlo al carrello.")
            End If
            Return
        End If

        ' Per compatibilità, imposto anche i campi "singolo" con il primo articolo
        Dim first As String = listaArticoli(0).ToString()
        Dim parts() As String = first.Split(","c)
        If parts.Length >= 3 Then
            Session("Carrello_ArticoloId") = parts(0)
            Session("Carrello_TCId") = parts(1)
            Session("Carrello_Quantita") = parts(2)
        End If

        Dim normalizedItems As List(Of CartStandardBatchMutationRequest) = Nothing
        Dim payload As String = String.Empty
        If Not CartMutationIdempotencyService.TryNormalizeStandardBatchItems(
            batchItems, CartMutationIdempotencyService.MaxStandardBatchItems, normalizedItems, payload) Then
            ShowMultiSelectFeedback("La selezione non contiene modifiche valide per il carrello.")
            Return
        End If
        Session("Carrello_SelezioneMultipla") = listaArticoli
        Session("Carrello_Pagina") = Request.RawUrl
        Dim requestId As String = EnsureCatalogCartRequestId()
        If Not RegisterCatalogCartIntent(requestId, "catalog-multi", payload) Then Return
        If Not BeginCatalogCartIntent(requestId, "catalog-multi", payload) Then Return

        Dim batchResult As CartStandardBatchMutationResult =
            CartMutationService.AddStandardProductsBatchForCurrentOwner(HttpContext.Current, batchItems)
        If batchResult Is Nothing OrElse Not batchResult.Succeeded OrElse batchResult.Items.Count = 0 Then
            ' CATALOG-MULTISELECT-KEEP-1A, come cart_add.aspx: Commercial e StockInsufficient arrivano solo dopo un rollback
            ' confermato (o prima della transazione). L'intento abbandonato si dimentica, cosi un nuovo invio della stessa pagina
            ' con un contenuto diverso non finisce in Collision. Altrimenti l'esito e ignoto: intento indeterminato e nessun
            ' ripristino della selezione.
            If batchResult IsNot Nothing AndAlso Not batchResult.Succeeded AndAlso
               batchResult.Items IsNot Nothing AndAlso batchResult.Items.Count = 0 AndAlso
               (batchResult.FailureKind = CartMutationFailureKind.Commercial OrElse
                batchResult.FailureKind = CartMutationFailureKind.StockInsufficient) Then
                CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)
                CartMutationIdempotencyService.ForgetAbandonedIntent(HttpContext.Current, requestId)
                ShowMultiSelectFeedback(If(batchResult.FailureKind = CartMutationFailureKind.StockInsufficient,
                                           "Disponibilità insufficiente per la quantità richiesta. I prodotti selezionati non sono stati aggiunti.",
                                           "I prodotti selezionati non sono stati aggiunti. Verifica disponibilità e prezzo."))
            Else
                CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)
                catalogMultiSelectPosted = Nothing
                ShowMultiSelectFeedback("Non è stato possibile confermare l'aggiornamento. Aggiorna il carrello e riprova.")
            End If
            Return
        End If

        CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)
        StoreCatalogBatchFeedback(batchResult)
        ClearCatalogCartMutationSession()
        EndCatalogPageAfterCartRedirect()
    End Sub

    ' CATALOG-MULTISELECT-KEEP-1A: fotografia della selezione inviata, letta come la legge l'aggiunta (stesse funzioni per articolo,
    ' TCId, spunta e quantita), prima di ogni uscita. Righe senza articolo o senza nulla di inviato restano fuori.
    Private Sub CaptureCatalogMultiSelectState()
        Dim rows As New Dictionary(Of String, CatalogMultiSelectPostedRow)(StringComparer.Ordinal)
        For Each it As ListViewDataItem In Me.lvProdotti.Items
            Dim articleId As Integer = GetArticoloIdFromContainer(it)
            If articleId <= 0 Then Continue For
            Dim key As String = BuildCatalogMultiSelectKey(articleId, GetTCIdFromContainer(it))
            If rows.ContainsKey(key) Then Continue For
            Dim checkBox As CheckBox = TryCast(it.FindControl("CheckBox_SelezioneMultipla"), CheckBox)
            Dim selected As Boolean = (checkBox IsNot Nothing AndAlso (checkBox.Checked OrElse IsPostedCheckboxChecked(checkBox, it)))
            Dim quantityBox As TextBox = TryCast(it.FindControl("tbQuantita"), TextBox)
            Dim rawQuantity As String = Nothing
            If quantityBox IsNot Nothing Then rawQuantity = GetPostedListViewControlValue(quantityBox, it, "tbQuantita")
            If rawQuantity Is Nothing AndAlso Not selected Then Continue For
            rows(key) = New CatalogMultiSelectPostedRow With {
                .Selected = selected,
                .QuantityText = If(rawQuantity Is Nothing, Nothing,
                                   NormalizeCartQuantity(rawQuantity, 1, 9999).ToString(CultureInfo.InvariantCulture))
            }
        Next
        catalogMultiSelectPosted = rows
    End Sub

    Private Shared Function BuildCatalogMultiSelectKey(ByVal articleId As Integer, ByVal tcId As Integer) As String
        Return articleId.ToString(CultureInfo.InvariantCulture) & "|" &
               If(tcId > 0, tcId, -1).ToString(CultureInfo.InvariantCulture)
    End Function

    ' Nel legame della scheda, dopo la quantita del carrello: la chiave viene dall'elemento appena legato (hfID/hfTCId in linea,
    ' come nel POST), non dal modello della scheda (con le promozioni il modello usa PromotionTCId).
    Private Sub ApplyCatalogMultiSelectPostedState(ByVal card As Public_ui_controls_ProductCard, ByVal dataItem As ListViewDataItem)
        If catalogMultiSelectPosted Is Nothing OrElse card Is Nothing OrElse dataItem Is Nothing Then Return
        Dim articleId As Integer = GetArticoloIdFromContainer(dataItem)
        If articleId <= 0 Then Return
        Dim posted As CatalogMultiSelectPostedRow = Nothing
        If Not catalogMultiSelectPosted.TryGetValue(BuildCatalogMultiSelectKey(articleId, GetTCIdFromContainer(dataItem)), posted) Then Return
        card.LegacyQuantityOverride = posted.QuantityText
        card.LegacyMultiSelectChecked = posted.Selected
    End Sub

    ' SITE-PERF-2C3: dopo un'aggiunta riuscita la risposta e solo il redirect alla stessa pagina. Con la pagina invisibile ASP.NET
    ' salta PreRender e Render di pagina, master e controlli: nessuna query del catalogo, nessun HTML nel 302, e il master non
    ' consuma il messaggio del carrello (BindCartFeedback), che compare nel GET dopo il redirect. LoadComplete (CaricaArticoli)
    ' e PreRenderComplete escono da soli. Solo sul successo, dopo CompleteIntent: gli errori restano sulla pagina.
    Private Sub EndCatalogPageAfterCartRedirect()
        catalogCartRedirected = True
        Me.Visible = False
        Response.Redirect(Request.RawUrl, False)
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    ' SITE-PERF-2C3: messaggio di «Aggiungi selezionati». Un solo articolo: nome e tipo come cart_add.aspx (aumento, riduzione,
    ' uguale). Piu articoli: «N prodotti aggiunti» solo se TUTTI aumentano; con una riduzione nessun messaggio (niente testo falso).
    Private Sub StoreCatalogBatchFeedback(ByVal batchResult As CartStandardBatchMutationResult)
        If batchResult Is Nothing OrElse batchResult.Items Is Nothing OrElse batchResult.Items.Count = 0 Then Return
        If batchResult.Items.Count = 1 Then
            Dim item As CartStandardMutationResult = batchResult.Items(0)
            If item Is Nothing Then Return
            StoreCatalogCartFeedback(1, item.ProductName, item.ArticleId, item.TCId)
            If item.Quantity < item.PreviousQuantity Then
                Session("ks_cart_feedback_kind") = "updated"
            ElseIf item.Quantity = item.PreviousQuantity Then
                Session("ks_cart_feedback_kind") = "unchanged"
            End If
            Return
        End If
        For Each item As CartStandardMutationResult In batchResult.Items
            If item Is Nothing OrElse item.Quantity <= item.PreviousQuantity Then Return
        Next
        StoreCatalogCartFeedback(batchResult.Items.Count, String.Empty, 0, -1)
    End Sub

    Private Function EnsureCatalogCartRequestId() As String
        Dim normalized As String = String.Empty
        If Not CartMutationIdempotencyService.NormalizeRequestId(hfCartMutationRequestId.Value, normalized) Then
            normalized = Guid.NewGuid().ToString("N")
            hfCartMutationRequestId.Value = normalized
        End If
        Return normalized
    End Function

    Private Function RegisterCatalogCartIntent(ByVal requestId As String,
                                               ByVal operationType As String,
                                               Optional ByVal canonicalPayload As String = Nothing) As Boolean
        Dim payload As String = If(String.IsNullOrWhiteSpace(canonicalPayload),
                                   CartMutationIdempotencyService.BuildSessionPayload(Session),
                                   canonicalPayload)
        Dim decision As CartMutationIntentDecision = CartMutationIdempotencyService.RegisterIntent(
            HttpContext.Current, requestId, operationType, payload)
        Select Case decision
            Case CartMutationIntentDecision.Accepted, CartMutationIntentDecision.Pending
                Return True
            Case CartMutationIntentDecision.Completed
                catalogMultiSelectPosted = Nothing
                ShowMultiSelectFeedback("Carrello già aggiornato.")
            Case CartMutationIntentDecision.Collision
                Try
                    KeepStoreLog.Info("articoli.aspx", "Richiesta carrello rifiutata per collisione idempotente.", HttpContext.Current)
                Catch
                End Try
                ShowMultiSelectFeedback("Non è stato possibile aggiornare il carrello. Riprova.")
            Case Else
                ShowMultiSelectFeedback("Non è stato possibile aggiornare il carrello. Riprova.")
        End Select
        Return False
    End Function

    Private Function BeginCatalogCartIntent(ByVal requestId As String,
                                            ByVal operationType As String,
                                            ByVal payload As String) As Boolean
        Dim decision As CartMutationIntentDecision = CartMutationIdempotencyService.BeginIntent(
            HttpContext.Current, requestId, operationType, payload)
        If decision = CartMutationIntentDecision.Completed Then
            catalogMultiSelectPosted = Nothing
            ShowMultiSelectFeedback("Carrello già aggiornato.")
            Return False
        End If
        If decision <> CartMutationIntentDecision.Accepted Then
            ShowMultiSelectFeedback(If(decision = CartMutationIntentDecision.Processing OrElse decision = CartMutationIntentDecision.CapacityExceeded,
                                       "Aggiornamento carrello in corso. Riprova tra poco.",
                                       "Non è stato possibile aggiornare il carrello. Riprova."))
            Return False
        End If
        Return True
    End Function

    Private Sub StoreCatalogCartFeedback(ByVal count As Integer,
                                         ByVal productName As String,
                                         ByVal articleId As Integer,
                                         ByVal tcId As Integer)
        Session("ks_cart_feedback_kind") = If(count = 1, "single", "multi")
        Session("ks_cart_feedback_product_name") = If(productName, String.Empty)
        Session("ks_cart_feedback_article_id") = articleId
        Session("ks_cart_feedback_tcid") = If(tcId > 0, tcId, -1)
        Session("ks_cart_feedback_count") = count
        Session("ks_cart_feedback_created_utc") = DateTime.UtcNow.ToString("o", System.Globalization.CultureInfo.InvariantCulture)
    End Sub

    Private Sub ClearCatalogCartMutationSession()
        Session("Carrello_ArticoloId") = Nothing
        Session("Carrello_TCId") = Nothing
        Session("Carrello_Quantita") = Nothing
        Session("Carrello_SelezioneMultipla") = Nothing
        Session("ProdottoGratis") = Nothing
    End Sub

    Private Sub ShowMultiSelectFeedback(ByVal message As String)
        If Me.lblMultiSelectFeedback IsNot Nothing Then
            Me.lblMultiSelectFeedback.Text = Server.HtmlEncode(Convert.ToString(message))
            Me.lblMultiSelectFeedback.Visible = True
            multiSelectFeedbackShown = True
        End If
    End Sub

    Private Function IsPostedCheckboxChecked(ByVal checkBox As CheckBox, ByVal item As ListViewDataItem) As Boolean
        Return GetPostedListViewControlValue(checkBox, item, "CheckBox_SelezioneMultipla") IsNot Nothing
    End Function

    ' ============================
    ' HELPER PER LETTURA DATI DAL ROW
    ' ============================
    Private Function FindReplacementProductCard(ByVal container As Control) As Public_ui_controls_ProductCard
        If container Is Nothing Then Return Nothing

        Dim replacement As PlaceHolder = TryCast(container.FindControl("phReplacementProductCard"), PlaceHolder)
        If replacement Is Nothing Then Return Nothing

        Return FindProductCardControl(replacement)
    End Function

    Private Function FindProductCardControl(ByVal container As Control) As Public_ui_controls_ProductCard
        If container Is Nothing Then Return Nothing

        Dim card As Public_ui_controls_ProductCard = TryCast(container, Public_ui_controls_ProductCard)
        If card IsNot Nothing Then Return card

        For Each child As Control In container.Controls
            card = FindProductCardControl(child)
            If card IsNot Nothing Then Return card
        Next

        Return Nothing
    End Function

    Private Function GetArticoloIdFromContainer(ByVal container As Control) As Integer
        Dim idVal As Integer = 0

        Dim lblId As Label = TryCast(container.FindControl("lblID"), Label)
        Dim lblId2 As Label = TryCast(container.FindControl("ID"), Label)
        Dim tbId As TextBox = TryCast(container.FindControl("tbID"), TextBox)
        Dim hfId As HiddenField = TryCast(container.FindControl("hfID"), HiddenField)
        Dim hfIdArt As HiddenField = TryCast(container.FindControl("hfIdArticolo"), HiddenField)

        If lblId IsNot Nothing Then
            Integer.TryParse(lblId.Text, idVal)
        ElseIf lblId2 IsNot Nothing Then
            Integer.TryParse(lblId2.Text, idVal)
        ElseIf tbId IsNot Nothing Then
            Integer.TryParse(tbId.Text, idVal)
        ElseIf hfId IsNot Nothing Then
            Integer.TryParse(hfId.Value, idVal)
        ElseIf hfIdArt IsNot Nothing Then
            Integer.TryParse(hfIdArt.Value, idVal)
        End If

        If idVal <= 0 Then
            Dim replacementCard As Public_ui_controls_ProductCard = FindReplacementProductCard(container)
            If replacementCard IsNot Nothing AndAlso replacementCard.LegacyProductId > 0 Then
                idVal = replacementCard.LegacyProductId
            End If
        End If

        Return idVal
    End Function

    Private Function GetQuantitaFromContainer(ByVal container As Control) As Integer
        Dim qtaBox As TextBox = TryCast(container.FindControl("tbQuantita"), TextBox)
        If qtaBox IsNot Nothing Then
            Dim postedValue As String = GetPostedListViewControlValue(qtaBox, TryCast(container, ListViewDataItem), "tbQuantita")
            Dim rawQta As String = If(postedValue IsNot Nothing, postedValue, qtaBox.Text)
            Dim qta As Integer = NormalizeCartQuantity(rawQta, 1, 9999)
            qtaBox.Text = qta.ToString()
            Return qta
        End If

        Dim replacementCard As Public_ui_controls_ProductCard = FindReplacementProductCard(container)
        If replacementCard IsNot Nothing Then
            Return NormalizeCartQuantity(replacementCard.LegacyQuantityText, 1, 9999)
        End If

        Return 1
    End Function

    Private Function GetQuantityToAddFromContainer(ByVal container As Control,
                                                   ByVal articleId As Integer,
                                                   ByVal tcId As Integer) As Integer
        Dim desiredQty As Integer = GetQuantitaFromContainer(container)
        Dim existingQty As Integer = GetExistingCatalogCartQuantityAsInteger(articleId, tcId)
        If existingQty <= 0 Then Return desiredQty
        Return desiredQty - existingQty
    End Function

    Private Function TryGetQuantityToAddFromContainer(ByVal container As Control,
                                                      ByVal articleId As Integer,
                                                      ByVal tcId As Integer,
                                                      ByRef quantityDelta As Integer) As Boolean
        quantityDelta = 0
        Dim rawQuantity As String = String.Empty
        Dim quantityBox As TextBox = TryCast(container.FindControl("tbQuantita"), TextBox)
        If quantityBox IsNot Nothing Then
            Dim postedValue As String = GetPostedListViewControlValue(
                quantityBox, TryCast(container, ListViewDataItem), "tbQuantita")
            rawQuantity = If(postedValue IsNot Nothing, postedValue, quantityBox.Text)
        Else
            Dim replacementCard As Public_ui_controls_ProductCard = FindReplacementProductCard(container)
            rawQuantity = If(replacementCard IsNot Nothing, replacementCard.LegacyQuantityText, "1")
        End If

        Dim desiredQty As Integer = 0
        If Not Integer.TryParse(Convert.ToString(rawQuantity), NumberStyles.Integer,
                                CultureInfo.InvariantCulture, desiredQty) OrElse
           desiredQty <= 0 OrElse desiredQty > 9999 Then Return False
        If quantityBox IsNot Nothing Then quantityBox.Text = desiredQty.ToString(CultureInfo.InvariantCulture)

        Dim existingQty As Integer = GetExistingCatalogCartQuantityAsInteger(articleId, tcId)
        quantityDelta = If(existingQty <= 0, desiredQty, desiredQty - existingQty)

        Return quantityDelta >= -9999 AndAlso quantityDelta <= 9999
    End Function

    Private Function GetExistingCatalogCartQuantityAsInteger(ByVal articleId As Integer, ByVal tcId As Integer) As Integer
        Dim qty As Decimal = GetCatalogCartQuantity(articleId, tcId)
        If qty <= 0D Then Return 0

        Dim roundedQty As Integer = Convert.ToInt32(Math.Ceiling(qty))
        If roundedQty < 0 Then Return 0
        If roundedQty > 9999 Then Return 9999
        Return roundedQty
    End Function

    Private Function GetPostedListViewControlValue(ByVal control As Control, ByVal item As ListViewDataItem, ByVal controlId As String) As String
        If control Is Nothing OrElse Request Is Nothing OrElse Request.Form Is Nothing Then Return Nothing

        Dim directValue As String = Request.Form(control.UniqueID)
        If directValue IsNot Nothing Then Return directValue

        If item Is Nothing OrElse String.IsNullOrEmpty(controlId) Then Return Nothing

        Dim itemToken As String = "$lvProdotti$ctrl" & item.DisplayIndex.ToString() & "$"
        Dim controlSuffix As String = "$" & controlId
        For Each key As String In Request.Form.AllKeys
            If key IsNot Nothing AndAlso
                key.IndexOf(itemToken, StringComparison.OrdinalIgnoreCase) >= 0 AndAlso
                key.EndsWith(controlSuffix, StringComparison.OrdinalIgnoreCase) Then
                Return Request.Form(key)
            End If
        Next

        Return Nothing
    End Function

    Private Function NormalizeCartQuantity(ByVal rawValue As String, ByVal fallbackValue As Integer, ByVal maxValue As Integer) As Integer
        Dim qta As Integer = fallbackValue
        If Not Integer.TryParse(Convert.ToString(rawValue), qta) Then
            qta = fallbackValue
        End If

        If qta <= 0 Then qta = fallbackValue
        If qta > maxValue Then qta = maxValue

        Return qta
    End Function

    Private Function GetTCIdFromContainer(ByVal container As Control) As Integer
        Dim tcIdVal As Integer = -1
        Dim lblTC As Label = TryCast(container.FindControl("lblTCId"), Label)
        Dim hfTC As HiddenField = TryCast(container.FindControl("hfTCId"), HiddenField)

        If lblTC IsNot Nothing Then
            Integer.TryParse(lblTC.Text, tcIdVal)
        ElseIf hfTC IsNot Nothing Then
            Integer.TryParse(hfTC.Value, tcIdVal)
        End If

        If tcIdVal <= 0 Then
            Dim replacementCard As Public_ui_controls_ProductCard = FindReplacementProductCard(container)
            If replacementCard IsNot Nothing AndAlso replacementCard.LegacyTCId > 0 Then
                tcIdVal = replacementCard.LegacyTCId
            End If
        End If

        If tcIdVal <= 0 Then tcIdVal = -1

        Return tcIdVal
    End Function

    Public Function spedito_gratis(ByVal idArticolo As Integer, ByVal listino As Integer) As Integer
        Dim params As New Dictionary(Of String, Object)
        params.Add("@Listino", listino)
        params.Add("@IdArticolo", idArticolo)
        Dim dr = ExecuteQueryGetDataReader("SpedizioneGratis_Listini, SpedizioneGratis_Data_Inizio, SpedizioneGratis_Data_Fine, id",
                                           "articoli",
                                           "where (SpedizioneGratis_Listini LIKE CONCAT('%',@Listino, ';%')) AND (id = @IdArticolo) AND (SpedizioneGratis_Data_Inizio <= CURDATE()) AND (SpedizioneGratis_Data_Fine >= CURDATE())",
                                           params)
        If (dr.Count > 0) Then
            Return 1
        Else
            Return 0
        End If
    End Function

    Protected Sub BT_Aggiungi_wishlist_Click(ByVal sender As Object, ByVal e As System.EventArgs)
        Dim ctrl As Control = TryCast(sender, Control)
        If ctrl Is Nothing Then Return

        Dim item As ListViewDataItem = TryCast(ctrl.NamingContainer, ListViewDataItem)
        If item Is Nothing Then Return

        Dim idVal As Integer = GetArticoloIdFromContainer(item)
        Dim tcIdVal As Integer = GetTCIdFromContainer(item)

        Dim idUtente As Integer = 0
        Integer.TryParse(Convert.ToString(Session.Item("UtentiId")), idUtente)

        If idUtente <= 0 OrElse idVal <= 0 Then
            ' Utente non loggato o ID articolo non valido: non faccio nulla
            Return
        End If

        Dim paramsSelect As New Dictionary(Of String, Object)
        paramsSelect.Add("@IdArticolo", idVal)
        paramsSelect.Add("@TcId", tcIdVal)
        paramsSelect.Add("@IdUtente", idUtente)

        Dim dr = ExecuteQueryGetDataReader("id", "wishlist",
                                           "where (id_articolo=@IdArticolo) AND (TCid=@TcId) AND (id_utente=@IdUtente)",
                                           paramsSelect)

        If (dr.Count <= 0) Then
            Dim paramsProcedure As New Dictionary(Of String, String)
            paramsProcedure.Add("?pIdUtente", idUtente.ToString())
            paramsProcedure.Add("?pIdArticolo", idVal.ToString())
            paramsProcedure.Add("?pTCid", tcIdVal.ToString())
            ExecuteStoredProcedure(paramsProcedure, "NewElement_Wishlist")
        End If
    End Sub

    Function controlla_abilitazione_settore(ByVal idArticolo As Integer) As Integer
        Dim params As New Dictionary(Of String, Object)
        params.Add("@VsuperarticoliId", idArticolo)
        Dim dr = ExecuteQueryGetDataReader("*", "vsuperarticoli",
                                           "INNER JOIN settori ON settori.id=vsuperarticoli.SettoriId WHERE (vsuperarticoli.id=@VsuperarticoliId) AND (settori.Abilitato=1)",
                                           params)
        If (dr.Count > 0) Then
            Return 1
        Else
            Return 0
        End If
    End Function

    Protected Sub CheckBoxMr_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs)
        CheckBoxFilter_CheckedChanged(sender, e, "mr")
    End Sub

    Protected Sub CheckBoxSg_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs)
        CheckBoxFilter_CheckedChanged(sender, e, "sg")
    End Sub

    Protected Sub CheckBoxTp_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs)
        CheckBoxFilter_CheckedChanged(sender, e, "tp")
    End Sub

    Protected Sub CheckBoxGr_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs)
        CheckBoxFilter_CheckedChanged(sender, e, "gr")
    End Sub

    Protected Sub CheckBoxFilter_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs, ByVal parName As String)
        Dim checkBox As CheckBox = sender
        Dim filterId As String = checkBox.Attributes("filterId")
        Dim queryString As String = Request.QueryString(parName)
        Dim parValue As String = String.Empty

        If checkBox.Checked = True Then
            If queryString <> String.Empty Then
                parValue = queryString & "|" & filterId
            Else
                parValue = filterId
            End If
        Else
            Dim ids As String() = queryString.Split("|"c)
            If ids.Length > 1 Then
                Dim filterIdArray As String() = filterId.Split("|"c)
                For Each id As String In ids
                    If Not Array.IndexOf(filterIdArray, id) >= 0 Then
                        parValue &= id & "|"
                    End If
                Next
                If parValue.Length > 0 Then
                    parValue = parValue.Substring(0, parValue.Length - 1)
                End If
            End If
        End If

        Dim newUrl As String = changeUrlGetParam(GetSafeReturnUrl(), parName, parValue)
        RedirectIfChanged(ThemeManager.CatalogResultsUrl(newUrl))
    End Sub

    Protected Sub Drop_Ordinamento_SelectedIndexChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles Drop_Ordinamento.SelectedIndexChanged
        Session("Articoli_PageIndex") = 0
        Dim newUrl As String = changeUrlDependingFromDropDownList(GetSafeReturnUrl(), Drop_Ordinamento, "ordinamento")
        RedirectIfChanged(ThemeManager.CatalogResultsUrl(newUrl))
    End Sub

    Protected Sub Drop_Righe_SelectedIndexChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles Drop_Righe.SelectedIndexChanged
        Dim pageSize As Integer = NormalizeCatalogPageSize(Drop_Righe.SelectedValue)
        Session("Articoli_PageIndex") = 0
        RedirectIfChanged(BuildCatalogPageUrl(0), False)
    End Sub

    Protected Sub Drop_Filtra_Taglia_SelectedIndexChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles Drop_Filtra_Taglia.SelectedIndexChanged
        Session("Articoli_PageIndex") = 0
        Dim newUrl As String = changeUrlDependingFromDropDownList(GetSafeReturnUrl(), Drop_Filtra_Taglia, "taglia")
        RedirectIfChanged(ThemeManager.CatalogResultsUrl(newUrl))
    End Sub

    Protected Sub Drop_Filtra_Colore_SelectedIndexChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles Drop_Filtra_Colore.SelectedIndexChanged
        Session("Articoli_PageIndex") = 0
        Dim newUrl As String = changeUrlDependingFromDropDownList(GetSafeReturnUrl(), Drop_Filtra_Colore, "colore")
        RedirectIfChanged(ThemeManager.CatalogResultsUrl(newUrl))
    End Sub

    Protected Sub CheckBox_Disponibile_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles CheckBox_Disponibile.CheckedChanged
        Session("Articoli_PageIndex") = 0
        Dim newUrl As String = changeUrlDependingFromCheckBox(GetSafeReturnUrl(), CheckBox_Disponibile, "disponibile", "1", "")
        RedirectIfChanged(ThemeManager.CatalogResultsUrl(newUrl))
    End Sub
    Sub changeCheckBoxDependingFromUrl(ByVal checkBox As CheckBox, ByVal parName As String, ByVal parValueIfChecked As String)
        If Request.QueryString(parName) = parValueIfChecked Then
            checkBox.Checked = True
        Else
            checkBox.Checked = False
        End If
    End Sub

    Private Sub InitializeCatalogControlsFromRequest()
        changeCheckBoxDependingFromUrl(CheckBox_Disponibile, "disponibile", "1")
        changeDropDownListDependingFromUrl(Drop_Ordinamento, "ordinamento")

        Dim pageSize As Integer = GetCatalogPageSize()
        SelectDropDownValueSafe(Drop_Righe, pageSize.ToString())
    End Sub

    Function changeUrlDependingFromCheckBox(ByVal url As String,
                                            ByVal checkBox As CheckBox,
                                            ByVal parName As String,
                                            ByVal parValueIfChecked As String,
                                            ByVal parValueIfNotChecked As String) As String
        Dim newUrl As String
        If checkBox.Checked = True Then
            newUrl = changeUrlGetParam(url, parName, parValueIfChecked)
        Else
            newUrl = changeUrlGetParam(url, parName, parValueIfNotChecked)
        End If
        Return newUrl
    End Function

    Sub changeDropDownListDependingFromUrl(ByVal dropDownList As DropDownList, ByVal parName As String)
        If dropDownList Is Nothing Then Exit Sub

        Dim raw As String = Convert.ToString(Request.QueryString(parName))
        If String.IsNullOrEmpty(raw) Then Exit Sub

        Dim value As String = raw
        Dim parts As String() = raw.Split("|"c)
        If parts.Length > 1 Then value = parts(1)

        SelectDropDownValueSafe(dropDownList, value)
    End Sub

    Function changeUrlDependingFromDropDownList(ByVal url As String,
                                                ByVal dropDownList As DropDownList,
                                                ByVal parName As String) As String
        If dropDownList Is Nothing OrElse String.IsNullOrEmpty(dropDownList.SelectedValue) Then
            Return changeUrlGetParam(url, parName, String.Empty)
        End If
        Return changeUrlGetParam(url, parName, dropDownList.SelectedIndex & "|" & dropDownList.SelectedValue)
    End Function

    Function changeUrlGetParam(ByVal url As String, ByVal parName As String, ByVal parValue As String) As String
        If String.IsNullOrEmpty(url) Then url = GetSafeReturnUrl()
        If String.IsNullOrEmpty(parName) Then Return url

        Dim anchor As String = String.Empty
        Dim hashIndex As Integer = url.IndexOf("#"c)
        If hashIndex >= 0 Then
            anchor = url.Substring(hashIndex)
            url = url.Substring(0, hashIndex)
        End If

        Dim baseUrl As String = url
        Dim rawQuery As String = String.Empty
        Dim queryIndex As Integer = url.IndexOf("?"c)
        If queryIndex >= 0 Then
            baseUrl = url.Substring(0, queryIndex)
            rawQuery = url.Substring(queryIndex + 1)
        End If

        Dim qs = HttpUtility.ParseQueryString(rawQuery)
        If String.IsNullOrEmpty(parValue) Then
            qs.Remove(parName)
        Else
            qs(parName) = parValue
        End If

        qs.Remove("page")
        If Not String.Equals(parName, "pg", StringComparison.OrdinalIgnoreCase) Then qs.Remove("pg")
        qs.Remove("p")
        qs.Remove("rimuovi")

        Dim newQuery As String = qs.ToString()
        If String.IsNullOrEmpty(newQuery) Then Return baseUrl & anchor
        Return baseUrl & "?" & newQuery & anchor
    End Function

    Private Sub SelectDropDownValueSafe(ByVal list As DropDownList, ByVal value As String)
        If list Is Nothing Then Exit Sub
        If value Is Nothing Then value = String.Empty

        Dim item As ListItem = list.Items.FindByValue(value)
        If item Is Nothing AndAlso value <> String.Empty Then
            item = list.Items.FindByValue(String.Empty)
        End If
        If item Is Nothing AndAlso list.Items.Count > 0 Then
            item = list.Items(0)
        End If

        If item IsNot Nothing Then
            list.ClearSelection()
            item.Selected = True
        End If
    End Sub

    Private Function GetSafeReturnUrl() As String
        If Request Is Nothing OrElse Request.Url Is Nothing Then Return "articoli.aspx"
        Return Request.Url.AbsoluteUri
    End Function

    Private Shared Function NormalizeCatalogPriceBound(ByVal raw As String) As String
        raw = If(raw, String.Empty).Trim()
        If raw.Length > 64 OrElse Not Regex.IsMatch(raw, "^[0-9]+(?:[.,][0-9]+)?$", RegexOptions.CultureInvariant) Then Return String.Empty
        Dim value As Decimal = 0D
        If Not Decimal.TryParse(raw.Replace(",", "."), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, value) OrElse value <= 0D Then Return String.Empty
        Return value.ToString("0.############################", CultureInfo.InvariantCulture)
    End Function

    Private Function ReadCatalogPriceBound(ByVal key As String) As String
        If CatalogPricesReserved Then Return String.Empty
        Dim values As String() = Request.QueryString.GetValues(key)
        If values Is Nothing OrElse values.Length <> 1 Then Return String.Empty
        Return NormalizeCatalogPriceBound(values(0))
    End Function

    Private Shared Function TryNormalizeCatalogPriceRange(ByVal rawMin As String, ByVal rawMax As String,
                                                          ByRef minimum As String, ByRef maximum As String,
                                                          ByRef errorText As String) As Boolean
        minimum = NormalizeCatalogPriceBound(rawMin)
        maximum = NormalizeCatalogPriceBound(rawMax)
        errorText = String.Empty
        If (Not String.IsNullOrWhiteSpace(rawMin) AndAlso minimum = "") OrElse
           (Not String.IsNullOrWhiteSpace(rawMax) AndAlso maximum = "") Then
            errorText = "Inserisci prezzi maggiori di zero, usando il punto o la virgola per i decimali."
            Return False
        End If
        If minimum <> "" AndAlso maximum <> "" AndAlso
           Decimal.Parse(minimum, CultureInfo.InvariantCulture) > Decimal.Parse(maximum, CultureInfo.InvariantCulture) Then
            errorText = "Il prezzo minimo non puo superare il prezzo massimo."
            Return False
        End If
        Return True
    End Function

    Protected Sub btnCatalogPriceApply_Click(ByVal sender As Object, ByVal e As EventArgs)
        If Not EnsureCatalogPriceDisplayContext() OrElse CatalogPricesReserved Then Return
        Dim minValues As String() = Request.Form.GetValues(txtCatalogPriceMin.UniqueID)
        Dim maxValues As String() = Request.Form.GetValues(txtCatalogPriceMax.UniqueID)
        Dim minimum As String = String.Empty
        Dim maximum As String = String.Empty
        Dim errorText As String = String.Empty
        If minValues Is Nothing OrElse minValues.Length <> 1 OrElse maxValues Is Nothing OrElse maxValues.Length <> 1 Then
            errorText = "Controlla i due limiti di prezzo e riprova."
        ElseIf TryNormalizeCatalogPriceRange(minValues(0), maxValues(0), minimum, maximum, errorText) Then
            txtCatalogPriceMin.Text = minimum
            txtCatalogPriceMax.Text = maximum
            RedirectIfChanged(ThemeManager.CatalogResultsUrl(BuildCatalogPriceRangeUrl(minimum, maximum)))
            Return
        End If

        ksCatalogPriceError.Visible = True
        litCatalogPriceError.Text = errorText
        txtCatalogPriceMin.Attributes("aria-invalid") = "true"
        txtCatalogPriceMax.Attributes("aria-invalid") = "true"
        txtCatalogPriceMin.Attributes("aria-describedby") = "ksCatalogPriceHint ksCatalogPriceError"
        txtCatalogPriceMax.Attributes("aria-describedby") = "ksCatalogPriceHint ksCatalogPriceError"
        ' Reuse the existing mobile drawer; keep the server validation visible.
        ClientScript.RegisterStartupScript(Me.GetType(), "catalog-price-error",
            "window.addEventListener('load',function(){if(window.matchMedia('(max-width:1199.98px)').matches){var trigger=document.getElementById('filterShop');if(trigger)trigger.click();}var error=document.getElementById('ksCatalogPriceError');if(error)error.focus();});", True)
    End Sub

    Private Function BuildCatalogPriceRangeUrl(ByVal minimum As String, ByVal maximum As String) As String
        Dim query = ParseUrlQuery(GetSafeReturnUrl())
        query.Remove("pmin")
        query.Remove("pmax")
        If minimum <> "" Then query("pmin") = minimum
        If maximum <> "" Then query("pmax") = maximum
        query.Remove("pg")
        query.Remove("page")
        query.Remove("p")
        query.Remove("rimuovi")
        Return BuildUrlWithQuery(Request.Url.AbsolutePath, query)
    End Function

    Private Sub SyncCatalogPriceRangeNavigation()
        ' search_complete resta il bridge one-shot; la listing legge solo la request.
        Dim pendingMin As String = Convert.ToString(Session("Prezzo_MIN"))
        Dim pendingMax As String = Convert.ToString(Session("Prezzo_MAX"))
        Dim hasPendingRange As Boolean = Not CatalogPricesReserved AndAlso (pendingMin <> "" OrElse pendingMax <> "")
        Session("Prezzo_MIN") = String.Empty
        Session("Prezzo_MAX") = String.Empty
        Session("Valore_Prezzo_MIN") = String.Empty
        Session("Valore_Prezzo_MAX") = String.Empty
        Session("Controllo_Variabile_PrezzoMinMax") = 0
        Session("Sto_usando_search_complete") = 0

        Dim minimum As String = If(hasPendingRange, NormalizeCatalogPriceBound(pendingMin), ReadCatalogPriceBound("pmin"))
        Dim maximum As String = If(hasPendingRange, NormalizeCatalogPriceBound(pendingMax), ReadCatalogPriceBound("pmax"))
        If Not hasPendingRange AndAlso
           String.Equals(If(Request.QueryString("pmin"), String.Empty), minimum, StringComparison.Ordinal) AndAlso
           String.Equals(If(Request.QueryString("pmax"), String.Empty), maximum, StringComparison.Ordinal) Then Return

        Dim query = ParseUrlQuery(GetSafeReturnUrl())
        query.Remove("pmin")
        query.Remove("pmax")
        If minimum <> "" Then query("pmin") = minimum
        If maximum <> "" Then query("pmax") = maximum
        If hasPendingRange Then query.Remove("pg")
        ' Solo path locale: nessun host/ReturnUrl del client entra nel redirect.
        RedirectIfChanged(BuildUrlWithQuery(Request.Url.AbsolutePath, query))
    End Sub

    Private Function ResolvePromotionCatalogActive() As Boolean
        Return String.Equals(Request.QueryString("inpromo"), "1", StringComparison.Ordinal)
    End Function

    Private Function NormalizeCatalogPromotionNavigation() As Boolean
        If Request.QueryString.GetValues("pid") Is Nothing Then Return False

        Dim query = ParseUrlQuery(GetSafeReturnUrl())
        If Request.QueryString.GetValues("inpromo") Is Nothing Then
            ' Historical campaign links enter the existing validated promotion path.
            query("inpromo") = "1"
        ElseIf String.Equals(Request.QueryString("inpromo"), "0", StringComparison.Ordinal) Then
            query.Remove("pid")
            query.Remove("rimuovi")
            query.Remove("page")
            query.Remove("pg")
            query.Remove("p")
        Else
            Return False
        End If

        RedirectIfChanged(BuildUrlWithQuery(Request.Url.AbsolutePath, query))
        Return True
    End Function

    Private Function TryReadPromotionCampaignId(ByRef campaignId As Integer) As Boolean
        campaignId = 0
        Dim values As String() = Request.QueryString.GetValues("pid")
        If values Is Nothing Then Return True
        If values.Length <> 1 Then Return False

        Dim raw As String = Convert.ToString(values(0)).Trim()
        If Not Regex.IsMatch(raw, "^[1-9][0-9]{0,9}$", RegexOptions.CultureInvariant) Then Return False
        Return Integer.TryParse(raw, NumberStyles.None, CultureInfo.InvariantCulture, campaignId) AndAlso campaignId > 0
    End Function

    Private Sub ShowPromotionCatalogMessage(ByVal message As String)
        If Me.lblRicerca IsNot Nothing Then
            Me.lblRicerca.Visible = True
            Me.lblRicerca.Text = Server.HtmlEncode(If(message, String.Empty))
        End If
        If Me.lblRisultati IsNot Nothing Then Me.lblRisultati.Text = String.Empty
    End Sub

    Private Function IsSameRequestUrl(ByVal newUrl As String) As Boolean
        If Request Is Nothing OrElse Request.Url Is Nothing OrElse String.IsNullOrEmpty(newUrl) Then Return False

        Try
            Dim currentUrl As Uri = Request.Url
            Dim targetUrl As New Uri(currentUrl, newUrl)
            Return String.Equals(currentUrl.AbsoluteUri.TrimEnd("#"c), targetUrl.AbsoluteUri.TrimEnd("#"c), StringComparison.OrdinalIgnoreCase)
        Catch
            Return String.Equals(GetSafeReturnUrl().TrimEnd("#"c), newUrl.TrimEnd("#"c), StringComparison.OrdinalIgnoreCase)
        End Try
    End Function

    Private Sub RedirectIfChanged(ByVal targetUrl As String, Optional ByVal endResponse As Boolean = True)
        If String.IsNullOrEmpty(targetUrl) OrElse IsSameRequestUrl(targetUrl) Then Exit Sub

        Response.Redirect(targetUrl, endResponse)
        If Not endResponse AndAlso Context IsNot Nothing AndAlso Context.ApplicationInstance IsNot Nothing Then
            Context.ApplicationInstance.CompleteRequest()
        End If
    End Sub

    Private Function GetCatalogPageIndex(ByVal pageSize As Integer) As Integer
        Dim pageIndex As Integer = 0
        Dim rawPg As String = Convert.ToString(Request.QueryString("pg"))
        Dim pg As Integer = 0

        If Integer.TryParse(rawPg, pg) AndAlso pg > 0 Then
            pageIndex = pg - 1
        End If

        If pageIndex < 0 Then pageIndex = 0
        Return pageIndex
    End Function

    Private Function GetCatalogPageSize() As Integer
        Return NormalizeCatalogPageSize(Session("RigheArticoli"))
    End Function

    Private Function NormalizeCatalogPageSize(ByVal rawValue As Object) As Integer
        Dim pageSize As Integer = DefaultCatalogPageSize
        Integer.TryParse(Convert.ToString(rawValue), pageSize)

        Select Case pageSize
            Case 12, 24, 48, 96
                ' Valore supportato dalla UI.
            Case Else
                pageSize = DefaultCatalogPageSize
        End Select

        Session("RigheArticoli") = pageSize
        Return pageSize
    End Function

    Private Function BuildCatalogPageUrl(ByVal pageIndex As Integer) As String
        If pageIndex <= 0 Then
            Return changeUrlGetParam(GetSafeReturnUrl(), "pg", String.Empty)
        End If
        Return changeUrlGetParam(GetSafeReturnUrl(), "pg", (pageIndex + 1).ToString())
    End Function

    Private Sub SetCatalogCountText(ByVal total As Integer, Optional ByVal reliable As Boolean = True)
        If total < 0 Then total = 0

        Dim label As String = If(total = 1, "1 prodotto trovato", total.ToString() & " prodotti trovati")
        If Me.lblTrovati IsNot Nothing Then
            Dim titleLabel As String = label
            If (Me.lblRicerca IsNot Nothing AndAlso Me.lblRicerca.Visible) OrElse (Me.lblRisultati IsNot Nothing AndAlso Not String.IsNullOrEmpty(Me.lblRisultati.Text)) Then
                titleLabel = " - " & label
            End If
            Me.lblTrovati.Text = titleLabel
        End If
        If Me.lblCatalogSummary IsNot Nothing Then
            Dim summary As String = "0 risultati"
            If total > 0 Then
                Dim pageSize As Integer = GetCatalogPageSize()
                Dim pageIndex As Integer = GetCatalogPageIndex(pageSize)
                Dim firstResult As Integer = (pageIndex * pageSize) + 1
                If firstResult > total Then firstResult = 1

                Dim lastResult As Integer = Math.Min(firstResult + pageSize - 1, total)
                summary = firstResult.ToString() & "-" & lastResult.ToString() & " di " & total.ToString() & " risultati"

                Dim query As String = CatalogEmptySearchQueryRaw()
                If query <> "" Then summary &= " per """ & query & """"
            End If

            Me.lblCatalogSummary.Text = Server.HtmlEncode(summary)
            ' CATALOG-FILTERS-LIVE-1A: totale numerico per "Mostra N risultati", solo quando il conteggio e affidabile
            ' (sugli errori tecnici il testo dice "0 risultati" ma il pulsante non deve prometterlo).
            If reliable AndAlso Not catalogPromotionTechnicalError AndAlso Not catalogQuantityOnePriceFailed Then
                Me.lblCatalogSummary.Attributes("data-ks-result-total") = total.ToString(CultureInfo.InvariantCulture)
            Else
                Me.lblCatalogSummary.Attributes.Remove("data-ks-result-total")
            End If
        End If
    End Sub

    Protected Sub rptActiveFilters_ItemCommand(ByVal source As Object, ByVal e As RepeaterCommandEventArgs)
        If String.Equals(e.CommandName, "remove", StringComparison.OrdinalIgnoreCase) Then
            Session("Articoli_PageIndex") = 0
            RedirectIfChanged(ThemeManager.CatalogResultsUrl(RemoveActiveFilterFromUrl(GetSafeReturnUrl(), Convert.ToString(e.CommandArgument))))
        End If
    End Sub

    Protected Sub lbClearAllFilters_Click(ByVal sender As Object, ByVal e As System.EventArgs)
        Session("Articoli_PageIndex") = 0
        RedirectIfChanged(ClearCatalogFiltersFromUrl(GetSafeReturnUrl()))
    End Sub

    Private Sub BindActiveFilters()
        Dim refurbishedActive As Boolean = ResolveCatalogRefurbishedActive()
        lnkCatalogRefurbished.HRef = HttpUtility.HtmlAttributeEncode(ThemeManager.CatalogResultsUrl(BuildCatalogRefurbishedToggleUrl(GetSafeReturnUrl(), refurbishedActive)))
        lnkCatalogRefurbished.Attributes("data-ks-batch-key") = "ricondizionato"
        lnkCatalogRefurbished.Attributes("data-ks-batch-value") = "1"
        lnkCatalogRefurbished.Attributes("class") = "ks-filter-option link" & If(refurbishedActive, " active", String.Empty)
        lnkCatalogRefurbished.Attributes("aria-label") = If(refurbishedActive, "Solo ricondizionati: attivo. Rimuovi il filtro", "Solo ricondizionati: attiva il filtro")
        catalogRefurbishedState.Visible = refurbishedActive

        Dim dealsActive As Boolean = ResolvePromotionCatalogActive()
        lnkCatalogDeals.HRef = HttpUtility.HtmlAttributeEncode(ThemeManager.CatalogResultsUrl(BuildCatalogDealsToggleUrl(GetSafeReturnUrl(), dealsActive)))
        lnkCatalogDeals.Attributes("data-ks-batch-key") = "inpromo"
        lnkCatalogDeals.Attributes("data-ks-batch-value") = "1"
        lnkCatalogDeals.Attributes("class") = "ks-filter-option link" & If(dealsActive, " active", String.Empty)
        lnkCatalogDeals.Attributes("aria-label") = If(dealsActive, "Solo offerte: attivo. Rimuovi il filtro offerte", "Solo offerte: attiva il filtro offerte")
        catalogDealsState.Visible = dealsActive

        Dim active As New List(Of ActiveFilterItem)()
        If refurbishedActive Then AddActiveFilter(active, "ricondizionato=", "Ricondizionati")

        Dim q As String = QS("q", 80)
        If q <> "" Then AddActiveFilter(active, "q=", "Ricerca: " & q)
        ' CATALOG-SEARCH-SCOPE-1A: una ricerca dentro un reparto lo dice con un chip; toglierlo cerca in tutto il negozio.
        If q <> "" Then
            Dim scopeName As String = CatalogSearchScopeName()
            If Not String.IsNullOrEmpty(scopeName) Then AddActiveFilter(active, CatalogSearchScopeKey, "In: " & scopeName)
        End If

        If Request.QueryString("disponibile") = "1" Then
            AddActiveFilter(active, "disponibile=", "Solo disponibili")
        End If

        If Request.QueryString("inpromo") = "1" Then
            AddActiveFilter(active, "inpromo=", "In offerta")
        End If

        If Request.QueryString("spedgratis") = "1" Then
            AddActiveFilter(active, "spedgratis=", "Spedizione gratis")
        End If

        Dim minimum As String = ReadCatalogPriceBound("pmin")
        Dim maximum As String = ReadCatalogPriceBound("pmax")
        If minimum <> "" OrElse maximum <> "" Then
            Dim priceLabel As String = "Prezzo: "
            If minimum <> "" AndAlso maximum <> "" Then
                priceLabel &= minimum & " - " & maximum
            ElseIf minimum <> "" Then
                priceLabel &= "da " & minimum
            Else
                priceLabel &= "fino a " & maximum
            End If
            AddActiveFilter(active, "price-range=", priceLabel)
        End If

        AddFacetActiveFilters(active, "mr", "Marca", "Marche")
        ' CATALOG-FILTERS-LAYOUT-1A: nomi per il cliente, come i titoli della colonna.
        AddFacetActiveFilters(active, "tp", "Tipo di prodotto", "tipologie")
        AddFacetActiveFilters(active, "gr", "Caratteristica", "Gruppi")
        AddFacetActiveFilters(active, "sg", "Altra caratteristica", "SottoGruppi")

        Dim rawSort As String = Convert.ToString(Request.QueryString("ordinamento"))
        If rawSort <> "" AndAlso Drop_Ordinamento IsNot Nothing AndAlso Drop_Ordinamento.SelectedItem IsNot Nothing AndAlso Drop_Ordinamento.SelectedValue <> "" Then
            AddActiveFilter(active, "ordinamento=", "Ordina: " & Drop_Ordinamento.SelectedItem.Text)
        End If

        AddVariantActiveFilter(active, "taglia", "Taglia", Drop_Filtra_Taglia)
        AddVariantActiveFilter(active, "colore", "Colore", Drop_Filtra_Colore)

        If rptActiveFilters IsNot Nothing Then
            rptActiveFilters.DataSource = active
            rptActiveFilters.DataBind()
        End If

        ClearCatalogFiltersUrl = ClearCatalogFiltersFromUrl(GetSafeReturnUrl())
        If ksActiveFilters IsNot Nothing Then ksActiveFilters.Visible = (active.Count > 0)

        ' Numero sul pulsante "Filtri" (telefono e tablet): i chip attivi tranne ricerca e ordinamento, che non sono filtri del pannello.
        Dim filterCount As Integer = 0
        For Each item As ActiveFilterItem In active
            If item.Key <> "q=" AndAlso item.Key <> "ordinamento=" AndAlso item.Key <> CatalogSearchScopeKey Then filterCount += 1
        Next
        If litFilterCount IsNot Nothing Then
            Dim countText As String = filterCount.ToString(CultureInfo.InvariantCulture)
            litFilterCount.Text = If(filterCount > 0,
                "<span class=""ks-filter-count"" aria-hidden=""true"">" & countText & "</span><span class=""visually-hidden"">, " & countText & If(filterCount = 1, " filtro attivo", " filtri attivi") & "</span>",
                String.Empty)
        End If
    End Sub

    Private Sub AddActiveFilter(ByVal list As List(Of ActiveFilterItem), ByVal key As String, ByVal label As String)
        If list Is Nothing OrElse String.IsNullOrEmpty(label) Then Exit Sub
        Dim item As New ActiveFilterItem()
        item.Key = key
        item.Label = ThemeManager.CompactText(label, 70)
        item.RemoveUrl = ThemeManager.CatalogResultsUrl(RemoveActiveFilterFromUrl(GetSafeReturnUrl(), key))
        list.Add(item)
    End Sub

    Private Sub AddFacetActiveFilters(ByVal active As List(Of ActiveFilterItem), ByVal parName As String, ByVal title As String, ByVal tableName As String)
        Dim csv As String = SafeIdListFromQuery(parName)
        If String.IsNullOrEmpty(csv) Then Exit Sub

        Dim labels As Dictionary(Of Integer, String) = CachedFacetLabels(parName, tableName)
        For Each rawId As String In csv.Split(","c)
            Dim id As Integer = 0
            If Not Integer.TryParse(rawId, id) OrElse id <= 0 Then Continue For

            Dim text As String = ""
            If labels IsNot Nothing AndAlso labels.ContainsKey(id) Then text = labels(id)
            If text = "" Then text = title & " selezionata"
            AddActiveFilter(active, parName & "=" & id.ToString(), title & ": " & text)
        Next
    End Sub

    Private Sub AddVariantActiveFilter(ByVal active As List(Of ActiveFilterItem), ByVal parName As String, ByVal title As String, ByVal list As DropDownList)
        Dim raw As String = Convert.ToString(Request.QueryString(parName))
        If String.IsNullOrEmpty(raw) Then Exit Sub

        Dim text As String = ""
        If list IsNot Nothing AndAlso list.SelectedItem IsNot Nothing AndAlso list.SelectedValue <> "0" Then
            text = list.SelectedItem.Text
        End If

        If text = "" Then
            Dim parts As String() = raw.Split("|"c)
            If parts.Length > 1 Then text = parts(1) Else text = raw
        End If

        If text <> "" Then AddActiveFilter(active, parName & "=", title & ": " & text)
    End Sub

    Private Function LookupCatalogDescriptions(ByVal tableName As String, ByVal idsCsv As String) As Dictionary(Of Integer, String)
        Dim result As New Dictionary(Of Integer, String)()
        If String.IsNullOrEmpty(idsCsv) Then Return result

        Dim safeTable As String = ""
        Select Case tableName
            Case "tipologie"
                safeTable = "tipologie"
            Case "Gruppi"
                safeTable = "Gruppi"
            Case "SottoGruppi"
                safeTable = "SottoGruppi"
            Case "Marche"
                safeTable = "Marche"
            Case Else
                Return result
        End Select

        Dim placeholders As New List(Of String)()
        Dim params As New Dictionary(Of String, Object)()
        Dim i As Integer = 0
        For Each rawId As String In idsCsv.Split(","c)
            Dim id As Integer = 0
            If Not Integer.TryParse(rawId, id) OrElse id <= 0 Then Continue For
            Dim pName As String = "@id" & i.ToString()
            placeholders.Add(pName)
            params.Add(pName, id)
            i += 1
        Next

        If placeholders.Count = 0 Then Return result

        Try
            Dim rows = ExecuteQueryGetDataReader("id, Descrizione", safeTable, "WHERE id IN (" & String.Join(",", placeholders.ToArray()) & ")", params)
            For Each row As Dictionary(Of String, Object) In rows
                Dim id As Integer = 0
                If row.ContainsKey("id") Then Integer.TryParse(Convert.ToString(row("id")), id)
                If id <= 0 Then Continue For

                Dim descrizione As String = ""
                If row.ContainsKey("Descrizione") Then descrizione = Convert.ToString(row("Descrizione"))
                If descrizione <> "" AndAlso Not result.ContainsKey(id) Then result.Add(id, descrizione)
            Next
        Catch
            ' I badge dei filtri non devono mai bloccare il catalogo.
        End Try

        Return result
    End Function

    Private Function RemoveActiveFilterFromUrl(ByVal url As String, ByVal filterKey As String) As String
        If String.IsNullOrEmpty(url) Then url = GetSafeReturnUrl()
        If String.IsNullOrEmpty(filterKey) Then Return url

        Dim paramName As String = filterKey
        Dim paramValue As String = ""
        Dim sepIndex As Integer = filterKey.IndexOf("="c)
        If sepIndex >= 0 Then
            paramName = filterKey.Substring(0, sepIndex)
            paramValue = filterKey.Substring(sepIndex + 1)
        End If

        Dim qs = ParseUrlQuery(url)
        If String.IsNullOrEmpty(paramName) Then Return url

        If String.Equals(paramName, "price-range", StringComparison.Ordinal) Then
            qs.Remove("pmin")
            qs.Remove("pmax")
        ElseIf String.Equals(paramName & "=", CatalogSearchScopeKey, StringComparison.Ordinal) Then
            ' Anche tp: da sola ricostruisce settore e categoria (CatalogTaxonomyResolver) e filtra ancora la query.
            qs.Remove("st")
            qs.Remove("ct")
            qs.Remove("tp")
        ElseIf String.IsNullOrEmpty(paramValue) Then
            qs.Remove(paramName)
        Else
            Dim current As String = Convert.ToString(qs(paramName))
            Dim remaining As New List(Of String)()
            For Each part As String In current.Split("|"c)
                If part <> "" AndAlso Not String.Equals(part, paramValue, StringComparison.OrdinalIgnoreCase) Then
                    remaining.Add(part)
                End If
            Next

            If remaining.Count = 0 Then
                qs.Remove(paramName)
            Else
                qs(paramName) = String.Join("|", remaining.ToArray())
            End If
        End If

        If String.Equals(paramName, "inpromo", StringComparison.OrdinalIgnoreCase) Then
            qs.Remove("pid")
        End If

        qs.Remove("rimuovi")
        qs.Remove("page")
        qs.Remove("pg")
        qs.Remove("p")
        Return BuildUrlWithQuery(url, qs)
    End Function

    Private Function BuildCatalogDealsToggleUrl(ByVal url As String, ByVal active As Boolean) As String
        If active Then Return RemoveActiveFilterFromUrl(url, "inpromo=")

        Dim query = ParseUrlQuery(url)
        query("inpromo") = "1"
        query.Remove("rimuovi")
        query.Remove("page")
        query.Remove("pg")
        query.Remove("p")
        Return BuildUrlWithQuery(url, query)
    End Function

    Private Function ResolveCatalogRefurbishedActive() As Boolean
        Dim values As String() = Request.QueryString.GetValues("ricondizionato")
        Return values IsNot Nothing AndAlso values.Length = 1 AndAlso
               String.Equals(values(0), "1", StringComparison.Ordinal)
    End Function

    Private Function BuildCatalogRefurbishedToggleUrl(ByVal url As String, ByVal active As Boolean) As String
        If active Then Return RemoveActiveFilterFromUrl(url, "ricondizionato=")

        Dim query = ParseUrlQuery(url)
        query("ricondizionato") = "1"
        query.Remove("rimuovi")
        query.Remove("page")
        query.Remove("pg")
        query.Remove("p")
        Return BuildUrlWithQuery(url, query)
    End Function

    Private Function ClearCatalogFiltersFromUrl(ByVal url As String) As String
        Dim qs = ParseUrlQuery(url)
        Dim keysToRemove As String() = New String() {"q", "tp", "gr", "sg", "mr", "disponibile", "spedgratis", "ordinamento", "taglia", "colore", "pmin", "pmax", "ricondizionato", "rimuovi", "page", "pg", "p"}
        For Each key As String In keysToRemove
            qs.Remove(key)
        Next
        Return BuildUrlWithQuery(url, qs)
    End Function

    Private Function ParseUrlQuery(ByVal url As String) As System.Collections.Specialized.NameValueCollection
        If String.IsNullOrEmpty(url) Then url = GetSafeReturnUrl()

        Dim rawQuery As String = ""
        Dim hashIndex As Integer = url.IndexOf("#"c)
        If hashIndex >= 0 Then url = url.Substring(0, hashIndex)

        Dim queryIndex As Integer = url.IndexOf("?"c)
        If queryIndex >= 0 Then rawQuery = url.Substring(queryIndex + 1)
        Return HttpUtility.ParseQueryString(rawQuery)
    End Function

    Private Function BuildUrlWithQuery(ByVal url As String, ByVal qs As System.Collections.Specialized.NameValueCollection) As String
        If String.IsNullOrEmpty(url) Then url = GetSafeReturnUrl()

        Dim anchor As String = ""
        Dim hashIndex As Integer = url.IndexOf("#"c)
        If hashIndex >= 0 Then
            anchor = url.Substring(hashIndex)
            url = url.Substring(0, hashIndex)
        End If

        Dim baseUrl As String = url
        Dim queryIndex As Integer = url.IndexOf("?"c)
        If queryIndex >= 0 Then baseUrl = url.Substring(0, queryIndex)

        Dim newQuery As String = ""
        If qs IsNot Nothing Then newQuery = qs.ToString()
        If String.IsNullOrEmpty(newQuery) Then Return baseUrl & anchor
        Return baseUrl & "?" & newQuery & anchor
    End Function

    Sub alert(ByVal message As String)
        Dim safeMsg As String = System.Web.HttpUtility.JavaScriptStringEncode(Convert.ToString(message))
        Dim myScript As String = "window.alert('" & safeMsg & "');"
        ClientScript.RegisterStartupScript(Me.GetType(), "myScript", myScript, True)
    End Sub


    Function getCorrectLengthDescription(ByVal description As String) As String
        Dim s As String = Convert.ToString(description)
        If s IsNot Nothing AndAlso s.Length > 28 Then
            s = s.Substring(0, 26) & "..."
        End If
        Return H(s)
    End Function

    ' *** GESTIONE IMMAGINI PRODOTTO ***
    ' Delega al resolver centrale per immagini prodotto e placeholder.
    Public Function checkImg(ParamArray args() As Object) As String
        Dim value As Object = Nothing
        If args IsNot Nothing AndAlso args.Length > 0 Then value = args(0)
        Return ThemeManager.ProductImageUrl(value)
    End Function

    ' Lista sicura di ID da QueryString (mr / tp / gr / sg)
    Private Function SafeIdListFromQuery(ByVal parName As String) As String
        Dim raw As String = Request.QueryString(parName)
        If String.IsNullOrEmpty(raw) Then
            Return String.Empty
        End If

        Dim parts As String() = raw.Split("|"c)
        Dim validIds As New List(Of String)()

        For Each p As String In parts
            If Not String.IsNullOrWhiteSpace(p) Then
                Dim id As Integer
                If Integer.TryParse(p.Trim(), id) AndAlso id > 0 Then
                    validIds.Add(id.ToString())
                End If
            End If
        Next

        If validIds.Count = 0 Then
            Return String.Empty
        End If

        Return String.Join(",", validIds)
    End Function

    '==========================================================
    ' STEP 27 (SEO): noindex/canonical per faccette catalogo
    ' Parametri SEO consentiti: st, ct, tp, gr, sg, mr
    ' Regola pratica (anti-crawl-bloat):
    '   - INDEX se (st+ct) presenti e:
    '       * tp singolo (default) + (nessun altro filtro), oppure
    '       * tp singolo + 1 solo filtro tra mr/gr/sg (singolo), oppure
    '       * tp singolo + coppia gerarchica gr+sg (singoli)
    '   - NOINDEX per multiselezione (id multipli) e per combinazioni multiple (es. mr+gr, mr+sg, mr+gr+sg, ecc.)
    '   - NOINDEX se sono presenti altri parametri (q, pid, ordinamento, disponibile, taglia, colore, ...)
    '==========================================================
    Private Sub ApplySeoIndexPolicy()
        Try
            If litSeoHead Is Nothing Then Exit Sub

            Dim basePath As String = "/articoli.aspx"

            Dim stId As Integer = GetQsIntSafe("st")
            Dim ctId As Integer = GetQsIntSafe("ct")
            Dim tpIds As List(Of Integer) = GetQsIdListSafe("tp")
            Dim grIds As List(Of Integer) = GetQsIdListSafe("gr")
            Dim sgIds As List(Of Integer) = GetQsIdListSafe("sg")
            Dim mrIds As List(Of Integer) = GetQsIdListSafe("mr")

            Dim allowIndex As Boolean = IsSeoIndexAllowed(stId, ctId, tpIds, grIds, sgIds, mrIds)

            Dim canonicalRelative As String = BuildSeoCanonicalUrl(basePath, allowIndex, stId, ctId, tpIds, grIds, sgIds, mrIds)
            If String.Equals(Convert.ToString(Request.QueryString("inpromo")), "1", StringComparison.Ordinal) Then
                canonicalRelative = basePath & "?inpromo=1"
                Dim campaignId As Integer = 0
                If TryReadPromotionCampaignId(campaignId) AndAlso campaignId > 0 Then
                    canonicalRelative &= "&pid=" & campaignId.ToString(CultureInfo.InvariantCulture)
                End If
            End If
            Dim canonical As String = StorefrontSeoTenantContext.BuildCanonicalUrl(HttpContext.Current, canonicalRelative)
            If String.IsNullOrEmpty(canonical) Then
                allowIndex = False
                canonical = String.Empty
            End If
            Dim robots As String = If(allowIndex, "index,follow", "noindex,follow")
            Context.Items("KeepStore.CatalogCanonical") = canonical

            If Not String.IsNullOrEmpty(canonical) Then
                SeoBuilder.SetCanonical(Me.Page, canonical)
            End If
            SeoBuilder.AddOrReplaceMeta(Me.Page, "robots", robots)

            If Not allowIndex Then
                Try
                    Response.AddHeader("X-Robots-Tag", "noindex,follow")
                Catch
                    'ignore
                End Try
            End If
        Catch
            'non blocca la pagina
        End Try
    End Sub

    Private Function IsSeoIndexAllowed(ByVal stId As Integer,
                                      ByVal ctId As Integer,
                                      ByVal tpIds As List(Of Integer),
                                      ByVal grIds As List(Of Integer),
                                      ByVal sgIds As List(Of Integer),
                                      ByVal mrIds As List(Of Integer)) As Boolean
        If Request.QueryString Is Nothing OrElse Request.QueryString.Count = 0 Then Return True

        ' Le tassonomie indicizzabili richiedono settore e categoria.
        If stId <= 0 OrElse ctId <= 0 Then Return False

        ' Se ci sono parametri extra (diversi da st/ct/tp/gr/sg/mr) => NOINDEX
        Try
            For Each k As String In Request.QueryString.AllKeys
                If String.IsNullOrEmpty(k) Then Continue For
                Dim keyLower As String = k.ToLowerInvariant()
                If keyLower = "st" OrElse keyLower = "ct" OrElse keyLower = "tp" OrElse keyLower = "gr" OrElse keyLower = "sg" OrElse keyLower = "mr" Then
                    Continue For
                End If
                Dim v As String = Convert.ToString(Request.QueryString(k))
                If Not String.IsNullOrEmpty(v) Then
                    Return False
                End If
            Next
        Catch
            Return False
        End Try

        ' Multi-selezione => NOINDEX
        If tpIds IsNot Nothing AndAlso tpIds.Count > 1 Then Return False
        If grIds IsNot Nothing AndAlso grIds.Count > 1 Then Return False
        If sgIds IsNot Nothing AndAlso sgIds.Count > 1 Then Return False
        If mrIds IsNot Nothing AndAlso mrIds.Count > 1 Then Return False

        Dim hasTp As Boolean = (tpIds IsNot Nothing AndAlso tpIds.Count = 1)
        Dim hasGr As Boolean = (grIds IsNot Nothing AndAlso grIds.Count = 1)
        Dim hasSg As Boolean = (sgIds IsNot Nothing AndAlso sgIds.Count = 1)
        Dim hasMr As Boolean = (mrIds IsNot Nothing AndAlso mrIds.Count = 1)

        Dim activeCount As Integer = 0
        If hasTp Then activeCount += 1
        If hasGr Then activeCount += 1
        If hasSg Then activeCount += 1
        If hasMr Then activeCount += 1

        ' (st+ct) e nessuna faccetta => INDEX
        If activeCount = 0 Then Return True

        ' Solo una faccetta singola => INDEX
        If activeCount = 1 Then Return True

        ' tp + 1 sola faccetta => INDEX
        If hasTp AndAlso activeCount = 2 Then
            ' tp + mr  | tp + gr | tp + sg
            If hasMr AndAlso Not hasGr AndAlso Not hasSg Then Return True
            If hasGr AndAlso Not hasMr AndAlso Not hasSg Then Return True
            If hasSg AndAlso Not hasMr AndAlso Not hasGr Then Return True
        End If

        ' tp + gr + sg (coppia gerarchica) => INDEX
        If hasTp AndAlso hasGr AndAlso hasSg AndAlso Not hasMr Then
            If activeCount = 3 Then Return True
        End If

        Return False
    End Function

    Private Function BuildSeoCanonicalUrl(ByVal basePath As String,
                                         ByVal allowIndex As Boolean,
                                         ByVal stId As Integer,
                                         ByVal ctId As Integer,
                                         ByVal tpIds As List(Of Integer),
                                         ByVal grIds As List(Of Integer),
                                         ByVal sgIds As List(Of Integer),
                                         ByVal mrIds As List(Of Integer)) As String

        Dim parts As New List(Of String)

        If stId > 0 Then parts.Add("st=" & stId.ToString())
        If ctId > 0 Then parts.Add("ct=" & ctId.ToString())

        ' tp è considerato parte della navigazione base (se singolo)
        If tpIds IsNot Nothing AndAlso tpIds.Count = 1 Then
            parts.Add("tp=" & tpIds(0).ToString())
        End If

        If allowIndex Then
            Dim hasTp As Boolean = (tpIds IsNot Nothing AndAlso tpIds.Count = 1)
            Dim hasGr As Boolean = (grIds IsNot Nothing AndAlso grIds.Count = 1)
            Dim hasSg As Boolean = (sgIds IsNot Nothing AndAlso sgIds.Count = 1)
            Dim hasMr As Boolean = (mrIds IsNot Nothing AndAlso mrIds.Count = 1)

            ' tp + gr + sg
            If hasTp AndAlso hasGr AndAlso hasSg AndAlso Not hasMr Then
                parts.Add("gr=" & grIds(0).ToString())
                parts.Add("sg=" & sgIds(0).ToString())
            Else
                ' tp + 1 sola faccetta
                If hasMr AndAlso Not hasGr AndAlso Not hasSg Then
                    parts.Add("mr=" & mrIds(0).ToString())
                ElseIf hasGr AndAlso Not hasMr AndAlso Not hasSg Then
                    parts.Add("gr=" & grIds(0).ToString())
                ElseIf hasSg AndAlso Not hasMr AndAlso Not hasGr Then
                    parts.Add("sg=" & sgIds(0).ToString())
                End If
            End If
        End If

        If parts.Count = 0 Then
            Return basePath
        End If

        Return basePath & "?" & String.Join("&", parts.ToArray())
    End Function

    Private Function GetQsIntSafe(ByVal name As String) As Integer
        Dim v As Integer = 0
        Try
            Integer.TryParse(Convert.ToString(Request.QueryString(name)), v)
        Catch
            v = 0
        End Try
        If v < 0 Then v = 0
        Return v
    End Function

    Private Function GetQsIdListSafe(ByVal name As String) As List(Of Integer)
        Dim list As New List(Of Integer)
        Try
            Dim raw As String = Convert.ToString(Request.QueryString(name))
            If String.IsNullOrEmpty(raw) Then Return list

            Dim parts As String() = raw.Split(New Char() {"|"c, ","c}, StringSplitOptions.RemoveEmptyEntries)
            Dim seen As New Dictionary(Of Integer, Boolean)()

            For Each p As String In parts
                Dim id As Integer = 0
                If Integer.TryParse(p.Trim(), id) AndAlso id > 0 Then
                    If Not seen.ContainsKey(id) Then
                        seen.Add(id, True)
                        list.Add(id)
                    End If
                End If
            Next
        Catch
            'ignore
        End Try
        Return list
    End Function

    '==========================================================
    ' STEP 3 (CATALOGO): normalizzazione st/ct + Session sync
    '==========================================================
    Private Sub EnsureCatalogQueryDefaults()
        Try
            Dim pid As Integer = 0
            Integer.TryParse(Request.QueryString("pid"), pid)

            Dim q As String = QS("q", 80)
            If (pid > 0 AndAlso Request.QueryString("inpromo") <> "1") OrElse Not String.IsNullOrEmpty(q) Then
                ' Keep search and legacy pid navigation; modern promotion scope still normalizes.
                Exit Sub
            End If
            Dim taxonomy As CatalogTaxonomyContext = GetCatalogTaxonomyContext()
            If taxonomy.CanNormalizeParents AndAlso
               (taxonomy.RequestedSectorId <> taxonomy.SectorId OrElse taxonomy.RequestedCategoryId <> taxonomy.CategoryId) Then
                Dim dict As New Dictionary(Of String, String)(StringComparer.OrdinalIgnoreCase)

                For Each k As String In Request.QueryString.AllKeys
                    If String.IsNullOrEmpty(k) Then Continue For
                    dict(k) = Request.QueryString(k)
                Next

                dict("st") = taxonomy.SectorId.ToString(CultureInfo.InvariantCulture)
                dict("ct") = taxonomy.CategoryId.ToString(CultureInfo.InvariantCulture)

                Dim qs As String = BuildQueryString(dict)
                Dim url As String = Request.Path
                If Not String.IsNullOrEmpty(qs) Then
                    url &= "?" & qs
                End If

                RedirectIfChanged(url, True)
            End If

        Catch
            'non blocca la pagina: se non riesco a determinare default, proseguo
        End Try
    End Sub

    Private Sub SyncCatalogSessionFromQuery()
        Try
            Dim taxonomy As CatalogTaxonomyContext = GetCatalogTaxonomyContext()
            ' Session mirrors the actual request; display-only multi parents never become filters.
            Dim stId As Integer = taxonomy.RequestedSectorId
            Dim ctId As Integer = taxonomy.RequestedCategoryId

            Session("st") = If(stId > 0, CType(stId, Object), Nothing)
            Session("ct") = If(ctId > 0, CType(ctId, Object), Nothing)

            Dim query As String = QS("q", 80)
            Session("q") = If(query <> "", CType(query, Object), Nothing)
            Session("Articoli_PageIndex") = GetCatalogPageIndex(DefaultCatalogPageSize)

        Catch
            'silent
        End Try
    End Sub

    Private Function BuildQueryString(ByVal dict As Dictionary(Of String, String)) As String
        If dict Is Nothing OrElse dict.Count = 0 Then Return String.Empty

        Dim ordered As New List(Of String)

        If dict.ContainsKey("st") Then ordered.Add("st")
        If dict.ContainsKey("ct") Then ordered.Add("ct")
        If dict.ContainsKey("tp") Then ordered.Add("tp")

        Dim rest As New List(Of String)
        For Each k As String In dict.Keys
            If String.Equals(k, "st", StringComparison.OrdinalIgnoreCase) Then Continue For
            If String.Equals(k, "ct", StringComparison.OrdinalIgnoreCase) Then Continue For
            If String.Equals(k, "tp", StringComparison.OrdinalIgnoreCase) Then Continue For
            rest.Add(k)
        Next
        rest.Sort()
        ordered.AddRange(rest)

        Dim sb As New StringBuilder()
        For Each k As String In ordered
            Dim v As String = dict(k)
            If String.IsNullOrEmpty(k) Then Continue For
            If v Is Nothing Then v = String.Empty

            If sb.Length > 0 Then sb.Append("&")
            sb.Append(HttpUtility.UrlEncode(k))
            sb.Append("=")
            sb.Append(HttpUtility.UrlEncode(v))
        Next

        Return sb.ToString()
    End Function

    ' CATALOG-SEARCH-SCOPE-1A: chiave del chip dell'ambito (non e un filtro del pannello: il pulsante "Filtri" non la conta).
    Private Const CatalogSearchScopeKey As String = "ambito="

    ' Testo cercato come lo vede il cliente: lo stesso del chip "Ricerca:", senza il segnaposto #up.
    Private Function CatalogSearchDisplayText() As String
        Return QS("q", 80).Replace("%23up", "").Replace("#up", "").Trim()
    End Function

    Private Shared Function CatalogSearchHeading(ByVal text As String) As String
        Return "Risultati per " & ChrW(171) & text & ChrW(187)
    End Function

    ' Reparto in cui si cerca: settore o categoria chiesti nell'URL e riconosciuti dal menu; Nothing se non c'e.
    Private Function CatalogSearchScopeName() As String
        Dim ctx As CatalogTaxonomyContext = GetCatalogTaxonomyContext()
        If ctx Is Nothing OrElse (ctx.RequestedSectorId <= 0 AndAlso ctx.RequestedCategoryId <= 0) Then Return Nothing
        If ctx.HasCategory AndAlso Not String.IsNullOrWhiteSpace(ctx.CategoryName) Then Return ctx.CategoryName
        If ctx.HasSector AndAlso Not String.IsNullOrWhiteSpace(ctx.SectorName) Then Return ctx.SectorName
        Return Nothing
    End Function

    Private Function GetCatalogTaxonomyContext() As CatalogTaxonomyContext
        If _catalogTaxonomyContext Is Nothing Then
            Dim st As Integer = 0
            Dim ct As Integer = 0
            Integer.TryParse(Request.QueryString("st"), st)
            Integer.TryParse(Request.QueryString("ct"), ct)
            _catalogTaxonomyContext = CatalogTaxonomyResolver.Resolve(st, ct, Request.QueryString("tp"))
        End If
        Return _catalogTaxonomyContext
    End Function

    Function getFilterIds(ByVal parName As String) As String()
        If Not String.IsNullOrEmpty(Request.QueryString(parName)) Then
            Return Request.QueryString(parName).Split("|"c)
        Else
            Dim result(0) As String
            Return result
        End If
    End Function

    Function addIds(ByVal filterIds As String, ByVal idsToAdd As String) As String
        Dim result As String = filterIds
        Dim filterIdsArray As String() = filterIds.Split("|"c)
        Dim idsToAddArray As String() = idsToAdd.Split("|"c)
        For Each id As String In idsToAddArray
            If Not Array.IndexOf(filterIdsArray, id) >= 0 Then
                result = result & "|" & id
            End If
        Next
        Return result
    End Function

    Function filterIdsContains(ByVal parName As String, ByVal ids As String) As Boolean
        If Not String.IsNullOrEmpty(Request.QueryString(parName)) Then
            Dim queryStringIds = Request.QueryString(parName).Split("|"c)
            Dim idsArray = ids.Split("|"c)
            For Each id As String In idsArray
                If Array.IndexOf(queryStringIds, id) >= 0 Then
                    If filters.ContainsKey(parName) Then
                        filters.Item(parName) = addIds(filters.Item(parName), ids)
                    Else
                        filters.Add(parName, ids)
                    End If
                    Return True
                End If
            Next
            Return False
        Else
            Return False
        End If
    End Function

    Protected Function ExecuteQueryGetDataSet(ByVal fields As String,
                                              ByVal table As String,
                                              Optional ByVal wherePart As String = "",
                                              Optional ByVal params As Dictionary(Of String, String) = Nothing) As DataSet
        Dim sqlString As String = "SELECT " & fields & " FROM " & table & " " & wherePart
        Dim ds As New DataSet()
        Dim conn As New MySqlConnection

        Try
            Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            If Not connectionString Is Nothing Then
                conn.ConnectionString = connectionString
                conn.Open()
                Dim cmd = New MySqlCommand With {
                    .Connection = conn,
                    .CommandType = CommandType.Text,
                    .CommandText = sqlString
                }
                If Not params Is Nothing Then
                    For Each paramName In params.Keys
                        cmd.Parameters.AddWithValue(paramName, params(paramName))
                    Next
                End If
                Dim sqlAdp As New MySqlDataAdapter(cmd)
                sqlAdp.Fill(ds, table)
                sqlAdp.Dispose()
                cmd.Dispose()
            End If
        Finally
            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If
        End Try

        Return ds
    End Function

    Protected Function ExecuteQueryGetDataReader(ByVal fields As String,
                                                 ByVal table As String,
                                                 Optional ByVal wherePart As String = "",
                                                 Optional ByVal params As Dictionary(Of String, Object) = Nothing) As List(Of Dictionary(Of String, Object))
        Dim sqlString As String = "SELECT " & fields & " FROM " & table & " " & wherePart
        Dim result As New List(Of Dictionary(Of String, Object))()
        Dim conn As New MySqlConnection

        Try
            Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            If Not connectionString Is Nothing Then
                conn.ConnectionString = connectionString
                conn.Open()
                Dim cmd = New MySqlCommand With {
                    .Connection = conn,
                    .CommandType = CommandType.Text,
                    .CommandText = sqlString
                }
                If Not params Is Nothing Then
                    For Each paramName In params.Keys
                        cmd.Parameters.AddWithValue(paramName, params(paramName))
                    Next
                End If

                Using dr As MySqlDataReader = cmd.ExecuteReader()
                    While dr.Read()
                        Dim row As New Dictionary(Of String, Object)()
                        For i As Integer = 0 To dr.FieldCount - 1
                            Dim columnName As String = dr.GetName(i)
                            Dim value As Object = dr.GetValue(i)
                            If Not row.ContainsKey(columnName) Then
                                row.Add(columnName, value)
                            End If
                        Next
                        result.Add(row)
                    End While
                End Using

                conn.Close()
            End If
        Finally
            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If
        End Try

        Return result
    End Function

    Protected Function ExecuteInsert(ByVal fields As String,
                                     ByVal table As String,
                                     Optional ByVal values As String = "",
                                     Optional ByVal params As Dictionary(Of String, Object) = Nothing)
        Dim sqlString As String = "INSERT INTO " & table & " (" & fields & ") VALUES (" & values & ")"
        Dim conn As New MySqlConnection

        Try
            Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            If Not connectionString Is Nothing Then
                conn.ConnectionString = connectionString
                conn.Open()
                Dim cmd = New MySqlCommand With {
                    .Connection = conn,
                    .CommandType = CommandType.Text,
                    .CommandText = sqlString
                }
                If params IsNot Nothing Then
                    For Each paramName In params.Keys
                        cmd.Parameters.AddWithValue(paramName, params(paramName))
                    Next
                End If
                cmd.ExecuteNonQuery()
                cmd.Dispose()
            End If
        Finally
            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If
        End Try

        Return Nothing
    End Function

    Protected Sub ExecuteStoredProcedure(ByVal params As Dictionary(Of String, String), ByVal storedProcedure As String)
        Dim conn As New MySqlConnection
        Try
            Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            conn.ConnectionString = connectionString
            conn.Open()
            Dim cmd = New MySqlCommand With {
                .Connection = conn,
                .CommandType = CommandType.StoredProcedure,
                .CommandText = storedProcedure
            }

            For Each paramName In params.Keys
                cmd.Parameters.AddWithValue(paramName, params(paramName))
            Next

            cmd.Parameters.AddWithValue("?parRetVal", "0")
            cmd.Parameters("?parRetVal").Direction = ParameterDirection.Output
            cmd.ExecuteNonQuery()
            cmd.Parameters.Clear()
        Finally
            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If
        End Try
    End Sub


    ' ======================================================================
    ' Helper: estrazione descrizione breve (usata nel databinding in markup)
    ' ======================================================================
    Public Function sotto_stringa(ByVal testo As Object) As String
        Dim s As String = ""
        If testo IsNot Nothing Then
            s = Convert.ToString(testo)
        End If

        If String.IsNullOrEmpty(s) Then Return ""

        ' Decode eventuali entità HTML, rimuove tag e normalizza spazi
        Try
            s = System.Web.HttpUtility.HtmlDecode(s)
        Catch
            ' ignore
        End Try

        s = Regex.Replace(s, "<[^>]*>", " ")
        s = Regex.Replace(s, "\s+", " ").Trim()

        Dim maxLen As Integer = 180
        If s.Length > maxLen Then
            s = s.Substring(0, maxLen).Trim()
            If s.Length > 0 Then s &= "..."
        End If

        ' Encode output per evitare HTML injection nel markup
        Return Server.HtmlEncode(s)
    End Function



    ' ============================================================
    ' SEO (Catalogo)
    ' ============================================================
    Protected Sub Page_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreRender
        ' CATALOG-MULTISELECT-REST-1A: una pagina ridisegnata senza redirect (doppio clic, "gia presenti", "gia aggiornato", errore
        ' del prezzo) non deve portare un id gia completato, altrimenti ogni nuova aggiunta finisce in Collision o in Completed. Il
        ' POST vecchio resta protetto: i suoi byte hanno l'id vecchio. pending, processing e indeterminate restano invariati.
        If CartMutationIdempotencyService.IsCompletedIntent(HttpContext.Current, hfCartMutationRequestId.Value) Then
            hfCartMutationRequestId.Value = CartMutationIdempotencyService.CreateRequestId()
        End If
        If Not EnsureCatalogPriceDisplayContext() Then Return
        BindCatalogRecentlyViewed()
        Try
            EnsureCatalogSeo()
        Catch
            ' no-op
        End Try
    End Sub

    Private Sub BindCatalogRecentlyViewed()
        If Not EnsureCatalogPriceDisplayContext() Then Return
        Try
            Dim ids As List(Of Integer) = GetCatalogRecentlyViewedIds(8)
            If ids.Count = 0 Then
                rptCatalogRecentlyViewed.DataSource = Nothing
                rptCatalogRecentlyViewed.DataBind()
                Return
            End If

            Dim listino As Integer = _priceDisplayContext.PriceListId
            Dim effectiveBaseGrossSql As String = StorefrontEffectivePriceSqlBuilder.BuildEffectiveGrossExpression(
                "v.Prezzo", "v.PrezzoIvato", "v.IdIvaRC", "v.ValoreIvaRC",
                "@recentRcEnabled", "@recentHasVatOverride", "@recentVatOverride")
            Dim effectivePromoGrossSql As String = StorefrontEffectivePriceSqlBuilder.BuildEffectiveGrossExpression(
                "v.PrezzoPromo", "v.PrezzoPromoIvato", "v.IdIvaRC", "v.ValoreIvaRC",
                "@recentRcEnabled", "@recentHasVatOverride", "@recentVatOverride")

            Dim idParameters As New List(Of String)()
            Dim orderBy As New StringBuilder("CASE recent.id ")
            For i As Integer = 0 To ids.Count - 1
                Dim parameterName As String = "@recentId" & i.ToString(CultureInfo.InvariantCulture)
                idParameters.Add(parameterName)
                orderBy.Append("WHEN ").Append(parameterName).Append(" THEN ").Append(i.ToString(CultureInfo.InvariantCulture)).Append(" ")
            Next
            orderBy.Append("ELSE 9999 END")

            Dim sql As String =
                "SELECT recent.id,recent.Codice,recent.Descrizione1,recent.Descrizione2,recent.DescrizioneLunga," &
                " recent.Prezzo,recent.PrezzoIvato,recent.Img1,recent.Img2,recent.Img3,recent.Img4,recent.Img5,recent.Img6,recent.MarcheDescrizione,recent.Disponibilita," &
                " recent.Giacenza,recent.InOrdine,recent.Impegnata,recent.InOfferta,recent.SettoriDescrizione," &
                " recent.CategorieDescrizione,recent.TipologieDescrizione,recent.GruppiDescrizione,recent.SottogruppiDescrizione," &
                " recent.PrezzoPromo,recent.PrezzoPromoIvato,recent.MarcheId,recent.CategorieId,recent.TipologieId," &
                " recent.TCid,recent.StockIdentityExact,recent.Ricondizionato,recent.IdIvaRC,recent.ValoreIvaRC " &
                "FROM (" &
                " SELECT v.id,v.Codice,v.Descrizione1,v.Descrizione2,v.DescrizioneLunga,v.Prezzo," &
                " " & effectiveBaseGrossSql & " AS PrezzoIvato,v.IdIvaRC,v.ValoreIvaRC," &
                " v.Img1,v.Img2,v.Img3,v.Img4,extraImages.Img5,extraImages.Img6,v.MarcheDescrizione,v.Disponibilita,v.Giacenza,v.InOrdine,v.Impegnata,v.InOfferta," &
                " v.SettoriDescrizione,v.CategorieDescrizione,v.TipologieDescrizione,v.GruppiDescrizione,v.SottogruppiDescrizione," &
                " v.PrezzoPromo," &
                " " & effectivePromoGrossSql & " AS PrezzoPromoIvato," &
                " v.MarcheId,v.CategorieId,v.TipologieId," &
                " COALESCE(NULLIF(v.TCid,0),atc_default.DefaultTCid,-1) AS TCId," &
                " IF(COALESCE(v.TCid,0)>0 OR atc_default.DefaultTCid IS NULL,1,0) AS StockIdentityExact,COALESCE(v.Ricondizionato,0) AS Ricondizionato," &
                " ROW_NUMBER() OVER (PARTITION BY v.id ORDER BY" &
                "   " & CatalogVariantRankSql("CASE WHEN COALESCE(v.TCid,0)>0 THEN 0 ELSE 1 END", "v") & "," &
                "   COALESCE(v.TCid,-1),COALESCE(v.ArticoliListiniId,0)) AS RecentRank" &
                " FROM vsuperarticoli v" &
                " LEFT JOIN (SELECT id AS ImageArticleId, Img5, Img6 FROM articoli) extraImages ON extraImages.ImageArticleId=v.id" &
                " LEFT JOIN (SELECT ArticoliId,MIN(id) AS DefaultTCid FROM articoli_tagliecolori GROUP BY ArticoliId) atc_default" &
                "   ON atc_default.ArticoliId=v.id" &
                " WHERE v.NListino=@recentListino AND v.id IN (" & String.Join(",", idParameters.ToArray()) & ")" &
                ") recent WHERE recent.RecentRank=1 ORDER BY " & orderBy.ToString()

            Dim table As New DataTable()
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                Using cmd As New MySqlCommand(sql, conn)
                    cmd.Parameters.Add("@recentListino", MySqlDbType.Int32).Value = listino
                    cmd.Parameters.Add("@recentRcEnabled", MySqlDbType.Int32).Value = If(_priceDisplayContext.ReverseChargeEnabled, 1, 0)
                    cmd.Parameters.Add("@recentHasVatOverride", MySqlDbType.Int32).Value = If(_priceDisplayContext.VatOverride.HasValue, 1, 0)
                    cmd.Parameters.Add("@recentVatOverride", MySqlDbType.Decimal).Value = _priceDisplayContext.VatOverride.GetValueOrDefault()
                    For i As Integer = 0 To ids.Count - 1
                        cmd.Parameters.Add(idParameters(i), MySqlDbType.Int32).Value = ids(i)
                    Next
                    Using reader As MySqlDataReader = cmd.ExecuteReader()
                        table.Load(reader)
                    End Using
                End Using
            End Using

            rptCatalogRecentlyViewed.DataSource = table
            rptCatalogRecentlyViewed.DataBind()
        Catch ex As Exception
            rptCatalogRecentlyViewed.DataSource = Nothing
            rptCatalogRecentlyViewed.DataBind()
            Try
                KeepStoreLog.Error("catalog-recently-viewed", "Unable to render server-side recent product cards. Error type: " & ex.GetType().Name & ".", Nothing, HttpContext.Current)
            Catch
            End Try
        End Try
    End Sub

    Private Function GetCatalogRecentlyViewedIds(ByVal limit As Integer) As List(Of Integer)
        Dim ids As New List(Of Integer)()
        MergeCatalogRecentIds(ids, Convert.ToString(Session("ks_recent_ids")), limit)
        MergeCatalogRecentIds(ids, Convert.ToString(Session("ks_recent_session")), limit)

        Dim recentCookie As HttpCookie = Request.Cookies("ks_recent")
        If recentCookie IsNot Nothing Then MergeCatalogRecentIds(ids, HttpUtility.UrlDecode(recentCookie.Value), limit)
        Dim sessionCookie As HttpCookie = Request.Cookies("ks_recent_session")
        If sessionCookie IsNot Nothing Then MergeCatalogRecentIds(ids, HttpUtility.UrlDecode(sessionCookie.Value), limit)
        Return ids
    End Function

    Private Sub MergeCatalogRecentIds(ByVal target As List(Of Integer), ByVal raw As String, ByVal limit As Integer)
        If target Is Nothing OrElse String.IsNullOrWhiteSpace(raw) OrElse target.Count >= limit Then Return
        For Each part As String In raw.Split(New Char() {","c}, StringSplitOptions.RemoveEmptyEntries)
            Dim id As Integer = 0
            If Integer.TryParse(part.Trim(), NumberStyles.None, CultureInfo.InvariantCulture, id) AndAlso id > 0 AndAlso Not target.Contains(id) Then
                target.Add(id)
                If target.Count >= limit Then Exit For
            End If
        Next
    End Sub

    Private Sub EnsureCatalogSeo()
        Dim brandName As String = StorefrontSeoTenantContext.BrandName(HttpContext.Current)
        Dim catalogPageTitle As String = "Catalogo prodotti " & brandName
        Dim searchTitleText As String = CatalogSearchDisplayText()
        Dim pageTitle As String = If(searchTitleText.Length > 0, CatalogSearchHeading(searchTitleText) & " - " & brandName, catalogPageTitle)
        Page.Title = pageTitle
        litCatalogTitle.Text = pageTitle
        SeoBuilder.AddOrReplaceMeta(Me.Page, "description", catalogPageTitle & " — cerca articoli, marche e categorie disponibili online.")

        Dim canonical As String = Convert.ToString(Context.Items("KeepStore.CatalogCanonical"))
        If String.IsNullOrEmpty(canonical) Then
            canonical = StorefrontSeoTenantContext.BuildCanonicalUrl(HttpContext.Current, "/articoli.aspx")
        End If

        Dim home As String = StorefrontSeoTenantContext.BuildCanonicalUrl(HttpContext.Current, "/")
        Dim crumbs As IList(Of StorefrontBreadcrumbItem) = StorefrontBreadcrumbItem.ToAbsolute(GetCatalogTaxonomyContext().BreadcrumbItems(), home)
        Dim jsonLd As String = SeoBuilder.BuildSimplePageJsonLd(catalogPageTitle, "Catalogo prodotti", canonical, "CollectionPage", crumbs)
        If litSeoHead IsNot Nothing AndAlso
           litSeoHead.Text.IndexOf("application/ld+json", StringComparison.OrdinalIgnoreCase) < 0 Then
            litSeoHead.Text &= "<script type=""application/ld+json"">" & jsonLd & "</script>"
        End If
    End Sub

    Private Shared Sub SetJsonLdOnMaster(ByVal page As System.Web.UI.Page, ByVal jsonLd As String)
        Try
            Dim seoMaster As ISeoMaster = TryCast(page.Master, ISeoMaster)
            If seoMaster IsNot Nothing Then
                seoMaster.SeoJsonLd = jsonLd
                Return
            End If
        Catch
            ' NOP
        End Try

        Try
            Dim ph As Control = page.Header.FindControl("HeadContent")
            If ph Is Nothing Then
                ' fallback: inject directly in <head>
                ph = page.Header
            End If

            Dim lit As New Literal()
            lit.ID = "litJsonLd"
            lit.Text = "<script type=""application/ld+json"">" & jsonLd & "</script>"
            ph.Controls.Add(lit)
        Catch
            ' NOP
        End Try
    End Sub

    '--- Security helpers (XSS + QueryString validation) ------------------------
    Protected Function H(value As Object) As String
        Return Server.HtmlEncode(Convert.ToString(value))
    End Function

    Protected Function HA(value As Object) As String
        Return System.Web.HttpUtility.HtmlAttributeEncode(Convert.ToString(value))
    End Function

    Private Function BuildInParamsForSds(ByVal idsCsv As String,
                                        ByVal paramPrefix As String,
                                        ByVal pc As System.Web.UI.WebControls.ParameterCollection) As String
        If String.IsNullOrWhiteSpace(idsCsv) Then Return ""

        Dim parts() As String = idsCsv.Split(","c)
        Dim placeholders As New List(Of String)()
        Dim i As Integer = 0

        For Each p As String In parts
            Dim vRaw As String = p.Trim()
            If vRaw = "" Then Continue For

            Dim v As Integer
            If Not Integer.TryParse(vRaw, v) Then Continue For
            If v <= 0 Then Continue For

            Dim name As String = paramPrefix & i.ToString()

            ' Avoid accidental collisions if the same prefix gets reused.
            If pc(name) IsNot Nothing Then
                i += 1
                Continue For
            End If

            placeholders.Add("?" & name)
            pc.Add(New System.Web.UI.WebControls.Parameter(name, TypeCode.Int32, v.ToString()))
            i += 1
        Next

        If placeholders.Count = 0 Then Return ""
        Return String.Join(",", placeholders.ToArray())
    End Function

    ' Escape value for safe inclusion inside MySQL string literals within LIKE patterns.
    Protected Function SqlEscapeLike(value As String, Optional maxLen As Integer = 120) As String
        If value Is Nothing Then Return ""
        Dim v As String = value.Trim()
        If v.Length > maxLen Then v = v.Substring(0, maxLen)
        ' MySqlHelper.EscapeString escapes quotes and backslashes for use inside string literals.
        Return MySql.Data.MySqlClient.MySqlHelper.EscapeString(v)
    End Function

    Private Function QS(key As String, Optional maxLen As Integer = 200) As String
        Dim v As String = Convert.ToString(Request.QueryString(key))
        If v Is Nothing Then Return ""
        v = v.Trim()
        If v.Length > maxLen Then v = v.Substring(0, maxLen)
        Return v
    End Function

    Private Function QSSplit(key As String) As String()
        Dim v As String = QS(key)
        If String.IsNullOrEmpty(v) Then Return New String() {}
        Return v.Split("|"c)
    End Function

    Private Function IsValidMultiIdList(raw As String) As Boolean
        If String.IsNullOrEmpty(raw) Then Return False
        ' Format used in this project: index|id|id|id...
        Return System.Text.RegularExpressions.Regex.IsMatch(raw, "^\d+(\|\d+)+$")
    End Function

    Private Function IsValidIndexAndValue(raw As String) As Boolean
        If String.IsNullOrEmpty(raw) Then Return False
        ' Format: index|value  (value can be numeric or short token)
        If raw.Length > 80 Then Return False
        Return System.Text.RegularExpressions.Regex.IsMatch(raw, "^\d+\|[A-Za-z0-9\-\._% ]+$")
    End Function

    ' UI helper: percentuale sconto (es. "-25%") calcolata in modo robusto.
    Protected Function GetDiscountPercent(oldPriceObj As Object, newPriceObj As Object) As String
        Dim oldD As Decimal = KeepStoreSecurity.SqlCleanDecimal(oldPriceObj, 0D)
        Dim newD As Decimal = KeepStoreSecurity.SqlCleanDecimal(newPriceObj, 0D)

        If oldD <= 0D OrElse newD <= 0D OrElse newD >= oldD Then Return ""

        Dim pctDec As Decimal = ((oldD - newD) / oldD) * 100D
        Dim pct As Integer = CInt(Math.Round(pctDec, 0, MidpointRounding.AwayFromZero))
        If pct <= 0 Then Return ""

        Return "-" & pct.ToString() & "%"
    End Function
    Protected Function HasPromo(ByVal inOffertaObj As Object, ByVal promoObj As Object) As Boolean
        ' InOfferta può arrivare come Boolean, Integer o String
        Dim inOff As Boolean = False
        If inOffertaObj IsNot Nothing AndAlso Not IsDBNull(inOffertaObj) Then
            Try
                If TypeOf inOffertaObj Is Boolean Then
                    inOff = CBool(inOffertaObj)
                Else
                    inOff = (Convert.ToInt32(inOffertaObj) <> 0)
                End If
            Catch
                inOff = False
            End Try
        End If
        If Not inOff Then Return False

        If promoObj Is Nothing OrElse IsDBNull(promoObj) Then Return False
        Dim promoVal As Decimal = KeepStoreSecurity.SqlCleanDecimal(promoObj, 0D)
        Return (promoVal > 0D)
    End Function

    Protected Function GetPriceNewText(ByVal inOffertaObj As Object, ByVal promoObj As Object, ByVal standardObj As Object) As String
        Dim valToShow As Object = standardObj
        If HasPromo(inOffertaObj, promoObj) Then valToShow = promoObj
        Dim d As Decimal = KeepStoreSecurity.SqlCleanDecimal(valToShow, 0D)
        If d <= 0D Then Return ""
        Return d.ToString("C")
    End Function

    Protected Function GetPriceOldText(ByVal inOffertaObj As Object, ByVal promoObj As Object, ByVal standardObj As Object) As String
        If Not HasPromo(inOffertaObj, promoObj) Then Return ""
        Dim d As Decimal = KeepStoreSecurity.SqlCleanDecimal(standardObj, 0D)
        If d <= 0D Then Return ""
        Return d.ToString("C")
    End Function

    Protected Function CatalogAvailabilityText(ByVal dataItem As Object) As String
        Return CatalogAvailabilityModel(dataItem).Text
    End Function

    Protected Function CatalogAvailabilityCss(ByVal dataItem As Object) As String
        Return CatalogAvailabilityModel(dataItem).StatusCssClass
    End Function

    Protected Function CatalogAvailabilityHtml(ByVal dataItem As Object) As String
        Return CatalogAvailabilityModel(dataItem).Html
    End Function

    Protected Function CatalogProductUrl(ByVal dataItem As Object) As String
        Dim id As Integer = UiData.Int(dataItem, "id")
        Dim tcId As Integer = If(CatalogNeedsChoice(dataItem), 0, CatalogTcId(dataItem, False))

        Dim url As String = "articolo.aspx?id=" & HttpUtility.UrlEncode(id.ToString())
        If tcId > 0 Then url &= "&TCid=" & HttpUtility.UrlEncode(tcId.ToString())
        Return ResolveUrl("~/" & url)
    End Function

    Protected Function CatalogCartAddUrl(ByVal dataItem As Object) As String
        Dim id As Integer = UiData.Int(dataItem, "id")
        Dim tcId As Integer = CatalogTcId(dataItem, True)

        Dim url As String = "~/cart_add.aspx?id=" & HttpUtility.UrlEncode(id.ToString()) &
                            "&TCid=" & HttpUtility.UrlEncode(tcId.ToString()) &
                            "&qty=1"
        Return ResolveUrl(url)
    End Function

    Protected Function CatalogNativeCartButtonAttributes(ByVal dataItem As Object) As String
        If Not CatalogPurchasable(dataItem) Then Return " disabled=""disabled"" aria-disabled=""true"""
        If CatalogNeedsChoice(dataItem) Then Return " disabled=""disabled"" aria-disabled=""true"""
        Dim articleId As Integer = UiData.Int(dataItem, "id")
        Dim tcId As Integer = CatalogTcId(dataItem, True)
        Dim existingQuantity As Decimal = GetCatalogCartQuantity(articleId, tcId)
        Dim desiredQuantity As Decimal = If(existingQuantity > 0D, existingQuantity, 1D)
        Dim delta As Decimal = If(existingQuantity > 0D, desiredQuantity - existingQuantity, desiredQuantity)
        Dim requestId As String = CartMutationIdempotencyService.CreateRequestId()
        Dim actionValue As String = CartMutationIdempotencyService.BuildNativeActionValue(articleId, tcId, delta, requestId)
        Return " form=""ksNativeCartForm"" name=""ksCartAction"" value=""" & HA(actionValue) &
               """ data-ks-request-id=""" & HA(requestId) & """ data-ks-cart-url=""" & HA(CatalogCartAddUrl(dataItem)) & """"
    End Function

    ' CATALOG-UNAVAILABLE-BUY-1A: la scheda non e acquistabile solo se la riga porta giacenza e impegnato
    ' della stessa identita che il carrello aggiunge (StockIdentityExact) e il netto e sotto 1 pezzo, lo stesso
    ' calcolo del carrello, che rifiuta ogni aumento oltre il netto. Senza queste colonne resta il pulsante di sempre.
    Protected Function CatalogPurchasable(ByVal dataItem As Object) As Boolean
        If dataItem Is Nothing Then Return True
        If Not (UiData.HasColumn(dataItem, "Giacenza") AndAlso UiData.HasColumn(dataItem, "Impegnata") AndAlso
                UiData.HasColumn(dataItem, "StockIdentityExact")) Then Return True
        ' TAGLIE-COLORI-SITO-1A: articolo con varianti di cui nessuna ha una riga di giacenza: non c'e una variante da comprare.
        If CatalogNeedsChoice(dataItem) AndAlso UiData.Int(dataItem, "StockIdentityExact") <> 1 Then Return False
        If UiData.Int(dataItem, "StockIdentityExact") <> 1 Then Return True
        Dim giacenza As Decimal = KeepStoreSecurity.SqlCleanDecimal(UiData.Get(dataItem, "Giacenza"), 0D)
        Dim impegnata As Decimal = KeepStoreSecurity.SqlCleanDecimal(UiData.Get(dataItem, "Impegnata"), 0D)
        Return OrderInventoryAvailabilityService.CalculateNetAvailableQuantity(giacenza, impegnata) >= 1D
    End Function

    Protected Function CatalogNeedsChoice(ByVal dataItem As Object) As Boolean
        Return dataItem IsNot Nothing AndAlso KeepStoreVariantChoice.Required(UiData.Int(dataItem, "id"))
    End Function

    ' Acquistabile, ma solo dopo la scelta di taglia e colore nella scheda.
    Protected Function CatalogChooses(ByVal dataItem As Object) As Boolean
        Return CatalogNeedsChoice(dataItem) AndAlso CatalogPurchasable(dataItem)
    End Function

    Private Function CatalogAvailabilityModel(ByVal dataItem As Object) As AvailabilityDisplayModel
        If CatalogNeedsChoice(dataItem) AndAlso Not CatalogPurchasable(dataItem) AndAlso
           UiData.HasColumn(dataItem, "StockIdentityExact") AndAlso UiData.Int(dataItem, "StockIdentityExact") <> 1 Then
            ' I pezzi sono sulla riga senza variante, che non si vende.
            Return AvailabilityDisplayHelper.BuildFromValues(0D, 0D, 0D, 0D, 0D, HttpContext.Current)
        End If
        Return AvailabilityDisplayHelper.BuildFromDataItem(dataItem, HttpContext.Current)
    End Function

    Protected Function CatalogBuyButtonClass(ByVal dataItem As Object, ByVal baseClass As String) As String
        Return If(CatalogPurchasable(dataItem), baseClass, baseClass & " ks-card-buy-unavailable")
    End Function

    Protected Function CatalogBuyButtonLabel(ByVal dataItem As Object, ByVal purchasableLabel As String) As String
        Return If(CatalogPurchasable(dataItem), purchasableLabel, "Non disponibile")
    End Function

    Protected Function CatalogCardCss(ByVal dataItem As Object) As String
        Dim qty As Decimal = GetCatalogCartQuantity(UiData.Int(dataItem, "id"), CatalogTcId(dataItem, True))
        Dim cssClass As String = "card-product ks-catalog-card"
        If qty > 0D Then cssClass = AddCatalogCssClass(cssClass, "ks-card-in-cart")
        Return cssClass
    End Function

    Protected Function CatalogQuantityBoxCss(ByVal dataItem As Object) As String
        Dim qty As Decimal = GetCatalogCartQuantity(UiData.Int(dataItem, "id"), CatalogTcId(dataItem, True))
        Dim cssClass As String = "d-flex align-items-center gap-2 mt-2 ks-catalog-card-actions"
        If qty > 0D Then cssClass = AddCatalogCssClass(cssClass, "ks-cart-qty-present")
        Return cssClass
    End Function

    Protected Function CatalogQuantityInputCss(ByVal dataItem As Object) As String
        Dim qty As Decimal = GetCatalogCartQuantity(UiData.Int(dataItem, "id"), CatalogTcId(dataItem, True))
        Dim cssClass As String = "form-control form-control-sm ks-qty"
        If qty > 0D Then cssClass = AddCatalogCssClass(cssClass, "ks-cart-qty-input-present")
        Return cssClass
    End Function

    Protected Function CatalogQuantityInputExistingQty(ByVal dataItem As Object) As String
        Dim qty As Decimal = GetCatalogCartQuantity(UiData.Int(dataItem, "id"), CatalogTcId(dataItem, True))
        If qty <= 0D Then Return String.Empty
        Return FormatCatalogCartQuantity(qty)
    End Function

    Protected Function CatalogQuantityInputValue(ByVal dataItem As Object) As String
        Dim qty As Decimal = GetCatalogCartQuantity(UiData.Int(dataItem, "id"), CatalogTcId(dataItem, True))
        If qty > 0D Then Return FormatCatalogCartQuantity(qty)
        Return "1"
    End Function

    Protected Function CatalogQuantityBoxAttributes(ByVal dataItem As Object) As String
        Dim qty As Decimal = GetCatalogCartQuantity(UiData.Int(dataItem, "id"), CatalogTcId(dataItem, True))
        If qty <= 0D Then Return String.Empty

        Dim label As String = "Nel carrello: " & FormatCatalogCartQuantity(qty)
        Return " title=""" & HA(label) & """ aria-label=""" & HA(label) & """"
    End Function

    Protected Function CatalogWishlistAddUrl(ByVal dataItem As Object) As String
        Dim id As Integer = UiData.Int(dataItem, "id")
        Dim tcId As Integer = CatalogTcId(dataItem, False)

        Dim url As String = "~/wishlist_add.aspx?id=" & HttpUtility.UrlEncode(id.ToString())
        If tcId > 0 Then url &= "&TCid=" & HttpUtility.UrlEncode(tcId.ToString())
        Return ResolveUrl(url)
    End Function

    Protected Function CatalogCategoryLabel(ByVal dataItem As Object) As String
        Dim label As String = UiData.Str(dataItem, "TipologieDescrizione")
        If String.IsNullOrWhiteSpace(label) Then label = UiData.Str(dataItem, "CategorieDescrizione")
        If String.IsNullOrWhiteSpace(label) Then label = UiData.Str(dataItem, "SettoriDescrizione")
        Return If(label, String.Empty).Trim()
    End Function

    Private Function CatalogTcId(ByVal dataItem As Object, ByVal fallbackMinusOne As Boolean) As Integer
        If catalogPromotionActive AndAlso UiData.HasColumn(dataItem, "PromotionTCId") Then
            Dim promotionTcId As Integer = UiData.Int(dataItem, "PromotionTCId")
            If promotionTcId > 0 Then Return promotionTcId
        End If

        Dim tcId As Integer = UiData.Int(dataItem, "TCid")
        If tcId <= 0 Then tcId = UiData.Int(dataItem, "TCId")
        If tcId <= 0 AndAlso fallbackMinusOne Then Return -1
        If tcId <= 0 Then Return 0
        Return tcId
    End Function

    Private Function GetCatalogCartQuantity(ByVal articleId As Integer, ByVal tcId As Integer) As Decimal
        If articleId <= 0 Then Return 0D
        Try
            Dim cartState As CartStateSnapshotProvider = CartStateSnapshotProvider.GetCurrent(HttpContext.Current)
            ' Con le varianti la scheda e dell'articolo: nel carrello contano tutte le taglie e i colori.
            If KeepStoreVariantChoice.Required(articleId) Then Return cartState.GetArticleQuantity(articleId)
            Return cartState.GetQuantity(articleId, tcId)
        Catch
            Return 0D
        End Try
    End Function

    Private Function FormatCatalogCartQuantity(ByVal qty As Decimal) As String
        If Decimal.Truncate(qty) = qty Then Return qty.ToString("0", System.Globalization.CultureInfo.GetCultureInfo("it-IT"))
        Return qty.ToString("0.##", System.Globalization.CultureInfo.GetCultureInfo("it-IT"))
    End Function

    Private Function AddCatalogCssClass(ByVal cssClass As String, ByVal className As String) As String
        If String.IsNullOrWhiteSpace(className) Then Return If(cssClass, String.Empty)
        If String.IsNullOrWhiteSpace(cssClass) Then Return className

        Dim classes As String() = Regex.Split(cssClass.Trim(), "\s+")
        For Each item As String In classes
            If String.Equals(item, className, StringComparison.Ordinal) Then Return cssClass
        Next

        Return cssClass.Trim() & " " & className
    End Function

    Protected Function CatalogBrandCodeLabel(ByVal dataItem As Object) As String
        Dim parts As New List(Of String)()
        Dim brand As String = UiData.Str(dataItem, "MarcheDescrizione")
        Dim code As String = UiData.Str(dataItem, "Codice")
        If Not String.IsNullOrWhiteSpace(brand) Then parts.Add(ThemeManager.CompactText(brand, 28))
        If Not String.IsNullOrWhiteSpace(code) Then parts.Add("Cod. " & ThemeManager.CompactText(code, 24))
        Return String.Join(" - ", parts.ToArray())
    End Function

    Protected Function CatalogPriceText(ByVal dataItem As Object) As String
        Return CatalogPriceTextFor(dataItem, True)
    End Function

    Private Function CatalogPriceTextFor(ByVal dataItem As Object, ByVal restrictToCatalogCampaign As Boolean) As String
        If Not EnsureCatalogPriceDisplayContext() Then Return UiPriceFormatter.PriceOnRequestText
        Dim promoModel As ProductPromotionDisplayModel = CatalogPromotionModel(dataItem, restrictToCatalogCampaign)
        Dim promoPriceNet As Decimal = 0D
        Dim promoPriceGross As Decimal = 0D
        Dim inPromotion As Integer = 0
        If promoModel IsNot Nothing AndAlso promoModel.HasDefaultQuantityOffer Then
            promoPriceNet = promoModel.BestDefaultQuantityPriceNet
            promoPriceGross = promoModel.BestDefaultQuantityPriceGross
            inPromotion = 1
        End If
        Return UiPriceFormatter.RenderContextPriceText(UiData.Get(dataItem, "Prezzo"),
                                                       UiData.Get(dataItem, "PrezzoIvato"),
                                                       promoPriceNet, promoPriceGross, inPromotion,
                                                       _priceDisplayContext)
    End Function

    Protected Function CatalogPriceHtml(ByVal dataItem As Object) As String
        Return CatalogPriceHtmlFor(dataItem, True)
    End Function

    Protected Function RecentCatalogPriceHtml(ByVal dataItem As Object) As String
        Return CatalogPriceHtmlFor(dataItem, False)
    End Function

    Private Function CatalogPriceHtmlFor(ByVal dataItem As Object, ByVal restrictToCatalogCampaign As Boolean) As String
        If Not EnsureCatalogPriceDisplayContext() Then Return UiPriceFormatter.PriceOnRequestHtml()
        Dim basePriceNet As Decimal = KeepStoreSecurity.SqlCleanDecimal(UiData.Get(dataItem, "Prezzo"), 0D)
        Dim basePriceGross As Decimal = KeepStoreSecurity.SqlCleanDecimal(UiData.Get(dataItem, "PrezzoIvato"), 0D)
        Dim promoPriceNet As Decimal = 0D
        Dim promoPriceGross As Decimal = 0D
        Dim inPromotion As Integer = 0

        Dim promoModel As ProductPromotionDisplayModel = CatalogPromotionModel(dataItem, restrictToCatalogCampaign)
        If promoModel IsNot Nothing AndAlso promoModel.HasDefaultQuantityOffer Then
            promoPriceNet = promoModel.BestDefaultQuantityPriceNet
            promoPriceGross = promoModel.BestDefaultQuantityPriceGross
            inPromotion = 1
        End If

        Return UiPriceFormatter.RenderContextPriceHtml(basePriceNet,
                                                basePriceGross,
                                                promoPriceNet,
                                                promoPriceGross,
                                                inPromotion,
                                                _priceDisplayContext)
    End Function

    Private Function BuildProductCardModel(ByVal dataItem As Object) As ProductCardModel
        Dim imageUrl As String = StorefrontCardImage.CardUrl(StorefrontProductImageSlots.CoverUrl(dataItem))
        If String.IsNullOrWhiteSpace(imageUrl) Then imageUrl = ThemeManager.PlaceholderProductImageUrl()

        Dim descriptionText As String = UiData.Str(dataItem, "Descrizione2")
        If String.IsNullOrWhiteSpace(descriptionText) Then descriptionText = UiData.Str(dataItem, "DescrizioneLunga")
        descriptionText = ThemeManager.CompactText(descriptionText, 180)

        Dim promoModel As ProductPromotionDisplayModel = CatalogPromotionModel(dataItem)
        Dim hasPromotion As Boolean = (promoModel IsNot Nothing AndAlso promoModel.HasOffers)
        Dim hasDefaultQuantityPromo As Boolean = (promoModel IsNot Nothing AndAlso promoModel.HasDefaultQuantityOffer)
        Dim basePrice As Decimal = CatalogBasePrice(dataItem)
        Dim oldPriceText As String = ""
        Dim badgeText As String = ""
        Dim promoSummaryHtml As String = ProductPromotionDisplayHelper.RenderCatalogSummaryHtml(promoModel, _priceDisplayContext.IsVatExcluded)

        ' Sconto MOSTRATO (prezzo barrato, bollino con la percentuale, prezzo rosso): regola unica di presentazione, la stessa della HOME.
        ' Il prezzo da pagare (PriceText) resta quello promozionale anche quando lo sconto e sotto soglia.
        Dim defaultQuantityPromoPrice As Decimal = If(hasDefaultQuantityPromo, CatalogDefaultQuantityPromoPrice(promoModel), 0D)
        Dim showsDiscount As Boolean = hasDefaultQuantityPromo AndAlso StorefrontPriceState.ShowsDiscount(basePrice, defaultQuantityPromoPrice)
        If showsDiscount Then
            oldPriceText = UiPriceFormatter.FormatStorefrontAmount(basePrice)
            badgeText = If(promoModel.BestDefaultQuantityDiscountPercent > 0,
                           "-" & promoModel.BestDefaultQuantityDiscountPercent.ToString() & "%",
                           GetDiscountPercent(basePrice, defaultQuantityPromoPrice))
            If String.IsNullOrWhiteSpace(badgeText) Then badgeText = "Offerta"
        ElseIf hasPromotion AndAlso (Not hasDefaultQuantityPromo OrElse promoModel.HasQuantityTierOffer) Then
            badgeText = "Quantità"
        End If

        Dim isRefurbished As Boolean = UiData.Int(dataItem, "Ricondizionato") = 1

        Dim availability As AvailabilityDisplayModel = CatalogAvailabilityModel(dataItem)

        Dim model As New ProductCardModel()
        model.ProductId = UiData.Int(dataItem, "id")
        model.TCId = CatalogTcId(dataItem, True)
        model.ProductName = UiData.Str(dataItem, "Descrizione1")
        model.ProductCode = UiData.Str(dataItem, "Codice")
        model.ProductUrl = CatalogProductUrl(dataItem)
        model.ImageUrl = imageUrl
        model.HoverImageUrl = StorefrontCardImage.CardUrl(StorefrontProductImageSlots.HoverUrl(dataItem))
        model.BrandName = UiData.Str(dataItem, "MarcheDescrizione")
        model.CategoryName = CatalogCategoryLabel(dataItem)
        model.PriceText = CatalogPriceText(dataItem)
        model.OldPriceText = oldPriceText
        model.PriceStateClass = StorefrontPriceState.CssClass(
            Not CatalogPricesReserved AndAlso Not String.Equals(model.PriceText, UiPriceFormatter.PriceOnRequestText, StringComparison.Ordinal), showsDiscount)
        model.BadgeText = badgeText
        model.PromoSummaryHtml = promoSummaryHtml
        model.IsOnSale = hasPromotion
        model.IsAvailable = availability.IsAvailable
        model.AvailabilityText = availability.Text
        model.AvailabilityHtml = availability.Html
        model.Availability = availability
        model.IsArticleLevelRow = (CatalogTcId(dataItem, False) <= 0)
        model.IsDemoMode = True
        model.CartUrl = CatalogCartAddUrl(dataItem)
        model.WishlistUrl = CatalogWishlistAddUrl(dataItem)
        model.QuickViewTarget = "#quickView"
        model.CompareTarget = "#compare"
        model.DescriptionText = descriptionText
        model.AvailabilityCss = availability.StatusCssClass
        model.IsRefurbished = isRefurbished
        model.RefurbishedText = If(isRefurbished, "Ricondizionato", "")
        model.ShowQuickActions = True
        model.ShowWishlist = True
        model.ShowCompare = True
        model.ShowQuickView = True
        model.ShowAddToCart = True
        model.Purchasable = CatalogPurchasable(dataItem)
        model.ChooseVariant = CatalogChooses(dataItem)
        If CatalogPricesReserved Then model.LoginUrl = HttpUtility.HtmlDecode(CatalogLoginUrl(dataItem))
        model.ShowMultiSelect = False
        model.QuantityText = "1"
        ' Anteprima rapida: gli stessi testi (prezzo e prezzo precedente) appena assegnati alla scheda, senza una seconda lettura.
        model.ActionDataAttributes = BuildCatalogActionDataAttributes(dataItem, model.PriceText, oldPriceText)
        Return model
    End Function

    Protected Function CatalogPromoBadgeHtml(ByVal dataItem As Object) As String
        Return CatalogPromoBadgeHtmlFor(dataItem, True)
    End Function

    Protected Function RecentCatalogPromoBadgeHtml(ByVal dataItem As Object) As String
        Return CatalogPromoBadgeHtmlFor(dataItem, False)
    End Function

    Private Function CatalogPromoBadgeHtmlFor(ByVal dataItem As Object, ByVal restrictToCatalogCampaign As Boolean) As String
        Dim promoModel As ProductPromotionDisplayModel = CatalogPromotionModel(dataItem, restrictToCatalogCampaign)
        If promoModel IsNot Nothing AndAlso promoModel.HasOffers Then
            Dim modelText As String = If(promoModel.HasDefaultQuantityOffer,
                                         If(promoModel.BestDefaultQuantityDiscountPercent > 0,
                                            "-" & promoModel.BestDefaultQuantityDiscountPercent.ToString() & "%",
                                            "Offerta"),
                                         "Quantità")
            Return "<div class='box-sale-wrap pst-default'><p class='small-text'>Promo</p><p class='title-sidebar-2'>" & Server.HtmlEncode(modelText) & "</p></div>"
        End If
        Return ""
    End Function

    Protected Function CatalogPromoDetailsHtml(ByVal dataItem As Object) As String
        If Not EnsureCatalogPriceDisplayContext() Then Return String.Empty
        Return ProductPromotionDisplayHelper.RenderCatalogSummaryHtml(CatalogPromotionModel(dataItem), _priceDisplayContext.IsVatExcluded)
    End Function

    Protected Function RecentCatalogPromoDetailsHtml(ByVal dataItem As Object) As String
        If Not EnsureCatalogPriceDisplayContext() Then Return String.Empty
        Return ProductPromotionDisplayHelper.RenderCatalogSummaryHtml(CatalogPromotionModel(dataItem, False), _priceDisplayContext.IsVatExcluded)
    End Function

    Private Function CatalogPromotionModel(ByVal dataItem As Object,
                                           Optional ByVal restrictToCatalogCampaign As Boolean = True) As ProductPromotionDisplayModel
        If dataItem Is Nothing OrElse Not EnsureCatalogPriceDisplayContext() Then Return Nothing

        Try
            Dim articleId As Integer = UiData.Int(dataItem, "id")
            Dim tcId As Integer = CatalogTcId(dataItem, True)
            Dim companyId As Integer = CurrentAziendaId()
            Dim listino As Integer = CurrentListinoId()
            If articleId <= 0 OrElse companyId <= 0 OrElse listino <= 0 Then Return Nothing

            Dim eligibilityContext As ProductPromotionEligibilityContext =
                ProductPromotionEligibilityResolver.CreateContext(HttpContext.Current,
                                                                  companyId,
                                                                  listino,
                                                                  If(restrictToCatalogCampaign AndAlso catalogPromotionActive, catalogPromotionCampaignId, 0))
            Dim baseNet As Decimal = KeepStoreSecurity.SqlCleanDecimal(UiData.Get(dataItem, "Prezzo"), 0D)
            Dim effectiveGross As Decimal = KeepStoreSecurity.SqlCleanDecimal(UiData.Get(dataItem, "PrezzoIvato"), 0D)
            If CatalogPricesReserved OrElse _priceDisplayContext.PricesHidden Then Return ProductPromotionDisplayHelper.BuildWithoutOffers(baseNet, effectiveGross, _priceDisplayContext.IsVatExcluded)
            Dim cacheKey As String = articleId.ToString(CultureInfo.InvariantCulture) & ":" &
                tcId.ToString(CultureInfo.InvariantCulture) & ":" & eligibilityContext.CacheKey & ":" &
                baseNet.ToString(CultureInfo.InvariantCulture) & ":" & effectiveGross.ToString(CultureInfo.InvariantCulture) & ":" &
                _priceDisplayContext.IsVatExcluded.ToString()
            If catalogPromotionCache.ContainsKey(cacheKey) Then Return catalogPromotionCache(cacheKey)

            Dim model As ProductPromotionDisplayModel = ProductPromotionDisplayHelper.BuildForProduct(
                ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString,
                articleId,
                tcId,
                eligibilityContext,
                baseNet,
                effectiveGross,
                _priceDisplayContext.IsVatExcluded)

            If model IsNot Nothing AndAlso
               model.ResolutionState = ProductPromotionDisplayResolutionState.TechnicalError Then
                If restrictToCatalogCampaign AndAlso catalogPromotionActive Then
                    catalogPromotionTechnicalError = True
                    ShowPromotionCatalogMessage("Le offerte non sono temporaneamente disponibili. Riprova tra poco.")
                End If
                Return model
            End If

            catalogPromotionCache(cacheKey) = model
            Return model
        Catch ex As Exception
            If restrictToCatalogCampaign AndAlso catalogPromotionActive Then
                catalogPromotionTechnicalError = True
                ShowPromotionCatalogMessage("Le offerte non sono temporaneamente disponibili. Riprova tra poco.")
                Try
                    KeepStoreLog.Error("storefront-promotion-catalog",
                                       "Promotion card eligibility failed. Error type: " & ex.GetType().Name & ".",
                                       Nothing,
                                       HttpContext.Current)
                Catch
                End Try
            End If
            Return Nothing
        End Try
    End Function

    Protected Function CatalogActionDataAttributes(ByVal dataItem As Object) As String
        ' Scheda in linea: prezzo e prezzo precedente dalla STESSA lettura della promozione (stessa regola di CatalogPriceHtmlFor).
        Dim priceText As String = UiPriceFormatter.PriceOnRequestText
        Dim oldPriceText As String = String.Empty
        If EnsureCatalogPriceDisplayContext() Then
            Dim promoModel As ProductPromotionDisplayModel = CatalogPromotionModel(dataItem, True)
            Dim promoPriceNet As Decimal = 0D
            Dim promoPriceGross As Decimal = 0D
            Dim inPromotion As Integer = 0
            If promoModel IsNot Nothing AndAlso promoModel.HasDefaultQuantityOffer Then
                promoPriceNet = promoModel.BestDefaultQuantityPriceNet
                promoPriceGross = promoModel.BestDefaultQuantityPriceGross
                inPromotion = 1
            End If
            priceText = UiPriceFormatter.RenderContextPriceText(UiData.Get(dataItem, "Prezzo"), UiData.Get(dataItem, "PrezzoIvato"),
                                                                promoPriceNet, promoPriceGross, inPromotion, _priceDisplayContext)
            oldPriceText = UiPriceFormatter.RenderContextOldPriceText(UiData.Get(dataItem, "Prezzo"), UiData.Get(dataItem, "PrezzoIvato"),
                                                                      promoPriceNet, promoPriceGross, inPromotion, _priceDisplayContext)
        End If
        Return BuildCatalogActionDataAttributes(dataItem, priceText, oldPriceText)
    End Function

    Protected Function RecentCatalogActionDataAttributes(ByVal dataItem As Object) As String
        ' I visti di recente non aprono l'anteprima rapida: nessun prezzo precedente.
        Return BuildCatalogActionDataAttributes(dataItem, CatalogPriceTextFor(dataItem, False), String.Empty)
    End Function

    Private Function BuildCatalogActionDataAttributes(ByVal dataItem As Object, ByVal priceText As String, ByVal oldPriceText As String) As String
        Dim title As String = UiData.Str(dataItem, "Descrizione1")
        Dim descr As String = UiData.Str(dataItem, "Descrizione2")
        If String.IsNullOrWhiteSpace(descr) Then descr = UiData.Str(dataItem, "DescrizioneLunga")

        Dim attrs As New StringBuilder()
        attrs.Append(" data-ks-id=""").Append(HA(UiData.Int(dataItem, "id"))).Append("""")
        attrs.Append(" data-ks-tcid=""").Append(HA(CatalogTcId(dataItem, True))).Append("""")
        attrs.Append(" data-ks-title=""").Append(HA(title)).Append("""")
        attrs.Append(" data-ks-brand=""").Append(HA(UiData.Str(dataItem, "MarcheDescrizione"))).Append("""")
        attrs.Append(" data-ks-category=""").Append(HA(CatalogCategoryLabel(dataItem))).Append("""")
        attrs.Append(" data-ks-code=""").Append(HA(UiData.Str(dataItem, "Codice"))).Append("""")
        attrs.Append(" data-ks-url=""").Append(HA(CatalogProductUrl(dataItem))).Append("""")
        attrs.Append(" data-ks-img=""").Append(HA(StorefrontProductImageSlots.CoverUrl(dataItem))).Append("""")
        attrs.Append(" data-ks-price=""").Append(HA(priceText)).Append("""")
        If Not String.IsNullOrEmpty(oldPriceText) Then attrs.Append(" data-ks-old-price=""").Append(HA(oldPriceText)).Append("""")
        attrs.Append(" data-ks-available=""").Append(HA(CatalogAvailabilityText(dataItem))).Append("""")
        If CatalogPricesReserved Then
            attrs.Append(" data-ks-purchasable=""login""")
        Else
            If Not CatalogPurchasable(dataItem) Then attrs.Append(" data-ks-purchasable=""0""")
        End If
        If CatalogNeedsChoice(dataItem) Then attrs.Append(" data-ks-choose=""1""")
        If Not CatalogPricesReserved Then attrs.Append(" data-ks-cart-url=""").Append(HA(CatalogCartAddUrl(dataItem))).Append("""")
        Dim cartQty As Decimal = GetCatalogCartQuantity(UiData.Int(dataItem, "id"), CatalogTcId(dataItem, True))
        If cartQty > 0D Then attrs.Append(" data-ks-existing-cart-qty=""").Append(HA(FormatCatalogCartQuantity(cartQty))).Append("""")
        attrs.Append(" data-ks-description=""").Append(HA(ThemeManager.CompactText(descr, 180))).Append("""")
        Return attrs.ToString()
    End Function

    Private Function CatalogBasePrice(ByVal dataItem As Object) As Decimal
        If Not EnsureCatalogPriceDisplayContext() Then Return 0D
        Return _priceDisplayContext.SelectPrice(
            KeepStoreSecurity.SqlCleanDecimal(UiData.Get(dataItem, "Prezzo"), 0D),
            KeepStoreSecurity.SqlCleanDecimal(UiData.Get(dataItem, "PrezzoIvato"), 0D)).GetValueOrDefault()
    End Function

    Private Function CatalogDefaultQuantityPromoPrice(ByVal model As ProductPromotionDisplayModel) As Decimal
        If model Is Nothing OrElse Not model.HasDefaultQuantityOffer OrElse Not EnsureCatalogPriceDisplayContext() Then Return 0D
        Return _priceDisplayContext.SelectPromoPrice(model.BestDefaultQuantityPriceNet,
                                                     model.BestDefaultQuantityPriceGross).GetValueOrDefault()
    End Function

    Private Function CurrentAziendaId() As Integer
        Dim value As Integer = 0
        If Session("AziendaID") IsNot Nothing AndAlso Integer.TryParse(Convert.ToString(Session("AziendaID")), value) AndAlso value > 0 Then Return value
        If Session("AziendaId") IsNot Nothing AndAlso Integer.TryParse(Convert.ToString(Session("AziendaId")), value) AndAlso value > 0 Then Return value
        If Session("AziendeId") IsNot Nothing AndAlso Integer.TryParse(Convert.ToString(Session("AziendeId")), value) AndAlso value > 0 Then Return value
        Return 0
    End Function

    Private Function CurrentListinoId() As Integer
        If Not EnsureCatalogPriceDisplayContext() Then Return 0
        Return _priceDisplayContext.PriceListId
    End Function

    Private Function EnsureCatalogPriceDisplayContext() As Boolean
        If catalogPriceDisplayContextFailed Then Return False
        If _priceDisplayContext Is Nothing Then
            _priceDisplayContext = StorefrontPriceDisplayContextProvider.GetCurrent(HttpContext.Current)
        End If
        If _priceDisplayContext IsNot Nothing AndAlso
           _priceDisplayContext.CompanyId = CurrentAziendaId() AndAlso
           _priceDisplayContext.CompanyId > 0 AndAlso _priceDisplayContext.PriceListId > 0 Then Return True

        ' CompleteRequest alone does not stop the WebForms lifecycle: suppress
        ' automatic selection and all subsequent price binding as well.
        catalogPriceDisplayContextFailed = True
        Response.StatusCode = 421
        Response.TrySkipIisCustomErrors = True
        lvProdotti.Visible = False
        lblPrezzi.Visible = False
        rptCatalogRecentlyViewed.Visible = False
        ksMultiFooter.Visible = False
        DataList1.Visible = False
        DataList2.Visible = False
        DataList3.Visible = False
        DataList4.Visible = False
        filtritagliaecolore.Visible = False
        HttpContext.Current.ApplicationInstance.CompleteRequest()
        Return False
    End Function

    Private Sub CatalogDataSource_Selecting(ByVal sender As Object, ByVal e As SqlDataSourceSelectingEventArgs) _
        Handles sdsArticoli.Selecting, sdsMarche.Selecting, sdsTipologie.Selecting, sdsGruppo.Selecting, sdsSottogruppo.Selecting
        If Not EnsureCatalogPriceDisplayContext() OrElse catalogQuantityOnePriceFailed Then
            e.Cancel = True
            Return
        End If
        ' SITE-CATALOG-LIST-PAGING-1A: only the listing command (its text is the full SQL); the window is the one the ListView
        ' slices right after this select. No window or paging switched off: the full SQL of before.
        Dim isListingCommand As Boolean = e.Command IsNot Nothing AndAlso
            String.Equals(e.Command.CommandText, Me.sdsArticoli.SelectCommand, StringComparison.Ordinal)
        If isListingCommand Then catalogListingPagedBound = False
        If isListingCommand AndAlso Not catalogListingPagingDisabled AndAlso Not String.IsNullOrEmpty(catalogPagedListingSql) AndAlso
            String.Equals(catalogPagedListingSource, e.Command.CommandText, StringComparison.Ordinal) Then
            Dim pageWindow As Long() = CatalogListingPageSql.Window(CType(Me.lvProdotti, IPageableItemContainer).StartRowIndex,
                                                                      CType(Me.lvProdotti, IPageableItemContainer).MaximumRows)
            If pageWindow IsNot Nothing Then
                e.Command.CommandText = catalogPagedListingSql
                Dim firstParam As System.Data.Common.DbParameter = e.Command.CreateParameter()
                firstParam.ParameterName = "ksPageFirst"
                firstParam.DbType = System.Data.DbType.Int64
                firstParam.Value = pageWindow(0)
                e.Command.Parameters.Add(firstParam)
                Dim lastParam As System.Data.Common.DbParameter = e.Command.CreateParameter()
                lastParam.ParameterName = "ksPageLast"
                lastParam.DbType = System.Data.DbType.Int64
                lastParam.Value = pageWindow(1)
                e.Command.Parameters.Add(lastParam)
                catalogListingPagedBound = True
            End If
        End If
        ' CATALOG-SEARCH-FACET-COUNT-1A: il segnaposto delle query dei filtri diventa l'elenco degli id trovati; se non si possono
        ' leggere i filtri non si mostrano (i risultati restano), mai una query con il segnaposto.
        If e.Command IsNot Nothing AndAlso e.Command.CommandText IsNot Nothing AndAlso e.Command.CommandText.Contains(CatalogSearchIdsMarker) Then
            Dim ids As String = CatalogSearchIdList(e.Command)
            If ids Is Nothing Then
                e.Cancel = True
            Else
                e.Command.CommandText = e.Command.CommandText.Replace(CatalogSearchIdsMarker, ids)
            End If
        End If
        ' SITE-PERF-2C5: solo la query dei risultati porta questo commento. Lettura non riuscita o troppi id: commento lasciato,
        ' query di prima (mai risultati annullati); nessun id: IN (NULL), nessuna riga come la condizione di ricerca.
        If e.Command IsNot Nothing AndAlso e.Command.CommandText IsNot Nothing AndAlso e.Command.CommandText.Contains(CatalogSearchIdFilterMarker) Then
            Dim filterIds As String = CatalogSearchIdList(e.Command)
            If filterIds IsNot Nothing AndAlso catalogSearchIdsCount <= MaximumCatalogSearchIdFilter Then
                e.Command.CommandText = e.Command.CommandText.Replace(CatalogSearchIdFilterMarker, " AND vsuperarticoli.id IN (" & filterIds & ") ")
            End If
        End If
    End Sub

    ' Id (solo interi) degli articoli trovati dalla condizione dei risultati sullo stesso listino, una volta per richiesta: la query
    ' dei gruppi gira una volta (DataList1). Nessun id -> NULL (IN (NULL): nessuna riga); errore -> Nothing.
    Private Function CatalogSearchIdList(ByVal facetCommand As System.Data.Common.DbCommand) As String
        If catalogSearchIdsCache Is Nothing Then
            catalogSearchIdsCache = String.Empty
            Try
                Dim ids As New List(Of String)()
                Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                    Using cmd As New MySqlCommand(catalogSearchIdsSql, conn)
                        For Each p As System.Data.Common.DbParameter In facetCommand.Parameters
                            cmd.Parameters.AddWithValue(p.ParameterName, p.Value)
                        Next
                        conn.Open()
                        Using reader As MySqlDataReader = cmd.ExecuteReader()
                            While reader.Read()
                                ids.Add(Convert.ToInt64(reader.GetValue(0), CultureInfo.InvariantCulture).ToString(CultureInfo.InvariantCulture))
                            End While
                        End Using
                    End Using
                End Using
                catalogSearchIdsCount = ids.Count
                catalogSearchIdsCache = If(ids.Count = 0, "NULL", String.Join(",", ids))
            Catch ex As Exception
                catalogSearchIdsCache = String.Empty
                KeepStoreLog.Error("catalog-search-facets", "Unable to load the search ids of the side filters. Error type: " & ex.GetType().Name & ".", Nothing, HttpContext.Current)
            End Try
        End If
        If catalogSearchIdsCache.Length = 0 Then Return Nothing
        Return catalogSearchIdsCache
    End Function

    Private Function EnsureCatalogPromotionEligibility(ByVal listino As Integer) As Boolean
        If Not catalogEligibilityPreloaded Then
            catalogEligibilityPreloaded = True
            Try
                catalogEligibilityContext = ProductPromotionEligibilityResolver.CreateContext(
                    HttpContext.Current, CurrentAziendaId(), listino,
                    If(catalogPromotionActive, catalogPromotionCampaignId, 0))
                catalogEligibilityStatus = ProductPromotionEligibilityResolver.PreloadStatus(
                    ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString,
                    catalogEligibilityContext)
            Catch
                catalogEligibilityStatus = ProductPromotionEligibilityLoadStatus.TechnicalError
            End Try
        End If
        Return catalogEligibilityStatus = ProductPromotionEligibilityLoadStatus.Success
    End Function

    Private Function BuildCatalogQuantityOneDisplayPriceSql(ByVal effectiveBaseGrossSql As String) As String
        Return StorefrontEffectivePriceSqlBuilder.BuildQuantityOneDisplayPriceExpression(
            effectiveBaseGrossSql, _priceDisplayContext.IsVatExcluded, False)
    End Function

    Private Sub FailCatalogQuantityOnePrices()
        catalogQuantityOnePriceFailed = True
        SetCatalogCountText(0, False)
        lvProdotti.Visible = False
        ksMultiFooter.Visible = False
        DataList1.Visible = False
        DataList2.Visible = False
        DataList3.Visible = False
        DataList4.Visible = False
        filtritagliaecolore.Visible = False
        ShowPromotionCatalogMessage("I prezzi non sono temporaneamente disponibili. Riprova tra poco.")
    End Sub


    ' SITE-CATALOG-FACET-CACHE-1A: switch in appSettings, on when missing; "false" turns the facet cache off.
    Private Shared Function CatalogFacetCacheEnabled() As Boolean
        Dim value As String = ConfigurationManager.AppSettings("KeepStoreCatalogFacetCacheEnabled")
        If String.IsNullOrWhiteSpace(value) Then Return True
        Return Not String.Equals(value.Trim(), "false", StringComparison.OrdinalIgnoreCase)
    End Function

    ' Only the parameters the facet SQL uses, so the cache key does not change with choices the SQL does not read.
    Private Shared Sub CopyUsedParams(ByVal src As ParameterCollection, ByVal facetSource As SqlDataSource)
        Dim dst As ParameterCollection = facetSource.SelectParameters
        dst.Clear()
        For Each p As Parameter In src
            If Not CatalogBrandFacetSql.UsesParameter(facetSource.SelectCommand, p.Name) Then Continue For
            Dim np As New Parameter(p.Name, p.Type)
            np.DefaultValue = p.DefaultValue
            np.Direction = p.Direction
            np.ConvertEmptyStringToNull = p.ConvertEmptyStringToNull
            dst.Add(np)
        Next
    End Sub

    Private Shared Sub CopyParams(ByVal src As ParameterCollection, ByVal dst As ParameterCollection)
        dst.Clear()
        For Each p As Parameter In src
            Dim np As New Parameter(p.Name, p.Type)
            np.DefaultValue = p.DefaultValue
            np.Direction = p.Direction
            np.ConvertEmptyStringToNull = p.ConvertEmptyStringToNull
            dst.Add(np)
        Next
    End Sub


    ' =========================
    ' WhatsApp share helpers
    ' =========================

    ' Ritorna esclusivamente la base canonica configurata del tenant corrente.
    Private Function GetSiteBaseUrl() As String
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
        If tenant Is Nothing Then Return String.Empty
        Return Convert.ToString(tenant.CanonicalBaseUrl).TrimEnd("/"c)
    End Function

    ' Usata dal markup (data-binding) per costruire il link di condivisione WhatsApp.
    Protected Function GetWhatsAppShareUrl(descrizione As Object, id As Object, tcid As Object) As String
        Dim descr As String = Convert.ToString(descrizione)
        Dim idStr As String = Convert.ToString(id)
        Dim tcidStr As String = Convert.ToString(tcid)

        Dim baseUrl As String = GetSiteBaseUrl()
        Dim articoloPath As String = Me.ResolveUrl("~/articolo.aspx")
        Dim articoloUrl As String = baseUrl & articoloPath & "?id=" & idStr & "&TCid=" & tcidStr

        Dim txt As String = descr & " - " & articoloUrl
        Dim url As String = "https://wa.me/?text=" & HttpUtility.UrlEncode(txt)

        ' Sicuro per attributo HTML (href)
        Return HttpUtility.HtmlAttributeEncode(url)
    End Function

    ' Usata dal markup (data-binding) per la src dell'icona.
    Protected Function GetWhatsAppIconUrl() As String
        Dim url As String = Me.ResolveUrl("~/Public/Images/WhatsApp-Symbolo.png")
        Return HttpUtility.HtmlAttributeEncode(url)
    End Function


End Class
