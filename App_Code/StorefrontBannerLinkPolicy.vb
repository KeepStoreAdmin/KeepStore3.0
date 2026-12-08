Option Strict On
Option Explicit On

Imports System
Imports System.Web

' HOME-BANNER-TARGET-1A: il banner fa quello che dice il gestionale (frmBannerV2 scrive bannerv2.Target):
' "No Link" = _self (non cliccabile), "Link Interno" = _parent (stessa scheda), "Link Esterno" = _blank (nuova scheda, rel noopener).
' Controllo finale dei link del sito: nessun carattere di controllo, nessun // iniziale, nessuno schema (due punti prima di / ? #),
' cosi java<TAB>script: o http:host non escono mai in un href. Un dominio esterno solo con http/https e :// esplicito.
' Funzioni pure (nessun accesso a sessione, database o richiesta), provate da Tools/Test-HomeBannerTarget.ps1.
Public NotInheritable Class StorefrontBannerLinkPolicy
    Public Const ModeNone As String = "none"
    Public Const ModeInternal As String = "internal"
    Public Const ModeExternal As String = "external"
    Private Const NewTabText As String = "(si apre in una nuova scheda)"

    Private Sub New()
    End Sub

    ' Target del gestionale, con spazi e maiuscole tollerati; "Link Esterno" senza link resta interno; il resto (NULL, _parent) interno come prima.
    Public Shared Function ResolveMode(ByVal rawTarget As String, ByVal rawLink As String) As String
        Dim target As String = If(rawTarget, String.Empty).Trim()
        If String.Equals(target, "_self", StringComparison.OrdinalIgnoreCase) Then Return ModeNone
        If String.Equals(target, "_blank", StringComparison.OrdinalIgnoreCase) AndAlso Not String.IsNullOrWhiteSpace(rawLink) Then Return ModeExternal
        Return ModeInternal
    End Function

    Public Shared Function NormalizeMode(ByVal mode As String) As String
        Dim value As String = If(mode, String.Empty).Trim().ToLowerInvariant()
        If value = ModeNone OrElse value = ModeExternal Then Return value
        Return ModeInternal
    End Function

    ' Link del sito (relativo o percorso assoluto) sicuro da scrivere in un href.
    Public Shared Function IsSafeLink(ByVal link As String) As Boolean
        If String.IsNullOrEmpty(link) OrElse HasControlOrEdgeSpace(link) Then Return False
        Dim slashed As String = link.Replace("\"c, "/"c)
        If slashed.StartsWith("//", StringComparison.Ordinal) Then Return False
        Dim colon As Integer = slashed.IndexOf(":"c)
        If colon < 0 Then Return True
        Dim boundary As Integer = slashed.IndexOfAny(New Char() {"/"c, "?"c, "#"c})
        Return boundary >= 0 AndAlso boundary < colon
    End Function

    ' I browser tolgono tab e a capo dagli URL e gli spazi ai bordi: un link che ne ha non si scrive.
    Private Shared Function HasControlOrEdgeSpace(ByVal value As String) As Boolean
        If Char.IsWhiteSpace(value(0)) OrElse Char.IsWhiteSpace(value(value.Length - 1)) Then Return True
        For Each ch As Char In value
            Dim code As Integer = AscW(ch)
            If code < &H20 OrElse code = &H7F Then Return True
        Next
        Return False
    End Function

    ' Link esterno: http/https assoluto con :// esplicito, host presente, nessuna credenziale; restituisce l'URL normalizzato e l'host.
    Public Shared Function TryExternal(ByVal rawLink As String, ByRef absoluteLink As String, ByRef host As String) As Boolean
        absoluteLink = String.Empty
        host = String.Empty
        Dim link As String = If(rawLink, String.Empty)
        If link.Length = 0 OrElse HasControlOrEdgeSpace(link) OrElse link.IndexOf("\"c) >= 0 Then Return False
        If Not (link.StartsWith("http://", StringComparison.OrdinalIgnoreCase) OrElse link.StartsWith("https://", StringComparison.OrdinalIgnoreCase)) Then Return False
        Dim parsed As Uri = Nothing
        If Not Uri.TryCreate(link, UriKind.Absolute, parsed) OrElse parsed Is Nothing Then Return False
        If Not (parsed.Scheme = Uri.UriSchemeHttp OrElse parsed.Scheme = Uri.UriSchemeHttps) Then Return False
        If parsed.UserInfo.Length > 0 OrElse String.IsNullOrEmpty(parsed.DnsSafeHost) Then Return False
        absoluteLink = parsed.AbsoluteUri
        host = parsed.DnsSafeHost
        Return True
    End Function

    ' Apertura dell'immagine del banner: div senza collegamento per "No Link", altrimenti a con href e aria-label codificati.
    Public Shared Function OpenTag(ByVal mode As String, ByVal href As String, ByVal label As String, ByVal cssClass As String) As String
        Dim normalized As String = NormalizeMode(mode)
        Dim cls As String = HttpUtility.HtmlEncode(If(cssClass, String.Empty))
        If normalized = ModeNone Then Return "<div class=""" & cls & """>"
        Dim text As String = If(label, String.Empty)
        If normalized = ModeExternal Then text = (text & " " & NewTabText).Trim()
        Return "<a href=""" & HttpUtility.HtmlEncode(If(href, String.Empty)) & """ class=""" & cls & """" & TargetAttributes(normalized) &
               " aria-label=""" & HttpUtility.HtmlEncode(text) & """>"
    End Function

    Public Shared Function CloseTag(ByVal mode As String) As String
        Return If(NormalizeMode(mode) = ModeNone, "</div>", "</a>")
    End Function

    Public Shared Function TargetAttributes(ByVal mode As String) As String
        Return If(NormalizeMode(mode) = ModeExternal, " target=""_blank"" rel=""noopener""", String.Empty)
    End Function

    Public Shared Function NewTabHint(ByVal mode As String) As String
        Return If(NormalizeMode(mode) = ModeExternal, "<span class=""visually-hidden""> " & NewTabText & "</span>", String.Empty)
    End Function

    Public Shared Function HasLink(ByVal mode As String) As Boolean
        Return NormalizeMode(mode) <> ModeNone
    End Function
End Class
