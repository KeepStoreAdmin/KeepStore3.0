Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic

' SITE-BANNER-CART-1A: collaudo della classe pura App_Code/StorefrontCartBanner.vb (compilata con StorefrontBannerLinkPolicy.vb).
' Esce con 0 se tutti i casi passano; stampa FAIL <codice> per ogni caso sbagliato.
Module StorefrontCartBannerHarness
    Private failures As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal code As String)
        If Not ok Then
            failures += 1
            Console.WriteLine("FAIL " & code)
        End If
    End Sub

    Private Function OwnHost(ByVal host As String) As Boolean
        Return String.Equals(host, "www.negozio.test", StringComparison.OrdinalIgnoreCase)
    End Function

    Private Function ToAbsolute(ByVal path As String) As String
        Return "/" & path.TrimStart("~"c, "/"c)
    End Function

    Private Function Link(ByVal raw As String, ByVal target As String, ByRef mode As String) As String
        Dim href As String = Nothing
        StorefrontCartBanner.ResolveLink(raw, target, AddressOf OwnHost, AddressOf ToAbsolute, mode, href)
        Return href
    End Function

    Sub Main()
        Dim mode As String = Nothing
        Check(Link("articoli.aspx?q=a", "_parent", mode) = "articoli.aspx?q=a" AndAlso mode = StorefrontBannerLinkPolicy.ModeInternal, "K01 link interno")
        Check(Link("articoli.aspx?q=a", "_self", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K02 No Link")
        Check(Link("", "_parent", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K03 link vuoto: nessun collegamento (contratto)")
        Check(Link("   ", "_blank", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K04 link di soli spazi")
        Check(Link("https://example.org/x", "_blank", mode) = "https://example.org/x" AndAlso mode = StorefrontBannerLinkPolicy.ModeExternal, "K05 link esterno")
        Check(Link("https://example.org/x", "_parent", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K06 altro dominio senza Link Esterno")
        Check(Link("https://www.negozio.test/articoli.aspx?q=b", "_blank", mode) = "/articoli.aspx?q=b" AndAlso mode = StorefrontBannerLinkPolicy.ModeInternal, "K07 proprio dominio = percorso del sito")
        Check(Link("java" & ChrW(9) & "script:alert(1)", "_parent", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K08 java<TAB>script")
        Check(Link("javascript:alert(1)", "_blank", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K09 javascript")
        Check(Link("http:example.org", "_parent", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K10 http:host")
        Check(Link("//example.org/x", "_parent", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K11 //host")
        Check(Link("/" & ChrW(9) & "/example.org", "_parent", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K12 /<TAB>/host")
        Check(Link("~/articoli.aspx", "_parent", mode) = "/articoli.aspx" AndAlso mode = StorefrontBannerLinkPolicy.ModeInternal, "K13 percorso con tilde")
        Check(Link("https://user:pw@example.org/", "_blank", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K14 credenziali nell'URL")
        Check(Link("articoli.aspx?q=a&amp;b=1", "_parent", mode) = "articoli.aspx?q=a&b=1", "K15 entita del gestionale decodificate")
        Check(Link("https:\\example.org\x", "_parent", mode) = String.Empty AndAlso mode = StorefrontBannerLinkPolicy.ModeNone, "K16 barre rovesciate verso un altro dominio")
        Check(Link("https:\\www.negozio.test\articoli.aspx", "_parent", mode) = "/articoli.aspx" AndAlso mode = StorefrontBannerLinkPolicy.ModeInternal, "K17 barre rovesciate verso il proprio dominio")

        Check(StorefrontCartBanner.IsPlainImageName("carrello-promo.jpg"), "I01 nome semplice")
        For Each bad As String In New String() {"", "   ", "/Public/x.jpg", "../web.config", "a/b.jpg", "a\b.jpg", "http://example.org/x.jpg", "https:x.jpg", "x" & ChrW(34) & ".jpg", "c:x.jpg", "x..jpg", "x.jpg?v=1", " x.jpg"}
            Check(Not StorefrontCartBanner.IsPlainImageName(bad), "I02 nome rifiutato: " & bad.Replace(ChrW(34), "<q>"))
        Next

        Dim view As New StorefrontCartBannerView()
        view.Title = "Titolo <b>"
        view.Subtitle = "Sotto & sopra"
        view.LinkMode = StorefrontBannerLinkPolicy.ModeExternal
        view.LinkUrl = "https://example.org/a?b=1&c=""2"""
        view.ButtonText = "Vai"
        view.ImageUrl = "/Public/assets/images/banner/light/abc.jpg"
        view.ImageWidth = 320
        view.ImageHeight = 160
        Dim html As String = StorefrontCartBanner.Render(view)
        Check(html.StartsWith("<aside class=""ks-cart-banner"" aria-label=""In evidenza"">", StringComparison.Ordinal), "R01 contenitore")
        Check(html.Contains("<p class=""ks-cart-banner-title"">Titolo &lt;b&gt;</p>") AndAlso Not html.Contains("<b>"), "R02 titolo codificato")
        Check(html.Contains("<p class=""ks-cart-banner-copy"">Sotto &amp; sopra</p>"), "R03 sottotitolo codificato")
        Check(html.Contains("src=""/Public/assets/images/banner/light/abc.jpg"" width=""320"" height=""160"" loading=""lazy"" decoding=""async"" alt=""Titolo &lt;b&gt;"""), "R04 immagine pigra con misure e testo alternativo")
        Check(html.Contains("href=""https://example.org/a?b=1&amp;c=&quot;2&quot;"" class=""tf-btn btn-line ks-cart-banner-cta"" target=""_blank"" rel=""noopener"">"), "R05 pulsante esterno codificato")
        Check(html.Contains("<span>Vai</span><span class=""visually-hidden""> (si apre in una nuova scheda)</span></a>"), "R06 testo del pulsante e nuova scheda annunciata")

        view.LinkMode = StorefrontBannerLinkPolicy.ModeNone
        view.LinkUrl = String.Empty
        view.ImageUrl = String.Empty
        view.Subtitle = String.Empty
        html = StorefrontCartBanner.Render(view)
        Check(Not html.Contains("<a ") AndAlso Not html.Contains("<img") AndAlso Not html.Contains("ks-cart-banner-copy"), "R07 solo testo: niente immagine, sottotitolo vuoto e pulsante")

        view.Title = String.Empty
        Check(StorefrontCartBanner.Render(view) = String.Empty, "R08 senza titolo nessun banner")

        view.Title = "T"
        view.LinkMode = StorefrontBannerLinkPolicy.ModeInternal
        view.LinkUrl = "articoli.aspx"
        view.ButtonText = String.Empty
        html = StorefrontCartBanner.Render(view)
        Check((html.Contains("<span>Scopri di pi&#249;</span></a>") OrElse html.Contains("<span>Scopri di pi" & ChrW(249) & "</span></a>")) AndAlso Not html.Contains("target="), "R09 testo calcolato del pulsante interno")
        ' SITE-BANNER-CLICK-1A: con l'id del banner il contenitore lo porta per il conteggio dei click; senza id nessun attributo (R01).
        view.BannerId = 900321
        html = StorefrontCartBanner.Render(view)
        Check(html.StartsWith("<aside class=""ks-cart-banner"" data-ks-banner-id=""900321"" aria-label=""In evidenza"">", StringComparison.Ordinal), "R10 id del banner sul contenitore")

        Check(StorefrontCartBanner.CleanText("  a" & vbCrLf & "  b  ") = "a b", "T01 spazi compattati")
        Check(StorefrontCartBanner.CleanText("https://x.it") = String.Empty, "T02 un indirizzo non e un titolo")
        Check(StorefrontCartBanner.CleanText("&egrave; ok") = ChrW(232) & " ok", "T03 entita decodificate")

        If failures = 0 Then Console.WriteLine("HARNESS_OK")
        Environment.Exit(If(failures = 0, 0, 1))
    End Sub
End Module
