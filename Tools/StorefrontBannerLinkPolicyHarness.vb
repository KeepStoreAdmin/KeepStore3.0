Option Strict On
Option Explicit On

Imports System

' Harness del task HOME-BANNER-TARGET-1A: StorefrontBannerLinkPolicy REALE.
' Il banner fa quello che dice il gestionale (frmBannerV2: "No Link" _self, "Link Interno" _parent, "Link Esterno" _blank)
' e nessun link del banner porta a javascript: o fuori dal sito senza la scelta "Link Esterno".
Module StorefrontBannerLinkPolicyHarness
    Private _failures As Integer

    Private Sub Check(ByVal condition As Boolean, ByVal code As String)
        If condition Then
            Console.WriteLine("PASS " & code)
        Else
            _failures += 1
            Console.WriteLine("FAIL " & code)
        End If
    End Sub

    Private Sub Mode(ByVal target As String, ByVal link As String, ByVal expected As String, ByVal code As String)
        Dim actual As String = StorefrontBannerLinkPolicy.ResolveMode(target, link)
        Check(String.Equals(actual, expected, StringComparison.Ordinal), code & " (" & actual & ")")
    End Sub

    Private Sub Safe(ByVal link As String, ByVal expected As Boolean, ByVal code As String)
        Check(StorefrontBannerLinkPolicy.IsSafeLink(link) = expected, code)
    End Sub

    Private Sub External(ByVal link As String, ByVal expected As String, ByVal expectedHost As String, ByVal code As String)
        Dim absoluteLink As String = "sporco"
        Dim host As String = "sporco"
        Dim ok As Boolean = StorefrontBannerLinkPolicy.TryExternal(link, absoluteLink, host)
        If expected Is Nothing Then
            Check(Not ok AndAlso absoluteLink = String.Empty AndAlso host = String.Empty, code & " (" & absoluteLink & ")")
        Else
            Check(ok AndAlso absoluteLink = expected AndAlso host = expectedHost, code & " (" & absoluteLink & " " & host & ")")
        End If
    End Sub

    Function Main() As Integer
        Dim tabChar As String = ChrW(9)

        ' Modo del link dal campo Target del gestionale.
        Mode("_self", "articoli.aspx", "none", "R01 No Link: nessun collegamento anche con un link")
        Mode(" _SELF ", "", "none", "R02 No Link con spazi e maiuscole")
        Mode("_blank", "https://example.org/a", "external", "R03 Link Esterno")
        Mode(" _Blank ", "/x", "external", "R04 Link Esterno con spazi e maiuscole")
        Mode("_blank", "", "internal", "R05 Link Esterno senza link: interno")
        Mode("_blank", "   ", "internal", "R06 Link Esterno con link di soli spazi: interno")
        Mode("_parent", "articoli.aspx", "internal", "R07 Link Interno")
        Mode(Nothing, "articoli.aspx", "internal", "R08 Target NULL: interno come oggi")
        Mode("", "articoli.aspx", "internal", "R09 Target vuoto: interno")
        Mode("_top", "articoli.aspx", "internal", "R10 valore sconosciuto: interno")

        ' Controllo finale dei link del sito.
        Safe("articoli.aspx", True, "L01 pagina relativa")
        Safe("articoli.aspx?q=a:b", True, "L02 due punti nella query")
        Safe("/articolo.aspx?id=1", True, "L03 percorso assoluto del sito")
        Safe("articolo.aspx#x:y", True, "L04 due punti nel frammento")
        Safe("/Public/a b.png", True, "L05 spazio interno")
        Safe("", False, "L06 vuoto")
        Safe(Nothing, False, "L07 Nothing")
        Safe("java" & tabChar & "script:alert(1)", False, "L08 javascript con tab")
        Safe("http:outside.example/x", False, "L09 http senza barre")
        Safe("//evil.example/x", False, "L10 protocol-relative")
        Safe("/" & tabChar & "/evil.example", False, "L11 barra tab barra")
        Safe("x:y", False, "L12 schema sconosciuto")
        Safe("javascript:alert(1)", False, "L13 javascript")
        Safe("mailto:a@b.example", False, "L14 mailto")
        Safe(" //evil.example", False, "L15 spazio iniziale prima di //")
        Safe("/\evil.example", False, "L16 barra rovesciata come seconda barra")
        Safe("a" & ChrW(127) & "b", False, "L17 DEL")
        Safe("/a" & ChrW(10) & "b", False, "L18 a capo")
        Safe("articoli.aspx ", False, "L19 spazio finale")

        ' Link esterno: solo http/https assoluto con :// esplicito, host, nessuna credenziale, nessun controllo.
        External("https://example.org/p?q=1", "https://example.org/p?q=1", "example.org", "E01 https")
        External("http://example.org", "http://example.org/", "example.org", "E02 http senza percorso")
        External("HTTPS://Example.org/x", "https://example.org/x", "example.org", "E03 maiuscole")
        External("https://user:pw@example.org/", Nothing, Nothing, "E04 credenziali")
        External("http:example.org/x", Nothing, Nothing, "E05 http senza //")
        External("ftp://example.org/", Nothing, Nothing, "E06 ftp")
        External("javascript:alert(1)", Nothing, Nothing, "E07 javascript")
        External("https://exa" & tabChar & "mple.org/", Nothing, Nothing, "E08 tab nell'host")
        External("/relativo", Nothing, Nothing, "E09 relativo")
        External("https:///x", Nothing, Nothing, "E10 host vuoto")
        External("https://example.org/a\b", Nothing, Nothing, "E11 barra rovesciata")
        External("", Nothing, Nothing, "E12 vuoto")
        External(Nothing, Nothing, Nothing, "E13 Nothing")
        External(" https://example.org/", Nothing, Nothing, "E14 spazio iniziale")
        External("https:\example.org/x", Nothing, Nothing, "E15 barra rovesciata dopo lo schema")

        ' Tag dell'immagine, pulsante e testo per i lettori di schermo.
        Check(StorefrontBannerLinkPolicy.OpenTag("none", "/x", "Cap", "ks-home-hero-media") = "<div class=""ks-home-hero-media"">", "T01 No Link: div senza href e senza aria-label")
        Check(StorefrontBannerLinkPolicy.OpenTag("internal", "articoli.aspx?q=ks'hero&a=1", "Cap ""x""", "c") =
              "<a href=""articoli.aspx?q=ks&#39;hero&amp;a=1"" class=""c"" aria-label=""Cap &quot;x&quot;"">", "T02 interno codificato")
        Check(StorefrontBannerLinkPolicy.OpenTag("external", "https://example.org/?a=1&b=2", "Cap", "c") =
              "<a href=""https://example.org/?a=1&amp;b=2"" class=""c"" target=""_blank"" rel=""noopener"" aria-label=""Cap (si apre in una nuova scheda)"">", "T03 esterno con nuova scheda")
        Check(StorefrontBannerLinkPolicy.OpenTag("bogus", "a.aspx", "Cap", "c") = "<a href=""a.aspx"" class=""c"" aria-label=""Cap"">", "T04 modo sconosciuto: interno")
        Check(StorefrontBannerLinkPolicy.CloseTag("none") = "</div>" AndAlso StorefrontBannerLinkPolicy.CloseTag("internal") = "</a>" AndAlso
              StorefrontBannerLinkPolicy.CloseTag("external") = "</a>" AndAlso StorefrontBannerLinkPolicy.CloseTag(Nothing) = "</a>", "T05 chiusura coerente")
        Check(StorefrontBannerLinkPolicy.TargetAttributes("external") = " target=""_blank"" rel=""noopener""" AndAlso
              StorefrontBannerLinkPolicy.TargetAttributes("internal") = String.Empty AndAlso StorefrontBannerLinkPolicy.TargetAttributes("none") = String.Empty, "T06 target solo per l'esterno")
        Check(StorefrontBannerLinkPolicy.NewTabHint("external") = "<span class=""visually-hidden""> (si apre in una nuova scheda)</span>" AndAlso
              StorefrontBannerLinkPolicy.NewTabHint("internal") = String.Empty, "T07 avviso nuova scheda solo per l'esterno")
        Check(Not StorefrontBannerLinkPolicy.HasLink("none") AndAlso StorefrontBannerLinkPolicy.HasLink("internal") AndAlso
              StorefrontBannerLinkPolicy.HasLink("external") AndAlso StorefrontBannerLinkPolicy.HasLink(Nothing), "T08 pulsante solo con un link")

        Console.WriteLine(If(_failures = 0, "HARNESS_PASS", "HARNESS_FAIL " & _failures.ToString()))
        Return If(_failures = 0, 0, 1)
    End Function
End Module
