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
        "href", "src", "alt", "title", "class", "target", "rel"
    }

    Private Sub New()
    End Sub

    ' Testo semplice: codificato, a capo come <br />. Testo che sembra HTML: filtrato.
    Public Shared Function NormalizeDescription(ByVal value As String) As String
        If String.IsNullOrEmpty(value) Then Return ""
        Dim s As String = value.Trim()
        Dim looksHtml As Boolean = (s.IndexOf("<"c) >= 0 AndAlso s.IndexOf(">"c) >= 0)
        If looksHtml Then Return Sanitize(s)
        s = HttpUtility.HtmlEncode(s)
        s = s.Replace(vbCrLf, "<br />").Replace(vbLf, "<br />")
        Return "<p>" & s & "</p>"
    End Function

    Public Shared Function Sanitize(ByVal html As String) As String
        If String.IsNullOrEmpty(html) Then Return ""
        Dim input As String = RemoveScriptBlocks(html)
        Try
            Dim doc As New HtmlDocument()
            doc.OptionFixNestedTags = True
            doc.LoadHtml(input)
            Dim output As New StringBuilder()
            For Each child As HtmlNode In doc.DocumentNode.ChildNodes
                AppendNode(output, child)
            Next
            Return output.ToString()
        Catch
            Dim safe As String = HttpUtility.HtmlEncode(input)
            safe = safe.Replace(vbCrLf, "<br />").Replace(vbLf, "<br />")
            Return "<p>" & safe & "</p>"
        End Try
    End Function

    Private Shared Sub AppendNode(ByVal output As StringBuilder, ByVal node As HtmlNode)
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

        output.Append("<").Append(tag)
        AppendAttributes(output, node, tag)
        output.Append(">")
        If VoidTags.Contains(tag) Then Return
        For Each child As HtmlNode In node.ChildNodes
            AppendNode(output, child)
        Next
        output.Append("</").Append(tag).Append(">")
    End Sub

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

    Private Shared Sub AppendAttributes(ByVal output As StringBuilder, ByVal node As HtmlNode, ByVal tag As String)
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
                Case "href", "src"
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
