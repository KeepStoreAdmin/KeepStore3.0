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

    ' Solo HOME, catalogo/ricerca e scheda prodotto: mai il carrello, il checkout, il login, le pagine con segreti nell'indirizzo, l'account, i documenti.
    Private Shared ReadOnly PixelPages As String() = New String() {"~/default.aspx", "~/articoli.aspx", "~/articolo.aspx"}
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
        If String.IsNullOrEmpty(pixelId) OrElse ParsePixelId(pixelId) <> pixelId Then Return String.Empty
        Dim sb As New StringBuilder()
        sb.AppendLine("<script>")
        sb.AppendLine("!function(f,b,e,v,n,t,s){if(f.fbq)return;n=f.fbq=function(){n.callMethod?n.callMethod.apply(n,arguments):n.queue.push(arguments)};if(!f._fbq)f._fbq=n;n.push=n;n.loaded=!0;n.version='2.0';n.queue=[];t=b.createElement(e);t.async=!0;t.src=v;s=b.getElementsByTagName(e)[0];s.parentNode.insertBefore(t,s)}(window,document,'script','https://connect.facebook.net/en_US/fbevents.js');")
        sb.AppendLine("fbq('set','autoConfig',false,'" & pixelId & "');")
        sb.AppendLine("fbq('init','" & pixelId & "');")
        sb.AppendLine("fbq('track','PageView');")
        sb.AppendLine("</script>")
        Return sb.ToString()
    End Function
End Class
