Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web

' SOCIAL-CHANNELS-2A. Profili social del piede, dalle righe di social_buttons dell'azienda dell'host (maschera "Canali social" del gestionale).
' Regole (funzioni pure, provate compilando questo file: Tools/Test-FooterSocialLinks.ps1):
' - si mostrano solo le righe con Abilitato (enabled) E Piede (show_footer), ordinate per button_order e poi id; per ogni canale vale la prima riga;
' - solo un elenco chiuso di canali che sono profili da seguire; WhatsApp, telefono, SMS, e-mail e il collegamento libero non vanno nel piede;
' - il valore e il nome utente, oppure l'indirizzo del profilo sul sito del canale: se ne estrae il nome e l'indirizzo si RICOSTRUISCE sempre,
'   quindi nel piede finisce solo https://<host del canale>/<nome valido>; tutto il resto (altri host, query, percorsi diversi, caratteri strani) si scarta.
Public NotInheritable Class KeepStoreFooterSocialRow
    Public ReadOnly Id As Integer
    Public ReadOnly Key As String
    Public ReadOnly Value As String
    Public ReadOnly Enabled As Integer
    Public ReadOnly ShowFooter As Integer
    Public ReadOnly Order As Integer

    Public Sub New(ByVal id As Integer, ByVal key As String, ByVal value As String, ByVal enabled As Integer, ByVal showFooter As Integer, ByVal order As Integer)
        Me.Id = id
        Me.Key = If(key, String.Empty)
        Me.Value = If(value, String.Empty)
        Me.Enabled = enabled
        Me.ShowFooter = showFooter
        Me.Order = order
    End Sub
End Class

Public NotInheritable Class KeepStoreFooterSocialLink
    ' Codice del canale: e anche il nome dell'icona (Public/assets/images/social/<Key>.svg) e della classe CSS.
    Public ReadOnly Key As String
    Public ReadOnly Label As String
    Public ReadOnly Url As String

    Public Sub New(ByVal key As String, ByVal label As String, ByVal url As String)
        Me.Key = key
        Me.Label = label
        Me.Url = url
    End Sub
End Class

Public NotInheritable Class KeepStoreFooterSocialPolicy
    Private NotInheritable Class Channel
        Public ReadOnly Label As String
        Public ReadOnly NamePattern As Regex
        Public ReadOnly Hosts As String()
        Public ReadOnly PathPrefix As String   ' segmento fisso prima del nome nell'indirizzo (LinkedIn: "company")
        Public ReadOnly AtSign As Boolean       ' il nome nell'indirizzo comincia con @ (TikTok, YouTube, Threads)
        Public ReadOnly UrlStart As String

        Public Sub New(ByVal label As String, ByVal namePattern As String, ByVal hosts As String(), ByVal pathPrefix As String, ByVal atSign As Boolean, ByVal urlStart As String)
            Me.Label = label
            Me.NamePattern = New Regex(namePattern, RegexOptions.CultureInvariant)
            Me.Hosts = hosts
            Me.PathPrefix = pathPrefix
            Me.AtSign = atSign
            Me.UrlStart = urlStart
        End Sub
    End Class

    Private Shared ReadOnly Channels As Dictionary(Of String, Channel) = BuildChannels()
    Private Shared ReadOnly HasAlphanumeric As New Regex("[A-Za-z0-9]", RegexOptions.CultureInvariant)
    Private Const MaxValueLength As Integer = 255

    Private Sub New()
    End Sub

    Private Shared Function BuildChannels() As Dictionary(Of String, Channel)
        Dim d As New Dictionary(Of String, Channel)(StringComparer.Ordinal)
        d.Add("facebook", New Channel("Facebook", "^[A-Za-z0-9.]{3,80}\z", New String() {"facebook.com", "www.facebook.com", "m.facebook.com"}, "", False, "https://www.facebook.com/"))
        d.Add("instagram", New Channel("Instagram", "^[A-Za-z0-9._]{1,30}\z", New String() {"instagram.com", "www.instagram.com"}, "", False, "https://www.instagram.com/"))
        d.Add("tiktok", New Channel("TikTok", "^[A-Za-z0-9._]{2,24}\z", New String() {"tiktok.com", "www.tiktok.com", "m.tiktok.com"}, "", True, "https://www.tiktok.com/@"))
        d.Add("youtube", New Channel("YouTube", "^[A-Za-z0-9._-]{3,30}\z", New String() {"youtube.com", "www.youtube.com", "m.youtube.com"}, "", True, "https://www.youtube.com/@"))
        d.Add("linkedin", New Channel("LinkedIn", "^[A-Za-z0-9-]{2,100}\z", New String() {"linkedin.com", "www.linkedin.com", "it.linkedin.com"}, "company", False, "https://www.linkedin.com/company/"))
        d.Add("x", New Channel("X", "^[A-Za-z0-9_]{1,15}\z", New String() {"x.com", "www.x.com", "twitter.com", "www.twitter.com"}, "", False, "https://x.com/"))
        d.Add("threads", New Channel("Threads", "^[A-Za-z0-9._]{1,30}\z", New String() {"threads.com", "www.threads.com", "threads.net", "www.threads.net"}, "", True, "https://www.threads.com/@"))
        d.Add("pinterest", New Channel("Pinterest", "^[A-Za-z0-9_]{3,30}\z", New String() {"pinterest.com", "www.pinterest.com", "it.pinterest.com", "pinterest.it", "www.pinterest.it"}, "", False, "https://www.pinterest.com/"))
        d.Add("telegram", New Channel("Telegram", "^[A-Za-z0-9_]{5,32}\z", New String() {"t.me", "telegram.me"}, "", False, "https://t.me/"))
        Return d
    End Function

    ' Codici ammessi nel piede, nell'ordine della tabella dei canali (servono anche a CSS e icone).
    Public Shared Function FooterChannelKeys() As String()
        Return New List(Of String)(Channels.Keys).ToArray()
    End Function

    ' Righe gia lette per UNA azienda -> profili da mostrare. Mai Nothing.
    Public Shared Function SelectLinks(ByVal rows As IList(Of KeepStoreFooterSocialRow)) As IList(Of KeepStoreFooterSocialLink)
        Dim result As New List(Of KeepStoreFooterSocialLink)()
        If rows Is Nothing Then Return result
        Dim ordered As New List(Of KeepStoreFooterSocialRow)()
        For Each row As KeepStoreFooterSocialRow In rows
            If row IsNot Nothing Then ordered.Add(row)
        Next
        ' ordinamento stabile per button_order e poi id (lo stesso spareggio della maschera del gestionale)
        Dim sorted As New List(Of KeepStoreFooterSocialRow)(ordered)
        sorted.Sort(Function(a As KeepStoreFooterSocialRow, b As KeepStoreFooterSocialRow) As Integer
                        Dim byOrder As Integer = a.Order.CompareTo(b.Order)
                        If byOrder <> 0 Then Return byOrder
                        Return a.Id.CompareTo(b.Id)
                    End Function)
        Dim seen As New HashSet(Of String)(StringComparer.Ordinal)
        For Each row As KeepStoreFooterSocialRow In sorted
            If row.Enabled = 0 OrElse row.ShowFooter = 0 Then Continue For
            Dim key As String = row.Key.Trim().ToLowerInvariant()
            If Not Channels.ContainsKey(key) OrElse seen.Contains(key) Then Continue For
            Dim url As String = BuildProfileUrl(key, row.Value)
            If url.Length = 0 Then Continue For
            seen.Add(key)
            result.Add(New KeepStoreFooterSocialLink(key, Channels(key).Label, url))
        Next
        Return result
    End Function

    ' Indirizzo del profilo, ricostruito; stringa vuota se il canale non e ammesso o il valore non e un profilo valido.
    Public Shared Function BuildProfileUrl(ByVal key As String, ByVal value As String) As String
        Dim name As String = ProfileName(key, value)
        If name.Length = 0 Then Return String.Empty
        Return Channels(If(key, String.Empty).Trim().ToLowerInvariant()).UrlStart & name
    End Function

    ' Nome del profilo validato (dal nome utente o dall'indirizzo del canale); stringa vuota se non valido. Usato anche dal pulsante di contatto (Telegram, Messenger).
    Public Shared Function ProfileName(ByVal key As String, ByVal value As String) As String
        Dim normalizedKey As String = If(key, String.Empty).Trim().ToLowerInvariant()
        If Not Channels.ContainsKey(normalizedKey) Then Return String.Empty
        Dim channel As Channel = Channels(normalizedKey)
        Dim name As String = ExtractName(channel, If(value, String.Empty).Trim())
        If name.Length = 0 Then Return String.Empty
        If Not channel.NamePattern.IsMatch(name) OrElse Not HasAlphanumeric.IsMatch(name) OrElse name.Contains("..") Then Return String.Empty
        Return name
    End Function

    Private Shared Function ExtractName(ByVal channel As Channel, ByVal value As String) As String
        If value.Length = 0 OrElse value.Length > MaxValueLength Then Return String.Empty
        For Each c As Char In value
            If c <= " "c OrElse c > "~"c OrElse c = """"c OrElse c = "'"c OrElse c = "<"c OrElse c = ">"c OrElse c = "\"c OrElse c = "`"c Then Return String.Empty
        Next
        Dim looksLikeAddress As Boolean = value.IndexOf("/"c) >= 0 OrElse value.StartsWith("http:", StringComparison.OrdinalIgnoreCase) OrElse value.StartsWith("https:", StringComparison.OrdinalIgnoreCase)
        If Not looksLikeAddress Then
            ' nome semplice: la @ iniziale e ammessa (come la scrive il canale) e si toglie
            If value.StartsWith("@", StringComparison.Ordinal) Then value = value.Substring(1)
            Return value
        End If

        Dim text As String = value
        If Not text.StartsWith("http://", StringComparison.OrdinalIgnoreCase) AndAlso Not text.StartsWith("https://", StringComparison.OrdinalIgnoreCase) Then
            If text.StartsWith("/", StringComparison.Ordinal) OrElse text.IndexOf(":"c) >= 0 Then Return String.Empty
            text = "https://" & text
        End If
        Dim target As Uri = Nothing
        If Not Uri.TryCreate(text, UriKind.Absolute, target) OrElse target Is Nothing Then Return String.Empty
        If Not (String.Equals(target.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase) OrElse String.Equals(target.Scheme, Uri.UriSchemeHttp, StringComparison.OrdinalIgnoreCase)) Then Return String.Empty
        If target.UserInfo.Length > 0 OrElse Not target.IsDefaultPort OrElse target.Query.Length > 0 OrElse target.Fragment.Length > 0 Then Return String.Empty
        Dim host As String = target.Host.ToLowerInvariant()
        If Array.IndexOf(channel.Hosts, host) < 0 Then Return String.Empty

        Dim segments As New List(Of String)()
        For Each part As String In target.AbsolutePath.Split("/"c)
            If part.Length > 0 Then segments.Add(part)
        Next
        Dim expected As Integer = If(channel.PathPrefix.Length > 0, 2, 1)
        If segments.Count <> expected Then Return String.Empty
        If channel.PathPrefix.Length > 0 AndAlso Not String.Equals(segments(0), channel.PathPrefix, StringComparison.OrdinalIgnoreCase) Then Return String.Empty
        Dim name As String = segments(expected - 1)
        If channel.AtSign Then
            If Not name.StartsWith("@", StringComparison.Ordinal) Then Return String.Empty
            name = name.Substring(1)
        End If
        Return name
    End Function

    ' Voci della lista del piede: collegamento con nome accessibile, icona decorativa (maschera CSS sul file SVG del canale). Vuoto = nessun profilo.
    Public Shared Function BuildListHtml(ByVal links As IList(Of KeepStoreFooterSocialLink)) As String
        If links Is Nothing OrElse links.Count = 0 Then Return String.Empty
        Dim sb As New StringBuilder()
        For Each link As KeepStoreFooterSocialLink In links
            If link Is Nothing OrElse Not Channels.ContainsKey(If(link.Key, String.Empty)) Then Continue For
            sb.Append("<li><a href=""").Append(HttpUtility.HtmlAttributeEncode(link.Url)).Append(""" rel=""noopener noreferrer"" aria-label=""")
            sb.Append(HttpUtility.HtmlAttributeEncode(link.Label)).Append("""><span class=""ks-social-icon ks-social-icon--").Append(link.Key).Append(""" aria-hidden=""true""></span></a></li>")
        Next
        Return sb.ToString()
    End Function
End Class
