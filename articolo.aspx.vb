Imports System
Imports System.Collections
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web
Imports System.Web.UI.WebControls
Imports MySql.Data.MySqlClient

Partial Class articolo
    Inherits System.Web.UI.Page

    Private _id As Integer
    Private _tcid As Integer
    Private _tcidPresent As Boolean
    Private _listino As Integer
    Private _priceDisplayContext As StorefrontPriceDisplayContext
    Private _productTaxonomyContext As CatalogTaxonomyContext
    Private _productBreadcrumbItems As IList(Of StorefrontBreadcrumbItem)
    Private _tcEnabled As Boolean
    Private _pdpMainCartRequestId As String
    Private _pdpBundleCartRequestId As String
    Private _pdpCommercialCode As String
    Private ReadOnly _promotionModelCache As New Dictionary(Of String, ProductPromotionDisplayModel)(StringComparer.Ordinal)
    Private _pdpStructuredAvailability As AvailabilityDisplayModel
    ' Prezzo pubblico (anonimo, listino predefinito, un pezzo) risolto UNA volta per richiesta: lo usano il JSON-LD e il deposito per il pixel (META-PIXEL-1B).
    Private _publicPromotion As ProductPromotionEligibilityResult
    Private _publicPromotionResolved As Boolean
    ' SITE-PERF-2C4: testo del listino letto al piu una volta per richiesta (mai fra richieste); Nothing = lettura fallita.
    Private Const MaximumCompanionCandidates As Integer = 1000
    Private _companionTextIndex As PdpCompanionTextIndex
    Private _companionTextIndexLoaded As Boolean
    Private Shared ReadOnly ItCulture As CultureInfo = CultureInfo.GetCultureInfo("it-IT")

    Private Class ImgItem
        Public Property Url As String
        Public Property Alt As String
    End Class

    Private Class ProductDetailViewModel
        Public Property ProductId As Integer
        Public Property TCId As Integer
        Public Property ProductName As String
        Public Property ProductCode As String
        Public Property Ean As String
        Public Property BrandName As String
        Public Property CategoryName As String
        Public Property ProductUrl As String
        Public Property MainImageUrl As String
        Public Property PlaceholderImageUrl As String
        Public Property ShortDescriptionHtml As String
        Public Property LongDescriptionHtml As String
        Public Property TechnicalInfoHtml As String
        Public Property PriceHtml As String
        Public Property PriceText As String
        Public Property OldPriceText As String
        Public Property IvaLabel As String
        Public Property PromoText As String
        Public Property IsPromo As Boolean
        Public Property AvailabilityHtml As String
        Public Property AvailabilityText As String
        Public Property AvailabilityCss As String
        Public Property IsAvailable As Boolean
        Public Property IsRefurbished As Boolean
        Public Property RefurbishedText As String
        Public Property RefurbishedBadgeUrl As String
        Public Property QuantityText As String
        Public Property AddToCartEnabled As Boolean
        Public Property CanAddToCart As Boolean
        Public Property AddToCartPlaceholderText As String
        Public Property ShowVariants As Boolean
        Public Property HasVariants As Boolean
        Public Property SelectedVariantTCId As Integer
        Public Property VariantSummaryText As String
        Public Property ReviewsSummaryText As String
        Public Property RelatedProductsTitle As String
        Public Property HasRelatedProducts As Boolean
        Public Property HasRecentProducts As Boolean
        Public Property SeoTitle As String
        Public Property SeoMetaDescription As String
        Public Property CanonicalUrl As String
        Public Property OpenGraphImageUrl As String
        Public Property JsonLdHtml As String
        Public Property GalleryDomId As String
        Public Property GalleryThumbsDomId As String
        Public Property SupportsSwiperGallery As Boolean
        Public Property SupportsPhotoSwipe As Boolean
        Public Property SupportsDriftZoom As Boolean
        Public Property SupportsQuantityStepper As Boolean
        Public Property GalleryImageUrls As IEnumerable(Of String)
    End Class

    Private Class RelatedItem
        Public Property Id As Integer
        Public Property Tcid As Integer
        Public Property Nome As String
        Public Property Img As String
        Public Property ImgHover As String
        Public Property Url As String
        Public Property PrezzoHtml As String
        Public Property InOfferta As Boolean
        Public Property PromotionBadgeHtml As String
        Public Property PromotionSummaryHtml As String
        Public Property Codice As String
        Public Property Ean As String
        Public Property BrandName As String
        Public Property CategoryName As String
        Public Property CategoryId As Integer
        Public Property TipologiaId As Integer
        Public Property BrandId As Integer
        Public Property TagliaName As String
        Public Property ColoreName As String
        Public Property AvailabilityText As String
        Public Property AvailabilityHtml As String
        Public Property IsAvailable As Boolean
        Public Property PriceValue As Nullable(Of Decimal)
        Public Property OldPriceValue As Nullable(Of Decimal)
        ' PDP-BUNDLE-TOTAL-1A: giacenza netta (la stessa del carrello) e offerte risolte senza errore tecnico, per il gruppo «Spesso acquistati insieme».
        Public Property AvailableQty As Decimal
        Public Property PromotionResolved As Boolean
        Public Property IsCurrent As Boolean
        Public Property BusinessKey As String
        Public Property AddToCartUrl As String
        Public Property QuickNativeCartAttributes As String
        ' PDP-RELATED-UNAVAILABLE-BUY-1A: classe, nome accessibile e tooltip del pulsante del carrello dei riquadri.
        Public Property CartButtonClass As String
        Public Property CartButtonLabel As String
        Public Property CartButtonTooltip As String
        Public Property PrimaryNativeCartAttributes As String
        Public Property WishlistUrl As String
        Public Property QuickViewAttrs As String
        Public Property CompareAttrs As String
    End Class

    Private Class BrandItem
        Public Property Nome As String
        Public Property Url As String
        Public Property LogoHtml As String
    End Class

    Private Class ReviewItem
        Public Property Rating As Integer
        Public Property RatingText As String
        Public Property StarsHtml As String
        Public Property TitleText As String
        Public Property BodyText As String
        Public Property AuthorText As String
        Public Property DateText As String
        Public Property Verified As Boolean
    End Class

    Private Class PriceContext
        Public Property CurrentPrice As Nullable(Of Decimal)
        Public Property OldPrice As Nullable(Of Decimal)
        Public Property IsPromo As Boolean
        Public Property IvaLabel As String
    End Class

    Private Class ProductShippingInfo
        Public Property IsFreeShipping As Boolean
        Public Property FreeShippingEndDate As Nullable(Of DateTime)
        Public Property WeightValue As Nullable(Of Decimal)
        Public Property WeightUnit As String
        Public Property WeightUnitVerified As Boolean
    End Class

    Private Class VariantInfo
        Public Property Taglia As String
        Public Property Colore As String
        Public Property Descrizione As String
    End Class

    Private Class AffinityProfile
        Public Property CodeTokens As List(Of String)
        Public Property DescriptionTokens As List(Of String)
        Public Property BrandId As Integer
        Public Property CategoryId As Integer
        Public Property TipologiaId As Integer
        Public Property BrandName As String
        Public Property CategoryName As String
        Public Property TipologiaName As String
        Public Property Taglia As String
        Public Property Colore As String

        Public Sub New()
            CodeTokens = New List(Of String)()
            DescriptionTokens = New List(Of String)()
        End Sub
    End Class

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not TryParseParams() Then
            Return
        End If

        ' The master has already validated the tenant and fiscal/account state.
        _priceDisplayContext = StorefrontPriceDisplayContextProvider.GetCurrent(HttpContext.Current)
        If _priceDisplayContext Is Nothing OrElse
           _priceDisplayContext.CompanyId <> GetCurrentAziendaId() OrElse
           _priceDisplayContext.PriceListId <= 0 Then
            Response.StatusCode = 421
            Response.TrySkipIisCustomErrors = True
            pnlProduct.Visible = False
            Return
        End If
        _listino = _priceDisplayContext.PriceListId
        _tcEnabled = KeepStoreVariantChoice.Enabled(HttpContext.Current)

        ResolveVariantSelection()
        If Not IsPostBack Then LoadPage()
        BindPdpCartFailure()
    End Sub

    ' TAGLIE-COLORI-SITO-1A: con taglie e colori accesi un articolo con varianti si compra solo dopo la scelta. Una variante sola e gia
    ' scelta; senza scelta _tcid resta -1 (il carrello la rifiuta) e la scheda si carica con una variante che ha pezzi, se c'e.
    Private _variantOptions As New List(Of PdpVariantOption)()
    Private _variantChoicePending As Boolean

    Private Class PdpVariantOption
        Public Property TCId As Integer
        Public Property Label As String
        Public Property NetQty As Decimal
    End Class

    Private Sub ResolveVariantSelection()
        If Not _tcEnabled OrElse Not KeepStoreVariantChoice.Required(_id) Then Return
        _variantOptions = LoadVariantOptions(_id, _listino)
        If _tcid > 0 Then Return
        _tcid = -1
        If _variantOptions.Count = 1 Then
            _tcid = _variantOptions(0).TCId
        Else
            _variantChoicePending = True
        End If
    End Sub

    ' Riga da mostrare quando manca la scelta: prezzo, foto e testi sono dell'articolo. La variante della riga non arriva al carrello.
    Private Function GetVariantArticleRow() As DataRow
        If _variantOptions.Count = 0 Then Return GetProductRow(_id, -1, includeTcidFilter:=False)
        Dim shown As PdpVariantOption = _variantOptions.Find(Function(x) x.NetQty >= 1D)
        If shown Is Nothing Then shown = _variantOptions(0)
        Return GetProductRow(_id, shown.TCId, includeTcidFilter:=True)
    End Function

    Private Sub BindPdpCartFailure()
        pnlPdpCartFailure.Visible = False
        If _productReadFailed Then Return
        Dim feedback As String = Convert.ToString(Request.QueryString("cartfeedback"))
        Dim invalidQuantity As Boolean = String.Equals(feedback, "invalid-quantity", StringComparison.Ordinal)
        If Not invalidQuantity AndAlso Not String.Equals(feedback, "not-added", StringComparison.Ordinal) Then Return

        If _variantChoicePending AndAlso Not PdpBuyUnavailable Then
            litPdpCartFailure.Text = " " & KeepStoreVariantChoice.ChooseText & " prima di acquistare."
            pnlPdpCartFailure.Visible = True
            Return
        End If

        If invalidQuantity Then
            litPdpCartFailure.Text = " " & CartQuantityRule.InvalidLineQuantityMessage
            pnlPdpCartFailure.Visible = True
            Return
        End If

        Dim commercialCode As String = Convert.ToString(_pdpCommercialCode, CultureInfo.InvariantCulture).Trim()
        If commercialCode <> String.Empty Then
            litPdpCartFailure.Text = " Il prodotto con codice " & commercialCode &
                " non è acquistabile nella quantità richiesta. Verifica disponibilità e prezzo."
        Else
            litPdpCartFailure.Text = " Il prodotto selezionato non è acquistabile nella quantità richiesta. Verifica disponibilità e prezzo."
        End If
        pnlPdpCartFailure.Visible = True
    End Sub

    Private Function TryParseParams() As Boolean
        Dim idStr As String = Convert.ToString(Request.QueryString("id"))
        If Not Integer.TryParse(idStr, _id) OrElse _id <= 0 Then
            Response.Redirect("default.aspx", True)
            Return False
        End If

        _tcidPresent = (Request.QueryString("TCid") IsNot Nothing)
        If _tcidPresent Then
            Dim tmp As Integer
            ' Nel modello KeepStore il "non variante" è storicamente TCid = -1.
            ' Il listing (articoli.aspx) costruisce link includendo sempre TCid; se qui
            ' rifiutiamo -1, generiamo redirect e (con listino errato) si arriva al "non trovato".
            If Integer.TryParse(Convert.ToString(Request.QueryString("TCid")), tmp) AndAlso tmp >= -1 Then
                _tcid = tmp
            Else
                ' Parametro non valido -> pulisco URL
                Response.Redirect("articolo.aspx?id=" & _id.ToString(), True)
                Return False
            End If
        Else
            ' Coerenza col progetto: default TCid = -1
            _tcid = -1
        End If

        Return True
    End Function

    Private Function IsProductDetailDebugModeAllowed() As Boolean
        Try
            Dim context As System.Web.HttpContext = System.Web.HttpContext.Current
            If context Is Nothing OrElse context.Request Is Nothing Then Return False
            Return context.Request.IsLocal
        Catch
            Return False
        End Try
    End Function

    Private Function IsProductDetailPreviewEnabled() As Boolean
        If Not IsProductDetailDebugModeAllowed() Then Return False
        Return String.Equals(Convert.ToString(Request.QueryString("ksProductDetailPreview")), "1", StringComparison.Ordinal)
    End Function

    Private Sub LoadPage()
        Dim row As DataRow = If(_variantChoicePending, GetVariantArticleRow(),
                                GetProductRow(_id, _tcid, includeTcidFilter:=((_tcidPresent OrElse _variantOptions.Count > 0) AndAlso _tcEnabled AndAlso _tcid > 0)))
        ' PDP-OUTAGE-503-1A: lettura dell'articolo fallita (guasto) = 503 con invito a riprovare, prima di ogni rinvio e mai 404.
        If _productReadFailed Then
            ShowUnavailable()
            Return
        End If
        If _variantChoicePending AndAlso row IsNot Nothing Then
            row.Table.Columns("TCid").ReadOnly = False
            row("TCid") = -1
        End If

        ' Variante inesistente o tolta dal listino: si torna alla scheda dell'articolo a scegliere, mai a un'altra variante.
        If row Is Nothing AndAlso _tcidPresent AndAlso _tcid > 0 AndAlso KeepStoreVariantChoice.Required(_id) Then
            Response.Redirect(BuildProductUrl(_id, 0, includeTcid:=False), True)
            Return
        End If

        ' Un TCid non trovato puo solo portare a un redirect esplicito verso una riga del listino corrente.
        If row Is Nothing AndAlso _tcEnabled AndAlso _tcidPresent Then
            Dim fallback As DataRow = GetProductRow(_id, -1, includeTcidFilter:=False)
            If _productReadFailed Then
                ShowUnavailable()
                Return
            End If
            If fallback IsNot Nothing Then
                Dim defaultTcid As Integer = GetRowInt(fallback, "TCid", -1)
                If defaultTcid <> _tcid Then
                    Dim redirectUrl As String = BuildProductUrl(_id, defaultTcid, includeTcid:=True)
                    Response.Redirect(redirectUrl, True)
                    Return
                End If
            End If
        End If

        If row Is Nothing Then
            ShowNotFound()
            Return
        End If

        _pdpCommercialCode = GetRowString(row, "Codice")

        IncrementVisitsForSession(row)
        BindProduct(row)
        BindProductDetailPreview(row)
        TrackRecentlyViewed(_id)
        ApplySeo(row)
        DepositMetaPixelViewContent(row)
        BindProductReviews()
        BindProductRelations(row)
    End Sub

    Private Sub BindProductDetailPreview(row As DataRow)
        phProductDetailPreview.Controls.Clear()
        phProductDetailPreview.Visible = False

        If Not IsProductDetailPreviewEnabled() Then Return

        Dim previewModel As ProductDetailViewModel = BuildProductDetailViewModel(row)
        If previewModel Is Nothing Then Return

        Dim previewControl As System.Web.UI.Control = LoadControl("~/Public/ui/controls/ProductDetailView.ascx")
        Dim detailView As IProductDetailView = TryCast(previewControl, IProductDetailView)
        If detailView Is Nothing Then Return

        ConfigureProductDetailPreview(detailView, previewModel)
        phProductDetailPreview.Controls.Add(previewControl)
        phProductDetailPreview.Visible = True
    End Sub

    Private Sub ConfigureProductDetailPreview(detailView As IProductDetailView, previewModel As ProductDetailViewModel)
        If detailView Is Nothing OrElse previewModel Is Nothing Then Return

        detailView.ArticleId = previewModel.ProductId
        detailView.TCId = previewModel.TCId
        detailView.ProductName = previewModel.ProductName
        detailView.ProductCode = previewModel.ProductCode
        detailView.Ean = previewModel.Ean
        detailView.BrandName = previewModel.BrandName
        detailView.CategoryName = previewModel.CategoryName
        detailView.ProductUrl = previewModel.ProductUrl
        detailView.MainImageUrl = previewModel.MainImageUrl
        detailView.PlaceholderImageUrl = previewModel.PlaceholderImageUrl
        detailView.GalleryImageUrls = previewModel.GalleryImageUrls
        detailView.PriceHtml = previewModel.PriceHtml
        detailView.CurrentPriceText = previewModel.PriceText
        detailView.OldPriceText = previewModel.OldPriceText
        detailView.IvaLabel = previewModel.IvaLabel
        detailView.VatText = previewModel.IvaLabel
        detailView.IsPromo = previewModel.IsPromo
        detailView.PromoText = previewModel.PromoText
        detailView.AvailabilityHtml = previewModel.AvailabilityHtml
        detailView.AvailabilityText = previewModel.AvailabilityText
        detailView.AvailabilityCssClass = previewModel.AvailabilityCss
        detailView.IsAvailable = previewModel.IsAvailable
        detailView.QuantityText = previewModel.QuantityText
        detailView.AddToCartEnabled = previewModel.AddToCartEnabled
        detailView.CanAddToCart = previewModel.CanAddToCart
        detailView.AddToCartPlaceholderText = previewModel.AddToCartPlaceholderText
        detailView.ShowVariants = previewModel.ShowVariants
        detailView.HasVariants = previewModel.HasVariants
        detailView.SelectedVariantTCId = previewModel.SelectedVariantTCId
        detailView.VariantSummaryText = previewModel.VariantSummaryText
        detailView.IsRefurbished = previewModel.IsRefurbished
        detailView.RefurbishedText = previewModel.RefurbishedText
        detailView.RefurbishedBadgeUrl = previewModel.RefurbishedBadgeUrl
        detailView.ShortDescriptionHtml = previewModel.ShortDescriptionHtml
        detailView.LongDescriptionHtml = previewModel.LongDescriptionHtml
        detailView.DescriptionHtml = previewModel.LongDescriptionHtml
        detailView.TechnicalInfoHtml = previewModel.TechnicalInfoHtml
        detailView.ReviewsSummaryText = previewModel.ReviewsSummaryText
        detailView.RelatedProductsTitle = previewModel.RelatedProductsTitle
        detailView.HasRelatedProducts = previewModel.HasRelatedProducts
        detailView.HasRecentProducts = previewModel.HasRecentProducts
        detailView.SeoTitle = previewModel.SeoTitle
        detailView.SeoMetaDescription = previewModel.SeoMetaDescription
        detailView.CanonicalUrl = previewModel.CanonicalUrl
        detailView.OpenGraphImageUrl = previewModel.OpenGraphImageUrl
        detailView.JsonLdHtml = previewModel.JsonLdHtml
        detailView.GalleryDomId = previewModel.GalleryDomId
        detailView.GalleryThumbsDomId = previewModel.GalleryThumbsDomId
        detailView.SupportsSwiperGallery = previewModel.SupportsSwiperGallery
        detailView.SupportsPhotoSwipe = previewModel.SupportsPhotoSwipe
        detailView.SupportsDriftZoom = previewModel.SupportsDriftZoom
        detailView.SupportsQuantityStepper = previewModel.SupportsQuantityStepper
    End Sub

    Private Sub BindProductRelations(row As DataRow)
        ' PDP-BUNDLE-SIMILAR-1A: le liste scritte nel gestionale e i ripieghi automatici restano separati, perche nel gruppo
        ' «Spesso acquistati insieme» hanno regole diverse; Simili e Correlati ricevono le stesse liste di prima.
        Dim explicitCompatible As List(Of RelatedItem) = LoadPairRelation("articoli_compatibili", "ArticoliCompatibiliId", 10)
        Dim compatibleFallback As New List(Of RelatedItem)()
        If explicitCompatible.Count = 0 Then
            compatibleFallback = LoadSmartRelationFallback(row, "compatibili", 10)
        End If
        Dim compatibleItems As List(Of RelatedItem) = If(explicitCompatible.Count > 0, explicitCompatible, compatibleFallback)

        Dim explicitLinked As List(Of RelatedItem) = LoadPairRelation("articoli_collegati", "ArticoliCollegatiId", 10)
        Dim linkedFallback As New List(Of RelatedItem)()
        If explicitLinked.Count = 0 Then
            linkedFallback = LoadSmartRelationFallback(row, "collegati", 10)
        End If
        Dim linkedItems As List(Of RelatedItem) = If(explicitLinked.Count > 0, explicitLinked, linkedFallback)

        Dim manualRelated As List(Of RelatedItem) = LoadManualRelated(10)
        Dim similarItems As List(Of RelatedItem) = LoadSimilarProducts(row, 10)
        Dim affinity As AffinityProfile = BuildAffinityProfile(row)
        Dim companionItems As List(Of RelatedItem) = LoadCompanionProducts(row, affinity, 10)

        BindBundleProducts(row, affinity, manualRelated, explicitCompatible, explicitLinked, companionItems, compatibleFallback, linkedFallback)

        BindProductCarousel(phSimilar, rptSimilar, similarItems)

        ' "Prodotti correlati": relazioni manuali, collegati e compatibili. Gli articoli gia mostrati in
        ' "Scopri articoli simili" non si ripetono (anche i ripieghi automatici dei collegati possono coincidere).
        Dim relatedItems As New List(Of RelatedItem)()
        AddUniqueRelatedItems(relatedItems, manualRelated, 10)
        AddUniqueRelatedItems(relatedItems, linkedItems, 10)
        AddUniqueRelatedItems(relatedItems, compatibleItems, 10)
        Dim shownAsSimilar As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        For Each similarItem As RelatedItem In similarItems
            Dim similarKey As String = RelatedBusinessKey(similarItem)
            If Not String.IsNullOrEmpty(similarKey) Then shownAsSimilar.Add(similarKey)
        Next
        relatedItems.RemoveAll(Function(candidate) candidate IsNot Nothing AndAlso shownAsSimilar.Contains(RelatedBusinessKey(candidate)))
        BindProductCarousel(phRelated, rptRelated, relatedItems)

        BindBrandCarousel(row)
        BindRecentlyViewed(row)
    End Sub

    Private Sub BindRelatedProducts(row As DataRow)
        ' Correlati "AI-like" basati solo su tabelle esistenti.
        ' Strategia:
        ' 1) stessa categoria (CategorieId)
        ' 2) stesso brand (MarcheId)
        ' Ordinamento: popolarità + disponibilità + offerta.
        Try
            Dim catId As Integer = GetRowInt(row, "CategorieId", 0)
            Dim marcaId As Integer = GetRowInt(row, "MarcheId", 0)

            Dim items As List(Of RelatedItem) = LoadManualRelated(8)
            If items.Count < 8 Then
                AddUniqueRelatedItems(items, LoadRelatedInternal(catId, marcaId, 8), 8)
            End If
            If items Is Nothing OrElse items.Count = 0 Then
                phRelated.Visible = False
                Return
            End If

            phRelated.Visible = True
            rptRelated.DataSource = items
            rptRelated.DataBind()
        Catch ex As Exception
            ' Non blocca la pagina prodotto se fallisce la sezione correlati
            phRelated.Visible = False
            KeepStoreLog.Error("articolo.aspx", "Errore BindRelatedProducts (id=" & _id.ToString() & ")", ex, HttpContext.Current)
        End Try
    End Sub

    Private Sub BindPairRelationSection(holder As PlaceHolder, repeater As Repeater, tableName As String, relationColumn As String, logLabel As String, currentRow As DataRow)
        Try
            Dim items As List(Of RelatedItem) = LoadPairRelation(tableName, relationColumn, 8)
            If (items Is Nothing OrElse items.Count = 0) AndAlso currentRow IsNot Nothing Then
                items = LoadSmartRelationFallback(currentRow, logLabel, 8)
            End If

            If items Is Nothing OrElse items.Count = 0 Then
                holder.Visible = False
                Return
            End If

            holder.Visible = True
            repeater.DataSource = items
            repeater.DataBind()
        Catch ex As Exception
            holder.Visible = False
            KeepStoreLog.Error("articolo.aspx", "Errore BindPairRelationSection " & logLabel & " (id=" & _id.ToString() & ")", ex, HttpContext.Current)
        End Try
    End Sub

    Private Sub BindBundleProducts(row As DataRow, affinity As AffinityProfile,
                                   manualRelated As List(Of RelatedItem), explicitCompatible As List(Of RelatedItem), explicitLinked As List(Of RelatedItem),
                                   companionItems As List(Of RelatedItem), compatibleFallback As List(Of RelatedItem), linkedFallback As List(Of RelatedItem))
        ' PDP-BUNDLE-TOTAL-1A: «Acquista tutti» passa al carrello un lotto tutto-o-niente (CartMutationService): un solo articolo
        ' senza prezzo, con offerte in errore o senza giacenza fa rifiutare tutto il gruppo. Nel gruppo entrano quindi solo articoli
        ' acquistabili, a partire da questo: se questo non lo e, la sezione non c'e. Il carrello resta l'autorita: al clic
        ' ricontrolla prezzo e giacenza.
        ' PDP-BUNDLE-SIMILAR-1A: solo articoli da abbinare (ProductBundleRules). Prima quelli scritti nel gestionale (correlati,
        ' compatibili, collegati), poi gli automatici senza articoli dello stesso tipo, salvo gli altri colori della stessa serie;
        ' i Simili non entrano. Le liste restano intatte per Simili e Correlati.
        Dim currentItem As RelatedItem = BuildCurrentRelatedItem(row)
        Dim explicitLists As New List(Of IEnumerable(Of RelatedItem)) From {manualRelated, explicitCompatible, explicitLinked}
        Dim automaticLists As New List(Of IEnumerable(Of RelatedItem)) From {companionItems, compatibleFallback, linkedFallback}
        Dim bundleItems As List(Of RelatedItem) = ProductBundleRules.Compose(Of RelatedItem)(currentItem, explicitLists, automaticLists,
                                                                                            AddressOf RelatedBusinessKey,
                                                                                            AddressOf IsBundlePurchasable,
                                                                                            Function(candidate As RelatedItem) IsBundleAutomaticAllowed(affinity, candidate))

        rptBundle.DataSource = bundleItems
        rptBundle.DataBind()

        ' PDP-SECTIONS-RESTYLE-1A: la sezione (e la voce d'indice) esiste solo se c'e almeno un articolo da abbinare a questo.
        phBundleSection.Visible = (bundleItems.Count > 1)
        litBundleTotal.Text = Server.HtmlEncode(FormatBundleTotal(bundleItems))
        StoreBundleCartItems(bundleItems)
    End Sub

    Private Sub StoreBundleCartItems(items As List(Of RelatedItem))
        Dim cartItems As New ArrayList()
        If items IsNot Nothing Then
            For Each item As RelatedItem In items
                If item Is Nothing OrElse item.Id <= 0 Then Continue For
                Dim tcid As Integer = If(item.Tcid > 0, item.Tcid, -1)
                cartItems.Add(item.Id.ToString(CultureInfo.InvariantCulture) & "," &
                              tcid.ToString(CultureInfo.InvariantCulture) & ",1,0")
            Next
        End If
        Session("ks_product_bundle_cart_items") = cartItems
    End Sub

    ' Acquistabile come parte del gruppo: prezzo positivo, offerte risolte senza errore tecnico (il carrello rifiuterebbe) e
    ' giacenza netta per un pezzo in piu di quelli gia nel carrello (OrderInventoryAvailabilityService.AreCartIncreasesAvailable).
    Private Function IsBundlePurchasable(it As RelatedItem) As Boolean
        If it Is Nothing OrElse it.Id <= 0 Then Return False
        Return IsBundlePurchasable(it, BundleCartQuantity(it))
    End Function

    Private Shared Function IsBundlePurchasable(it As RelatedItem, cartQuantity As Decimal) As Boolean
        ' TAGLIE-COLORI-SITO-1A: un articolo con varianti entra nel gruppo solo se e questo, con la variante scelta nella scheda.
        If it IsNot Nothing AndAlso Not (it.IsCurrent AndAlso it.Tcid > 0) AndAlso KeepStoreVariantChoice.Required(it.Id) Then Return False
        Return it IsNot Nothing AndAlso it.Id > 0 AndAlso
               it.PriceValue.HasValue AndAlso it.PriceValue.Value > 0D AndAlso
               it.PromotionResolved AndAlso
               it.AvailableQty >= Decimal.Add(Math.Max(0D, cartQuantity), 1D)
    End Function

    Private Shared Function BundleCartQuantity(it As RelatedItem) As Decimal
        Try
            Return CartStateSnapshotProvider.GetCurrent(HttpContext.Current).GetQuantity(it.Id, it.Tcid)
        Catch
            ' Stato del carrello illeggibile: nessun articolo nel gruppo (il lotto non si potrebbe garantire).
            Return Decimal.MaxValue - 1D
        End Try
    End Function

    ' Articolo trovato in automatico ammesso nel gruppo: non dello stesso tipo del prodotto, oppure un altro colore della stessa
    ' serie (colore riconosciuto come in ScoreCompanion, almeno una sigla di codice o descrizione del prodotto in comune).
    Private Function IsBundleAutomaticAllowed(profile As AffinityProfile, candidate As RelatedItem) As Boolean
        If profile Is Nothing OrElse candidate Is Nothing Then Return False
        Dim candidateText As String = NormalizeAffinityText(candidate.Nome & " " & candidate.Codice & " " & candidate.TagliaName & " " & candidate.ColoreName)
        Dim candidateCode As String = NormalizeAffinityText(candidate.Codice).Replace(" ", "")
        Dim candidateCompact As String = candidateText.Replace(" ", "")
        Dim sharesSeriesToken As Boolean = CountTokenMatches(candidateCode & " " & candidateCompact, profile.CodeTokens) > 0 OrElse
                                           CountTokenMatches(candidateCompact & " " & candidateText, profile.DescriptionTokens) > 0
        Dim currentColor As String = FirstNonEmpty(ExtractColorKey(profile.Colore), NormalizeAffinityText(profile.Colore))
        Dim candidateColor As String = FirstNonEmpty(ExtractColorKey(candidate.ColoreName), ExtractColorKey(candidateText), NormalizeAffinityText(candidate.ColoreName))
        Return ProductBundleRules.IsAutomaticAllowed(_id, profile.TipologiaId, profile.CategoryId, currentColor,
                                                     candidate.Id, candidate.TipologiaId, candidate.CategoryId, candidateColor,
                                                     sharesSeriesToken)
    End Function

    Private Sub BindProductCarousel(holder As PlaceHolder, repeater As Repeater, items As List(Of RelatedItem))
        If items Is Nothing OrElse items.Count = 0 Then
            holder.Visible = False
            Return
        End If

        holder.Visible = True
        repeater.DataSource = items
        repeater.DataBind()
    End Sub

    Private Function BuildCurrentRelatedItem(row As DataRow) As RelatedItem
        If row Is Nothing Then Return Nothing

        Dim nameVal As String = FirstNonEmpty(GetRowString(row, "Descrizione1"), GetRowString(row, "Nome"), "Articolo")
        Dim imageSlots As List(Of String) = StorefrontProductImageSlots.FromDataItem(row)
        Dim imgVal As String = imageSlots(0)
        Dim imgHover As String = imageSlots(1)

        Dim tcidVal As Integer = GetRowInt(row, "TCid", _tcid)
        Dim codiceVal As String = FirstNonEmpty(GetRowString(row, "Codice"), GetRowString(row, "SKU"))
        Dim eanVal As String = FirstNonEmpty(GetRowString(row, "Ean"), GetRowString(row, "EAN"))
        Dim brandName As String = FirstNonEmpty(GetRowString(row, "MarcheDescrizione"), GetRowString(row, "Marca"))
        Dim categoryName As String = BuildCategoryCaption(row)
        Dim variantInfo As VariantInfo = LoadVariantInfo(_id, tcidVal)
        Dim promotionModel As ProductPromotionDisplayModel = GetAuthorizedPromotionModel(_id,
                                                                                          tcidVal,
                                                                                          GetRowDecimal(row, "Prezzo"),
                                                                                          ResolveEffectiveProductGross(row))
        Dim price As PriceContext = BuildAuthorizedPriceContext(_id,
                                                                tcidVal,
                                                                GetRowDecimal(row, "Prezzo"),
                                                                ResolveEffectiveProductGross(row),
                                                                promotionModel)
        Dim availability As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(row, HttpContext.Current)

        Dim item As New RelatedItem() With {
            .Id = _id,
            .Tcid = tcidVal,
            .Nome = nameVal,
            .Img = imgVal,
            .ImgHover = imgHover,
            .Url = BuildProductUrl(_id, tcidVal, includeTcid:=(Request.QueryString("TCid") IsNot Nothing)),
            .PrezzoHtml = BuildPriceHtml(price.CurrentPrice, price.OldPrice, price.IsPromo),
            .InOfferta = price.IsPromo,
            .PromotionBadgeHtml = If(price.IsPromo, BuildRelatedPromotionBadgeHtml(promotionModel), String.Empty),
            .PromotionSummaryHtml = ProductPromotionDisplayHelper.RenderCatalogSummaryHtml(promotionModel, _priceDisplayContext.IsVatExcluded),
            .Codice = codiceVal,
            .Ean = eanVal,
            .BrandName = brandName,
            .CategoryName = categoryName,
            .CategoryId = GetRowInt(row, "CategorieId", 0),
            .TipologiaId = GetRowInt(row, "TipologieId", 0),
            .BrandId = FirstPositiveInt(GetRowInt(row, "MarcaId", 0), GetRowInt(row, "IdMarca", 0), GetRowInt(row, "MarcheId", 0)),
            .TagliaName = If(variantInfo IsNot Nothing, variantInfo.Taglia, String.Empty),
            .ColoreName = If(variantInfo IsNot Nothing, variantInfo.Colore, String.Empty),
            .AvailabilityText = availability.Text,
            .AvailabilityHtml = availability.Html,
            .IsAvailable = availability.IsAvailable,
            .AvailableQty = availability.AvailableQty,
            .PromotionResolved = IsPromotionResolved(promotionModel),
            .PriceValue = price.CurrentPrice,
            .OldPriceValue = price.OldPrice,
            .IsCurrent = True
        }
        FinalizeRelatedItem(item)
        Return item
    End Function

    Private Function FormatBundleTotal(items As List(Of RelatedItem)) As String
        If PdpPricesReserved Then Return String.Empty
        If items Is Nothing OrElse items.Count = 0 Then
            Return "Prezzo su richiesta"
        End If

        ' Somma dei prezzi unitari arrotondati al centesimo come li mostra ogni scheda e li applica il carrello (mezzo centesimo
        ' verso l'alto), non del valore grezzo arrotondato alla fine.
        Dim total As Decimal = 0D
        Dim hasPrice As Boolean = False
        For Each it As RelatedItem In items
            If it IsNot Nothing AndAlso it.PriceValue.HasValue AndAlso it.PriceValue.Value > 0D Then
                total += CartPriceRevalidationHelper.RoundCurrency(it.PriceValue.Value)
                hasPrice = True
            End If
        Next

        If Not hasPrice Then Return "Prezzo su richiesta"
        Return FormatMoney(total)
    End Function

    ' Offerte risolte: un errore tecnico del resolver lascia sulla scheda il prezzo base, ma il carrello rifiuterebbe l'articolo.
    Private Shared Function IsPromotionResolved(model As ProductPromotionDisplayModel) As Boolean
        Return model IsNot Nothing AndAlso model.ResolutionState <> ProductPromotionDisplayResolutionState.TechnicalError
    End Function

    Private Sub AddUniqueRelatedItems(target As List(Of RelatedItem), source As List(Of RelatedItem), maxItems As Integer)
        If target Is Nothing OrElse source Is Nothing Then Exit Sub

        Dim seen As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        For Each it As RelatedItem In target
            Dim key As String = RelatedBusinessKey(it)
            If Not String.IsNullOrEmpty(key) Then seen.Add(key)
        Next

        For Each it As RelatedItem In source
            If target.Count >= maxItems Then Exit For
            If it Is Nothing OrElse it.Id <= 0 Then Continue For
            Dim key As String = RelatedBusinessKey(it)
            If String.IsNullOrEmpty(key) OrElse seen.Contains(key) Then Continue For
            target.Add(it)
            seen.Add(key)
        Next
    End Sub

    Private Function LoadManualRelated(maxItems As Integer) As List(Of RelatedItem)
        Dim results As New List(Of RelatedItem)()
        Dim connString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString

        Using conn As New MySqlConnection(connString)
            conn.Open()
            Using cmd As New MySqlCommand()
                cmd.Connection = conn
                cmd.CommandText = RelatedSelectSql("articoli_correlati rel JOIN vsuperarticoli v ON v.id = rel.ArticoloFiglioId",
                                                   "WHERE v.NListino=?n AND rel.ArticoloPadreId=?idParent AND rel.ArticoloFiglioId<>?idChild AND rel.ArticoloFiglioId>0 " &
                                                   "ORDER BY rel.id ASC, v.InOfferta DESC, (v.Giacenza-v.Impegnata) DESC, v.visite DESC, v.id DESC " &
                                                   "LIMIT " & SafeLimit(maxItems * 2))
                cmd.Parameters.AddWithValue("?n", _listino)
                cmd.Parameters.AddWithValue("?idParent", _id)
                cmd.Parameters.AddWithValue("?idChild", _id)
                AppendRelated(cmd, results, maxItems)
            End Using
        End Using

        Return results
    End Function

    Private Function LoadPairRelation(tableName As String, relationColumn As String, maxItems As Integer) As List(Of RelatedItem)
        Dim results As New List(Of RelatedItem)()

        If Not ((tableName = "articoli_compatibili" AndAlso relationColumn = "ArticoliCompatibiliId") OrElse
                (tableName = "articoli_collegati" AndAlso relationColumn = "ArticoliCollegatiId")) Then
            Return results
        End If

        Dim connString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString

        Using conn As New MySqlConnection(connString)
            conn.Open()
            Using cmd As New MySqlCommand()
                cmd.Connection = conn
                Dim joinSql As String = tableName & " rel JOIN vsuperarticoli v ON v.id = CASE WHEN rel.ArticoliId=?idJoin THEN rel." & relationColumn & " ELSE rel.ArticoliId END"
                Dim whereSql As String = "WHERE v.NListino=?n AND (rel.ArticoliId=?idA OR rel." & relationColumn & "=?idB) AND v.id<>?idCurrent " &
                                         "ORDER BY rel.id ASC, v.InOfferta DESC, (v.Giacenza-v.Impegnata) DESC, v.visite DESC, v.id DESC " &
                                         "LIMIT " & SafeLimit(maxItems * 2)
                cmd.CommandText = RelatedSelectSql(joinSql, whereSql)
                cmd.Parameters.AddWithValue("?idJoin", _id)
                cmd.Parameters.AddWithValue("?n", _listino)
                cmd.Parameters.AddWithValue("?idA", _id)
                cmd.Parameters.AddWithValue("?idB", _id)
                cmd.Parameters.AddWithValue("?idCurrent", _id)
                AppendRelated(cmd, results, maxItems)
            End Using
        End Using

        Return results
    End Function

    Private Function RelatedSelectSql(fromSql As String, tailSql As String) As String
        Return "SELECT v.id, v.TCid, v.Codice, v.Ean, v.Descrizione1, v.Descrizione2, v.Img1, v.Img2, v.Img3, v.Img4, extraImages.Img5, extraImages.Img6, v.InOfferta, " &
               "v.CategorieId, v.TipologieId, v.MarcheId, " &
               "v.SettoriDescrizione, v.CategorieDescrizione, v.TipologieDescrizione, v.MarcheDescrizione, " &
               "v.Prezzo, v.PrezzoIvato, v.IdIvaRC, v.ValoreIvaRC, v.PrezzoPromo, v.PrezzoPromoIvato, " &
               "v.Giacenza, v.Impegnata, v.Disponibilita, v.InOrdine, " &
               "IFNULL(tg.Descrizione,'') AS TCTaglia, IFNULL(cl.Descrizione,'') AS TCColore, " &
               "TRIM(CONCAT(IFNULL(tg.Descrizione,''), ' ', IFNULL(cl.Descrizione,''), ' ', IFNULL(atc.Barcode,''))) AS TCDescrizione " &
               "FROM " & fromSql & " " &
               "LEFT JOIN (SELECT id AS ImageArticleId, Img5, Img6 FROM articoli) extraImages ON extraImages.ImageArticleId=v.id " &
               "LEFT JOIN articoli_tagliecolori atc ON atc.id=v.TCid " &
               "LEFT JOIN taglie tg ON tg.id=atc.TagliaId " &
               "LEFT JOIN colori cl ON cl.id=atc.ColoreId " & tailSql
    End Function

    Private Function SafeLimit(value As Integer) As String
        If value <= 0 Then value = 8
        If value > 24 Then value = 24
        Return value.ToString()
    End Function

    ' SITE-PDP-SIMILAR-QUERY-1A: il gruppo (categoria, tipologia o marca) si legge dagli id di articoli e poi dalla vista. Filtrando la
    ' vista, MySQL partiva dalla tabella marche e leggeva tutti gli articoli (LAB: scheda 17378 0,35 -> 0,28 s). Il DISTINCT su una
    ' chiave primaria non toglie righe: serve solo a impedire che MySQL fonda la derivata nella query esterna (senza: 60 ms).
    ' Stessa vista, stesso listino, stesso ordine e limite; parametri ?grp (valore del gruppo), ?id (articolo corrente), ?n (listino).
    Private Function SimilarGroupSql(groupColumn As String, maxItems As Integer) As String
        Dim column As String
        Select Case groupColumn
            Case "CategorieId", "TipologieId", "MarcheId"
                column = groupColumn
            Case Else
                Throw New ArgumentOutOfRangeException("groupColumn")
        End Select
        Return RelatedSelectSql("(SELECT DISTINCT id FROM articoli WHERE " & column & "=?grp AND id<>?id) c JOIN vsuperarticoli v ON v.id=c.id",
                                "WHERE v.NListino=?n ORDER BY (ROUND(v.Giacenza-v.Impegnata,5)>=1) DESC, v.InOfferta DESC, v.visite DESC, v.id DESC LIMIT " & SafeLimit(maxItems))
    End Function

    Private Function LoadRelatedInternal(catId As Integer, marcaId As Integer, maxItems As Integer) As List(Of RelatedItem)
        Dim results As New List(Of RelatedItem)()

        Dim connString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString

        Using conn As New MySqlConnection(connString)
            conn.Open()

            ' 1) stessa categoria
            If catId > 0 Then
                Using cmd As New MySqlCommand()
                    cmd.Connection = conn
                    cmd.CommandText = RelatedSelectSql("vsuperarticoli v",
                                                       "WHERE v.NListino=?n AND v.id<>?id AND v.CategorieId=?cat " &
                                                       "ORDER BY v.InOfferta DESC, (v.Giacenza-v.Impegnata) DESC, v.visite DESC, v.id DESC " &
                                                       "LIMIT " & SafeLimit(maxItems))
                    cmd.Parameters.AddWithValue("?n", _listino)
                    cmd.Parameters.AddWithValue("?id", _id)
                    cmd.Parameters.AddWithValue("?cat", catId)
                    AppendRelated(cmd, results, maxItems)
                End Using
            End If

            ' 2) stessa marca (integrazione se non basta)
            If (results.Count < maxItems) AndAlso (marcaId > 0) Then
                Using cmd2 As New MySqlCommand()
                    cmd2.Connection = conn
                    cmd2.CommandText = RelatedSelectSql("vsuperarticoli v",
                                                        "WHERE v.NListino=?n AND v.id<>?id AND v.MarcheId=?mr " &
                                                        "ORDER BY v.InOfferta DESC, (v.Giacenza-v.Impegnata) DESC, v.visite DESC, v.id DESC " &
                                                        "LIMIT " & SafeLimit(maxItems))
                    cmd2.Parameters.AddWithValue("?n", _listino)
                    cmd2.Parameters.AddWithValue("?id", _id)
                    cmd2.Parameters.AddWithValue("?mr", marcaId)
                    AppendRelated(cmd2, results, maxItems)
                End Using
            End If
        End Using

        Return results
    End Function

    Private Function LoadSimilarProducts(row As DataRow, maxItems As Integer) As List(Of RelatedItem)
        Dim results As New List(Of RelatedItem)()
        If row Is Nothing Then Return results

        Dim catId As Integer = GetRowInt(row, "CategorieId", 0)
        Dim tipologiaId As Integer = GetRowInt(row, "TipologieId", 0)
        Dim marcaId As Integer = FirstPositiveInt(GetRowInt(row, "MarcaId", 0), GetRowInt(row, "IdMarca", 0), GetRowInt(row, "MarcheId", 0))

        Try
            Using conn As New MySqlConnection(GetConnectionString())
                conn.Open()

                If catId > 0 Then
                    Using cmdCat As New MySqlCommand()
                        cmdCat.Connection = conn
                        cmdCat.CommandText = SimilarGroupSql("CategorieId", maxItems)
                        cmdCat.Parameters.AddWithValue("?n", _listino)
                        cmdCat.Parameters.AddWithValue("?id", _id)
                        cmdCat.Parameters.AddWithValue("?grp", catId)
                        AppendRelated(cmdCat, results, maxItems)
                    End Using
                End If

                If results.Count < maxItems AndAlso tipologiaId > 0 Then
                    Using cmdTp As New MySqlCommand()
                        cmdTp.Connection = conn
                        cmdTp.CommandText = SimilarGroupSql("TipologieId", maxItems)
                        cmdTp.Parameters.AddWithValue("?n", _listino)
                        cmdTp.Parameters.AddWithValue("?id", _id)
                        cmdTp.Parameters.AddWithValue("?grp", tipologiaId)
                        AppendRelated(cmdTp, results, maxItems)
                    End Using
                End If

                If results.Count < maxItems AndAlso marcaId > 0 Then
                    Using cmdBrand As New MySqlCommand()
                        cmdBrand.Connection = conn
                        cmdBrand.CommandText = SimilarGroupSql("MarcheId", maxItems)
                        cmdBrand.Parameters.AddWithValue("?n", _listino)
                        cmdBrand.Parameters.AddWithValue("?id", _id)
                        cmdBrand.Parameters.AddWithValue("?grp", marcaId)
                        AppendRelated(cmdBrand, results, maxItems)
                    End Using
                End If
            End Using
        Catch ex As Exception
            KeepStoreLog.Error("articolo.aspx", "Errore LoadSimilarProducts (id=" & _id.ToString() & ")", ex, HttpContext.Current)
        End Try

        Return results
    End Function

    Private Function LoadCompanionProducts(row As DataRow, profile As AffinityProfile, maxItems As Integer) As List(Of RelatedItem)
        Dim results As New List(Of RelatedItem)()
        If row Is Nothing OrElse profile Is Nothing OrElse maxItems <= 0 Then Return results
        ' PDP-BUNDLE-SIMILAR-1A: il companion serve solo al gruppo, dove gli articoli dello stesso tipo non entrano; senza
        ' tipologia ne categoria del prodotto nessun automatico e ammesso.
        If profile.TipologiaId <= 0 AndAlso profile.CategoryId <= 0 Then Return results

        Dim candidateLimit As Integer = Math.Max(maxItems * 5, 20)

        Try
            Using conn As New MySqlConnection(GetConnectionString())
                conn.Open()

                ' Ordine richiesto: codice, descrizione, marca, categoria, taglia TC, colore TC. I candidati non ammessi nel gruppo
                ' escono prima delle passate successive, cosi non occupano i posti; marca e categoria escludono gia nel WHERE
                ' lo stesso tipo; la passata per tipologia non si fa (troverebbe solo articoli dello stesso tipo).
                AddCompanionCandidates(conn, results, profile, "code", candidateLimit)
                AddCompanionCandidates(conn, results, profile, "description", candidateLimit)
                results.RemoveAll(Function(candidate As RelatedItem) Not IsBundleAutomaticAllowed(profile, candidate))

                If results.Count < candidateLimit Then AddCompanionCandidates(conn, results, profile, "brand", candidateLimit)
                If results.Count < candidateLimit Then AddCompanionCandidates(conn, results, profile, "category", candidateLimit)
                If results.Count < candidateLimit Then AddCompanionCandidates(conn, results, profile, "taglia", candidateLimit)
                If results.Count < candidateLimit Then AddCompanionCandidates(conn, results, profile, "colore", candidateLimit)
            End Using
            results.RemoveAll(Function(candidate As RelatedItem) Not IsBundleAutomaticAllowed(profile, candidate))

            ' SITE-PDP-COMPANION-COST-1A: punteggio calcolato una volta per candidato (prima due volte a ogni confronto, ~35-70 ms);
            ' stesso comparatore, stessi valori: stesso ordine. Oggetti distinti per riga (AppendRelated), indicizzatore e non Add.
            Dim scores As New Dictionary(Of RelatedItem, Integer)()
            For Each candidate As RelatedItem In results
                scores(candidate) = ScoreCompanion(profile, candidate)
            Next
            results.Sort(Function(a As RelatedItem, b As RelatedItem)
                             Dim scoreA As Integer = scores(a)
                             Dim scoreB As Integer = scores(b)
                             Dim cmp As Integer = scoreB.CompareTo(scoreA)
                             If cmp <> 0 Then Return cmp
                             Dim distanceA As Integer = Math.Abs(a.Id - _id)
                             Dim distanceB As Integer = Math.Abs(b.Id - _id)
                             cmp = distanceA.CompareTo(distanceB)
                             If cmp <> 0 Then Return cmp
                             Return StringComparer.OrdinalIgnoreCase.Compare(a.Nome, b.Nome)
                         End Function)

            Dim filtered As New List(Of RelatedItem)()
            Dim seenFiltered As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
            For Each item As RelatedItem In results
                If filtered.Count >= maxItems Then Exit For
                If scores(item) <= 0 Then Continue For
                Dim key As String = RelatedBusinessKey(item)
                If String.IsNullOrEmpty(key) OrElse seenFiltered.Contains(key) Then Continue For
                filtered.Add(item)
                seenFiltered.Add(key)
            Next
            Return filtered
        Catch ex As Exception
            KeepStoreLog.Error("articolo.aspx", "Errore LoadCompanionProducts (id=" & _id.ToString() & ")", ex, HttpContext.Current)
        End Try

        Return results
    End Function

    Private Function BuildAffinityProfile(row As DataRow) As AffinityProfile
        Dim profile As New AffinityProfile()
        If row Is Nothing Then Return profile

        profile.BrandId = FirstPositiveInt(GetRowInt(row, "MarcaId", 0), GetRowInt(row, "IdMarca", 0), GetRowInt(row, "MarcheId", 0))
        profile.CategoryId = GetRowInt(row, "CategorieId", 0)
        profile.TipologiaId = GetRowInt(row, "TipologieId", 0)
        profile.BrandName = FirstNonEmpty(GetRowString(row, "MarcheDescrizione"), GetRowString(row, "Marca"))
        profile.CategoryName = FirstNonEmpty(GetRowString(row, "CategorieDescrizione"), GetRowString(row, "SettoriDescrizione"))
        profile.TipologiaName = GetRowString(row, "TipologieDescrizione")

        Dim variantInfo As VariantInfo = LoadVariantInfo(_id, GetRowInt(row, "TCid", _tcid))
        If variantInfo IsNot Nothing Then
            profile.Taglia = variantInfo.Taglia
            profile.Colore = variantInfo.Colore
        End If

        Dim codeSeen As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        AddCodeAffinityTokens(profile.CodeTokens, codeSeen, GetRowString(row, "Codice"))
        AddCodeAffinityTokens(profile.CodeTokens, codeSeen, GetRowString(row, "Ean"))

        Dim textSeen As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        Dim descriptionText As String = String.Join(" ", New String() {
            GetRowString(row, "Descrizione1"),
            GetRowString(row, "Descrizione2"),
            GetRowString(row, "DescrizioneLunga"),
            GetRowString(row, "DescrizioneHTML")
        })
        AddDescriptionAffinityTokens(profile.DescriptionTokens, textSeen, descriptionText)

        If String.IsNullOrWhiteSpace(profile.Colore) Then
            profile.Colore = ExtractColorKey(NormalizeAffinityText(descriptionText & " " & GetRowString(row, "Codice")))
        End If

        Return profile
    End Function

    Private Sub AddCompanionCandidates(conn As MySqlConnection,
                                       results As List(Of RelatedItem),
                                       profile As AffinityProfile,
                                       mode As String,
                                       candidateLimit As Integer)
        If conn Is Nothing OrElse results Is Nothing OrElse profile Is Nothing Then Exit Sub

        Using cmd As New MySqlCommand()
            cmd.Connection = conn
            Dim usedTokens As New List(Of String)()
            Dim whereClause As String = BuildCompanionWhere(cmd, profile, mode, usedTokens)
            If String.IsNullOrWhiteSpace(whereClause) Then Exit Sub

            ' SITE-PERF-2C4: per le passate a parole la stessa query gira solo sugli id che il testo degli articoli rende possibili
            ' (sovrainsieme del LIKE, PdpCompanionTextIndex); il WHERE con i LIKE resta. Nessun candidato = nessuna riga anche
            ' per la query; lettura fallita o troppi candidati = la query di prima su tutto il listino.
            Dim candidateFilter As String = String.Empty
            If usedTokens.Count > 0 Then
                Dim index As PdpCompanionTextIndex = GetCompanionTextIndex(conn)
                If index IsNot Nothing Then
                    Dim candidates As List(Of Integer) = index.FindCandidateIds(usedTokens, True, True, String.Equals(mode, "description", StringComparison.OrdinalIgnoreCase))
                    If candidates.Count = 0 Then Exit Sub
                    If candidates.Count <= MaximumCompanionCandidates Then
                        Dim names As New List(Of String)()
                        For i As Integer = 0 To candidates.Count - 1
                            Dim name As String = "?cand" & i.ToString(CultureInfo.InvariantCulture)
                            names.Add(name)
                            cmd.Parameters.AddWithValue(name, candidates(i))
                        Next
                        candidateFilter = "AND v.id IN (" & String.Join(",", names.ToArray()) & ") "
                    End If
                End If
            End If

            ' SITE-PDP-COMPANION-COST-1A: la passata colore (tre LIKE su tutto il listino, ~100 ms sul LAB) usa l'indice solo se
            ' questa richiesta l'ha gia letto (nessuna lettura in piu): parola senza spazi (sovrainsieme, come la forma compatta),
            ' campi descrizione e variante (cl.Descrizione, Descrizione1, Descrizione2 + taglia e barcode in piu). La taglia no:
            ' passata gia leggera e taglie numeriche = quasi tutti i barcode.
            If usedTokens.Count = 0 AndAlso String.Equals(mode, "colore", StringComparison.OrdinalIgnoreCase) AndAlso
               _companionTextIndexLoaded AndAlso _companionTextIndex IsNot Nothing Then
                Dim colorToken As String = NormalizeAffinityText(profile.Colore).Replace(" ", "")
                If colorToken.Length > 0 Then
                    Dim colorCandidates As List(Of Integer) = _companionTextIndex.FindCandidateIds(New List(Of String) From {colorToken}, False, True, True)
                    If colorCandidates.Count = 0 Then Exit Sub
                    If colorCandidates.Count <= MaximumCompanionCandidates Then
                        Dim colorNames As New List(Of String)()
                        For i As Integer = 0 To colorCandidates.Count - 1
                            Dim name As String = "?cand" & i.ToString(CultureInfo.InvariantCulture)
                            colorNames.Add(name)
                            cmd.Parameters.AddWithValue(name, colorCandidates(i))
                        Next
                        candidateFilter = "AND v.id IN (" & String.Join(",", colorNames.ToArray()) & ") "
                    End If
                End If
            End If

            cmd.CommandText = RelatedSelectSql("vsuperarticoli v",
                                               "WHERE v.NListino=?n AND NOT (v.id=?id AND v.TCid=?currentTcid) " & candidateFilter & "AND (" & whereClause & ") " &
                                               "ORDER BY (ROUND(v.Giacenza-v.Impegnata,5)>=1) DESC, v.InOfferta DESC, v.visite DESC, v.id DESC " &
                                               "LIMIT " & SafeLimit(candidateLimit))
            cmd.Parameters.AddWithValue("?n", _listino)
            cmd.Parameters.AddWithValue("?id", _id)
            cmd.Parameters.AddWithValue("?currentTcid", _tcid)
            AppendRelated(cmd, results, candidateLimit)
        End Using
    End Sub

    ' SITE-PERF-2C4: id, codice, descrizioni e testo della variante delle righe che la query delle passate a parole puo trovare.
    ' SITE-PDP-COMPANION-INDEX-CACHE-1A: il testo si legge dagli articoli abilitati con la loro variante del magazzino 1 (stesso
    ' abbinamento della vista vsuperarticoli), non dalla vista: 81 -> 50 ms sul LAB. E un SOVRAINSIEME delle righe della vista di
    ' ogni listino (toglie solo listino e abilitazioni di marca e gerarchia): righe in piu = candidati in piu, che la query vera
    ' sulla vista scarta. Deve restare sovrainsieme di vsuperarticoli: Test-PdpCompanionSearch L07 lo misura per ogni listino.
    ' Righe aggiunte una a una senza chiave: DataTable.Load prenderebbe la chiave da id e fonderebbe le varianti dello stesso
    ' articolo (testo di una sola variante). Letto una volta per richiesta, nessuna cache fra richieste.
    Private Function GetCompanionTextIndex(conn As MySqlConnection) As PdpCompanionTextIndex
        If _companionTextIndexLoaded Then Return _companionTextIndex
        _companionTextIndexLoaded = True
        _companionTextIndex = Nothing
        Try
            Dim table As New DataTable()
            For Each columnName As String In New String() {"id", "Codice", "Descrizione1", "Descrizione2", "ColoreDescrizione", "TagliaDescrizione", "Barcode"}
                table.Columns.Add(columnName, GetType(Object))
            Next
            Using cmd As New MySqlCommand(
                "SELECT a.id, a.Codice, a.Descrizione1, a.Descrizione2, cl.Descrizione AS ColoreDescrizione, " &
                "tg.Descrizione AS TagliaDescrizione, atc.Barcode " &
                "FROM articoli a " &
                "LEFT JOIN articoli_giacenze g ON g.ArticoliId=a.id AND g.MagazziniId=1 " &
                "LEFT JOIN articoli_tagliecolori atc ON atc.id=g.TCid " &
                "LEFT JOIN taglie tg ON tg.id=atc.TagliaId " &
                "LEFT JOIN colori cl ON cl.id=atc.ColoreId " &
                "WHERE a.Abilitato=1", conn)
                Using reader As MySqlDataReader = cmd.ExecuteReader()
                    While reader.Read()
                        table.Rows.Add(reader("id"), reader("Codice"), reader("Descrizione1"), reader("Descrizione2"),
                                       reader("ColoreDescrizione"), reader("TagliaDescrizione"), reader("Barcode"))
                    End While
                End Using
            End Using
            _companionTextIndex = New PdpCompanionTextIndex(table)
        Catch ex As Exception
            _companionTextIndex = Nothing
            KeepStoreLog.Error("articolo.aspx", "Errore GetCompanionTextIndex (id=" & _id.ToString() & ")", ex, HttpContext.Current)
        End Try
        Return _companionTextIndex
    End Function

    Private Function BuildCompanionWhere(cmd As MySqlCommand, profile As AffinityProfile, mode As String,
                                         usedTokens As List(Of String)) As String
        Select Case (If(mode, String.Empty).ToLowerInvariant())
            Case "code"
                Return BuildTokenWhere(cmd, profile.CodeTokens, "cd", True, True, False, usedTokens)
            Case "description"
                Return BuildTokenWhere(cmd, profile.DescriptionTokens, "ds", True, True, True, usedTokens)
            Case "brand"
                ' PDP-BUNDLE-SIMILAR-1A: senza lo stesso tipo (stessa tipologia, o stessa categoria se la tipologia manca).
                If profile.BrandId <= 0 Then Return ""
                cmd.Parameters.AddWithValue("?brand", profile.BrandId)
                If profile.TipologiaId > 0 Then
                    cmd.Parameters.AddWithValue("?tpx", profile.TipologiaId)
                    Return "v.MarcheId=?brand AND COALESCE(v.TipologieId,0)<>?tpx"
                End If
                cmd.Parameters.AddWithValue("?catx", profile.CategoryId)
                Return "v.MarcheId=?brand AND COALESCE(v.CategorieId,0)<>?catx"
            Case "category"
                ' Senza tipologia del prodotto tutta la categoria e dello stesso tipo: passata saltata.
                If profile.CategoryId <= 0 OrElse profile.TipologiaId <= 0 Then Return ""
                cmd.Parameters.AddWithValue("?cat", profile.CategoryId)
                cmd.Parameters.AddWithValue("?tpx", profile.TipologiaId)
                Return "v.CategorieId=?cat AND COALESCE(v.TipologieId,0)>0 AND v.TipologieId<>?tpx"
            Case "taglia"
                Dim taglia As String = NormalizeAffinityText(profile.Taglia)
                If taglia.Length < 2 Then Return ""
                cmd.Parameters.AddWithValue("?taglia", "%" & taglia & "%")
                Return "(UPPER(COALESCE(tg.Descrizione,'')) LIKE ?taglia OR UPPER(COALESCE(atc.Barcode,'')) LIKE ?taglia)"
            Case "colore"
                Dim colore As String = NormalizeAffinityText(profile.Colore)
                If colore.Length < 3 Then Return ""
                cmd.Parameters.AddWithValue("?colore", "%" & colore & "%")
                Return "(UPPER(COALESCE(cl.Descrizione,'')) LIKE ?colore OR UPPER(COALESCE(v.Descrizione1,'')) LIKE ?colore OR UPPER(COALESCE(v.Descrizione2,'')) LIKE ?colore)"
        End Select

        Return ""
    End Function

    Private Function BuildTokenWhere(cmd As MySqlCommand,
                                     tokens As List(Of String),
                                     prefix As String,
                                     includeCode As Boolean,
                                     includeDescription As Boolean,
                                     includeVariant As Boolean,
                                     Optional usedTokens As List(Of String) = Nothing) As String
        If cmd Is Nothing OrElse tokens Is Nothing OrElse tokens.Count = 0 Then Return ""

        Dim filters As New List(Of String)()
        Dim idx As Integer = 0

        For Each rawToken As String In tokens
            If idx >= 10 Then Exit For
            Dim token As String = NormalizeAffinityText(rawToken).Replace(" ", "")
            If token.Length < 3 Then Continue For

            Dim paramName As String = "?" & prefix & idx.ToString(CultureInfo.InvariantCulture)
            Dim clauses As New List(Of String)()

            If includeCode Then
                clauses.Add("UPPER(COALESCE(v.Codice,'')) LIKE " & paramName)
                clauses.Add("REPLACE(REPLACE(UPPER(COALESCE(v.Codice,'')),'-',''),' ','') LIKE " & paramName)
            End If
            If includeDescription Then
                clauses.Add("UPPER(COALESCE(v.Descrizione1,'')) LIKE " & paramName)
                clauses.Add("UPPER(COALESCE(v.Descrizione2,'')) LIKE " & paramName)
                clauses.Add("REPLACE(REPLACE(UPPER(COALESCE(v.Descrizione1,'')),'-',''),' ','') LIKE " & paramName)
                clauses.Add("REPLACE(REPLACE(UPPER(COALESCE(v.Descrizione2,'')),'-',''),' ','') LIKE " & paramName)
            End If
            If includeVariant Then
                clauses.Add("UPPER(COALESCE(cl.Descrizione,'')) LIKE " & paramName)
                clauses.Add("UPPER(COALESCE(tg.Descrizione,'')) LIKE " & paramName)
                clauses.Add("UPPER(COALESCE(atc.Barcode,'')) LIKE " & paramName)
                clauses.Add("REPLACE(REPLACE(UPPER(COALESCE(atc.Barcode,'')),'-',''),' ','') LIKE " & paramName)
            End If

            If clauses.Count > 0 Then
                filters.Add("(" & String.Join(" OR ", clauses.ToArray()) & ")")
                cmd.Parameters.AddWithValue(paramName, "%" & token & "%")
                If usedTokens IsNot Nothing Then usedTokens.Add(token)
                idx += 1
            End If
        Next

        If filters.Count = 0 Then Return ""
        Return "(" & String.Join(" OR ", filters.ToArray()) & ")"
    End Function

    Private Sub AddCodeAffinityTokens(tokens As List(Of String), seen As HashSet(Of String), rawValue As String)
        If String.IsNullOrWhiteSpace(rawValue) Then Exit Sub

        Dim compact As String = NormalizeAffinityText(rawValue).Replace(" ", "")
        AddAffinityToken(tokens, seen, compact)

        For Each m As Match In Regex.Matches(compact, "[A-Z]{1,6}\d{2,8}[A-Z0-9]*")
            Dim value As String = m.Value
            AddAffinityToken(tokens, seen, value)
            If value.Length >= 5 AndAlso Regex.IsMatch(value, "\d$") Then
                AddAffinityToken(tokens, seen, value.Substring(0, value.Length - 1))
            End If
        Next
    End Sub

    Private Sub AddDescriptionAffinityTokens(tokens As List(Of String), seen As HashSet(Of String), rawText As String)
        If String.IsNullOrWhiteSpace(rawText) Then Exit Sub

        Dim text As String = NormalizeAffinityText(rawText)
        Dim patterns As String() = {
            "\b[A-Z]{1,6}\d{2,8}[A-Z0-9]*\b",
            "\b[A-Z]{1,6}[- ]?\d{2,8}[A-Z0-9]*\b",
            "\b\d{2,4}XL\b",
            "\bT\d{3,6}\b",
            "\bXP[- ]?\d{2,5}\b"
        }

        For Each pattern As String In patterns
            For Each m As Match In Regex.Matches(text, pattern)
                Dim token As String = m.Value.Replace(" ", "").Replace("-", "")
                AddAffinityToken(tokens, seen, token)
                If Regex.IsMatch(token, "^[A-Z]+\d{4,}$") Then
                    AddAffinityToken(tokens, seen, token.Substring(0, token.Length - 1))
                End If
            Next
        Next
    End Sub

    Private Sub AddAffinityToken(tokens As List(Of String), seen As HashSet(Of String), rawToken As String)
        If tokens Is Nothing OrElse seen Is Nothing OrElse String.IsNullOrWhiteSpace(rawToken) Then Exit Sub
        Dim token As String = NormalizeAffinityText(rawToken).Replace(" ", "")
        If token.Length < 3 Then Exit Sub
        If Not Regex.IsMatch(token, "\d") Then Exit Sub
        If seen.Contains(token) Then Exit Sub
        tokens.Add(token)
        seen.Add(token)
    End Sub

    Private Function ScoreCompanion(profile As AffinityProfile, item As RelatedItem) As Integer
        If profile Is Nothing OrElse item Is Nothing Then Return 0

        Dim score As Integer = 0
        Dim candidateText As String = NormalizeAffinityText(item.Nome & " " & item.Codice & " " & item.TagliaName & " " & item.ColoreName)
        Dim candidateCode As String = NormalizeAffinityText(item.Codice).Replace(" ", "")
        Dim candidateCompact As String = candidateText.Replace(" ", "")

        score += CountTokenMatches(candidateCode & " " & candidateCompact, profile.CodeTokens) * 1000
        score += CountTokenMatches(candidateCompact & " " & candidateText, profile.DescriptionTokens) * 700

        If profile.BrandId > 0 AndAlso item.BrandId = profile.BrandId Then score += 420
        If profile.CategoryId > 0 AndAlso item.CategoryId = profile.CategoryId Then score += 260
        If profile.TipologiaId > 0 AndAlso item.TipologiaId = profile.TipologiaId Then score += 180

        If SameAffinityValue(profile.Taglia, item.TagliaName) OrElse TextContainsAffinity(candidateText, profile.Taglia) Then score += 90

        Dim currentColor As String = FirstNonEmpty(ExtractColorKey(profile.Colore), NormalizeAffinityText(profile.Colore))
        Dim candidateColor As String = FirstNonEmpty(ExtractColorKey(item.ColoreName), ExtractColorKey(candidateText), NormalizeAffinityText(item.ColoreName))
        If Not String.IsNullOrEmpty(currentColor) AndAlso Not String.IsNullOrEmpty(candidateColor) Then
            If String.Equals(currentColor, candidateColor, StringComparison.OrdinalIgnoreCase) Then
                score += 10
            Else
                score += 80
            End If
        End If

        If item.IsAvailable Then score += 20

        Return score
    End Function

    Private Function CountTokenMatches(candidateText As String, tokens As List(Of String)) As Integer
        If String.IsNullOrWhiteSpace(candidateText) OrElse tokens Is Nothing Then Return 0
        Dim count As Integer = 0
        For Each token As String In tokens
            Dim normalizedToken As String = NormalizeAffinityText(token).Replace(" ", "")
            If normalizedToken.Length >= 3 AndAlso candidateText.Contains(normalizedToken) Then
                count += 1
            End If
        Next
        Return count
    End Function

    Private Function SameAffinityValue(a As String, b As String) As Boolean
        Dim leftValue As String = NormalizeAffinityText(a)
        Dim rightValue As String = NormalizeAffinityText(b)
        Return leftValue.Length > 0 AndAlso String.Equals(leftValue, rightValue, StringComparison.OrdinalIgnoreCase)
    End Function

    Private Function TextContainsAffinity(text As String, value As String) As Boolean
        Dim normalizedValue As String = NormalizeAffinityText(value)
        If normalizedValue.Length < 2 Then Return False
        Return (" " & NormalizeAffinityText(text) & " ").Contains(" " & normalizedValue & " ")
    End Function

    Private Function NormalizeAffinityText(value As String) As String
        If String.IsNullOrWhiteSpace(value) Then Return ""
        Dim text As String = HttpUtility.HtmlDecode(StripHtml(value)).ToUpperInvariant()
        text = Regex.Replace(text, "[^A-Z0-9]+", " ")
        text = Regex.Replace(text, "\s+", " ").Trim()
        Return text
    End Function

    Private Function ExtractColorKey(normalizedText As String) As String
        If String.IsNullOrWhiteSpace(normalizedText) Then Return ""
        Dim text As String = " " & NormalizeAffinityText(normalizedText) & " "

        Dim colorMap As New Dictionary(Of String, String)(StringComparer.OrdinalIgnoreCase) From {
            {" GIALLO ", "YELLOW"}, {" YELLOW ", "YELLOW"},
            {" NERO ", "BLACK"}, {" BLACK ", "BLACK"},
            {" CIANO ", "CYAN"}, {" CYAN ", "CYAN"}, {" AZZURRO ", "CYAN"},
            {" MAGENTA ", "MAGENTA"},
            {" ROSSO ", "RED"}, {" RED ", "RED"},
            {" BLU ", "BLUE"}, {" BLUE ", "BLUE"},
            {" BIANCO ", "WHITE"}, {" WHITE ", "WHITE"},
            {" GRIGIO ", "GREY"}, {" GREY ", "GREY"}, {" GRAY ", "GREY"}
        }

        For Each kvp As KeyValuePair(Of String, String) In colorMap
            If text.Contains(kvp.Key) Then Return kvp.Value
        Next

        Return ""
    End Function

    Private Function LoadSmartRelationFallback(row As DataRow, relationMode As String, maxItems As Integer) As List(Of RelatedItem)
        Dim results As New List(Of RelatedItem)()
        If row Is Nothing Then Return results

        Dim catId As Integer = GetRowInt(row, "CategorieId", 0)
        Dim tipologiaId As Integer = GetRowInt(row, "TipologieId", 0)
        Dim marcaId As Integer = FirstPositiveInt(GetRowInt(row, "MarcaId", 0), GetRowInt(row, "IdMarca", 0), GetRowInt(row, "MarcheId", 0))

        Try
            Using conn As New MySqlConnection(GetConnectionString())
                conn.Open()

                If relationMode = "compatibili" AndAlso tipologiaId > 0 Then
                    Using cmd As New MySqlCommand()
                        cmd.Connection = conn
                        cmd.CommandText = SimilarGroupSql("TipologieId", maxItems)
                        cmd.Parameters.AddWithValue("?n", _listino)
                        cmd.Parameters.AddWithValue("?id", _id)
                        cmd.Parameters.AddWithValue("?grp", tipologiaId)
                        AppendRelated(cmd, results, maxItems)
                    End Using
                End If

                If results.Count < maxItems AndAlso relationMode = "collegati" AndAlso marcaId > 0 Then
                    Using cmdBrand As New MySqlCommand()
                        cmdBrand.Connection = conn
                        cmdBrand.CommandText = SimilarGroupSql("MarcheId", maxItems)
                        cmdBrand.Parameters.AddWithValue("?n", _listino)
                        cmdBrand.Parameters.AddWithValue("?id", _id)
                        cmdBrand.Parameters.AddWithValue("?grp", marcaId)
                        AppendRelated(cmdBrand, results, maxItems)
                    End Using
                End If

                If results.Count < maxItems AndAlso catId > 0 Then
                    Using cmdCat As New MySqlCommand()
                        cmdCat.Connection = conn
                        cmdCat.CommandText = SimilarGroupSql("CategorieId", maxItems)
                        cmdCat.Parameters.AddWithValue("?n", _listino)
                        cmdCat.Parameters.AddWithValue("?id", _id)
                        cmdCat.Parameters.AddWithValue("?grp", catId)
                        AppendRelated(cmdCat, results, maxItems)
                    End Using
                End If
            End Using
        Catch ex As Exception
            KeepStoreLog.Error("articolo.aspx", "Errore LoadSmartRelationFallback " & relationMode & " (id=" & _id.ToString() & ")", ex, HttpContext.Current)
        End Try

        Return results
    End Function

    Private Sub AppendRelated(cmd As MySqlCommand, results As List(Of RelatedItem), maxItems As Integer)
        Dim seen As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        For Each it As RelatedItem In results
            Dim key As String = RelatedBusinessKey(it)
            If Not String.IsNullOrEmpty(key) Then seen.Add(key)
        Next

        Using rdr As MySqlDataReader = cmd.ExecuteReader()
            While rdr.Read() AndAlso results.Count < maxItems
                Dim idVal As Integer = SafeInt(rdr("id"), 0)
                If idVal <= 0 Then Continue While
                ' TAGLIE-COLORI-SITO-1A: una scheda per articolo; le altre varianti di questo si scelgono qui sopra.
                Dim hasVariants As Boolean = KeepStoreVariantChoice.Required(idVal)
                If hasVariants AndAlso idVal = _id Then Continue While

                Dim tcidVal As Integer = SafeInt(rdr("TCid"), -1)
                Dim codiceVal As String = Convert.ToString(rdr("Codice"))
                Dim eanVal As String = SafeReaderString(rdr, "Ean")
                Dim nameVal As String = Convert.ToString(rdr("Descrizione1"))
                Dim imageSlots As List(Of String) = StorefrontProductImageSlots.Resolve(New Object() {
                    SafeReaderString(rdr, "Img1"), SafeReaderString(rdr, "Img2"), SafeReaderString(rdr, "Img3"),
                    SafeReaderString(rdr, "Img4"), SafeReaderString(rdr, "Img5"), SafeReaderString(rdr, "Img6")})
                Dim imgVal As String = imageSlots(0)
                Dim imgHover As String = imageSlots(1)
                Dim netPrice As Nullable(Of Decimal) = SafeDec(rdr("Prezzo"), 0D)
                Dim effectiveGross As Nullable(Of Decimal) = ResolveEffectiveGross(netPrice,
                    SafeDec(rdr("PrezzoIvato"), 0D), SafeInt(rdr("IdIvaRC"), -1),
                    SafeDec(rdr("ValoreIvaRC"), -1D))
                ' Un solo modello delle offerte per prezzo, bollino e stato (gli errori tecnici non vanno in cache).
                Dim promotionModel As ProductPromotionDisplayModel = GetAuthorizedPromotionModel(idVal,
                                                                                                  tcidVal,
                                                                                                  netPrice,
                                                                                                  effectiveGross)
                Dim price As PriceContext = BuildAuthorizedPriceContext(idVal,
                                                                        tcidVal,
                                                                        netPrice,
                                                                        effectiveGross,
                                                                        promotionModel)

                Dim item As New RelatedItem()
                item.Id = idVal
                item.Tcid = tcidVal
                item.Nome = nameVal
                item.Img = imgVal
                item.ImgHover = imgHover
                item.Url = BuildProductUrl(idVal, tcidVal, includeTcid:=(_tcEnabled AndAlso tcidVal <> -1 AndAlso Not hasVariants))
                item.PrezzoHtml = BuildPriceHtml(price.CurrentPrice, price.OldPrice, price.IsPromo)
                item.InOfferta = price.IsPromo
                item.PromotionBadgeHtml = If(price.IsPromo, BuildRelatedPromotionBadgeHtml(promotionModel), String.Empty)
                item.PromotionSummaryHtml = ProductPromotionDisplayHelper.RenderCatalogSummaryHtml(promotionModel, _priceDisplayContext.IsVatExcluded)
                item.Codice = codiceVal
                item.Ean = eanVal
                item.BrandName = SafeReaderString(rdr, "MarcheDescrizione")
                item.CategoryName = FirstNonEmpty(SafeReaderString(rdr, "TipologieDescrizione"), SafeReaderString(rdr, "CategorieDescrizione"), SafeReaderString(rdr, "SettoriDescrizione"), item.BrandName)
                item.CategoryId = SafeInt(rdr("CategorieId"), 0)
                item.TipologiaId = SafeInt(rdr("TipologieId"), 0)
                item.BrandId = SafeInt(rdr("MarcheId"), 0)
                item.TagliaName = SafeReaderString(rdr, "TCTaglia")
                item.ColoreName = FirstNonEmpty(SafeReaderString(rdr, "TCColore"), ExtractColorKey(nameVal & " " & codiceVal))
                item.PriceValue = price.CurrentPrice
                item.OldPriceValue = price.OldPrice
                item.IsCurrent = False
                Dim availability As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromValues(
                    SafeDec(rdr("Giacenza"), 0D),
                    SafeDec(rdr("Disponibilita"), 0D),
                    SafeDec(rdr("Impegnata"), 0D),
                    SafeDec(rdr("InOrdine"), 0D),
                    0D,
                    HttpContext.Current)
                item.AvailabilityText = availability.Text
                item.AvailabilityHtml = availability.Html
                item.IsAvailable = availability.IsAvailable
                item.AvailableQty = availability.AvailableQty
                item.PromotionResolved = IsPromotionResolved(promotionModel)
                FinalizeRelatedItem(item)

                Dim businessKey As String = RelatedBusinessKey(item)
                If String.IsNullOrEmpty(businessKey) OrElse seen.Contains(businessKey) Then Continue While

                results.Add(item)
                seen.Add(businessKey)
            End While
        End Using
    End Sub

    Private Sub FinalizeRelatedItem(item As RelatedItem)
        If item Is Nothing Then Exit Sub

        If String.IsNullOrWhiteSpace(item.Img) Then item.Img = ThemeManager.PlaceholderProductImageUrl()
        If String.IsNullOrWhiteSpace(item.ImgHover) Then item.ImgHover = item.Img
        If String.IsNullOrWhiteSpace(item.CategoryName) Then item.CategoryName = "Catalogo"
        If String.IsNullOrWhiteSpace(item.BrandName) Then item.BrandName = ""
        If String.IsNullOrWhiteSpace(item.Url) Then item.Url = BuildProductUrl(item.Id, item.Tcid, includeTcid:=(_tcEnabled AndAlso item.Tcid <> -1))

        item.BusinessKey = RelatedBusinessKey(item)
        item.AddToCartUrl = BuildCartAddUrl(item.Id, item.Tcid)
        Dim hasVariants As Boolean = KeepStoreVariantChoice.Required(item.Id)
        Dim cartUnavailable As Boolean = RelatedCartUnavailable(item.Tcid, item.AvailableQty) OrElse (hasVariants AndAlso item.Tcid <= 0)
        item.QuickNativeCartAttributes = If(cartUnavailable,
                                            "type='button' disabled='disabled' aria-disabled='true'",
                                            "type='submit' " & BuildNativeCartButtonAttributes(item.Id, item.Tcid, item.AddToCartUrl))
        item.CartButtonClass = "box-icon add-to-cart btn-icon-action hover-tooltip js-ks-cart-link" & If(cartUnavailable, " ks-card-buy-unavailable", "")
        item.CartButtonLabel = If(cartUnavailable, "Non disponibile", "Acquista: aggiungi al carrello")
        item.CartButtonTooltip = If(cartUnavailable, "Non disponibile", "Acquista")
        If hasVariants AndAlso Not cartUnavailable Then
            item.QuickNativeCartAttributes = "type='button' data-ks-choose-url='" & EncodeAttr(item.Url) & "'"
            item.CartButtonLabel = KeepStoreVariantChoice.ChooseText
            item.CartButtonTooltip = KeepStoreVariantChoice.ChooseText
        End If
        If PdpPricesReserved Then
            item.QuickNativeCartAttributes = "type='button' data-ks-choose-url='" & EncodeAttr(KeepStorePriceVisibility.LoginUrlForArticle(HttpContext.Current, item.Id, If(hasVariants, -1, item.Tcid))) & "'"
            item.CartButtonClass = "box-icon add-to-cart btn-icon-action hover-tooltip ks-card-login"
            item.CartButtonLabel = KeepStorePriceVisibility.LoginActionText
            item.CartButtonTooltip = KeepStorePriceVisibility.LoginActionText
        End If
        item.PrimaryNativeCartAttributes = If(PdpPricesReserved, item.QuickNativeCartAttributes, BuildNativeCartButtonAttributes(item.Id, item.Tcid, item.AddToCartUrl))
        item.WishlistUrl = BuildWishlistAddUrl(item.Id, item.Tcid)
        item.QuickViewAttrs = BuildActionDataAttributes(item)
        If PdpPricesReserved Then
            item.QuickViewAttrs &= " data-ks-purchasable='login'"
        ElseIf cartUnavailable Then
            item.QuickViewAttrs &= " data-ks-purchasable='0'"
        End If
        If hasVariants Then item.QuickViewAttrs &= " data-ks-choose='1'"
        item.CompareAttrs = item.QuickViewAttrs
    End Sub

    ' PDP-RELATED-UNAVAILABLE-BUY-1A: la scheda di un riquadro non offre il carrello quando la giacenza netta della sua riga
    ' e sotto 1 pezzo (lo stesso calcolo del carrello, che rifiuta ogni aumento oltre il netto) e la riga e l'identita che il
    ' carrello aggiunge: TCid -1 (articolo) o positivo (variante). Con TCid 0 il carrello usa -1: resta il pulsante di sempre.
    Private Shared Function RelatedCartUnavailable(ByVal tcid As Integer, ByVal availableQty As Decimal) As Boolean
        Return (tcid = -1 OrElse tcid > 0) AndAlso availableQty < 1D
    End Function

    Private Function RelatedBusinessKey(item As RelatedItem) As String
        If item Is Nothing Then Return ""
        If Not String.IsNullOrWhiteSpace(item.BusinessKey) Then Return item.BusinessKey

        Dim variantSuffix As String = ""
        If item.Tcid >= 0 AndAlso Not KeepStoreVariantChoice.Required(item.Id) Then
            variantSuffix = ":TC:" & item.Tcid.ToString(CultureInfo.InvariantCulture)
        End If

        Dim eanKey As String = NormalizeBusinessIdentifier(item.Ean)
        If Not String.IsNullOrWhiteSpace(eanKey) Then Return "EAN:" & eanKey & variantSuffix

        Dim codiceKey As String = NormalizeBusinessIdentifier(item.Codice)
        If Not String.IsNullOrWhiteSpace(codiceKey) Then Return "COD:" & codiceKey & variantSuffix

        Dim textKey As String = NormalizeBusinessText(item.BrandName & "|" & item.Nome)
        If Not String.IsNullOrWhiteSpace(textKey) Then Return "TXT:" & textKey & variantSuffix

        Return "ID:" & item.Id.ToString(CultureInfo.InvariantCulture) & ":" & item.Tcid.ToString(CultureInfo.InvariantCulture)
    End Function

    Private Function BuildActionDataAttributes(item As RelatedItem) As String
        If item Is Nothing Then Return ""

        Dim priceText As String = BuildPriceText(item.PriceValue)
        Dim descriptionText As String = FirstNonEmpty(item.CategoryName, item.BrandName, item.AvailabilityText, "Prodotto")

        Dim sb As New StringBuilder()
        sb.Append("data-ks-id='").Append(EncodeAttr(item.Id.ToString(CultureInfo.InvariantCulture))).Append("' ")
        sb.Append("data-ks-tcid='").Append(EncodeAttr(item.Tcid.ToString(CultureInfo.InvariantCulture))).Append("' ")
        sb.Append("data-ks-title='").Append(EncodeAttr(item.Nome)).Append("' ")
        sb.Append("data-ks-brand='").Append(EncodeAttr(item.BrandName)).Append("' ")
        sb.Append("data-ks-category='").Append(EncodeAttr(item.CategoryName)).Append("' ")
        sb.Append("data-ks-url='").Append(EncodeAttr(item.Url)).Append("' ")
        sb.Append("data-ks-img='").Append(EncodeAttr(item.Img)).Append("' ")
        sb.Append("data-ks-price='").Append(EncodeAttr(priceText)).Append("' ")
        ' Prezzo precedente solo con lo sconto mostrato: OldPrice e gia deciso dalla regola unica in BuildAuthorizedPriceContext.
        If item.OldPriceValue.HasValue AndAlso item.OldPriceValue.Value > 0D Then sb.Append("data-ks-old-price='").Append(EncodeAttr(FormatMoney(item.OldPriceValue.Value))).Append("' ")
        sb.Append("data-ks-available='").Append(EncodeAttr(item.AvailabilityText)).Append("' ")
        If Not PdpPricesReserved Then sb.Append("data-ks-cart-url='").Append(EncodeAttr(item.AddToCartUrl)).Append("' ")
        sb.Append("data-ks-description='").Append(EncodeAttr(ThemeManager.CompactText(descriptionText, 140))).Append("'")
        Return sb.ToString()
    End Function

    Private Function BuildCartAddUrl(id As Integer, tcid As Integer) As String
        If tcid <= 0 Then tcid = -1
        Return ResolveUrl("~/cart_add.aspx?id=" & HttpUtility.UrlEncode(id.ToString(CultureInfo.InvariantCulture)) &
                          "&TCid=" & HttpUtility.UrlEncode(tcid.ToString(CultureInfo.InvariantCulture)) &
                          "&qty=1")
    End Function

    Private Function BuildWishlistAddUrl(id As Integer, tcid As Integer) As String
        Return ResolveUrl("~/wishlist_add.aspx?id=" & HttpUtility.UrlEncode(id.ToString(CultureInfo.InvariantCulture)) &
                          "&TCid=" & HttpUtility.UrlEncode(tcid.ToString(CultureInfo.InvariantCulture)))
    End Function

    ' SITE-CARDS-THUMB-1A: foto degli elenchi (insieme, simili, correlati, visti) con la miniatura "_" valida; item.Img resta l'originale
    ' per anteprima rapida e confronto (data-ks-img).
    Protected Function CardImg(ByVal value As Object) As String
        Return StorefrontCardImage.CardUrl(Convert.ToString(value, CultureInfo.InvariantCulture))
    End Function

    Private Function EncodeAttr(value As String) As String
        Return HttpUtility.HtmlAttributeEncode(If(value, String.Empty))
    End Function

    Private Function SafeReaderString(rdr As MySqlDataReader, columnName As String) As String
        If rdr Is Nothing OrElse String.IsNullOrWhiteSpace(columnName) Then Return ""
        Try
            Dim ordinal As Integer = rdr.GetOrdinal(columnName)
            If ordinal < 0 OrElse rdr.IsDBNull(ordinal) Then Return ""
            Return Convert.ToString(rdr.GetValue(ordinal))
        Catch
            Return ""
        End Try
    End Function

    Private Function BuildCategoryCaption(row As DataRow) As String
        If row Is Nothing Then Return "Catalogo"
        Return FirstNonEmpty(GetRowString(row, "TipologieDescrizione"),
                             GetRowString(row, "CategorieDescrizione"),
                             GetRowString(row, "SettoriDescrizione"),
                             GetRowString(row, "MarcheDescrizione"),
                             "Catalogo")
    End Function

    Private Function NormalizeBusinessIdentifier(value As String) As String
        If String.IsNullOrWhiteSpace(value) Then Return ""
        Return value.Trim().ToUpperInvariant().Replace(" ", String.Empty)
    End Function

    Private Function NormalizeBusinessText(value As String) As String
        If String.IsNullOrWhiteSpace(value) Then Return ""
        Dim text As String = value.Trim().ToUpperInvariant()
        text = Regex.Replace(text, "\s+", " ")
        Return text
    End Function

    Private Function SafeInt(v As Object, fallback As Integer) As Integer
        If v Is Nothing OrElse v Is DBNull.Value Then Return fallback
        Dim n As Integer
        If Integer.TryParse(Convert.ToString(v), n) Then Return n
        Return fallback
    End Function

    Private Function SafeDec(v As Object, fallback As Decimal) As Decimal
        If v Is Nothing OrElse v Is DBNull.Value Then Return fallback
        Dim d As Decimal
        If TryParseKeepStoreDecimal(v, d) Then Return d
        Return fallback
    End Function


    Private Function GetProductRow(id As Integer, tcid As Integer, includeTcidFilter As Boolean) As DataRow
        ' Le varianti positive richiedono una corrispondenza esatta; LoadPage gestisce il redirect esplicito.
        ' Il ripiego storico resta ammesso soltanto per i TCid non variante (-1/0).
        Try
            Dim row As DataRow = TryGetProductRowInternal(id, tcid, includeTcidFilter)
            If row Is Nothing AndAlso includeTcidFilter AndAlso tcid <= 0 Then
                row = TryGetProductRowInternal(id, tcid, False)
            End If
            Return row
        Catch ex As Exception
            KeepStoreLog.Error("articolo.aspx", "Errore GetProductRow (id=" & id.ToString() & ", tcid=" & tcid.ToString() & ", listino=" & _listino.ToString() & ")", ex, HttpContext.Current)
            _productReadFailed = True
            Return Nothing
        End Try
    End Function

    Private Function TryGetProductRowInternal(id As Integer, tcid As Integer, includeTcidFilter As Boolean) As DataRow
        Return TryGetProductRowInternal(id, tcid, includeTcidFilter, _listino)
    End Function

    Private Function TryGetProductRowInternal(id As Integer, tcid As Integer, includeTcidFilter As Boolean, explicitListino As Integer) As DataRow
        If explicitListino <= 0 Then Return Nothing
        Dim sql As String = BuildProductSql(includeTcidFilter)

        Using cn As New MySqlConnection(GetConnectionString())
            cn.Open()
            Using cmd As New MySqlCommand(sql, cn)
                cmd.Parameters.AddWithValue("@id", id)
                cmd.Parameters.AddWithValue("@nlistino", explicitListino)

                If includeTcidFilter Then
                    cmd.Parameters.AddWithValue("@tcid", tcid)
                End If

                Dim dt As New DataTable()
                Using da As New MySqlDataAdapter(cmd)
                    da.Fill(dt)
                End Using

                If dt.Rows.Count = 0 Then Return Nothing
                Return dt.Rows(0)
            End Using
        End Using
    End Function

    Private Function BuildProductSql(includeTcidFilter As Boolean) As String
        Dim sb As New StringBuilder()

        sb.AppendLine("SELECT productSource.*, extraImages.Img5, extraImages.Img6")
        sb.AppendLine("FROM vsuperarticoli productSource")
        sb.AppendLine("LEFT JOIN (SELECT id AS ImageArticleId, Img5, Img6 FROM articoli) extraImages ON extraImages.ImageArticleId=productSource.id")
        sb.AppendLine("WHERE ID=@id AND NListino=@nlistino")

        If includeTcidFilter Then
            sb.AppendLine("  AND TCid=@tcid")
        End If

        sb.AppendLine("ORDER BY")
        sb.AppendLine("  CASE")
        ' Keep row selection aligned with cart/add-to-cart: QntMinima wins, Multipli is fallback.
        sb.AppendLine("    WHEN COALESCE(InOfferta,0)=1 AND (OfferteDataInizio IS NULL OR OfferteDataInizio<=CURDATE()) AND (OfferteDataFine IS NULL OR OfferteDataFine>=CURDATE()) AND ((COALESCE(OfferteQntMinima,0)>0 AND COALESCE(OfferteQntMinima,0)<=1) OR (COALESCE(OfferteQntMinima,0)<=0 AND COALESCE(OfferteMultipli,0)>0 AND MOD(1, COALESCE(OfferteMultipli,0))=0)) THEN 0")
        sb.AppendLine("    WHEN COALESCE(InOfferta,0)<>1 OR COALESCE(OfferteDettagliId,0)=0 THEN 1")
        sb.AppendLine("    ELSE 2")
        sb.AppendLine("  END,")
        sb.AppendLine("  CASE WHEN COALESCE(PrezzoPromoIvato,0)>0 THEN PrezzoPromoIvato WHEN COALESCE(PrezzoPromo,0)>0 THEN PrezzoPromo ELSE COALESCE(PrezzoIvato, Prezzo, 999999999) END ASC,")
        sb.AppendLine("  COALESCE(PrezzoIvato, Prezzo, 999999999) ASC,")
        sb.AppendLine("  COALESCE(OfferteDettagliId,0) ASC")
        sb.AppendLine("LIMIT 1")
        Return sb.ToString()
    End Function

    Private Function BuildProductDetailViewModel(row As DataRow) As ProductDetailViewModel
        If row Is Nothing Then Return Nothing

        Dim productId As Integer = FirstPositiveInt(GetRowInt(row, "ID", 0), GetRowInt(row, "id", 0), _id)
        Dim selectedTcid As Integer = GetRowInt(row, "TCid", _tcid)
        Dim productName As String = FirstNonEmpty(GetRowString(row, "Descrizione1"), GetRowString(row, "Nome"), GetRowString(row, "Descrizione"), "Articolo")
        Dim productCode As String = FirstNonEmpty(GetRowString(row, "Codice"), GetRowString(row, "SKU"))
        Dim ean As String = FirstNonEmpty(GetRowString(row, "Ean"), GetRowString(row, "EAN"))
        Dim brandName As String = FirstNonEmpty(GetRowString(row, "MarcheDescrizione"), GetRowString(row, "Marca"))
        Dim categoryName As String = FirstNonEmpty(GetRowString(row, "TipologieDescrizione"), GetRowString(row, "CategorieDescrizione"), GetRowString(row, "SettoriDescrizione"), "Catalogo")

        Dim price As PriceContext = BuildAuthorizedPriceContext(productId,
                                                                selectedTcid,
                                                                GetRowDecimal(row, "Prezzo"),
                                                                ResolveEffectiveProductGross(row))

        Dim shortDesc As String = FirstNonEmpty(GetRowString(row, "Descrizione2"), GetRowString(row, "Sottotitolo"))
        Dim shortDescHtml As String = String.Empty
        If Not String.IsNullOrEmpty(shortDesc) Then
            shortDescHtml = "<li><p class=""body-text-3"">" & Server.HtmlEncode(shortDesc) & "</p></li>"
        End If

        Dim galleryImageUrls As List(Of String) = BuildProductDetailGalleryImageUrls(row)
        Dim mainImageUrl As String = galleryImageUrls(0)
        Dim placeholderImageUrl As String = ThemeManager.PlaceholderProductImageUrl()

        Dim longValue As String = FirstNonEmpty(GetRowString(row, "DescrizioneHTML"), GetRowString(row, "DescrizioneLunga"), GetRowString(row, "Descrizione2"))
        Dim availabilityModel As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(row, HttpContext.Current)
        Dim availabilityText As String = availabilityModel.Text
        Dim availabilityCss As String = availabilityModel.StatusCssClass

        Dim isRefurbished As Boolean = (GetRowInt(row, "Ricondizionato", 0) = 1)
        Dim refurbishedNote As String = GetRowString(row, "NoteRicondizionato")
        Dim refurbishedText As String = String.Empty
        If isRefurbished Then
            refurbishedText = FirstNonEmpty(refurbishedNote, "Articolo ricondizionato")
        End If

        Dim includeTcid As Boolean = (_tcEnabled AndAlso selectedTcid <> -1)
        Dim hasVariants As Boolean = (_tcEnabled AndAlso pnlVariants.Visible AndAlso ddlTc.Items.Count > 1)
        Dim variantSummary As String = "non abilitate"
        If hasVariants Then
            variantSummary = ddlTc.Items.Count.ToString(CultureInfo.InvariantCulture) & " varianti, TCId selezionato " & selectedTcid.ToString(CultureInfo.InvariantCulture)
        End If

        Dim seoTitle As String = productName
        If Not String.IsNullOrWhiteSpace(brandName) Then
            seoTitle &= " | " & brandName
        End If

        Dim canonicalUrl As String = BuildCanonicalUrl()
        Dim metaDescription As String = BuildMetaDescription(row, productName)
        Dim openGraphImageUrl As String = String.Empty
        If Not String.IsNullOrWhiteSpace(mainImageUrl) Then
            openGraphImageUrl = MakeAbsoluteUrl(mainImageUrl)
        End If

        Return New ProductDetailViewModel() With {
            .ProductId = productId,
            .TCId = selectedTcid,
            .ProductName = productName,
            .ProductCode = productCode,
            .Ean = ean,
            .BrandName = brandName,
            .CategoryName = categoryName,
            .ProductUrl = BuildProductUrl(productId, selectedTcid, includeTcid),
            .MainImageUrl = mainImageUrl,
            .PlaceholderImageUrl = placeholderImageUrl,
            .ShortDescriptionHtml = shortDescHtml,
            .LongDescriptionHtml = KeepStoreDescriptionHtml.NormalizeDescription(longValue),
            .TechnicalInfoHtml = String.Empty,
            .PriceHtml = BuildPriceHtml(price.CurrentPrice, price.OldPrice, price.IsPromo),
            .PriceText = BuildPriceText(price.CurrentPrice),
            .OldPriceText = BuildPriceText(price.OldPrice),
            .IvaLabel = price.IvaLabel,
            .PromoText = If(price.IsPromo, "In offerta", String.Empty),
            .IsPromo = price.IsPromo,
            .AvailabilityHtml = availabilityModel.Html,
            .AvailabilityText = availabilityText,
            .AvailabilityCss = availabilityCss,
            .IsAvailable = availabilityModel.IsAvailable,
            .IsRefurbished = isRefurbished,
            .RefurbishedText = refurbishedText,
            .RefurbishedBadgeUrl = "/Public/assets/images/img/refurbished.png",
            .QuantityText = "1",
            .AddToCartEnabled = False,
            .CanAddToCart = False,
            .AddToCartPlaceholderText = "preview locale: carrello reale non collegato",
            .ShowVariants = hasVariants,
            .HasVariants = hasVariants,
            .SelectedVariantTCId = selectedTcid,
            .VariantSummaryText = variantSummary,
            .ReviewsSummaryText = String.Empty,
            .RelatedProductsTitle = String.Empty,
            .HasRelatedProducts = False,
            .HasRecentProducts = False,
            .SeoTitle = seoTitle,
            .SeoMetaDescription = metaDescription,
            .CanonicalUrl = canonicalUrl,
            .OpenGraphImageUrl = openGraphImageUrl,
            .JsonLdHtml = BuildProductJsonLd(row, canonicalUrl, metaDescription),
            .GalleryDomId = String.Empty,
            .GalleryThumbsDomId = String.Empty,
            .SupportsSwiperGallery = False,
            .SupportsPhotoSwipe = False,
            .SupportsDriftZoom = False,
            .SupportsQuantityStepper = False,
            .GalleryImageUrls = galleryImageUrls
        }
    End Function

    Private Function BuildProductDetailGalleryImageUrls(row As DataRow) As List(Of String)
        Return StorefrontProductImageSlots.FromDataItem(row)
    End Function

    Private Sub BindProduct(row As DataRow)
        pnlProduct.Visible = True
        phNotFound.Visible = False

        Dim nome As String = FirstNonEmpty(GetRowString(row, "Descrizione1"), GetRowString(row, "Nome"), GetRowString(row, "Descrizione"))
        If String.IsNullOrEmpty(nome) Then
            nome = "Articolo"
        End If

        Dim taxonomy As CatalogTaxonomyContext = GetProductTaxonomyContext(row)
        _productBreadcrumbItems = taxonomy.BreadcrumbItems(nome, BuildCanonicalUrl())
        ProductBreadcrumb.Bind(_productBreadcrumbItems)
        litNome.Text = Server.HtmlEncode(nome)

        Dim categoryName As String = taxonomy.MostSpecificName
        lnkCategory.Text = Server.HtmlEncode(categoryName)
        lnkCategory.NavigateUrl = BuildCategoryCatalogUrl(row)
        phCategoryInfo.Visible = (Not String.IsNullOrEmpty(categoryName))
        litCategoryInfo.Text = Server.HtmlEncode(categoryName)

        Dim codice As String = FirstNonEmpty(GetRowString(row, "Codice"), GetRowString(row, "SKU"))
        litCodice.Text = Server.HtmlEncode(codice)
        litCodice4.Text = Server.HtmlEncode(codice)

        Dim ean As String = FirstNonEmpty(GetRowString(row, "Ean"), GetRowString(row, "EAN"))
        If Not String.IsNullOrEmpty(ean) Then
            phEan.Visible = True
            phEanInfo.Visible = True
            litEan.Text = Server.HtmlEncode(ean)
            litEan4.Text = Server.HtmlEncode(ean)
        Else
            phEan.Visible = False
            phEanInfo.Visible = False
            litEan4.Text = String.Empty
        End If

        ' Marca
        Dim brandName As String = FirstNonEmpty(GetRowString(row, "MarcheDescrizione"), GetRowString(row, "Marca"))
        Dim brandId As Integer = FirstPositiveInt(GetRowInt(row, "MarcaId", 0), GetRowInt(row, "IdMarca", 0), GetRowInt(row, "MarcheId", 0))
        If brandId > 0 AndAlso Not String.IsNullOrEmpty(brandName) Then
            phBrand.Visible = True
            phBrandInfo.Visible = True

            Dim brandLogoUrl As String = NormalizeBrandLogoUrl(GetRowString(row, "Marche_img"))
            lnkMarca.Text = BuildPrimaryBrandLinkHtml(brandName, brandLogoUrl)
            lnkMarca.NavigateUrl = BuildBrandCatalogUrl(row, brandId)

            litMarcaInfo.Text = Server.HtmlEncode(brandName)
        Else
            phBrand.Visible = False
            phBrandInfo.Visible = False
            litMarcaInfo.Text = String.Empty
        End If

        ' Prezzi
        Dim selectedTcid As Integer = GetRowInt(row, "TCid", _tcid)
        Dim promotionModel As ProductPromotionDisplayModel = GetAuthorizedPromotionModel(_id,
                                                                                          selectedTcid,
                                                                                          GetRowDecimal(row, "Prezzo"),
                                                                                          ResolveEffectiveProductGross(row))
        Dim price As PriceContext = BuildAuthorizedPriceContext(_id,
                                                                selectedTcid,
                                                                GetRowDecimal(row, "Prezzo"),
                                                                ResolveEffectiveProductGross(row),
                                                                promotionModel)

        ' Prezzo nel riquadro di acquisto (unico punto in cui il prezzo e mostrato in alto)
        litPriceHtml2.Text = BuildPriceHtml(price.CurrentPrice, price.OldPrice, price.IsPromo)
        litPriceDisplayLabel.Text = If(PdpPricesReserved, String.Empty, _priceDisplayContext.DisplayLabel)
        litPriceInfo.Text = BuildPriceText(price.CurrentPrice)
        litIvaInfo.Text = If(PdpPricesReserved, String.Empty, Server.HtmlEncode(price.IvaLabel))
        BindCommercialProductInfo(row)

        ' Riga dell'offerta sotto il prezzo: risparmio e percentuale sono la differenza fra i due prezzi stampati (regola unica dello sconto
        ' mostrato); la scadenza e quella dell'offerta applicata al prezzo. Quando la riga c'e, la scheda "gia applicata" non si ripete sotto.
        Dim offerLineHtml As String = String.Empty
        If price.IsPromo AndAlso price.OldPrice.HasValue AndAlso price.CurrentPrice.HasValue Then
            Dim shownDiscount As StorefrontPromotionDisplay = StorefrontPromotionDisplayPolicy.Resolve(price.OldPrice.Value, price.CurrentPrice.Value)
            If shownDiscount.HasDiscount Then
                Dim lineBuilder As New StringBuilder()
                lineBuilder.Append("<p class=""ks-pdp-offer-line""><strong class=""ks-pdp-offer-line__saving"">Risparmi ")
                lineBuilder.Append(Server.HtmlEncode(FormatMoney(shownDiscount.Savings)))
                lineBuilder.Append(" (-").Append(shownDiscount.Percent.ToString(CultureInfo.InvariantCulture)).Append("%)</strong>")
                If promotionModel IsNot Nothing AndAlso promotionModel.HasDefaultQuantityOffer AndAlso promotionModel.BestDefaultQuantityEndsOn.HasValue Then
                    lineBuilder.Append(" <span class=""ks-pdp-offer-line__until"">Offerta valida fino al ")
                    lineBuilder.Append(Server.HtmlEncode(promotionModel.BestDefaultQuantityEndsOn.Value.ToString("dd/MM/yyyy", ItCulture)))
                    lineBuilder.Append("</span>")
                End If
                lineBuilder.Append("</p>")
                offerLineHtml = lineBuilder.ToString()
            End If
        End If
        litOfferLine.Text = offerLineHtml

        Dim buyBoxOffersHtml As String = String.Empty
        If promotionModel IsNot Nothing AndAlso promotionModel.HasOffers Then
            buyBoxOffersHtml = ProductPromotionDisplayHelper.RenderBuyBoxOffersHtml(promotionModel,
                                                                                    _priceDisplayContext.IsVatExcluded,
                                                                                    offerLineHtml.Length > 0)
        End If
        Dim hasBuyBoxOffers As Boolean = Not String.IsNullOrEmpty(buyBoxOffersHtml)
        phPromotionOffers.Visible = hasBuyBoxOffers
        litPromotionOffers.Text = If(hasBuyBoxOffers, buyBoxOffersHtml, String.Empty)
        phOffersLink.Visible = hasBuyBoxOffers
        litOffersLinkText.Text = If(promotionModel IsNot Nothing AndAlso promotionModel.HasQuantityTierOffer, "Offerte a quantità", "Altre offerte")
        ' Stesso modello del riquadro: le righe "Promozione" di "Informazioni prodotto" sono gia codificate dal modulo che le compone.
        litPromotionInfo.Text = If(promotionModel IsNot Nothing AndAlso promotionModel.HasOffers, If(promotionModel.InfoHtml, String.Empty), String.Empty)

        Dim isRefurbished As Boolean = (GetRowInt(row, "Ricondizionato", 0) = 1)
        phRefurbished.Visible = isRefurbished
        If isRefurbished Then
            Dim noteRefurbished As String = GetRowString(row, "NoteRicondizionato")
            If Not String.IsNullOrWhiteSpace(noteRefurbished) Then
                litRefurbishedNote.Text = "<span class='body-text-3' style='font-weight:500;'>" & Server.HtmlEncode(noteRefurbished) & "</span>"
            Else
                litRefurbishedNote.Text = String.Empty
            End If
        Else
            litRefurbishedNote.Text = String.Empty
        End If

        ' Descrizione breve
        Dim shortDesc As String = FirstNonEmpty(GetRowString(row, "Descrizione2"), GetRowString(row, "Sottotitolo"))
        If String.IsNullOrEmpty(shortDesc) Then
            litShortDesc.Text = ""
        Else
            litShortDesc.Text = "<li><p class=""body-text-3"">" & Server.HtmlEncode(shortDesc) & "</p></li>"
        End If

        ' Descrizione lunga (preferisco HTML)
        Dim longValue As String = FirstNonEmpty(GetRowString(row, "DescrizioneHTML"), GetRowString(row, "DescrizioneLunga"), GetRowString(row, "Descrizione2"))
        litLongDesc.Text = KeepStoreDescriptionHtml.NormalizeDescription(longValue)
        ' PDP-SECTIONS-RESTYLE-1A: senza descrizione la sezione e la sua voce d'indice non si mostrano.
        phDescSection.Visible = Not String.IsNullOrWhiteSpace(litLongDesc.Text)

        ' Disponibilità (Arrivo)
        Dim availabilityModel As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(row, HttpContext.Current)
        _pdpStructuredAvailability = availabilityModel
        Dim availabilityText As String = availabilityModel.Text
        Dim availabilityHtml As String = availabilityModel.Html
        phAvailabilityInfo.Visible = Not String.IsNullOrEmpty(availabilityText)
        If _variantChoicePending Then
            If _variantOptions.Count = 0 Then
                ' Pezzi solo sulla riga senza variante, che non si vende.
                _pdpStructuredAvailability = AvailabilityDisplayHelper.BuildFromValues(0D, 0D, 0D, 0D, 0D, HttpContext.Current)
                availabilityHtml = _pdpStructuredAvailability.Html
            ElseIf Not PdpBuyUnavailable Then
                availabilityHtml = Server.HtmlEncode(KeepStoreVariantChoice.ChooseText & " per vedere la disponibilità.")
            End If
        End If
        litBuyBoxAvailability.Text = availabilityHtml
        litAvailabilityInfo.Text = availabilityHtml

        BindProductShippingInfo(_id, _listino)
        BindExternalProductLinks(row)

        ' Varianti (Taglia/Colore)
        Dim currentTcid As Integer = GetRowInt(row, "TCid", _tcid)
        ' Mantengo il TCid effettivo caricato (serve per Aggiungi al carrello anche quando il dropdown non è visibile)
        _tcid = currentTcid
        BindVariantsIfNeeded(_id, currentTcid)

        ' Immagini
        BindImages(row, nome)
        EmitRecentlyViewedClientScript(row, categoryName, brandName, codice, currentTcid)

        ' Quantità desiderata e stato carrello corrente.
        BindPdpCartState(_id, currentTcid, True)
        BindProductTools(nome, codice, If(price.CurrentPrice.HasValue AndAlso price.CurrentPrice.Value > 0D, FormatMoney(price.CurrentPrice.Value) & " " & ChrW(&H20AC), String.Empty))
    End Sub

    ' PDP-TOOLS-1A: sito del produttore e scheda tecnica dalla riga gia caricata (la vista li espone: nessuna query in piu); si mostrano
    ' solo gli indirizzi che il modulo accetta (http/https verso un nome di dominio: il segnaposto "http://" non passa).
    Private Sub BindExternalProductLinks(row As DataRow)
        Dim manufacturerUrl As String = KeepStoreShareLinks.ExternalUrl(GetRowString(row, "LinkProduttore"))
        Dim brochureUrl As String = KeepStoreShareLinks.ExternalUrl(GetRowString(row, "Brochure"))
        ' Una scheda tecnica uguale al sito del produttore non si ripete.
        If String.Equals(brochureUrl, manufacturerUrl, StringComparison.OrdinalIgnoreCase) Then brochureUrl = ""
        phManufacturerLink.Visible = (manufacturerUrl <> "")
        phBrochureLink.Visible = (brochureUrl <> "")
        If manufacturerUrl <> "" Then
            lnkManufacturer.NavigateUrl = manufacturerUrl
            lnkManufacturer.Text = Server.HtmlEncode(KeepStoreShareLinks.ExternalHost(manufacturerUrl))
        End If
        If brochureUrl <> "" Then
            lnkBrochure.NavigateUrl = brochureUrl
            lnkBrochure.Text = Server.HtmlEncode("Apri il documento (" & KeepStoreShareLinks.ExternalHost(brochureUrl) & ")")
        End If
    End Sub

    Private _pdpShareUrl As String = String.Empty
    Private _pdpShareTitle As String = String.Empty

    Protected ReadOnly Property PdpShareUrlAttribute As String
        Get
            Return EncodeAttr(_pdpShareUrl)
        End Get
    End Property

    Protected ReadOnly Property PdpShareTitleAttribute As String
        Get
            Return EncodeAttr(_pdpShareTitle)
        End Get
    End Property

    ' PDP-TOOLS-1A: strumenti del riquadro d'acquisto. Azienda, indirizzo canonico e contatti vengono dall'identita dell'host; il canale
    ' (WhatsApp o e-mail) e il primo con la spunta Scheda della maschera "Canali social" (SOCIAL-CHANNELS-2B). Nessun valore arriva dall'utente. Senza indirizzo canonico (host non riconosciuto) restano
    ' la stampa e il rimando all'assistenza. La richiesta di avviso e un messaggio al negozio, non un'iscrizione: lo dice anche il testo.
    Private Sub BindProductTools(ByVal productName As String, ByVal productCode As String, ByVal priceText As String)
        Dim tenant As StorefrontSeoTenantIdentity = Nothing
        Try
            tenant = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
        Catch
            tenant = Nothing
        End Try

        Dim shareUrl As String = String.Empty
        Dim supportEmail As String = String.Empty
        Dim channel As KeepStoreContactItem = Nothing
        If tenant IsNot Nothing Then
            Dim relativePath As String = ResolveUrl("~/articolo.aspx?id=" & _id.ToString(CultureInfo.InvariantCulture) &
                                                    If(_tcidPresent, "&TCid=" & _tcid.ToString(CultureInfo.InvariantCulture), String.Empty))
            shareUrl = KeepStoreShareLinks.ExternalUrl(StorefrontCanonicalHostPolicy.BuildCanonicalUrl(tenant, relativePath))
            supportEmail = If(tenant.SupportEmail, String.Empty)
            channel = KeepStoreContactWidget.ForCompany(tenant.CompanyId).ProductChannel
            litPrintCompany.Text = If(tenant.CompanyName, String.Empty)
        End If
        litPrintUrl.Text = shareUrl
        litPrintDate.Text = DateTime.Now.ToString("dd/MM/yyyy", ItCulture)

        ' Condividi: solo con un indirizzo canonico valido.
        _pdpShareUrl = shareUrl
        _pdpShareTitle = productName
        phToolShare.Visible = (shareUrl <> "")
        litShareLinks.Text = KeepStoreShareLinks.ShareLinksHtml(shareUrl, productName)

        ' Richiedi informazioni: canale della scheda (WhatsApp o e-mail) con l'articolo nel messaggio, altrimenti la pagina dei contatti.
        Dim priceLabel As String = String.Empty
        If _priceDisplayContext IsNot Nothing Then priceLabel = If(_priceDisplayContext.IsVatIncluded, "IVA inclusa", If(_priceDisplayContext.IsVatExcluded, "IVA esclusa", String.Empty))
        Dim infoMessage As String = KeepStoreShareLinks.ProductInfoMessage(productName, productCode, priceText, priceLabel, shareUrl)
        Dim infoHref As String = If(infoMessage <> "", ProductChannelHref(channel, "Richiesta informazioni: " & productName, infoMessage), String.Empty)
        If infoHref <> "" Then
            SetExternalToolLink(lnkToolInfo, infoHref)
            litToolInfoHint.Text = ProductChannelHint(channel)
        Else
            lnkToolInfo.NavigateUrl = ResolveUrl("~/Contattaci.aspx")
            litToolInfoHint.Text = "scrivi all'assistenza"
        End If

        ' Richiesta di avviso: solo se l'articolo non e disponibile; canale della scheda, altrimenti e-mail dell'azienda; senza recapiti non si mostra.
        Dim unavailable As Boolean = (_pdpStructuredAvailability IsNot Nothing AndAlso Not _pdpStructuredAvailability.IsAvailable)
        Dim incoming As Boolean = (unavailable AndAlso _pdpStructuredAvailability.IncomingQty > 0D)
        Dim notifyHref As String = String.Empty
        Dim notifyChannel As String = String.Empty
        Dim notifyMessage As String = KeepStoreShareLinks.ProductAvailabilityMessage(productName, productCode, shareUrl, incoming)
        If unavailable AndAlso notifyMessage <> "" Then
            notifyHref = ProductChannelHref(channel, "Richiesta di avviso: " & productName, notifyMessage)
            notifyChannel = ProductChannelHint(channel)
            If notifyHref = "" AndAlso supportEmail.Trim() <> "" Then
                notifyHref = KeepStoreShareLinks.MailShareHref(supportEmail, "Richiesta di avviso: " & productName, notifyMessage)
                notifyChannel = "per e-mail"
            End If
        End If
        phToolNotify.Visible = unavailable AndAlso notifyHref <> ""
        If phToolNotify.Visible Then
            SetExternalToolLink(lnkToolNotify, notifyHref)
            litToolNotifyHint.Text = If(incoming, "quando arriva", "quando torna disponibile") & ", " & notifyChannel
            lnkToolNotify.ToolTip = "La richiesta arriva al negozio: non è un avviso automatico."
        End If
    End Sub

    ' SOCIAL-CHANNELS-2B: indirizzo del canale della scheda con il testo dell'articolo (WhatsApp: messaggio; e-mail: oggetto e testo). Nessun canale = "".
    Private Shared Function ProductChannelHref(ByVal channel As KeepStoreContactItem, ByVal subject As String, ByVal message As String) As String
        If channel Is Nothing Then Return String.Empty
        If channel.Key = "whatsapp" Then Return KeepStoreShareLinks.WhatsAppChatUrl(channel.Target, message)
        If channel.Key = "email" Then Return KeepStoreShareLinks.MailShareHref(channel.Target, subject, message)
        Return String.Empty
    End Function

    Private Shared Function ProductChannelHint(ByVal channel As KeepStoreContactItem) As String
        If channel IsNot Nothing AndAlso channel.Key = "email" Then Return "per e-mail"
        Return "su WhatsApp"
    End Function

    ' Collegamento verso un altro sito: nuova scheda senza accesso alla pagina di partenza. Un mailto: resta nella scheda corrente.
    Private Shared Sub SetExternalToolLink(ByVal link As HyperLink, ByVal href As String)
        link.NavigateUrl = href
        If href.StartsWith("https://", StringComparison.Ordinal) Then
            link.Target = "_blank"
            link.Attributes("rel") = "noopener noreferrer"
        End If
    End Sub

    Private Sub BindProductShippingInfo(articleId As Integer, listino As Integer)
        Dim shippingInfo As ProductShippingInfo = LoadProductShippingInfo(articleId, listino)

        phFreeShipping.Visible = shippingInfo.IsFreeShipping
        phStandardShipping.Visible = Not shippingInfo.IsFreeShipping
        phShippingRates.Visible = False
        phMoreShippingRates.Visible = False
        phShippingRatesFallback.Visible = False
        phFreeShippingEndDate.Visible = shippingInfo.IsFreeShipping AndAlso shippingInfo.FreeShippingEndDate.HasValue
        litFreeShippingEndDate.Text = String.Empty
        If phFreeShippingEndDate.Visible Then
            litFreeShippingEndDate.Text = Server.HtmlEncode("Valida fino al " & shippingInfo.FreeShippingEndDate.Value.ToString("dd/MM/yyyy", ItCulture))
        End If

        Dim showWeight As Boolean = shippingInfo.WeightUnitVerified AndAlso
                                    shippingInfo.WeightValue.HasValue AndAlso
                                    shippingInfo.WeightValue.Value > 0D AndAlso
                                    Not String.IsNullOrWhiteSpace(shippingInfo.WeightUnit)
        phShippingWeight.Visible = showWeight
        litShippingWeight.Text = String.Empty
        If showWeight Then
            Dim weightText As String = shippingInfo.WeightValue.Value.ToString("0.###", ItCulture)
            litShippingWeight.Text = Server.HtmlEncode(weightText & " " & shippingInfo.WeightUnit)
        End If

        If shippingInfo.IsFreeShipping Then Return
        If PdpPricesReserved Then
            phShippingRatesFallback.Visible = True
            Return
        End If

        Dim rates As New List(Of ProductShippingRate)()
        If showWeight Then
            Try
                rates = ProductShippingRateResolver.LoadApplicableRates(GetConnectionString(),
                                                                         GetCurrentAziendaId(),
                                                                         shippingInfo.WeightValue.Value,
                                                                         CInt(_priceDisplayContext.DisplayMode),
                                                                         GetSessionDecimal("Iva_Vettori", -1D),
                                                                         Server.MapPath("~/Public/assets/images/vettori/"))
            Catch ex As Exception
                KeepStoreLog.Error("articolo.aspx", "Errore caricamento tariffe spedizione PDP (id=" & articleId.ToString() & ")", ex, HttpContext.Current)
            End Try
        End If

        If rates.Count = 0 Then
            phShippingRatesFallback.Visible = True
            Return
        End If

        Dim visibleCount As Integer = Math.Min(2, rates.Count)
        rptShippingRates.DataSource = rates.GetRange(0, visibleCount)
        rptShippingRates.DataBind()
        phShippingRates.Visible = True

        If rates.Count > visibleCount Then
            rptMoreShippingRates.DataSource = rates.GetRange(visibleCount, rates.Count - visibleCount)
            rptMoreShippingRates.DataBind()
            phMoreShippingRates.Visible = True
        End If
    End Sub

    Private Function LoadProductShippingInfo(articleId As Integer, listino As Integer) As ProductShippingInfo
        Dim info As New ProductShippingInfo() With {
            .IsFreeShipping = False,
            .WeightUnit = String.Empty,
            .WeightUnitVerified = False
        }

        Try
            Const sql As String =
                "SELECT Peso, SpedizioneGratis_Listini, SpedizioneGratis_Data_Inizio, SpedizioneGratis_Data_Fine, " &
                "CASE WHEN (COALESCE(SpedizioneGratis_Listini, '') <> '' " &
                "AND SpedizioneGratis_Listini LIKE CONCAT('%', @listino, ';%') " &
                "AND SpedizioneGratis_Data_Inizio <= CURDATE() " &
                "AND (SpedizioneGratis_Data_Fine >= CURDATE() OR SpedizioneGratis_Data_Fine IS NULL)) " &
                "THEN 1 ELSE 0 END AS SpedizioneGratisAttiva " &
                "FROM articoli WHERE id = @id LIMIT 1"

            Using cn As New MySqlConnection(GetConnectionString())
                cn.Open()
                Using cmd As New MySqlCommand(sql, cn)
                    cmd.Parameters.Add("@id", MySqlDbType.Int32).Value = articleId
                    cmd.Parameters.Add("@listino", MySqlDbType.Int32).Value = listino

                    Using rdr As MySqlDataReader = cmd.ExecuteReader()
                        If Not rdr.Read() Then Return info

                        info.IsFreeShipping = (SafeReaderInt(rdr, "SpedizioneGratisAttiva", 0) = 1)

                        Dim endDateOrdinal As Integer = rdr.GetOrdinal("SpedizioneGratis_Data_Fine")
                        If Not rdr.IsDBNull(endDateOrdinal) Then
                            info.FreeShippingEndDate = Convert.ToDateTime(rdr.GetValue(endDateOrdinal), CultureInfo.InvariantCulture).Date
                        End If

                        Dim weightOrdinal As Integer = rdr.GetOrdinal("Peso")
                        If Not rdr.IsDBNull(weightOrdinal) Then
                            Dim weightValue As Decimal = Convert.ToDecimal(rdr.GetValue(weightOrdinal), CultureInfo.InvariantCulture)
                            If weightValue > 0D Then
                                info.WeightValue = weightValue
                                info.WeightUnit = "Kg"
                                info.WeightUnitVerified = True
                            End If
                        End If
                    End Using
                End Using
            End Using
        Catch ex As Exception
            KeepStoreLog.Error("articolo.aspx", "Errore LoadProductShippingInfo (id=" & articleId.ToString() & ")", ex, HttpContext.Current)
            Return New ProductShippingInfo() With {
                .IsFreeShipping = False,
                .WeightUnit = String.Empty,
                .WeightUnitVerified = False
            }
        End Try

        Return info
    End Function

    ' SITE-PDP-VISITS-ASYNC-1A: l'UPDATE del contatore (identico a prima) parte fuori dalla richiesta, cosi il cliente non aspetta il
    ' commit (62-79 ms sul LAB) ne un eventuale lock sulla riga. La pagina mostra le visite lette con la riga + 1. Marcatore di sessione e
    ' valore mostrato solo dopo un accodamento riuscito; oltre MaximumPendingVisitUpdates lavori in coda l'incremento si scarta (dato
    ' informativo, nessun esaurimento del pool di connessioni con i crawler). Un riciclo dell'applicazione puo perdere un incremento.
    Private Const MaximumPendingVisitUpdates As Integer = 16
    Private Shared _pendingVisitUpdates As Integer
    Private Shared _lastVisitDropLogTicks As Long

    Private Sub IncrementVisitsForSession(row As DataRow)
        If row Is Nothing OrElse IsPostBack OrElse Request Is Nothing OrElse
           Not String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) Then Return
        If String.Equals(Request.Headers("Purpose"), "prefetch", StringComparison.OrdinalIgnoreCase) OrElse
           String.Equals(Request.Headers("Sec-Purpose"), "prefetch", StringComparison.OrdinalIgnoreCase) Then Return

        Const sessionKey As String = "KeepStore:PdpVisitedArticleIds"
        Dim visited As HashSet(Of Integer) = TryCast(Session(sessionKey), HashSet(Of Integer))
        If visited Is Nothing Then visited = New HashSet(Of Integer)()
        If visited.Contains(_id) Then Return

        Dim reserved As Boolean = False
        Dim queued As Boolean = False
        Try
            If System.Threading.Interlocked.Increment(_pendingVisitUpdates) > MaximumPendingVisitUpdates Then
                System.Threading.Interlocked.Decrement(_pendingVisitUpdates)
                LogVisitUpdateDropped()
                Return
            End If
            reserved = True

            Dim articleId As Integer = _id
            Dim connectionString As String = GetConnectionString()
            Dim queue As New HostingBackgroundQueue()
            queue.Enqueue(Sub() RunVisitUpdate(articleId, connectionString))
            queued = True

            visited.Add(_id)
            Session(sessionKey) = visited
            If row.Table IsNot Nothing AndAlso row.Table.Columns.Contains("Visite") Then
                Dim readVisits As Integer = GetRowInt(row, "Visite", 0)
                Dim shownVisits As Integer = If(readVisits < Integer.MaxValue, readVisits + 1, readVisits)
                row("Visite") = shownVisits
            End If
        Catch ex As Exception
            If reserved AndAlso Not queued Then System.Threading.Interlocked.Decrement(_pendingVisitUpdates)
            KeepStoreLog.Error("articolo.aspx", "Accodamento visite PDP non riuscito (id=" & _id.ToString(CultureInfo.InvariantCulture) & "). Error type: " & ex.GetType().Name & ".", Nothing, HttpContext.Current)
        End Try
    End Sub

    ' Gira nella coda di ASP.NET: solo i valori ricevuti, nessun oggetto della richiesta o della pagina.
    Private Shared Sub RunVisitUpdate(articleId As Integer, connectionString As String)
        Try
            Using cn As New MySqlConnection(connectionString)
                cn.Open()
                Using updateCommand As New MySqlCommand("UPDATE articoli SET Visite = COALESCE(Visite, 0) + 1 WHERE id = @id", cn)
                    updateCommand.CommandTimeout = 5
                    updateCommand.Parameters.Add("@id", MySqlDbType.Int32).Value = articleId
                    updateCommand.ExecuteNonQuery()
                End Using
            End Using
        Catch ex As Exception
            Try
                KeepStoreLog.Error("articolo.aspx", "Errore incremento visite PDP (id=" & articleId.ToString(CultureInfo.InvariantCulture) & "). Error type: " & ex.GetType().Name & ".", Nothing, Nothing)
            Catch
            End Try
        Finally
            System.Threading.Interlocked.Decrement(_pendingVisitUpdates)
        End Try
    End Sub

    Private Shared Sub LogVisitUpdateDropped()
        Dim nowTicks As Long = DateTime.UtcNow.Ticks
        Dim lastTicks As Long = System.Threading.Interlocked.Read(_lastVisitDropLogTicks)
        If nowTicks - lastTicks < TimeSpan.TicksPerMinute Then Return
        If System.Threading.Interlocked.CompareExchange(_lastVisitDropLogTicks, nowTicks, lastTicks) <> lastTicks Then Return
        Try
            KeepStoreLog.Info("articolo.aspx", "Incremento visite PDP scartato: oltre " & MaximumPendingVisitUpdates.ToString(CultureInfo.InvariantCulture) & " aggiornamenti in coda.", Nothing)
        Catch
        End Try
    End Sub

    Private Sub BindCommercialProductInfo(row As DataRow)
        Dim visits As Integer = Math.Max(0, GetRowInt(row, "Visite", 0))
        litVisitsInfo.Text = visits.ToString("N0", ItCulture)

        Dim months As Integer = Math.Max(0, GetRowInt(row, "Mesi", 0))
        Dim warrantyType As String = GetRowString(row, "Garanzia").Trim()
        Dim warrantySummary As String = String.Empty
        If months > 0 Then warrantySummary = months.ToString(CultureInfo.InvariantCulture) & " mesi"
        If Not String.IsNullOrWhiteSpace(warrantyType) Then
            If String.IsNullOrWhiteSpace(warrantySummary) OrElse warrantyType.IndexOf("mesi", StringComparison.OrdinalIgnoreCase) >= 0 Then
                warrantySummary = warrantyType
            Else
                warrantySummary &= " - " & warrantyType
            End If
        End If
        If String.IsNullOrWhiteSpace(warrantySummary) Then warrantySummary = ChrW(&H2014)
        litWarrantySummary.Text = warrantySummary

        Dim warrantyDetails As String = LoadWarrantyDetails(_id)
        phWarrantyDetails.Visible = Not String.IsNullOrWhiteSpace(warrantyDetails)
        litWarrantyDetails.Text = If(phWarrantyDetails.Visible, warrantyDetails, String.Empty)

        If PdpPricesReserved Then
            litOfficialListPrice.Text = String.Empty
            Return
        End If
        Dim officialPrice As Nullable(Of Decimal) = ResolveOfficialListPrice(row)
        litOfficialListPrice.Text = If(officialPrice.HasValue AndAlso officialPrice.Value > 0D,
                                       FormatMoney(officialPrice.Value),
                                       ChrW(&H2014))
    End Sub

    Private Function LoadWarrantyDetails(articleId As Integer) As String
        If articleId <= 0 Then Return String.Empty

        Try
            Using cn As New MySqlConnection(GetConnectionString())
                cn.Open()
                Using cmd As New MySqlCommand("SELECT NormeGaranzia FROM articoli WHERE id = @id LIMIT 1", cn)
                    cmd.Parameters.Add("@id", MySqlDbType.Int32).Value = articleId
                    Dim value As Object = cmd.ExecuteScalar()
                    If value Is Nothing OrElse value Is DBNull.Value Then Return String.Empty
                    Return Convert.ToString(value, CultureInfo.InvariantCulture).Trim()
                End Using
            End Using
        Catch ex As Exception
            KeepStoreLog.Error("articolo.aspx", "Errore lettura norme garanzia PDP (id=" & articleId.ToString() & ")", ex, HttpContext.Current)
            Return String.Empty
        End Try
    End Function

    Private Function ResolveOfficialListPrice(row As DataRow) As Nullable(Of Decimal)
        Dim netValue As Nullable(Of Decimal) = GetRowDecimal(row, "ListinoUfficiale")
        If Not netValue.HasValue OrElse netValue.Value <= 0D Then Return Nothing
        Dim productVat As Nullable(Of Decimal) = GetRowDecimal(row, "Valoreiva")
        Dim standardGross As Nullable(Of Decimal) = Nothing
        If productVat.HasValue AndAlso productVat.Value >= 0D Then
            standardGross = netValue.Value * (1D + productVat.Value / 100D)
        End If
        Return _priceDisplayContext.SelectPrice(netValue, ResolveEffectiveGross(netValue,
            standardGross, GetRowInt(row, "IdIvaRC", -1), GetRowDecimal(row, "ValoreIvaRC")))
    End Function

    Private Sub BindVariantsIfNeeded(id As Integer, currentTcid As Integer)
        pnlVariants.Visible = (_variantOptions.Count > 0)
        If _variantOptions.Count = 0 Then Return

        ' Variante unica: gia scelta, si scrive e basta.
        phVariantMenu.Visible = (_variantOptions.Count > 1)
        phVariantSingle.Visible = (_variantOptions.Count = 1)
        If _variantOptions.Count = 1 Then
            litVariantSingle.Text = _variantOptions(0).Label
            Return
        End If

        ddlTc.Items.Clear()
        If _variantChoicePending Then ddlTc.Items.Add(New ListItem(KeepStoreVariantChoice.ChooseText, String.Empty))
        For Each variantOption As PdpVariantOption In _variantOptions
            ddlTc.Items.Add(New ListItem(variantOption.Label & If(variantOption.NetQty < 1D, " - esaurita", String.Empty),
                                         variantOption.TCId.ToString(CultureInfo.InvariantCulture)))
        Next

        Dim sel As ListItem = ddlTc.Items.FindByValue(If(_variantChoicePending, String.Empty, currentTcid.ToString(CultureInfo.InvariantCulture)))
        If sel IsNot Nothing Then
            ddlTc.ClearSelection()
            sel.Selected = True
        End If
    End Sub

    Private Function LoadVariantOptions(id As Integer, listino As Integer) As List(Of PdpVariantOption)
        Dim results As New List(Of PdpVariantOption)()
        If id <= 0 OrElse listino <= 0 Then Return results

        Try
            Using cn As New MySqlConnection(GetConnectionString())
                cn.Open()

                ' Quantita netta come nel carrello; una variante che non sta nel listino corrente non compare.
                Dim sql As String = "SELECT atc.id AS tcid, IFNULL(t.Descrizione,'') AS taglia, IFNULL(c.Descrizione,'') AS colore, " &
                                    "MAX(ROUND(COALESCE(v.Giacenza,0)-COALESCE(v.Impegnata,0),5)) AS netto " &
                                    "FROM articoli_tagliecolori atc " &
                                    "INNER JOIN vsuperarticoli v ON v.ID=atc.ArticoliId AND v.TCid=atc.id " &
                                    "LEFT JOIN colori c ON c.id=atc.ColoreId " &
                                    "LEFT JOIN taglie t ON t.id=atc.TagliaId " &
                                    "WHERE atc.ArticoliId=@idarticolo AND v.ID=@idarticolo AND v.NListino=@nlistino " &
                                    "GROUP BY atc.id, t.Descrizione, c.Descrizione " &
                                    "ORDER BY c.Descrizione, t.Descrizione, atc.id"

                Using cmd As New MySqlCommand(sql, cn)
                    cmd.Parameters.AddWithValue("@idarticolo", id)
                    cmd.Parameters.AddWithValue("@nlistino", listino)

                    Using r As MySqlDataReader = cmd.ExecuteReader()
                        While r.Read()
                            Dim tcid As Integer
                            If Not Integer.TryParse(Convert.ToString(r.GetValue(0)), tcid) Then
                                Continue While
                            End If

                            Dim descr As String = KeepStoreVariantChoice.Label(Convert.ToString(r.GetValue(1)), Convert.ToString(r.GetValue(2)))
                            If descr = String.Empty Then descr = "Variante " & tcid.ToString(CultureInfo.InvariantCulture)
                            results.Add(New PdpVariantOption() With {.TCId = tcid, .Label = descr, .NetQty = SafeDec(r.GetValue(3), 0D)})
                        End While
                    End Using
                End Using
            End Using
        Catch
            ' best-effort
        End Try

        Return results
    End Function

    Private Function LoadVariantInfo(id As Integer, tcid As Integer) As VariantInfo
        If id <= 0 OrElse (_variantChoicePending AndAlso id = _id) Then Return Nothing

        Try
            Using cn As New MySqlConnection(GetConnectionString())
                cn.Open()

                Dim sql As String = "SELECT c.Descrizione AS colore, t.Descrizione AS taglia, atc.Barcode AS descrizione " &
                                    "FROM articoli_tagliecolori atc " &
                                    "LEFT JOIN colori c ON c.id=atc.ColoreId " &
                                    "LEFT JOIN taglie t ON t.id=atc.TagliaId " &
                                    "WHERE atc.ArticoliId=@idarticolo " &
                                    "  AND (@tcid=-1 OR atc.id=@tcid) " &
                                    "ORDER BY CASE WHEN atc.id=@tcid THEN 0 ELSE 1 END, c.Descrizione, t.Descrizione " &
                                    "LIMIT 1"

                Using cmd As New MySqlCommand(sql, cn)
                    cmd.Parameters.AddWithValue("@idarticolo", id)
                    cmd.Parameters.AddWithValue("@tcid", tcid)

                    Using r As MySqlDataReader = cmd.ExecuteReader()
                        If r.Read() Then
                            Return New VariantInfo() With {
                                .Colore = Convert.ToString(r("colore")),
                                .Taglia = Convert.ToString(r("taglia")),
                                .Descrizione = Convert.ToString(r("descrizione"))
                            }
                        End If
                    End Using
                End Using
            End Using
        Catch
            ' best-effort: l'affinita' resta basata su codice/descrizione.
        End Try

        Return Nothing
    End Function

    Private Sub BindImages(row As DataRow, productName As String)
        Dim imgs As New List(Of ImgItem)()
        For Each url As String In StorefrontProductImageSlots.FromDataItem(row)
            imgs.Add(New ImgItem() With {.Url = url, .Alt = productName})
        Next

        rptMainImages.DataSource = imgs
        rptMainImages.DataBind()

        rptThumbs.DataSource = imgs
        rptThumbs.DataBind()
    End Sub

    Private Sub ApplySeo(row As DataRow)
        Dim nome As String = FirstNonEmpty(GetRowString(row, "Descrizione1"), GetRowString(row, "Nome"), "Articolo")
        Dim brand As String = FirstNonEmpty(GetRowString(row, "MarcheDescrizione"), GetRowString(row, "Marca"))

        Dim title As String
        If Not String.IsNullOrEmpty(brand) Then
            title = nome & " | " & brand
        Else
            title = nome
        End If

        Page.Title = title

        Dim metaDesc As String = BuildMetaDescription(row, nome)
        SeoBuilder.AddOrReplaceNameMeta(Page, "description", metaDesc)
        SeoBuilder.AddOrReplaceNameMeta(Page, "robots", "index,follow")

        Dim canonical As String = BuildCanonicalUrl()
        SeoBuilder.SetCanonical(Page, canonical)

        ' Open Graph
        SeoBuilder.AddOrReplacePropertyMeta(Page, "og:type", "product")
        SeoBuilder.AddOrReplacePropertyMeta(Page, "og:title", title)
        SeoBuilder.AddOrReplacePropertyMeta(Page, "og:description", metaDesc)
        SeoBuilder.AddOrReplacePropertyMeta(Page, "og:url", canonical)

        Dim img As String = NormalizeImageUrl(GetRowString(row, "Img1"))
        If Not String.IsNullOrEmpty(img) Then
            SeoBuilder.AddOrReplacePropertyMeta(Page, "og:image", MakeAbsoluteUrl(img))
        End If

        ' JSON-LD in <head>
        litJsonLdHead.Text = BuildProductJsonLd(row, canonical, metaDesc)
    End Sub

    Private Function BuildCanonicalUrl() As String
        Dim includeTcid As Boolean = (Request.QueryString("TCid") IsNot Nothing) ' come da richiesta: tieni TCid quando presente
        Dim rel As String = "~/articolo.aspx?id=" & _id.ToString()

        If includeTcid Then
            rel &= "&TCid=" & _tcid.ToString()
        End If

        Return MakeAbsoluteUrl(ResolveUrl(rel))
    End Function

    Private Function MakeAbsoluteUrl(relativeOrAbsolute As String) As String
        If String.IsNullOrEmpty(relativeOrAbsolute) Then
            Return GetSiteBaseUrl()
        End If

        If relativeOrAbsolute.StartsWith("http://", StringComparison.OrdinalIgnoreCase) OrElse relativeOrAbsolute.StartsWith("https://", StringComparison.OrdinalIgnoreCase) Then
            Return relativeOrAbsolute
        End If

        Dim path As String = relativeOrAbsolute
        If Not path.StartsWith("/", StringComparison.Ordinal) Then
            path = "/" & path
        End If

        Return GetSiteBaseUrl() & path
    End Function

    Private Function GetSiteBaseUrl() As String
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
        If tenant Is Nothing Then Return String.Empty
        Return tenant.CanonicalBaseUrl.TrimEnd("/"c)
    End Function

    Private Function BuildProductJsonLd(row As DataRow, canonical As String, metaDesc As String) As String
        Try
            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
            If tenant Is Nothing OrElse _pdpStructuredAvailability Is Nothing Then Return String.Empty

            ' Machine-readable offers are anonymous, on the public tenant listino.
            ' Never publish the visitor's account price, exemption or private offer.
            ' SITE-HIDDEN-PRICES-1A: la scelta e dell'azienda, non del visitatore: con i prezzi riservati l'articolo si descrive senza offerta, anche a chi e entrato.
            Dim priceReserved As Boolean = KeepStorePriceVisibility.HiddenForCompany(tenant.CompanyId)
            Dim publicPromotion As ProductPromotionEligibilityResult = If(priceReserved, Nothing, GetPublicPromotionOnce(row, tenant))
            Dim publicResolved As Boolean = (publicPromotion IsNot Nothing AndAlso
                publicPromotion.Status = ProductPromotionEligibilityLoadStatus.Success)
            Dim publicGross As Nullable(Of Decimal) = Nothing
            If publicResolved AndAlso publicPromotion.EffectivePriceGross > 0D Then
                publicGross = publicPromotion.EffectivePriceGross
            End If

            Dim validUntil As Nullable(Of DateTime) = Nothing
            If publicResolved AndAlso publicPromotion.HasAppliedOffer AndAlso
               publicPromotion.AppliedOffer.EndsOn.HasValue Then
                validUntil = publicPromotion.AppliedOffer.EndsOn.Value
            End If

            Dim input As New ProductStructuredDataInput() With {
                .CanonicalUrl = canonical,
                .RequestHost = Request.Url.DnsSafeHost,
                .IsLocalRequest = Request.IsLocal,
                .AllowedRequestHosts = tenant.AllowedHosts(),
                .TenantName = tenant.CompanyName,
                .TenantDescription = tenant.CompanyDescription,
                .TenantHomeUrl = tenant.CanonicalBaseUrl.TrimEnd("/"c) & "/",
                .TenantLogoUrl = BuildStructuredDataTenantLogoUrl(tenant),
                .ProductName = FirstNonEmpty(GetRowString(row, "Descrizione1"), GetRowString(row, "Nome")),
                .ProductDescription = metaDesc,
                .CommercialSku = FirstNonEmpty(GetRowString(row, "Codice"), GetRowString(row, "SKU")),
                .BrandName = FirstNonEmpty(GetRowString(row, "MarcheDescrizione"), GetRowString(row, "Marca")),
                .CategoryName = If(GetProductTaxonomyContext(row).HasSector,
                                   GetProductTaxonomyContext(row).MostSpecificName,
                                   FirstNonEmpty(GetRowString(row, "TipologieDescrizione"), GetRowString(row, "CategorieDescrizione"), GetRowString(row, "SettoriDescrizione"))),
                .BreadcrumbItems = StorefrontBreadcrumbItem.ToAbsolute(_productBreadcrumbItems, tenant.CanonicalBaseUrl.TrimEnd("/"c) & "/"),
                .Gtin = FirstNonEmpty(GetRowString(row, "Ean"), GetRowString(row, "EAN")),
                .ProductImages = BuildStructuredDataProductImages(row, tenant),
                .OfferPrice = publicGross,
                .CurrencyCode = "EUR",
                .IsAvailable = _pdpStructuredAvailability.IsAvailable,
                .PriceValidUntil = validUntil,
                .PriceReserved = priceReserved,
                .CommercialResolutionSucceeded = publicResolved
            }

            Dim json As String = ProductStructuredDataBuilder.BuildJson(input)
            If String.IsNullOrWhiteSpace(json) Then Return String.Empty
            Return "<script type=""application/ld+json"">" & json & "</script>"
        Catch ex As Exception
            KeepStoreLog.Error("product-structured-data",
                               "Product structured data omitted. errorType=" & ex.GetType().Name & ".",
                               Nothing,
                               HttpContext.Current)
            Return String.Empty
        End Try
    End Function

    Private Function BuildStructuredDataProductImages(ByVal row As DataRow,
                                                      ByVal tenant As StorefrontSeoTenantIdentity) As IList(Of String)
        Dim images As New List(Of String)()
        If row Is Nothing OrElse tenant Is Nothing Then Return images

        Dim seen As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        Dim placeholder As String = ThemeManager.PlaceholderProductImageUrl()
        For index As Integer = 1 To 6
            Dim raw As String = GetRowString(row, "Img" & index.ToString(CultureInfo.InvariantCulture)).Trim()
            If String.IsNullOrWhiteSpace(raw) OrElse raw.StartsWith("http://", StringComparison.OrdinalIgnoreCase) OrElse
               raw.StartsWith("https://", StringComparison.OrdinalIgnoreCase) OrElse raw.StartsWith("data:", StringComparison.OrdinalIgnoreCase) Then Continue For

            Dim relativeUrl As String = NormalizeImageUrl(raw)
            If String.IsNullOrWhiteSpace(relativeUrl) OrElse relativeUrl.StartsWith("data:", StringComparison.OrdinalIgnoreCase) OrElse
               String.Equals(relativeUrl, placeholder, StringComparison.OrdinalIgnoreCase) Then Continue For

            Dim absoluteUrl As String = MakeAbsoluteUrl(relativeUrl)
            Dim imageUri As Uri = Nothing
            If Not Uri.TryCreate(absoluteUrl, UriKind.Absolute, imageUri) OrElse imageUri Is Nothing OrElse
               Not String.Equals(imageUri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase) OrElse
               Not String.Equals(imageUri.DnsSafeHost, tenant.CanonicalHost, StringComparison.OrdinalIgnoreCase) OrElse
               Not seen.Add(imageUri.AbsoluteUri) Then Continue For
            images.Add(imageUri.AbsoluteUri)
        Next
        Return images
    End Function

    Private Function BuildStructuredDataTenantLogoUrl(ByVal tenant As StorefrontSeoTenantIdentity) As String
        If tenant Is Nothing OrElse String.IsNullOrWhiteSpace(tenant.LogoFileName) Then Return String.Empty
        Try
            Dim raw As String = tenant.LogoFileName.Trim().Replace("/"c, "\"c)
            Dim fileName As String = System.IO.Path.GetFileName(raw)
            If String.IsNullOrWhiteSpace(fileName) OrElse
               Not Regex.IsMatch(fileName, "^[A-Za-z0-9][A-Za-z0-9._-]{0,254}$", RegexOptions.CultureInvariant) Then Return String.Empty

            Dim relativeUrl As String = "/Public/assets/images/logo/" & fileName
            Dim physicalPath As String = Server.MapPath(relativeUrl)
            If String.IsNullOrWhiteSpace(physicalPath) OrElse Not System.IO.File.Exists(physicalPath) Then Return String.Empty
            Return tenant.CanonicalBaseUrl.TrimEnd("/"c) & relativeUrl
        Catch
            Return String.Empty
        End Try
    End Function

    Private Function BuildMetaDescription(row As DataRow, fallbackName As String) As String
        Dim raw As String = FirstNonEmpty(GetRowString(row, "MetaDescription"), GetRowString(row, "Descrizione2"), GetRowString(row, "DescrizioneLunga"))
        If String.IsNullOrEmpty(raw) Then
            raw = fallbackName
        End If

        Dim plain As String = StripHtml(raw)
        plain = NormalizeWhitespace(plain)

        If plain.Length > 160 Then
            plain = plain.Substring(0, 157).Trim() & "..."
        End If

        Return plain
    End Function

    Private Function StripHtml(html As String) As String
        If String.IsNullOrEmpty(html) Then Return ""

        Dim inside As Boolean = False
        Dim sb As New StringBuilder()

        For Each ch As Char In html
            If ch = "<"c Then
                inside = True
            ElseIf ch = ">"c Then
                inside = False
            ElseIf Not inside Then
                sb.Append(ch)
            End If
        Next

        Return HttpUtility.HtmlDecode(sb.ToString())
    End Function

    Private Function NormalizeWhitespace(s As String) As String
        If String.IsNullOrEmpty(s) Then Return ""

        Dim sb As New StringBuilder()
        Dim prevSpace As Boolean = False

        For Each ch As Char In s
            Dim isSpace As Boolean = Char.IsWhiteSpace(ch)
            If isSpace Then
                If Not prevSpace Then
                    sb.Append(" "c)
                End If
            Else
                sb.Append(ch)
            End If
            prevSpace = isSpace
        Next

        Return sb.ToString().Trim()
    End Function

    Private Function BuildPriceHtml(prezzo As Nullable(Of Decimal), prezzoOld As Nullable(Of Decimal), inOfferta As Boolean) As String
        If Not prezzo.HasValue OrElse prezzo.Value <= 0D Then
            Return "<span class=""new-price price-text fw-medium mb-0 " & StorefrontPriceState.AskClass & If(PdpPricesReserved, " ks-price-reserved", String.Empty) & """>" & Server.HtmlEncode(UiPriceFormatter.MissingPriceText(_priceDisplayContext)) & "</span>"
        End If

        Dim priceText As String = FormatMoney(prezzo.Value)

        ' Rosso e prezzo barrato solo con lo sconto mostrato: inOfferta e gia deciso dalla regola unica in BuildAuthorizedPriceContext.
        If inOfferta AndAlso prezzoOld.HasValue AndAlso prezzoOld.Value > prezzo.Value Then
            Dim oldText As String = FormatMoney(prezzoOld.Value)
            Return "<span class=""new-price price-text fw-medium mb-0 " & StorefrontPriceState.SaleClass & """>" & Server.HtmlEncode(priceText) & "</span> <span class=""old-price body-md-2 text-main-2 fw-normal"">" & Server.HtmlEncode(oldText) & "</span>"
        End If

        Return "<span class=""new-price price-text fw-medium mb-0 " & StorefrontPriceState.NormalClass & """>" & Server.HtmlEncode(priceText) & "</span>"
    End Function

    Private Function BuildPriceText(prezzo As Nullable(Of Decimal)) As String
        If prezzo.HasValue AndAlso prezzo.Value > 0D Then
            Return Server.HtmlEncode(FormatMoney(prezzo.Value))
        End If
        Return Server.HtmlEncode(UiPriceFormatter.MissingPriceText(_priceDisplayContext))
    End Function

    ' Una riga per richiesta: il risultato resta in un campo della pagina e vale per la riga e il tenant della PRIMA chiamata (LoadPage lavora su una sola riga).
    ' Se si dovesse chiamare con un'altra riga nella stessa richiesta (cambio variante), la cache va chiavata su id e TCid.
    Private Function GetPublicPromotionOnce(ByVal row As DataRow, ByVal tenant As StorefrontSeoTenantIdentity) As ProductPromotionEligibilityResult
        If _publicPromotionResolved Then Return _publicPromotion
        _publicPromotion = ResolvePublicProductPromotion(row, tenant)
        _publicPromotionResolved = True
        Return _publicPromotion
    End Function

    ' META-PIXEL-1B: deposita per il master id dell'articolo e prezzo lordo PUBBLICO per l'evento ViewContent. Solo con l'interruttore acceso (nessuna query in piu da spento)
    ' e solo con il prezzo pubblico risolto e positivo; mai il prezzo dell'account. Il master decide se emettere (consenso, pagina, risposta GET 200).
    ' TIKTOK-PIXEL-1A: lo stesso deposito serve anche al ViewContent di TikTok (stessi dati), quindi si deposita se e acceso Meta OPPURE TikTok.
    Private Sub DepositMetaPixelViewContent(ByVal row As DataRow)
        Try
            If Not KeepStoreMetaPixel.IsEnabled() AndAlso Not KeepStoreTikTokPixel.IsEnabled() Then Return
            If row Is Nothing OrElse _id <= 0 Then Return
            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
            If tenant Is Nothing Then Return
            If KeepStorePriceVisibility.HiddenForCompany(tenant.CompanyId) Then
                KeepStoreMetaPixel.DepositViewContentWithoutPrice(HttpContext.Current.Items, _id)
                Return
            End If
            Dim publicPromotion As ProductPromotionEligibilityResult = GetPublicPromotionOnce(row, tenant)
            If publicPromotion Is Nothing OrElse publicPromotion.Status <> ProductPromotionEligibilityLoadStatus.Success Then Return
            KeepStoreMetaPixel.DepositViewContent(HttpContext.Current.Items, _id, publicPromotion.EffectivePriceGross)
        Catch
        End Try
    End Sub

    Private Function ResolvePublicProductPromotion(ByVal displayRow As DataRow,
                                                   ByVal tenant As StorefrontSeoTenantIdentity) As ProductPromotionEligibilityResult
        If displayRow Is Nothing OrElse tenant Is Nothing OrElse tenant.DefaultPriceListId <= 0 Then Return Nothing
        Try
            Dim selectedTcid As Integer = GetRowInt(displayRow, "TCid", _tcid)
            Dim publicRow As DataRow = displayRow
            If _listino <> tenant.DefaultPriceListId Then
                publicRow = TryGetProductRowInternal(_id, selectedTcid, True, tenant.DefaultPriceListId)
                ' -1/0 are the same non-variant convention. Never cross to a positive variant.
                If publicRow Is Nothing AndAlso selectedTcid <= 0 Then
                    publicRow = TryGetProductRowInternal(_id, If(selectedTcid = -1, 0, -1), True, tenant.DefaultPriceListId)
                End If
            End If
            If publicRow Is Nothing Then Return Nothing
            Dim publicContext As ProductPromotionEligibilityContext =
                ProductPromotionEligibilityResolver.CreateAnonymousContext(
                    StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), tenant.CompanyId,
                    tenant.DefaultPriceListId, Date.Today)
            Return ProductPromotionEligibilityResolver.Resolve(GetConnectionString(), publicContext,
                _id, GetRowInt(publicRow, "TCid", selectedTcid), 1D,
                GetRowDecimal(publicRow, "Prezzo").GetValueOrDefault(0D),
                GetRowDecimal(publicRow, "PrezzoIvato").GetValueOrDefault(0D))
        Catch ex As Exception
            KeepStoreLog.Error("product-structured-data", "Errore risoluzione prezzo pubblico PDP", ex, HttpContext.Current)
            Return Nothing
        End Try
    End Function

    Private Function ResolveEffectiveProductGross(ByVal row As DataRow) As Nullable(Of Decimal)
        Return ResolveEffectiveGross(GetRowDecimal(row, "Prezzo"), GetRowDecimal(row, "PrezzoIvato"),
                                     GetRowInt(row, "IdIvaRC", -1), GetRowDecimal(row, "ValoreIvaRC"))
    End Function

    Private Function ResolveEffectiveGross(ByVal baseNet As Nullable(Of Decimal),
                                           ByVal baseGross As Nullable(Of Decimal),
                                           ByVal reverseChargeId As Integer,
                                           ByVal reverseChargeRate As Nullable(Of Decimal)) As Nullable(Of Decimal)
        Return StorefrontEffectivePriceResolver.ResolveEffectiveGross(baseNet, baseGross,
            _priceDisplayContext.ReverseChargeEnabled, _priceDisplayContext.VatOverride,
            reverseChargeId, reverseChargeRate)
    End Function

    Private Function GetAuthorizedPromotionModel(ByVal articleId As Integer,
                                                  ByVal tcId As Integer,
                                                  ByVal baseNet As Nullable(Of Decimal),
                                                  ByVal baseGross As Nullable(Of Decimal)) As ProductPromotionDisplayModel
        Dim context As ProductPromotionEligibilityContext =
            ProductPromotionEligibilityResolver.CreateContext(HttpContext.Current, GetCurrentAziendaId(), _listino)
        Dim netValue As Decimal = baseNet.GetValueOrDefault(0D)
        Dim grossValue As Decimal = baseGross.GetValueOrDefault(0D)
        If PdpPricesReserved Then Return ProductPromotionDisplayHelper.BuildWithoutOffers(netValue, grossValue, _priceDisplayContext.IsVatExcluded)
        Dim cacheKey As String = articleId.ToString(CultureInfo.InvariantCulture) & ":" &
                                 tcId.ToString(CultureInfo.InvariantCulture) & ":" &
                                 context.CacheKey & ":" &
                                 netValue.ToString(CultureInfo.InvariantCulture) & ":" &
                                 grossValue.ToString(CultureInfo.InvariantCulture) & ":" &
                                 _priceDisplayContext.IsVatExcluded.ToString(CultureInfo.InvariantCulture)
        Dim cached As ProductPromotionDisplayModel = Nothing
        If _promotionModelCache.TryGetValue(cacheKey, cached) Then Return cached

        Dim model As ProductPromotionDisplayModel = ProductPromotionDisplayHelper.BuildForProduct(GetConnectionString(),
                                                                                                    articleId,
                                                                                                    tcId,
                                                                                                    context,
                                                                                                    netValue,
                                                                                                    grossValue,
                                                                                                    _priceDisplayContext.IsVatExcluded)
        If model IsNot Nothing AndAlso
           model.ResolutionState <> ProductPromotionDisplayResolutionState.TechnicalError Then
            _promotionModelCache(cacheKey) = model
        End If
        Return model
    End Function

    Private Function BuildAuthorizedPriceContext(ByVal articleId As Integer,
                                                  ByVal tcId As Integer,
                                                  ByVal baseNet As Nullable(Of Decimal),
                                                  ByVal baseGross As Nullable(Of Decimal),
                                                  Optional ByVal promotionModel As ProductPromotionDisplayModel = Nothing) As PriceContext
        Dim price As New PriceContext()
        price.IvaLabel = If(_priceDisplayContext.IsVatExcluded, "IVA esclusa", "IVA inclusa")
        price.CurrentPrice = _priceDisplayContext.SelectPrice(baseNet, baseGross)

        Dim model As ProductPromotionDisplayModel = promotionModel
        If model Is Nothing Then model = GetAuthorizedPromotionModel(articleId, tcId, baseNet, baseGross)
        If model IsNot Nothing AndAlso model.HasDefaultQuantityOffer Then
            Dim authorizedPrice As Nullable(Of Decimal) = _priceDisplayContext.SelectPromoPrice(
                model.BestDefaultQuantityPriceNet, model.BestDefaultQuantityPriceGross)
            Dim oldPrice As Nullable(Of Decimal) = _priceDisplayContext.SelectPrice(baseNet, baseGross)
            If authorizedPrice.HasValue AndAlso oldPrice.HasValue AndAlso authorizedPrice.Value < oldPrice.Value Then
                ' Il prezzo da pagare e sempre quello autorizzato; lo sconto si MOSTRA (barrato, bollino, rosso) solo con la regola unica.
                price.CurrentPrice = authorizedPrice
                If StorefrontPriceState.ShowsDiscount(oldPrice, authorizedPrice) Then
                    price.OldPrice = oldPrice
                    price.IsPromo = True
                End If
            End If
        End If

        Return price
    End Function

    Private Function BuildRelatedPromotionBadgeHtml(ByVal model As ProductPromotionDisplayModel) As String
        If model Is Nothing OrElse
           Not model.HasDefaultQuantityOffer OrElse
           model.BestDefaultQuantityDiscountPercent <= 0D Then
            Return String.Empty
        End If

        Dim percentText As String = model.BestDefaultQuantityDiscountPercent.ToString("0.##", ItCulture)
        Return "<div class=""box-sale-wrap pst-default"">" &
               "<p class=""small-text"">Promo</p>" &
               "<p class=""title-sidebar-2"">-" & Server.HtmlEncode(percentText) & "%</p>" &
               "</div>"
    End Function

    Private Function FormatMoney(value As Decimal) As String
        Return UiPriceFormatter.FormatStorefrontAmount(value)
    End Function

    Private Function FirstPositiveDecimal(ParamArray values() As Nullable(Of Decimal)) As Nullable(Of Decimal)
        If values Is Nothing Then Return Nothing
        For Each v As Nullable(Of Decimal) In values
            If v.HasValue AndAlso v.Value > 0D Then Return v
        Next
        Return Nothing
    End Function

    Private Function BuildAvailabilityText(row As DataRow) As String
        Return AvailabilityDisplayHelper.BuildText(row, HttpContext.Current)
    End Function

    Private Function BuildAvailabilityHtml(row As DataRow) As String
        Return AvailabilityDisplayHelper.BuildHtml(row, HttpContext.Current)
    End Function

    Private Function BuildAvailabilityCss(row As DataRow) As String
        Return AvailabilityDisplayHelper.BuildCssClass(row, HttpContext.Current)
    End Function

    Private Sub EmitRecentlyViewedClientScript(row As DataRow,
                                               categoryName As String,
                                               brandName As String,
                                               codice As String,
                                               currentTcid As Integer)
        Try
            If row Is Nothing OrElse _id <= 0 Then
                litRecentlyViewedScript.Text = String.Empty
                Return
            End If

            Dim name As String = FirstNonEmpty(GetRowString(row, "Descrizione1"), GetRowString(row, "Nome"), "Prodotto")
            Dim img As String = StorefrontProductImageSlots.CoverUrl(row)

            Dim item As New Dictionary(Of String, Object)()
            item("id") = _id.ToString()
            item("tcid") = If(currentTcid > 0, currentTcid.ToString(), "")
            item("name") = name
            item("code") = codice
            item("brand") = brandName
            item("category") = categoryName
            item("image") = img
            item("url") = BuildProductUrl(_id, currentTcid, includeTcid:=(currentTcid > 0))

            Dim js As New System.Web.Script.Serialization.JavaScriptSerializer()
            litRecentlyViewedScript.Text = "<script>(function(){try{if(window.KeepStoreRecentlyViewed&&window.KeepStoreRecentlyViewed.add){window.KeepStoreRecentlyViewed.add(" & js.Serialize(item) & ");}}catch(e){}})();</script>"
        Catch ex As Exception
            litRecentlyViewedScript.Text = String.Empty
            KeepStoreLog.Error("articolo.aspx", "Errore EmitRecentlyViewedClientScript (id=" & _id.ToString() & ")", ex, HttpContext.Current)
        End Try
    End Sub

    ' PDP-UX-2A: la striscia scorre all'infinito clonando gli elementi (main.js, clone 2; ogni marchio almeno 150 px + 30 di spazio):
    ' con pochi marchi la ripetizione si vede da ferma ("LIFE LIFE"). Da 7 marchi la fila riempie il contenitore da 1200 px.
    Private Const BrandStripMinimumBrands As Integer = 7

    Private Sub BindBrandCarousel(row As DataRow)
        Try
            Dim items As List(Of BrandItem) = LoadBrandItems(row, 12)
            If items Is Nothing OrElse items.Count < BrandStripMinimumBrands Then
                phBrands.Visible = False
                Return
            End If

            phBrands.Visible = True
            rptBrands.DataSource = items
            rptBrands.DataBind()
        Catch ex As Exception
            phBrands.Visible = False
            KeepStoreLog.Error("articolo.aspx", "Errore BindBrandCarousel (id=" & _id.ToString() & ")", ex, HttpContext.Current)
        End Try
    End Sub

    Private Sub BindRecentlyViewed(row As DataRow)
        Try
            Dim items As List(Of RelatedItem) = LoadRecentlyViewedProducts(row, 10)
            If items Is Nothing OrElse items.Count = 0 Then
                phRecentlyViewed.Visible = False
                Return
            End If

            phRecentlyViewed.Visible = True
            rptRecentlyViewed.DataSource = items
            rptRecentlyViewed.DataBind()
        Catch ex As Exception
            phRecentlyViewed.Visible = False
            KeepStoreLog.Error("articolo.aspx", "Errore BindRecentlyViewed (id=" & _id.ToString() & ")", ex, HttpContext.Current)
        End Try
    End Sub

    Private Function LoadRecentlyViewedProducts(row As DataRow, maxItems As Integer) As List(Of RelatedItem)
        Dim results As New List(Of RelatedItem)()
        Dim orderedIds As List(Of Integer) = GetMergedRecentlyViewedIds(100)
        orderedIds.RemoveAll(Function(recentId) recentId = _id)
        ' PDP-UX-2A: il prodotto aperto non compare fra i suoi "Visti di recente" (TrackRecentlyViewed lo ha gia scritto in sessione);
        ' tolto prima della query e del limite, cosi restano fino a maxItems altri prodotti. Senza altri prodotti la sezione non compare.

        Dim safeIds As New List(Of Integer)()
        For Each idVal As Integer In orderedIds
            If idVal > 0 AndAlso Not safeIds.Contains(idVal) Then safeIds.Add(idVal)
        Next

        If safeIds.Count > 0 Then
            Try
                Dim idsCsv As String = String.Join(",", safeIds.ToArray())
                Dim orderSql As New StringBuilder()
                orderSql.Append("CASE v.id ")
                For i As Integer = 0 To safeIds.Count - 1
                    orderSql.Append("WHEN ").Append(safeIds(i).ToString(CultureInfo.InvariantCulture)).Append(" THEN ").Append(i.ToString(CultureInfo.InvariantCulture)).Append(" ")
                Next
                orderSql.Append("ELSE 9999 END")

                Using conn As New MySqlConnection(GetConnectionString())
                    conn.Open()
                    Using cmd As New MySqlCommand()
                        cmd.Connection = conn
                        cmd.CommandText = RelatedSelectSql("vsuperarticoli v",
                                                           "WHERE v.NListino=?n AND v.id IN (" & idsCsv & ") " &
                                                           "ORDER BY " & orderSql.ToString() & " " &
                                                           "LIMIT " & SafeLimit(Math.Max(maxItems * 3, maxItems)))
                        cmd.Parameters.AddWithValue("?n", _listino)
                        AppendRelated(cmd, results, Math.Max(maxItems * 3, maxItems))
                    End Using
                End Using
            Catch ex As Exception
                KeepStoreLog.Error("articolo.aspx", "Errore LoadRecentlyViewedProducts query (id=" & _id.ToString() & ")", ex, HttpContext.Current)
            End Try
        End If

        Dim deduped As New List(Of RelatedItem)()
        AddUniqueRelatedItems(deduped, results, maxItems)

        Return deduped
    End Function

    Private Function GetMergedRecentlyViewedIds(maxCount As Integer) As List(Of Integer)
        Dim result As New List(Of Integer)()
        MergeRecentIdsDeep(result, Convert.ToString(Session("ks_recent_ids")), maxCount)
        MergeRecentIdsDeep(result, Convert.ToString(Session("ks_recent_session")), maxCount)

        Dim cookie As HttpCookie = Request.Cookies("ks_recent")
        If cookie IsNot Nothing Then
            MergeRecentIdsDeep(result, HttpUtility.UrlDecode(cookie.Value), maxCount)
        End If

        Dim sessionCookie As HttpCookie = Request.Cookies("ks_recent_session")
        If sessionCookie IsNot Nothing Then
            MergeRecentIdsDeep(result, HttpUtility.UrlDecode(sessionCookie.Value), maxCount)
        End If

        Return result
    End Function

    Private Sub MergeRecentIdsDeep(target As List(Of Integer), raw As String, maxCount As Integer)
        If target Is Nothing OrElse String.IsNullOrWhiteSpace(raw) Then Exit Sub
        Dim parts As String() = raw.Split(New Char() {","c}, StringSplitOptions.RemoveEmptyEntries)
        For Each part As String In parts
            If target.Count >= maxCount Then Exit For
            Dim n As Integer
            If Integer.TryParse(part.Trim(), n) AndAlso n > 0 AndAlso Not target.Contains(n) Then
                target.Add(n)
            End If
        Next
    End Sub

    Private Function LoadBrandItems(row As DataRow, maxItems As Integer) As List(Of BrandItem)
        Dim results As New List(Of BrandItem)()
        Dim catId As Integer = GetRowInt(row, "CategorieId", 0)

        Using conn As New MySqlConnection(GetConnectionString())
            conn.Open()
            Using cmd As New MySqlCommand()
                cmd.Connection = conn
                cmd.CommandText = "SELECT MarcheId, MarcheDescrizione, Marche_img, COUNT(*) AS Numero " &
                                  "FROM vsuperarticoli " &
                                  "WHERE NListino=?n AND MarcheId IS NOT NULL AND MarcheId>0 " &
                                  "  AND MarcheDescrizione IS NOT NULL AND TRIM(MarcheDescrizione)<>'' " &
                                  If(catId > 0, " AND CategorieId=?cat ", " ") &
                                  "GROUP BY MarcheId, MarcheDescrizione, Marche_img " &
                                  "ORDER BY Numero DESC, MarcheDescrizione ASC " &
                                  "LIMIT " & SafeLimit(maxItems)
                cmd.Parameters.AddWithValue("?n", _listino)
                If catId > 0 Then cmd.Parameters.AddWithValue("?cat", catId)

                Using rdr As MySqlDataReader = cmd.ExecuteReader()
                    While rdr.Read()
                        Dim brandId As Integer = SafeInt(rdr("MarcheId"), 0)
                        Dim brandName As String = Convert.ToString(rdr("MarcheDescrizione"))
                        If brandId <= 0 OrElse String.IsNullOrWhiteSpace(brandName) Then Continue While

                        Dim logoUrl As String = NormalizeBrandLogoUrl(Convert.ToString(rdr("Marche_img")))
                        Dim item As New BrandItem()
                        item.Nome = brandName
                        item.Url = ResolveUrl("~/articoli.aspx?mr=" & brandId.ToString())
                        item.LogoHtml = BuildBrandLogoHtml(brandName, logoUrl)
                        results.Add(item)
                    End While
                End Using
            End Using
        End Using

        Return results
    End Function

    Private Function NormalizeBrandLogoUrl(raw As String) As String
        If String.IsNullOrWhiteSpace(raw) Then Return ""

        Dim s As String = raw.Trim().Replace("\", "/")
        If s.StartsWith("http://", StringComparison.OrdinalIgnoreCase) OrElse s.StartsWith("https://", StringComparison.OrdinalIgnoreCase) Then
            Return s
        End If

        Dim fileOnly As String = IO.Path.GetFileName(s)
        If String.IsNullOrWhiteSpace(fileOnly) Then Return ""

        Dim rel As String = "~/Public/assets/images/marche/" & fileOnly
        Try
            If IO.File.Exists(Server.MapPath(rel)) Then
                Return ResolveUrl(rel)
            End If
        Catch
        End Try

        Return ""
    End Function

    Private Function BuildBrandLogoHtml(brandName As String, logoUrl As String) As String
        Dim safeName As String = Server.HtmlEncode(brandName)
        If Not String.IsNullOrEmpty(logoUrl) Then
            Return "<img src=""" & Server.HtmlEncode(logoUrl) & """ alt=""" & safeName & """ />"
        End If

        Return "<span class=""ks-brand-text"">" & safeName & "</span>"
    End Function

    Private Function BuildPrimaryBrandLinkHtml(brandName As String, logoUrl As String) As String
        Dim safeName As String = Server.HtmlEncode(brandName)
        Dim textHtml As String = "<span class=""ks-pdp-brand-link__name"">" & safeName & "</span>"
        Dim localBrandPrefix As String = ResolveUrl("~/Public/assets/images/marche/")

        If String.IsNullOrWhiteSpace(logoUrl) OrElse
           String.IsNullOrWhiteSpace(localBrandPrefix) OrElse
           Not logoUrl.StartsWith(localBrandPrefix, StringComparison.OrdinalIgnoreCase) Then
            Return textHtml
        End If

        Return "<span class=""ks-pdp-brand-link__logo-frame"">" &
               "<img class=""ks-pdp-brand-link__logo"" src=""" & HttpUtility.HtmlAttributeEncode(logoUrl) &
               """ alt=""" & HttpUtility.HtmlAttributeEncode("Logo " & brandName) &
               """ width=""110"" height=""36"" decoding=""async"" />" &
               "</span>" & textHtml
    End Function

    Private Function BuildCategoryCatalogUrl(row As DataRow) As String
        Return ResolveUrl(GetProductTaxonomyContext(row).MostSpecificUrl)
    End Function

    Private Function BuildBrandCatalogUrl(row As DataRow, brandId As Integer) As String
        Dim url As String = BuildCategoryCatalogUrl(row)
        If brandId > 0 Then url &= If(url.Contains("?"), "&", "?") & "mr=" & brandId.ToString(CultureInfo.InvariantCulture)
        Return url
    End Function

    Private Function GetProductTaxonomyContext(row As DataRow) As CatalogTaxonomyContext
        If _productTaxonomyContext Is Nothing Then
            Dim tipology As Integer = GetRowInt(row, "TipologieId", 0)
            _productTaxonomyContext = CatalogTaxonomyResolver.Resolve(GetRowInt(row, "SettoriId", 0), GetRowInt(row, "CategorieId", 0),
                If(tipology > 0, tipology.ToString(CultureInfo.InvariantCulture), String.Empty))
        End If
        Return _productTaxonomyContext
    End Function

    Private Function NormalizeImageUrl(raw As String) As String
        Return ThemeManager.ProductImageUrl(raw)
    End Function

    Protected Sub ddlTc_SelectedIndexChanged(sender As Object, e As EventArgs)
        Dim selected As Integer
        If Not Integer.TryParse(ddlTc.SelectedValue, selected) Then
            selected = 0
        End If

        Response.Redirect(BuildProductUrl(_id, selected, includeTcid:=(selected > 0)), True)
    End Sub

    Private Function BuildNativeCartButtonAttributes(ByVal articleId As Integer,
                                                     ByVal tcId As Integer,
                                                     ByVal cartUrl As String) As String
        Dim requestId As String = CartMutationIdempotencyService.CreateRequestId()
        Dim actionValue As String = CartMutationIdempotencyService.BuildNativeActionValue(articleId, tcId, 1D, requestId)
        Return "form='ksNativeCartForm' name='ksCartAction' value='" & EncodeAttr(actionValue) &
               "' data-ks-request-id='" & EncodeAttr(requestId) & "' data-ks-cart-url='" & EncodeAttr(cartUrl) & "'"
    End Function

    ' UNAVAILABLE-BUY-BUTTON-1A: con giacenza netta sotto 1 pezzo (la stessa del carrello, che rifiuta ogni aumento oltre il
    ' netto) la scheda non offre «Acquista»: pulsante disabilitato «Non disponibile», pulsanti della quantita senza data-ks-qty
    ' e campo disabilitato. Senza modello (postback senza caricamento) resta il pulsante di sempre: il carrello controlla comunque.
    ' Una quantita gia nel carrello si cambia dal carrello.
    Protected ReadOnly Property PdpBuyUnavailable As Boolean
        Get
            Return _pdpStructuredAvailability IsNot Nothing AndAlso _pdpStructuredAvailability.AvailableQty < 1D
        End Get
    End Property

    ' SITE-HIDDEN-PRICES-1A: questo visitatore vede l'articolo ma non i prezzi: al posto di «Acquista» c'e «Accedi o registrati», con ritorno a questa scheda.
    Protected ReadOnly Property PdpPricesReserved As Boolean
        Get
            Return _priceDisplayContext IsNot Nothing AndAlso _priceDisplayContext.PricesHidden
        End Get
    End Property

    Protected ReadOnly Property PdpLoginUrl As String
        Get
            Return EncodeAttr(KeepStorePriceVisibility.LoginUrlForArticle(HttpContext.Current, _id, _tcid))
        End Get
    End Property

    Protected ReadOnly Property PdpCardIcon As String
        Get
            Return If(PdpPricesReserved, "icon-user", "icon-cart-2")
        End Get
    End Property

    Protected ReadOnly Property PdpChoosePending As Boolean
        Get
            Return _variantChoicePending
        End Get
    End Property

    Protected Function PdpQtyButtonAttributes(ByVal mode As String) As String
        If PdpBuyUnavailable Then Return "disabled='disabled' aria-disabled='true'"
        If PdpChoosePending Then Return "disabled='disabled' aria-disabled='true'"
        Return "data-ks-qty='" & If(mode = "minus", "minus", "plus") & "'"
    End Function

    Protected Sub Page_PreRender(sender As Object, e As EventArgs) Handles Me.PreRender
        txtQty.Enabled = Not PdpBuyUnavailable AndAlso Not PdpChoosePending
    End Sub

    Protected ReadOnly Property PdpMainNativeCartAttributes As String
        Get
            If String.IsNullOrWhiteSpace(_pdpMainCartRequestId) Then
                _pdpMainCartRequestId = CartMutationIdempotencyService.CreateRequestId()
            End If
            Dim actionValue As String = CartMutationIdempotencyService.BuildNativeSetActionValue(
                _id, _tcid, txtQty.UniqueID, _pdpMainCartRequestId)
            Return "form='ksNativeCartForm' name='ksCartAction' value='" & EncodeAttr(actionValue) &
                   "' data-ks-request-id='" & EncodeAttr(_pdpMainCartRequestId) &
                   "' data-ks-id='" & _id.ToString(CultureInfo.InvariantCulture) &
                   "' data-ks-tcid='" & _tcid.ToString(CultureInfo.InvariantCulture) & "'"
        End Get
    End Property

    Protected ReadOnly Property PdpBundleNativeCartAttributes As String
        Get
            If String.IsNullOrWhiteSpace(_pdpBundleCartRequestId) Then
                _pdpBundleCartRequestId = CartMutationIdempotencyService.CreateRequestId()
            End If
            Dim bundleItems As ArrayList = TryCast(Session("ks_product_bundle_cart_items"), ArrayList)
            Dim actionValue As String = CartMutationIdempotencyService.BuildNativeBundleActionValue(
                bundleItems, _pdpBundleCartRequestId)
            Return "form='ksNativeCartForm' name='ksCartAction' value='" & EncodeAttr(actionValue) &
                   "' data-ks-request-id='" & EncodeAttr(_pdpBundleCartRequestId) & "'"
        End Get
    End Property

    Private Sub BindPdpCartState(ByVal articleId As Integer, ByVal tcId As Integer, ByVal initializeInput As Boolean)
        Dim existingQty As Integer = GetPdpCartQuantity(articleId, tcId)
        ApplyPdpCartState(existingQty, initializeInput)
        litQtyHelp.Text = ""
        BindPdpQuantityUpdateFeedback(articleId, tcId)
    End Sub

    Private Sub BindPdpQuantityUpdateFeedback(ByVal articleId As Integer, ByVal tcId As Integer)
        Const feedbackKey As String = "ks_pdp_cart_quantity_update"
        Dim raw As String = Convert.ToString(Session(feedbackKey))
        Session.Remove(feedbackKey)
        If String.IsNullOrWhiteSpace(raw) Then Return

        Dim parts As String() = raw.Split("|"c)
        If parts.Length <> 3 Then Return

        Dim feedbackArticleId As Integer
        Dim feedbackTCId As Integer
        Dim finalQuantity As Decimal
        If Not Integer.TryParse(parts(0), feedbackArticleId) OrElse
           Not Integer.TryParse(parts(1), feedbackTCId) OrElse
           Not Decimal.TryParse(parts(2), NumberStyles.Number, CultureInfo.InvariantCulture, finalQuantity) Then Return
        Dim normalizedFeedbackTCId As Integer = If(feedbackTCId > 0, feedbackTCId, -1)
        Dim normalizedTCId As Integer = If(tcId > 0, tcId, -1)
        If feedbackArticleId <> articleId OrElse normalizedFeedbackTCId <> normalizedTCId OrElse finalQuantity <= 0D Then Return

        Dim itemLabel As String = If(finalQuantity = 1D, " pezzo", " pezzi")
        litQtyHelp.Text = Server.HtmlEncode("Quantità aggiornata: " & FormatPdpQuantity(finalQuantity) & itemLabel & " nel carrello.")
    End Sub

    Private Function FormatPdpQuantity(ByVal quantity As Decimal) As String
        Dim culture As CultureInfo = CultureInfo.GetCultureInfo("it-IT")
        If Decimal.Truncate(quantity) = quantity Then Return quantity.ToString("0", culture)
        Return quantity.ToString("0.##", culture)
    End Function

    Private Sub ApplyPdpCartState(ByVal existingQty As Integer, ByVal initializeInput As Boolean)
        Dim hasCartQuantity As Boolean = existingQty > 0
        pnlPdpCartState.Visible = True
        pnlPdpCartState.Attributes("data-ks-id") = _id.ToString(CultureInfo.InvariantCulture)
        pnlPdpCartState.Attributes("data-ks-tcid") = _tcid.ToString(CultureInfo.InvariantCulture)

        If hasCartQuantity Then
            pnlPdpCartState.Attributes.Remove("hidden")
            pnlPdpCartState.Style.Remove("display")
            Dim quantityText As String = existingQty.ToString(CultureInfo.GetCultureInfo("it-IT"))
            Dim label As String = "Nel carrello attivo: " & quantityText & " pz."
            litPdpCartQty.Text = quantityText
            pnlPdpCartState.ToolTip = label
            pnlPdpCartState.Attributes("aria-label") = label
            If initializeInput Then txtQty.Text = existingQty.ToString(CultureInfo.InvariantCulture)
        Else
            pnlPdpCartState.Attributes("hidden") = "hidden"
            pnlPdpCartState.Style("display") = "none"
            litPdpCartQty.Text = ""
            pnlPdpCartState.ToolTip = ""
            pnlPdpCartState.Attributes.Remove("aria-label")
            If initializeInput Then txtQty.Text = "1"
        End If
    End Sub

    Private Function GetPdpCartQuantity(ByVal articleId As Integer, ByVal tcId As Integer) As Integer
        Try
            Dim quantity As Decimal = CartStateSnapshotProvider.GetCurrent(HttpContext.Current).GetQuantity(articleId, tcId)
            If quantity <= 0D Then Return 0
            If quantity >= 9999D Then Return 9999
            Return Math.Max(0, Convert.ToInt32(Decimal.Truncate(quantity)))
        Catch
            Return 0
        End Try
    End Function

    ' PDP-UX-2C: senza recensioni (o se la lettura fallisce) il riassunto "0 / 5" con le barre vuote non si mostra;
    ' il modulo sta in un "details" chiuso che il server riapre dopo ogni invio rifiutato (impostato dopo LoadPage()).
    Private _reviewSummaryHidden As Boolean
    Private _reviewFormOpen As Boolean

    Protected ReadOnly Property ReviewWidgetStateClass As String
        Get
            Return If(_reviewSummaryHidden, " ks-review-widget--empty", String.Empty)
        End Get
    End Property

    Protected ReadOnly Property ReviewFormOpenAttribute As String
        Get
            Return If(_reviewFormOpen, " open", String.Empty)
        End Get
    End Property

    Private Sub BindProductReviews()
        SetReviewDefaults()

        Try
            EnsureReviewsTable()

            Dim reviews As List(Of ReviewItem) = LoadProductReviews(_id)
            Dim counts As Integer() = New Integer(5) {}
            Dim totalRating As Integer = 0
            Dim verifiedCount As Integer = 0

            For Each item As ReviewItem In reviews
                If item.Rating >= 1 AndAlso item.Rating <= 5 Then
                    counts(item.Rating) += 1
                    totalRating += item.Rating
                End If
                If item.Verified Then verifiedCount += 1
            Next

            Dim reviewCount As Integer = reviews.Count
            If reviewCount > 0 Then
                ' PDP-REVIEW-STARS-1A: stelle della media (anche in testata) e conteggio senza diciture di verifica non vere.
                Dim average As Decimal = Convert.ToDecimal(totalRating) / Convert.ToDecimal(reviewCount)
                Dim starsHtml As String = KeepStorePdpInfo.ReviewStarsHtml(average)
                litReviewAverage.Text = average.ToString("0.0", ItCulture)
                litReviewStars.Text = starsHtml
                litHeaderReviewStars.Text = starsHtml
                litReviewCountText.Text = KeepStorePdpInfo.ReviewCountText(reviewCount, verifiedCount)
                litHeaderReviewText.Text = average.ToString("0.0", ItCulture) & " su 5 - " & KeepStorePdpInfo.ReviewCountText(reviewCount, 0)
            Else
                litReviewAverage.Text = "0"
                litReviewCountText.Text = "Ancora nessuna valutazione."
                litHeaderReviewText.Text = "Nessuna recensione"
            End If

            litReviewDistribution.Text = BuildReviewDistributionHtml(counts, reviewCount)
            phReviewEmpty.Visible = (reviewCount = 0)
            _reviewSummaryHidden = (reviewCount = 0)
            rptProductReviews.DataSource = reviews
            rptProductReviews.DataBind()

            Dim flash As String = Convert.ToString(Session("ks_review_flash"))
            If Not String.IsNullOrWhiteSpace(flash) Then
                litReviewMessage.Text = BuildReviewMessage("success", flash)
                Session("ks_review_flash") = Nothing
            End If
        Catch ex As Exception
            KeepStoreLog.Error("articolo.aspx", "Errore BindProductReviews (id=" & _id.ToString() & ")", ex, HttpContext.Current)
            litReviewMessage.Text = BuildReviewMessage("warning", "Le recensioni non sono temporaneamente disponibili. Puoi continuare la navigazione e riprovare piu tardi.")
            phReviewEmpty.Visible = False
            _reviewSummaryHidden = True
            rptProductReviews.DataSource = New List(Of ReviewItem)()
            rptProductReviews.DataBind()
        End Try
    End Sub

    Private Sub SetReviewDefaults()
        Dim emptyStars As String = KeepStorePdpInfo.ReviewStarsHtml(0D)
        litReviewStars.Text = emptyStars
        litHeaderReviewStars.Text = emptyStars
        litReviewAverage.Text = "0"
        litReviewCountText.Text = "Ancora nessuna valutazione."
        litReviewDistribution.Text = BuildReviewDistributionHtml(New Integer(5) {}, 0)
        litHeaderReviewText.Text = "Nessuna recensione"
        litReviewMessage.Text = String.Empty
        phReviewEmpty.Visible = True
        _reviewSummaryHidden = True

        ' REVIEW-EMAIL-PREFILL-1A: al cliente collegato si propone l'e-mail del suo accesso (la puo cambiare); il nome non si precompila
        ' perche esce nella pagina. Prima si leggevano chiavi di sessione mai impostate.
        If Not IsPostBack AndAlso AvailabilityDisplayHelper.IsAuthenticatedVisitor(Context) Then
            Dim accountEmail As String = Convert.ToString(Session("LoginEmail")).Trim()
            If IsValidEmail(accountEmail) Then txtReviewEmail.Text = accountEmail
        End If
    End Sub

    Private Sub EnsureReviewsTable()
        Dim sql As String =
            "CREATE TABLE IF NOT EXISTS articoli_recensioni (" &
            "id INT NOT NULL AUTO_INCREMENT," &
            "ArticoliId INT NOT NULL," &
            "TCid INT NOT NULL DEFAULT -1," &
            "UtentiId INT NOT NULL DEFAULT 0," &
            "Nome VARCHAR(120) NOT NULL DEFAULT ''," &
            "Email VARCHAR(180) NOT NULL DEFAULT ''," &
            "Rating TINYINT NOT NULL," &
            "Titolo VARCHAR(160) NOT NULL DEFAULT ''," &
            "Testo TEXT NOT NULL," &
            "Approvata TINYINT NOT NULL DEFAULT 1," &
            "Verificata TINYINT NOT NULL DEFAULT 0," &
            "Fonte VARCHAR(30) NOT NULL DEFAULT 'articolo.aspx'," &
            "Ip VARCHAR(45) NOT NULL DEFAULT ''," &
            "UserAgent VARCHAR(255) NOT NULL DEFAULT ''," &
            "DataCreazione DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP," &
            "DataAggiornamento DATETIME NULL," &
            "PRIMARY KEY(id)," &
            "KEY idx_articolo_app (ArticoliId, Approvata, DataCreazione)," &
            "KEY idx_articolo_tcid (ArticoliId, TCid)," &
            "KEY idx_utente (UtentiId)" &
            ") ENGINE=InnoDB DEFAULT CHARSET=utf8"

        Using cn As New MySqlConnection(GetConnectionString())
            cn.Open()

            Try
                Using checkCmd As New MySqlCommand("SELECT 1 FROM articoli_recensioni LIMIT 1", cn)
                    checkCmd.ExecuteScalar()
                    Return
                End Using
            Catch ex As MySqlException
                If ex.Number <> 1146 Then
                    Throw
                End If
            End Try

            Using cmd As New MySqlCommand(sql, cn)
                cmd.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    Private Function LoadProductReviews(productId As Integer) As List(Of ReviewItem)
        Dim results As New List(Of ReviewItem)()
        If productId <= 0 Then Return results

        Using cn As New MySqlConnection(GetConnectionString())
            cn.Open()
            Using cmd As New MySqlCommand("SELECT Rating, Titolo, Testo, Nome, Verificata, DataCreazione FROM articoli_recensioni WHERE ArticoliId=@id AND Approvata=1 ORDER BY DataCreazione DESC, id DESC LIMIT 50", cn)
                cmd.Parameters.AddWithValue("@id", productId)
                Using rdr As MySqlDataReader = cmd.ExecuteReader()
                    While rdr.Read()
                        Dim rating As Integer = SafeInt(rdr("Rating"), 0)
                        If rating < 1 OrElse rating > 5 Then Continue While

                        Dim item As New ReviewItem()
                        item.Rating = rating
                        item.RatingText = rating.ToString(ItCulture) & "/5"
                        item.StarsHtml = BuildReviewStarsHtml(rating)
                        item.TitleText = Server.HtmlEncode(FirstNonEmpty(Convert.ToString(rdr("Titolo")), "Recensione prodotto"))
                        item.BodyText = Server.HtmlEncode(Convert.ToString(rdr("Testo")))
                        item.AuthorText = Server.HtmlEncode(FirstNonEmpty(Convert.ToString(rdr("Nome")), "Cliente KeepStore"))
                        item.Verified = (SafeInt(rdr("Verificata"), 0) = 1)

                        Dim reviewDate As DateTime
                        If rdr("DataCreazione") IsNot DBNull.Value AndAlso DateTime.TryParse(Convert.ToString(rdr("DataCreazione")), reviewDate) Then
                            item.DateText = reviewDate.ToString("dd MMM yyyy", ItCulture)
                        Else
                            item.DateText = ""
                        End If

                        results.Add(item)
                    End While
                End Using
            End Using
        End Using

        Return results
    End Function

    Protected Sub btnReviewSubmit_Click(sender As Object, e As EventArgs)
        ' PDP-SECTIONS-RESTYLE-1A: se la recensione viene rifiutata la pagina resta dove si trova il messaggio (prima tornava in cima).
        Me.MaintainScrollPositionOnPostBack = True
        ' Negozio non riconosciuto (Page_Load ha gia risposto 421): nessuna recensione si salva.
        If Response.StatusCode = 421 Then Return
        Dim message As String = ""
        Dim rating As Integer = 0
        Dim reviewerName As String = ""
        Dim reviewerEmail As String = ""
        Dim title As String = ""
        Dim body As String = ""

        Try
            If Not ValidateReviewInput(rating, reviewerName, reviewerEmail, title, body, message) Then
                LoadPage()
                _reviewFormOpen = True
                litReviewMessage.Text = BuildReviewMessage("danger", message)
                Return
            End If

            EnsureReviewsTable()

            If IsDuplicateReview(_id, reviewerEmail, body) Then
                LoadPage()
                _reviewFormOpen = True
                litReviewMessage.Text = BuildReviewMessage("warning", "Questa recensione risulta gia inserita di recente.")
                Return
            End If

            ' REVIEW-MODERATION-1A: lo stato si decide una volta sola; il messaggio al cliente dipende dallo stato scritto.
            Dim status As Integer = KeepStoreReviewModeration.StatusForNew(KeepStoreReviewModeration.IsEnabled(), rating)

            Using cn As New MySqlConnection(GetConnectionString())
                cn.Open()
                Using cmd As New MySqlCommand("INSERT INTO articoli_recensioni (ArticoliId, TCid, UtentiId, Nome, Email, Rating, Titolo, Testo, Approvata, Verificata, Fonte, Ip, UserAgent, DataCreazione) VALUES (@articolo, @tcid, @utente, @nome, @email, @rating, @titolo, @testo, @approvata, @verificata, @fonte, @ip, @ua, NOW())", cn)
                    cmd.Parameters.AddWithValue("@articolo", _id)
                    cmd.Parameters.AddWithValue("@tcid", _tcid)
                    cmd.Parameters.AddWithValue("@utente", GetCurrentUserId())
                    cmd.Parameters.AddWithValue("@nome", reviewerName)
                    cmd.Parameters.AddWithValue("@email", reviewerEmail)
                    cmd.Parameters.AddWithValue("@rating", rating)
                    cmd.Parameters.AddWithValue("@titolo", title)
                    cmd.Parameters.AddWithValue("@testo", body)
                    cmd.Parameters.AddWithValue("@approvata", status)
                    cmd.Parameters.AddWithValue("@verificata", 0)
                    cmd.Parameters.AddWithValue("@fonte", "articolo.aspx")
                    cmd.Parameters.AddWithValue("@ip", GetClientIp())
                    cmd.Parameters.AddWithValue("@ua", LimitText(Convert.ToString(Request.UserAgent), 255))
                    cmd.ExecuteNonQuery()
                End Using
            End Using

            Session("ks_review_last_submit") = DateTime.UtcNow
            Session("ks_review_flash") = KeepStoreReviewModeration.ThanksText(status)

            Dim redirectUrl As String = Request.RawUrl
            If redirectUrl.IndexOf("#", StringComparison.Ordinal) >= 0 Then
                redirectUrl = redirectUrl.Substring(0, redirectUrl.IndexOf("#", StringComparison.Ordinal))
            End If
            Response.Redirect(redirectUrl & "#prd-review", False)
            Context.ApplicationInstance.CompleteRequest()
        Catch ex As Exception
            KeepStoreLog.Error("articolo.aspx", "Errore salvataggio recensione (id=" & _id.ToString() & ")", ex, HttpContext.Current)
            LoadPage()
            _reviewFormOpen = True
            litReviewMessage.Text = BuildReviewMessage("danger", "Non e stato possibile salvare la recensione. Riprova tra qualche minuto.")
        End Try
    End Sub

    Private Function ValidateReviewInput(ByRef rating As Integer, ByRef reviewerName As String, ByRef reviewerEmail As String, ByRef title As String, ByRef body As String, ByRef message As String) As Boolean
        If Not Integer.TryParse(Convert.ToString(ddlReviewRating.SelectedValue), rating) OrElse rating < 1 OrElse rating > 5 Then
            message = "Seleziona una valutazione valida."
            Return False
        End If

        reviewerName = CleanReviewText(txtReviewName.Text, 120)
        reviewerEmail = CleanReviewText(txtReviewEmail.Text, 180)
        title = CleanReviewText(txtReviewTitle.Text, 160)
        body = CleanReviewText(txtReviewText.Text, 1000)

        If reviewerName.Length < 2 Then
            message = "Inserisci il tuo nome."
            Return False
        End If

        If Not IsValidEmail(reviewerEmail) Then
            message = "Inserisci un indirizzo email valido. L'email non viene mostrata pubblicamente."
            Return False
        End If

        If title.Length = 0 Then
            title = "Recensione prodotto"
        End If

        If body.Length < 20 Then
            message = "Scrivi un commento di almeno 20 caratteri, utile agli altri clienti."
            Return False
        End If

        If LooksLikeSpam(title & " " & body) Then
            message = "La recensione contiene elementi non ammessi. Rimuovi link, testo ripetuto o contenuti promozionali."
            Return False
        End If

        Dim lastSubmit As Object = Session("ks_review_last_submit")
        If lastSubmit IsNot Nothing Then
            Dim lastDate As DateTime
            If DateTime.TryParse(Convert.ToString(lastSubmit), lastDate) AndAlso DateTime.UtcNow.Subtract(lastDate).TotalSeconds < 20 Then
                message = "Attendi qualche secondo prima di inviare una nuova recensione."
                Return False
            End If
        End If

        Return True
    End Function

    Private Function IsDuplicateReview(productId As Integer, email As String, body As String) As Boolean
        Try
            Using cn As New MySqlConnection(GetConnectionString())
                cn.Open()
                Using cmd As New MySqlCommand("SELECT COUNT(*) FROM articoli_recensioni WHERE ArticoliId=@id AND (Email=@email OR Ip=@ip) AND Testo=@testo AND DataCreazione >= DATE_SUB(NOW(), INTERVAL 1 DAY)", cn)
                    cmd.Parameters.AddWithValue("@id", productId)
                    cmd.Parameters.AddWithValue("@email", email)
                    cmd.Parameters.AddWithValue("@ip", GetClientIp())
                    cmd.Parameters.AddWithValue("@testo", body)
                    Return SafeInt(cmd.ExecuteScalar(), 0) > 0
                End Using
            End Using
        Catch
            Return False
        End Try
    End Function

    Private Function BuildReviewDistributionHtml(counts As Integer(), total As Integer) As String
        Dim sb As New StringBuilder()
        For star As Integer = 5 To 1 Step -1
            Dim starCount As Integer = 0
            If counts IsNot Nothing AndAlso counts.Length > star Then starCount = counts(star)
            Dim pct As Integer = If(total > 0, CInt(Math.Round((Convert.ToDecimal(starCount) / Convert.ToDecimal(total)) * 100D)), 0)
            sb.Append("<li>")
            sb.Append("<p class=""start-number body-text-3"">").Append(star.ToString(ItCulture)).Append("<i class=""icon-star text-third""></i></p>")
            sb.Append("<div class=""rating-progress""><div class=""progress style-2"" role=""progressbar"" aria-valuenow=""").Append(pct.ToString(ItCulture)).Append(""" aria-valuemin=""0"" aria-valuemax=""100""><div class=""progress-bar"" style=""width:").Append(pct.ToString(ItCulture)).Append("%;""></div></div></div>")
            sb.Append("<p class=""count-review body-text-3"">").Append(starCount.ToString(ItCulture)).Append("</p>")
            sb.Append("</li>")
        Next
        Return sb.ToString()
    End Function

    Private Function BuildReviewStarsHtml(rating As Integer) As String
        ' PDP-REVIEW-STARS-1A: le stelle ottenute erano grigie e le altre gialle; ora le compone il modulo provato.
        Return KeepStorePdpInfo.ReviewStarsHtml(rating)
    End Function

    Private Function BuildReviewMessage(cssName As String, text As String) As String
        If String.IsNullOrWhiteSpace(text) Then Return ""
        Return "<div class=""alert alert-" & Server.HtmlEncode(cssName) & " ks-review-message"">" & Server.HtmlEncode(text) & "</div>"
    End Function

    Private Function CleanReviewText(value As String, maxLength As Integer) As String
        Dim cleaned As String = HttpUtility.HtmlDecode(StripHtml(Convert.ToString(value)))
        cleaned = NormalizeWhitespace(cleaned)
        Return LimitText(cleaned, maxLength)
    End Function

    Private Function LimitText(value As String, maxLength As Integer) As String
        Dim text As String = Convert.ToString(value)
        If String.IsNullOrEmpty(text) Then Return ""
        If maxLength > 0 AndAlso text.Length > maxLength Then
            text = text.Substring(0, maxLength).Trim()
        End If
        Return text
    End Function

    Private Function LooksLikeSpam(value As String) As Boolean
        Dim text As String = Convert.ToString(value).ToLowerInvariant()
        If Regex.Matches(text, "https?://|www\.").Count > 0 Then Return True
        If Regex.IsMatch(text, "(.)\1{12,}") Then Return True
        If Regex.Matches(text, "\b(casino|crypto|bitcoin|forex|viagra|loan|escort|telegram|whatsapp)\b").Count > 0 Then Return True
        If text.Length > 0 Then
            Dim letters As MatchCollection = Regex.Matches(text, "[a-z0-9]")
            If letters.Count > 30 Then
                Dim unique As New HashSet(Of Char)()
                For Each ch As Char In text
                    If Char.IsLetterOrDigit(ch) Then unique.Add(ch)
                Next
                If unique.Count <= 4 Then Return True
            End If
        End If
        Return False
    End Function

    Private Function IsValidEmail(value As String) As Boolean
        If String.IsNullOrWhiteSpace(value) OrElse value.Length > 180 Then Return False
        Return Regex.IsMatch(value, "^[^@\s]+@[^@\s]+\.[^@\s]+$")
    End Function

    ' REVIEW-CUSTOMER-ID-1A: il cliente della recensione e quello dell'accesso (Session("UtentiId")), solo se collegato su questo negozio;
    ' un ospite vale 0. Prima si leggevano chiavi di sessione mai impostate e il cliente era sempre 0.
    Private Function GetCurrentUserId() As Integer
        If Not AvailabilityDisplayHelper.IsAuthenticatedVisitor(Context) Then Return 0
        Return StorefrontCommercialIsolationPolicy.PositiveInteger(Session("UtentiId"))
    End Function

    ' REVIEW-CUSTOMER-ID-1A: solo l'indirizzo della connessione; l'intestazione X-Forwarded-For la scrive chi vuole.
    Private Function GetClientIp() As String
        Return LimitText(Convert.ToString(Request.UserHostAddress), 45)
    End Function

    Private Sub TrackRecentlyViewed(productId As Integer)
        If productId <= 0 Then Exit Sub

        Try
            Dim ids As New List(Of Integer)()
            Dim sessionRaw As String = Convert.ToString(Session("ks_recent_ids"))
            If Not String.IsNullOrWhiteSpace(sessionRaw) Then
                Dim sessionParts As String() = sessionRaw.Split(New Char() {","c}, StringSplitOptions.RemoveEmptyEntries)
                For Each part As String In sessionParts
                    Dim n As Integer
                    If Integer.TryParse(part.Trim(), n) AndAlso n > 0 AndAlso n <> productId Then
                        If Not ids.Contains(n) Then
                            ids.Add(n)
                        End If
                    End If
                Next
            End If

            Dim existing As HttpCookie = Request.Cookies("ks_recent")

            If existing IsNot Nothing AndAlso Not String.IsNullOrWhiteSpace(existing.Value) Then
                Dim raw As String = HttpUtility.UrlDecode(existing.Value)
                If Not String.IsNullOrWhiteSpace(raw) Then
                    Dim parts As String() = raw.Split(New Char() {","c}, StringSplitOptions.RemoveEmptyEntries)
                    For Each part As String In parts
                        Dim n As Integer
                        If Integer.TryParse(part.Trim(), n) AndAlso n > 0 AndAlso n <> productId Then
                            If Not ids.Contains(n) Then
                                ids.Add(n)
                            End If
                        End If
                    Next
                End If
            End If

            ids.Insert(0, productId)
            If ids.Count > 100 Then
                ids.RemoveRange(100, ids.Count - 100)
            End If

            Dim cookie As New HttpCookie("ks_recent")
            cookie.Value = HttpUtility.UrlEncode(String.Join(",", ids.ToArray()))
            cookie.Path = "/"
            cookie.Expires = DateTime.Now.AddDays(30)
            cookie.HttpOnly = False
            Response.Cookies.Add(cookie)

            Dim orderedRecentIds As String = String.Join(",", ids.ToArray())
            Session("ks_recent_ids") = orderedRecentIds
            Session("ks_recent_session") = orderedRecentIds

            Dim sessionCookie As New HttpCookie("ks_recent_session")
            sessionCookie.Value = HttpUtility.UrlEncode(orderedRecentIds)
            sessionCookie.Path = "/"
            sessionCookie.HttpOnly = False
            Response.Cookies.Add(sessionCookie)
        Catch
            ' Best effort: la pagina prodotto non deve rompersi se la scrittura cookie fallisce.
        End Try
    End Sub

    Private Function BuildProductUrl(id As Integer, tcid As Integer, includeTcid As Boolean) As String
        Dim rel As String = "~/articolo.aspx?id=" & id.ToString()
        If includeTcid Then
            rel &= "&TCid=" & tcid.ToString()
        End If
        Return ResolveUrl(rel)
    End Function

    ' PDP-OUTAGE-503-1A: la lettura dell'articolo non e riuscita. Non si sa se l'articolo esiste: niente 404 e niente noindex.
    Private _productReadFailed As Boolean

    Private Sub ShowUnavailable()
        pnlProduct.Visible = False
        phNotFound.Visible = False
        pnlPdpCartFailure.Visible = False
        phSimilar.Visible = False
        phRelated.Visible = False
        phBrands.Visible = False
        phRecentlyViewed.Visible = False
        phUnavailable.Visible = True
        ProductBreadcrumb.Bind(New CatalogTaxonomyContext().BreadcrumbItems("Articolo", "~/articolo.aspx"))

        ' Global.asax non aggiunge noindex alle risposte con questo segno.
        Context.Items("KeepStoreTransientUnavailable") = True
        Response.StatusCode = 503
        Response.StatusDescription = "Service Unavailable"
        Response.TrySkipIisCustomErrors = True
        Response.AppendHeader("Retry-After", "120")
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()
    End Sub

    Private Sub ShowNotFound()
        pnlProduct.Visible = False
        phNotFound.Visible = True
        ProductBreadcrumb.Bind(New CatalogTaxonomyContext().BreadcrumbItems("Articolo", "~/articolo.aspx"))

        Response.StatusCode = 404
        Response.TrySkipIisCustomErrors = True
        Response.Headers("X-Robots-Tag") = "noindex, nofollow"
        SeoBuilder.AddOrReplaceNameMeta(Page, "robots", "noindex,nofollow")
    End Sub

    '----- Helpers: safe read + session -----

    Private Function GetRowString(row As DataRow, col As String) As String
        If row Is Nothing OrElse row.Table Is Nothing OrElse Not row.Table.Columns.Contains(col) Then
            Return ""
        End If
        If row.IsNull(col) Then Return ""
        Return Convert.ToString(row(col))
    End Function

    Private Function GetRowInt(row As DataRow, col As String, defaultValue As Integer) As Integer
        If row Is Nothing OrElse row.Table Is Nothing OrElse Not row.Table.Columns.Contains(col) OrElse row.IsNull(col) Then
            Return defaultValue
        End If
        Dim tmp As Integer
        If Integer.TryParse(Convert.ToString(row(col)), tmp) Then
            Return tmp
        End If
        Return defaultValue
    End Function

    Private Function GetRowDecimal(row As DataRow, col As String) As Nullable(Of Decimal)
        If row Is Nothing OrElse row.Table Is Nothing OrElse Not row.Table.Columns.Contains(col) OrElse row.IsNull(col) Then
            Return Nothing
        End If
        Dim tmp As Decimal
        If TryParseKeepStoreDecimal(row(col), tmp) Then
            Return tmp
        End If
        Return Nothing
    End Function

    Private Function TryParseKeepStoreDecimal(value As Object, ByRef result As Decimal) As Boolean
        result = 0D
        If value Is Nothing OrElse value Is DBNull.Value Then Return False

        If TypeOf value Is Decimal OrElse
           TypeOf value Is Double OrElse
           TypeOf value Is Single OrElse
           TypeOf value Is Integer OrElse
           TypeOf value Is Long OrElse
           TypeOf value Is Short OrElse
           TypeOf value Is Byte Then
            Try
                result = Convert.ToDecimal(value, CultureInfo.InvariantCulture)
                Return True
            Catch
            End Try
        End If

        Dim s As String = Convert.ToString(value)
        If String.IsNullOrWhiteSpace(s) Then Return False

        s = s.Trim().Replace(ChrW(8364), String.Empty).Replace("EUR", String.Empty).Trim()

        Dim commaIndex As Integer = s.LastIndexOf(","c)
        Dim dotIndex As Integer = s.LastIndexOf("."c)
        Dim normalized As String = s

        If commaIndex >= 0 AndAlso dotIndex >= 0 Then
            If commaIndex > dotIndex Then
                normalized = s.Replace(".", String.Empty).Replace(",", ".")
            Else
                normalized = s.Replace(",", String.Empty)
            End If
            If Decimal.TryParse(normalized, NumberStyles.Any, CultureInfo.InvariantCulture, result) Then Return True
        End If

        If commaIndex >= 0 AndAlso dotIndex < 0 Then
            normalized = s.Replace(",", ".")
            If Decimal.TryParse(normalized, NumberStyles.Any, CultureInfo.InvariantCulture, result) Then Return True
        End If

        If dotIndex >= 0 AndAlso commaIndex < 0 Then
            If Regex.IsMatch(s, "^\s*\d+\.\d{1,4}\s*$") Then
                If Decimal.TryParse(s, NumberStyles.Any, CultureInfo.InvariantCulture, result) Then Return True
            End If

            If Regex.IsMatch(s, "^\s*\d{1,3}(\.\d{3})+(\.\d{1,4})?\s*$") Then
                normalized = s.Replace(".", String.Empty)
                If Decimal.TryParse(normalized, NumberStyles.Any, CultureInfo.InvariantCulture, result) Then Return True
            End If
        End If

        If Decimal.TryParse(s, NumberStyles.Any, CultureInfo.InvariantCulture, result) Then Return True
        If Decimal.TryParse(s, NumberStyles.Any, ItCulture, result) Then Return True
        If Decimal.TryParse(s, NumberStyles.Any, CultureInfo.CurrentCulture, result) Then Return True
        Return False
    End Function

    Private Function GetSessionInt(key As String, defaultValue As Integer) As Integer
        Try
            If Session(key) Is Nothing Then Return defaultValue
            Dim tmp As Integer
            If Integer.TryParse(Convert.ToString(Session(key)), tmp) Then
                Return tmp
            End If
        Catch
        End Try
        Return defaultValue
    End Function

    Private Function GetSessionDecimal(key As String, defaultValue As Decimal) As Decimal
        Try
            If Session(key) Is Nothing Then Return defaultValue
            Dim value As Decimal
            If TryParseKeepStoreDecimal(Session(key), value) Then Return value
        Catch
        End Try
        Return defaultValue
    End Function

    Private Function FirstNonEmpty(ParamArray values() As String) As String
        If values Is Nothing Then Return ""
        For Each v As String In values
            If Not String.IsNullOrEmpty(v) Then
                Dim s As String = v.Trim()
                If s.Length > 0 Then Return s
            End If
        Next
        Return ""
    End Function

    Private Function FirstPositiveInt(ParamArray values() As Integer) As Integer
        If values Is Nothing Then Return 0
        For Each v As Integer In values
            If v > 0 Then Return v
        Next
        Return 0
    End Function

    Private Function GetConnectionString() As String
        Return ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
    End Function

    Private Function GetCurrentAziendaId() As Integer
        Return FirstPositiveInt(GetSessionInt("AziendaID", 0),
                                GetSessionInt("AziendaId", 0),
                                GetSessionInt("AziendeId", 0))
    End Function




    ' VB2012-safe conversion helper (DBNull/Null -> 0)
    Private Function SafeToInt(ByVal o As Object) As Integer
        Try
            If o Is Nothing OrElse o Is DBNull.Value Then Return 0
            Dim s As String = Convert.ToString(o)
            Dim n As Integer = 0
            If Integer.TryParse(s, n) Then Return n
        Catch
        End Try
        Return 0
    End Function

    Private Function SafeReaderInt(rdr As MySqlDataReader, columnName As String, fallback As Integer) As Integer
        If rdr Is Nothing OrElse String.IsNullOrWhiteSpace(columnName) Then Return fallback
        Try
            Dim ordinal As Integer = rdr.GetOrdinal(columnName)
            If ordinal < 0 OrElse rdr.IsDBNull(ordinal) Then Return fallback
            Dim value As Integer
            If Integer.TryParse(Convert.ToString(rdr.GetValue(ordinal)), value) Then Return value
        Catch
        End Try
        Return fallback
    End Function

End Class
