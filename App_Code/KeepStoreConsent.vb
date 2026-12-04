Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web

' META-PIXEL-1A, 1D, PRIVACY-COOKIE-BANNER-1A, TIKTOK-PIXEL-1A. Consenso del visitatore agli strumenti di terzi, PER SINGOLA FINALITA: pixel e Conversions API di Meta (ambito m),
' widget del negozio di Google (w), sondaggio Recensioni dei clienti (s), pixel di TikTok (t).
' Contratto: cookie tecnico __Host-KeepStoreConsent = "v3:<mostrati>:<accettati o ->:<epoca>", con <mostrati> = le finalita mostrate quando e stata data la scelta e
' <accettati> = quelle accettate (sottoinsieme dei mostrati), entrambe con le lettere m, s, t, w in ordine alfabetico senza ripetizioni. Path=/, Secure, SameSite=Lax, HttpOnly,
' scritto SOLO dal server (consent.aspx), valido 183 giorni. Una finalita non mostrata = nessuna scelta (accenderne una nuova ripropone il banner); mostrata e accettata =
' consenso; mostrata e non accettata = rifiuto. Le versioni 1 e 2 (una sola scelta per tutto) non valgono piu: la scelta si richiede (decisione del PO, 29/11/2026).
' La scelta si legge solo sul server: nessun terzo esce nel markup senza un consenso valido. Se Meta o TikTok non sono accettati scadono anche i cookie del loro tracciamento
' (due regole indipendenti: accettare Meta non tiene in vita i cookie di TikTok e viceversa).
' Funzioni pure e testabili; la scrittura dei cookie e in WriteChoice (System.Web).
Public NotInheritable Class KeepStoreConsent
    Private Sub New()
    End Sub

    Public Enum ConsentState
        None = 0
        Accepted = 1
        Rejected = 2
    End Enum

    Public Const CookieName As String = "__Host-KeepStoreConsent"
    Public Const Version As String = "v3"
    Public Const ScopeMeta As String = "m"
    Public Const ScopeSurvey As String = "s"
    Public Const ScopeTikTok As String = "t"
    Public Const ScopeWidget As String = "w"
    Public Const ValidityDays As Integer = 183
    Public Const FutureSkewSeconds As Integer = 300
    Public Const EndpointPath As String = "/consent.aspx"
    Public Const BodyClass As String = "ks-consent-on"
    ' Il master lo scrive solo quando emette il banner; il piede lo legge per il collegamento "Gestisci cookie".
    Public Const ManageHrefItemKey As String = "KeepStore:ConsentManageHref"

    Private Shared ReadOnly EpochOrigin As New DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)
    Private Shared ReadOnly ValueRegex As New Regex("^v3:((?=[mstw])m?s?t?w?):(-|(?=[mstw])m?s?t?w?):([1-9][0-9]{0,15})\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly ScopesRegex As New Regex("^(?=[mstw])m?s?t?w?\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly ReturnPathRegex As New Regex("^/[A-Za-z0-9\-._~!$&'()*+,;=:@%/?]*\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)

    ' Pagine in cui il banner NON si mostra: checkout, ritorni dai gateway, pagine con segreti nell'indirizzo e l'endpoint stesso.
    Private Shared ReadOnly ExcludedPages As String() = New String() {
        "~/ordine.aspx", "~/ordine_coupon.aspx", "~/pagamento.aspx", "~/bancasella.aspx", "~/paypalcheckout.aspx", "~/paypalpay.aspx", "~/paypalreturn.aspx",
        "~/paypalrecheck.aspx", "~/paypalwebhook.aspx", "~/resetpassword.aspx", "~/documentidettaglio.aspx", "~/consent.aspx", "~/newsletter-conferma.aspx"}

    Public Shared Function EpochOf(ByVal utc As DateTime) As Long
        Return CLng(Math.Floor((utc.ToUniversalTime() - EpochOrigin).TotalSeconds))
    End Function

    ' Gli ambiti in forma canonica: lettere m, s, t, w in ordine alfabetico, senza ripetizioni, almeno una.
    Public Shared Function IsCanonicalScopes(ByVal scopes As String) As Boolean
        Return scopes IsNot Nothing AndAlso ScopesRegex.IsMatch(scopes)
    End Function

    ' Gli ambiti delle finalita attive (stringa vuota se nessuna), sempre in forma canonica.
    ' TIKTOK-PIXEL-1A: tiktok in coda e facoltativo (i chiamanti lo passano per nome); l'ordine dell'uscita resta quello alfabetico m, s, t, w.
    Public Shared Function ActiveScopes(ByVal meta As Boolean, ByVal widget As Boolean, ByVal survey As Boolean, Optional ByVal tiktok As Boolean = False) As String
        Return If(meta, ScopeMeta, String.Empty) & If(survey, ScopeSurvey, String.Empty) & If(tiktok, ScopeTikTok, String.Empty) & If(widget, ScopeWidget, String.Empty)
    End Function

    ' Le finalita attive per un'azienda, UNA regola per il master e per consent.aspx: Meta con un ID pixel valido (gia vuoto se l'interruttore e spento),
    ' widget e sondaggio con un ID Merchant valido e il proprio interruttore acceso; TikTok con un ID pixel valido (gia vuoto se il suo interruttore e spento).
    Public Shared Function ScopesFor(ByVal pixelId As String, ByVal merchantId As String, ByVal widgetEnabled As Boolean, ByVal surveyEnabled As Boolean, Optional ByVal tiktokPixelId As String = Nothing) As String
        Dim hasMerchant As Boolean = Not String.IsNullOrEmpty(merchantId)
        Return ActiveScopes(Not String.IsNullOrEmpty(pixelId), hasMerchant AndAlso widgetEnabled, hasMerchant AndAlso surveyEnabled, tiktok:=Not String.IsNullOrEmpty(tiktokPixelId))
    End Function

    ' Le lettere presenti in entrambi, in forma canonica (vuota se nessuna o se un argomento non e canonico).
    Public Shared Function IntersectScopes(ByVal first As String, ByVal second As String) As String
        If Not IsCanonicalScopes(first) OrElse Not IsCanonicalScopes(second) Then Return String.Empty
        Dim sb As New StringBuilder()
        For Each ch As Char In first
            If second.IndexOf(ch) >= 0 Then sb.Append(ch)
        Next
        Return sb.ToString()
    End Function

    ' Il consenso e in uso quando almeno uno dei terzi e acceso (interruttori).
    Public Shared Function IsAnyScopeInUse(ByVal metaEnabled As Boolean, ByVal widgetEnabled As Boolean, ByVal surveyEnabled As Boolean, Optional ByVal tiktokEnabled As Boolean = False) As Boolean
        Return metaEnabled OrElse widgetEnabled OrElse surveyEnabled OrElse tiktokEnabled
    End Function

    Private Shared Function ScopesCover(ByVal recorded As String, ByVal required As String) As Boolean
        For Each ch As Char In required
            If recorded.IndexOf(ch) < 0 Then Return False
        Next
        Return True
    End Function

    ' accepted vuoto = nessuna finalita accettata ("-"). Gli argomenti devono essere canonici (li prepara consent.aspx).
    Public Shared Function BuildValue(ByVal shown As String, ByVal accepted As String, ByVal nowUtc As DateTime) As String
        Return Version & ":" & shown & ":" & If(String.IsNullOrEmpty(accepted), "-", accepted) & ":" & EpochOf(nowUtc).ToString(CultureInfo.InvariantCulture)
    End Function

    ' Valore valido in TUTTE le sue parti (forma, accettati compresi nei mostrati, epoca non futura oltre la tolleranza e non scaduta), oppure Nothing.
    Private Shared Function MatchValid(ByVal value As String, ByVal nowUtc As DateTime) As Match
        If value Is Nothing Then Return Nothing
        Dim m As Match = ValueRegex.Match(value)
        If Not m.Success Then Return Nothing
        Dim accepted As String = m.Groups(2).Value
        If accepted <> "-" AndAlso Not ScopesCover(m.Groups(1).Value, accepted) Then Return Nothing
        Dim epoch As Long
        If Not Long.TryParse(m.Groups(3).Value, NumberStyles.None, CultureInfo.InvariantCulture, epoch) Then Return Nothing
        Dim now As Long = EpochOf(nowUtc)
        If epoch > now + FutureSkewSeconds Then Return Nothing
        If now - epoch > CLng(ValidityDays) * 86400L Then Return Nothing
        Return m
    End Function

    ' META-CAPI-1B: l'epoca (secondi UTC) di una scelta v3 ben formata, oppure 0. Non dice se la scelta e valida o accettata: per quello c'e ParseValue.
    Public Shared Function ParseEpoch(ByVal value As String) As Long
        If value Is Nothing Then Return 0L
        Dim m As Match = ValueRegex.Match(value)
        If Not m.Success Then Return 0L
        Dim epoch As Long
        If Not Long.TryParse(m.Groups(3).Value, NumberStyles.None, CultureInfo.InvariantCulture, epoch) Then Return 0L
        Return epoch
    End Function

    ' None se il valore non e valido o se un ambito richiesto (canonico, non vuoto) non era fra i mostrati; Accepted se TUTTI i richiesti sono accettati; Rejected altrimenti.
    ' I consumatori chiedono una finalita alla volta; il banner chiede tutte quelle attive e guarda solo None.
    Public Shared Function ParseValue(ByVal value As String, ByVal requiredScopes As String, ByVal nowUtc As DateTime) As ConsentState
        If Not IsCanonicalScopes(requiredScopes) Then Return ConsentState.None
        Dim m As Match = MatchValid(value, nowUtc)
        If m Is Nothing Then Return ConsentState.None
        If Not ScopesCover(m.Groups(1).Value, requiredScopes) Then Return ConsentState.None
        Dim accepted As String = m.Groups(2).Value
        If accepted <> "-" AndAlso ScopesCover(accepted, requiredScopes) Then Return ConsentState.Accepted
        Return ConsentState.Rejected
    End Function

    ' Le finalita accettate di una scelta valida (per le caselle), oppure stringa vuota.
    Public Shared Function AcceptedScopes(ByVal value As String, ByVal nowUtc As DateTime) As String
        Dim m As Match = MatchValid(value, nowUtc)
        If m Is Nothing OrElse m.Groups(2).Value = "-" Then Return String.Empty
        Return m.Groups(2).Value
    End Function

    ' Le caselle del modulo "Configura": ogni valore e UNA lettera fra quelle mostrate, senza doppioni (nessuna casella = nessuna finalita). ok = False su qualunque altra cosa.
    Public Shared Function AcceptedFromFields(ByVal values As String(), ByVal shown As String, ByRef ok As Boolean) As String
        ok = False
        If Not IsCanonicalScopes(shown) Then Return String.Empty
        Dim picked As String = String.Empty
        If values IsNot Nothing Then
            For Each v As String In values
                If v Is Nothing OrElse v.Length <> 1 OrElse shown.IndexOf(v(0)) < 0 OrElse picked.IndexOf(v(0)) >= 0 Then Return String.Empty
                picked &= v
            Next
        End If
        Dim sb As New StringBuilder()
        For Each ch As Char In shown
            If picked.IndexOf(ch) >= 0 Then sb.Append(ch)
        Next
        ok = True
        Return sb.ToString()
    End Function

    ' Le finalita accettate per la scelta del modulo (1 tutte quelle mostrate, 0 nessuna, 2 le caselle). ok = False per una scelta o caselle non valide.
    Public Shared Function AcceptedForChoice(ByVal choice As Integer, ByVal shown As String, ByVal fieldValues As String(), ByRef ok As Boolean) As String
        ok = False
        If Not IsCanonicalScopes(shown) Then Return String.Empty
        If choice = 1 Then
            ok = True
            Return shown
        End If
        If choice = 0 Then
            ok = True
            Return String.Empty
        End If
        If choice = 2 Then Return AcceptedFromFields(fieldValues, shown, ok)
        Return String.Empty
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

    ' 1 = accetta tutti, 0 = solo tecnici, "x" = chiudi (vale solo tecnici), "p" = salva le caselle (2), -1 = valore non ammesso.
    Public Shared Function ChoiceFromField(ByVal value As String) As Integer
        If value = "1" Then Return 1
        If value = "0" OrElse value = "x" Then Return 0
        If value = "p" Then Return 2
        Return -1
    End Function

    Public Shared Function IsBannerExcludedPage(ByVal appRelativeVirtualPath As String) As Boolean
        If appRelativeVirtualPath Is Nothing Then Return False
        For Each page As String In ExcludedPages
            If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return True
        Next
        Return False
    End Function

    ' I domini con cui far scadere i cookie del tracciamento (_fbp, _fbc, _ttp, ...): l'host e tutti i suoi padri con almeno due etichette; un indirizzo IP o un nome senza punti da solo.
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

    ' Una frase per ogni finalita (solo testo con entita HTML, nessun markup). La riga di Meta dichiara anche l'invio dal server (Conversions API, META-CAPI-1B).
    ' PRIVACY-COOKIE-BANNER-1B: pubbliche, UNA sola fonte per il banner e per l'informativa (KeepStoreCookieCatalog).
    Public Shared Function PurposeText(ByVal scope As Char) As String
        Select Case scope
            Case "m"c
                Return "Con il tuo consenso usiamo il pixel di Meta e inviamo a Meta, anche dal nostro server, i dati dei tuoi acquisti (importo e articoli), l&rsquo;indirizzo IP e il tipo di browser, per misurare le visite e mostrarti annunci pertinenti."
            Case "w"c
                Return "Con il tuo consenso mostriamo il widget del negozio di Google, che raccoglie dati aggregati su visualizzazioni e clic."
            Case "s"c
                Return "Con il tuo consenso, dopo un ordine, inviamo a Google la tua e-mail e i dati dell&rsquo;ordine per proporti il sondaggio Recensioni dei clienti."
            Case "t"c
                Return "Con il tuo consenso usiamo il pixel di TikTok, che invia a TikTok le pagine visitate, gli articoli visti con il loro prezzo, l&rsquo;indirizzo IP e il tipo di browser, per misurare le visite e mostrarti annunci pertinenti su TikTok."
        End Select
        Return String.Empty
    End Function

    Public Shared Function PurposeLabel(ByVal scope As Char) As String
        Select Case scope
            Case "m"c
                Return "Meta: pubblicit&agrave; e misura degli acquisti"
            Case "w"c
                Return "Google: widget del negozio"
            Case "s"c
                Return "Google: sondaggio dopo l&rsquo;ordine"
            Case "t"c
                Return "TikTok: pubblicit&agrave; e misura delle visite"
        End Select
        Return String.Empty
    End Function

    ' Il testo: una frase per ogni finalita attiva (ambiti canonici), poi la frase del rifiuto; vuoto senza ambiti validi. Solo testo con entita HTML, nessun markup.
    Public Shared Function BannerText(ByVal scopes As String) As String
        If Not IsCanonicalScopes(scopes) Then Return String.Empty
        Dim sb As New StringBuilder()
        For Each ch As Char In scopes
            sb.Append(PurposeText(ch)).Append(" ")
        Next
        sb.Append("Se rifiuti il sito funziona allo stesso modo. Puoi cambiare idea in ogni momento da &laquo;Gestisci cookie&raquo; in fondo alla pagina.")
        Return sb.ToString()
    End Function

    ' Il banner: regione non modale (nessuna trappola del focus) con DUE moduli che funzionano anche senza JavaScript.
    ' Modulo rapido: X (chiude = solo tecnici), "Solo tecnici" e "Accetta tutti" con la stessa classe (stesso peso). Nessun campo di testo: Invio non sceglie nulla per caso.
    ' "Configura i cookie" (details nativo): una casella per ogni finalita attiva, spuntata SOLO se gia accettata nel cookie (al primo ingresso tutte spente, una finalita nuova
    ' spenta), e "Salva le scelte", unico pulsante del secondo modulo. Con una scelta gia fatta il banner resta nella pagina ma nascosto ("Gestisci cookie" lo riapre).
    Public Shared Function BuildBannerHtml(ByVal returnPath As String, ByVal visible As Boolean, ByVal formAction As String, ByVal privacyHref As String, ByVal scopes As String, ByVal acceptedScopes As String, ByVal openConfigure As Boolean) As String
        Dim validScopes As String = If(IsCanonicalScopes(scopes), scopes, String.Empty)
        Dim accepted As String = If(acceptedScopes, String.Empty)
        Dim hiddenFields As String = "<input type=""hidden"" name=""r"" value=""" & HttpUtility.HtmlEncode(returnPath) & """ />" & vbCrLf &
                                     "<input type=""hidden"" name=""s"" value=""" & HttpUtility.HtmlEncode(validScopes) & """ />"
        Dim sb As New StringBuilder()
        sb.Append("<section id=""ks-consent"" class=""ks-consent"" role=""region"" aria-labelledby=""ks-consent-title""")
        If Not visible Then sb.Append(" hidden=""hidden""")
        sb.AppendLine(">")
        sb.AppendLine("<form method=""post"" action=""" & HttpUtility.HtmlEncode(formAction) & """ class=""ks-consent__form"">")
        sb.AppendLine(hiddenFields)
        sb.AppendLine("<button type=""submit"" name=""c"" value=""x"" class=""ks-consent__close"" aria-label=""Chiudi e rifiuta"">&times;</button>")
        sb.AppendLine("<h2 id=""ks-consent-title"" class=""ks-consent__title"">La tua privacy</h2>")
        sb.AppendLine("<p class=""ks-consent__text"">" & BannerText(validScopes) & " <a href=""" & HttpUtility.HtmlEncode(privacyHref) & """>Informativa privacy</a></p>")
        sb.AppendLine("<div class=""ks-consent__actions"">")
        sb.AppendLine("<button type=""submit"" name=""c"" value=""0"" class=""ks-consent__btn"">Solo tecnici</button>")
        sb.AppendLine("<button type=""submit"" name=""c"" value=""1"" class=""ks-consent__btn"">Accetta tutti</button>")
        sb.AppendLine("</div>")
        sb.AppendLine("</form>")
        sb.Append("<details class=""ks-consent__configure""")
        If openConfigure Then sb.Append(" open=""open""")
        sb.AppendLine(">")
        sb.AppendLine("<summary class=""ks-consent__summary"">Configura i cookie</summary>")
        sb.AppendLine("<form method=""post"" action=""" & HttpUtility.HtmlEncode(formAction) & """ class=""ks-consent__prefs"">")
        sb.AppendLine(hiddenFields)
        sb.AppendLine("<fieldset class=""ks-consent__purposes"">")
        sb.AppendLine("<legend class=""ks-consent__legend"">Scegli le finalit&agrave;: le caselle spente non danno il consenso</legend>")
        For Each ch As Char In validScopes
            Dim id As String = "ks-consent-a-" & ch
            sb.Append("<div class=""ks-consent__purpose""><input type=""checkbox"" id=""" & id & """ name=""a"" value=""" & ch & """")
            If accepted.IndexOf(ch) >= 0 Then sb.Append(" checked=""checked""")
            sb.AppendLine(" /> <label for=""" & id & """><strong>" & PurposeLabel(ch) & "</strong> " & PurposeText(ch) & "</label></div>")
        Next
        sb.AppendLine("</fieldset>")
        sb.AppendLine("<p class=""ks-consent__note"">I cookie tecnici (sessione, carrello, accesso, sicurezza) sono sempre attivi: servono al funzionamento del sito.</p>")
        sb.AppendLine("<button type=""submit"" name=""c"" value=""p"" class=""ks-consent__btn"">Salva le scelte</button>")
        sb.AppendLine("</form>")
        sb.AppendLine("</details>")
        sb.AppendLine("</section>")
        Return sb.ToString()
    End Function

    ' Il collegamento "Gestisci cookie": funziona anche senza JavaScript (pagina di consent.aspx in GET); il ritorno e validato e codificato.
    Public Shared Function ManageHref(ByVal endpointUrl As String, ByVal returnPath As String) As String
        Return endpointUrl & "?r=" & HttpUtility.UrlEncode(SafeReturnPath(returnPath))
    End Function

    ' La pagina di consent.aspx in GET (senza JavaScript): il banner aperto con il pannello "Configura" gia aperto, la scelta registrata, il ritorno al sito. Nessuno script.
    Public Shared Function BuildManagePageHtml(ByVal returnPath As String, ByVal formAction As String, ByVal privacyHref As String, ByVal scopes As String, ByVal acceptedScopes As String, ByVal stylesheetHref As String) As String
        Dim back As String = SafeReturnPath(returnPath)
        Dim sb As New StringBuilder()
        sb.AppendLine("<!DOCTYPE html>")
        sb.AppendLine("<html lang=""it"">")
        sb.AppendLine("<head>")
        sb.AppendLine("<meta charset=""utf-8"" />")
        sb.AppendLine("<meta name=""viewport"" content=""width=device-width, initial-scale=1"" />")
        sb.AppendLine("<meta name=""robots"" content=""noindex, nofollow"" />")
        sb.AppendLine("<title>Gestisci cookie</title>")
        sb.AppendLine("<link rel=""stylesheet"" href=""" & HttpUtility.HtmlEncode(stylesheetHref) & """ />")
        sb.AppendLine("</head>")
        sb.AppendLine("<body class=""ks-consent-page"">")
        sb.AppendLine("<main class=""ks-consent--page"">")
        sb.Append(BuildBannerHtml(back, True, formAction, privacyHref, scopes, acceptedScopes, True))
        sb.AppendLine("<p class=""ks-consent__back""><a href=""" & HttpUtility.HtmlEncode(back) & """>Torna al sito</a></p>")
        sb.AppendLine("</main>")
        sb.AppendLine("</body>")
        sb.AppendLine("</html>")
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

    ' Le finalita accettate nella scelta registrata (per le caselle), oppure stringa vuota.
    Public Shared Function ReadAcceptedScopes(ByVal request As HttpRequest) As String
        Try
            If request Is Nothing Then Return String.Empty
            Dim cookie As HttpCookie = request.Cookies(CookieName)
            If cookie Is Nothing Then Return String.Empty
            Return AcceptedScopes(cookie.Value, DateTime.UtcNow)
        Catch
            Return String.Empty
        End Try
    End Function

    ' TIKTOK-PIXEL-1A: i cookie di prima parte di TikTok da far scadere al rifiuto: _ttp, ttclid, ttcsid e ogni ttcsid_<ID pixel> ricevuto dal browser (anche quello di un ID
    ' cambiato o tolto). Solo nomi semplici (lettere e cifre dopo ttcsid_, al massimo 64): un nome strano ricevuto non torna mai in un'intestazione.
    Private Shared ReadOnly TikTokSessionCookieRegex As New Regex("^ttcsid_[A-Za-z0-9]{1,64}\z", RegexOptions.Compiled Or RegexOptions.CultureInvariant)
    Public Shared ReadOnly MetaTrackingCookieNames As String() = New String() {"_fbp", "_fbc"}

    Public Shared Function TikTokCookieNamesToExpire(ByVal receivedNames As String()) As String()
        Dim result As New List(Of String)(New String() {"_ttp", "ttclid", "ttcsid"})
        If receivedNames IsNot Nothing Then
            For Each name As String In receivedNames
                If name IsNot Nothing AndAlso TikTokSessionCookieRegex.IsMatch(name) AndAlso Not result.Contains(name) Then result.Add(name)
            Next
        End If
        Return result.ToArray()
    End Function

    ' Scrive la scelta (solo dal server). Due regole INDIPENDENTI: se Meta non e fra le finalita accettate scadono i suoi cookie, se TikTok non e fra le accettate scadono i suoi;
    ' sempre sull'host e sui domini padre (il cookie _ttp di TikTok sul dominio .tiktok.com non e del sito e non si puo cancellare da qui).
    Public Shared Sub WriteChoice(ByVal context As HttpContext, ByVal shownScopes As String, ByVal acceptedScopes As String)
        Dim now As DateTime = DateTime.UtcNow
        Dim cookie As New HttpCookie(CookieName, BuildValue(shownScopes, acceptedScopes, now))
        cookie.Path = "/"
        cookie.Secure = True
        cookie.HttpOnly = True
        cookie.SameSite = SameSiteMode.Lax
        cookie.Expires = now.AddDays(ValidityDays)
        context.Response.Cookies.Add(cookie)
        Dim accepted As String = If(acceptedScopes, String.Empty)
        If accepted.IndexOf(ScopeMeta) < 0 Then ExpireTrackingCookies(context, MetaTrackingCookieNames, now)
        If accepted.IndexOf(ScopeTikTok) < 0 Then ExpireTrackingCookies(context, TikTokCookieNamesToExpire(context.Request.Cookies.AllKeys), now)
    End Sub

    Private Shared Sub ExpireTrackingCookies(ByVal context As HttpContext, ByVal names As String(), ByVal now As DateTime)
        For Each name As String In names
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
