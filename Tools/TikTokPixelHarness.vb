Option Strict On
Option Explicit On

Imports System
Imports System.Collections
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Threading

' TIKTOK-PIXEL-1A: prova unitaria di KeepStoreTikTokPixel + finalita t di KeepStoreConsent + bit 8 della CSP. Compilata con App_Code\KeepStoreConsent.vb,
' KeepStoreContentSecurityPolicy.vb, KeepStoreMetaPixel.vb (deposito comune del ViewContent) e KeepStoreTikTokPixel.vb. Solo ASCII.
Module TikTokPixelHarness
    Private failures As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        If ok Then
            Console.WriteLine("  ok " & name)
        Else
            failures += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function CountOf(ByVal text As String, ByVal needle As String) As Integer
        Dim n As Integer = 0
        Dim i As Integer = text.IndexOf(needle, StringComparison.Ordinal)
        While i >= 0
            n += 1
            i = text.IndexOf(needle, i + needle.Length, StringComparison.Ordinal)
        End While
        Return n
    End Function

    ' Tutti i sottoinsiemi canonici (non vuoti) di "mstw".
    Private Function Subsets() As List(Of String)
        Dim letters As String = "mstw"
        Dim result As New List(Of String)()
        For mask As Integer = 1 To 15
            Dim s As String = String.Empty
            For i As Integer = 0 To 3
                If (mask And (1 << i)) <> 0 Then s &= letters(i)
            Next
            result.Add(s)
        Next
        Return result
    End Function

    Public Function Main() As Integer
        Thread.CurrentThread.CurrentCulture = New CultureInfo("it-IT")
        Dim t0 As DateTime = New DateTime(2026, 11, 28, 10, 0, 0, DateTimeKind.Utc)
        Dim ep As String = KeepStoreConsent.EpochOf(t0).ToString(CultureInfo.InvariantCulture)
        Dim qd As String = ChrW(34)

        ' --- finalita t nel consenso ---
        Check(KeepStoreConsent.ScopeTikTok = "t", "ambito: t")
        Check(KeepStoreConsent.ActiveScopes(True, True, True, tiktok:=True) = "mstw" AndAlso KeepStoreConsent.ActiveScopes(False, False, False, tiktok:=True) = "t" AndAlso KeepStoreConsent.ActiveScopes(True, True, False, tiktok:=True) = "mtw" AndAlso KeepStoreConsent.ActiveScopes(False, False, True, tiktok:=True) = "st" AndAlso KeepStoreConsent.ActiveScopes(True, True, True) = "msw", "ambiti: t al suo posto alfabetico (m s t w), senza t come prima")
        Check(KeepStoreConsent.ScopesFor("", "", True, True, tiktokPixelId:="ABCDEFGHIJ0123456789") = "t" AndAlso KeepStoreConsent.ScopesFor("1234567890", "999", True, True, tiktokPixelId:="ABCDEFGHIJ0123456789") = "mstw" AndAlso KeepStoreConsent.ScopesFor("1234567890", "", False, False, tiktokPixelId:="") = "m" AndAlso KeepStoreConsent.ScopesFor("", "", True, True, tiktokPixelId:=Nothing) = "", "ambiti dell'azienda: codice TikTok valido = t")
        Check(KeepStoreConsent.IsAnyScopeInUse(False, False, False, tiktokEnabled:=True) AndAlso Not KeepStoreConsent.IsAnyScopeInUse(False, False, False, tiktokEnabled:=False) AndAlso Not KeepStoreConsent.IsAnyScopeInUse(False, False, False), "consenso in uso con il solo TikTok acceso")
        For Each bad As String In New String() {"tm", "mts", "tt", "T", "x", "", "mstwx", "wt"}
            Check(Not KeepStoreConsent.IsCanonicalScopes(bad), "ambiti non canonici rifiutati: " & bad)
        Next
        ' matrice: ogni insieme mostrato (15) con ogni sottoinsieme accettato o nessuno: 80 abbinamenti
        Dim combos As Integer = 0
        Dim matrixOk As Boolean = True
        Dim all As List(Of String) = Subsets()
        For Each shownSet As String In all
            Dim accs As New List(Of String)()
            accs.Add(String.Empty)
            For Each a As String In all
                If KeepStoreConsent.IntersectScopes(a, shownSet) = a Then accs.Add(a)
            Next
            For Each acc As String In accs
                combos += 1
                Dim v As String = KeepStoreConsent.BuildValue(shownSet, acc, t0)
                For Each ch As Char In "mstw"
                    Dim one As String = ch.ToString()
                    Dim want As KeepStoreConsent.ConsentState
                    If shownSet.IndexOf(ch) < 0 Then
                        want = KeepStoreConsent.ConsentState.None
                    ElseIf acc.IndexOf(ch) >= 0 Then
                        want = KeepStoreConsent.ConsentState.Accepted
                    Else
                        want = KeepStoreConsent.ConsentState.Rejected
                    End If
                    If KeepStoreConsent.ParseValue(v, one, t0) <> want Then matrixOk = False
                Next
                If KeepStoreConsent.AcceptedScopes(v, t0) <> acc Then matrixOk = False
            Next
        Next
        Check(matrixOk AndAlso combos = 80, "consenso: gli 80 abbinamenti mostrati/accettati con quattro finalita, ogni finalita per se (" & combos.ToString(CultureInfo.InvariantCulture) & ")")
        ' scelte v3 registrate prima di TikTok: restano valide per Meta e Google, per t non c'e scelta (banner di nuovo)
        Check(KeepStoreConsent.ParseValue("v3:msw:mw:" & ep, "m", t0) = KeepStoreConsent.ConsentState.Accepted AndAlso KeepStoreConsent.ParseValue("v3:msw:mw:" & ep, "s", t0) = KeepStoreConsent.ConsentState.Rejected AndAlso KeepStoreConsent.ParseValue("v3:msw:mw:" & ep, "t", t0) = KeepStoreConsent.ConsentState.None AndAlso KeepStoreConsent.ParseValue("v3:msw:mw:" & ep, "mtw", t0) = KeepStoreConsent.ConsentState.None, "compatibilita: le scelte gia registrate valgono per Meta e Google; per TikTok si richiede la scelta")
        Check(KeepStoreConsent.ParseValue("v3:mt:t:" & ep, "t", t0) = KeepStoreConsent.ConsentState.Accepted AndAlso KeepStoreConsent.ParseValue("v3:mt:t:" & ep, "m", t0) = KeepStoreConsent.ConsentState.Rejected AndAlso KeepStoreConsent.ParseValue("v3:mt:m:" & ep, "t", t0) = KeepStoreConsent.ConsentState.Rejected AndAlso KeepStoreConsent.ParseValue("v3:tm:tm:" & ep, "t", t0) = KeepStoreConsent.ConsentState.None AndAlso KeepStoreConsent.ParseValue("v3:m:t:" & ep, "t", t0) = KeepStoreConsent.ConsentState.None, "consenso: Meta e TikTok indipendenti; ordine sbagliato o accettata non mostrata = nessuna scelta")
        Dim okF As Boolean = False
        Dim accF As String = KeepStoreConsent.AcceptedFromFields(New String() {"t", "m"}, "mstw", okF)
        Dim okB As Boolean = True
        KeepStoreConsent.AcceptedFromFields(New String() {"t"}, "msw", okB)
        Check(okF AndAlso accF = "mt" AndAlso Not okB, "caselle: t riordinata; t non mostrata rifiutata")
        Dim banner As String = KeepStoreConsent.BuildBannerHtml("/", True, "/consent.aspx", "/privacy.aspx", "mt", "m", False)
        Check(banner.Contains("value=" & qd & "t" & qd) AndAlso banner.Contains("TikTok: pubblicit&agrave; e misura delle visite") AndAlso banner.Contains(KeepStoreConsent.PurposeText("t"c)) AndAlso banner.Contains("name=" & qd & "s" & qd & " value=" & qd & "mt" & qd) AndAlso CountOf(banner, "checked=" & qd & "checked" & qd) = 1, "banner: casella TikTok spenta se non accettata, testo della finalita, campo s con mt")
        Check(KeepStoreConsent.PurposeText("t"c).Contains("TikTok") AndAlso KeepStoreConsent.PurposeText("t"c).Contains("indirizzo IP") AndAlso KeepStoreConsent.PurposeText("t"c).Contains("prezzo"), "testo: dice a chi vanno i dati e quali (pagine, articoli con prezzo, IP, browser)")
        ' cookie da far scadere al rifiuto di TikTok
        Dim names As String() = KeepStoreConsent.TikTokCookieNamesToExpire(New String() {"_fbp", "ttcsid_ABC123XYZ", "ttcsid_OLD0000000000000000", "ttcsid_", "ttcsid_a;b", "ttcsid_ABC123XYZ", Nothing, "TTCSID_X", "ttcsid_" & New String("A"c, 65), "__Host-KeepStoreConsent"})
        Check(String.Join(",", names) = "_ttp,ttclid,ttcsid,ttcsid_ABC123XYZ,ttcsid_OLD0000000000000000", "scadenza TikTok: _ttp, ttclid, ttcsid e ogni ttcsid_<codice> ricevuto (anche di un codice vecchio), nomi strani esclusi, senza doppioni: " & String.Join(",", names))
        Check(String.Join(",", KeepStoreConsent.TikTokCookieNamesToExpire(Nothing)) = "_ttp,ttclid,ttcsid", "scadenza TikTok: senza cookie ricevuti i tre nomi fissi")
        Check(String.Join(",", KeepStoreConsent.MetaTrackingCookieNames) = "_fbp,_fbc", "scadenza Meta: _fbp e _fbc")

        ' --- interruttore, pagine, codice ---
        Check(KeepStoreTikTokPixel.EnabledSettingName = "KeepStore.TikTokPixel.Enabled" AndAlso KeepStoreTikTokPixel.IsEnabledText(" TRUE ") AndAlso Not KeepStoreTikTokPixel.IsEnabledText("1") AndAlso Not KeepStoreTikTokPixel.IsEnabledText(Nothing) AndAlso Not KeepStoreTikTokPixel.IsEnabledText("") AndAlso Not KeepStoreTikTokPixel.IsEnabled(), "interruttore: solo true, spento senza chiave")
        Check(KeepStoreTikTokPixel.IsPixelPage("~/default.aspx") AndAlso KeepStoreTikTokPixel.IsPixelPage("~/ARTICOLI.aspx") AndAlso KeepStoreTikTokPixel.IsPixelPage("~/articolo.aspx") AndAlso Not KeepStoreTikTokPixel.IsPixelPage("~/carrello.aspx") AndAlso Not KeepStoreTikTokPixel.IsPixelPage("~/ordine.aspx") AndAlso Not KeepStoreTikTokPixel.IsPixelPage("~/articolo.aspx/x") AndAlso Not KeepStoreTikTokPixel.IsPixelPage(Nothing), "pagine: solo HOME, catalogo e scheda")
        Dim goodId As String = "ABCDEFGHIJ0123456789"
        Check(KeepStoreTikTokPixel.ParsePixelId(goodId) = goodId AndAlso KeepStoreTikTokPixel.ParsePixelId(New String("A"c, 16)) = New String("A"c, 16) AndAlso KeepStoreTikTokPixel.ParsePixelId(New String("9"c, 32)) = New String("9"c, 32), "codice: maiuscole e cifre, da 16 a 32")
        For Each bad As String In New String() {"abcdefghij0123456789", New String("A"c, 15), New String("A"c, 33), goodId & vbLf, " " & goodId, "ABCDEFGHIJ012345678'", "ABCDEFGHIJ01234567" & ChrW(&H661) & "9", "", Nothing}
            Check(KeepStoreTikTokPixel.ParsePixelId(bad) = "", "codice non valido rifiutato: " & If(bad Is Nothing, "(nulla)", bad.Replace(vbLf, "\n")))
        Next
        Dim rows As New List(Of KeyValuePair(Of Integer, String))()
        rows.Add(New KeyValuePair(Of Integer, String)(1, " " & goodId & " "))
        rows.Add(New KeyValuePair(Of Integer, String)(2, "BBBBBBBBBBBBBBBBBBBB"))
        rows.Add(New KeyValuePair(Of Integer, String)(2, "CCCCCCCCCCCCCCCCCCCC"))
        rows.Add(New KeyValuePair(Of Integer, String)(3, "corto"))
        rows.Add(New KeyValuePair(Of Integer, String)(0, goodId))
        Dim picked As Dictionary(Of Integer, String) = KeepStoreTikTokPixel.PickPixelIds(rows)
        Check(picked.Count = 1 AndAlso picked(1) = goodId, "codici per azienda: spazi tolti, id su due righe e codici non validi esclusi")

        ' --- snippet ---
        Dim official As String = "!function (w, d, t) {" & vbCrLf &
            "w.TiktokAnalyticsObject=t;var ttq=w[t]=w[t]||[];ttq.methods=[""page"",""track"",""identify"",""instances"",""debug"",""on"",""off"",""once"",""ready"",""alias"",""group"",""enableCookie"",""disableCookie""],ttq.setAndDefer=function(t,e){t[e]=function(){t.push([e].concat(Array.prototype.slice.call(arguments,0)))}};for(var i=0;i<ttq.methods.length;i++)ttq.setAndDefer(ttq,ttq.methods[i]);ttq.instance=function(t){for(var e=ttq._i[t]||[],n=0;n<ttq.methods.length;n++)ttq.setAndDefer(e,ttq.methods[n]);return e},ttq.load=function(e,n){var i=""https://analytics.tiktok.com/i18n/pixel/events.js"";ttq._i=ttq._i||{},ttq._i[e]=[],ttq._i[e]._u=i,ttq._t=ttq._t||{},ttq._t[e]=+new Date,ttq._o=ttq._o||{},ttq._o[e]=n||{};var o=document.createElement(""script"");o.type=""text/javascript"",o.async=!0,o.src=i+""?sdkid=""+e+""&lib=""+t;var a=document.getElementsByTagName(""script"")[0];a.parentNode.insertBefore(o,a)};" & vbCrLf
        Dim vc As String = KeepStoreTikTokPixel.BuildViewContentCall(18108, 12.345D)
        Dim plain As String = KeepStoreTikTokPixel.BuildPixelScript(goodId, String.Empty)
        Dim withVc As String = KeepStoreTikTokPixel.BuildPixelScript(goodId, vc)
        Dim wantPlain As String = "<script>" & vbCrLf & official & "ttq.load('" & goodId & "');" & vbCrLf & "ttq.page();" & vbCrLf & "}(window, document, 'ttq');" & vbCrLf & "</script>" & vbCrLf
        Dim wantVc As String = "<script>" & vbCrLf & official & "ttq.load('" & goodId & "');" & vbCrLf & "ttq.page();" & vbCrLf & vc & vbCrLf & "}(window, document, 'ttq');" & vbCrLf & "</script>" & vbCrLf
        Check(plain = wantPlain, "snippet: codice base ufficiale, load e page, nient'altro")
        Check(withVc = wantVc, "snippet: ViewContent dopo page, dentro lo stesso script")
        Check(vc = "ttq.track('ViewContent',{contents:[{content_id:'18108',quantity:1,price:12.35}],content_type:'product',value:12.35,currency:'EUR'});", "ViewContent: id articolo come testo, un pezzo, prezzo con punto e mezzo centesimo in su: " & vc)
        Check(CountOf(withVc, "ttq.identify(") = 0 AndAlso CountOf(withVc, ".identify(") = 0 AndAlso CountOf(withVc, "noscript") = 0 AndAlso CountOf(withVc, "holdConsent") = 0 AndAlso CountOf(withVc, "<img") = 0 AndAlso CountOf(withVc, "ttq.load(") = 1 AndAlso CountOf(withVc, "ttq.page();") = 1, "snippet: mai identify chiamato, niente noscript, niente holdConsent, un solo load e page")
        Check(KeepStoreTikTokPixel.BuildPixelScript(goodId, "ttq.identify({email:'x'});") = wantPlain AndAlso KeepStoreTikTokPixel.BuildPixelScript(goodId, "fbq('track','ViewContent',{});") = wantPlain AndAlso KeepStoreTikTokPixel.BuildPixelScript(goodId, Nothing) = wantPlain, "snippet: chiamate estranee (identify, Meta) non entrano mai")
        Check(KeepStoreTikTokPixel.BuildPixelScript("abc", vc) = "" AndAlso KeepStoreTikTokPixel.BuildPixelScript("", vc) = "" AndAlso KeepStoreTikTokPixel.BuildPixelScript(Nothing, vc) = "" AndAlso KeepStoreTikTokPixel.BuildPixelScript(goodId & "');alert(1);//", vc) = "", "snippet: vuoto con un codice non valido (anche con apici)")
        Check(KeepStoreTikTokPixel.BuildViewContentCall(0, 10D) = "" AndAlso KeepStoreTikTokPixel.BuildViewContentCall(5, 0D) = "" AndAlso KeepStoreTikTokPixel.BuildViewContentCall(5, 0.004D) = "" AndAlso KeepStoreTikTokPixel.BuildViewContentCall(5, -1D) = "" AndAlso KeepStoreTikTokPixel.BuildViewContentCall(5, 999999.995D) = "" AndAlso KeepStoreTikTokPixel.BuildViewContentCall(5, 999999.994D).Contains("price:999999.99}") AndAlso KeepStoreTikTokPixel.BuildViewContentCall(5, 0.005D).Contains("value:0.01,"), "ViewContent: limiti 0 < prezzo < 1.000.000 dopo l'arrotondamento")
        Dim items As New Hashtable()
        KeepStoreMetaPixel.DepositViewContent(items, 18108, 12.345D)
        Check(KeepStoreTikTokPixel.TakeViewContentCall(items, "~/articolo.aspx") = vc AndAlso KeepStoreTikTokPixel.TakeViewContentCall(items, "~/ARTICOLO.aspx") = vc AndAlso KeepStoreTikTokPixel.TakeViewContentCall(items, "~/default.aspx") = "" AndAlso KeepStoreTikTokPixel.TakeViewContentCall(items, "~/articoli.aspx") = "" AndAlso KeepStoreTikTokPixel.TakeViewContentCall(Nothing, "~/articolo.aspx") = "" AndAlso KeepStoreTikTokPixel.TakeViewContentCall(items, Nothing) = "", "ViewContent: solo sulla scheda, dallo stesso deposito di Meta")
        Check(KeepStoreMetaPixel.TakeViewContentCall(items, "~/articolo.aspx").StartsWith("fbq('track','ViewContent',{", StringComparison.Ordinal) AndAlso KeepStoreTikTokPixel.TakeViewContentCall(items, "~/articolo.aspx") = vc, "deposito comune: lo leggono sia Meta sia TikTok, nessuno lo consuma")
        Dim wrong As New Hashtable()
        wrong(KeepStoreMetaPixel.ViewContentItemsKey) = "ttq.track('ViewContent',{});"
        Check(KeepStoreTikTokPixel.TakeViewContentCall(wrong, "~/articolo.aspx") = "", "ViewContent: un deposito di tipo diverso non vale")

        ' --- CSP ---
        Dim dfl As String = "'self' 'unsafe-inline' 'unsafe-eval' data: blob:"
        Dim tth As String = "https://analytics.tiktok.com https://analytics-ipv6.tiktokw.us https://ads.tiktok.com"
        Dim c8 As String = KeepStoreContentSecurityPolicy.Compose(8)
        Check(c8 = "default-src " & dfl & "; img-src 'self' data: blob: " & tth & "; media-src 'self' data: blob:; font-src 'self' data:; connect-src 'self' *; frame-ancestors 'self'; script-src " & dfl & " " & tth & ";", "csp: solo TikTok, script e immagine dai tre host ufficiali, nessun frame: " & c8)
        Dim c12 As String = KeepStoreContentSecurityPolicy.Compose(12)
        Check(c12.Contains("img-src 'self' data: blob: https://www.facebook.com " & tth & ";") AndAlso c12.Contains("script-src " & dfl & " https://connect.facebook.net " & tth & ";") AndAlso CountOf(c12, "frame-src") = 0, "csp: Meta e TikTok insieme si sommano")
        Dim c15 As String = KeepStoreContentSecurityPolicy.Compose(15)
        Check(c15.Contains("script-src " & dfl & " https://apis.google.com https://www.gstatic.com https://connect.facebook.net " & tth & ";") AndAlso c15.Contains(" frame-src 'self' data: blob: https://www.google.com;") AndAlso CountOf(c15, "bytedance") = 0 AndAlso CountOf(c15, "sslocal") = 0 AndAlso CountOf(c15, "script-src") = 1 AndAlso CountOf(c15, "img-src") = 1, "csp: tutti e quattro, un solo script-src e img-src, niente schemi delle app")
        Check(KeepStoreContentSecurityPolicy.Compose(7).IndexOf("tiktok", StringComparison.Ordinal) < 0 AndAlso KeepStoreContentSecurityPolicy.Compose(16) = KeepStoreContentSecurityPolicy.Strict(), "csp: TikTok solo con il suo bit; bit sconosciuti ignorati")

        Console.WriteLine("TIKTOK_UNIT failures=" & failures.ToString(CultureInfo.InvariantCulture))
        Return If(failures = 0, 0, 1)
    End Function
End Module
