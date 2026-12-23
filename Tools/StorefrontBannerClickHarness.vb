Option Strict On
Option Explicit On

Imports System

' SITE-BANNER-CLICK-1A: collaudo delle regole pure (App_Code/StorefrontBannerClickPolicy.vb). Esce con 1 se un caso fallisce.
Module StorefrontBannerClickHarness
    Private _failed As Integer = 0

    Private Sub Check(ByVal condition As Boolean, ByVal code As String)
        If Not condition Then
            _failed += 1
            Console.WriteLine("FAIL " & code)
        End If
    End Sub

    Private Function Same(ByVal site As String, ByVal origin As String) As Boolean
        Return StorefrontBannerClickPolicy.IsSameOrigin(site, origin, "https", "www.negozio.test", 18843)
    End Function

    Private Function Body(ByVal text As String) As Integer
        Dim id As Integer = -1
        If Not StorefrontBannerClickPolicy.TryParseBody(text, id) Then Return -1
        Return id
    End Function

    Function Main() As Integer
        Dim own As String = "https://www.negozio.test:18843"
        Check(Same("same-origin", own), "O01 stessa origine con le due intestazioni")
        Check(Same("", own), "O02 solo Origin uguale")
        Check(Same("same-origin", Nothing), "O03 solo Sec-Fetch-Site same-origin")
        Check(Not Same("", ""), "O04 nessuna delle due intestazioni")
        Check(Not Same("cross-site", own), "O05 cross-site")
        Check(Not Same("same-site", own), "O06 same-site (sottodominio)")
        Check(Not Same("none", own), "O07 none (indirizzo scritto a mano)")
        Check(Not Same("same-origin", "https://www.altro.test:18843"), "O08 Origin di un altro host")
        Check(Not Same("same-origin", "https://www.negozio.test"), "O09 Origin con un'altra porta")
        Check(Not Same("same-origin", "http://www.negozio.test:18843"), "O10 Origin in http")
        Check(Not Same("same-origin", "null"), "O11 Origin null")
        Check(Not Same("", "https://www.negozio.test:18843/pagina"), "O12 Origin con un percorso")
        Check(Not Same("", "https://utente@www.negozio.test:18843"), "O13 Origin con credenziali")
        Check(Not Same("", "https://www.negozio.test.altro.test:18843"), "O14 Origin che contiene il nome del negozio")
        Check(StorefrontBannerClickPolicy.IsSameOrigin("SAME-ORIGIN", "HTTPS://WWW.NEGOZIO.TEST:18843", "https", "www.negozio.test", 18843), "O15 maiuscole")

        Check(Body("id=5") = 5, "B01 id valido")
        Check(Body("id=900321") = 900321, "B02 id lungo")
        Check(Body("id=123456789") = 123456789, "B03 nove cifre")
        Check(Body("id=1234567890") = -1, "B04 dieci cifre")
        Check(Body("id=0") = -1, "B05 zero")
        Check(Body("id=05") = -1, "B06 zero iniziale")
        Check(Body("id=-5") = -1, "B07 negativo")
        Check(Body("id=5&azienda=2") = -1, "B08 campi in piu")
        Check(Body("id=") = -1, "B09 vuoto")
        Check(Body(" id=5") = -1, "B10 spazio iniziale")
        Check(Body("ID=5") = -1, "B11 nome diverso")
        Check(Body(Nothing) = -1, "B12 nessun corpo")
        Check(Body("id=5%00") = -1, "B13 carattere codificato")
        Check(StorefrontBannerClickPolicy.IsFormContentType("application/x-www-form-urlencoded;charset=UTF-8"), "B14 tipo del beacon")
        Check(Not StorefrontBannerClickPolicy.IsFormContentType("text/plain"), "B15 altro tipo")

        Dim t0 As New DateTime(2026, 12, 23, 10, 0, 0, DateTimeKind.Utc)
        Dim d As New StorefrontBannerClickDedupe(TimeSpan.FromMinutes(30), 3)
        Dim k As String = StorefrontBannerClickPolicy.DedupeKey("s1", 1, 7)
        Check(k = "s1|1|7", "D01 chiave sessione|azienda|banner")
        Check(d.TryClaim(k, t0), "D02 primo click conta")
        Check(Not d.TryClaim(k, t0.AddMinutes(29)), "D03 doppione entro 30 minuti")
        Check(d.TryClaim(k, t0.AddMinutes(30)), "D04 dopo 30 minuti conta di nuovo")
        Check(d.TryClaim(StorefrontBannerClickPolicy.DedupeKey("s1", 1, 8), t0), "D05 altro banner conta")
        Check(d.TryClaim(StorefrontBannerClickPolicy.DedupeKey("s2", 1, 7), t0), "D06 altra sessione conta")
        Check(Not d.TryClaim(StorefrontBannerClickPolicy.DedupeKey("s3", 1, 7), t0.AddMinutes(1)), "D07 memoria piena: non conta")
        Check(d.TryClaim(StorefrontBannerClickPolicy.DedupeKey("s3", 1, 7), t0.AddMinutes(31)), "D08 memoria piena: tolti gli scaduti, conta")
        Dim r As New StorefrontBannerClickDedupe(TimeSpan.FromMinutes(30), 10)
        Check(r.TryClaim("x", t0), "D09 click")
        r.Release("x")
        Check(r.TryClaim("x", t0.AddSeconds(1)), "D10 routine fallita: la sessione puo riprovare")

        Dim g As New StorefrontBannerClickLogGate(TimeSpan.FromMinutes(10))
        Check(g.ShouldLog("MySqlException;1370", t0), "G01 primo errore nel registro")
        Check(Not g.ShouldLog("MySqlException;1370", t0.AddMinutes(9)), "G02 stesso errore entro 10 minuti")
        Check(g.ShouldLog("MySqlException;1370", t0.AddMinutes(10)), "G03 dopo 10 minuti")
        Check(g.ShouldLog("TimeoutException", t0.AddMinutes(1)), "G04 errore diverso")

        If _failed > 0 Then Return 1
        Console.WriteLine("HARNESS_PASS")
        Return 0
    End Function
End Module
