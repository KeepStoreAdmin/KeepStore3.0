Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization

' GCR-BADGE-1A. Prova unitaria del widget del negozio di Google (ex badge): elenco pagine, ID Merchant, snippet, posizione e CSP
' (App_Code\KeepStoreContentSecurityPolicy.vb e App_Code\KeepStoreGoogleStoreWidget.vb, compilati con questo file da Tools\Test-GoogleStoreWidget.ps1).
' Gli attesi sono scritti a mano, non derivati dal codice. Stampa "ok <nome>" o "FAIL <nome>"; esce con 1 se un caso fallisce.
Public Module GoogleStoreWidgetHarness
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

    Private Function SourcesOf(ByVal policy As String, ByVal name As String) As List(Of String)
        Dim result As New List(Of String)()
        For Each d As String In Directives(policy)
            If d.StartsWith(name & " ", StringComparison.Ordinal) Then
                For Each s As String In d.Substring(name.Length + 1).Split(" "c)
                    If s.Length > 0 Then result.Add(s)
                Next
            End If
        Next
        Return result
    End Function

    Private Function Row(ByVal id As Integer, ByVal text As String) As KeyValuePair(Of Integer, String)
        Return New KeyValuePair(Of Integer, String)(id, text)
    End Function

    Public Function Main() As Integer
        ' --- CSP ---
        Dim strictWanted As String = "default-src 'self' 'unsafe-inline' 'unsafe-eval' data: blob:; img-src 'self' data: blob:; media-src 'self' data: blob:; font-src 'self' data:; connect-src 'self' *; frame-ancestors 'self';"
        Dim widgetWanted As String = strictWanted & " script-src 'self' 'unsafe-inline' 'unsafe-eval' data: blob: https://www.gstatic.com; frame-src 'self' data: blob: https://www.google.com;"
        Dim optInWanted As String = strictWanted & " script-src 'self' 'unsafe-inline' 'unsafe-eval' data: blob: https://apis.google.com; frame-src 'self' data: blob: https://www.google.com;"
        Check(KeepStoreContentSecurityPolicy.Strict() = strictWanted, "csp stretta: ancora identica byte per byte")
        Check(KeepStoreContentSecurityPolicy.WithGoogleCustomerReviews() = optInWanted, "csp del sondaggio: invariata")
        Check(KeepStoreContentSecurityPolicy.WithGoogleStoreWidget() = widgetWanted, "csp del widget: testo esatto")
        Dim strictDirs As List(Of String) = Directives(strictWanted)
        Dim relaxed As String = KeepStoreContentSecurityPolicy.WithGoogleStoreWidget()
        Dim others As New List(Of String)()
        For Each d As String In Directives(relaxed)
            If Not d.StartsWith("script-src ", StringComparison.Ordinal) AndAlso Not d.StartsWith("frame-src ", StringComparison.Ordinal) Then others.Add(d)
        Next
        Dim sameOthers As Boolean = (others.Count = strictDirs.Count)
        If sameOthers Then
            For i As Integer = 0 To others.Count - 1
                If others(i) <> strictDirs(i) Then sameOthers = False
            Next
        End If
        Check(sameOthers, "csp del widget: le altre direttive sono identiche")
        Dim defaults As List(Of String) = SourcesOf(strictWanted, "default-src")
        Dim scripts As List(Of String) = SourcesOf(relaxed, "script-src")
        Dim frames As List(Of String) = SourcesOf(relaxed, "frame-src")
        Dim keeps As Boolean = True
        For Each s As String In defaults
            If Not scripts.Contains(s) Then keeps = False
        Next
        Check(keeps AndAlso scripts.Count = defaults.Count + 1 AndAlso scripts.Contains("https://www.gstatic.com") AndAlso Not scripts.Contains("https://apis.google.com"), "csp del widget: script-src conserva le fonti e aggiunge SOLO www.gstatic.com")
        Check(frames.Count = 4 AndAlso frames.Contains("'self'") AndAlso frames.Contains("data:") AndAlso frames.Contains("blob:") AndAlso frames.Contains("https://www.google.com"), "csp del widget: frame-src conserva self, data, blob e aggiunge SOLO www.google.com")
        Check(CountOf(relaxed, "script-src ") = 1 AndAlso CountOf(relaxed, "frame-src ") = 1 AndAlso CountOf(relaxed, "frame-ancestors 'self'") = 1 AndAlso CountOf(relaxed, "https:") = 2 AndAlso CountOf(relaxed, "*") = 1, "csp del widget: una sola direttiva per tipo, nessun jolly nuovo")

        ' --- interruttore ---
        Check(KeepStoreGoogleStoreWidget.IsEnabledText("true") AndAlso KeepStoreGoogleStoreWidget.IsEnabledText("TRUE") AndAlso KeepStoreGoogleStoreWidget.IsEnabledText(" True "), "interruttore: true in ogni scrittura")
        Check(Not KeepStoreGoogleStoreWidget.IsEnabledText("") AndAlso Not KeepStoreGoogleStoreWidget.IsEnabledText(Nothing) AndAlso Not KeepStoreGoogleStoreWidget.IsEnabledText("1") AndAlso Not KeepStoreGoogleStoreWidget.IsEnabledText("yes") AndAlso
              Not KeepStoreGoogleStoreWidget.IsEnabledText("false") AndAlso Not KeepStoreGoogleStoreWidget.IsEnabledText("truee"), "interruttore: assente o diverso da true = spento")

        ' --- pagine ---
        Check(KeepStoreGoogleStoreWidget.IsAllowedPage("~/default.aspx") AndAlso KeepStoreGoogleStoreWidget.IsAllowedPage("~/articoli.aspx") AndAlso KeepStoreGoogleStoreWidget.IsAllowedPage("~/DEFAULT.ASPX") AndAlso KeepStoreGoogleStoreWidget.IsAllowedPage("~/Articoli.aspx"), "pagine: HOME e catalogo, in ogni scrittura")
        Dim refused As String() = New String() {"~/articolo.aspx", "~/carrello.aspx", "~/ordine.aspx", "~/documentidettaglio.aspx", "~/login.aspx", "~/registrazione.aspx", "~/datiutente.aspx", "~/password.aspx", "~/pagamento.aspx", "~/paypalcheckout.aspx",
                                                "", "default.aspx", "/default.aspx", "~/default.aspx/extra", "~/sub/default.aspx", "~/default.aspx.bak", "~/default.aspx?x=1", "~/..\default.aspx", "~/"}
        Dim allRefused As Boolean = True
        For Each p As String In refused
            If KeepStoreGoogleStoreWidget.IsAllowedPage(p) Then allRefused = False
        Next
        Check(allRefused AndAlso Not KeepStoreGoogleStoreWidget.IsAllowedPage(Nothing), "pagine: scheda prodotto, carrello, checkout, account, documenti e percorsi strani esclusi")

        ' --- ID Merchant ---
        Check(KeepStoreGoogleStoreWidget.ParseMerchantId("5522591374") = "5522591374" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("11609921") = "11609921" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("1") = "1", "id: cifre valide, anche oltre Int32")
        Check(KeepStoreGoogleStoreWidget.ParseMerchantId("9007199254740991") = "9007199254740991", "id: il massimo intero esatto in JavaScript (2^53-1)")
        Check(KeepStoreGoogleStoreWidget.ParseMerchantId("9007199254740992") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("9007199254740993") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("12345678901234567") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("99999999999999999999999") = "", "id: oltre 2^53-1 rifiutato (la conversione numerica lo altererebbe)")
        Check(KeepStoreGoogleStoreWidget.ParseMerchantId("0123") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("0") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("00") = "", "id: zero iniziale o zero rifiutati (ottale in JavaScript)")
        Check(KeepStoreGoogleStoreWidget.ParseMerchantId("") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId(Nothing) = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("abc") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("12 3") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId(" 5522591374") = "" AndAlso
              KeepStoreGoogleStoreWidget.ParseMerchantId("5522591374" & vbLf) = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("-5") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("5.5") = "" AndAlso KeepStoreGoogleStoreWidget.ParseMerchantId("1e5") = "" AndAlso
              KeepStoreGoogleStoreWidget.ParseMerchantId(ChrW(&H661) & ChrW(&H662)) = "", "id: vuoto, testo, spazi, a-capo finale, segno, decimali, esponente e cifre non ASCII rifiutati")

        ' --- elenco degli ID per azienda ---
        Dim rows As New List(Of KeyValuePair(Of Integer, String))()
        rows.Add(Row(1, "5522591374"))
        rows.Add(Row(2, "11609921"))
        rows.Add(Row(3, "111"))
        rows.Add(Row(3, "111"))
        rows.Add(Row(4, ""))
        rows.Add(Row(5, "abc"))
        rows.Add(Row(6, "0123"))
        rows.Add(Row(0, "777"))
        rows.Add(Row(-2, "888"))
        rows.Add(Row(7, " 9876 "))
        Dim picked As Dictionary(Of Integer, String) = KeepStoreGoogleStoreWidget.PickMerchantIds(rows)
        Check(picked.Count = 3 AndAlso picked(1) = "5522591374" AndAlso picked(2) = "11609921" AndAlso picked(7) = "9876", "elenco ID: valide e tagliate negli spazi")
        Check(Not picked.ContainsKey(3) AndAlso Not picked.ContainsKey(4) AndAlso Not picked.ContainsKey(5) AndAlso Not picked.ContainsKey(6) AndAlso Not picked.ContainsKey(0) AndAlso Not picked.ContainsKey(-2), "elenco ID: id su piu righe, vuoti, non validi e id non positivi esclusi")
        Dim two As New List(Of KeyValuePair(Of Integer, String))()
        two.Add(Row(9, "111"))
        two.Add(Row(9, "222"))
        Check(KeepStoreGoogleStoreWidget.PickMerchantIds(two).Count = 0 AndAlso KeepStoreGoogleStoreWidget.PickMerchantIds(Nothing).Count = 0, "elenco ID: id con valori diversi su piu righe = nessun widget; elenco assente = vuoto")

        ' --- posizione ---
        Check(KeepStoreGoogleStoreWidget.PositionFor(False) = "LEFT_BOTTOM" AndAlso KeepStoreGoogleStoreWidget.PositionFor(True) = "RIGHT_BOTTOM", "posizione: a sinistra, a destra solo se WhatsApp e a sinistra")

        ' --- snippet ---
        Dim s1 As String = KeepStoreGoogleStoreWidget.BuildScript("5522591374", "LEFT_BOTTOM")
        Check(s1.Length > 0, "snippet: valori validi")
        Check(s1.Contains("<script id='merchantWidgetScript' src=""https://www.gstatic.com/shopping/merchant/merchantwidget.js"" defer></script>"), "snippet: script ufficiale con id merchantWidgetScript e defer")
        Check(s1.Contains("merchantWidgetScript.addEventListener('load', function () {") AndAlso s1.Contains("merchantwidget.start({ merchant_id: 5522591374, position: 'LEFT_BOTTOM' });"), "snippet: avvio dentro l'evento load, ID come numero e posizione")
        Check(CountOf(s1, "merchantwidget.start(") = 1 AndAlso s1.IndexOf("addEventListener", StringComparison.Ordinal) < s1.IndexOf("merchantwidget.start(", StringComparison.Ordinal), "snippet: una sola partenza, dopo il listener")
        Check(CountOf(s1, "<script") = 2 AndAlso CountOf(s1, "</script>") = 2 AndAlso Not s1.Contains("merchant_id: """) AndAlso Not s1.Contains("merchant_id: '"), "snippet: due soli script, ID senza virgolette")
        Check(KeepStoreGoogleStoreWidget.BuildScript("5522591374", "RIGHT_BOTTOM").Contains("position: 'RIGHT_BOTTOM'"), "snippet: posizione a destra")
        Check(KeepStoreGoogleStoreWidget.BuildScript("abc", "LEFT_BOTTOM") = "" AndAlso KeepStoreGoogleStoreWidget.BuildScript("0123", "LEFT_BOTTOM") = "" AndAlso KeepStoreGoogleStoreWidget.BuildScript("9007199254740993", "LEFT_BOTTOM") = "" AndAlso KeepStoreGoogleStoreWidget.BuildScript("", "LEFT_BOTTOM") = "" AndAlso KeepStoreGoogleStoreWidget.BuildScript(Nothing, "LEFT_BOTTOM") = "", "snippet: ID non valido rifiutato")
        Check(KeepStoreGoogleStoreWidget.BuildScript("5522591374", "TOP") = "" AndAlso KeepStoreGoogleStoreWidget.BuildScript("5522591374", "") = "" AndAlso KeepStoreGoogleStoreWidget.BuildScript("5522591374", "LEFT_BOTTOM'});alert(1);//") = "" AndAlso KeepStoreGoogleStoreWidget.BuildScript("5522591374", "left_bottom") = "", "snippet: posizione fuori elenco rifiutata")

        Console.WriteLine("failures=" & failures.ToString(CultureInfo.InvariantCulture))
        Return If(failures = 0, 0, 1)
    End Function
End Module
