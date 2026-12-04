Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Text
Imports System.Web

' PRIVACY-COOKIE-BANNER-1B. Catalogo dei cookie e degli archivi del browser che il sito usa DAVVERO (censimento del 29/11/2026), per la sezione cookie di privacy.aspx.
' Decisione del PO (29/11/2026): l'elenco descrive il codice ed e uguale per tutte le aziende, quindi sta nel codice; dai dati arrivano solo il titolare e le finalita
' di terzi accese per l'azienda dell'host. Le voci dei terzi compaiono solo se la loro finalita e attiva; i loro testi sono gli STESSI del banner (KeepStoreConsent).
' Ogni voce porta le chiavi da cercare nel sorgente: Tools\Test-CookieCatalog.ps1 controlla che ogni scrittura del sito abbia una voce e ogni voce una scrittura.
' TESTO IN BOZZA: lo approva il PO prima della pubblicazione. Solo testo con entita HTML (sorgente ASCII).
Public NotInheritable Class KeepStoreCookieEntry
    Public ReadOnly Name As String
    Public ReadOnly Kind As String
    Public ReadOnly Category As String
    Public ReadOnly Provider As String
    Public ReadOnly Purpose As String
    Public ReadOnly Duration As String
    Public ReadOnly Scope As String
    Public ReadOnly SourceKeys As String()

    Public Sub New(ByVal name As String, ByVal kind As String, ByVal category As String, ByVal provider As String, ByVal purpose As String, ByVal duration As String, ByVal scope As String, ByVal sourceKeys As String())
        Me.Name = name
        Me.Kind = kind
        Me.Category = category
        Me.Provider = provider
        Me.Purpose = purpose
        Me.Duration = duration
        Me.Scope = scope
        Me.SourceKeys = sourceKeys
    End Sub
End Class

Public NotInheritable Class KeepStoreCookieCatalog
    Private Sub New()
    End Sub

    Public Const KindCookie As String = "Cookie"
    Public Const KindLocalStorage As String = "Archivio locale del browser"
    Public Const KindSessionStorage As String = "Archivio di sessione del browser"
    Public Const KindThirdParty As String = "Script e cookie del fornitore"
    Public Const CategoryTechnical As String = "Tecnico"
    Public Const CategoryFunctional As String = "Funzionale"
    Public Const CategoryConsent As String = "Con il tuo consenso"
    Private Const Site As String = "Questo sito"
    Private Const UntilClose As String = "Fino alla chiusura del browser"
    Private Const UntilTabClose As String = "Fino alla chiusura della scheda"
    Private Const UntilDeleted As String = "Nessuna scadenza: finch&eacute; non lo cancelli dalle impostazioni del browser"

    Private Shared Function Keys(ParamArray values As String()) As String()
        Return values
    End Function

    Public Shared Function AllEntries() As List(Of KeepStoreCookieEntry)
        Dim l As New List(Of KeepStoreCookieEntry)()
        ' --- tecnici (necessari al funzionamento) ---
        l.Add(New KeepStoreCookieEntry("ASP.NET_SessionId", KindCookie, CategoryTechnical, Site, "Tiene insieme le pagine della visita (carrello, accesso, negozio scelto).", UntilClose, "", Keys()))
        l.Add(New KeepStoreCookieEntry("__AntiXsrfToken", KindCookie, CategoryTechnical, Site, "Protegge i moduli da invii fatti da altri siti.", UntilClose, "", Keys("__AntiXsrfToken")))
        l.Add(New KeepStoreCookieEntry("__Host-KeepStoreCart", KindCookie, CategoryTechnical, Site, "Ricorda il carrello di chi non ha fatto l&rsquo;accesso (un codice casuale, nessun dato personale).", "30 giorni dall&rsquo;ultima modifica del carrello", "", Keys("__Host-KeepStoreCart")))
        l.Add(New KeepStoreCookieEntry("__Host-KeepStoreStay", KindCookie, CategoryTechnical, Site, "Ti tiene collegato su questo dispositivo, solo se lo scegli nella pagina di accesso.", "30 giorni", "", Keys("__Host-KeepStoreStay")))
        l.Add(New KeepStoreCookieEntry("__Host-KeepStoreStayHop", KindCookie, CategoryTechnical, Site, "Passaggio tecnico durante il ricollegamento automatico.", "1 minuto", "", Keys("__Host-KeepStoreStayHop")))
        l.Add(New KeepStoreCookieEntry("__Host-KeepStoreSignIn", KindCookie, CategoryTechnical, Site, "Passaggio tecnico subito dopo l&rsquo;accesso, per rinnovare la sessione in sicurezza.", "1 minuto", "", Keys("__Host-KeepStoreSignIn")))
        l.Add(New KeepStoreCookieEntry("__Host-KeepStoreConsent", KindCookie, CategoryTechnical, Site, "Ricorda le tue scelte sui cookie di terzi, finalit&agrave; per finalit&agrave;.", "183 giorni (6 mesi)", "", Keys("__Host-KeepStoreConsent")))
        l.Add(New KeepStoreCookieEntry("ks_dl_done", KindCookie, CategoryTechnical, Site, "Segnala che lo scaricamento del listino &egrave; finito.", UntilClose, "", Keys("ks_dl_done")))
        l.Add(New KeepStoreCookieEntry("ks_search_rank_*", KindSessionStorage, CategoryTechnical, Site, "Ordine dei risultati della ricerca durante la visita.", UntilTabClose, "", Keys("ks_search_rank_")))
        l.Add(New KeepStoreCookieEntry("KeepStore:CatalogLayout", KindSessionStorage, CategoryTechnical, Site, "Vista del catalogo scelta (griglia o elenco).", UntilTabClose, "", Keys("KeepStore:CatalogLayout")))
        l.Add(New KeepStoreCookieEntry("KeepStore:cart-*, KeepStore:CartReturnScroll, ksCartCheckoutStepScroll", KindSessionStorage, CategoryTechnical, Site, "Stato del carrello e del checkout durante la visita (aggiornamento della pagina, posizione, messaggi).", UntilTabClose, "",
                                           Keys("KeepStore:cart-bfcache-refresh:", "KeepStore:cart-quantity-failure:", "KeepStore:cart-quantity-scroll:", "KeepStore:cart-quantity-notice:", "KeepStore:cart-history-reload:", "KeepStore:CartReturnScroll", "ksCartCheckoutStepScroll")))
        l.Add(New KeepStoreCookieEntry("showPopup", KindSessionStorage, CategoryTechnical, Site, "Evita di riproporre le finestre informative nella stessa visita.", UntilTabClose, "", Keys("showPopup")))
        ' --- funzionali (ricordano preferenze, nessuna profilazione, nessun invio a terzi) ---
        l.Add(New KeepStoreCookieEntry("Nome del negozio (nome utente)", KindCookie, CategoryFunctional, Site, "Ricorda il tuo nome utente per proportelo al prossimo accesso (non la password). Resta anche dopo &laquo;Esci&raquo;: puoi cancellarlo dalle impostazioni del browser.", "1 anno", "", Keys("userCookie(""Username"")")))
        l.Add(New KeepStoreCookieEntry("ks_recent", KindCookie, CategoryFunctional, Site, "Ultimi prodotti visti (solo i loro codici), per mostrarteli di nuovo.", "30 giorni dall&rsquo;ultima scheda prodotto vista", "", Keys("ks_recent")))
        l.Add(New KeepStoreCookieEntry("ks_recent_session", KindCookie, CategoryFunctional, Site, "Ultimi prodotti visti in questa visita (solo i loro codici).", UntilClose, "", Keys("ks_recent_session")))
        l.Add(New KeepStoreCookieEntry("ks_recent_session", KindSessionStorage, CategoryFunctional, Site, "Ultimi prodotti visti in questa visita (solo i loro codici).", UntilTabClose, "", Keys("ks_recent_session")))
        l.Add(New KeepStoreCookieEntry("FacebookLike", KindCookie, CategoryFunctional, Site, "Non riproporre per una settimana la finestra &laquo;Seguici su Facebook&raquo; (nessun dato inviato a Facebook).", "7 giorni", "", Keys("FacebookLike")))
        l.Add(New KeepStoreCookieEntry("ks_recent_items", KindLocalStorage, CategoryFunctional, Site, "Ultimi prodotti visti (solo i loro codici).", UntilDeleted, "", Keys("ks_recent_items")))
        l.Add(New KeepStoreCookieEntry("ks_recently_viewed_products", KindLocalStorage, CategoryFunctional, Site, "Ultimi prodotti visti, per la sezione &laquo;Visti di recente&raquo;.", UntilDeleted, "", Keys("ks_recently_viewed_products")))
        l.Add(New KeepStoreCookieEntry("ks_compare_products", KindLocalStorage, CategoryFunctional, Site, "Prodotti scelti per il confronto (al massimo 12).", UntilDeleted, "", Keys("ks_compare_products")))
        ' --- terzi, solo con il consenso per la loro finalita (stessi testi del banner) ---
        l.Add(New KeepStoreCookieEntry("Meta: _fbp, _fbc e invio dal server", KindThirdParty, CategoryConsent, "Meta", KeepStoreConsent.PurposeText("m"c), "Decisa da Meta: vedi la sua informativa", KeepStoreConsent.ScopeMeta, Keys("_fbp", "_fbc")))
        l.Add(New KeepStoreCookieEntry("Google: widget del negozio", KindThirdParty, CategoryConsent, "Google", KeepStoreConsent.PurposeText("w"c), "Decisa da Google: vedi la sua informativa", KeepStoreConsent.ScopeWidget, Keys()))
        l.Add(New KeepStoreCookieEntry("Google: sondaggio dopo l&rsquo;ordine", KindThirdParty, CategoryConsent, "Google", KeepStoreConsent.PurposeText("s"c), "Decisa da Google: vedi la sua informativa", KeepStoreConsent.ScopeSurvey, Keys()))
        ' TIKTOK-PIXEL-1A: cookie di prima parte dichiarati da TikTok (13 mesi); il cookie _ttp sul dominio di TikTok e suo e si cancella solo dal browser.
        l.Add(New KeepStoreCookieEntry("TikTok: _ttp, ttcsid, ttcsid_*, ttclid", KindThirdParty, CategoryConsent, "TikTok", KeepStoreConsent.PurposeText("t"c), "Fino a 13 mesi, decisa da TikTok: vedi la sua informativa. Se rifiuti li cancelliamo dal nostro dominio; quello che TikTok tiene sul proprio dominio si cancella dalle impostazioni del browser.", KeepStoreConsent.ScopeTikTok, Keys("_ttp", "ttclid", "ttcsid")))
        Return l
    End Function

    ' I collegamenti alle informative dei fornitori delle finalita attive (TIKTOK-PIXEL-1A: dalla finalita, non piu fissi), nell'ordine canonico, senza doppioni (Google per w e s).
    Public Shared Function ProviderLinksHtml(ByVal activeScopes As String) As String
        Dim scopes As String = If(KeepStoreConsent.IsCanonicalScopes(activeScopes), activeScopes, String.Empty)
        Dim links As New List(Of String)()
        For Each ch As Char In scopes
            Dim link As String = String.Empty
            Select Case ch
                Case "m"c
                    link = "<a class=""text-secondary link"" href=""https://www.facebook.com/privacy/policy/"" rel=""noopener noreferrer"">Meta</a>"
                Case "s"c, "w"c
                    link = "<a class=""text-secondary link"" href=""https://policies.google.com/privacy"" rel=""noopener noreferrer"">Google</a>"
                Case "t"c
                    link = "<a class=""text-secondary link"" href=""https://www.tiktok.com/legal/page/eea/privacy-policy/it"" rel=""noopener noreferrer"">TikTok</a>"
            End Select
            If link.Length > 0 AndAlso Not links.Contains(link) Then links.Add(link)
        Next
        Return String.Join(", ", links.ToArray())
    End Function

    ' Le voci da mostrare: tutte quelle di questo sito, quelle di terzi solo se la loro finalita e fra quelle attive per l'azienda dell'host.
    Public Shared Function EntriesFor(ByVal activeScopes As String) As List(Of KeepStoreCookieEntry)
        Dim scopes As String = If(KeepStoreConsent.IsCanonicalScopes(activeScopes), activeScopes, String.Empty)
        Dim result As New List(Of KeepStoreCookieEntry)()
        For Each e As KeepStoreCookieEntry In AllEntries()
            If e.Scope.Length = 0 OrElse scopes.IndexOf(e.Scope(0)) >= 0 Then result.Add(e)
        Next
        Return result
    End Function

    ' Il titolare dai dati dell'azienda dell'host (gia controllati dal chiamante: stesso CompanyId). Tutto codificato; senza dati la frase generica, mai dati inventati.
    Public Shared Function BuildOwnerHtml(ByVal companyName As String, ByVal legalName As String, ByVal vatNumber As String, ByVal address As String, ByVal contactsHref As String) As String
        Dim holder As String = If(String.IsNullOrWhiteSpace(legalName), If(companyName, String.Empty).Trim(), legalName.Trim())
        Dim contacts As String = " Per richieste e per esercitare i tuoi diritti usa la pagina <a class=""text-secondary link"" href=""" & HttpUtility.HtmlEncode(contactsHref) & """>Contatti</a>.</p>"
        If holder.Length = 0 Then
            Return "<p class=""text-main-2"">I dati sono trattati dal titolare del sito." & contacts
        End If
        Dim sb As New StringBuilder()
        sb.Append("<p class=""text-main-2"">Titolare del trattamento: <strong>").Append(HttpUtility.HtmlEncode(holder)).Append("</strong>")
        If Not String.IsNullOrWhiteSpace(vatNumber) Then sb.Append(", Partita IVA ").Append(HttpUtility.HtmlEncode(vatNumber.Trim()))
        If Not String.IsNullOrWhiteSpace(address) Then sb.Append(", ").Append(HttpUtility.HtmlEncode(address.Trim()))
        sb.Append(".").Append(contacts)
        Return sb.ToString()
    End Function

    ' La sezione "Cookie e strumenti simili": introduzione, gestione del consenso (solo con finalita attive), una scheda per voce raggruppata per categoria, note su
    ' pagamenti, WhatsApp e trasferimenti. Liste di definizioni (si leggono a 320 px), nessuna tabella, nessuno script.
    Public Shared Function BuildSectionHtml(ByVal activeScopes As String, ByVal manageHref As String) As String
        Dim entries As List(Of KeepStoreCookieEntry) = EntriesFor(activeScopes)
        Dim hasThird As Boolean = False
        For Each e As KeepStoreCookieEntry In entries
            If e.Scope.Length > 0 Then hasThird = True
        Next
        Dim sb As New StringBuilder()
        sb.AppendLine("<section class=""mt-4"" aria-labelledby=""cookieCatalogTitle"">")
        sb.AppendLine("<h5 id=""cookieCatalogTitle"" class=""mb-2"">Cookie e strumenti simili</h5>")
        sb.AppendLine("<p class=""text-main-2"">Il sito usa cookie e archivi del browser <strong>tecnici</strong>, necessari a farlo funzionare, e alcuni <strong>funzionali</strong> che ricordano le tue preferenze su questo dispositivo: non servono a profilarti e non vengono inviati a terzi. Qui sotto trovi l&rsquo;elenco completo, con la durata di ciascuno.</p>")
        If hasThird Then
            sb.AppendLine("<p class=""text-main-2 mt-2"">Gli strumenti di terzi elencati come &laquo;" & CategoryConsent & "&raquo; partono <strong>solo se li accetti</strong>, finalit&agrave; per finalit&agrave;. La scelta vale 183 giorni, poi te la richiediamo; rifiutare non cambia il funzionamento del sito. I fornitori trattano i dati secondo le proprie informative e possono trasferirli fuori dall&rsquo;Unione europea: " & ProviderLinksHtml(activeScopes) & ".</p>")
        Else
            sb.AppendLine("<p class=""text-main-2 mt-2"">Al momento il sito non usa nessuno strumento di terzi che richiede il tuo consenso.</p>")
        End If
        If manageHref IsNot Nothing AndAlso manageHref.Length > 0 Then
            sb.AppendLine("<p class=""text-main-2 mt-2"">Puoi dare o togliere il consenso in ogni momento: <a class=""text-secondary link"" href=""" & HttpUtility.HtmlEncode(manageHref) & """>Gestisci cookie</a> (anche dal link in fondo a ogni pagina).</p>")
        End If
        For Each category As String In New String() {CategoryTechnical, CategoryFunctional, CategoryConsent}
            Dim group As New List(Of KeepStoreCookieEntry)()
            For Each e As KeepStoreCookieEntry In entries
                If e.Category = category Then group.Add(e)
            Next
            If group.Count = 0 Then Continue For
            sb.AppendLine("<h6 class=""mt-3 mb-2"">" & category & "</h6>")
            sb.AppendLine("<ul class=""list-unstyled text-main-2"">")
            For Each e As KeepStoreCookieEntry In group
                sb.AppendLine("<li class=""mb-3""><p class=""mb-1""><strong><span class=""text-break"">" & e.Name & "</span></strong></p>")
                sb.AppendLine("<dl class=""row mb-0"">")
                sb.AppendLine("<dt class=""col-sm-4"">Tipo</dt><dd class=""col-sm-8"">" & e.Kind & "</dd>")
                sb.AppendLine("<dt class=""col-sm-4"">Fornitore</dt><dd class=""col-sm-8"">" & e.Provider & "</dd>")
                sb.AppendLine("<dt class=""col-sm-4"">Finalit&agrave;</dt><dd class=""col-sm-8"">" & e.Purpose & "</dd>")
                sb.AppendLine("<dt class=""col-sm-4"">Durata</dt><dd class=""col-sm-8"">" & e.Duration & "</dd>")
                sb.AppendLine("</dl></li>")
            Next
            sb.AppendLine("</ul>")
        Next
        sb.AppendLine("<p class=""text-main-2 mt-2"">Pagamenti: con la carta (Banca Sella) e con PayPal passi sulle pagine del gestore del pagamento, che usa i propri cookie secondo la propria informativa. Il pulsante WhatsApp &egrave; solo un collegamento: nessun cookie finch&eacute; non lo usi. I registri tecnici del server conservano gli indirizzi delle pagine visitate per sicurezza e diagnosi.</p>")
        sb.AppendLine("<p class=""text-main-2 mt-2"">Puoi cancellare cookie e archivi in ogni momento dalle impostazioni del browser; il sito continuer&agrave; a funzionare, ma dimenticher&agrave; carrello, preferenze e scelte.</p>")
        sb.AppendLine("</section>")
        Return sb.ToString()
    End Function
End Class
