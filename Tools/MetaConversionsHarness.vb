Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.IO
Imports System.Text
Imports System.Threading

' META-CAPI-1B. Prova unitaria della Conversions API lato sito (App_Code\KeepStoreMetaConversions.vb, compilato con il nucleo DPAPI, KeepStoreMetaPixel.vb,
' KeepStoreConsent.vb, KeepStoreContentSecurityPolicy.vb e questo file da Tools\Test-MetaConversions.ps1). Attesi scritti a mano. Nessuna rete: trasporto finto.
' Solo valori sintetici; il deposito usa DPAPI vero in una cartella temporanea.
Public Module MetaConversionsHarness
    Private failures As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        If ok Then
            Console.WriteLine("ok " & name)
        Else
            failures += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private NotInheritable Class FakeTransport
        Implements IKeepStoreMetaTransport
        Public Calls As Integer
        Public LastUrl As String
        Public LastBody As String
        Public Status As Integer = 200
        Public ThrowIt As Boolean
        Public Function Post(ByVal url As String, ByVal body As String) As Integer Implements IKeepStoreMetaTransport.Post
            Calls += 1
            LastUrl = url
            LastBody = body
            If ThrowIt Then Throw New IOException("rete")
            Return Status
        End Function
    End Class

    Public Function Main() As Integer
        Dim prev As CultureInfo = Thread.CurrentThread.CurrentCulture
        Thread.CurrentThread.CurrentCulture = New CultureInfo("it-IT")
        Try
            RunAll()
        Finally
            Thread.CurrentThread.CurrentCulture = prev
        End Try
        Console.WriteLine("META_CAPI_UNIT failures=" & failures.ToString(CultureInfo.InvariantCulture))
        Return If(failures = 0, 0, 1)
    End Function

    Private Sub RunAll()
        ' --- interruttore e data minima del consenso ---
        Check(KeepStoreMetaConversions.IsEnabledText("true") AndAlso KeepStoreMetaConversions.IsEnabledText(" TRUE ") AndAlso Not KeepStoreMetaConversions.IsEnabledText("") AndAlso Not KeepStoreMetaConversions.IsEnabledText(Nothing) AndAlso Not KeepStoreMetaConversions.IsEnabledText("1"), "interruttore: acceso solo con true")
        Check(KeepStoreMetaConversions.EnabledSettingName = "KeepStore.MetaConversionsApi.Enabled" AndAlso KeepStoreMetaConversions.ConsentSinceSettingName = "KeepStore.MetaConversionsApi.ConsentSince", "nomi delle impostazioni")
        Check(KeepStoreMetaConversions.ParseConsentSince("2026-12-01") = 1796083200L AndAlso KeepStoreMetaConversions.ParseConsentSince("") = 0L AndAlso KeepStoreMetaConversions.ParseConsentSince(Nothing) = 0L, "data minima: 2026-12-01 = epoca UTC esatta, vuota = nessuna data")
        Check(KeepStoreMetaConversions.ParseConsentSince("01/12/2026") = -1L AndAlso KeepStoreMetaConversions.ParseConsentSince("2026-13-01") = -1L AndAlso KeepStoreMetaConversions.ParseConsentSince("2026-12-01T00:00") = -1L, "data minima: formato diverso da yyyy-MM-dd = non valida")
        Check(KeepStoreMetaConversions.IsConsentRecentEnough(1796083200L, 1796083200L) AndAlso KeepStoreMetaConversions.IsConsentRecentEnough(1796083201L, 1796083200L) AndAlso Not KeepStoreMetaConversions.IsConsentRecentEnough(1796083199L, 1796083200L), "data minima: scelta dalla data in poi")
        Check(KeepStoreMetaConversions.IsConsentRecentEnough(1L, 0L) AndAlso Not KeepStoreMetaConversions.IsConsentRecentEnough(1796083200L, -1L) AndAlso Not KeepStoreMetaConversions.IsConsentRecentEnough(0L, 0L), "data minima: nessuna data = ogni scelta valida; data non valida = nessun invio; epoca assente = nessun invio")
        Dim t0 As New DateTime(2026, 11, 28, 10, 0, 0, DateTimeKind.Utc)
        Check(KeepStoreConsent.ParseEpoch("v3:m:m:1795860000") = 1795860000L AndAlso KeepStoreConsent.ParseEpoch("v3:ms:-:1795860000") = 1795860000L AndAlso KeepStoreConsent.ParseEpoch("v2:m1:m:1795860000") = 0L AndAlso KeepStoreConsent.ParseEpoch("v1:m1:1795860000") = 0L AndAlso KeepStoreConsent.ParseEpoch("x") = 0L AndAlso KeepStoreConsent.ParseEpoch(Nothing) = 0L, "consenso: epoca letta solo da un valore v3 valido (le scelte v2 si richiedono)")

        ' --- IP, user agent, cookie ---
        Check(KeepStoreMetaConversions.PublicClientIp("93.184.216.34") = "93.184.216.34" AndAlso KeepStoreMetaConversions.PublicClientIp(" 93.184.216.34 ") = "93.184.216.34", "IP pubblico IPv4")
        Check(KeepStoreMetaConversions.PublicClientIp("2a00:1450:4002:80e::200e") = "2a00:1450:4002:80e::200e", "IP pubblico IPv6")
        Dim privates As String() = New String() {"10.0.0.5", "172.16.3.4", "172.31.255.255", "192.168.1.10", "127.0.0.1", "169.254.1.1", "::1", "fe80::1", "fd00::5", "fc00::1", "0.0.0.0", "100.64.0.1", "", "abc", Nothing, "1.2.3.4, 5.6.7.8"}
        Dim allPrivateOmitted As Boolean = True
        For Each ip As String In privates
            If KeepStoreMetaConversions.PublicClientIp(ip).Length > 0 Then allPrivateOmitted = False
        Next
        Check(allPrivateOmitted, "IP privato, loopback, link-local, locale univoco, CGNAT, vuoto o con piu indirizzi: omesso")
        Check(KeepStoreMetaConversions.PublicClientIp("172.32.0.1") = "172.32.0.1" AndAlso KeepStoreMetaConversions.PublicClientIp("::ffff:93.184.216.34") = "93.184.216.34", "IP ai bordi dei blocchi privati e IPv4 dentro IPv6")
        Check(KeepStoreMetaConversions.CleanUserAgent("Mozilla/5.0 (Windows)") = "Mozilla/5.0 (Windows)" AndAlso KeepStoreMetaConversions.CleanUserAgent("   ") = "" AndAlso KeepStoreMetaConversions.CleanUserAgent(Nothing) = "", "user agent: tenuto, vuoto = nessuno")
        Check(KeepStoreMetaConversions.CleanUserAgent(New String("a"c, 600)).Length = 512 AndAlso KeepStoreMetaConversions.CleanUserAgent("a" & vbLf & "b" & ChrW(0) & "c") = "a b c", "user agent: troncato a 512, caratteri di controllo come spazio")
        Check(KeepStoreMetaConversions.CleanFbp("fb.1.1558571054389.1098115397") = "fb.1.1558571054389.1098115397" AndAlso KeepStoreMetaConversions.CleanFbc("fb.1.1554763741205.AbCdEf_GhIj-123") = "fb.1.1554763741205.AbCdEf_GhIj-123", "cookie fbp e fbc validi tenuti")
        Check(KeepStoreMetaConversions.CleanFbp("fb.1.abc.123") = "" AndAlso KeepStoreMetaConversions.CleanFbp("fb.1.1558571054389.10981<x") = "" AndAlso KeepStoreMetaConversions.CleanFbc("fb.1.1554763741205." & New String("a"c, 600)) = "" AndAlso KeepStoreMetaConversions.CleanFbc("") = "" AndAlso KeepStoreMetaConversions.CleanFbp(Nothing) = "", "cookie fbp e fbc malformati o troppo lunghi: omessi")

        ' --- payload ---
        Dim url As String = "https://shop.example.test/ordine.aspx"
        Dim json As String = KeepStoreMetaConversions.BuildEventJson(123, 12.345D, New List(Of Integer)(New Integer() {5, 9, 5, 0}), 1796083200L, url, "93.184.216.34", "UA ""x""", "fb.1.1558571054389.1098115397", "")
        Dim expected As String = "[{""event_name"":""Purchase"",""event_time"":1796083200,""event_id"":""123"",""action_source"":""website"",""event_source_url"":""https://shop.example.test/ordine.aspx""," &
                                 """user_data"":{""client_ip_address"":""93.184.216.34"",""client_user_agent"":""UA \""x\"""",""fbp"":""fb.1.1558571054389.1098115397""}," &
                                 """custom_data"":{""currency"":""EUR"",""value"":12.35,""content_ids"":[""5"",""9""],""content_type"":""product""}}]"
        Check(json = expected, "payload: JSON esatto, valore arrotondato (12,345 -> 12.35 anche in it-IT), id distinti, cookie vuoto omesso, virgolette escapate")
        Dim noIp As String = KeepStoreMetaConversions.BuildEventJson(7, 10D, New List(Of Integer)(), 1796083200L, url, "", "UA", "", "")
        Check(noIp.Contains("""user_data"":{""client_user_agent"":""UA""}") AndAlso noIp.Contains("""custom_data"":{""currency"":""EUR"",""value"":10.00}") AndAlso Not noIp.Contains("content_ids"), "payload: senza IP e senza articoli (solo valore e valuta, come il browser)")
        Check(KeepStoreMetaConversions.BuildEventJson(7, 0.004D, Nothing, 1796083200L, url, "", "UA", "", "") = "" AndAlso KeepStoreMetaConversions.BuildEventJson(7, 999999.995D, Nothing, 1796083200L, url, "", "UA", "", "") = "", "payload: 0,004 e 999999,995 fuori dalle soglie come il browser")
        Check(KeepStoreMetaConversions.BuildEventJson(7, 0.005D, Nothing, 1796083200L, url, "", "UA", "", "").Contains("""value"":0.01"), "payload: 0,005 -> 0.01 come il browser")
        Check(KeepStoreMetaConversions.BuildEventJson(7, 10D, Nothing, 1796083200L, url, "", "", "", "") = "" AndAlso KeepStoreMetaConversions.BuildEventJson(0, 10D, Nothing, 1796083200L, url, "", "UA", "", "") = "" AndAlso KeepStoreMetaConversions.BuildEventJson(7, 10D, Nothing, 0L, url, "", "UA", "", "") = "", "payload: senza user agent, documento o ora = nessun evento")
        Check(KeepStoreMetaConversions.BuildEventJson(7, 10D, Nothing, 1796083200L, "http://shop.example.test/ordine.aspx", "", "UA", "", "") = "" AndAlso KeepStoreMetaConversions.BuildEventJson(7, 10D, Nothing, 1796083200L, "https://shop.example.test/ordine.aspx?c=x", "", "UA", "", "") = "" AndAlso KeepStoreMetaConversions.BuildEventJson(7, 10D, Nothing, 1796083200L, "https://shop.example.test/carrello.aspx", "", "UA", "", "") = "", "payload: indirizzo solo https, senza query, solo ricevuta o dettaglio")
        Dim many As New List(Of Integer)()
        For i As Integer = 1 To 60
            many.Add(i)
        Next
        Dim big As String = KeepStoreMetaConversions.BuildEventJson(7, 10D, many, 1796083200L, "https://shop.example.test/documentidettaglio.aspx", "", "UA", "", "")
        Check(big.Contains("""50""]") AndAlso Not big.Contains("""51""") AndAlso big.Contains("documentidettaglio.aspx"), "payload: al massimo 50 articoli, dettaglio documento ammesso")
        Dim browser As String = KeepStoreMetaPixel.BuildPurchaseCall(123, 12.345D, New List(Of Integer)(New Integer() {5, 9, 5, 0}))
        Check(browser = "fbq('track','Purchase',{content_ids:['5','9'],content_type:'product',value:12.35,currency:'EUR'},{eventID:'123'});", "browser invariato dopo l'estrazione della funzione condivisa")

        ' --- corpo della richiesta e indirizzo ---
        Dim body As String = KeepStoreMetaConversions.BuildFormBody("[{""a"":1}]", "TOKEN+/=&x")
        Check(body = "data=%5b%7b%22a%22%3a1%7d%5d&access_token=TOKEN%2b%2f%3d%26x", "corpo: data e access_token codificati nel corpo")
        Check(KeepStoreMetaConversions.EventsUrl("1234567890") = "https://graph.facebook.com/" & KeepStoreMetaConversions.GraphVersion & "/1234567890/events" AndAlso KeepStoreMetaConversions.EventsUrl("abc") = "" AndAlso Not KeepStoreMetaConversions.EventsUrl("1234567890").Contains("token"), "indirizzo: solo pixel valido, nessun token nell'URL")
        Check(KeepStoreMetaConversions.GraphVersion = "v27.0", "versione Graph fissata (letta il 28/11/2026)")

        ' --- deposito del token: contesto, percorso, DPAPI vero ---
        Dim identity As String = String.Concat(Repeat("ab", 32))
        Check(KeepStoreMetaConversionsCredential.BuildContext(identity, 1, "1234567890") = identity & "|1|1234567890", "deposito: contesto identita|azienda|pixel")
        Check(KeepStoreMetaConversionsCredential.BuildContext("xyz", 1, "1234567890") = "" AndAlso KeepStoreMetaConversionsCredential.BuildContext(identity, 0, "1234567890") = "" AndAlso KeepStoreMetaConversionsCredential.BuildContext(identity, 1, "12") = "" AndAlso KeepStoreMetaConversionsCredential.BuildContext(identity.ToUpperInvariant(), 1, "1234567890") = "", "deposito: identita, azienda o pixel non validi = nessun contesto")
        Dim baseDir As String = Path.Combine(Path.GetTempPath(), "KsMetaCapi-" & Guid.NewGuid().ToString("N"))
        Dim root As String = Path.Combine(baseDir, "root")
        Dim web As String = Path.Combine(baseDir, "web")
        Directory.CreateDirectory(root)
        Directory.CreateDirectory(web)
        Try
            Dim filePath As String = KeepStoreMetaConversionsCredential.BuildPath(root, identity, 1, "1234567890")
            Check(filePath = Path.Combine(root, identity, "1", "1234567890.bin"), "deposito: percorso radice\identita\azienda\pixel.bin")
            Dim token As String = Nothing
            Check(KeepStoreMetaConversionsCredential.Read(root, web, identity, 1, "1234567890", token) = MetaCapiTokenState.Missing AndAlso token Is Nothing, "deposito: file assente = mancante")
            Directory.CreateDirectory(Path.GetDirectoryName(filePath))
            File.WriteAllBytes(filePath, KeepStoreMetaConversionsCredential.ProtectForFixture("EAAB-synthetic-token-1234567890", identity, 1, "1234567890"))
            Check(KeepStoreMetaConversionsCredential.Read(root, web, identity, 1, "1234567890", token) = MetaCapiTokenState.Found AndAlso token = "EAAB-synthetic-token-1234567890", "deposito: token trovato")
            Dim otherPixel As String = KeepStoreMetaConversionsCredential.BuildPath(root, identity, 1, "1234567891")
            File.Copy(filePath, otherPixel)
            Check(KeepStoreMetaConversionsCredential.Read(root, web, identity, 1, "1234567891", token) = MetaCapiTokenState.Invalid AndAlso token Is Nothing, "deposito: file copiato su un altro pixel = non valido (contesto diverso)")
            Dim otherCompanyDir As String = Path.Combine(root, identity, "2")
            Directory.CreateDirectory(otherCompanyDir)
            File.Copy(filePath, Path.Combine(otherCompanyDir, "1234567890.bin"))
            Check(KeepStoreMetaConversionsCredential.Read(root, web, identity, 2, "1234567890", token) = MetaCapiTokenState.Invalid, "deposito: file copiato su un'altra azienda = non valido")
            Check(KeepStoreMetaConversionsCredential.Read(root, baseDir, identity, 1, "1234567890", token) = MetaCapiTokenState.Unavailable, "deposito: radice dentro la webroot = non disponibile")
            File.WriteAllBytes(filePath, KeepStoreMetaConversionsCredential.ProtectForFixture("short", identity, 1, "1234567890"))
            Check(KeepStoreMetaConversionsCredential.Read(root, web, identity, 1, "1234567890", token) = MetaCapiTokenState.Invalid, "deposito: token troppo corto = non valido")
            Check(ThrowsArgument(Sub() KeepStoreMetaConversionsCredential.BuildPath(root, "..", 1, "1234567890")), "deposito: percorso con identita non valida rifiutato")

            ' --- invio (Dispatch) con trasporto finto ---
            File.WriteAllBytes(filePath, KeepStoreMetaConversionsCredential.ProtectForFixture("EAAB-synthetic-token-1234567890", identity, 1, "1234567890"))
            Dim fake As New FakeTransport()
            Dim job As New MetaCapiJob(identity, 1, "1234567890", 123, "[{""event_name"":""Purchase""}]")
            Check(KeepStoreMetaConversions.Dispatch(job, root, web, fake) = "SENT_200" AndAlso fake.Calls = 1 AndAlso fake.LastUrl = KeepStoreMetaConversions.EventsUrl("1234567890") AndAlso fake.LastBody.EndsWith("&access_token=EAAB-synthetic-token-1234567890", StringComparison.Ordinal), "invio: un solo POST con il token nel corpo")
            fake.Status = 400
            Check(KeepStoreMetaConversions.Dispatch(job, root, web, fake) = "REJECTED_400", "invio: risposta 400 = rifiutato, nessuna eccezione")
            fake.ThrowIt = True
            Check(KeepStoreMetaConversions.Dispatch(job, root, web, fake) = "SEND_FAILED", "invio: errore di rete = fallito, nessuna eccezione, nessun nuovo tentativo")
            Check(fake.Calls = 3, "invio: un tentativo per lavoro")
            Dim fake2 As New FakeTransport()
            Check(KeepStoreMetaConversions.Dispatch(New MetaCapiJob(identity, 1, "1234567891", 123, "[]"), root, web, fake2) = "TOKEN_INVALID" AndAlso fake2.Calls = 0, "invio: token non valido = nessuna chiamata")
            Check(KeepStoreMetaConversions.Dispatch(New MetaCapiJob(identity, 5, "1234567890", 123, "[]"), root, web, fake2) = "TOKEN_MISSING" AndAlso fake2.Calls = 0, "invio: token mancante = nessuna chiamata")
            Check(Not KeepStoreMetaConversions.Dispatch(job, root, web, fake).Contains("EAAB"), "invio: il codice di esito non contiene mai il token")
        Finally
            Try
                Directory.Delete(baseDir, True)
            Catch
            End Try
        End Try
    End Sub

    Private Function ThrowsArgument(ByVal action As Action) As Boolean
        Try
            action()
            Return False
        Catch ex As ArgumentException
            Return True
        End Try
    End Function

    Private Function Repeat(ByVal text As String, ByVal count As Integer) As String()
        Dim result(count - 1) As String
        For i As Integer = 0 To count - 1
            result(i) = text
        Next
        Return result
    End Function
End Module
