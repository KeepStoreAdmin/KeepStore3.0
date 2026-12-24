Imports MySql.Data.MySqlClient
Imports System.Data
Imports System.Configuration
Imports System.Globalization
Imports System.Web
Imports System.Collections.Generic

Partial Class wishlist
    Inherits AntiCsrfPage

    ' Connection string (MySQL)
    Private ReadOnly Property ConnectionString As String
        Get
            Return ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        End Get
    End Property


    Dim IvaTipo As Integer
    Dim InOfferta As Integer
    Private _wishlistSelectedRows As Integer = -1
    Private _wishlistBindingCompleted As Boolean = False
    ' WISHLIST-FORM-STATE-1A: quantita e spunte postate, per id articolo, da rimettere dopo il rebind di LoadComplete (che ricrea
    ' i controlli con 1 / non spuntata). Solo per la richiesta corrente; mai dopo un esito non confermato (come il catalogo).
    Private _wishlistPostedState As Dictionary(Of Integer, KeyValuePair(Of String, Boolean))
    Private _wishlistKeepPostedState As Boolean = True

    Function sostituisci_caratteri_speciali(ByRef stringa As String) As String
    If stringa Is Nothing Then Return ""
    stringa = Server.UrlDecode(stringa)
    stringa = Server.HtmlDecode(stringa)
    stringa = stringa.Replace(ChrW(0), "").Trim()
    If stringa.Length > 250 Then stringa = stringa.Substring(0, 250)
    Return stringa
End Function

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        KeepStoreSecurity.AddSecurityHeaders(Response)
        KeepStoreSecurity.RequireHttps(Request, Response, enableHsts:=True)
        If Not IsPostBack Then CartMutationIdempotencyService.ClearProgressiveRequestIds(HttpContext.Current, "wishlist:")

        ' AUTH-SESSION-EXPIRED-NOTICE-1A: senza identita (mai entrato o sessione scaduta) si va alla pagina che spiega e fa accedere, ricordando i preferiti.
        If Session("UtentiId") < 1 Then
            Session("Page") = Me.Request.Url.ToString()
            Response.Redirect("accessonegato.aspx", True)
        End If

        Session.Item("Pagina_visitata_Articoli") = Me.Request.Url.ToString 'Aggiorno l'ultima pagina visitata in Articoli

        Me.Session("Carrello_Pagina") = "articoli.aspx"


        
    End Sub

    Protected Sub Page_LoadComplete(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.LoadComplete

        IvaTipo = Me.Session("IvaTipo")

        'Modificato Ordine nella GridView
        'Il criterio d'ordine si trova nella vista "vsuperarticoli"
        If IvaTipo = 1 Then
            Me.lblPrezzi.Text = "*Prezzi Iva Esclusa"
            'Me.GridView1.Columns(5).SortExpression = "Prezzo"
        ElseIf IvaTipo = 2 Then
            Me.lblPrezzi.Text = "*Prezzi Iva Inclusa"
            'Me.GridView1.Columns(5).SortExpression = "PrezzoIvato"
        End If

        CaricaArticoli()
        ConfigureWishlistPaging()
        BindWishlistDeterministically()
        'Analytics: logging query_string anche per GET (analytics)
        If Not IsPostBack AndAlso String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) Then
            Try
                Dim sb As New System.Text.StringBuilder()
                Dim keys() As String = New String() {"q","s","sg","st","ct","tp","gr","mr","inpromo","dispo","spedgratis"}
                For Each k As String In keys
                    Dim v As String = Convert.ToString(Request.QueryString(k))
                    If Not String.IsNullOrWhiteSpace(v) Then
                        v = sostituisci_caratteri_speciali(v)
                        If v <> "" Then
                            If sb.Length > 0 Then sb.Append(" ")
                            sb.Append(k).Append("=").Append(v)
                        End If
                    End If
                Next
                Dim qsToLog As String = sb.ToString()
                If qsToLog.Length > 0 Then
                    If qsToLog.Length > 250 Then qsToLog = qsToLog.Substring(0, 250)
                    Using connLog As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                        connLog.Open()
                        Using cmdLog As New MySqlCommand("INSERT INTO query_string (QString) VALUES (?qs)", connLog)
                            cmdLog.Parameters.Add("?qs", MySqlDbType.VarChar).Value = qsToLog
                            cmdLog.ExecuteNonQuery()
                        End Using
                    End Using
                End If
            Catch
                'No-op: analytics must never break page rendering
            End Try
        End If


    End Sub

    Private Sub ConfigureWishlistPaging()
        Dim configuredPageSize As Integer = Me.GridView1.PageSize
        Dim parsedPageSize As Integer = 0
        If Integer.TryParse(Convert.ToString(Me.Session("RigheArticoli")), parsedPageSize) AndAlso parsedPageSize > 0 Then
            configuredPageSize = parsedPageSize
        End If
        Me.GridView1.PageSize = configuredPageSize

        Dim requestedPageIndex As Integer = 0
        If Not Integer.TryParse(Convert.ToString(Me.Session("Articoli_PageIndex")), requestedPageIndex) OrElse requestedPageIndex < 0 Then
            requestedPageIndex = 0
        End If
        Me.GridView1.PageIndex = requestedPageIndex
    End Sub

    Private Sub BindWishlistDeterministically()
        If _wishlistBindingCompleted Then Return

        CaptureWishlistPostedState()
        _wishlistSelectedRows = -1
        Me.GridView1.DataBind()

        Dim totalRows As Integer = Math.Max(0, _wishlistSelectedRows)
        Dim maxPageIndex As Integer = 0
        If totalRows > 0 Then
            maxPageIndex = (totalRows - 1) \ Me.GridView1.PageSize
        End If

        ' Una rimozione può rendere invalida l'ultima pagina salvata. In quel solo caso
        ' correggo l'indice ed eseguo l'unico rebind aggiuntivo ammesso per la request.
        If Me.GridView1.PageIndex > maxPageIndex Then
            Me.GridView1.PageIndex = maxPageIndex
            Me.Session("Articoli_PageIndex") = maxPageIndex
            _wishlistSelectedRows = -1
            Me.GridView1.DataBind()
            totalRows = Math.Max(0, _wishlistSelectedRows)
        End If

        Me.lblTrovati.Text = totalRows.ToString(CultureInfo.InvariantCulture)
        Me.phEmpty.Visible = (totalRows = 0)
        Me.phTable.Visible = (totalRows > 0)
        _wishlistBindingCompleted = True
    End Sub

    ' WISHLIST-FORM-STATE-1A: prima del DataBind le righe sono ancora quelle del post (ricostruite dal ViewState della griglia, con i
    ' valori postati: i gestori le leggono gia). Chiave = id articolo, non posizione: una X o un'altra scheda spostano le righe.
    ' Un articolo presente due volte non si ripristina affatto.
    Private Sub CaptureWishlistPostedState()
        _wishlistPostedState = Nothing
        If Not IsPostBack OrElse Not _wishlistKeepPostedState Then Return
        Dim state As New Dictionary(Of Integer, KeyValuePair(Of String, Boolean))()
        Dim repeated As New HashSet(Of Integer)()
        For Each row As GridViewRow In Me.GridView1.Rows
            If row.RowType <> DataControlRowType.DataRow Then Continue For
            Dim idLabel As Label = TryCast(row.FindControl("lblID"), Label)
            Dim qty As TextBox = TryCast(row.FindControl("tbQuantita"), TextBox)
            Dim pick As CheckBox = TryCast(row.FindControl("CheckBox_SelezioneMultipla"), CheckBox)
            Dim articleId As Integer = 0
            If idLabel Is Nothing OrElse qty Is Nothing OrElse pick Is Nothing OrElse
               Not Integer.TryParse(idLabel.Text, articleId) OrElse articleId <= 0 Then Continue For
            If repeated.Contains(articleId) Then Continue For
            If state.ContainsKey(articleId) Then state.Remove(articleId) : repeated.Add(articleId) : Continue For
            state(articleId) = New KeyValuePair(Of String, Boolean)(qty.Text, pick.Checked)
        Next
        _wishlistPostedState = state
    End Sub

    ' Testo grezzo, anche se non valido (il cliente vede cosa correggere; il TextBox lo codifica). Solo righe acquistabili.
    Private Sub RestoreWishlistPostedState(ByVal dataItem As Object, ByVal qty As TextBox, ByVal pick As CheckBox)
        If _wishlistPostedState Is Nothing OrElse qty Is Nothing OrElse pick Is Nothing Then Return
        Dim posted As KeyValuePair(Of String, Boolean)
        If Not _wishlistPostedState.TryGetValue(UiData.Int(dataItem, "id"), posted) Then Return
        qty.Text = posted.Key
        pick.Checked = posted.Value
    End Sub

    Protected Function TruncateText(ByVal testo As String, ByVal lunghezza As Integer) As String
        If testo Is Nothing Then Return ""
        Dim t As String = Convert.ToString(testo)
        If t.Length > lunghezza Then
            Return Left(t, lunghezza) & "..."
        End If
        Return t
    End Function

    Protected Function CheckImg(ByVal temp As Object) As String
        Return ThemeManager.ProductImageUrl(temp)
    End Function


Private Function GetWishlistTcidColumnName() As String
    Try
        Using conn As New MySqlConnection(ConnectionString)
            conn.Open()
            Using cmd As New MySqlCommand("SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME='wishlist' AND LOWER(COLUMN_NAME)='tcid' LIMIT 1", conn)
                Dim o As Object = cmd.ExecuteScalar()
                If o IsNot Nothing AndAlso Not Convert.IsDBNull(o) Then
                    Dim name As String = Convert.ToString(o)
                    If name IsNot Nothing Then
                        name = name.Trim()
                        If name <> "" Then Return name
                    End If
                End If
            End Using
        End Using
    Catch
        'No-op: se non ho permessi o la colonna non esiste, considero "no TC".
    End Try
    Return ""
End Function

Public Sub CaricaArticoli()
    'Utile per visualizzare i prezzi con iva dell'utente

    'La SelectCommand che viene assegnata qui sotto usa parametri (@IvaUtente, @id, @listino).
    'ATTENZIONE: alcuni FindControl ricorsivi (SeoBuilder) possono innescare il DataBind della GridView/SqlDataSource.
    'Per questo i parametri vengono definiti PRIMA del SelectCommand.
    Dim ivaUtenteStr As String = Convert.ToString(Session("Iva_Utente"))
    If String.IsNullOrWhiteSpace(ivaUtenteStr) Then ivaUtenteStr = "0"
    'MySQL accetta il punto come separatore decimale: uniformo eventuale virgola.
    ivaUtenteStr = ivaUtenteStr.Replace(",", ".")

    Dim idUtenteStr As String = Convert.ToString(Session("UtentiId"))
    If String.IsNullOrWhiteSpace(idUtenteStr) Then idUtenteStr = "0"

    Dim listinoStr As String = Convert.ToString(Session("listino"))
    If String.IsNullOrWhiteSpace(listinoStr) Then listinoStr = "0"

    'Gestione Taglie/Colori:
    ' - Se nel DB esiste wishlist.TCid (installazioni che salvano la variante), faccio JOIN e mostro taglia/colore.
    ' - Se NON esiste (schema base taikun.sql), ritorno taglia/colore vuoti senza fare join, evitando errori SQL.
    Dim tcidCol As String = GetWishlistTcidColumnName()
    Dim hasTc As Boolean = Not String.IsNullOrEmpty(tcidCol)

    Dim tcSelect As String
    If hasTc Then
        tcSelect = "taglie.descrizione AS taglia, colori.descrizione AS colore"
    Else
        tcSelect = "'' AS taglia, '' AS colore"
    End If

    ' MySQL 8 con ONLY_FULL_GROUP_BY rifiuta il vecchio GROUP BY id su ~76 colonne non aggregate (errore 1055, pagina in InternalError).
    ' Una riga completa per articolo, scelta con lo stesso criterio del catalogo (BuildCatalogRowRankSql in articoli.aspx.vb): utente e listino
    ' filtrano DENTRO la sottoquery, prima del rank; nessun MIN/MAX/ANY_VALUE su prezzi o giacenze; ordine esterno per id come col vecchio GROUP BY.
    Dim Sqlstring As String = "SELECT ks_w.* FROM (SELECT vsuperarticoli.id AS id, vsuperarticoli.Codice AS Codice, vsuperarticoli.Ean AS Ean, vsuperarticoli.Descrizione1 AS Descrizione1, vsuperarticoli.Descrizione2 AS Descrizione2, vsuperarticoli.DescrizioneLunga AS DescrizioneLunga, vsuperarticoli.UmId AS UmId, vsuperarticoli.Vetrina AS Vestrina, vsuperarticoli.MarcheId AS MarcheId, vsuperarticoli.MarcheDescrizione AS MarcheDescrizione, vsuperarticoli.Marche_img AS Marche_img, vsuperarticoli.MarcheOrdinamento AS MarcheOrdinamento, vsuperarticoli.SettoriId AS SettoriId, vsuperarticoli.SettoriDescrizione AS SettoriDescrizione, vsuperarticoli.SettoriOrdinamento AS SettoriOrdinamento, vsuperarticoli.CategorieId AS CategorieId, vsuperarticoli.CategorieDescrizione AS CategorieDescrizione, vsuperarticoli.CategorieOrdinamento AS CategorieOrdinamento, vsuperarticoli.TipologieId AS TipologieId, vsuperarticoli.TipologieDescrizione AS TipologieDescrizione, vsuperarticoli.TipologieOrdinamento AS TipologieOrdinamento, vsuperarticoli.GruppiId AS GruppiId, vsuperarticoli.GruppiDescrizione AS GruppiDescrizione, vsuperarticoli.GruppiOrdinamento AS GruppiOrdinamento, vsuperarticoli.SottoGruppiId AS SottoGruppiId, vsuperarticoli.SottogruppiDescrizione AS SottogruppiDescrizione, vsuperarticoli.SottogruppiOrdinamento AS SottogruppiOrdinamento, vsuperarticoli.ArticoliIva AS ArticoliId, vsuperarticoli.Peso AS Peso, vsuperarticoli.ArticoliPrezzoAcquisto AS ArticoliPrezzoAcquisto, vsuperarticoli.ListinoUfficiale AS ListinoUfficiale, vsuperarticoli.Img1 AS Img1, vsuperarticoli.Img2 AS Img2, vsuperarticoli.Img3 AS Img3, vsuperarticoli.Img4 AS Img4, vsuperarticoli.LinkProduttore AS LinkProduttore, vsuperarticoli.Brochure AS Brochure, vsuperarticoli.DataCreazione AS DataCreazione, vsuperarticoli.visite AS Visite, vsuperarticoli.Export AS Export, vsuperarticoli.Giacenza AS Giacenza, vsuperarticoli.InOrdine AS InOrdine, vsuperarticoli.Disponibilita AS Disponibilita, vsuperarticoli.Impegnata AS Impegnata, vsuperarticoli.ScortaMinima AS ScortaMinima, vsuperarticoli.ArticoliListiniId AS ArticoliListiniId, vsuperarticoli.NListino AS NListino, vsuperarticoli.PrezzoAcquisto AS PrezzoAcquisto, vsuperarticoli.Ricarico AS Ricarico, vsuperarticoli.sconto1 AS sconto1, vsuperarticoli.sconto2 AS sconto2, vsuperarticoli.iva AS iva, vsuperarticoli.Prezzo AS Prezzo, IF(@IvaUtente>0,((vsuperarticoli.Prezzo)*((@IvaUtente/100)+1)),vsuperarticoli.PrezzoIvato) AS PrezzoIvato, vsuperarticoli.SpedizioneGratis_Listini AS SpedizioneGratis_Listini, vsuperarticoli.SpedizioneGratis_Data_Inizio AS SpedizioneGratis_Data_Inizio, vsuperarticoli.SpedizioneGratis_Data_Fine AS SpedizioneGratis_Data_Fine, vsuperarticoli.OfferteID AS OfferteID, vsuperarticoli.OfferteDettagliId AS OfferteDettagliId, vsuperarticoli.OfferteDescrizione AS OfferteDescrizione, vsuperarticoli.OfferteImmagine AS OfferteImmagine, vsuperarticoli.OfferteDataInizio AS OfferteDataInizio, vsuperarticoli.OfferteDataFine AS OfferteDataFine, vsuperarticoli.OfferteDaListino AS OfferteDaListino, vsuperarticoli.OfferteAListino AS OfferteAListino, vsuperarticoli.OfferteQntMinima AS OfferteQntMinima, vsuperarticoli.OfferteMultipli AS OfferteMultipli, vsuperarticoli.OffertePrezzo AS OffertePrezzo, vsuperarticoli.InOfferta AS InOfferta, vsuperarticoli.PrezzoPromo AS PrezzoPromo, IF(@IvaUtente>0,((vsuperarticoli.PrezzoPromo)*((@IvaUtente/100)+1)),vsuperarticoli.PrezzoPromoIvato) AS PrezzoPromoIvato, wishlist.id_utente, " & tcSelect & ", varticoli_iva.valore as ValoreIva, COALESCE(ks_g.KsStockRows, 0) AS KsCanonicalStockRows, COALESCE(ks_g.KsStockNet, 0) AS KsCanonicalStockNet, COALESCE(ks_g.KsStockGiacenza, 0) AS KsCanonicalGiacenza, COALESCE(ks_g.KsStockImpegnata, 0) AS KsCanonicalImpegnata, COALESCE(ks_g.KsStockInOrdine, 0) AS KsCanonicalInOrdine, ROW_NUMBER() OVER (PARTITION BY vsuperarticoli.id ORDER BY CASE WHEN COALESCE(vsuperarticoli.TCid,0)>0 THEN 0 ELSE 1 END, COALESCE(vsuperarticoli.TCid,-1), COALESCE(vsuperarticoli.ArticoliListiniId,0), COALESCE(vsuperarticoli.OfferteDettagliId,0), wishlist.id_wishlist) AS WishlistRowRank FROM wishlist"

    Sqlstring = Sqlstring + " INNER JOIN vsuperarticoli ON (wishlist.id_articolo = vsuperarticoli.id)"

    If hasTc Then
        Sqlstring = Sqlstring + " LEFT OUTER JOIN articoli_tagliecolori ON wishlist." & tcidCol & " = articoli_tagliecolori.id"
        Sqlstring = Sqlstring + " LEFT OUTER JOIN taglie ON articoli_tagliecolori.tagliaid = taglie.id"
        Sqlstring = Sqlstring + " LEFT OUTER JOIN colori ON articoli_tagliecolori.coloreid = colori.id"
    End If

    Sqlstring = Sqlstring + " LEFT OUTER JOIN varticoli_iva ON varticoli_iva.ArticoliId = wishlist.id_articolo"
    ' WISHLIST-UNAVAILABLE-BUY-1A: il carrello compra solo TCId -1 dal magazzino 1 (OrderInventoryAvailabilityService); la giacenza
    ' della riga scelta dal rank puo essere una variante o un altro magazzino, quindi la riga canonica si legge a parte (indice unico
    ' idxTC: al massimo una riga; il conteggio resta per chiudere in sicurezza se mancasse o fosse doppia).
    ' WISHLIST-STOCK-DISPLAY-1A: dalla stessa riga anche giacenza, impegnata e in arrivo mostrati nella colonna della disponibilita.
    Dim stockJoin As String = " LEFT OUTER JOIN (SELECT ArticoliId, COUNT(*) AS KsStockRows, GREATEST(0, SUM(COALESCE(Giacenza,0)) - SUM(COALESCE(Impegnata,0))) AS KsStockNet, SUM(COALESCE(Giacenza,0)) AS KsStockGiacenza, SUM(COALESCE(Impegnata,0)) AS KsStockImpegnata, SUM(COALESCE(InOrdine,0)) AS KsStockInOrdine FROM articoli_giacenze WHERE MagazziniId = 1 AND TCId = -1 AND ArticoliId IN (SELECT id_articolo FROM wishlist WHERE id_utente=@id) GROUP BY ArticoliId) ks_g ON ks_g.ArticoliId = wishlist.id_articolo"
    ' TAGLIE-COLORI-SITO-1A: di un articolo con varianti contano le sue varianti (somma per i numeri mostrati, la migliore per dire se
    ' c'e qualcosa da scegliere), mai i pezzi rimasti sulla riga senza variante.
    If KeepStoreVariantChoice.Enabled(HttpContext.Current) Then
        stockJoin = " LEFT OUTER JOIN (SELECT g.ArticoliId, IF(MAX(g.TCId)>0, 1, COUNT(*)) AS KsStockRows, MAX(GREATEST(0, COALESCE(g.Giacenza,0) - COALESCE(g.Impegnata,0))) AS KsStockNet, SUM(COALESCE(g.Giacenza,0)) AS KsStockGiacenza, SUM(COALESCE(g.Impegnata,0)) AS KsStockImpegnata, SUM(COALESCE(g.InOrdine,0)) AS KsStockInOrdine FROM articoli_giacenze g LEFT JOIN articoli_tagliecolori gv ON gv.id = g.TCId AND gv.ArticoliId = g.ArticoliId WHERE g.MagazziniId = 1 AND g.ArticoliId IN (SELECT id_articolo FROM wishlist WHERE id_utente=@id) AND (gv.id IS NOT NULL OR (g.TCId = -1 AND NOT EXISTS (SELECT 1 FROM articoli_tagliecolori av WHERE av.ArticoliId = g.ArticoliId))) GROUP BY g.ArticoliId) ks_g ON ks_g.ArticoliId = wishlist.id_articolo"
    End If
    Sqlstring = Sqlstring + stockJoin
    Sqlstring = Sqlstring + " WHERE (wishlist.id_utente=@id) AND (vsuperarticoli.NListino=@listino)) ks_w WHERE ks_w.WishlistRowRank=1 ORDER BY ks_w.id"

    sdsArticoli.SelectParameters.Clear()
    sdsArticoli.SelectParameters.Add("@IvaUtente", ivaUtenteStr)
    sdsArticoli.SelectParameters.Add("@id", idUtenteStr)
    sdsArticoli.SelectParameters.Add("@listino", listinoStr)

    sdsArticoli.SelectCommand = Sqlstring
End Sub

    Public Sub SetSelectedIndex(ByVal dl As DataList, ByVal val As Integer)
        Dim i As Integer
        Dim Index As Integer = -1
        Dim hl As HyperLink

        dl.SelectedIndex = 0

        For i = 0 To dl.Items.Count - 1
            hl = dl.Items(i).FindControl("HyperLink1")

            If hl.TabIndex = val Then
                Index = i
                Me.Title = Me.Title & " > " & hl.Text
                'dl.SelectedIndex = Index
            End If
        Next

    End Sub

    Protected Sub sdsArticoli_Selected(ByVal sender As Object, ByVal e As System.Web.UI.WebControls.SqlDataSourceStatusEventArgs) Handles sdsArticoli.Selected
        _wishlistSelectedRows = Math.Max(0, e.AffectedRows)
    End Sub

    Protected Sub GridView1_PageIndexChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles GridView1.PageIndexChanged
        Session("Articoli_PageIndex") = Me.GridView1.PageIndex
    End Sub

    Protected Sub GridView1_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles GridView1.PreRender
        Me.lblLinee.Text = Me.GridView1.PageSize
        ' WISHLIST-MOBILE-CARDS-1A: intestazioni in un <thead> vero (prima stavano nel corpo), cosi le schede prendono solo le righe
        ' di dati; qui gira dopo ogni bind. Il pager resta in basso: in alto finirebbe nel corpo prima del thead.
        Me.GridView1.UseAccessibleHeader = True
        If Me.GridView1.HeaderRow IsNot Nothing Then Me.GridView1.HeaderRow.TableSection = TableRowSection.TableHeader

    End Sub

    Protected Sub ImageButton1_Click(ByVal sender As Object, ByVal e As System.Web.UI.ImageClickEventArgs)
        Dim btn As ImageButton = TryCast(sender, ImageButton)
        Dim row As GridViewRow = Nothing
        If btn IsNot Nothing Then
            row = TryCast(btn.NamingContainer, GridViewRow)
        End If
        If row Is Nothing Then
            Exit Sub
        End If

        Dim ID As Label = TryCast(row.FindControl("lblID"), Label)
        Dim Qta As TextBox = TryCast(row.FindControl("tbQuantita"), TextBox)
        If ID Is Nothing OrElse Qta Is Nothing Then
            Exit Sub
        End If

        Dim articleId As Integer = 0
        If Not Integer.TryParse(ID.Text, articleId) OrElse articleId <= 0 Then Exit Sub
        Dim quantity As Integer = 0
        If Not TryParseWishlistQuantity(Qta.Text, quantity) Then ShowWishlistFeedback(InvalidQuantityMessage) : Return
        Dim outcome As WishlistCartOutcome =
            ExecuteWishlistCartMutation(articleId, quantity, "wishlist:single:" & articleId.ToString(CultureInfo.InvariantCulture))
        If outcome = WishlistCartOutcome.Added Then
            Response.Redirect(Request.RawUrl, False)
            Context.ApplicationInstance.CompleteRequest()
        Else
            If outcome = WishlistCartOutcome.Unconfirmed Then _wishlistKeepPostedState = False
            ShowWishlistFeedback(WishlistOutcomeMessage(outcome, False))
        End If

    End Sub

    ' WISHLIST-UNAVAILABLE-BUY-1A: il carrello vende pezzi interi (cart_add.aspx.vb TryParseQuantity); il servizio accetta decimali e
    ' NumberStyles.Number in it-IT leggeva "1.5" come 15, quindi qui solo cifre, da 1 a 9999.
    Private Shared Function TryParseWishlistQuantity(ByVal rawValue As String, ByRef quantity As Integer) As Boolean
        quantity = 0
        Return Integer.TryParse(Convert.ToString(rawValue).Trim(), NumberStyles.None, CultureInfo.InvariantCulture, quantity) AndAlso
               quantity >= 1 AndAlso quantity <= 9999
    End Function

    ' WISHLIST-STOCK-DISPLAY-1A: la colonna della disponibilita usa lo stesso blocco del resto del sito (AvailabilityDisplayHelper:
    ' Disponibili / Impegnati / In arrivo e stato, numeri solo per DispoTipo 2) con la riga canonica che decide il pulsante. Senza una
    ' sola riga canonica nessuna metrica inventata: modo a parole con quantita zero, cioe "Non disponibile".
    ' CATALOG-AVAILABILITY-THRESHOLD-1A: soglia "Pochi pezzi" solo dell'azienda (0D = DispoMinima dalla sessione), mai ScortaMinima.
    Protected Shared Function WishlistAvailabilityHtml(ByVal dataItem As Object) As String
        Dim ctx As HttpContext = HttpContext.Current
        If dataItem Is Nothing Then Return AvailabilityDisplayHelper.BuildFromValuesExplicit(0D, 0D, 0D, 0D, 0D, 1).Html
        Dim rows As Long = 0
        Dim stock As Decimal = 0D
        Dim committed As Decimal = 0D
        Dim incoming As Decimal = 0D
        Try
            rows = Convert.ToInt64(DataBinder.Eval(dataItem, "KsCanonicalStockRows"), CultureInfo.InvariantCulture)
            stock = Convert.ToDecimal(DataBinder.Eval(dataItem, "KsCanonicalGiacenza"), CultureInfo.InvariantCulture)
            committed = Convert.ToDecimal(DataBinder.Eval(dataItem, "KsCanonicalImpegnata"), CultureInfo.InvariantCulture)
            incoming = Convert.ToDecimal(DataBinder.Eval(dataItem, "KsCanonicalInOrdine"), CultureInfo.InvariantCulture)
        Catch
            rows = 0
        End Try
        If rows <> 1 Then Return AvailabilityDisplayHelper.BuildFromValuesExplicit(0D, 0D, 0D, 0D, 0D, 1).Html
        Return AvailabilityDisplayHelper.BuildFromValues(stock, 0D, committed, incoming, 0D, ctx).Html
    End Function

    ' WISHLIST-UNAVAILABLE-BUY-1A: stessa regola del carrello: una sola riga canonica (magazzino 1, TCId -1) e almeno 1 pezzo netto.
    Private Shared Function IsWishlistRowPurchasable(ByVal dataItem As Object) As Boolean
        If dataItem Is Nothing Then Return False
        Dim rows As Long = 0
        Dim net As Decimal = 0D
        Try
            rows = Convert.ToInt64(DataBinder.Eval(dataItem, "KsCanonicalStockRows"), CultureInfo.InvariantCulture)
            net = Convert.ToDecimal(DataBinder.Eval(dataItem, "KsCanonicalStockNet"), CultureInfo.InvariantCulture)
        Catch
            Return False
        End Try
        Return rows = 1 AndAlso net >= 1D
    End Function

    ' WISHLIST-UNAVAILABLE-BUY-1A: riga non acquistabile spenta, con il motivo scritto (il tooltip non si vede sul telefono).
    ' Il carrello resta la guardia: un clic da una pagina vecchia riceve il messaggio di disponibilita.
    Protected Sub GridView1_RowDataBound(ByVal sender As Object, ByVal e As GridViewRowEventArgs) Handles GridView1.RowDataBound
        If e.Row.RowType <> DataControlRowType.DataRow Then Return
        Dim buy As ImageButton = TryCast(e.Row.FindControl("ImageButton1"), ImageButton)
        Dim pick As CheckBox = TryCast(e.Row.FindControl("CheckBox_SelezioneMultipla"), CheckBox)
        Dim qty As TextBox = TryCast(e.Row.FindControl("tbQuantita"), TextBox)
        Dim unavailable As Label = TryCast(e.Row.FindControl("lblWishlistUnavailable"), Label)
        Dim remove As LinkButton = TryCast(e.Row.FindControl("BT_Rimuovi_wishlist"), LinkButton)
        ' WISHLIST-MOBILE-CARDS-1A: ogni controllo dice di quale articolo e (prima gli stessi nomi su ogni riga). Controlli server:
        ' codificano da soli gli attributi; la casella sull'input (InputAttributes), non sullo span che la avvolge.
        Dim name As String = WishlistRowName(e.Row.DataItem)
        If remove IsNot Nothing Then remove.Attributes("aria-label") = "Rimuovi " & name & " dalla wishlist"
        If qty IsNot Nothing Then qty.Attributes("aria-label") = "Quantità di " & name
        If pick IsNot Nothing Then pick.InputAttributes("aria-label") = "Seleziona " & name
        If buy IsNot Nothing Then buy.AlternateText = "Aggiungi " & name & " al carrello"
        ' TAGLIE-COLORI-SITO-1A: con le varianti si va alla scheda a scegliere; niente acquisto diretto ne selezione multipla.
        Dim articleId As Integer = UiData.Int(e.Row.DataItem, "id")
        Dim choose As HyperLink = TryCast(e.Row.FindControl("lnkWishlistChoose"), HyperLink)
        If choose IsNot Nothing AndAlso KeepStoreVariantChoice.Required(articleId) AndAlso IsWishlistRowPurchasable(e.Row.DataItem) Then
            choose.Visible = True
            choose.NavigateUrl = KeepStoreVariantChoice.ProductUrl(articleId)
            choose.Attributes("aria-label") = KeepStoreVariantChoice.ChooseText & ": " & name
            If buy IsNot Nothing Then buy.Visible = False
            If pick IsNot Nothing Then pick.Enabled = False
            If qty IsNot Nothing Then qty.Enabled = False
            Return
        End If
        If IsWishlistRowPurchasable(e.Row.DataItem) Then
            RestoreWishlistPostedState(e.Row.DataItem, qty, pick)
            Return
        End If
        If buy IsNot Nothing Then
            buy.Enabled = False
            buy.ToolTip = "Non disponibile"
            buy.AlternateText = name & " non disponibile"
        End If
        If pick IsNot Nothing Then pick.Enabled = False
        If qty IsNot Nothing Then qty.Enabled = False
        If unavailable IsNot Nothing Then unavailable.Visible = True
    End Sub

    ' Nome intero dell'articolo per i nomi dei controlli della riga (spazi compressi); senza descrizione "articolo".
    Private Shared Function WishlistRowName(ByVal dataItem As Object) As String
        Dim name As String = String.Empty
        Try
            name = Convert.ToString(DataBinder.Eval(dataItem, "Descrizione1"))
        Catch
            name = String.Empty
        End Try
        name = System.Text.RegularExpressions.Regex.Replace(If(name, String.Empty), "\s+", " ").Trim()
        If name.Length = 0 Then Return "articolo"
        Return name
    End Function

    ' Prezzo della scheda: lo stesso che il carrello applichera a un pezzo (vedi App_Code/KeepStoreWishlistPriceDisplay.vb).
    Protected Function WishlistPriceHtml(ByVal dataItem As Object) As String
        Return WishlistPriceDisplay.PriceHtml(UiData.Int(dataItem, "id"))
    End Function

    Protected Sub Selezione_Multipla_Click(ByVal sender As Object, ByVal e As System.EventArgs)
        Dim i As Integer = 0
        Dim temp_check As CheckBox
        Dim batchItems As New List(Of CartStandardBatchMutationRequest)()
        Dim selectedCount As Integer = 0
        Dim invalidSelection As Boolean = False

        For i = 0 To Me.GridView1.Rows.Count - 1
            temp_check = CType(Me.GridView1.Rows(i).FindControl("CheckBox_SelezioneMultipla"), CheckBox)
            If temp_check.Checked = True Then
                selectedCount += 1
                Dim Qta As TextBox
                Dim ID As Label

                ID = Me.GridView1.Rows(i).FindControl("lblID")
                Qta = Me.GridView1.Rows(i).FindControl("tbQuantita")

                Dim articleId As Integer = 0
                Dim quantity As Integer = 0
                If Integer.TryParse(ID.Text, articleId) AndAlso articleId > 0 AndAlso
                   TryParseWishlistQuantity(Qta.Text, quantity) Then
                    batchItems.Add(New CartStandardBatchMutationRequest With {
                        .ArticleId = articleId,
                        .RequestedTCId = -1,
                        .QuantityDelta = quantity
                    })
                Else
                    invalidSelection = True
                End If
            End If
        Next

        If selectedCount = 0 Then
            ShowWishlistFeedback("Seleziona almeno un prodotto prima di aggiungerlo al carrello.")
            Return
        End If
        If invalidSelection Then
            ShowWishlistFeedback(InvalidQuantityMessage)
            Return
        End If
        If selectedCount > CartMutationIdempotencyService.MaxStandardBatchItems Then
            ShowWishlistFeedback("La selezione contiene dati non validi o troppi prodotti.")
            Return
        End If

        Dim outcome As WishlistCartOutcome = ExecuteWishlistCartBatch(batchItems)
        If outcome = WishlistCartOutcome.Added Then
            Response.Redirect(Request.RawUrl, False)
            Context.ApplicationInstance.CompleteRequest()
        Else
            If outcome = WishlistCartOutcome.Unconfirmed Then _wishlistKeepPostedState = False
            ShowWishlistFeedback(WishlistOutcomeMessage(outcome, True))
        End If
    End Sub

    ' WISHLIST-UNAVAILABLE-BUY-1A: esito dell'aggiunta. Rifiuto certo solo dopo un rollback confermato del servizio (Commercial o
    ' StockInsufficient, come cart_add.aspx.vb); ogni altro caso e "non confermato": l'intento resta indeterminato e non si invita
    ' a riprovare alla cieca, perche il primo invio potrebbe essere gia nel carrello.
    Private Enum WishlistCartOutcome
        Added
        StockInsufficient
        Rejected
        InvalidSelection
        Unconfirmed
    End Enum

    Private Const InvalidQuantityMessage As String = "Quantità non valida: indica un numero intero di pezzi da 1 a 9999."
    Private Const UnconfirmedMessage As String = "Non è stato possibile confermare l'aggiornamento. Controlla il carrello prima di riprovare."

    Private Shared Function WishlistOutcomeMessage(ByVal outcome As WishlistCartOutcome, ByVal batch As Boolean) As String
        Select Case outcome
            Case WishlistCartOutcome.StockInsufficient
                Return If(batch, "Disponibilità insufficiente per la quantità richiesta. I prodotti selezionati non sono stati aggiunti.",
                                 "Disponibilità insufficiente per la quantità richiesta. Il prodotto non è stato aggiunto al carrello.")
            Case WishlistCartOutcome.Rejected
                Return If(batch, "I prodotti selezionati non sono stati aggiunti. Verifica disponibilità e prezzo.",
                                 "Il prodotto non è stato aggiunto al carrello. Verifica disponibilità e prezzo.")
            Case WishlistCartOutcome.InvalidSelection
                Return "La selezione contiene dati non validi o troppi prodotti."
            Case Else
                Return UnconfirmedMessage
        End Select
    End Function

    Private Shared Function ResolveWishlistFailure(ByVal requestId As String,
                                                   ByVal failureKind As CartMutationFailureKind,
                                                   ByVal confirmedAbort As Boolean) As WishlistCartOutcome
        If confirmedAbort AndAlso
           (failureKind = CartMutationFailureKind.Commercial OrElse failureKind = CartMutationFailureKind.StockInsufficient) Then
            CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)
            Return If(failureKind = CartMutationFailureKind.StockInsufficient, WishlistCartOutcome.StockInsufficient, WishlistCartOutcome.Rejected)
        End If
        CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)
        Return WishlistCartOutcome.Unconfirmed
    End Function

    Private Sub ShowWishlistFeedback(ByVal message As String)
        Dim feedback As New CustomValidator() With {
            .ID = "cvWishlistBatchFeedback",
            .IsValid = False,
            .ErrorMessage = message,
            .Text = message,
            .Display = ValidatorDisplay.Dynamic,
            .CssClass = "ks-cart-message ks-cart-message-warning"
        }
        ' WISHLIST-UNAVAILABLE-BUY-1A: annunciato dai lettori di schermo appena compare.
        feedback.Attributes("role") = "alert"
        ' WISHLIST-FORM-STATE-1A: nel segnaposto sopra la tabella (che si nasconde con 0 righe) e pagina in alto, non allo scroll del clic: sul telefono il
        ' messaggio restava sopra la finestra.
        Me.phFeedback.Controls.Add(feedback)
        Me.MaintainScrollPositionOnPostBack = False
    End Sub

    Protected Sub BT_Rimuovi_wishlist_Click(ByVal sender As Object, ByVal e As System.EventArgs)
        If Not IsPostRequest() Then
            RejectNonPost()
            Exit Sub
        End If

        Dim utentiId As Integer = KeepStoreSecurity.SqlCleanInt(Session.Item("UtentiID"))
        Dim articoloId As Integer = 0
        If sender IsNot Nothing AndAlso TypeOf sender Is Control Then
            Dim ArticoloIdCtrl As Label = CType(CType(sender, Control).NamingContainer.FindControl("label_idArticolo"), Label)
            If ArticoloIdCtrl IsNot Nothing Then
                articoloId = KeepStoreSecurity.SqlCleanInt(ArticoloIdCtrl.Text)
            End If
        End If
        If utentiId <= 0 OrElse articoloId <= 0 Then
            Exit Sub
        End If

        Dim conn As New MySqlConnection
        conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        Try
        conn.Open()

        Dim cmd As New MySqlCommand



        'Inserisco articolo
        cmd.Connection = conn
        cmd.CommandType = CommandType.StoredProcedure
        cmd.CommandText = "RemoveElement_Wishlist"

        cmd.Parameters.Add("?pIdUtente", MySqlDbType.Int32).Value = utentiId
        cmd.Parameters.Add("?pIdArticolo", MySqlDbType.Int32).Value = articoloId
        cmd.ExecuteNonQuery()

        cmd.Parameters.Clear()
        cmd.Dispose()
        Finally
            conn.Close()
            conn.Dispose()
        End Try
    End Sub


    Protected Sub LB_cancella_tutta_wishlist_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles LB_cancella_tutta_wishlist.Click
        If Not IsPostRequest() Then
            RejectNonPost()
            Exit Sub
        End If

        Dim utentiId As Integer = KeepStoreSecurity.SqlCleanInt(Session.Item("UtentiID"))
        If utentiId <= 0 Then
            Exit Sub
        End If
        Dim conn As New MySqlConnection
        conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        Try
        conn.Open()

        Dim cmd As New MySqlCommand

        'Inserisco articolo
        cmd.Connection = conn
        cmd.CommandType = CommandType.StoredProcedure
        cmd.CommandText = "RemoveElement_All_Wishlist"

        cmd.Parameters.Add("?pIdUtente", MySqlDbType.Int32).Value = utentiId
        cmd.ExecuteNonQuery()

        cmd.Parameters.Clear()
        cmd.Dispose()
        Finally
            conn.Close()
            conn.Dispose()
        End Try
    End Sub

    ' STEP 5 - State change only via POST (anti-CSRF + hardening)
    Private Function IsPostRequest() As Boolean
        Return String.Equals(Request.HttpMethod, "POST", StringComparison.OrdinalIgnoreCase)
    End Function

    Private Sub RejectNonPost()
        Response.StatusCode = 405
        Response.StatusDescription = "Method Not Allowed"
        Response.AddHeader("Allow", "POST")
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    Private Function ExecuteWishlistCartMutation(ByVal articleId As Integer,
                                                 ByVal quantity As Decimal,
                                                 ByVal slotName As String) As WishlistCartOutcome
        Dim payload As String = CartMutationIdempotencyService.BuildStandardPayload(articleId, -1, quantity)
        Dim requestId As String = CartMutationIdempotencyService.GetOrCreateProgressiveRequestId(
            HttpContext.Current, slotName, "wishlist-add", payload)
        Dim decision As CartMutationIntentDecision = CartMutationIdempotencyService.RegisterIntent(
            HttpContext.Current, requestId, "wishlist-add", payload)
        If decision = CartMutationIntentDecision.Completed Then Return WishlistCartOutcome.Added
        If decision <> CartMutationIntentDecision.Accepted AndAlso decision <> CartMutationIntentDecision.Pending Then Return WishlistCartOutcome.Unconfirmed
        decision = CartMutationIdempotencyService.BeginIntent(HttpContext.Current, requestId, "wishlist-add", payload)
        If decision = CartMutationIntentDecision.Completed Then Return WishlistCartOutcome.Added
        If decision <> CartMutationIntentDecision.Accepted Then Return WishlistCartOutcome.Unconfirmed

        Dim result As CartStandardMutationResult = Nothing
        Try
            result = CartMutationService.AddStandardProductForCurrentOwner(HttpContext.Current, articleId, -1, quantity)
        Catch ex As Exception
            CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)
            Try
                KeepStoreLog.Error("wishlist.aspx", "Errore aggiunta al carrello dalla wishlist.", ex, HttpContext.Current)
            Catch
                System.Diagnostics.Trace.TraceError("Wishlist cart mutation logging failed.")
            End Try
            Return WishlistCartOutcome.Unconfirmed
        End Try
        If result IsNot Nothing AndAlso result.Succeeded AndAlso result.FailureKind = CartMutationFailureKind.None AndAlso
           result.ArticleId = articleId Then
            CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)
            Return WishlistCartOutcome.Added
        End If
        Return ResolveWishlistFailure(requestId, If(result Is Nothing, CartMutationFailureKind.Indeterminate, result.FailureKind),
                                      result IsNot Nothing AndAlso Not result.Succeeded)
    End Function

    Private Function ExecuteWishlistCartBatch(
        ByVal items As IList(Of CartStandardBatchMutationRequest)) As WishlistCartOutcome

        Dim normalized As List(Of CartStandardBatchMutationRequest) = Nothing
        Dim payload As String = String.Empty
        If Not CartMutationIdempotencyService.TryNormalizeStandardBatchItems(
            items, CartMutationIdempotencyService.MaxStandardBatchItems, normalized, payload) Then Return WishlistCartOutcome.InvalidSelection

        Dim requestId As String = CartMutationIdempotencyService.GetOrCreateProgressiveRequestId(
            HttpContext.Current, "wishlist:multi", "wishlist-add-batch", payload)
        Dim decision As CartMutationIntentDecision = CartMutationIdempotencyService.RegisterIntent(
            HttpContext.Current, requestId, "wishlist-add-batch", payload)
        If decision = CartMutationIntentDecision.Completed Then Return WishlistCartOutcome.Added
        If decision <> CartMutationIntentDecision.Accepted AndAlso decision <> CartMutationIntentDecision.Pending Then Return WishlistCartOutcome.Unconfirmed

        decision = CartMutationIdempotencyService.BeginIntent(
            HttpContext.Current, requestId, "wishlist-add-batch", payload)
        If decision = CartMutationIntentDecision.Completed Then Return WishlistCartOutcome.Added
        If decision <> CartMutationIntentDecision.Accepted Then Return WishlistCartOutcome.Unconfirmed

        Dim result As CartStandardBatchMutationResult = Nothing
        Try
            result = CartMutationService.AddStandardProductsBatchForCurrentOwner(HttpContext.Current, items)
        Catch ex As Exception
            CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)
            Try
                KeepStoreLog.Error("wishlist.aspx", "Errore aggiunta multipla al carrello dalla wishlist.", ex, HttpContext.Current)
            Catch
                System.Diagnostics.Trace.TraceError("Wishlist cart batch logging failed.")
            End Try
            Return WishlistCartOutcome.Unconfirmed
        End Try
        If result IsNot Nothing AndAlso result.Succeeded AndAlso result.Items IsNot Nothing AndAlso result.Items.Count > 0 Then
            CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)
            Return WishlistCartOutcome.Added
        End If
        ' Come il catalogo (CATALOG-MULTISELECT-KEEP-1A): rifiuto certo solo senza righe applicate.
        Return ResolveWishlistFailure(requestId, If(result Is Nothing, CartMutationFailureKind.Indeterminate, result.FailureKind),
                                      result IsNot Nothing AndAlso Not result.Succeeded AndAlso result.Items IsNot Nothing AndAlso result.Items.Count = 0)
    End Function

End Class
