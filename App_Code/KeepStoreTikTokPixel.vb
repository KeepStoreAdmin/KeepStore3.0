Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions

' TIKTOK-PIXEL-1A. Pixel di TikTok per azienda, come quello di Meta: SOLO con il consenso del visitatore per la sua finalita (KeepStoreConsent, ambito t) e SOLO con
' l'interruttore KeepStore.TikTokPixel.Enabled acceso (spento per impostazione). Funzioni pure e testabili: interruttore, pagine, contratto dell'ID e snippet.
' L'ID per azienda e nella tabella aziende_tiktok_pixel (KeepStoreTikTokPixelData.vb); chi decide e Page.master.vb nel Render.
' Lo snippet e quello ufficiale di TikTok (codice base) e si emette SOLO dopo il consenso: niente modalita holdConsent, che scaricherebbe lo script prima della scelta.
' Solo page() su HOME, catalogo e scheda; ViewContent sulla scheda con gli STESSI dati depositati per Meta (id articolo e prezzo lordo PUBBLICO, un pezzo).
' Mai identify (abbinamento avanzato con e-mail e telefono), niente noscript, nessun nome di prodotto. L'abbinamento avanzato automatico e l'Enhanced Data Postback
' si spengono in Events Manager di TikTok (nessun interruttore nel codice): e un controllo da fare prima di accendere (docs/TIKTOK_PIXEL.md).
Public NotInheritable Class KeepStoreTikTokPixel
    Private Sub New()
    End Sub

    Public Const EnabledSettingName As String = "KeepStore.TikTokPixel.Enabled"
    Private Const ProductPage As String = "~/articolo.aspx"
    Private Shared ReadOnly PixelPages As String() = New String() {"~/default.aspx", "~/articoli.aspx", ProductPage}
    ' Solo maiuscole ASCII e cifre, da 16 a 32 caratteri (gli esempi ufficiali ne hanno 20); \z perche $ accetta un a-capo finale. Stesso controllo dello script del database.
    Private Shared ReadOnly PixelIdRegex As New Regex("^[A-Z0-9]{16,32}\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)
    Private Const ViewContentPrefix As String = "ttq.track('ViewContent',{"
    Private Const ViewContentMaxExclusive As Decimal = 1000000D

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

    Public Shared Function ParsePixelId(ByVal text As String) As String
        If text Is Nothing OrElse Not PixelIdRegex.IsMatch(text) Then Return String.Empty
        Return text
    End Function

    ' Dalle righe (id azienda, codice): solo un id che compare su UNA sola riga e con un codice valido (spazi ai lati tolti).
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

    ' ViewContent dai DATI depositati dalla scheda (KeepStoreMetaPixel.ViewContentData): prezzo arrotondato ai centesimi (mezzo centesimo verso l'alto) PRIMA dei limiti
    ' 0 < prezzo < 1.000.000, punto e due decimali, cultura invariante; id dell'articolo come testo. Stringa vuota se i dati non sono validi.
    Public Shared Function BuildViewContentCall(ByVal articleId As Integer, ByVal grossPrice As Decimal) As String
        If articleId <= 0 Then Return String.Empty
        Dim rounded As Decimal = Math.Round(grossPrice, 2, MidpointRounding.AwayFromZero)
        If rounded <= 0D OrElse rounded >= ViewContentMaxExclusive Then Return String.Empty
        Dim price As String = rounded.ToString("0.00", CultureInfo.InvariantCulture)
        Return ViewContentPrefix & "contents:[{content_id:'" & articleId.ToString(CultureInfo.InvariantCulture) & "',quantity:1,price:" & price & "}],content_type:'product',value:" & price & ",currency:'EUR'});"
    End Function

    ' SITE-HIDDEN-PRICES-1A: prezzo riservato (0 nel deposito): solo l'articolo visto.
    Public Shared Function BuildViewContentCallWithoutPrice(ByVal articleId As Integer) As String
        If articleId <= 0 Then Return String.Empty
        Return ViewContentPrefix & "contents:[{content_id:'" & articleId.ToString(CultureInfo.InvariantCulture) & "',quantity:1}],content_type:'product'});"
    End Function

    ' Lettura (dal master): solo sulla scheda prodotto e solo un deposito del tipo giusto; il deposito non si consuma (lo legge anche Meta).
    Public Shared Function TakeViewContentCall(ByVal items As System.Collections.IDictionary, ByVal appRelativeVirtualPath As String) As String
        If items Is Nothing OrElse appRelativeVirtualPath Is Nothing Then Return String.Empty
        If Not String.Equals(appRelativeVirtualPath, ProductPage, StringComparison.OrdinalIgnoreCase) Then Return String.Empty
        Dim data As KeepStoreMetaPixel.ViewContentData = TryCast(items(KeepStoreMetaPixel.ViewContentItemsKey), KeepStoreMetaPixel.ViewContentData)
        If data Is Nothing Then Return String.Empty
        If data.GrossPrice = 0D Then Return BuildViewContentCallWithoutPrice(data.ArticleId)
        Return BuildViewContentCall(data.ArticleId, data.GrossPrice)
    End Function

    ' Lo snippet base ufficiale (caricamento asincrono di events.js), load e page, poi l'eventuale ViewContent costruito da questa classe; stringa vuota se l'ID non e valido.
    Public Shared Function BuildPixelScript(ByVal pixelId As String, ByVal extraCalls As String) As String
        If String.IsNullOrEmpty(pixelId) OrElse ParsePixelId(pixelId) <> pixelId Then Return String.Empty
        Dim sb As New StringBuilder()
        sb.AppendLine("<script>")
        sb.AppendLine("!function (w, d, t) {")
        sb.AppendLine("w.TiktokAnalyticsObject=t;var ttq=w[t]=w[t]||[];ttq.methods=[""page"",""track"",""identify"",""instances"",""debug"",""on"",""off"",""once"",""ready"",""alias"",""group"",""enableCookie"",""disableCookie""],ttq.setAndDefer=function(t,e){t[e]=function(){t.push([e].concat(Array.prototype.slice.call(arguments,0)))}};for(var i=0;i<ttq.methods.length;i++)ttq.setAndDefer(ttq,ttq.methods[i]);ttq.instance=function(t){for(var e=ttq._i[t]||[],n=0;n<ttq.methods.length;n++)ttq.setAndDefer(e,ttq.methods[n]);return e},ttq.load=function(e,n){var i=""https://analytics.tiktok.com/i18n/pixel/events.js"";ttq._i=ttq._i||{},ttq._i[e]=[],ttq._i[e]._u=i,ttq._t=ttq._t||{},ttq._t[e]=+new Date,ttq._o=ttq._o||{},ttq._o[e]=n||{};var o=document.createElement(""script"");o.type=""text/javascript"",o.async=!0,o.src=i+""?sdkid=""+e+""&lib=""+t;var a=document.getElementsByTagName(""script"")[0];a.parentNode.insertBefore(o,a)};")
        sb.AppendLine("ttq.load('" & pixelId & "');")
        sb.AppendLine("ttq.page();")
        If Not String.IsNullOrEmpty(extraCalls) AndAlso extraCalls.StartsWith(ViewContentPrefix, StringComparison.Ordinal) Then sb.AppendLine(extraCalls)
        sb.AppendLine("}(window, document, 'ttq');")
        sb.AppendLine("</script>")
        Return sb.ToString()
    End Function
End Class
