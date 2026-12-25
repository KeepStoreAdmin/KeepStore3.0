Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions

' META-PIXEL-1A (primo taglio). Pixel di Meta per azienda, SOLO con il consenso del visitatore (KeepStoreConsent) e SOLO con l'interruttore acceso. Funzioni pure e testabili:
' interruttore, pagine, contratto dell'ID e snippet. L'ID per azienda e in KeepStoreMetaPixelData.vb; chi decide e Page.master.vb nel Render.
' Primo taglio: solo PageView su HOME, catalogo e scheda prodotto. Nessun dato personale: niente accesso avanzato, niente raccolta automatica (autoConfig falso PRIMA di init:
' la newsletter e su ogni pagina e Meta altrimenti leggerebbe i campi), niente noscript (manderebbe la visita senza consenso).
Public NotInheritable Class KeepStoreMetaPixel
    Private Sub New()
    End Sub

    Public Const EnabledSettingName As String = "KeepStore.MetaPixel.Enabled"
    Private Const ProductPage As String = "~/articolo.aspx"

    ' Solo HOME, catalogo/ricerca e scheda prodotto: mai il carrello, il checkout, il login, le pagine con segreti nell'indirizzo, l'account, i documenti.
    Private Shared ReadOnly PixelPages As String() = New String() {"~/default.aspx", "~/articoli.aspx", ProductPage}
    ' Da 10 a 17 cifre ASCII senza zero iniziale; \z perche $ accetta un a-capo finale.
    Private Shared ReadOnly PixelIdRegex As New Regex("^[1-9][0-9]{9,16}\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)

    Public Shared Function IsEnabledText(ByVal text As String) As Boolean
        Return text IsNot Nothing AndAlso String.Equals(text.Trim(), "true", StringComparison.OrdinalIgnoreCase)
    End Function

    Public Shared Function IsEnabled() As Boolean
        Try
            Return IsEnabledText(Convert.ToString(ConfigurationManager.AppSettings(EnabledSettingName), CultureInfo.InvariantCulture))
        Catch
            Return False
        End Try
    End Function

    Public Shared Function IsPixelPage(ByVal appRelativeVirtualPath As String) As Boolean
        If appRelativeVirtualPath Is Nothing Then Return False
        For Each page As String In PixelPages
            If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return True
        Next
        Return False
    End Function

    ' L'ID in forma canonica oppure stringa vuota. Si emette sempre come TESTO tra apici (un ID lungo non deve passare da un numero JavaScript).
    Public Shared Function ParsePixelId(ByVal text As String) As String
        If text Is Nothing OrElse Not PixelIdRegex.IsMatch(text) Then Return String.Empty
        Return text
    End Function

    ' Dalle righe (id azienda, testo di facebook_pixel_id): solo un id che compare su UNA sola riga (la chiave di aziende e (id, IvaTipo)) e con un ID valido (spazi ai lati tolti).
    Public Shared Function PickPixelIds(ByVal rows As IList(Of KeyValuePair(Of Integer, String))) As Dictionary(Of Integer, String)
        Dim result As New Dictionary(Of Integer, String)()
        If rows Is Nothing Then Return result
        Dim counts As New Dictionary(Of Integer, Integer)()
        For Each row As KeyValuePair(Of Integer, String) In rows
            Dim n As Integer = 0
            counts.TryGetValue(row.Key, n)
            counts(row.Key) = n + 1
        Next
        For Each row As KeyValuePair(Of Integer, String) In rows
            If row.Key <= 0 OrElse counts(row.Key) <> 1 Then Continue For
            Dim parsed As String = ParsePixelId(If(row.Value, String.Empty).Trim())
            If parsed.Length > 0 Then result(row.Key) = parsed
        Next
        Return result
    End Function

    ' Lo snippet base di Meta (caricamento asincrono di fbevents.js) con autoConfig falso, init e PageView; stringa vuota se l'ID non e valido.
    Public Shared Function BuildPixelScript(ByVal pixelId As String) As String
        Return BuildPixelScript(pixelId, String.Empty)
    End Function

    ' Come sopra, con in coda gli eventi gia costruiti da questa classe (oggi solo ViewContent): una chiamata che non comincia come ViewContent non entra mai nello snippet.
    Public Shared Function BuildPixelScript(ByVal pixelId As String, ByVal extraCalls As String) As String
        If String.IsNullOrEmpty(pixelId) OrElse ParsePixelId(pixelId) <> pixelId Then Return String.Empty
        Dim sb As New StringBuilder()
        sb.AppendLine("<script>")
        sb.AppendLine("!function(f,b,e,v,n,t,s){if(f.fbq)return;n=f.fbq=function(){n.callMethod?n.callMethod.apply(n,arguments):n.queue.push(arguments)};if(!f._fbq)f._fbq=n;n.push=n;n.loaded=!0;n.version='2.0';n.queue=[];t=b.createElement(e);t.async=!0;t.src=v;s=b.getElementsByTagName(e)[0];s.parentNode.insertBefore(t,s)}(window,document,'script','https://connect.facebook.net/en_US/fbevents.js');")
        sb.AppendLine("fbq('set','autoConfig',false,'" & pixelId & "');")
        sb.AppendLine("fbq('init','" & pixelId & "');")
        sb.AppendLine("fbq('track','PageView');")
        If Not String.IsNullOrEmpty(extraCalls) AndAlso extraCalls.StartsWith(ViewContentPrefix, StringComparison.Ordinal) Then sb.AppendLine(extraCalls)
        sb.AppendLine("</script>")
        Return sb.ToString()
    End Function

    ' META-PIXEL-1B. ViewContent sulla scheda prodotto: id dell'ARTICOLO (come il feed) e prezzo lordo PUBBLICO (anonimo, listino predefinito, un pezzo), mai il prezzo del cliente.
    ' Il prezzo si arrotonda ai centesimi (mezzo centesimo verso l'alto) PRIMA di controllare i limiti: 0 < prezzo < 1.000.000. Formato con punto e due decimali, cultura invariante, numero senza apici.
    Public Const ViewContentItemsKey As String = "KeepStore:MetaPixel:ViewContent"
    Private Const ViewContentPrefix As String = "fbq('track','ViewContent',{"
    Private Const ViewContentMaxExclusive As Decimal = 1000000D

    Public NotInheritable Class ViewContentData
        Public ReadOnly ArticleId As Integer
        Public ReadOnly GrossPrice As Decimal
        Public Sub New(ByVal articleId As Integer, ByVal grossPrice As Decimal)
            Me.ArticleId = articleId
            Me.GrossPrice = grossPrice
        End Sub
    End Class

    Public Shared Function BuildViewContentCall(ByVal articleId As Integer, ByVal grossPrice As Decimal) As String
        If articleId <= 0 Then Return String.Empty
        Dim rounded As Decimal = Math.Round(grossPrice, 2, MidpointRounding.AwayFromZero)
        If rounded <= 0D OrElse rounded >= ViewContentMaxExclusive Then Return String.Empty
        Return ViewContentPrefix & "content_ids:['" & articleId.ToString(CultureInfo.InvariantCulture) & "'],content_type:'product',value:" & rounded.ToString("0.00", CultureInfo.InvariantCulture) & ",currency:'EUR'});"
    End Function

    ' Deposito (dalla pagina) solo con id e prezzo validi: altrimenti non si deposita nulla.
    Public Shared Sub DepositViewContent(ByVal items As System.Collections.IDictionary, ByVal articleId As Integer, ByVal grossPrice As Decimal)
        If items Is Nothing Then Return
        If BuildViewContentCall(articleId, grossPrice).Length = 0 Then Return
        items(ViewContentItemsKey) = New ViewContentData(articleId, grossPrice)
    End Sub

    ' SITE-HIDDEN-PRICES-1A: azienda con i prezzi visibili solo dopo l'accesso: l'evento dice quale articolo e stato visto, mai il prezzo (0 = prezzo riservato).
    Public Shared Sub DepositViewContentWithoutPrice(ByVal items As System.Collections.IDictionary, ByVal articleId As Integer)
        If items Is Nothing OrElse articleId <= 0 Then Return
        items(ViewContentItemsKey) = New ViewContentData(articleId, 0D)
    End Sub

    Public Shared Function BuildViewContentCallWithoutPrice(ByVal articleId As Integer) As String
        If articleId <= 0 Then Return String.Empty
        Return ViewContentPrefix & "content_ids:['" & articleId.ToString(CultureInfo.InvariantCulture) & "'],content_type:'product'});"
    End Function

    ' Lettura (dal master): solo sulla scheda prodotto e solo un deposito del nostro tipo; altrimenti stringa vuota.
    Public Shared Function TakeViewContentCall(ByVal items As System.Collections.IDictionary, ByVal appRelativeVirtualPath As String) As String
        If items Is Nothing OrElse appRelativeVirtualPath Is Nothing Then Return String.Empty
        If Not String.Equals(appRelativeVirtualPath, ProductPage, StringComparison.OrdinalIgnoreCase) Then Return String.Empty
        Dim data As ViewContentData = TryCast(items(ViewContentItemsKey), ViewContentData)
        If data Is Nothing Then Return String.Empty
        If data.GrossPrice = 0D Then Return BuildViewContentCallWithoutPrice(data.ArticleId)
        Return BuildViewContentCall(data.ArticleId, data.GrossPrice)
    End Function

    ' META-PIXEL-1C. Purchase sulla ricevuta dell'ordine (ordine.aspx?c=... e documentidettaglio.aspx), SOLO con il consenso, l'interruttore e il pixel dell'azienda del documento.
    ' La pagina d'ordine deposita i DATI (id documento, azienda, utente, totale del database, id articolo) in Context.Items; li legge e li consuma il solo Page.master.
    ' Le pagine d'ordine NON sono pagine del PageView (l'indirizzo porta il token di conferma o l'id del documento): lo snippet ha solo init e Purchase.
    ' Un ordine (tipo 4) offline conta alla ricevuta; un ordine online solo con Pagato=1 (mai da payreturn, che il cliente puo scrivere).
    Public Const PurchaseItemsKey As String = "KeepStore:MetaPixel:Purchase"
    Public Const OrderDocumentType As Integer = 4
    Private Const PurchasePrefix As String = "fbq('track','Purchase',{"
    Private Const MaxPurchaseArticles As Integer = 50
    Private Shared ReadOnly PurchasePages As String() = New String() {"~/ordine.aspx", "~/documentidettaglio.aspx"}

    Public NotInheritable Class PurchaseData
        Public ReadOnly DocumentId As Integer
        Public ReadOnly CompanyId As Integer
        Public ReadOnly UtentiId As Long
        Public ReadOnly Total As Decimal
        Public ReadOnly ArticleIds As IList(Of Integer)
        Public Sub New(ByVal documentId As Integer, ByVal companyId As Integer, ByVal utentiId As Long, ByVal total As Decimal, ByVal articleIds As IList(Of Integer))
            Me.DocumentId = documentId
            Me.CompanyId = companyId
            Me.UtentiId = utentiId
            Me.Total = total
            Me.ArticleIds = articleIds
        End Sub
    End Class

    Public Shared Function IsPurchasePage(ByVal appRelativeVirtualPath As String) As Boolean
        If appRelativeVirtualPath Is Nothing Then Return False
        For Each page As String In PurchasePages
            If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return True
        Next
        Return False
    End Function

    Public Shared Function IsPurchaseAllowed(ByVal documentType As Integer, ByVal paymentOnline As Boolean, ByVal paid As Boolean) As Boolean
        If documentType <> OrderDocumentType Then Return False
        Return (Not paymentOnline) OrElse paid
    End Function

    ' Id articolo (come il feed): distinti, positivi, nell'ordine di arrivo, al massimo 50.
    Private Shared Function CleanArticleIds(ByVal articleIds As IList(Of Integer)) As List(Of Integer)
        Dim result As New List(Of Integer)()
        If articleIds Is Nothing Then Return result
        For Each id As Integer In articleIds
            If id > 0 AndAlso Not result.Contains(id) Then
                result.Add(id)
                If result.Count >= MaxPurchaseArticles Then Exit For
            End If
        Next
        Return result
    End Function

    ' META-CAPI-1B: valore (testo con il punto, due decimali) e id articolo di un Purchase, UNA sola regola per browser e server. False = nessun evento.
    Public Shared Function TryGetPurchaseValues(ByVal total As Decimal, ByVal articleIds As IList(Of Integer), ByRef valueText As String, ByRef ids As List(Of Integer)) As Boolean
        valueText = String.Empty
        ids = New List(Of Integer)()
        Dim rounded As Decimal = Math.Round(total, 2, MidpointRounding.AwayFromZero)
        If rounded <= 0D OrElse rounded >= ViewContentMaxExclusive Then Return False
        valueText = rounded.ToString("0.00", CultureInfo.InvariantCulture)
        ids = CleanArticleIds(articleIds)
        Return True
    End Function

    ' Il totale e quello del DATABASE (documentipie.TotaleDocumento), arrotondato ai centesimi (mezzo centesimo verso l'alto) PRIMA delle soglie 0 < totale < 1.000.000.
    ' eventID = id del documento (lo stesso dell'evento inviato dal server: deduplicazione di Meta). Nessun dato personale.
    Public Shared Function BuildPurchaseCall(ByVal documentId As Integer, ByVal total As Decimal, ByVal articleIds As IList(Of Integer)) As String
        If documentId <= 0 Then Return String.Empty
        Dim valueText As String = Nothing
        Dim ids As List(Of Integer) = Nothing
        If Not TryGetPurchaseValues(total, articleIds, valueText, ids) Then Return String.Empty
        Dim sb As New StringBuilder(PurchasePrefix)
        If ids.Count > 0 Then
            sb.Append("content_ids:[")
            For i As Integer = 0 To ids.Count - 1
                If i > 0 Then sb.Append(",")
                sb.Append("'").Append(ids(i).ToString(CultureInfo.InvariantCulture)).Append("'")
            Next
            sb.Append("],content_type:'product',")
        End If
        sb.Append("value:").Append(valueText).Append(",currency:'EUR'},{eventID:'").Append(documentId.ToString(CultureInfo.InvariantCulture)).Append("'});")
        Return sb.ToString()
    End Function

    Public Shared Sub DepositPurchase(ByVal items As System.Collections.IDictionary, ByVal data As PurchaseData)
        If items Is Nothing OrElse data Is Nothing OrElse data.CompanyId <= 0 Then Return
        If BuildPurchaseCall(data.DocumentId, data.Total, data.ArticleIds).Length = 0 Then Return
        items(PurchaseItemsKey) = data
    End Sub

    Public Shared Function TakePurchase(ByVal items As System.Collections.IDictionary, ByVal appRelativeVirtualPath As String) As PurchaseData
        If items Is Nothing OrElse Not IsPurchasePage(appRelativeVirtualPath) Then Return Nothing
        Return TryCast(items(PurchaseItemsKey), PurchaseData)
    End Function

    ' Snippet solo-Purchase: autoConfig falso PRIMA di init (come il PageView), nessun PageView, nessun noscript; stringa vuota se l'ID o l'evento non sono validi.
    Public Shared Function BuildPurchaseOnlyScript(ByVal pixelId As String, ByVal purchaseCall As String) As String
        If String.IsNullOrEmpty(pixelId) OrElse ParsePixelId(pixelId) <> pixelId Then Return String.Empty
        If String.IsNullOrEmpty(purchaseCall) OrElse Not purchaseCall.StartsWith(PurchasePrefix, StringComparison.Ordinal) Then Return String.Empty
        Dim sb As New StringBuilder()
        sb.AppendLine("<script>")
        sb.AppendLine("!function(f,b,e,v,n,t,s){if(f.fbq)return;n=f.fbq=function(){n.callMethod?n.callMethod.apply(n,arguments):n.queue.push(arguments)};if(!f._fbq)f._fbq=n;n.push=n;n.loaded=!0;n.version='2.0';n.queue=[];t=b.createElement(e);t.async=!0;t.src=v;s=b.getElementsByTagName(e)[0];s.parentNode.insertBefore(t,s)}(window,document,'script','https://connect.facebook.net/en_US/fbevents.js');")
        sb.AppendLine("fbq('set','autoConfig',false,'" & pixelId & "');")
        sb.AppendLine("fbq('init','" & pixelId & "');")
        sb.AppendLine(purchaseCall)
        sb.AppendLine("</script>")
        Return sb.ToString()
    End Function
End Class
