Imports System.Data
Imports System.Globalization
Imports MySql.Data.MySqlClient

Partial Class vetrina_interna
    Inherits System.Web.UI.Page

    Public cont_prodotti As Integer = 0

    ' VETRINA-INTERNA-TOTEM-1A. Prima la pagina mostrava a chiunque i prezzi del listino scritto in ?n=. Decisione del PO (02/12/2026): senza chiave
    ' solo il listino pubblico dell'azienda del sito (quello che vede gia chiunque); un altro listino solo con la chiave dell'azienda in ?k=
    ' (tabella vetrina_interna_chiavi, docs/VETRINA_INTERNA_DB_SCRIPTS.md). Altrimenti pagina vuota con 404, senza leggere gli articoli.
    Protected Sub Page_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        Response.Cache.SetCacheability(HttpCacheability.Private)
        Response.Cache.SetNoStore()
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

    Private Function ResolveAllowedPriceList() As Integer
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(Context)
        If tenant Is Nothing Then Return 0
        Dim publicPriceListId As Integer = StorefrontCommercialIsolationPolicy.ResolveAnonymousPriceList(tenant.CompanyId, tenant.DefaultPriceListId)
        Dim requested As Integer = KeepStoreVetrinaInterna.ParsePriceList(Request.QueryString.GetValues("n"))
        If publicPriceListId <= 0 OrElse requested < 0 Then Return 0
        If requested = 0 OrElse requested = publicPriceListId Then Return publicPriceListId
        Dim keyGiven As String = KeepStoreVetrinaInterna.ParseKey(Request.QueryString.GetValues("k"))
        If keyGiven Is Nothing Then Return 0
        Return KeepStoreVetrinaInterna.AllowedPriceList(requested, publicPriceListId, keyGiven, ReadCompanyKey(tenant.CompanyId))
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

    ' Cifre del prezzo come immagini: dal valore numerico del record (prima dal testo formattato {0:C}, che in it-IT e "12,99 €" e perdeva le cifre).
    ' Slot: img_prezzo9 = euro, img_prezzo8..4 = interi (unita in img_prezzo4), img_prezzo3 = virgola, img_prezzo2..1 = decimali.
    Protected Sub Repeater1_ItemDataBound(ByVal sender As Object, ByVal e As System.Web.UI.WebControls.RepeaterItemEventArgs) Handles Repeater1.ItemDataBound
        If e.Item.ItemType <> ListItemType.Item AndAlso e.Item.ItemType <> ListItemType.AlternatingItem Then Return
        Dim slots(9) As Image
        For i As Integer = 1 To 9
            slots(i) = CType(e.Item.FindControl("img_prezzo" & i.ToString(CultureInfo.InvariantCulture)), Image)
            slots(i).Visible = False
        Next

        Dim row As Object = e.Item.DataItem
        Dim inOffer As Boolean = Convert.ToString(DataBinder.Eval(row, "InOfferta"), CultureInfo.InvariantCulture) = "1" AndAlso
            Convert.ToString(DataBinder.Eval(row, "OfferteQntMinima"), CultureInfo.InvariantCulture) = "1"
        Dim price As Object = If(inOffer, DataBinder.Eval(row, "PrezzoPromoIvato"), DataBinder.Eval(row, "PrezzoIvato"))
        Dim digits As String() = KeepStoreVetrinaInterna.PriceDigitImages(price)
        If digits Is Nothing Then Return

        Const folder As String = "Images/cifre_vetrina/"
        Dim slot As Integer = 1
        For i As Integer = digits.Length - 1 To 0 Step -1
            slots(slot).ImageUrl = folder & digits(i) & ".png"
            slots(slot).Visible = True
            slot += 1
        Next
        slots(9).ImageUrl = folder & "e.png"
        slots(9).Visible = True
    End Sub

    Protected Function adatta_titolo(ByVal temp As String) As String
        Try
            If temp Is Nothing Then Return ""
            If temp.Length > 50 Then
                Return Left(temp, 50) & " ..."
            Else
                Return temp
            End If
        Catch
            Return ""
        End Try
    End Function

    Protected Function genera_id() As Integer
        cont_prodotti = cont_prodotti + 1
        Return cont_prodotti
    End Function
End Class
