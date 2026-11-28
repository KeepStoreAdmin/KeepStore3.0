Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web

' META-PIXEL-1A. Consenso del visitatore agli strumenti di terzi (oggi: il pixel di Meta).
' Contratto: cookie tecnico __Host-KeepStoreConsent = "v1:m1:<epoca>" (accettato) o "v1:m0:<epoca>" (rifiutato), Path=/, Secure, SameSite=Lax, HttpOnly,
' scritto SOLO dal server (consent.aspx), valido 183 giorni; si alza la versione quando cambiano i fornitori. La scelta si legge solo sul server: il pixel non
' esce nemmeno nel markup senza un consenso valido. Il rifiuto (o la X) fa scadere anche i cookie del tracciamento. Funzioni pure e testabili; la scrittura dei
' cookie e in WriteChoice (System.Web).
Public NotInheritable Class KeepStoreConsent
    Private Sub New()
    End Sub

    Public Enum ConsentState
        None = 0
        Accepted = 1
        Rejected = 2
    End Enum

    Public Const CookieName As String = "__Host-KeepStoreConsent"
    Public Const Version As String = "v1"
    Public Const ValidityDays As Integer = 183
    Public Const FutureSkewSeconds As Integer = 300
    Public Const EndpointPath As String = "/consent.aspx"
    Public Const BodyClass As String = "ks-consent-on"

    Private Shared ReadOnly EpochOrigin As New DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)
    Private Shared ReadOnly ValueRegex As New Regex("^v1:m([01]):([1-9][0-9]{0,15})\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly ReturnPathRegex As New Regex("^/[A-Za-z0-9\-._~!$&'()*+,;=:@%/?]*\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)

    ' Pagine in cui il banner NON si mostra: checkout, ritorni dai gateway, pagine con segreti nell'indirizzo e l'endpoint stesso.
    Private Shared ReadOnly ExcludedPages As String() = New String() {
        "~/ordine.aspx", "~/ordine_coupon.aspx", "~/pagamento.aspx", "~/bancasella.aspx", "~/paypalcheckout.aspx", "~/paypalpay.aspx", "~/paypalreturn.aspx",
        "~/paypalrecheck.aspx", "~/paypalwebhook.aspx", "~/resetpassword.aspx", "~/documentidettaglio.aspx", "~/consent.aspx"}

    Public Shared Function EpochOf(ByVal utc As DateTime) As Long
        Return CLng(Math.Floor((utc.ToUniversalTime() - EpochOrigin).TotalSeconds))
    End Function

    Public Shared Function BuildValue(ByVal accepted As Boolean, ByVal nowUtc As DateTime) As String
        Return Version & ":" & If(accepted, "m1", "m0") & ":" & EpochOf(nowUtc).ToString(CultureInfo.InvariantCulture)
    End Function

    ' Nessuna scelta (None) se la forma, la versione o l'epoca non sono quelle attese o la scelta e scaduta.
    Public Shared Function ParseValue(ByVal value As String, ByVal nowUtc As DateTime) As ConsentState
        If value Is Nothing Then Return ConsentState.None
        Dim m As Match = ValueRegex.Match(value)
        If Not m.Success Then Return ConsentState.None
        Dim epoch As Long
        If Not Long.TryParse(m.Groups(2).Value, NumberStyles.None, CultureInfo.InvariantCulture, epoch) Then Return ConsentState.None
        Dim now As Long = EpochOf(nowUtc)
        If epoch > now + FutureSkewSeconds Then Return ConsentState.None
        If now - epoch > CLng(ValidityDays) * 86400L Then Return ConsentState.None
        Return If(m.Groups(1).Value = "1", ConsentState.Accepted, ConsentState.Rejected)
    End Function

    ' L'Origin di un POST deve essere esattamente schema://host (con :porta solo se non e quella di default). Origin assente o "null" = rifiutato.
    Public Shared Function IsSameOrigin(ByVal originHeader As String, ByVal scheme As String, ByVal host As String, ByVal port As Integer) As Boolean
        If String.IsNullOrEmpty(originHeader) OrElse String.IsNullOrEmpty(scheme) OrElse String.IsNullOrEmpty(host) Then Return False
        Dim defaultPort As Integer = If(String.Equals(scheme, "https", StringComparison.OrdinalIgnoreCase), 443, 80)
        Dim expected As String = scheme & "://" & host
        If port > 0 AndAlso port <> defaultPort Then expected &= ":" & port.ToString(CultureInfo.InvariantCulture)
        Return String.Equals(originHeader, expected, StringComparison.OrdinalIgnoreCase)
    End Function

    ' Solo un percorso locale semplice; qualunque altra cosa (indirizzi esterni, doppia barra, spazi, a-capo, virgolette, troppo lungo, l'endpoint) torna alla HOME.
    Public Shared Function SafeReturnPath(ByVal raw As String) As String
        If String.IsNullOrEmpty(raw) OrElse raw.Length > 2048 Then Return "/"
        If raw.StartsWith("//", StringComparison.Ordinal) Then Return "/"
        If Not ReturnPathRegex.IsMatch(raw) Then Return "/"
        If raw.StartsWith(EndpointPath, StringComparison.OrdinalIgnoreCase) Then Return "/"
        Return raw
    End Function

    ' 1 = accetta, 0 = rifiuta, "x" = chiudi (vale rifiuta), -1 = valore non ammesso.
    Public Shared Function ChoiceFromField(ByVal value As String) As Integer
        If value = "1" Then Return 1
        If value = "0" OrElse value = "x" Then Return 0
        Return -1
    End Function

    Public Shared Function IsBannerExcludedPage(ByVal appRelativeVirtualPath As String) As Boolean
        If appRelativeVirtualPath Is Nothing Then Return False
        For Each page As String In ExcludedPages
            If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return True
        Next
        Return False
    End Function

    ' I domini con cui far scadere i cookie del tracciamento (_fbp, _fbc): l'host e tutti i suoi padri con almeno due etichette; un indirizzo IP o un nome senza punti da solo.
    Public Shared Function TrackingCookieDomains(ByVal host As String) As String()
        Dim result As New List(Of String)()
        If String.IsNullOrEmpty(host) Then Return result.ToArray()
        result.Add(host)
        Dim labels As String() = host.Split("."c)
        If labels.Length < 3 Then Return result.ToArray()
        Dim lastLabel As String = labels(labels.Length - 1)
        If lastLabel.Length > 0 AndAlso Char.IsDigit(lastLabel(0)) Then Return result.ToArray()
        For i As Integer = 1 To labels.Length - 2
            result.Add(String.Join(".", labels, i, labels.Length - i))
        Next
        Return result.ToArray()
    End Function

    ' Il banner: regione non modale (nessuna trappola del focus) con un modulo che funziona anche senza JavaScript. Rifiuta e Accetta hanno la stessa classe (stesso peso),
    ' la X rifiuta. Con una scelta gia fatta il banner resta nella pagina ma nascosto (il pulsante "Gestisci cookie" lo riapre).
    Public Shared Function BuildBannerHtml(ByVal returnPath As String, ByVal visible As Boolean, ByVal formAction As String, ByVal privacyHref As String) As String
        Dim sb As New StringBuilder()
        sb.Append("<section id=""ks-consent"" class=""ks-consent"" role=""region"" aria-labelledby=""ks-consent-title""")
        If Not visible Then sb.Append(" hidden=""hidden""")
        sb.AppendLine(">")
        sb.AppendLine("<form method=""post"" action=""" & HttpUtility.HtmlEncode(formAction) & """ class=""ks-consent__form"">")
        sb.AppendLine("<input type=""hidden"" name=""r"" value=""" & HttpUtility.HtmlEncode(returnPath) & """ />")
        sb.AppendLine("<button type=""submit"" name=""c"" value=""x"" class=""ks-consent__close"" aria-label=""Chiudi e rifiuta"">&times;</button>")
        sb.AppendLine("<h2 id=""ks-consent-title"" class=""ks-consent__title"">La tua privacy</h2>")
        sb.AppendLine("<p class=""ks-consent__text"">Con il tuo consenso usiamo il pixel di Meta per misurare le visite e mostrarti annunci pertinenti. Se rifiuti il sito funziona allo stesso modo. Puoi cambiare idea in ogni momento da &laquo;Gestisci cookie&raquo; in fondo alla pagina. <a href=""" & HttpUtility.HtmlEncode(privacyHref) & """>Informativa privacy</a></p>")
        sb.AppendLine("<div class=""ks-consent__actions"">")
        sb.AppendLine("<button type=""submit"" name=""c"" value=""0"" class=""ks-consent__btn"">Rifiuta</button>")
        sb.AppendLine("<button type=""submit"" name=""c"" value=""1"" class=""ks-consent__btn"">Accetta</button>")
        sb.AppendLine("</div>")
        sb.AppendLine("</form>")
        sb.AppendLine("</section>")
        Return sb.ToString()
    End Function

    ' ---------- cookie (System.Web) ----------

    Public Shared Function ReadState(ByVal request As HttpRequest) As ConsentState
        Try
            If request Is Nothing Then Return ConsentState.None
            Dim cookie As HttpCookie = request.Cookies(CookieName)
            If cookie Is Nothing Then Return ConsentState.None
            Return ParseValue(cookie.Value, DateTime.UtcNow)
        Catch
            Return ConsentState.None
        End Try
    End Function

    ' Scrive la scelta (solo dal server) e, se e un rifiuto, fa scadere i cookie del tracciamento sull'host e sui domini padre.
    Public Shared Sub WriteChoice(ByVal context As HttpContext, ByVal accepted As Boolean)
        Dim now As DateTime = DateTime.UtcNow
        Dim cookie As New HttpCookie(CookieName, BuildValue(accepted, now))
        cookie.Path = "/"
        cookie.Secure = True
        cookie.HttpOnly = True
        cookie.SameSite = SameSiteMode.Lax
        cookie.Expires = now.AddDays(ValidityDays)
        context.Response.Cookies.Add(cookie)
        If accepted Then Return
        For Each name As String In New String() {"_fbp", "_fbc"}
            For Each domain As String In TrackingCookieDomains(context.Request.Url.Host)
                Dim gone As New HttpCookie(name, String.Empty)
                gone.Path = "/"
                gone.Domain = domain
                gone.Expires = now.AddYears(-1)
                context.Response.Cookies.Add(gone)
            Next
            Dim hostOnly As New HttpCookie(name, String.Empty)
            hostOnly.Path = "/"
            hostOnly.Expires = now.AddYears(-1)
            context.Response.Cookies.Add(hostOnly)
        Next
    End Sub
End Class
