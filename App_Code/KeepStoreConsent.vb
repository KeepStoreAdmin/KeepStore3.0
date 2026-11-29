Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web

' META-PIXEL-1A, 1D. Consenso del visitatore agli strumenti di terzi: pixel di Meta (ambito m), widget del negozio di Google (w), sondaggio Recensioni dei clienti (s).
' Contratto: cookie tecnico __Host-KeepStoreConsent = "v2:m1:<ambiti>:<epoca>" (accettato) o "v2:m0:<ambiti>:<epoca>" (rifiutato), con <ambiti> = le lettere m, s, w in ordine
' alfabetico senza ripetizioni (le finalita mostrate nel banner quando e stata data la scelta). Path=/, Secure, SameSite=Lax, HttpOnly, scritto SOLO dal server (consent.aspx),
' valido 183 giorni. La scelta vale per una finalita solo se l'ambito registrato la contiene (anche per un rifiuto): accendere un nuovo terzo ripropone il banner. La versione 1
' (solo Meta, senza ambiti) non e piu valida. La scelta si legge solo sul server: nessun terzo esce nel markup senza un consenso valido. Il rifiuto (o la X) fa scadere anche i
' cookie del tracciamento di Meta. Funzioni pure e testabili; la scrittura dei cookie e in WriteChoice (System.Web).
Public NotInheritable Class KeepStoreConsent
    Private Sub New()
    End Sub

    Public Enum ConsentState
        None = 0
        Accepted = 1
        Rejected = 2
    End Enum

    Public Const CookieName As String = "__Host-KeepStoreConsent"
    Public Const Version As String = "v2"
    Public Const ScopeMeta As String = "m"
    Public Const ScopeSurvey As String = "s"
    Public Const ScopeWidget As String = "w"
    Public Const ValidityDays As Integer = 183
    Public Const FutureSkewSeconds As Integer = 300
    Public Const EndpointPath As String = "/consent.aspx"
    Public Const BodyClass As String = "ks-consent-on"

    Private Shared ReadOnly EpochOrigin As New DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)
    Private Shared ReadOnly ValueRegex As New Regex("^v2:m([01]):((?=[msw])m?s?w?):([1-9][0-9]{0,15})\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly ScopesRegex As New Regex("^(?=[msw])m?s?w?\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly ReturnPathRegex As New Regex("^/[A-Za-z0-9\-._~!$&'()*+,;=:@%/?]*\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)

    ' Pagine in cui il banner NON si mostra: checkout, ritorni dai gateway, pagine con segreti nell'indirizzo e l'endpoint stesso.
    Private Shared ReadOnly ExcludedPages As String() = New String() {
        "~/ordine.aspx", "~/ordine_coupon.aspx", "~/pagamento.aspx", "~/bancasella.aspx", "~/paypalcheckout.aspx", "~/paypalpay.aspx", "~/paypalreturn.aspx",
        "~/paypalrecheck.aspx", "~/paypalwebhook.aspx", "~/resetpassword.aspx", "~/documentidettaglio.aspx", "~/consent.aspx"}

    Public Shared Function EpochOf(ByVal utc As DateTime) As Long
        Return CLng(Math.Floor((utc.ToUniversalTime() - EpochOrigin).TotalSeconds))
    End Function

    ' Gli ambiti in forma canonica: lettere m, s, w in ordine alfabetico, senza ripetizioni, almeno una.
    Public Shared Function IsCanonicalScopes(ByVal scopes As String) As Boolean
        Return scopes IsNot Nothing AndAlso ScopesRegex.IsMatch(scopes)
    End Function

    ' Gli ambiti delle finalita attive (stringa vuota se nessuna), sempre in forma canonica.
    Public Shared Function ActiveScopes(ByVal meta As Boolean, ByVal widget As Boolean, ByVal survey As Boolean) As String
        Return If(meta, ScopeMeta, String.Empty) & If(survey, ScopeSurvey, String.Empty) & If(widget, ScopeWidget, String.Empty)
    End Function

    ' Il consenso e in uso quando almeno uno dei tre terzi e acceso (interruttori): altrimenti consent.aspx risponde 404.
    Public Shared Function IsAnyScopeInUse(ByVal metaEnabled As Boolean, ByVal widgetEnabled As Boolean, ByVal surveyEnabled As Boolean) As Boolean
        Return metaEnabled OrElse widgetEnabled OrElse surveyEnabled
    End Function

    Private Shared Function ScopesCover(ByVal recorded As String, ByVal required As String) As Boolean
        For Each ch As Char In required
            If recorded.IndexOf(ch) < 0 Then Return False
        Next
        Return True
    End Function

    Public Shared Function BuildValue(ByVal accepted As Boolean, ByVal scopes As String, ByVal nowUtc As DateTime) As String
        Return Version & ":" & If(accepted, "m1", "m0") & ":" & scopes & ":" & EpochOf(nowUtc).ToString(CultureInfo.InvariantCulture)
    End Function

    ' META-CAPI-1B: l'epoca (secondi UTC) di una scelta v2 ben formata, oppure 0. Non dice se la scelta e valida o accettata: per quello c'e ParseValue.
    Public Shared Function ParseEpoch(ByVal value As String) As Long
        If value Is Nothing Then Return 0L
        Dim m As Match = ValueRegex.Match(value)
        If Not m.Success Then Return 0L
        Dim epoch As Long
        If Not Long.TryParse(m.Groups(3).Value, NumberStyles.None, CultureInfo.InvariantCulture, epoch) Then Return 0L
        Return epoch
    End Function

    ' Nessuna scelta (None) se la forma, la versione, gli ambiti o l'epoca non sono quelli attesi, se la scelta e scaduta o se l'ambito registrato non contiene TUTTI gli
    ' ambiti richiesti (che devono essere canonici e non vuoti).
    Public Shared Function ParseValue(ByVal value As String, ByVal requiredScopes As String, ByVal nowUtc As DateTime) As ConsentState
        If value Is Nothing OrElse Not IsCanonicalScopes(requiredScopes) Then Return ConsentState.None
        Dim m As Match = ValueRegex.Match(value)
        If Not m.Success Then Return ConsentState.None
        If Not ScopesCover(m.Groups(2).Value, requiredScopes) Then Return ConsentState.None
        Dim epoch As Long
        If Not Long.TryParse(m.Groups(3).Value, NumberStyles.None, CultureInfo.InvariantCulture, epoch) Then Return ConsentState.None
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
    ' Il testo: una frase per ogni finalita attiva (ambiti canonici), poi la frase del rifiuto; vuoto senza ambiti validi. Solo testo con entita HTML, nessun markup.
    Public Shared Function BannerText(ByVal scopes As String) As String
        If Not IsCanonicalScopes(scopes) Then Return String.Empty
        Dim sb As New StringBuilder()
        If scopes.IndexOf(ScopeMeta) >= 0 Then sb.Append("Con il tuo consenso usiamo il pixel di Meta per misurare le visite e mostrarti annunci pertinenti. ")
        If scopes.IndexOf(ScopeWidget) >= 0 Then sb.Append("Con il tuo consenso mostriamo il widget del negozio di Google, che raccoglie dati aggregati su visualizzazioni e clic. ")
        If scopes.IndexOf(ScopeSurvey) >= 0 Then sb.Append("Con il tuo consenso, dopo un ordine, inviamo a Google la tua e-mail e i dati dell&rsquo;ordine per proporti il sondaggio Recensioni dei clienti. ")
        sb.Append("Se rifiuti il sito funziona allo stesso modo. Puoi cambiare idea in ogni momento da &laquo;Gestisci cookie&raquo; in fondo alla pagina.")
        Return sb.ToString()
    End Function

    Public Shared Function BuildBannerHtml(ByVal returnPath As String, ByVal visible As Boolean, ByVal formAction As String, ByVal privacyHref As String, ByVal scopes As String) As String
        Dim sb As New StringBuilder()
        sb.Append("<section id=""ks-consent"" class=""ks-consent"" role=""region"" aria-labelledby=""ks-consent-title""")
        If Not visible Then sb.Append(" hidden=""hidden""")
        sb.AppendLine(">")
        sb.AppendLine("<form method=""post"" action=""" & HttpUtility.HtmlEncode(formAction) & """ class=""ks-consent__form"">")
        sb.AppendLine("<input type=""hidden"" name=""r"" value=""" & HttpUtility.HtmlEncode(returnPath) & """ />")
        sb.AppendLine("<input type=""hidden"" name=""s"" value=""" & HttpUtility.HtmlEncode(If(IsCanonicalScopes(scopes), scopes, String.Empty)) & """ />")
        sb.AppendLine("<button type=""submit"" name=""c"" value=""x"" class=""ks-consent__close"" aria-label=""Chiudi e rifiuta"">&times;</button>")
        sb.AppendLine("<h2 id=""ks-consent-title"" class=""ks-consent__title"">La tua privacy</h2>")
        sb.AppendLine("<p class=""ks-consent__text"">" & BannerText(scopes) & " <a href=""" & HttpUtility.HtmlEncode(privacyHref) & """>Informativa privacy</a></p>")
        sb.AppendLine("<div class=""ks-consent__actions"">")
        sb.AppendLine("<button type=""submit"" name=""c"" value=""0"" class=""ks-consent__btn"">Rifiuta</button>")
        sb.AppendLine("<button type=""submit"" name=""c"" value=""1"" class=""ks-consent__btn"">Accetta</button>")
        sb.AppendLine("</div>")
        sb.AppendLine("</form>")
        sb.AppendLine("</section>")
        Return sb.ToString()
    End Function

    ' ---------- cookie (System.Web) ----------

    Public Shared Function ReadState(ByVal request As HttpRequest, ByVal requiredScopes As String) As ConsentState
        Try
            If request Is Nothing Then Return ConsentState.None
            Dim cookie As HttpCookie = request.Cookies(CookieName)
            If cookie Is Nothing Then Return ConsentState.None
            Return ParseValue(cookie.Value, requiredScopes, DateTime.UtcNow)
        Catch
            Return ConsentState.None
        End Try
    End Function

    ' Scrive la scelta (solo dal server) e, se e un rifiuto, fa scadere i cookie del tracciamento sull'host e sui domini padre.
    Public Shared Sub WriteChoice(ByVal context As HttpContext, ByVal accepted As Boolean, ByVal scopes As String)
        Dim now As DateTime = DateTime.UtcNow
        Dim cookie As New HttpCookie(CookieName, BuildValue(accepted, scopes, now))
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
