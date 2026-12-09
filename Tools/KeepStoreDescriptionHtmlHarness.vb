Option Strict On
Option Explicit On

Imports System
Imports System.Text.RegularExpressions

' LINK-SANITIZE-SITE-1A. Prova unitaria del filtro della descrizione HTML della scheda prodotto (App_Code\KeepStoreDescriptionHtml.vb, compilato con
' App_Code\StorefrontBannerLinkPolicy.vb, HtmlAgilityPack del Bin e questo file da Tools\Test-DescriptionHtml.ps1). Ogni uscita deve rispettare la
' grammatica ammessa: tolti i tag della lista con attributi della lista fra virgolette doppie senza " ne <, non resta alcun <. Ultima riga: DESCRIPTION_HTML_UNIT failures=N.
' PDP-DESCRIPTION-CLASS-IMG-1A: class non piu ammesso; img solo con le icone si/no riconosciute (asset del sito, base dell'applicazione) o con un
' percorso relativo stretto verso un file immagine; ogni altra immagine tolta per intero; un link rimasto vuoto non si scrive.
Public Module KeepStoreDescriptionHtmlHarness
    Private failures As Integer = 0
    Private ReadOnly TagRx As New Regex("</?(p|br|strong|b|em|i|u|ul|ol|li|h1|h2|h3|h4|h5|h6|div|span|table|thead|tbody|tr|th|td|a|img)( (href|src|alt|title|target|rel)=""[^""<]*"")*>", RegexOptions.CultureInvariant)

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        If ok Then
            Console.WriteLine("ok " & name)
        Else
            failures += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function Grammar(ByVal html As String) As Boolean
        Return TagRx.Replace(html, "").IndexOf("<"c) < 0
    End Function

    Private Function S(ByVal html As String) As String
        Dim o As String = KeepStoreDescriptionHtml.NormalizeDescription(html)
        If Not Grammar(o) Then Check(False, "grammatica dell'uscita per [" & html & "] -> [" & o & "]")
        Return o
    End Function

    Private Function B(ByVal html As String, ByVal appBase As String) As String
        Dim o As String = KeepStoreDescriptionHtml.NormalizeDescription(html, appBase)
        If Not Grammar(o) Then Check(False, "grammatica dell'uscita per [" & html & "] -> [" & o & "]")
        Return o
    End Function

    Private Function HasAttr(ByVal o As String, ByVal attr As String) As Boolean
        Return o.IndexOf(" " & attr & "=", StringComparison.OrdinalIgnoreCase) >= 0
    End Function

    Public Function Main() As Integer
        Try
            ' link e immagini pericolosi: l'attributo sparisce
            Dim bad() As String = {"javascript:alert(1)", "JaVaScRiPt:alert(1)", "&#106;avascript:alert(1)", "&#x6A;avascript:alert(1)", "&#106avascript:alert(1)",
                                   "java&#9;script:alert(1)", "java" & vbTab & "script:alert(1)", "java&Tab;script:alert(1)", " javascript:alert(1)",
                                   "vbscript:msgbox(1)", "data:text/html,<b>x</b>", "//evil.example/x", "http:evil.example", "\\evil.example\x", "&amp;#106;avascript:x",
                                   "java" & vbLf & "script:alert(1)", "https://user:pw@evil.example/"}
            For Each b As String In bad
                Dim o As String = S("<p><a href=""" & b & """>x</a><img src=""" & b & """></p>")
                Check(Not HasAttr(o, "href") AndAlso Not HasAttr(o, "src"), "url rifiutato [" & b.Replace(vbTab, "<TAB>").Replace(vbLf, "<LF>") & "] -> " & o)
            Next
            ' &colon; non decodificato da .NET: resta un percorso relativo innocuo, scritto codificato (il browser vede la stringa controllata)
            Dim c As String = S("<a href=""javascript&colon;alert(1)"">x</a>")
            Check(c.Contains("href=""javascript&amp;colon;alert(1)""") OrElse Not HasAttr(c, "href"), "&colon; mai riscritto grezzo -> " & c)

            ' valori con virgolette: nessun attributo nuovo
            Dim q1 As String = S("<img src=x""onerror=""alert(1)>")
            Check(q1.IndexOf("onerror", StringComparison.OrdinalIgnoreCase) < 0 OrElse q1.Contains("&quot;onerror"), "src con virgolette non crea onerror -> " & q1)
            Dim q2 As String = S("<p title=x""onclick=""alert(1)>t</p>")
            Check(q2 = "<p title=""x&quot;onclick=&quot;alert(1)"">t</p>", "title con virgolette resta dentro il valore -> " & q2)
            ' commenti mai scritti
            Dim cm As String = S("<p>a<!-- --!><img src=x onerror=alert(1)> -->b</p>")
            Check(cm = "<p>ab</p>", "commento con --!> tolto -> " & cm)
            ' on*, id, name, style, attributi sconosciuti tolti
            Dim at As String = S("<div id=""prd-review"" name=""cookie"" onclick=""x()"" style=""position:fixed"" data-x=""1"" class=""c1"">t</div>")
            Check(at = "<div>t</div>", "id, name, on*, style, data- e class tolti -> " & at)
            ' attributo doppio: vale il primo, come nel browser
            Dim dup As String = S("<a href=""/buono.aspx"" href=""javascript:alert(1)"">x</a>")
            Check(dup = "<a href=""/buono.aspx"">x</a>", "href doppio: solo il primo -> " & dup)
            Dim dup2 As String = S("<a href=""javascript:alert(1)"" href=""/buono.aspx"">x</a>")
            Check(dup2 = "<a>x</a>", "href doppio col primo pericoloso: nessun href -> " & dup2)
            ' target e rel
            Dim t1 As String = S("<p>a <a href=""https://www.example.com/x"" target=""_blank"">l</a> b</p>")
            Check(t1 = "<p>a <a href=""https://www.example.com/x"" target=""_blank"" rel=""noopener"">l</a> b</p>", "_blank senza rel: aggiunto noopener, descrizione ancora HTML -> " & t1)
            Dim t2 As String = S("<a href=""/x"" target=""_blank"" rel=""opener nofollow"">l</a>")
            Check(t2 = "<a href=""/x"" target=""_blank"" rel=""nofollow noopener"">l</a>", "rel=opener tolto e noopener aggiunto -> " & t2)
            Dim t3 As String = S("<a href=""/x"" target=""_self"">l</a>")
            Check(t3 = "<a href=""/x"">l</a>", "target diverso da _blank tolto -> " & t3)
            ' tag pericolosi e non ammessi
            Check(S("<p>a<script>alert(1)</script>b</p>") = "<p>ab</p>", "script tolto")
            Check(S("<p>a<iframe src=""//x""></iframe>b</p>") = "<p>ab</p>", "iframe tolto")
            Check(S("<p>a<style>p{}</style>b</p>") = "<p>ab</p>", "style tolto")
            Check(S("<p>x<font color=""red"">rosso</font>y</p>") = "<p>xrossoy</p>", "tag non ammesso: resta il testo -> " & S("<p>x<font color=""red"">rosso</font>y</p>"))
            Check(S("<p>x<font></font>y</p>") = "<p>xy</p>", "tag vuoto non ammesso senza caduta nel ripiego")
            Check(S("<p><font>Unit&agrave; &lt;b&gt;</font></p>") = "<p>Unit&#224; &lt;b&gt;</p>", "tag non ammesso: entita decodificate una volta, nessun markup -> " & S("<p><font>Unit&agrave; &lt;b&gt;</font></p>"))
            Check(S("<svg><a href=""javascript:alert(1)"">x</a></svg>").IndexOf("javascript", StringComparison.OrdinalIgnoreCase) < 0, "svg con link: niente javascript")

            ' casi buoni invariati
            Check(S("<p><a href=""https://www.example.com/p?a=1&amp;b=2"">l</a></p>") = "<p><a href=""https://www.example.com/p?a=1&amp;b=2"">l</a></p>", "link esterno con &amp; invariato")
            Check(S("<p><a href=""/p.aspx?a=1&b=2"">l</a></p>") = "<p><a href=""/p.aspx?a=1&amp;b=2"">l</a></p>", "& nudo nella query: link tenuto e codificato")
            Check(S("<p><a href=""articolo.aspx?id=5"">l</a></p>") = "<p><a href=""articolo.aspx?id=5"">l</a></p>", "link relativo invariato")
            Check(S("<p>a<img src=""https://img.example.com/a.jpg"" alt=""Foto &egrave;"">b</p>") = "<p>ab</p>", "immagine esterna tolta per intero, alt mai come testo -> " & S("<p>a<img src=""https://img.example.com/a.jpg"" alt=""Foto &egrave;"">b</p>"))
            Check(S("<P>Uno<BR/>Due &amp; tre &egrave; <b>4</b></P>") = "<p>Uno<br>Due &amp; tre &egrave; <b>4</b></p>", "maiuscole, br e entita del testo -> " & S("<P>Uno<BR/>Due &amp; tre &egrave; <b>4</b></P>"))
            Check(S("<ul><li>a</li><li>b</li></ul>") = "<ul><li>a</li><li>b</li></ul>", "elenco invariato")
            Check(S("<table><tbody><tr><td class=""x"">1</td></tr></tbody></table>") = "<table><tbody><tr><td>1</td></tr></tbody></table>", "tabella invariata senza class")
            Check(S("<p>a < b e c > d</p>").IndexOf("< b", StringComparison.Ordinal) < 0, "minore nel testo codificato")
            ' PDP-DESCRIPTION-CLASS-IMG-1A: classi del tema mai attive
            Dim cl As String = S("<a href=""https://www.example.com/"" class=""stretched-link position-fixed w-100 h-100"">x</a>")
            Check(Not HasAttr(cl, "class"), "class del tema tolta -> " & cl)
            ' icone si/no riconosciute sul percorso esatto, qualunque host: asset del sito, alt Si/No se vuoto, query e frammento mai copiati
            Dim si As String = "S" & ChrW(236)
            Dim y1 As String = S("<td><img alt="""" src=""http://www.example.com/Images/icecat/yes.png""></td>")
            Check(y1 = "<td><img src=""/Public/assets/images/icecat/yes.png"" alt=""" & si & """></td>", "icona si -> " & y1)
            Dim n1 As String = S("<td><img src=""http://192.0.2.7/IMAGES/ICECAT/NO.PNG?x=1#f""></td>")
            Check(n1 = "<td><img src=""/Public/assets/images/icecat/no.png"" alt=""No""></td>", "icona no, maiuscole, query e frammento -> " & n1)
            Dim y2 As String = S("<td><img src=""https://h.example/Images/icecat/yes.png"" alt=""Disponibile""></td>")
            Check(y2 = "<td><img src=""/Public/assets/images/icecat/yes.png"" alt=""Disponibile""></td>", "alt significativo conservato -> " & y2)
            Dim y3 As String = B("<td><img src=""http://www.example.com/Images/icecat/yes.png""></td>", "/shop")
            Check(y3 = "<td><img src=""/shop/Public/assets/images/icecat/yes.png"" alt=""" & si & """></td>", "base dell'applicazione in sottocartella -> " & y3)
            Dim y4 As String = S("<td><img src=""http://www.example.com/altro/yes.png""></td>")
            Check(y4 = "<td></td>", "stesso nome di file in un altro percorso: tolta -> " & y4)
            Dim y5 As String = S("<td><img src=""http://www.example.com/x/Images/icecat/yes.png""></td>")
            Check(y5 = "<td></td>", "percorso diverso con la stessa coda: tolta -> " & y5)
            ' ICECAT-ASSETS-MOVE-1A: le stesse icone scritte con un percorso relativo vanno alla nuova cartella, mai a Images/icecat
            Dim y6 As String = S("<td><img src=""Images/icecat/yes.png""></td>")
            Check(y6 = "<td><img src=""/Public/assets/images/icecat/yes.png"" alt=""" & si & """></td>", "icona si relativa -> " & y6)
            Dim y7 As String = B("<td><img src=""/IMAGES/icecat/No.png"" alt=""""></td>", "/shop")
            Check(y7 = "<td><img src=""/shop/Public/assets/images/icecat/no.png"" alt=""No""></td>", "icona no radicata in sottocartella -> " & y7)
            Dim y8 As String = S("<td><img src=""//Images/icecat/yes.png""></td>")
            Check(y8 = "<td></td>", "doppia barra: host esterno, tolta -> " & y8)
            Dim y9 As String = S("<td><img src=""Images/icecat/bk.jpg""></td>")
            Check(y9 = "<td><img src=""/Images/icecat/bk.jpg""></td>", "altro file relativo: regola del relativo stretto -> " & y9)
            ' immagini relative: solo percorso stretto verso un file immagine
            Check(S("<p><img src=""/Public/img/a.png"" alt=""A""></p>") = "<p><img src=""/Public/img/a.png"" alt=""A""></p>", "relativo radicato verso un png tenuto")
            Dim r1 As String = B("<p><img src=""img/b-1_(2).JPG""></p>", "/shop/")
            Check(r1 = "<p><img src=""/shop/img/b-1_(2).JPG""></p>", "relativo al documento scritto con la base dell'applicazione -> " & r1)
            Dim r2 As String = S("<p><img src=""img/b.webp""></p>")
            Check(r2 = "<p><img src=""/img/b.webp""></p>", "relativo con base radice -> " & r2)
            Dim badImg() As String = {"/logout.aspx", "logout.aspx", "logout.aspx/x.png", "/logout%2Easpx", "logout%2Easpx/x.png", "a\b.png", "/x.png?y=1", "/x.png#f",
                                      "../a.png", "/a/./b.png", "/a/../b.png", "//evil.example/x.png", "data:image/png;base64,AAAA", "/x.svg", "/x", "/img/", "",
                                      "http://www.example.com/a.png", "https:/Images/icecat/yes.png", "/a b.png", "/a&b.png", "javascript:x.png"}
            For Each b2 As String In badImg
                Dim o2 As String = S("<p>a<img src=""" & b2 & """>b</p>")
                Check(o2 = "<p>ab</p>", "immagine non ammessa tolta [" & b2 & "] -> " & o2)
            Next
            Check(S("<p>a<img alt=""x"">b</p>") = "<p>ab</p>", "img senza src tolta")
            ' src doppio: vale il primo, anche se rifiutato
            Check(S("<p><img src=""/a.png"" src=""http://h/Images/icecat/yes.png""></p>") = "<p><img src=""/a.png""></p>", "src doppio: il primo")
            Check(S("<p>a<img src=""javascript:x"" src=""/a.png"">b</p>") = "<p>ab</p>", "src doppio col primo rifiutato: immagine tolta")
            ' link rimasto vuoto dopo la rimozione: non si scrive; link con testo resta
            Dim lk As String = S("<p><a href=""https://www.example.com/""><img src=""http://www.example.com/x.png"" alt=""image""></a>Testo</p>")
            Check(lk = "<p>Testo</p>", "link rimasto vuoto tolto, alt mai come testo -> " & lk)
            Dim lk2 As String = S("<p><a href=""/p.aspx""><img src=""http://h/x.png"">Vai</a></p>")
            Check(lk2 = "<p><a href=""/p.aspx"">Vai</a></p>", "link con testo tenuto -> " & lk2)
            ' href invariati: un link relativo verso una pagina resta link
            Check(S("<p><a href=""/logout.aspx"">x</a></p>") = "<p><a href=""/logout.aspx"">x</a></p>", "href relativo invariato")
            ' testo semplice e vuoto
            Check(KeepStoreDescriptionHtml.NormalizeDescription("Riga 1" & vbLf & "Riga 2 & tre") = "<p>Riga 1<br />Riga 2 &amp; tre</p>", "testo semplice codificato con a capo")
            Check(KeepStoreDescriptionHtml.NormalizeDescription(Nothing) = "", "Nothing -> vuoto")
            Check(KeepStoreDescriptionHtml.NormalizeDescription("   ") = "<p></p>", "spazi -> paragrafo vuoto come prima")
            Check(S("<p>a<font><style>p{color:red}</style>t</font>b</p>") = "<p>atb</p>", "style dentro un tag non ammesso: tolto anche il suo testo")
        Catch ex As Exception
            failures += 1
            Console.WriteLine("FAIL eccezione " & ex.GetType().Name & ": " & ex.Message)
        End Try
        Console.WriteLine("DESCRIPTION_HTML_UNIT failures=" & failures.ToString())
        Return If(failures = 0, 0, 1)
    End Function
End Module
