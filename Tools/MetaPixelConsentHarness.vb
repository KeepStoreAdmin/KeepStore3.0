Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization

' META-PIXEL-1A. Prova unitaria del consenso (cookie, origine, percorso di ritorno, banner), del pixel di Meta (ID, pagine, snippet) e della CSP composta
' (App_Code\KeepStoreContentSecurityPolicy.vb, KeepStoreConsent.vb, KeepStoreMetaPixel.vb, compilati con questo file da Tools\Test-MetaPixelConsent.ps1).
' Gli attesi sono scritti a mano, non derivati dal codice. Stampa "ok <nome>" o "FAIL <nome>"; esce con 1 se un caso fallisce.
Public Module MetaPixelConsentHarness
    Private failures As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        If ok Then
            Console.WriteLine("ok " & name)
        Else
            failures += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function CountOf(ByVal text As String, ByVal part As String) As Integer
        Dim n As Integer = 0
        Dim i As Integer = text.IndexOf(part, StringComparison.Ordinal)
        While i >= 0
            n += 1
            i = text.IndexOf(part, i + part.Length, StringComparison.Ordinal)
        End While
        Return n
    End Function

    Private Function Directives(ByVal policy As String) As List(Of String)
        Dim result As New List(Of String)()
        For Each part As String In policy.Split(";"c)
            Dim d As String = part.Trim()
            If d.Length > 0 Then result.Add(d)
        Next
        Return result
    End Function

    Private Function DirectiveNamed(ByVal policy As String, ByVal name As String) As String
        For Each d As String In Directives(policy)
            If d.StartsWith(name & " ", StringComparison.Ordinal) Then Return d
        Next
        Return String.Empty
    End Function

    Private Function Row(ByVal id As Integer, ByVal text As String) As KeyValuePair(Of Integer, String)
        Return New KeyValuePair(Of Integer, String)(id, text)
    End Function

    Public Function Main() As Integer
        Dim strictWanted As String = "default-src 'self' 'unsafe-inline' 'unsafe-eval' data: blob:; img-src 'self' data: blob:; media-src 'self' data: blob:; font-src 'self' data:; connect-src 'self' *; frame-ancestors 'self';"
        Dim imgMeta As String = "default-src 'self' 'unsafe-inline' 'unsafe-eval' data: blob:; img-src 'self' data: blob: https://www.facebook.com; media-src 'self' data: blob:; font-src 'self' data:; connect-src 'self' *; frame-ancestors 'self';"
        Dim dfl As String = "'self' 'unsafe-inline' 'unsafe-eval' data: blob:"

        ' --- CSP composta ---
        Check(KeepStoreContentSecurityPolicy.Strict() = strictWanted AndAlso KeepStoreContentSecurityPolicy.Compose(0) = strictWanted, "csp: la stretta e Compose(0) sono identiche a quella in uso")
        Check(KeepStoreContentSecurityPolicy.Compose(1) = strictWanted & " script-src " & dfl & " https://apis.google.com; frame-src 'self' data: blob: https://www.google.com;" AndAlso KeepStoreContentSecurityPolicy.Compose(1) = KeepStoreContentSecurityPolicy.WithGoogleCustomerReviews(), "csp: solo sondaggio Google, testo invariato")
        Check(KeepStoreContentSecurityPolicy.Compose(2) = strictWanted & " script-src " & dfl & " https://www.gstatic.com; frame-src 'self' data: blob: https://www.google.com;" AndAlso KeepStoreContentSecurityPolicy.Compose(2) = KeepStoreContentSecurityPolicy.WithGoogleStoreWidget(), "csp: solo widget Google, testo invariato")
        Check(KeepStoreContentSecurityPolicy.Compose(4) = imgMeta & " script-src " & dfl & " https://connect.facebook.net;", "csp: solo pixel Meta (script, immagine, nessun frame)")
        Check(KeepStoreContentSecurityPolicy.Compose(6) = imgMeta & " script-src " & dfl & " https://www.gstatic.com https://connect.facebook.net; frame-src 'self' data: blob: https://www.google.com;", "csp: widget Google e pixel Meta insieme (si sommano, non si cancellano)")
        Check(KeepStoreContentSecurityPolicy.Compose(3) = strictWanted & " script-src " & dfl & " https://apis.google.com https://www.gstatic.com; frame-src 'self' data: blob: https://www.google.com;", "csp: sondaggio e widget Google insieme, un solo host dei frame")
        Check(KeepStoreContentSecurityPolicy.Compose(7) = imgMeta & " script-src " & dfl & " https://apis.google.com https://www.gstatic.com https://connect.facebook.net; frame-src 'self' data: blob: https://www.google.com;", "csp: tutti e tre i flag")
        Check(KeepStoreContentSecurityPolicy.Compose(16) = strictWanted AndAlso KeepStoreContentSecurityPolicy.Compose(-1) = KeepStoreContentSecurityPolicy.Compose(15), "csp: i bit sconosciuti si ignorano (8 e TikTok, TIKTOK-PIXEL-1A)")
        Dim allWays As Boolean = True
        For flags As Integer = 0 To 7
            Dim p As String = KeepStoreContentSecurityPolicy.Compose(flags)
            Dim hasAnyScript As Boolean = flags <> 0
            Dim scripts As Integer = CountOf(p, "script-src ")
            Dim frames As Integer = CountOf(p, "frame-src ")
            Dim wantFrames As Boolean = (flags And 3) <> 0
            If scripts <> If(hasAnyScript, 1, 0) OrElse frames <> If(wantFrames, 1, 0) OrElse CountOf(p, "img-src ") <> 1 OrElse CountOf(p, "frame-ancestors 'self'") <> 1 OrElse CountOf(p, "*") <> 1 Then allWays = False
            If DirectiveNamed(p, "media-src") <> "media-src 'self' data: blob:" OrElse DirectiveNamed(p, "font-src") <> "font-src 'self' data:" OrElse DirectiveNamed(p, "default-src") <> "default-src " & dfl Then allWays = False
        Next
        Check(allWays, "csp: per ogni combinazione una sola direttiva per tipo, nessun jolly nuovo, le altre direttive invariate")

        ' --- Referrer-Policy ---
        Dim noRef As String() = New String() {"~/resetpassword.aspx", "~/ordine.aspx", "~/ordine_coupon.aspx", "~/bancasella.aspx", "~/paypalreturn.aspx", "~/paypalcheckout.aspx", "~/paypalpay.aspx", "~/login.aspx", "~/documentidettaglio.aspx", "~/pagamento.aspx", "~/RESETPASSWORD.ASPX"}
        Dim allNoRef As Boolean = True
        For Each p As String In noRef
            If KeepStoreContentSecurityPolicy.ReferrerPolicyFor(p) <> "strict-origin" Then allNoRef = False
        Next
        Check(allNoRef, "referrer: dalle pagine con segreti nell'indirizzo esce solo l'origine")
        Dim neverNull As Boolean = True
        For Each p As String In noRef
            If KeepStoreContentSecurityPolicy.ReferrerPolicyFor(p) = "no-referrer" Then neverNull = False
        Next
        Check(neverNull, "referrer: mai no-referrer (un modulo inviato da quella pagina partirebbe con Origin null e il login e il banner lo rifiuterebbero)")
        Check(KeepStoreContentSecurityPolicy.ReferrerPolicyFor("~/default.aspx") = "strict-origin-when-cross-origin" AndAlso KeepStoreContentSecurityPolicy.ReferrerPolicyFor("~/articoli.aspx") = "strict-origin-when-cross-origin" AndAlso KeepStoreContentSecurityPolicy.ReferrerPolicyFor("") = "strict-origin-when-cross-origin" AndAlso KeepStoreContentSecurityPolicy.ReferrerPolicyFor(Nothing) = "strict-origin-when-cross-origin" AndAlso KeepStoreContentSecurityPolicy.ReferrerPolicyFor("~/resetpassword.aspx.bak") = "strict-origin-when-cross-origin", "referrer: le altre pagine restano come oggi")

        ' --- consenso: cookie v3 (PRIVACY-COOKIE-BANNER-1A): mostrati, accettati (o -), epoca ---
        Dim t0 As New DateTime(2026, 11, 28, 10, 0, 0, DateTimeKind.Utc)
        Check(KeepStoreConsent.BuildValue("msw", "m", t0) = "v3:msw:m:1795860000" AndAlso KeepStoreConsent.BuildValue("m", "", t0) = "v3:m:-:1795860000" AndAlso KeepStoreConsent.BuildValue("msw", "msw", t0) = "v3:msw:msw:1795860000", "consenso: valore v3 con mostrati, accettati ed epoca esatta")
        Check(KeepStoreConsent.ParseValue("v3:m:m:1795860000", "m", t0) = KeepStoreConsent.ConsentState.Accepted AndAlso KeepStoreConsent.ParseValue("v3:m:-:1795860000", "m", t0) = KeepStoreConsent.ConsentState.Rejected, "consenso: accettato e rifiutato")
        Check(KeepStoreConsent.ParseValue("v3:m:m:1795860000", "m", t0.AddDays(183)) = KeepStoreConsent.ConsentState.Accepted AndAlso KeepStoreConsent.ParseValue("v3:m:m:1795860000", "m", t0.AddDays(183).AddSeconds(1)) = KeepStoreConsent.ConsentState.None, "consenso: vale 183 giorni, non un secondo di piu")
        Check(KeepStoreConsent.ParseValue("v3:m:m:1795860300", "m", t0) = KeepStoreConsent.ConsentState.Accepted AndAlso KeepStoreConsent.ParseValue("v3:m:m:1795860301", "m", t0) = KeepStoreConsent.ConsentState.None, "consenso: epoca nel futuro fino a 5 minuti")
        Dim badValues As String() = New String() {"", "v1:m1:1795860000", "v2:m1:m:1795860000", "v2:m0:m:1795860000", "v2:m1:msw:1795860000", "V3:m:m:1795860000", "v3:m:x:1795860000", "v3:m:M:1795860000", "v3:m:mm:1795860000", "v3:m:w:1795860000", "v3:ms:sm:1795860000", "v3:m:mw:1795860000",
                                           "v3::-:1795860000", "v3:-:-:1795860000", "v3:m::1795860000", "v3:m:m:abc", "v3:m:m:-5", "v3:m:m:01795860000", "v3:m:m:1795860000:4", "v3:m:m", "v3:m:m:", "v3:m:m:1795860000 ", "v3:m:m:1795860000" & vbLf, "v3:m:m:99999999999999999999999",
                                           "v2:m:m:1795860000", "v3:wm:-:1795860000", "v3:mm:-:1795860000", "v3:m:-m:1795860000", "v3:m,w:m:1795860000", "v3:m:m:1.5", "m1"}
        Dim allBad As Boolean = True
        For Each v As String In badValues
            If KeepStoreConsent.ParseValue(v, "m", t0) <> KeepStoreConsent.ConsentState.None OrElse KeepStoreConsent.AcceptedScopes(v, t0).Length > 0 Then allBad = False
        Next
        Check(allBad AndAlso KeepStoreConsent.ParseValue(Nothing, "m", t0) = KeepStoreConsent.ConsentState.None AndAlso KeepStoreConsent.AcceptedScopes(Nothing, t0) = "", "consenso: v1, v2 (scelte vecchie da richiedere), accettati non compresi nei mostrati, forma o epoca sbagliate = nessuna scelta")
        ' i 26 abbinamenti: per ogni insieme mostrato, ogni sottoinsieme accettato; ogni ambito vale per se
        Dim matrixOk As Boolean = True
        Dim combos As Integer = 0
        For Each shownSet As String In New String() {"m", "s", "w", "ms", "mw", "sw", "msw"}
            Dim n As Integer = shownSet.Length
            For mask As Integer = 0 To (1 << n) - 1
                Dim acc As String = String.Empty
                For i As Integer = 0 To n - 1
                    If (mask And (1 << i)) <> 0 Then acc &= shownSet(i)
                Next
                combos += 1
                Dim v As String = KeepStoreConsent.BuildValue(shownSet, acc, t0)
                For Each sc As Char In "msw"
                    Dim want As KeepStoreConsent.ConsentState
                    If shownSet.IndexOf(sc) < 0 Then
                        want = KeepStoreConsent.ConsentState.None
                    ElseIf acc.IndexOf(sc) >= 0 Then
                        want = KeepStoreConsent.ConsentState.Accepted
                    Else
                        want = KeepStoreConsent.ConsentState.Rejected
                    End If
                    If KeepStoreConsent.ParseValue(v, sc.ToString(), t0) <> want Then matrixOk = False
                Next
                Dim wantAll As KeepStoreConsent.ConsentState = If(acc = shownSet, KeepStoreConsent.ConsentState.Accepted, KeepStoreConsent.ConsentState.Rejected)
                If KeepStoreConsent.ParseValue(v, shownSet, t0) <> wantAll Then matrixOk = False
                If KeepStoreConsent.AcceptedScopes(v, t0) <> acc Then matrixOk = False
                If KeepStoreConsent.ParseEpoch(v) <> 1795860000L Then matrixOk = False
            Next
        Next
        Check(matrixOk AndAlso combos = 26, "consenso: i 26 abbinamenti mostrati/accettati, ogni finalita per se, tutte insieme solo se tutte accettate")
        Check(KeepStoreConsent.ParseValue("v3:m:m:1795860000", "w", t0) = KeepStoreConsent.ConsentState.None AndAlso KeepStoreConsent.ParseValue("v3:m:m:1795860000", "mw", t0) = KeepStoreConsent.ConsentState.None AndAlso KeepStoreConsent.ParseValue("v3:m:-:1795860000", "mw", t0) = KeepStoreConsent.ConsentState.None, "consenso: una finalita nuova ripropone la scelta")
        Check(KeepStoreConsent.ParseValue("v3:msw:msw:1795860000", "", t0) = KeepStoreConsent.ConsentState.None AndAlso KeepStoreConsent.ParseValue("v3:msw:msw:1795860000", Nothing, t0) = KeepStoreConsent.ConsentState.None AndAlso KeepStoreConsent.ParseValue("v3:msw:msw:1795860000", "x", t0) = KeepStoreConsent.ConsentState.None AndAlso KeepStoreConsent.ParseValue("v3:msw:msw:1795860000", "wm", t0) = KeepStoreConsent.ConsentState.None, "consenso: ambiti richiesti vuoti, ignoti o non canonici = nessuna scelta")
        Check(KeepStoreConsent.AcceptedScopes("v3:msw:mw:1795860000", t0.AddDays(184)) = "" AndAlso KeepStoreConsent.ParseEpoch("v2:m1:m:1795860000") = 0L, "consenso: scelta scaduta senza finalita accettate; epoca solo dal v3")
        Check(KeepStoreConsent.ActiveScopes(True, True, True) = "msw" AndAlso KeepStoreConsent.ActiveScopes(True, False, False) = "m" AndAlso KeepStoreConsent.ActiveScopes(False, True, False) = "w" AndAlso KeepStoreConsent.ActiveScopes(False, False, True) = "s" AndAlso KeepStoreConsent.ActiveScopes(True, False, True) = "ms" AndAlso KeepStoreConsent.ActiveScopes(False, False, False) = "", "ambiti: costruiti in ordine canonico dalle finalita attive")
        Check(KeepStoreConsent.ScopesFor("1234567890", "", True, True) = "m" AndAlso KeepStoreConsent.ScopesFor("", "999", True, False) = "w" AndAlso KeepStoreConsent.ScopesFor("", "999", False, True) = "s" AndAlso KeepStoreConsent.ScopesFor("1234567890", "999", True, True) = "msw" AndAlso KeepStoreConsent.ScopesFor("", "", True, True) = "" AndAlso KeepStoreConsent.ScopesFor(Nothing, Nothing, True, True) = "" AndAlso KeepStoreConsent.ScopesFor("1", "9", False, False) = "m", "ambiti dell'azienda: pixel valido = m; ID Merchant con widget o sondaggio acceso = w o s")
        Check(KeepStoreConsent.IntersectScopes("msw", "mw") = "mw" AndAlso KeepStoreConsent.IntersectScopes("m", "w") = "" AndAlso KeepStoreConsent.IntersectScopes("sw", "msw") = "sw" AndAlso KeepStoreConsent.IntersectScopes(Nothing, "m") = "" AndAlso KeepStoreConsent.IntersectScopes("m", "") = "", "ambiti: intersezione fra quelli del modulo e quelli dell'azienda")
        Dim okF As Boolean = False
        Dim accF As String = KeepStoreConsent.AcceptedFromFields(New String() {"w", "m"}, "msw", okF)
        Dim okNone As Boolean = False
        Dim accNone As String = KeepStoreConsent.AcceptedFromFields(Nothing, "msw", okNone)
        Check(okF AndAlso accF = "mw" AndAlso okNone AndAlso accNone = "", "caselle: valori ripetuti per finalita diverse riordinati; nessuna casella = nessuna finalita")
        Dim badFields As Boolean = True
        For Each fv As String() In New String()() {New String() {"m", "m"}, New String() {"m,w"}, New String() {"x"}, New String() {""}, New String() {"M"}, New String() {"mw"}}
            Dim okB As Boolean = True
            KeepStoreConsent.AcceptedFromFields(fv, "msw", okB)
            If okB Then badFields = False
        Next
        Dim okNotShown As Boolean = True
        KeepStoreConsent.AcceptedFromFields(New String() {"w"}, "m", okNotShown)
        Check(badFields AndAlso Not okNotShown, "caselle: doppioni, virgole, valori estranei, vuoti, maiuscoli, multipli o non mostrati = errore")
        Dim okC1, okC0, okC2, okBad, okUnknown As Boolean
        Dim c1 As String = KeepStoreConsent.AcceptedForChoice(1, "mw", New String() {"m"}, okC1)
        Dim c0 As String = KeepStoreConsent.AcceptedForChoice(0, "mw", New String() {"m", "w"}, okC0)
        Dim c2 As String = KeepStoreConsent.AcceptedForChoice(2, "mw", New String() {"w"}, okC2)
        KeepStoreConsent.AcceptedForChoice(2, "mw", New String() {"x"}, okBad)
        KeepStoreConsent.AcceptedForChoice(3, "mw", Nothing, okUnknown)
        Check(okC1 AndAlso c1 = "mw" AndAlso okC0 AndAlso c0 = "" AndAlso okC2 AndAlso c2 = "w" AndAlso Not okBad AndAlso Not okUnknown, "scelta: Accetta tutti = tutte le mostrate; Solo tecnici e X = nessuna anche con caselle spuntate; Salva = le caselle valide")
        Check(KeepStoreConsent.ChoiceFromField("p") = 2 AndAlso KeepStoreConsent.ChoiceFromField("P") = -1, "scelta: p = salva le caselle")
        Check(KeepStoreConsent.IsCanonicalScopes("m") AndAlso KeepStoreConsent.IsCanonicalScopes("msw") AndAlso KeepStoreConsent.IsCanonicalScopes("sw") AndAlso Not KeepStoreConsent.IsCanonicalScopes("") AndAlso Not KeepStoreConsent.IsCanonicalScopes(Nothing) AndAlso Not KeepStoreConsent.IsCanonicalScopes("wm") AndAlso Not KeepStoreConsent.IsCanonicalScopes("mm") AndAlso Not KeepStoreConsent.IsCanonicalScopes("x") AndAlso Not KeepStoreConsent.IsCanonicalScopes("m ") AndAlso Not KeepStoreConsent.IsCanonicalScopes("M") AndAlso Not KeepStoreConsent.IsCanonicalScopes("msw" & vbLf), "ambiti: solo m, s, w in ordine alfabetico senza ripetizioni")
        Check(KeepStoreConsent.IsAnyScopeInUse(True, False, False) AndAlso KeepStoreConsent.IsAnyScopeInUse(False, True, False) AndAlso KeepStoreConsent.IsAnyScopeInUse(False, False, True) AndAlso KeepStoreConsent.IsAnyScopeInUse(True, True, True) AndAlso Not KeepStoreConsent.IsAnyScopeInUse(False, False, False), "consenso in uso: basta uno dei tre interruttori")

        ' --- consenso: origine ---
        Check(KeepStoreConsent.IsSameOrigin("https://www.taikun.it", "https", "www.taikun.it", 443) AndAlso KeepStoreConsent.IsSameOrigin("HTTPS://WWW.TAIKUN.IT", "https", "www.taikun.it", 443) AndAlso KeepStoreConsent.IsSameOrigin("https://www.taikun.it:18843", "https", "www.taikun.it", 18843), "origine: stessa origine, anche con porta diversa da quella di default")
        Check(Not KeepStoreConsent.IsSameOrigin("https://evil.example", "https", "www.taikun.it", 443) AndAlso Not KeepStoreConsent.IsSameOrigin("http://www.taikun.it", "https", "www.taikun.it", 443) AndAlso Not KeepStoreConsent.IsSameOrigin("https://www.taikun.it.evil.com", "https", "www.taikun.it", 443) AndAlso
              Not KeepStoreConsent.IsSameOrigin("https://www.taikun.it/", "https", "www.taikun.it", 443) AndAlso Not KeepStoreConsent.IsSameOrigin("https://www.taikun.it:8443", "https", "www.taikun.it", 443) AndAlso Not KeepStoreConsent.IsSameOrigin("null", "https", "www.taikun.it", 443) AndAlso
              Not KeepStoreConsent.IsSameOrigin("", "https", "www.taikun.it", 443) AndAlso Not KeepStoreConsent.IsSameOrigin(Nothing, "https", "www.taikun.it", 443) AndAlso Not KeepStoreConsent.IsSameOrigin("https://www.webaffare.it", "https", "www.taikun.it", 443) AndAlso Not KeepStoreConsent.IsSameOrigin("https://www.taikun.it:443", "https", "www.taikun.it", 443), "origine: altro sito, altro schema, altro host, porta diversa, valore nullo, vuoto o con percorso rifiutati")

        ' --- consenso: percorso di ritorno e scelta ---
        Check(KeepStoreConsent.SafeReturnPath("/articoli.aspx?id=5&x=a%20b") = "/articoli.aspx?id=5&x=a%20b" AndAlso KeepStoreConsent.SafeReturnPath("/") = "/" AndAlso KeepStoreConsent.SafeReturnPath("/default.aspx") = "/default.aspx", "ritorno: percorso locale valido")
        Dim badPaths As String() = New String() {"", "//evil.com", "/\evil.com", "https://evil.com", "javascript:alert(1)", "evil", "/a b", "/a" & vbLf & "b", "/a" & ChrW(0) & "b", "/a""b", "/a<b", "/consent.aspx", "/CONSENT.ASPX?x=1", "/" & New String("a"c, 2100), "\\evil"}
        Dim allBadPaths As Boolean = True
        For Each p As String In badPaths
            If KeepStoreConsent.SafeReturnPath(p) <> "/" Then allBadPaths = False
        Next
        Check(allBadPaths AndAlso KeepStoreConsent.SafeReturnPath(Nothing) = "/", "ritorno: indirizzi esterni, a-capo, virgolette, spazi, troppo lunghi o dell'endpoint stesso tornano alla HOME")
        Check(KeepStoreConsent.ChoiceFromField("1") = 1 AndAlso KeepStoreConsent.ChoiceFromField("0") = 0 AndAlso KeepStoreConsent.ChoiceFromField("x") = 0, "scelta: accetta, rifiuta, chiudi = rifiuta")
        Check(KeepStoreConsent.ChoiceFromField("") = -1 AndAlso KeepStoreConsent.ChoiceFromField(Nothing) = -1 AndAlso KeepStoreConsent.ChoiceFromField("2") = -1 AndAlso KeepStoreConsent.ChoiceFromField("11") = -1 AndAlso KeepStoreConsent.ChoiceFromField("1 ") = -1 AndAlso KeepStoreConsent.ChoiceFromField("X") = -1, "scelta: ogni altro valore e un errore")

        ' --- consenso: pagine e cookie del pixel ---
        Check(KeepStoreConsent.IsBannerExcludedPage("~/ordine.aspx") AndAlso KeepStoreConsent.IsBannerExcludedPage("~/BANCASELLA.ASPX") AndAlso KeepStoreConsent.IsBannerExcludedPage("~/resetpassword.aspx") AndAlso KeepStoreConsent.IsBannerExcludedPage("~/paypalreturn.aspx") AndAlso KeepStoreConsent.IsBannerExcludedPage("~/documentidettaglio.aspx") AndAlso KeepStoreConsent.IsBannerExcludedPage("~/consent.aspx"), "banner: escluso dal checkout, dalle pagine con segreti e dall'endpoint")
        Check(Not KeepStoreConsent.IsBannerExcludedPage("~/default.aspx") AndAlso Not KeepStoreConsent.IsBannerExcludedPage("~/articoli.aspx") AndAlso Not KeepStoreConsent.IsBannerExcludedPage("~/articolo.aspx") AndAlso Not KeepStoreConsent.IsBannerExcludedPage("~/carrello.aspx") AndAlso Not KeepStoreConsent.IsBannerExcludedPage("~/privacy.aspx") AndAlso Not KeepStoreConsent.IsBannerExcludedPage(""), "banner: presente nelle pagine normali")
        Dim d1 As String() = KeepStoreConsent.TrackingCookieDomains("www.taikun.it")
        Dim d2 As String() = KeepStoreConsent.TrackingCookieDomains("a.b.c.example.it")
        Check(d1.Length = 2 AndAlso d1(0) = "www.taikun.it" AndAlso d1(1) = "taikun.it", "cookie del tracciamento: dominio dell'host e quello padre")
        Check(d2.Length = 4 AndAlso d2(0) = "a.b.c.example.it" AndAlso d2(1) = "b.c.example.it" AndAlso d2(2) = "c.example.it" AndAlso d2(3) = "example.it", "cookie del tracciamento: tutti i padri fino al dominio a due etichette")
        Check(KeepStoreConsent.TrackingCookieDomains("taikun.it").Length = 1 AndAlso KeepStoreConsent.TrackingCookieDomains("localhost").Length = 1 AndAlso KeepStoreConsent.TrackingCookieDomains("127.0.0.1").Length = 1 AndAlso KeepStoreConsent.TrackingCookieDomains("").Length = 0 AndAlso KeepStoreConsent.TrackingCookieDomains(Nothing).Length = 0, "cookie del tracciamento: dominio a due etichette, nome locale, indirizzo IP, vuoto")

        ' --- banner (PRIVACY-COOKIE-BANNER-1A): modulo rapido (X, Solo tecnici, Accetta tutti) + Configura i cookie (details con il modulo delle caselle) ---
        Dim qd As String = ChrW(34)
        Dim shown As String = KeepStoreConsent.BuildBannerHtml("/articoli.aspx?id=5", True, "/consent.aspx", "/privacy.aspx", "m", "", False)
        Dim kept As String = KeepStoreConsent.BuildBannerHtml("/", False, "/consent.aspx", "/privacy.aspx", "m", "m", False)
        Check(shown.Contains("role=" & qd & "region" & qd) AndAlso shown.Contains("aria-labelledby=" & qd & "ks-consent-title" & qd) AndAlso shown.Contains("id=" & qd & "ks-consent-title" & qd) AndAlso shown.Contains("<form method=" & qd & "post" & qd & " action=" & qd & "/consent.aspx" & qd), "banner: regione con titolo e modulo che funziona anche senza JavaScript")
        Check(shown.Contains("name=" & qd & "c" & qd & " value=" & qd & "0" & qd & " class=" & qd & "ks-consent__btn" & qd & ">Solo tecnici<") AndAlso shown.Contains("name=" & qd & "c" & qd & " value=" & qd & "1" & qd & " class=" & qd & "ks-consent__btn" & qd & ">Accetta tutti<"), "banner: Solo tecnici e Accetta tutti con la stessa classe (stesso peso)")
        Check(shown.Contains("value=" & qd & "x" & qd) AndAlso shown.Contains("aria-label=" & qd & "Chiudi e rifiuta" & qd) AndAlso shown.Contains("href=" & qd & "/privacy.aspx" & qd), "banner: chiusura che rifiuta e collegamento all'informativa")
        Check(Not shown.Contains(" hidden=") AndAlso kept.Contains("hidden=" & qd & "hidden" & qd), "banner: nascosto solo quando c'e gia una scelta")
        Check(CountOf(shown, "<input type=" & qd & "hidden" & qd & " name=" & qd & "r" & qd & " value=" & qd & "/articoli.aspx?id=5" & qd & " />") = 2, "banner: percorso di ritorno in entrambi i moduli")
        Dim evil As String = KeepStoreConsent.BuildBannerHtml(qd & "><script>alert(1)</script>", True, "/consent.aspx", "/privacy.aspx", "m", "", False)
        Check(Not evil.Contains("<script") AndAlso evil.Contains("&lt;script&gt;alert(1)&lt;/script&gt;") AndAlso evil.Contains("&quot;"), "banner: il percorso di ritorno e sempre codificato")
        Check(CountOf(shown, "<button") = 4 AndAlso CountOf(shown, "<form") = 2 AndAlso CountOf(shown, "<script") = 0 AndAlso CountOf(shown, "<details") = 1 AndAlso shown.Contains(">Configura i cookie</summary>"), "banner: quattro pulsanti, due moduli, un pannello Configura i cookie, nessuno script")
        Dim iQuick As Integer = shown.IndexOf("<form")
        Dim iDetails As Integer = shown.IndexOf("<details")
        Dim iPrefs As Integer = shown.IndexOf("<form", iQuick + 1)
        Dim iQuickEnd As Integer = shown.IndexOf("</form>")
        Check(iQuick >= 0 AndAlso iQuickEnd < iDetails AndAlso iDetails < iPrefs AndAlso shown.IndexOf("value=" & qd & "x" & qd) < iQuickEnd AndAlso shown.IndexOf(">Salva le scelte<") > iPrefs, "banner: X e comandi rapidi nel primo modulo; caselle e Salva nel secondo, dentro il pannello (Invio non sceglie la X)")
        Check(CountOf(shown.Substring(iPrefs), "<button") = 1 AndAlso shown.Contains("name=" & qd & "c" & qd & " value=" & qd & "p" & qd & " class=" & qd & "ks-consent__btn" & qd & ">Salva le scelte<"), "banner: un solo pulsante nel modulo delle caselle (Salva le scelte)")
        Check(shown.Contains("<input type=" & qd & "checkbox" & qd & " id=" & qd & "ks-consent-a-m" & qd & " name=" & qd & "a" & qd & " value=" & qd & "m" & qd & " />") AndAlso Not shown.Contains("checked") AndAlso kept.Contains("value=" & qd & "m" & qd & " checked=" & qd & "checked" & qd), "caselle: spente al primo ingresso, spuntate solo per le finalita accettate")
        Dim bannerAll As String = KeepStoreConsent.BuildBannerHtml("/", True, "/consent.aspx", "/privacy.aspx", "msw", "m", False)
        Check(CountOf(bannerAll, "type=" & qd & "checkbox" & qd) = 3 AndAlso CountOf(bannerAll, "checked=" & qd & "checked" & qd) = 1 AndAlso bannerAll.Contains("value=" & qd & "m" & qd & " checked=") AndAlso Not bannerAll.Contains("value=" & qd & "w" & qd & " checked="), "caselle: una finalita nuova resta spenta, quella gia accettata resta spuntata")
        Dim staleAccepted As String = KeepStoreConsent.BuildBannerHtml("/", True, "/consent.aspx", "/privacy.aspx", "m", "w", False)
        Check(Not staleAccepted.Contains("checked") AndAlso Not staleAccepted.Contains("value=" & qd & "w" & qd), "caselle: solo le finalita attive, mai una accettata ma non piu attiva")
        Check(CountOf(shown, "<input type=" & qd & "hidden" & qd & " name=" & qd & "s" & qd & " value=" & qd & "m" & qd & " />") = 2 AndAlso bannerAll.Contains("name=" & qd & "s" & qd & " value=" & qd & "msw" & qd), "banner: gli ambiti mostrati stanno in entrambi i moduli")
        Check(Not shown.Contains(" open=") AndAlso KeepStoreConsent.BuildBannerHtml("/", True, "/consent.aspx", "/privacy.aspx", "m", "", True).Contains("<details class=" & qd & "ks-consent__configure" & qd & " open=" & qd & "open" & qd & ">"), "banner: pannello chiuso nella pagina, aperto quando si chiede di configurare")
        Dim tM As String = KeepStoreConsent.BannerText("m")
        Dim tW As String = KeepStoreConsent.BannerText("w")
        Dim tS As String = KeepStoreConsent.BannerText("s")
        Dim tAll As String = KeepStoreConsent.BannerText("msw")
        Check(tM.Contains("Meta") AndAlso tM.Contains("server") AndAlso tM.Contains("indirizzo IP") AndAlso Not tM.Contains("Google") AndAlso Not tM.Contains("e-mail"), "testo del banner: Meta, anche l'invio dal server (Conversions API) con indirizzo IP")
        Check(tW.Contains("widget") AndAlso tW.Contains("Google") AndAlso Not tW.Contains("Meta") AndAlso Not tW.Contains("e-mail"), "testo del banner: solo il widget di Google")
        Check(tS.Contains("e-mail") AndAlso tS.Contains("ordine") AndAlso tS.Contains("Google") AndAlso Not tS.Contains("Meta") AndAlso Not tS.Contains("widget"), "testo del banner: il sondaggio dichiara l'invio dell'e-mail dell'ordine a Google")
        Check(tAll.Contains("Meta") AndAlso tAll.Contains("widget") AndAlso tAll.Contains("e-mail") AndAlso KeepStoreConsent.BannerText("").Length = 0 AndAlso KeepStoreConsent.BannerText("x").Length = 0 AndAlso KeepStoreConsent.BannerText(Nothing).Length = 0, "testo del banner: tutte le finalita attive, nessun testo senza ambiti validi")
        Check(Not tAll.Contains("<") AndAlso Not tAll.Contains(qd) AndAlso tAll.Contains("Se rifiuti il sito funziona allo stesso modo"), "testo del banner: nessun markup, la frase del rifiuto resta")
        Check(KeepStoreConsent.ManageHref("/consent.aspx", "/articoli.aspx?id=5&x=1") = "/consent.aspx?r=%2farticoli.aspx%3fid%3d5%26x%3d1" AndAlso KeepStoreConsent.ManageHref("/consent.aspx", "//evil") = "/consent.aspx?r=%2f", "gestisci cookie: link con il ritorno validato e codificato")
        Dim page As String = KeepStoreConsent.BuildManagePageHtml("/articoli.aspx?id=5", "/consent.aspx", "/privacy.aspx", "msw", "w", "/css/ks-consent.css?v=1")
        Check(page.StartsWith("<!DOCTYPE html>") AndAlso page.Contains("<meta name=" & qd & "robots" & qd & " content=" & qd & "noindex, nofollow" & qd & " />") AndAlso page.Contains(" open=" & qd & "open" & qd) AndAlso Not page.Contains("hidden=" & qd & "hidden" & qd & ">") AndAlso page.Contains("value=" & qd & "w" & qd & " checked=") AndAlso page.Contains("href=" & qd & "/articoli.aspx?id=5" & qd & ">Torna al sito<") AndAlso page.Contains("href=" & qd & "/css/ks-consent.css?v=1" & qd) AndAlso CountOf(page, "<script") = 0 AndAlso page.Contains("ks-consent--page"), "pagina Gestisci cookie senza JavaScript: noindex, pannello aperto, scelta registrata, ritorno al sito, nessuno script")

        ' --- pixel: interruttore, pagine, ID ---
        Check(KeepStoreMetaPixel.IsEnabledText("true") AndAlso KeepStoreMetaPixel.IsEnabledText(" TRUE ") AndAlso Not KeepStoreMetaPixel.IsEnabledText("") AndAlso Not KeepStoreMetaPixel.IsEnabledText(Nothing) AndAlso Not KeepStoreMetaPixel.IsEnabledText("1") AndAlso Not KeepStoreMetaPixel.IsEnabledText("yes") AndAlso Not KeepStoreMetaPixel.IsEnabledText("truee"), "pixel: interruttore acceso solo con true")
        Check(KeepStoreMetaPixel.IsPixelPage("~/default.aspx") AndAlso KeepStoreMetaPixel.IsPixelPage("~/ARTICOLI.ASPX") AndAlso KeepStoreMetaPixel.IsPixelPage("~/articolo.aspx"), "pixel: HOME, catalogo e scheda prodotto")
        Dim notPixel As String() = New String() {"~/carrello.aspx", "~/ordine.aspx", "~/documentidettaglio.aspx", "~/resetpassword.aspx", "~/login.aspx", "~/bancasella.aspx", "~/paypalreturn.aspx", "~/privacy.aspx", "", "default.aspx", "~/default.aspx/x", "~/sub/default.aspx", "~/default.aspx.bak", "~/"}
        Dim allNot As Boolean = True
        For Each p As String In notPixel
            If KeepStoreMetaPixel.IsPixelPage(p) Then allNot = False
        Next
        Check(allNot AndAlso Not KeepStoreMetaPixel.IsPixelPage(Nothing), "pixel: carrello, checkout, pagine con segreti, account e percorsi strani esclusi")
        Check(KeepStoreMetaPixel.ParsePixelId("1234567890123456") = "1234567890123456" AndAlso KeepStoreMetaPixel.ParsePixelId("1234567890") = "1234567890" AndAlso KeepStoreMetaPixel.ParsePixelId("12345678901234567") = "12345678901234567", "pixel: ID da 10 a 17 cifre")
        Check(KeepStoreMetaPixel.ParsePixelId("123456789") = "" AndAlso KeepStoreMetaPixel.ParsePixelId("123456789012345678") = "" AndAlso KeepStoreMetaPixel.ParsePixelId("0123456789") = "" AndAlso KeepStoreMetaPixel.ParsePixelId("123456789012345a") = "" AndAlso KeepStoreMetaPixel.ParsePixelId("1234567890123456" & vbLf) = "" AndAlso
              KeepStoreMetaPixel.ParsePixelId(" 1234567890123456") = "" AndAlso KeepStoreMetaPixel.ParsePixelId("") = "" AndAlso KeepStoreMetaPixel.ParsePixelId(Nothing) = "" AndAlso KeepStoreMetaPixel.ParsePixelId("1234567890'+alert(1)+'") = "", "pixel: troppo corto, troppo lungo, zero iniziale, lettere, a-capo finale, spazi o codice rifiutati")
        Dim rows As New List(Of KeyValuePair(Of Integer, String))()
        rows.Add(Row(1, "1234567890123456"))
        rows.Add(Row(2, " 9876543210987654 "))
        rows.Add(Row(3, "1111111111"))
        rows.Add(Row(3, "1111111111"))
        rows.Add(Row(4, ""))
        rows.Add(Row(5, "abc"))
        rows.Add(Row(0, "2222222222"))
        Dim picked As Dictionary(Of Integer, String) = KeepStoreMetaPixel.PickPixelIds(rows)
        Check(picked.Count = 2 AndAlso picked(1) = "1234567890123456" AndAlso picked(2) = "9876543210987654" AndAlso Not picked.ContainsKey(3) AndAlso Not picked.ContainsKey(0) AndAlso KeepStoreMetaPixel.PickPixelIds(Nothing).Count = 0, "elenco ID: spazi tagliati, id su piu righe, vuoti, non validi e non positivi esclusi")

        ' --- pixel: snippet ---
        Dim px As String = KeepStoreMetaPixel.BuildPixelScript("1234567890123456")
        Check(px.Length > 0 AndAlso px.Contains("https://connect.facebook.net/en_US/fbevents.js"), "snippet: script ufficiale di Meta")
        Dim iAuto As Integer = px.IndexOf("fbq('set','autoConfig',false,'1234567890123456');", StringComparison.Ordinal)
        Dim iInit As Integer = px.IndexOf("fbq('init','1234567890123456');", StringComparison.Ordinal)
        Dim iView As Integer = px.IndexOf("fbq('track','PageView');", StringComparison.Ordinal)
        Check(iAuto > 0 AndAlso iInit > iAuto AndAlso iView > iInit, "snippet: prima autoConfig falso, poi init, poi PageView")
        Check(CountOf(px, "fbq('init'") = 1 AndAlso CountOf(px, "fbq('track'") = 1 AndAlso Not px.Contains("noscript") AndAlso Not px.Contains("facebook.com/tr") AndAlso Not px.Contains("fbq('consent'") AndAlso CountOf(px, "<script") = 1 AndAlso CountOf(px, "</script>") = 1, "snippet: un solo init e un solo evento, nessun noscript, nessuna immagine, nessun dato personale")
        Check(KeepStoreMetaPixel.BuildPixelScript("abc") = "" AndAlso KeepStoreMetaPixel.BuildPixelScript("") = "" AndAlso KeepStoreMetaPixel.BuildPixelScript(Nothing) = "" AndAlso KeepStoreMetaPixel.BuildPixelScript("0123456789") = "" AndAlso KeepStoreMetaPixel.BuildPixelScript("1234567890'+alert(1)+'") = "", "snippet: ID non valido rifiutato")

        ' --- pixel: ViewContent (META-PIXEL-1B) ---
        Check(KeepStoreMetaPixel.BuildViewContentCall(12, 12.3D) = "fbq('track','ViewContent',{content_ids:['12'],content_type:'product',value:12.30,currency:'EUR'});", "ViewContent: id come testo, tipo, valore con due decimali, EUR")
        Check(KeepStoreMetaPixel.BuildViewContentCall(7, 1234.5D).Contains("value:1234.50,currency:'EUR'"), "ViewContent: 1234.5 diventa 1234.50")
        Check(KeepStoreMetaPixel.BuildViewContentCall(7, 0.004D) = "", "ViewContent: 0.004 arrotonda a 0.00 e non esce")
        Check(KeepStoreMetaPixel.BuildViewContentCall(7, 0.005D).Contains("value:0.01,"), "ViewContent: 0.005 arrotonda a 0.01")
        Check(KeepStoreMetaPixel.BuildViewContentCall(7, 999999.994D).Contains("value:999999.99,"), "ViewContent: 999999.994 esce come 999999.99")
        Check(KeepStoreMetaPixel.BuildViewContentCall(7, 999999.995D) = "", "ViewContent: 999999.995 arrotonda a 1000000.00 e non esce")
        Check(KeepStoreMetaPixel.BuildViewContentCall(7, 0D) = "" AndAlso KeepStoreMetaPixel.BuildViewContentCall(7, -5D) = "" AndAlso KeepStoreMetaPixel.BuildViewContentCall(7, 1000000D) = "" AndAlso KeepStoreMetaPixel.BuildViewContentCall(7, 2500000D) = "", "ViewContent: prezzo zero, negativo o oltre il limite non esce")
        Check(KeepStoreMetaPixel.BuildViewContentCall(0, 10D) = "" AndAlso KeepStoreMetaPixel.BuildViewContentCall(-3, 10D) = "", "ViewContent: id non valido non esce")
        Check(KeepStoreMetaPixel.BuildViewContentCall(2147483647, 10D).Contains("content_ids:['2147483647']"), "ViewContent: id massimo")
        Dim keptCulture As CultureInfo = System.Threading.Thread.CurrentThread.CurrentCulture
        Dim cultureOk As Boolean = True
        For Each cname As String In New String() {"it-IT", "ar-SA", "fr-FR"}
            System.Threading.Thread.CurrentThread.CurrentCulture = New CultureInfo(cname)
            If KeepStoreMetaPixel.BuildViewContentCall(33, 1234.5D) <> "fbq('track','ViewContent',{content_ids:['33'],content_type:'product',value:1234.50,currency:'EUR'});" Then cultureOk = False
        Next
        System.Threading.Thread.CurrentThread.CurrentCulture = keptCulture
        Check(cultureOk, "ViewContent: la cultura del server non cambia il punto ne le cifre")

        Dim items As New System.Collections.Hashtable()
        Check(KeepStoreMetaPixel.TakeViewContentCall(items, "~/articolo.aspx") = "" AndAlso KeepStoreMetaPixel.TakeViewContentCall(Nothing, "~/articolo.aspx") = "", "ViewContent: senza deposito niente evento")
        KeepStoreMetaPixel.DepositViewContent(items, 12, 12.3D)
        Dim wantCall As String = KeepStoreMetaPixel.BuildViewContentCall(12, 12.3D)
        Check(KeepStoreMetaPixel.TakeViewContentCall(items, "~/articolo.aspx") = wantCall AndAlso KeepStoreMetaPixel.TakeViewContentCall(items, "~/ARTICOLO.ASPX") = wantCall, "ViewContent: deposito letto sulla scheda prodotto")
        Check(KeepStoreMetaPixel.TakeViewContentCall(items, "~/default.aspx") = "" AndAlso KeepStoreMetaPixel.TakeViewContentCall(items, "~/articoli.aspx") = "" AndAlso KeepStoreMetaPixel.TakeViewContentCall(items, "~/carrello.aspx") = "" AndAlso KeepStoreMetaPixel.TakeViewContentCall(items, Nothing) = "", "ViewContent: su ogni altra pagina niente evento")
        Dim bad As New System.Collections.Hashtable()
        bad(KeepStoreMetaPixel.ViewContentItemsKey) = "fbq('track','Purchase');"
        Check(KeepStoreMetaPixel.TakeViewContentCall(bad, "~/articolo.aspx") = "", "ViewContent: un valore di altro tipo nel deposito non esce")
        Dim neg As New System.Collections.Hashtable()
        KeepStoreMetaPixel.DepositViewContent(neg, 0, 10D)
        Check(KeepStoreMetaPixel.TakeViewContentCall(neg, "~/articolo.aspx") = "", "ViewContent: deposito con id non valido non esce")
        Dim zero As New System.Collections.Hashtable()
        KeepStoreMetaPixel.DepositViewContent(zero, 5, 0D)
        Check(Not zero.Contains(KeepStoreMetaPixel.ViewContentItemsKey), "ViewContent: senza prezzo valido non si deposita nulla")

        Dim full As String = KeepStoreMetaPixel.BuildPixelScript("1234567890123456", wantCall)
        Dim iView2 As Integer = full.IndexOf("fbq('track','PageView');", StringComparison.Ordinal)
        Dim iVc As Integer = full.IndexOf("fbq('track','ViewContent',", StringComparison.Ordinal)
        Check(iView2 > 0 AndAlso iVc > iView2 AndAlso CountOf(full, "fbq('track','ViewContent'") = 1 AndAlso CountOf(full, "fbq('track'") = 2 AndAlso CountOf(full, "fbq('init'") = 1 AndAlso CountOf(full, "<script") = 1 AndAlso full.TrimEnd().EndsWith("</script>"), "ViewContent: dopo PageView, una sola volta, nello stesso snippet")
        Check(KeepStoreMetaPixel.BuildPixelScript("1234567890123456", "") = px AndAlso KeepStoreMetaPixel.BuildPixelScript("1234567890123456", Nothing) = px, "ViewContent: senza eventi aggiuntivi lo snippet e invariato")
        Check(KeepStoreMetaPixel.BuildPixelScript("abc", wantCall) = "" AndAlso KeepStoreMetaPixel.BuildPixelScript(Nothing, wantCall) = "", "ViewContent: senza ID valido nessuno snippet")
        Check(KeepStoreMetaPixel.BuildPixelScript("1234567890123456", "alert(1)") = px, "ViewContent: una chiamata non prevista non entra nello snippet")

        ' --- pixel: Purchase (META-PIXEL-1C) ---
        Dim ids As New List(Of Integer)()
        ids.Add(5) : ids.Add(9) : ids.Add(5) : ids.Add(0) : ids.Add(-3) : ids.Add(12)
        Check(KeepStoreMetaPixel.BuildPurchaseCall(123, 12.3D, ids) = "fbq('track','Purchase',{content_ids:['5','9','12'],content_type:'product',value:12.30,currency:'EUR'},{eventID:'123'});", "Purchase: id articolo distinti e positivi come testo, valore, EUR, eventID del documento")
        Check(KeepStoreMetaPixel.BuildPurchaseCall(7, 69.95997D, ids).Contains("value:69.96,"), "Purchase: totale a 5 decimali arrotondato al centesimo")
        Check(KeepStoreMetaPixel.BuildPurchaseCall(7, 0.005D, ids).Contains("value:0.01,") AndAlso KeepStoreMetaPixel.BuildPurchaseCall(7, 0.004D, ids) = "", "Purchase: mezzo centesimo verso l'alto e 0.004 senza evento")
        Check(KeepStoreMetaPixel.BuildPurchaseCall(7, 999999.994D, ids).Contains("value:999999.99,") AndAlso KeepStoreMetaPixel.BuildPurchaseCall(7, 999999.995D, ids) = "" AndAlso KeepStoreMetaPixel.BuildPurchaseCall(7, 0D, ids) = "" AndAlso KeepStoreMetaPixel.BuildPurchaseCall(7, -1D, ids) = "", "Purchase: soglie dopo l'arrotondamento")
        Check(KeepStoreMetaPixel.BuildPurchaseCall(0, 10D, ids) = "" AndAlso KeepStoreMetaPixel.BuildPurchaseCall(-1, 10D, ids) = "", "Purchase: documento non valido senza evento")
        Check(KeepStoreMetaPixel.BuildPurchaseCall(7, 10D, Nothing) = "fbq('track','Purchase',{value:10.00,currency:'EUR'},{eventID:'7'});" AndAlso KeepStoreMetaPixel.BuildPurchaseCall(7, 10D, New List(Of Integer)()) = "fbq('track','Purchase',{value:10.00,currency:'EUR'},{eventID:'7'});", "Purchase: senza articoli solo valore e valuta")
        Dim manyIds As New List(Of Integer)()
        For n As Integer = 1 To 80
            manyIds.Add(n)
        Next
        Check(CountOf(KeepStoreMetaPixel.BuildPurchaseCall(7, 10D, manyIds), "','") = 50 AndAlso KeepStoreMetaPixel.BuildPurchaseCall(7, 10D, manyIds).Contains("'50'],") AndAlso Not KeepStoreMetaPixel.BuildPurchaseCall(7, 10D, manyIds).Contains("'51'"), "Purchase: al massimo 50 articoli")
        Dim keptCulture2 As CultureInfo = System.Threading.Thread.CurrentThread.CurrentCulture
        Dim cultureOk2 As Boolean = True
        For Each cname2 As String In New String() {"it-IT", "ar-SA", "fr-FR"}
            System.Threading.Thread.CurrentThread.CurrentCulture = New CultureInfo(cname2)
            If KeepStoreMetaPixel.BuildPurchaseCall(1234, 1234.5D, ids) <> "fbq('track','Purchase',{content_ids:['5','9','12'],content_type:'product',value:1234.50,currency:'EUR'},{eventID:'1234'});" Then cultureOk2 = False
        Next
        System.Threading.Thread.CurrentThread.CurrentCulture = keptCulture2
        Check(cultureOk2, "Purchase: la cultura del server non cambia il formato")

        ' predicato del pagamento: ordine (tipo 4) offline sempre, online solo se pagato; mai un preventivo
        Check(KeepStoreMetaPixel.IsPurchaseAllowed(4, False, False) AndAlso KeepStoreMetaPixel.IsPurchaseAllowed(4, False, True) AndAlso KeepStoreMetaPixel.IsPurchaseAllowed(4, True, True), "Purchase: ordine offline o online pagato")
        Check(Not KeepStoreMetaPixel.IsPurchaseAllowed(4, True, False), "Purchase: ordine online non pagato non conta")
        Check(Not KeepStoreMetaPixel.IsPurchaseAllowed(2, False, True) AndAlso Not KeepStoreMetaPixel.IsPurchaseAllowed(0, False, False) AndAlso Not KeepStoreMetaPixel.IsPurchaseAllowed(3, True, True), "Purchase: un documento diverso da un ordine non conta")

        ' pagine: le pagine d'ordine NON sono pagine del pixel normale (niente PageView con l'indirizzo sensibile)
        Check(KeepStoreMetaPixel.IsPurchasePage("~/ordine.aspx") AndAlso KeepStoreMetaPixel.IsPurchasePage("~/DOCUMENTIDETTAGLIO.ASPX") AndAlso Not KeepStoreMetaPixel.IsPurchasePage("~/default.aspx") AndAlso Not KeepStoreMetaPixel.IsPurchasePage("~/articolo.aspx") AndAlso Not KeepStoreMetaPixel.IsPurchasePage("~/ordine_coupon.aspx") AndAlso Not KeepStoreMetaPixel.IsPurchasePage("~/carrello.aspx") AndAlso Not KeepStoreMetaPixel.IsPurchasePage(Nothing), "Purchase: solo ordine e dettaglio documento")
        Check(Not KeepStoreMetaPixel.IsPixelPage("~/ordine.aspx") AndAlso Not KeepStoreMetaPixel.IsPixelPage("~/documentidettaglio.aspx"), "Purchase: le pagine d'ordine non sono pagine del PageView")

        ' deposito e lettura
        Dim pItems As New System.Collections.Hashtable()
        Dim pdata As New KeepStoreMetaPixel.PurchaseData(123, 4, 55L, 12.3D, ids)
        Check(KeepStoreMetaPixel.TakePurchase(pItems, "~/ordine.aspx") Is Nothing AndAlso KeepStoreMetaPixel.TakePurchase(Nothing, "~/ordine.aspx") Is Nothing, "Purchase: senza deposito niente")
        KeepStoreMetaPixel.DepositPurchase(pItems, pdata)
        Dim taken As KeepStoreMetaPixel.PurchaseData = KeepStoreMetaPixel.TakePurchase(pItems, "~/ordine.aspx")
        Check(taken IsNot Nothing AndAlso taken.DocumentId = 123 AndAlso taken.CompanyId = 4 AndAlso taken.UtentiId = 55L AndAlso KeepStoreMetaPixel.TakePurchase(pItems, "~/documentidettaglio.aspx") IsNot Nothing, "Purchase: deposito letto sulle due pagine d'ordine")
        Check(KeepStoreMetaPixel.TakePurchase(pItems, "~/default.aspx") Is Nothing AndAlso KeepStoreMetaPixel.TakePurchase(pItems, "~/articolo.aspx") Is Nothing AndAlso KeepStoreMetaPixel.TakePurchase(pItems, Nothing) Is Nothing, "Purchase: su ogni altra pagina niente")
        Dim pBad As New System.Collections.Hashtable()
        pBad(KeepStoreMetaPixel.PurchaseItemsKey) = "fbq('track','Purchase');"
        Check(KeepStoreMetaPixel.TakePurchase(pBad, "~/ordine.aspx") Is Nothing, "Purchase: un valore di altro tipo non esce")
        Dim pNone As New System.Collections.Hashtable()
        KeepStoreMetaPixel.DepositPurchase(pNone, New KeepStoreMetaPixel.PurchaseData(0, 4, 55L, 10D, ids))
        KeepStoreMetaPixel.DepositPurchase(pNone, New KeepStoreMetaPixel.PurchaseData(5, 0, 55L, 10D, ids))
        KeepStoreMetaPixel.DepositPurchase(pNone, New KeepStoreMetaPixel.PurchaseData(5, 4, 55L, 0D, ids))
        KeepStoreMetaPixel.DepositPurchase(pNone, Nothing)
        Check(pNone.Count = 0, "Purchase: dati non validi non si depositano")

        ' snippet solo-Purchase: autoConfig falso prima di init, nessun PageView, una sola chiamata
        Dim pcall As String = KeepStoreMetaPixel.BuildPurchaseCall(123, 12.3D, ids)
        Dim ps As String = KeepStoreMetaPixel.BuildPurchaseOnlyScript("1234567890123456", pcall)
        Dim jAuto As Integer = ps.IndexOf("fbq('set','autoConfig',false,'1234567890123456');", StringComparison.Ordinal)
        Dim jInit As Integer = ps.IndexOf("fbq('init','1234567890123456');", StringComparison.Ordinal)
        Dim jPur As Integer = ps.IndexOf("fbq('track','Purchase',", StringComparison.Ordinal)
        Check(jAuto > 0 AndAlso jInit > jAuto AndAlso jPur > jInit AndAlso Not ps.Contains("PageView") AndAlso CountOf(ps, "fbq('track'") = 1 AndAlso CountOf(ps, "<script") = 1 AndAlso Not ps.Contains("noscript") AndAlso ps.Contains("https://connect.facebook.net/en_US/fbevents.js"), "Purchase: snippet senza PageView, autoConfig falso prima di init")
        Check(KeepStoreMetaPixel.BuildPurchaseOnlyScript("abc", pcall) = "" AndAlso KeepStoreMetaPixel.BuildPurchaseOnlyScript(Nothing, pcall) = "" AndAlso KeepStoreMetaPixel.BuildPurchaseOnlyScript("1234567890123456", "") = "" AndAlso KeepStoreMetaPixel.BuildPurchaseOnlyScript("1234567890123456", "alert(1)") = "" AndAlso KeepStoreMetaPixel.BuildPurchaseOnlyScript("1234567890123456", Nothing) = "", "Purchase: senza ID o evento valido nessuno snippet")

        Console.WriteLine("failures=" & failures.ToString(CultureInfo.InvariantCulture))
        Return If(failures = 0, 0, 1)
    End Function
End Module
