Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions

' GCR-BADGE-1A. Widget del negozio di Google (ex badge Recensioni dei clienti su Google) sulle pagine pubbliche. Funzioni pure e testabili: interruttore, elenco delle
' pagine, contratto dell'ID Merchant, snippet e posizione. La lettura dell'ID per azienda e in KeepStoreGoogleStoreWidgetData.vb; chi decide e Page.master.vb (nel Render, a
' risposta finale). Il widget parte SOLO se: interruttore acceso (appSettings, assente = spento), richiesta GET con stato 200, pagina in elenco, visitatore anonimo (lo script
' gira nell'origine della pagina e leggerebbe nome ed e-mail di chi ha fatto l'accesso), azienda con un ID valido.
Public NotInheritable Class KeepStoreGoogleStoreWidget
    Private Sub New()
    End Sub

    Public Const EnabledSettingName As String = "KeepStore.GoogleStoreWidget.Enabled"
    ' Il massimo intero rappresentabile esattamente da un numero JavaScript (2^53 - 1): sopra la conversione numerica altera la cifra.
    Public Const MaxMerchantId As Long = 9007199254740991L

    ' Solo HOME e catalogo/ricerca. Mai la scheda prodotto (barra d'acquisto fissa sul cellulare), il carrello, il checkout, il login, l'account, i documenti.
    Private Shared ReadOnly AllowedPages As String() = New String() {"~/default.aspx", "~/articoli.aspx"}
    ' Da 1 a 16 cifre, senza zero iniziale (in JavaScript non strict 0123 e ottale), solo cifre ASCII; \z perche $ accetta un a-capo finale.
    Private Shared ReadOnly MerchantRegex As New Regex("^[1-9][0-9]{0,15}\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)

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

    ' Percorso virtuale dell'applicazione della pagina (Page.AppRelativeVirtualPath), confronto esatto senza maiuscole: niente querystring, PathInfo o sottocartelle.
    Public Shared Function IsAllowedPage(ByVal appRelativeVirtualPath As String) As Boolean
        If appRelativeVirtualPath Is Nothing Then Return False
        For Each page As String In AllowedPages
            If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return True
        Next
        Return False
    End Function

    ' L'ID in forma canonica (il numero senza altro), oppure stringa vuota se non e un intero da 1 a 2^53-1.
    Public Shared Function ParseMerchantId(ByVal text As String) As String
        If text Is Nothing OrElse Not MerchantRegex.IsMatch(text) Then Return String.Empty
        Dim value As Long
        If Not Long.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, value) Then Return String.Empty
        If value < 1L OrElse value > MaxMerchantId Then Return String.Empty
        Return value.ToString(CultureInfo.InvariantCulture)
    End Function

    ' Dalle righe (id azienda, testo di google_merchant_id): solo un id che compare su UNA sola riga (la chiave di aziende e (id, IvaTipo): con piu righe l'ID e ambiguo)
    ' e solo con un ID valido (spazi ai lati tolti). Elenco assente = vuoto.
    Public Shared Function PickMerchantIds(ByVal rows As IList(Of KeyValuePair(Of Integer, String))) As Dictionary(Of Integer, String)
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
            Dim parsed As String = ParseMerchantId(If(row.Value, String.Empty).Trim())
            If parsed.Length > 0 Then result(row.Key) = parsed
        Next
        Return result
    End Function

    ' A sinistra: a destra in basso ci sono gia WhatsApp, la notifica del carrello e il pulsante "torna su". Solo se WhatsApp e a sinistra il widget va a destra.
    Public Shared Function PositionFor(ByVal whatsAppOnLeft As Boolean) As String
        Return If(whatsAppOnLeft, "RIGHT_BOTTOM", "LEFT_BOTTOM")
    End Function

    ' Lo snippet nella forma ufficiale (script con id merchantWidgetScript e avvio dentro l'evento load), oppure stringa vuota se l'ID non e canonico o la posizione e fuori elenco.
    Public Shared Function BuildScript(ByVal merchantId As String, ByVal position As String) As String
        If String.IsNullOrEmpty(merchantId) OrElse ParseMerchantId(merchantId) <> merchantId Then Return String.Empty
        If position <> "LEFT_BOTTOM" AndAlso position <> "RIGHT_BOTTOM" Then Return String.Empty
        Dim sb As New StringBuilder()
        sb.AppendLine("<script id='merchantWidgetScript' src=""https://www.gstatic.com/shopping/merchant/merchantwidget.js"" defer></script>")
        sb.AppendLine("<script>")
        sb.AppendLine("merchantWidgetScript.addEventListener('load', function () {")
        sb.AppendLine("  merchantwidget.start({ merchant_id: " & merchantId & ", position: '" & position & "' });")
        sb.AppendLine("});")
        sb.AppendLine("</script>")
        Return sb.ToString()
    End Function
End Class
