Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Threading

' PRIVACY-COOKIE-BANNER-1B. Prova unitaria del catalogo dei cookie (App_Code\KeepStoreCookieCatalog.vb, compilato con KeepStoreConsent.vb, KeepStoreContentSecurityPolicy.vb e
' KeepStoreMetaPixel.vb da Tools\Test-CookieCatalog.ps1). Attesi scritti a mano. La completezza rispetto al sorgente la controlla lo script PowerShell, non questo file.
Public Module CookieCatalogHarness
    Private failures As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        If ok Then
            Console.WriteLine("ok " & name)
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

    Public Function Main() As Integer
        Thread.CurrentThread.CurrentCulture = New CultureInfo("it-IT")
        If Array.IndexOf(Environment.GetCommandLineArgs(), "keys") > 0 Then
            For Each e As KeepStoreCookieEntry In KeepStoreCookieCatalog.AllEntries()
                For Each k As String In e.SourceKeys
                    Console.WriteLine("KEY " & k)
                Next
            Next
            Return 0
        End If
        Dim qd As String = ChrW(34)

        ' --- voci: prima parte sempre, terzi solo con la finalita attiva per l'azienda dell'host ---
        Dim all As List(Of KeepStoreCookieEntry) = KeepStoreCookieCatalog.AllEntries()
        Dim none As List(Of KeepStoreCookieEntry) = KeepStoreCookieCatalog.EntriesFor("")
        Dim meta As List(Of KeepStoreCookieEntry) = KeepStoreCookieCatalog.EntriesFor("m")
        Dim every As List(Of KeepStoreCookieEntry) = KeepStoreCookieCatalog.EntriesFor("mstw")
        Dim thirdAll As Integer = 0
        For Each e As KeepStoreCookieEntry In all
            If e.Scope.Length > 0 Then thirdAll += 1
        Next
        Check(thirdAll = 4 AndAlso none.Count = all.Count - 4 AndAlso meta.Count = all.Count - 3 AndAlso every.Count = all.Count, "voci: quattro righe di terzi (Meta, widget e sondaggio di Google, TikTok) solo con la loro finalita attiva")
        Dim noneHasThird As Boolean = False
        For Each e As KeepStoreCookieEntry In none
            If e.Scope.Length > 0 OrElse e.Provider <> "Questo sito" Then noneHasThird = True
        Next
        Check(Not noneHasThird, "voci: senza finalita attive solo strumenti di questo sito")
        Dim names As New List(Of String)()
        For Each e As KeepStoreCookieEntry In all
            names.Add(e.Name)
        Next
        For Each required As String In New String() {"ASP.NET_SessionId", "__AntiXsrfToken", "__Host-KeepStoreCart", "__Host-KeepStoreStay", "__Host-KeepStoreStayHop", "__Host-KeepStoreSignIn", "__Host-KeepStoreConsent", "ks_dl_done", "ks_recent", "FacebookLike", "ks_compare_products", "ks_recently_viewed_products", "ks_recent_items", "ks_search_rank_*", "KeepStore:CatalogLayout"}
            Check(names.Contains(required), "voce presente: " & required)
        Next
        Dim byName As New Dictionary(Of String, KeepStoreCookieEntry)()
        For Each e As KeepStoreCookieEntry In all
            If Not byName.ContainsKey(e.Kind & "|" & e.Name) Then byName.Add(e.Kind & "|" & e.Name, e)
        Next
        Check(byName("Cookie|__Host-KeepStoreConsent").Duration.Contains("183") AndAlso byName("Cookie|__Host-KeepStoreCart").Duration.Contains("30 giorni") AndAlso byName("Cookie|FacebookLike").Duration.Contains("7 giorni") AndAlso byName("Cookie|__Host-KeepStoreSignIn").Duration.Contains("1 minuto"), "durate: consenso 183 giorni, carrello 30, Facebook 7, passaggi di 1 minuto")
        Dim userEntry As KeepStoreCookieEntry = Nothing
        For Each e As KeepStoreCookieEntry In all
            If e.Purpose.Contains("nome utente") AndAlso e.Kind = "Cookie" Then userEntry = e
        Next
        Check(userEntry IsNot Nothing AndAlso userEntry.Duration.Contains("1 anno") AndAlso userEntry.Purpose.Contains("anche dopo") AndAlso userEntry.Category = "Funzionale", "nome utente: 1 anno, funzionale, resta anche dopo l'uscita (descritto per quello che fa)")
        Dim lsForever As Boolean = True
        For Each e As KeepStoreCookieEntry In all
            If e.Kind = KeepStoreCookieCatalog.KindLocalStorage AndAlso Not e.Duration.Contains("finch") Then lsForever = False
        Next
        Check(lsForever, "archivio locale: nessuna scadenza, scritto per esteso")
        Dim metaEntry As KeepStoreCookieEntry = Nothing
        For Each e As KeepStoreCookieEntry In all
            If e.Scope = "m" Then metaEntry = e
        Next
        Check(metaEntry IsNot Nothing AndAlso metaEntry.Provider = "Meta" AndAlso metaEntry.Purpose = KeepStoreConsent.PurposeText("m"c) AndAlso metaEntry.Name.Contains("_fbp") AndAlso metaEntry.Name.Contains("_fbc"), "Meta: stesso testo del banner (una sola fonte), cookie _fbp e _fbc")
        Dim cats As Boolean = True
        For Each e As KeepStoreCookieEntry In all
            If e.Scope.Length > 0 AndAlso e.Category <> KeepStoreCookieCatalog.CategoryConsent Then cats = False
            If e.Scope.Length = 0 AndAlso e.Category <> "Tecnico" AndAlso e.Category <> "Funzionale" Then cats = False
        Next
        Check(cats, "categorie: tecnico o funzionale per questo sito, con il consenso per i terzi (fornitore separato dalla finalita)")

        ' --- sezione HTML ---
        Dim html As String = KeepStoreCookieCatalog.BuildSectionHtml("m", "/consent.aspx?r=%2fprivacy.aspx")
        Dim htmlNone As String = KeepStoreCookieCatalog.BuildSectionHtml("", "")
        Check(html.Contains("<h5 id=" & qd & "cookieCatalogTitle" & qd) AndAlso html.Contains("aria-labelledby=" & qd & "cookieCatalogTitle" & qd) AndAlso CountOf(html, "<h1") = 0 AndAlso CountOf(html, "<table") = 0, "sezione: titolo h5 come le altre della pagina, nessun h1, nessuna tabella (si legge a 320 px)")
        Check(html.Contains("href=" & qd & "/consent.aspx?r=%2fprivacy.aspx" & qd & ">Gestisci cookie<") AndAlso Not htmlNone.Contains("Gestisci cookie</a>"), "sezione: collegamento Gestisci cookie solo se ci sono finalita attive")
        Check(html.Contains("_fbp") AndAlso Not html.Contains("widget del negozio di Google") AndAlso Not htmlNone.Contains("_fbp") AndAlso htmlNone.Contains("nessuno strumento di terzi"), "sezione: righe di terzi solo per le finalita attive, altrimenti la frase esplicita")
        Check(CountOf(html, "<dl class=" & qd & "row mb-0" & qd & ">") = meta.Count AndAlso CountOf(html, "<dt class=" & qd & "col-sm-4" & qd & ">Durata</dt>") = meta.Count, "sezione: una scheda con Tipo, Fornitore, Finalita e Durata per ogni voce")
        Check(html.Contains("Banca Sella") AndAlso html.Contains("PayPal") AndAlso html.Contains("WhatsApp") AndAlso html.Contains("183 giorni"), "sezione: gateway, WhatsApp e durata della scelta del consenso dichiarati")
        Check(CountOf(html, "<script") = 0 AndAlso Not html.Contains("onclick"), "sezione: nessuno script")
        ' TIKTOK-PIXEL-1A: i collegamenti ai fornitori seguono le finalita attive (prima erano fissi Meta e Google)
        Dim htmlT As String = KeepStoreCookieCatalog.BuildSectionHtml("t", "")
        Dim htmlAll As String = KeepStoreCookieCatalog.BuildSectionHtml("mstw", "")
        Check(htmlT.Contains(">TikTok</a>") AndAlso htmlT.Contains("ttcsid_*") AndAlso Not htmlT.Contains(">Meta</a>") AndAlso Not htmlT.Contains(">Google</a>") AndAlso html.Contains(">Meta</a>") AndAlso Not html.Contains(">TikTok</a>") AndAlso Not html.Contains("_ttp") AndAlso CountOf(htmlAll, ">Google</a>") = 1 AndAlso CountOf(htmlAll, ">TikTok</a>") = 1, "sezione: fornitori e righe di TikTok solo con la sua finalita, Google una volta sola")

        ' --- titolare dai dati dell'azienda dell'host ---
        Dim owner As String = KeepStoreCookieCatalog.BuildOwnerHtml("Negozio <Prova>", "Prova & Figli S.r.l.", "IT01234567890", "Via Roma 1, 00100 Roma (RM)", "Contattaci.aspx")
        Check(owner.Contains("Prova &amp; Figli S.r.l.") AndAlso owner.Contains("IT01234567890") AndAlso owner.Contains("Via Roma 1") AndAlso Not owner.Contains("<Prova>") AndAlso owner.Contains("href=" & qd & "Contattaci.aspx" & qd), "titolare: ragione sociale, partita IVA e sede codificate, rimando ai contatti")
        Dim ownerNoLegal As String = KeepStoreCookieCatalog.BuildOwnerHtml("Negozio <Prova>", "", "", "", "Contattaci.aspx")
        Check(ownerNoLegal.Contains("Negozio &lt;Prova&gt;") AndAlso Not ownerNoLegal.Contains("Partita IVA"), "titolare: senza profilo legale solo il nome dell'azienda dell'host, codificato")
        Dim ownerNothing As String = KeepStoreCookieCatalog.BuildOwnerHtml("", "", "", "", "Contattaci.aspx")
        Check(ownerNothing.Contains("titolare del sito") AndAlso ownerNothing.Contains("Contattaci.aspx"), "titolare: senza dati la frase generica e i contatti, mai dati inventati")

        Console.WriteLine("COOKIE_CATALOG_UNIT failures=" & failures.ToString(CultureInfo.InvariantCulture))
        Return If(failures = 0, 0, 1)
    End Function
End Module
