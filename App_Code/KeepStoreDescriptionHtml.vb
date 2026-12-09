Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Net
Imports System.Text
Imports System.Web
Imports HtmlAgilityPack

' LINK-SANITIZE-SITE-1A. Filtro della descrizione lunga della scheda prodotto (DescrizioneHTML, DescrizioneLunga o Descrizione2), spostato da articolo.aspx.vb.
' Prima il filtro controllava l'albero di HtmlAgilityPack e restituiva InnerHtml: un valore con virgolette (`<img src=x"onerror="...>`) usciva come un
' attributo nuovo, un commento con `--!>` restava grezzo, `&#106;avascript:` e il tab passavano il controllo su `javascript:`, e `rel` aggiunto dentro il
' ciclo degli attributi faceva cadere tutta la descrizione nel ripiego di solo testo. Ora l'uscita si RICOSTRUISCE da zero:
' - tag della lista in minuscolo (br e img senza chiusura); script, iframe, object, embed, link, meta, style tolti con il contenuto; commenti mai;
'   altri tag sostituiti dal loro testo codificato, come prima;
' - attributi della lista (id e name non piu: catturavano gli id della pagina e document.cookie), il primo per nome come nel browser, fra virgolette doppie;
' - href e src decodificati una volta, accettati solo relativi o http/https (StorefrontBannerLinkPolicy) e scritti codificati: il browser rilegge
'   esattamente il valore controllato; un `&#` rimasto dopo la decodifica fa togliere l'attributo;
' - target solo _blank; rel senza opener e con noopener su un link _blank.
' PDP-DESCRIPTION-CLASS-IMG-1A:
' - class non piu ammesso: le classi del tema (stretched-link, position-fixed, w-100 h-100) potevano coprire la pagina;
' - img con un contratto proprio, deciso prima di scrivere il tag (href invariato): le icone si/no delle tabelle delle caratteristiche, riconosciute sul
'   percorso esatto /Images/icecat/yes.png o no.png di qualunque host (la CSP blocca l'host esterno) o relativo, diventano l'asset del sito
'   Public/assets/images/icecat (ICECAT-ASSETS-MOVE-1A: la vecchia cartella Images/icecat non c'e piu) con alt Si/No se vuoto; un percorso relativo e ammesso solo se stretto (lettere, cifre, - _ . ( ), nessun punto nei segmenti intermedi, ultimo
'   segmento png/jpg/jpeg/gif/webp: mai una pagina come logout.aspx). L'URL scritto parte sempre dalla base dell'applicazione (PathInfo). Ogni altra
'   immagine si toglie per intero, senza testo; un link rimasto vuoto non si scrive.
' Prova: Tools\Test-DescriptionHtml.ps1.
Public NotInheritable Class KeepStoreDescriptionHtml

    Private Shared ReadOnly AllowedTags As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase) From {
        "p", "br", "strong", "b", "em", "i", "u",
        "ul", "ol", "li",
        "h1", "h2", "h3", "h4", "h5", "h6",
        "div", "span",
        "table", "thead", "tbody", "tr", "th", "td",
        "a", "img"
    }

    Private Shared ReadOnly DroppedTags As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase) From {
        "script", "iframe", "object", "embed", "link", "meta", "style"
    }

    Private Shared ReadOnly VoidTags As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase) From {"br", "img"}

    Private Shared ReadOnly AllowedAttributes As New List(Of String) From {
        "href", "src", "alt", "title", "target", "rel"
    }

    ' Icone riconosciute: percorso esatto (minuscolo) -> asset del sito (relativo alla base dell'applicazione) e testo alternativo se manca.
    Private Shared ReadOnly ImageAliases As New Dictionary(Of String, String())(StringComparer.Ordinal) From {
        {"/images/icecat/yes.png", New String() {"Public/assets/images/icecat/yes.png", "S" & ChrW(236)}},
        {"/images/icecat/no.png", New String() {"Public/assets/images/icecat/no.png", "No"}}
    }

    Private Shared ReadOnly ImageExtensions As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase) From {"png", "jpg", "jpeg", "gif", "webp"}

    Private Sub New()
    End Sub

    ' Testo semplice: codificato, a capo come <br />. Testo che sembra HTML: filtrato.
    Public Shared Function NormalizeDescription(ByVal value As String) As String
        Return NormalizeDescription(value, CurrentAppBase())
    End Function

    ' appBasePath: base dell'applicazione ("/" o "/sottocartella"), per gli URL delle immagini.
    Public Shared Function NormalizeDescription(ByVal value As String, ByVal appBasePath As String) As String
        If String.IsNullOrEmpty(value) Then Return ""
        Dim s As String = value.Trim()
        Dim looksHtml As Boolean = (s.IndexOf("<"c) >= 0 AndAlso s.IndexOf(">"c) >= 0)
        If looksHtml Then Return Sanitize(s, appBasePath)
        s = HttpUtility.HtmlEncode(s)
        s = s.Replace(vbCrLf, "<br />").Replace(vbLf, "<br />")
        Return "<p>" & s & "</p>"
    End Function

    Public Shared Function Sanitize(ByVal html As String) As String
        Return Sanitize(html, CurrentAppBase())
    End Function

    Public Shared Function Sanitize(ByVal html As String, ByVal appBasePath As String) As String
        If String.IsNullOrEmpty(html) Then Return ""
        Dim appBase As String = NormalizeAppBase(appBasePath)
        Dim input As String = RemoveScriptBlocks(html)
        Try
            Dim doc As New HtmlDocument()
            doc.OptionFixNestedTags = True
            doc.LoadHtml(input)
            Dim output As New StringBuilder()
            For Each child As HtmlNode In doc.DocumentNode.ChildNodes
                AppendNode(output, child, appBase)
            Next
            Return output.ToString()
        Catch
            Dim safe As String = HttpUtility.HtmlEncode(input)
            safe = safe.Replace(vbCrLf, "<br />").Replace(vbLf, "<br />")
            Return "<p>" & safe & "</p>"
        End Try
    End Function

    Private Shared Sub AppendNode(ByVal output As StringBuilder, ByVal node As HtmlNode, ByVal appBase As String)
        If node.NodeType = HtmlNodeType.Comment Then Return
        If node.NodeType = HtmlNodeType.Text Then
            output.Append(CType(node, HtmlTextNode).Text.Replace("<", "&lt;"))
            Return
        End If
        If node.NodeType <> HtmlNodeType.Element Then Return
        If IsDropped(node) Then Return

        Dim tag As String = node.Name.ToLowerInvariant()
        If Not AllowedTags.Contains(tag) Then
            ' Come prima il tag non ammesso lascia soltanto il suo testo, ora decodificato una volta e ricodificato (prima le entita uscivano doppie).
            Dim text As New StringBuilder()
            AppendPlainText(text, node)
            output.Append(HttpUtility.HtmlEncode(WebUtility.HtmlDecode(text.ToString())))
            Return
        End If

        If tag = "img" Then
            Dim defaultAlt As String = Nothing
            Dim source As String = ResolveImageSource(node, appBase, defaultAlt)
            If source Is Nothing Then Return
            output.Append("<img")
            AppendAttribute(output, "src", HttpUtility.HtmlAttributeEncode(source))
            AppendAttributes(output, node, tag, defaultAlt)
            output.Append(">")
            Return
        End If

        Dim inner As New StringBuilder()
        If Not VoidTags.Contains(tag) Then
            For Each child As HtmlNode In node.ChildNodes
                AppendNode(inner, child, appBase)
            Next
        End If
        ' Un link senza contenuto (per esempio rimasto senza la sua immagine) non si scrive: sarebbe un elemento focalizzabile senza nome.
        If tag = "a" AndAlso inner.ToString().Trim().Length = 0 Then Return

        output.Append("<").Append(tag)
        AppendAttributes(output, node, tag, Nothing)
        output.Append(">")
        If VoidTags.Contains(tag) Then Return
        output.Append(inner.ToString())
        output.Append("</").Append(tag).Append(">")
    End Sub

    ' Sorgente di un'immagine: il primo src, come nel browser. Nothing = immagine da togliere.
    Private Shared Function ResolveImageSource(ByVal node As HtmlNode, ByVal appBase As String, ByRef defaultAlt As String) As String
        defaultAlt = Nothing
        Dim raw As String = Nothing
        For Each attribute As HtmlAttribute In node.Attributes
            If String.Equals(attribute.Name, "src", StringComparison.OrdinalIgnoreCase) Then
                raw = If(attribute.Value, String.Empty)
                Exit For
            End If
        Next
        If raw Is Nothing Then Return Nothing
        Dim decoded As String = WebUtility.HtmlDecode(raw).Trim()
        If decoded.Length = 0 OrElse decoded.IndexOf("&#", StringComparison.Ordinal) >= 0 Then Return Nothing

        Dim absolute As Uri = Nothing
        If decoded.IndexOf(":"c) >= 0 Then
            If Not Uri.TryCreate(decoded, UriKind.Absolute, absolute) Then Return Nothing
            If absolute.Scheme <> Uri.UriSchemeHttp AndAlso absolute.Scheme <> Uri.UriSchemeHttps Then Return Nothing
            Dim key As String = absolute.AbsolutePath.ToLowerInvariant()
            Dim entry As String() = Nothing
            If Not ImageAliases.TryGetValue(key, entry) Then Return Nothing
            defaultAlt = entry(1)
            Return appBase & entry(0)
        End If
        ' Le stesse icone scritte con un percorso relativo (Images/icecat/yes.png o /Images/icecat/yes.png): la vecchia cartella non esiste piu.
        Dim relativeEntry As String() = Nothing
        If ImageAliases.TryGetValue(If(decoded.StartsWith("/", StringComparison.Ordinal), decoded, "/" & decoded).ToLowerInvariant(), relativeEntry) Then
            defaultAlt = relativeEntry(1)
            Return appBase & relativeEntry(0)
        End If
        Return SafeRelativeImage(decoded, appBase)
    End Function

    ' Percorso relativo stretto verso un file immagine; mai una pagina, una query, una codifica o una risalita.
    Private Shared Function SafeRelativeImage(ByVal value As String, ByVal appBase As String) As String
        If value.Length > 512 OrElse value.StartsWith("//", StringComparison.Ordinal) Then Return Nothing
        For Each ch As Char In value
            If Not (Char.IsLetterOrDigit(ch) OrElse ch = "/"c OrElse ch = "."c OrElse ch = "-"c OrElse ch = "_"c OrElse ch = "("c OrElse ch = ")"c) Then Return Nothing
        Next
        Dim rooted As Boolean = value.StartsWith("/", StringComparison.Ordinal)
        Dim path As String = If(rooted, value.Substring(1), value)
        Dim segments As String() = path.Split("/"c)
        For i As Integer = 0 To segments.Length - 2
            If segments(i).Length = 0 OrElse segments(i).IndexOf("."c) >= 0 Then Return Nothing
        Next
        Dim last As String = segments(segments.Length - 1)
        Dim dot As Integer = last.LastIndexOf("."c)
        If dot <= 0 OrElse Not ImageExtensions.Contains(last.Substring(dot + 1)) Then Return Nothing
        Return If(rooted, "/" & path, appBase & path)
    End Function

    Private Shared Function CurrentAppBase() As String
        Try
            Return NormalizeAppBase(HttpRuntime.AppDomainAppVirtualPath)
        Catch
            Return "/"
        End Try
    End Function

    Private Shared Function NormalizeAppBase(ByVal value As String) As String
        If String.IsNullOrEmpty(value) OrElse value(0) <> "/"c Then Return "/"
        Return If(value.EndsWith("/", StringComparison.Ordinal), value, value & "/")
    End Function

    Private Shared Function IsDropped(ByVal node As HtmlNode) As Boolean
        Return node.NodeType = HtmlNodeType.Element AndAlso DroppedTags.Contains(node.Name)
    End Function

    ' Testo grezzo dei discendenti, senza commenti e senza i tag tolti con il contenuto.
    Private Shared Sub AppendPlainText(ByVal text As StringBuilder, ByVal node As HtmlNode)
        For Each child As HtmlNode In node.ChildNodes
            If IsDropped(child) Then Continue For
            If child.NodeType = HtmlNodeType.Text Then
                text.Append(CType(child, HtmlTextNode).Text)
            ElseIf child.NodeType = HtmlNodeType.Element Then
                AppendPlainText(text, child)
            End If
        Next
    End Sub

    ' defaultAlt: testo alternativo di un'icona riconosciuta, usato se l'alt manca o e vuoto. Per img il src e gia scritto.
    Private Shared Sub AppendAttributes(ByVal output As StringBuilder, ByVal node As HtmlNode, ByVal tag As String, ByVal defaultAlt As String)
        Dim seen As New HashSet(Of String)(StringComparer.Ordinal)
        Dim isBlank As Boolean = False
        Dim relTokens As List(Of String) = Nothing
        Dim isLink As Boolean = (tag = "a")

        For Each attribute As HtmlAttribute In node.Attributes
            Dim name As String = attribute.Name.ToLowerInvariant()
            If Not AllowedAttributes.Contains(name) Then Continue For
            If Not seen.Add(name) Then Continue For
            Dim raw As String = If(attribute.Value, String.Empty)

            Select Case name
                Case "src"
                    Continue For
                Case "alt"
                    If raw.Trim().Length = 0 AndAlso defaultAlt IsNot Nothing Then
                        AppendAttribute(output, name, HttpUtility.HtmlAttributeEncode(defaultAlt))
                    Else
                        AppendAttribute(output, name, raw.Replace("""", "&quot;"))
                    End If
                Case "href"
                    Dim decoded As String = WebUtility.HtmlDecode(raw)
                    If decoded.IndexOf("&#", StringComparison.Ordinal) >= 0 Then Continue For
                    If Not IsAllowedUrl(decoded) Then Continue For
                    AppendAttribute(output, name, HttpUtility.HtmlAttributeEncode(decoded))
                Case "target"
                    If Not String.Equals(WebUtility.HtmlDecode(raw), "_blank", StringComparison.OrdinalIgnoreCase) Then Continue For
                    isBlank = True
                    AppendAttribute(output, name, "_blank")
                Case "rel"
                    relTokens = New List(Of String)(WebUtility.HtmlDecode(raw).Split(New Char() {" "c, ChrW(9), ChrW(10), ChrW(12), ChrW(13)}, StringSplitOptions.RemoveEmptyEntries))
                Case Else
                    AppendAttribute(output, name, raw.Replace("""", "&quot;"))
            End Select
        Next

        If defaultAlt IsNot Nothing AndAlso Not seen.Contains("alt") Then AppendAttribute(output, "alt", HttpUtility.HtmlAttributeEncode(defaultAlt))

        ' rel dopo il ciclo: mai modificare la collezione degli attributi mentre la si scorre.
        If relTokens Is Nothing Then relTokens = New List(Of String)()
        relTokens.RemoveAll(Function(t) String.Equals(t, "opener", StringComparison.OrdinalIgnoreCase))
        If isBlank AndAlso isLink AndAlso Not relTokens.Contains("noopener") Then relTokens.Add("noopener")
        If relTokens.Count > 0 Then AppendAttribute(output, "rel", HttpUtility.HtmlAttributeEncode(String.Join(" ", relTokens.ToArray())))
    End Sub

    Private Shared Function IsAllowedUrl(ByVal decoded As String) As Boolean
        If StorefrontBannerLinkPolicy.IsSafeLink(decoded) Then Return True
        Dim absoluteLink As String = Nothing
        Dim host As String = Nothing
        Return StorefrontBannerLinkPolicy.TryExternal(decoded, absoluteLink, host)
    End Function

    Private Shared Sub AppendAttribute(ByVal output As StringBuilder, ByVal name As String, ByVal encodedValue As String)
        output.Append(" ").Append(name).Append("=""").Append(encodedValue).Append("""")
    End Sub

    ' Ripiego prima del parser (come prima): toglie i blocchi <script>...</script> anche se il parser li vedesse diversamente.
    Private Shared Function RemoveScriptBlocks(ByVal html As String) As String
        If String.IsNullOrEmpty(html) Then Return ""
        Try
            Dim lower As String = html.ToLowerInvariant()
            Dim start As Integer = lower.IndexOf("<script", StringComparison.Ordinal)
            While start >= 0
                Dim endTag As Integer = lower.IndexOf("</script>", start, StringComparison.Ordinal)
                If endTag < 0 Then Exit While
                html = html.Remove(start, endTag + 9 - start)
                lower = html.ToLowerInvariant()
                start = lower.IndexOf("<script", StringComparison.Ordinal)
            End While
        Catch
        End Try
        Return html
    End Function
End Class
