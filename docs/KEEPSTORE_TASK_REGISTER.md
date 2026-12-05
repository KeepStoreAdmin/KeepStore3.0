# KEEPSTORE_TASK_REGISTER - registro unico dello stato dei task

Fonte UNICA dello stato dei task (decisione PO 2026-11-29, task `KS-GOV-TEAM-1A`). START_HERE, Roadmap e Masterplan non ripetono lo stato: rimandano qui. Si aggiorna **nello stesso commit** del task (una riga per task) e alla pubblicazione sul server (colonna Pubblicato). Il dettaglio resta nel Masterplan (voce del task) e in `docs/decisioni/<task>.md`.

Tre dimensioni SEPARATE (non un solo stato): **Avanzamento** NON AVVIATO · IN CODA · IN CORSO · STOP B · STANDBY · CHIUSO (con esito A/B/E). **Integrazione** = PR e SHA revisionato, cioe lo SHA di `frontend-rebuild` dopo il merge FF della PR (quello che CI e revisione hanno visto); si legge dal merge della PR e si scrive al primo commit successivo che tocca il registro (la riga non contiene lo SHA del proprio commit). **Pubblicazione** per ambiente: SCONOSCIUTO (storico non tracciato) · NON PUBBLICATO · PUBBLICATO <ambiente, data, SHA, esito di `Tools/Get-KeepStoreReleaseManifest.ps1 -VerifyFolder`>. Si pubblica soltanto da uno SHA revisionato.

## 1. In corso e in coda

| Task | Cosa | Avanzamento | Riferimento |
| --- | --- | --- | --- |
| HOME-AI-LLM-1A | assistente shopping con un modello AI vero (chat, confronto, pro e contro, guida all'acquisto), ogni azienda con la propria chiave e il proprio abbonamento; risposta del PO sul modello su server interno nella sezione 9 | PROGETTO SCRITTO, NON AVVIATO (decisioni PO nella sezione 10) | `docs/KEEPSTORE_AI_SHOPPING_ASSISTANT_LLM.md` |
| HOME-HERO-ROTATION-1A | banner in alto: l'azienda 1 del LAB ha 8 banner `Posizione=3`, la HOME ne mostra 1 (`GetHeroSlides`, nessuna decisione scritta); proposta: rotazione o scelta del banner; banner laterali (modo `full`) ancora con il testo sopra l'immagine tagliata | PROPOSTA (decisione del PO) | docs/decisioni/HOME-REDESIGN-2A.md |
| CATALOG-FILTERS-NOJS-1A | catalogo sul telefono senza JavaScript: il pannello dei filtri resta fuori schermo e il pulsante funziona solo con JS (preesistente) | DIFFERITO | revisione ChatGPT di CATALOG-LIST-UX-2A, 04/12/2026 |
| PDP-BUNDLE-SIMILAR-1A | scheda prodotto, «Spesso acquistati insieme»: il gruppo prende articoli anche dai «Simili» (alternative), per esempio quattro schede madri (LAB 20206); proposta: abbinare solo articoli complementari (abbinati, compatibili, collegati, manuali) e lasciare i simili alla loro sezione | PROPOSTA (trovato in PDP-BUNDLE-TOTAL-1A, decisione del PO sul contenuto del gruppo) | docs/decisioni/PDP-BUNDLE-TOTAL-1A.md |
| SIDECART-QTY-STEPPER-1B | carrello laterale: selettore «− N +» al posto di campo + «Aggiorna» (riusa l'azione `cart-set` di `ks-minicart-quantity.js`: blocco durante l'invio, limiti 1-9999, fuoco, nessun doppio invio a clic rapidi) e nomi accessibili con il prodotto per «Rimuovi articolo» | PROPOSTA (BLOCCANTE di ChatGPT e del revisore Opus in SIDECART-UX-1A, rimandato a un task proprio) | docs/decisioni/SIDECART-UX-1A.md |
| PDP-ADD-OPENS-MINICART-1A | scheda prodotto: dopo «Acquista» (invio nativo `cart-set`) il carrello laterale non si apre, dal catalogo si (aggiunta asincrona, `keepstore-product.js:597-637`) | PROPOSTA (da SIDECART-UX-1A) | docs/decisioni/SIDECART-UX-1A.md |
| CATALOG-QTY-TOUCH-1A | schede del catalogo: pulsanti «−» / «+» della quantita 26x46 px, sotto i 44 px di larghezza per il dito | PROPOSTA (misura di MOBILE-NAV-FLOW-1A) | docs/decisioni/MOBILE-NAV-FLOW-1A.md |
| UNAVAILABLE-BUY-BUTTON-1A | prodotto «Non disponibile» (12229 sul LAB) con «Acquista» attivo nella scheda e nella barra in basso: il tocco porta a «Prodotto non aggiunto... non e acquistabile nella quantita richiesta» (regola di disponibilita) | PROPOSTA (misura di MOBILE-NAV-FLOW-1A) | docs/decisioni/MOBILE-NAV-FLOW-1A.md |
| HOME-CAROUSEL-CONTROLS-1A | HOME: frecce e pallini dei caroselli 8-16 px (si scorre col dito, ma i controlli sono troppo piccoli da toccare) | PROPOSTA (misura di MOBILE-NAV-FLOW-1A) | docs/decisioni/MOBILE-NAV-FLOW-1A.md |
| PDP-SECTION-HEADER-TOP-1A | scheda prodotto: le testate `<header>` delle sezioni ricevono anche loro il `top` scritto dal tema per l'intestazione del sito (`main.js` `headerSticky` usa `$("header")`); oggi senza effetto visibile, da isolare | PROPOSTA (OPZIONALE del revisore Opus in MOBILE-NAV-FLOW-1A) | docs/decisioni/MOBILE-NAV-FLOW-1A.md |
| SITE-PERF-2B | ogni pagina scrive due volte il menu del catalogo (telefono 154-161 KB + computer 145 KB, ~306 KB di HTML); con articoli nel carrello il carrello laterale dell'intestazione finisce anche nel ViewState | PROPOSTA (misura di SITE-PERF-2A) | docs/decisioni/SITE-PERF-2A.md |
| SITE-PERF-2C | catalogo e scheda: ~1 s di lavoro del server non scomposto (cronometro per fasi solo sulla HOME), scheda calcolata due volte (inline nascosta + ProductCard), elenchi dei filtri nel ViewState (35-90 KB) e pannello Filtri di 500 KB in gran parte spazi | PROPOSTA (misura di SITE-PERF-2A) | docs/decisioni/SITE-PERF-2A.md |
| SERVER-COMPRESSION-CHECK-1A | il LAB non comprime l'HTML (nessun `Content-Encoding` con `Accept-Encoding: gzip, br`; catalogo 1,2 MB, HOME 605 KB); sul server di produzione da verificare la compressione dinamica di IIS (configurazione, non codice) | PROPOSTA (verifica del PO / Enzo sul server) | docs/decisioni/SITE-PERF-2A.md |
| CATALOG-MULTISELECT-KEEP-1A | «Aggiungi selezionati»: dopo un errore del server (per esempio quantita oltre 9999) spunte e quantita si perdono (preesistente, misurato sulla stable); una riga NON spuntata con lettere nella quantita blocca l'invio con l'avviso del browser (`pattern=[0-9]*`) | PROPOSTA (revisore Opus in SITE-PERF-2A, confermato dalla misura) | docs/decisioni/SITE-PERF-2A.md |
| TIKTOK-PIXEL-1B | evento `Purchase` di TikTok alla ricevuta dell'ordine, con le stesse regole del `Purchase` di Meta (totale del database, ordine online solo se pagato, un evento per documento) | PROPOSTA (fuori da TIKTOK-PIXEL-1A) | docs/TIKTOK_PIXEL.md |
| TIKTOK-EVENTS-API-1A | invio degli acquisti anche dal server (Events API di TikTok), come la Conversions API di Meta | PROPOSTA (fuori da TIKTOK-PIXEL-1A) | docs/TIKTOK_PIXEL.md |
| LAB-SITE-SYNC-1A | il sito LAB (18843) e indietro rispetto alla stable: 71 file di codice diversi o mancanti (fra cui `consent.aspx`, `KeepStoreSecurity.AllowThirdParty`, export del catalogo, feed); i test che lo usano devono copiarsi le dipendenze. `Test-TenantAccent`, `Test-PriceStates` e `Test-PdpOfferBox` copiano file della stable sul LAB senza ripristinarli e lo rompono (05/12/2026: `Page.master.vb` e `articolo.aspx.vb` chiedevano `KeepStoreTikTokPixel`; ripristinati a mano, vedi HOME-CART-HOVER-1A): non lanciarli finche il LAB non e allineato. Proposta: riallineare il LAB alla stable con copia e ripristino documentati | PROPOSTA (misura di TIKTOK-PIXEL-1A e HOME-CART-HOVER-1A) | docs/decisioni/TIKTOK-PIXEL-1A.md |
| CHATGPT-INSTANT-CHECKOUT-1A | integrazione come commerciante con Instant Checkout di ChatGPT (acquisto dentro ChatGPT, l'ordine arriva al negozio): prima uno studio di requisiti per il commerciante, protocollo (Agentic Commerce Protocol, da verificare), feed prodotti, pagamenti, paesi abilitati, costi e regole multi-azienda; poi il progetto | NON AVVIATO (richiesta PO 03/12/2026) | https://openai.com/it-IT/index/chatgpt-shopping-research/ |
| VETRINA-INTERNA-GESTIONALE-1A | gestionale (Enzo): `frmBollini` crea il link in https con la chiave `&k=` letta da `vetrina_interna_chiavi`; script `dati` sugli altri database | IN CODA (Enzo; tabella e chiavi gia create su `taikun` il 03/12/2026) | docs/VETRINA_INTERNA_DB_SCRIPTS.md |
| EXPORT-LEGACY-RETIRE-1A | ritiro di `export.aspx` ed `export_csv.aspx` (decisione PO 29/11/2026) insieme al passaggio ai nuovi feed: dopo `feed.aspx` in produzione, maschera del gestionale aggiornata e ultimo prelievo per comparatore | IN CODA (dipende dal programma feed) | docs/EXPORT_FEED_ENGINE.md |
| REPO-PUBLIC-EXPORT-FILES-1A | 58 vecchi feed versionati in `Public/Export/` (prezzi) in un repository pubblico: li scrive ancora `export.aspx`, quindi si tolgono con il passaggio ai nuovi feed (`EXPORT-LEGACY-RETIRE-1A`) | IN CODA (con EXPORT-LEGACY-RETIRE-1A) | docs/decisioni/LEGACY-PAGES-CLEANUP-1A.md |
| DIAGNOSTIC-PAGE-PUBLISH-1A | `diagnostic.aspx` ritirata nel sorgente (410, PR 709): pubblicarla sul server prima delle altre (token fisso nel codice, repository pubblico): serve una deroga del PO alla CONSEGNA SERVER SOSPESA | IN CODA (decisione del PO) | docs/decisioni/LEGACY-PAGES-CLEANUP-1A.md |
| GESTIONALE-MENU-REORG-1A | proposta di riorganizzazione delle maschere e del menu del gestionale (per PO ed Enzo) | IN CODA (domande al PO) | docs/KEEPSTORE_GESTIONALE_SCHERMATE.md |
| KS-GOV-AGENTS-SLIM-1A | AGENTS.md piu leggero con mappa clausola per clausola (token) | IN CODA (proposto) | docs/KEEPSTORE_TEAM_E_FLUSSO.md |
| PRIVACY-TEXT-APPROVAL-1A | il PO legge e approva (o corregge) il testo di banner e informativa (`privacy.aspx`, sezione cookie e titolare, scritti come bozza dai fatti) PRIMA di pubblicare e di accendere pixel, Conversions API e strumenti Google; comprende anche il pixel di TikTok (TIKTOK-PIXEL-1A, richiesta PO 03/12/2026) | IN CODA (decisione del PO) | docs/META_PIXEL_CONSENSO.md |
| NEWSLETTER-GESTIONALE-1A | gestionale (Enzo): tab «Iscritti newsletter» in `frmListaMailing` secondo la guida, poi allineamento degli altri database | IN CODA (Enzo; script applicati su `taikun` il 29/11/2026, riavviare il gestionale prima del collaudo) | docs/NEWSLETTER_GESTIONALE_ENZO.md |
| BANCASELLA-PAY-FIRST-1A | citato come NON AVVIATO in START_HERE o Roadmap | IN CODA (da confermare) | Roadmap |
| KS-C01-CART-CHECKOUT-REMAINING-GATES-1A | citato come NON AVVIATO in START_HERE o Roadmap | IN CODA (da confermare) | Roadmap |
| SECURITY-DB-CREDENTIALS-HARDENING-1A | citato come NON AVVIATO in START_HERE o Roadmap | IN CODA (da confermare) | Roadmap |
| PAYMENT-GUIDE-ONSUS-STYLE-1A | citato come NON AVVIATO in START_HERE o Roadmap | IN CODA (da confermare) | Roadmap |
| ORDER-DETAIL-PAYMENT-HERO-1A | citato come NON AVVIATO in START_HERE o Roadmap | IN CODA (da confermare) | Roadmap |
| SOCIAL-CHANNELS-2A | citato come NON AVVIATO in START_HERE o Roadmap | IN CODA (da confermare) | Roadmap |
| I18N-ENGLISH-1A | citato come NON AVVIATO in START_HERE o Roadmap | IN CODA (da confermare) | Roadmap |
| PDP-STOCK-ALERT-AUTO-1A | citato come NON AVVIATO in START_HERE o Roadmap | IN CODA (da confermare) | Roadmap |
| BANCASELLA-ATTEMPTS-1A | citato come NON AVVIATO in START_HERE o Roadmap | IN CODA (da confermare) | Roadmap |

Priorita del PO (03/12/2026): prima le righe «priorita PO 03/12/2026» nell'ordine indicato, poi le altre. Le righe «da confermare» vengono dalle frasi «NON AVVIATO» di START_HERE e Roadmap e non hanno una voce di chiusura nel Masterplan: alla prima ripresa di ciascuna si verifica prima se e gia superata (regola anti-rifacimento).

## 2. Task con voce di chiusura nel Masterplan (dal piu recente)

| Task | Data | Tipo alla chiusura | Esito | PR | SHA revisionato | Pubblicazione | Titolo |
| --- | --- | --- | --- | --- | --- | --- | --- |
| PDP-BUNDLE-TOTAL-1A | 05/12/2026 | SOURCE | A | (questa PR) | (dal merge) | NON PUBBLICATO: file `articolo.aspx.vb` | scheda prodotto, «Spesso acquistati insieme»: nel gruppo solo articoli acquistabili (prezzo, offerte risolte, giacenza per un pezzo in piu di quelli nel carrello), sezione assente se non lo e l'articolo stesso; «Acquista tutti» non fallisce piu sui gruppi con articoli non disponibili; totale = somma dei prezzi delle schede arrotondati come il carrello |
| HOME-CART-HOVER-1A | 05/12/2026 | SOURCE | A | #762 | 2bdf3fe5 | NON PUBBLICATO: file `Public/assets/keepstore/css/theme-overrides.css`, `Page.master` | HOME: il carrello delle schede al passaggio del mouse resta nel colore dell'azienda (accento piu scuro, prima nero), icona nera sugli accenti chiari (prima bianca sull'arancio), anello dell'aggiunta in corso nel colore dell'icona |
| HOME-AI-GUIDE-2B | 05/12/2026 | SOURCE | A | #761 | 50e56917 | NON PUBBLICATO: file `App_Code/KeepStoreShoppingKnowledge.vb`, `App_Code/KeepStoreShoppingDecisionPolicy.vb`, `Public/assets/keepstore/js/ks-shopping-guide.js`, `Default.aspx` | guida «Scegli per caratteristiche»: Gruppo e Sottogruppo del gestionale diventano domande («Quale caratteristica preferisci?»: CPU, pollici, Wireless/Cablato; poi «Quale altra caratteristica preferisci?»), la marca letta dalle descrizioni non sostituisce piu il campo del catalogo; i mouse ricevono una domanda |
| HOME-AI-GUIDE-2A | 05/12/2026 | SOURCE | A | #760 | dc4931e2 | NON PUBBLICATO: file `App_Code/KeepStoreShoppingKnowledge.vb`, `search_suggest.aspx.vb`, `Public/assets/keepstore/js/ks-shopping-guide.js`, `Default.aspx` | guida «Scegli per caratteristiche» che fa davvero domande: famiglia = tipo di prodotto (Settore/Categoria/Tipologia, non piu Gruppo e Sottogruppo che sono caratteristiche), e con tipi diversi nella ricerca la guida chiede prima «Che tipo di prodotto cerchi?» (al massimo 6, verificati dal resolver); notebook e monitor ricevono la domanda «Marca» |
| TIKTOK-PIXEL-1A | 05/12/2026 | SOURCE | A | #759 | c265fced | NON PUBBLICATO, SPENTO: file `App_Code/KeepStoreTikTokPixel.vb`, `App_Code/KeepStoreTikTokPixelData.vb`, `App_Code/KeepStoreConsent.vb`, `App_Code/KeepStoreConsentHost.vb`, `App_Code/KeepStoreContentSecurityPolicy.vb`, `App_Code/KeepStoreCookieCatalog.vb`, `Page.master`, `Page.master.vb`, `consent.aspx.vb`, `articolo.aspx.vb`; tabella `aziende_tiktok_pixel` su taikun dal PO (docs/TIKTOK_PIXEL_DB_SCRIPTS.md) | pixel di TikTok come quello di Meta: finalita propria nel consenso (accettata e revocata indipendentemente da Meta), snippet solo col consenso su HOME, catalogo e scheda, ViewContent con gli stessi dati di Meta, codice per azienda in una tabella dedicata, spento finche il PO non approva il testo e non lo accende |
| SITE-PERF-2A | 04/12/2026 | SOURCE | A | #758 | d238c1be | NON PUBBLICATO: file `articoli.aspx` | catalogo piu leggero: il ViewState (scaricato e rispedito a ogni postback) non contiene piu il testo delle schede prodotto ne il menu dei settori: 193 -> 107 KB con 12 schede, 208 -> 123 a pagina 2, 162 -> 74 nella ricerca; aggiunta multipla al carrello invariata |
| MOBILE-NAV-FLOW-1A | 04/12/2026 | SOURCE | A | #757 | 706b20a4 | NON PUBBLICATO: file `Public/assets/keepstore/js/ks-page-flags.js`, `Public/ui/controls/SiteHeader.ascx.vb`, `Page.master` | navigazione da smartphone: sotto 992 px l'intestazione (ricerca, menu, carrello) ricompare con un piccolo gesto verso l'alto, come nel tema (prima restava in cima alla pagina: dal fondo di un catalogo di 5.000-5.900 px bisognava risalire tutto), senza salto risalendo verso la cima e ferma mentre si scrive nella ricerca; livello 1045 a tutte le larghezze (prima 1500 copriva titolo e X del pannello Filtri); nei risultati il campo mostra la parola cercata (solo nel primo caricamento) |
| SIDECART-UX-1A | 04/12/2026 | SOURCE | A | #756 | b07a9642 | NON PUBBLICATO: file `Public/ui/controls/MiniCart.ascx`, `Public/ui/controls/MiniCart.ascx.vb`, `Public/assets/keepstore/css/minicart-ui.css`, `Page.master` | carrello laterale: riga articolo compatta (foto a sinistra, titolo al massimo su 2 righe, quantita e costi nella colonna del testo: 259 -> 148 px a 390, sul telefono 3 articoli interi invece di 2), numero di articoli in testata che si aggiorna con l'icona, frase fissa «Rivedi gli articoli...» tolta, dicitura IVA del carrello completo sotto il totale; server del carrello, campo + «Aggiorna» e valori invariati |
| PDP-UX-2C | 04/12/2026 | SOURCE | A | #755 | 1d3b0079 | NON PUBBLICATO: file `articolo.aspx`, `articolo.aspx.vb`, `Public/assets/keepstore/css/product-ui.css` | scheda prodotto, terza parte: «Spesso acquistati insieme» sotto 1280 px in elenco (foto 72 px e testo, una colonna sul telefono, due sul tablet) con totale e «Acquista tutti» subito sotto, prima fuori vista in fondo a una riga che scorreva (anche a 768 e 1024); caselle finte tolte, titoli quasi neri; descrizione allineata a sinistra; recensioni senza il riassunto «0 / 5» quando non ce ne sono, modulo in un riquadro chiuso «Scrivi una recensione» riaperto dal server dopo un invio rifiutato, valutazione senza scelta iniziale |
| PDP-UX-2B | 04/12/2026 | SOURCE | A | #754 | 2cd3c554 | NON PUBBLICATO: file `articolo.aspx`, `Public/assets/keepstore/css/product-ui.css` | scheda prodotto, parte alta sul telefono: strumenti in riquadri uguali e compatti («Chiedi di essere avvisato» primo e a tutta riga, anche sul computer; informazioni, condividi e stampa in una riga da 360 px, due piu uno a 320; etichette intere; 186 -> 144 px a 390), bianco prima delle sezioni 90 -> 24 px e sopra la foto 50 -> 16; a tutte le larghezze niente «|» orfano a fine riga in Codice / EAN / Marca e furgone allineato alla disponibilita; dettaglio in `docs/decisioni/PDP-UX-2B.md` |
| PDP-UX-2A | 04/12/2026 | SOURCE | A | #753 | 2c6bab54 | NON PUBBLICATO: file `articolo.aspx`, `articolo.aspx.vb`, `Page.master`, `Public/assets/keepstore/css/product-ui.css`, `Public/assets/keepstore/js/keepstore-cart-state.js` | scheda prodotto, schede «Simili», «Correlati» e «Visti di recente» come la HOME: carrello (accento dell'azienda), preferiti, vista rapida e confronta in una fila sotto il contenuto, sempre visibili anche senza mouse e sui touch, 44 px (quante come in HOME: da 200 px quattro, da 148 tre, sotto carrello e preferiti); tolti «Acquista» intero e «Vedi prodotto»; titolo quasi nero; il prodotto aperto non compare piu fra i suoi «Visti di recente»; striscia dei marchi solo da 7 marchi (prima un marchio mostrava «LIFE LIFE»), dettaglio in `docs/decisioni/PDP-UX-2A.md` |
| CATALOG-LIST-UX-2C | 04/12/2026 | SOURCE | A | #752 | 5bd55ab1 | NON PUBBLICATO: file `articoli.aspx`, `Public/ui/controls/ProductCard.ascx`, `Public/assets/keepstore/css/catalog-ui.css` | catalogo: schede prodotto come la HOME, preferiti / vista rapida / confronta in una fila sotto il contenuto (non piu sulla foto, sempre visibili anche senza mouse, 44 px, nessuna azione nascosta), titolo quasi nero in tutto il catalogo; carrello rosso invariato nella riga della quantita |
| CATALOG-LIST-UX-2B | 04/12/2026 | SOURCE | A | #751 | 7fd38fdd | NON PUBBLICATO: file `articoli.aspx`, `articoli.aspx.vb`, `Public/assets/keepstore/css/catalog-ui.css`, `Public/assets/keepstore/js/catalog-ui.js` | catalogo sotto 1200 px: barra sopra i prodotti su una riga «Filtri» (con icona e numero dei filtri attivi) + «Ordina», numero dei risultati sotto (96 px invece di 230-284 sul telefono); viste, «Mostra» e Guida nella sezione «Visualizzazione» del pannello, «Mostra» bloccata con scelte non applicate; desktop invariato |
| CATALOG-LIST-UX-2A | 04/12/2026 | SOURCE | A | #750 | e4b442f6 | NON PUBBLICATO: file `articoli.aspx`, `articoli.aspx.vb`, `Public/assets/keepstore/css/catalog-ui.css`, `Public/assets/keepstore/js/catalog-ui.js` | catalogo, menu dei filtri: ogni sezione in un riquadro richiudibile, elenchi lunghi ridotti a 8 voci con «Mostra tutte» e casella di ricerca, sezione con una scelta attiva in rosso con il numero e le scelte visibili anche da chiusa, gruppo e tipologia che contengono la scelta in rosso, nomi ripetuti con il genitore accanto; corretto il difetto dei gruppi omonimi uniti (il link filtrava solo il primo id); pannello Informatica 8.768 -> 2.519 px sul desktop, 10.237 -> 1.816 px sul telefono; decisione in docs/decisioni/CATALOG-LIST-UX-2A.md |
| HOME-REDESIGN-2C | 04/12/2026 | SOURCE | A | #749 | 4c6886e7 | NON PUBBLICATO: file `Default.aspx`, `Default.aspx.vb`, `Page.master`, `Public/assets/keepstore/css/theme-overrides.css`, `Public/assets/keepstore/js/keepstore-cart-state.js` | HOME, schede prodotto: azioni (carrello rosso, preferiti, vedi, confronta) in una fila in fondo alla scheda e non piu sopra la foto, quante ne stanno nella larghezza, sempre visibili; titolo quasi nero solo in HOME (deroga temporanea alla direzione di stile 3.2 finche catalogo e scheda prodotto non vengono allineati); scheda offerta senza la fila di 6 miniature, conto alla rovescia su una riga con la scadenza leggibile dai lettori di schermo, 789 -> 694 px sul desktop; carrello provato sul LAB con e senza JS; decisione in docs/decisioni/HOME-REDESIGN-2C.md |
| HOME-REDESIGN-2B | 04/12/2026 | SOURCE | A | #748 | 29383381 | NON PUBBLICATO: file `Default.aspx.vb`, `Page.master`, `Public/assets/keepstore/css/theme-overrides.css` | HOME, reparti e categorie: sul telefono da 7 reparti due righe scorrevoli con la colonna successiva tagliata (prima 3 reparti su 16 visibili e nessun segno di scorrimento), con 1-6 reparti griglia ferma; nomi interi senza maiuscolo forzato; intestazione dei reparti su una riga; categorie a pillola su una fila; icona con alt vuoto (nome letto una volta); reparti + categorie piu bassi (390 px: 530 -> 475); `Tools/Test-HomeRedesign2B.ps1` |
| HOME-REDESIGN-2A | 04/12/2026 | SOURCE | A | #747 | 9b6d0788 | NON PUBBLICATO: file `Default.aspx`, `Default.aspx.vb`, `Page.master`, `Public/assets/keepstore/css/theme-overrides.css` | HOME: banner in alto intero alla sua proporzione con il testo sotto (telefono) o accanto (da 992 px) e un solo pulsante; ordine del PO (reparti prima, guida dopo le offerte); i 3+3 riquadri di solo testo entrano nella griglia dei reparti (fino a 18); Novita in una fila scorrevole; pagina piu corta (390 px: 4530 -> 4291); `Tools/Test-HomeRedesign2A.ps1` |
| HOME-TOP-SEARCH-2A | 03/12/2026 | SOURCE | A | #746 | 2ee4b4a0 | NON PUBBLICATO: file `App_Code/KeepStoreSearchHeadRank.vb` (nuovo), `search_suggest.aspx.vb`, `articoli.aspx.vb` | la ricerca in alto e la pagina dei risultati (ordine «Consigliati») mettono prima il prodotto chiesto e non gli accessori che lo citano («notebook», «stampante», «tablet», «cuffie»); codice o EAN esatto sempre primo (anche nella guida); ordinamenti scelti dal cliente e modo ai invariati; testata circa 150 ms piu lenta sul LAB; `Tools/Test-TopSearchHeadRanking.ps1` |
| REFURB-BADGE-IMAGE-1A | 03/12/2026 | SOURCE | A | [#745](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/745) | `055fff6a` | NON PUBBLICATO: file `Public/assets/images/img/refurbished.png` (nuova immagine del PO), `Public/ui/controls/ProductCard.ascx`, `articoli.aspx`, `Public/assets/keepstore/css/catalog-ui.css`, `Default.aspx.vb`, `articolo.aspx`, `Public/assets/keepstore/css/product-ui.css` | il bollino «Ricondizionato» usa la nuova immagine del PO: nel catalogo al posto del cerchio rosso con la scritta tagliata (riquadro bianco sotto la promo, sopra la foto anche al passaggio del mouse, il tocco apre il prodotto), in HOME e nella pagina prodotto (40 px); immagine con versione per non restare in cache; `Tools/Test-RefurbBadgeImage.ps1` |
| HOME-AI-GUIDE-REQ-1A | 03/12/2026 | SOURCE | A | [#744](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/744) | `a87ef3fd` | NON PUBBLICATO: file `App_Code/KeepStoreGuideRequirements.vb` (nuovo), `search_suggest.aspx.vb`, `Public/assets/keepstore/js/ks-shopping-guide.js`, `Default.aspx` | la guida «Non sai quale scegliere?» legge Descrizione1 e Descrizione2 e mette prima i prodotti che hanno cio che il cliente ha scritto (RAM, disco, pollici, unita, «i5», parole come «hdmi»; «Touch screen : No» non vale come «touch»); la card mostra il requisito trovato con l'estratto della descrizione; ricerca dell'header invariata; `Tools/Test-GuideRequirementMatch.ps1` |
| HOME-AI-GUIDE-1A | 03/12/2026 | SOURCE | A | [#742](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/742) | `92394c1b` | NON PUBBLICATO: file `search_suggest.aspx.vb` | la guida «Non sai quale scegliere?» mostra il prodotto chiesto e non gli accessori che lo citano (notebook, stampanti, tablet, cuffie): ordine a chiavi solo per la guida (codice/EAN, poi titolo che inizia con la frase o con la parola), ricerca dell'header invariata; `Tools/Test-GuideHeadNounRanking.ps1` |
| HOME-VAT-NOTICE-POSITION-1A | 03/12/2026 | SOURCE | A | [#741](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/741) | `b5dc4f0e` | NON PUBBLICATO: file `Default.aspx` e `Default.aspx.vb` | la nota «Prezzi visualizzati IVA inclusa/esclusa» della HOME e in fondo alla pagina sopra il footer (non piu sopra «Occasione Imperdibile»); con prezzi IVA esclusa il sottotitolo delle offerte aggiunge «Prezzi IVA esclusa.»; `Tools/Test-HomePriceNotePosition.ps1` |
| SETTORI-ICONE-1A | 03/12/2026 | ASSET + DOCS (script dei dati) | A | [#740](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/740) | `5de3e64d` | NON PUBBLICATO: il PO copia i 21 `settore-*.png` sul server ed esegue su `taikun` come `ks_taikun` preflight, forward e verifica di `docs/SETTORI_ICONE.md`; altri database: Enzo | icone professionali dei settori (Tabler Icons, MIT) al tratto, PNG trasparenti 128x128 in `Public/assets/images/settori/` (non versionata); lo script cambia solo `settori.Img` se id, descrizione e immagine sono quelli attesi, con ritorno indietro; provato sul LAB |
| CATALOG-VISIBILITY-ORDER-1A | 03/12/2026 | VERIFICA | A | nessuna | nessuno | nessuna modifica | il PO conferma che settori e livelli del catalogo funzionano (03/12/2026); sulla HOME locale e su quella pubblicata compaiono solo i settori abilitati; nessuna modifica al codice |
| REPO-CLEANUP-LOGO-LISTINI-1A | 03/12/2026 | SOURCE (pulizia del repository pubblico, su ordine del PO) | A | [#738](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/738) | `b7acdbdb` | NON PUBBLICATO: alla consegna i 17 loghi vanno cancellati anche dalla cartella del server (il manifest di rilascio da FAIL su un file cancellato ancora presente) | tolti dal repository i 17 loghi dei listini personalizzati di vecchi clienti in `Public/Logo_Listini/` (cancellati dal PO anche nella copia locale); la funzione dei listini personalizzati (`listini.aspx`) resta sospesa: alla ripresa, dopo la SEO, la cartella va creata dal codice (un clone nuovo non la contiene e `findUserLogo` la legge) e il confronto per sottostringa di `findUserLogo` va corretto |
| REPO-CLEANUP-THUMBS-DB-1A | 03/12/2026 | SOURCE (pulizia del repository pubblico) | A | [#737](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/737) | `34da2526` | NON PUBBLICATO: alla consegna le 32 cancellazioni dei `Thumbs.db` vanno applicate anche sul server (il manifest di rilascio da FAIL su un file cancellato ancora presente); sul server possono ricrearsi aprendo le cartelle | tolti dal repository i 32 `Thumbs.db` (20 in `Images/`, 11 in `Public/`, 1 in `ico/`), cancellati anche dal disco della copia locale con l'allineamento (miniature che Windows rigenera; recuperabili da `2b2ba951`); `.gitignore` li esclude con ogni maiuscola anche sui clone Linux; `Tools/Test-RepoNoThumbsDb.ps1` (indice + `git check-ignore` senza negazioni) fra i gate della CI |
| GUARD-QUOTED-PATHS-1A | 03/12/2026 | STRUMENTI (guardia dei segreti) | A | [#736](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/736) | 2b2ba951 | nessun file del sito | la guardia controlla davvero ogni riga aggiunta: nomi tra virgolette (accenti, spazi), righe di contenuto che sembravano intestazioni (`++ ...` spegneva il controllo), configurazione di git dell'utente (prefissi, contesto) fissata, file di testo trattati come binari rifiutati, controllo incrociato con `--numstat -z` |
| VETRINA-INTERNA-DESIGN-1A | 03/12/2026 | SOURCE | A | [#735](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/735) | fed4c543 | NON PUBBLICATO (`vetrina_interna.aspx`, `vetrina_interna.aspx.vb`, `App_Code/KeepStoreVetrinaInterna.vb`, `Public/assets/keepstore/css/vetrina-interna.css`, i 4 file di `Public/assets/images/bollini/`); serve anche `App_Code/KeepStoreEmailTemplate.vb` e `Public/assets/keepstore/css/tenant-accent.css` gia pubblicati; prova sul TV vero del PO | vetrina nello stile del negozio: testata chiara con logo o nome dell'azienda e colore della vetrina, schede bianche, invito «Ti interessa? Chiedi informazioni al nostro personale» con il codice; 4 bollini nuovi (stessi nomi); bollini di offerta solo con sconto vero (decisione PO) |
| REPO-CLEANUP-VS-VETRINA-1A | 03/12/2026 | SOURCE (pulizia del repository) | A | [#734](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/734) | d87ecb47 | NON PUBBLICATO: sul server prima la vetrina nuova e i bollini in `Public/assets/images/bollini/`, poi le cancellazioni (`Images/vetrina_interna/`, `Images/cifre_vetrina/`, `Public/Bollini/`) | tolti dal repository la cache `.vs` (ignorata d'ora in poi) e i 36 file vecchi della vetrina; i 4 bollini standard spostati in `Public/assets/images/bollini/`; guardia dei segreti che si bloccava su un file cancellato non UTF-8 corretta (byte sempre letti fino in fondo, tempo massimo, UTF-8 stretto solo sulle righe aggiunte, file cancellati esclusi); resta in coda la pulizia degli altri ~30 `Thumbs.db` |
| VETRINA-INTERNA-REFRESH-1A | 03/12/2026 | SOURCE | A | [#733](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/733) | 4207a4d0 | NON PUBBLICATO (`vetrina_interna.aspx`, `vetrina_interna.aspx.vb`, `App_Code/KeepStoreVetrinaInterna.vb`, `Public/assets/keepstore/css/vetrina-interna.css`, `Public/assets/keepstore/js/vetrina-interna.js`); immagini dei bollini da mettere in `Public/assets/images/bollini/` | vetrina per TV e totem rifatta: scorre di nuovo (script proprio, nessuna risorsa esterna), una scheda a tutto schermo per 16:9 e 9:16, prezzo in testo, offerta solo con la regola dello sconto, percorsi nuovi |
| DB-SCRIPTS-ACCOUNT-GUARD-1A | 03/12/2026 | DOCS + STRUMENTI (script del database) | A | [#732](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/732) | 596bc0ad | nessun file del sito; script di `docs/VETRINA_INTERNA_DB_SCRIPTS.md` da eseguire su `taikun` con `ks_taikun` | gli script del database si fermano da soli se il database non e `taikun` o l'utente non e `ks_taikun` (confronto esatto), anche con il client che continua dopo un errore; regola in AGENTS |
| VETRINA-INTERNA-TOTEM-1A | 02/12/2026 | SOURCE + DOCS (script del database) | A | [#731](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/731) | df580174 | NON PUBBLICATO (`vetrina_interna.aspx`, `vetrina_interna.aspx.vb`, `App_Code/KeepStoreVetrinaInterna.vb`, `App_Code/KeepStoreContentSecurityPolicy.vb`, `App_Code/StorefrontCanonicalHostPolicy.vb`); DATABASE: tabella `vetrina_interna_chiavi` creata su `taikun` dal PO come `ks_taikun` il 03/12/2026 (preflight, forward, verify OK); altri database: Enzo (script `dati`) | la vetrina per TV non mostra piu i prezzi dei listini riservati: senza chiave solo il listino pubblico dell'azienda del sito, gli altri con la chiave dell'azienda nel link; cifre del prezzo corrette |
| REGISTRATION-IP-LENGTH-1A | 02/12/2026 | SOURCE | A | [#730](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/730) | 5b79e836 | NON PUBBLICATO (`registrazione.aspx.vb`, `App_Code/KeepStoreClientIpFit.vb`); DATABASE: `Newlogin.parUltimoIp` a 45 su `taikun` (eseguito dal PO il 02/12/2026), altri database: Enzo | in registrazione l'IP (anche IPv6) si salva intero se il parametro della routine lo contiene, letto dal database; altrimenti vuoto come prima |
| REGISTRATION-LOGIN-INSERT-1A | 02/12/2026 | SOURCE | A | [#729](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/729) | 0bb1eda5 | NON PUBBLICATO (`registrazione.aspx.vb`; nessun database) | una registrazione che fallisce non lascia piu un cliente senza accesso: cliente, indirizzo, rapporto e accesso in una transazione, messaggio e registro invece del silenzio, limiti dei campi controllati sul server, IP IPv6 non fa piu fallire l'accesso |
| AUTH-EMAIL-UNIQUE-1A | 02/12/2026 | SOURCE | A | [#728](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/728) | a6397df1 | NON PUBBLICATO (`registrazione.aspx.vb`, `my-account-edit.aspx.vb`, `App_Code/KeepStoreEmailUniqueness.vb`; nessun database) | un indirizzo e-mail per account nella stessa azienda: registrazione e cambio in «Dati account» rifiutano un indirizzo gia usato (anche quello solo nell'anagrafica), blocco per azienda contro due richieste insieme; salvare solo il telefono non riscrive piu l'e-mail |
| NEWSLETTER-ORIGIN-1A | 01/12/2026 | DOCS + STRUMENTI (script del database) | A | [#727](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/727) | d65b6672 | DATABASE: script applicati su `taikun` (eseguiti da Enzo, riferito dal PO il 02/12/2026); altri database: Enzo | campo nuovo `OrigineConsenso` in `newsletter_iscritti`: la provenienza dell'ultimo consenso (`registrazione_web` dal link e-mail, `gestionale`), scritta da `NewsletterImposta` insieme a `DataConsenso`; `Origine` resta dove e nata la riga; nessuna ricostruzione dello storico |
| REGISTRATION-EMAIL-TRIM-1A | 01/12/2026 | SOURCE | A | #726 | 201ea53e | NON PUBBLICATO (solo `registrazione.aspx.vb`, nessun database) | in registrazione il controllo «Email già esistente» cerca l'e-mail come si salva (spazi ai lati tolti, minuscole, anche fra le vecchie salvate con spazi); chi compila la P.IVA torna a registrarsi (prima un parametro doppio sul comando condiviso faceva fallire la registrazione in silenzio) |
| NEWSLETTER-DB-OWNER-1A | 30/11/2026 | DOCS + STRUMENTI (script del database) | A | [#725](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/725) | b2f8c34d | DATABASE: script `docs/NEWSLETTER_OWNER_DB_SCRIPTS.md` da eseguire dal PO su `taikun` collegato come `ks_taikun`, DOPO che Enzo ha sistemato l'utente e i permessi (funzione e trigger con log binario attivo: `SUPER` o `log_bin_trust_function_creators`), quando nessuno lavora nel gestionale | funzione, routine, trigger e viste della newsletter ricreati identici con il proprietario `ks_taikun` al posto di `adminroot`: prova dei permessi prima di toccare gli oggetti, trigger sostituiti passando da un provvisorio (mai senza trigger), impostazioni originali conservate, ripresa con flag |
| KS-GOV-DB-OBJECTS-TAIKUN-USER-1A | 30/11/2026 | DOCS | A | [#724](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/724) | 4e3dc296 | non serve (nessun file del sito) | regola IMPORTANTE estesa su richiesta del PO: tabelle, viste, routine e trigger si creano o modificano solo su `taikun` con l'utente `ks_taikun`, mai `ADMINROOT`; gli oggetti creati prima restano finche un task dedicato non li ricrea |
| NEWSLETTER-DOUBLE-OPTIN-1A | 30/11/2026 | SOURCE + STRUMENTI (script del database) | A | [#723](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/723) | 3ac8ea73 | NON PUBBLICATO; DATABASE: script `docs/NEWSLETTER_OPTIN_DB_SCRIPTS.md` da eseguire dal PO su `taikun` collegato come `ks_taikun` (prima della pubblicazione del sito), poi `EXECUTE` dell'account del sito sulle tre routine | il consenso alla newsletter nasce solo dalla conferma dell'indirizzo: e-mail con link valido 7 giorni, pagina `newsletter-conferma.aspx` con pulsante, al massimo 3 richieste in 24 ore |
| NEWSLETTER-WEB-1B | 30/11/2026 | SOURCE | A | [#722](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/722) | 00649f64 | NON PUBBLICATO (prerequisito: `EXECUTE` dell'account del sito su `NewsletterImposta`; senza, l'account si crea e il registro dice `failed code=1370`) | casella facoltativa «Voglio ricevere la newsletter» alla registrazione (spuntata = iscrizione con consenso dal database, vuota = come oggi); tolta la finestra newsletter finta di `Page.master` |
| KS-GOV-VIEWS-TAIKUN-USER-1A | 30/11/2026 | DOCS | A | [#721](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/721) | 5e04363d | non serve (nessun file del sito) | regola IMPORTANTE in AGENTS: viste create o modificate solo su `taikun` con l'utente `ks_taikun`, mai `ADMINROOT`; gli altri database li allinea Enzo |
| NEWSLETTER-VIEWS-1A | 29/11/2026 | DOCS + STRUMENTI (script del database) | A | [#719](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/719) | b87fe103 | DATABASE `taikun`: APPLICATO dal PO il 30/11/2026 (preflight, forward, verify OK); altri database non allineati; sito invariato | elenchi per le campagne separati per azienda e listino (`vnewsletter_destinatari`) al posto delle viste di prova `1_pubblico` ... `10_webaffare` (archiviate e tolte); trigger `NewsletterUtenti_au` corretto |
| NEWSLETTER-TABLE-1A | 29/11/2026 | DOCS + STRUMENTI (script del database) | A | [#716](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/716) (nota di copia [#717](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/717)) | 796b77f2 | DATABASE `taikun`: APPLICATO dal PO il 29/11/2026 (preflight, forward, verify OK); altri database non allineati; sito invariato | tabella `newsletter_iscritti` alimentata dal flag NewsLetter dei clienti (trigger), routine di iscrizione e disiscrizione, guida per il tab del gestionale |
| CONTACT-MAP-LINK-1A | 29/11/2026 | SOURCE | A | [#715](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/715) | 5c40f1c4 | NON PUBBLICATO | mappa Google tolta da Contattaci: resta il collegamento all'indirizzo (apre Google Maps in una nuova scheda) |
| PRIVACY-COOKIE-BANNER-1B | 29/11/2026 | SOURCE | A | [#714](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/714) | 0c5130f5 | NON PUBBLICATO (testo da approvare dal PO) | censimento reale dei cookie e sezione cookie di privacy.aspx con il titolare dai dati dell'azienda |
| PRIVACY-COOKIE-BANNER-1A | 29/11/2026 | SOURCE | A | [#713](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/713) | f31da7c6 | NON PUBBLICATO | consenso per singola finalita: Configura i cookie, Solo tecnici, Accetta tutti; Gestisci cookie anche senza JavaScript |
| META-CAPI-1C | 29/11/2026 | SOURCE + STRUMENTI | A | [#712](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/712) | 2ecec275 | NON PUBBLICATO (nessun token depositato) | script che deposita, verifica o toglie il token della Conversions API per azienda e pixel |
| META-CAPI-1B | 29/11/2026 | SOURCE | A | [#711](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/711) | 914e8501 | NON PUBBLICATO | Purchase inviato anche dal server (Conversions API), stesso event_id del browser, spento di default |
| PUBLIC-EXPORT-SQL-REMOVE-1A | 29/11/2026 | DATI | A | [#710](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/710) | 1d90dbe4 | NON PUBBLICATO (sul server va tolto anche il file) | `Public/Export/export.sql` cancellato su richiesta del PO (vecchio dump di prova, nessun riferimento nel codice) |
| LEGACY-PAGES-CLEANUP-1A | 29/11/2026 | SOURCE | A | [#709](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/709) | 40d5d1d4 | NON PUBBLICATO | dieci pagine senza chiamanti ritirate con il ponte 410; vecchi export e vetrina restano |
| MARKETPLACE-HUB-HANDOFF-1A | 29/11/2026 | DOCS | A | [#708](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/708) | 437e3206 | non serve | passaggio di Amazon, eBay e marketplace al progetto Marketplace Hub: `docs/KEEPSTORE_MARKETPLACE_HUB_PASSAGGIO.md` |
| KS-GOV-TEAM-1A | 29/11/2026 | DOCS + STRUMENTI | A | [#707](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/707) | 71f87075 | non serve (nessun file del sito) | ripresa da GitHub, registro unico, team e flusso, manuale Word/PDF |
| DPAPI-SECRET-CORE-1A | 29/11/2026 | SOURCE | A | [#706](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/706) | 05d20c95 | SCONOSCIUTO | nucleo comune del deposito protetto dei segreti |
| META-PIXEL-1D | 28/11/2026 | SOURCE | A | [#705](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/705) | 1e9bae28 | SCONOSCIUTO | widget e sondaggio di Google dopo il consenso |
| META-PIXEL-1C | 28/11/2026 | SOURCE | A | [#704](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/704) | 5fa8b7c8 | SCONOSCIUTO | evento Purchase e rimozione del vecchio pixel |
| META-PIXEL-1B | 28/11/2026 | SOURCE | A | [#703](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/703) | ac564837 | SCONOSCIUTO | evento ViewContent sulla scheda prodotto |
| META-PIXEL-1A (taglio 1A) | 28/11/2026 | SOURCE | A | [#702](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/702) | dc672645 | SCONOSCIUTO | consenso dei visitatori e pixel di Meta, spento di default |
| GCR-BADGE-1A | 28/11/2026 | SOURCE | A | [#701](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/701) | 5122649d | SCONOSCIUTO | widget del negozio di Google, spento di default |
| GCR-OPTIN-1A | 27/11/2026 | SOURCE | A | [#700](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/700) | 333c2062 | SCONOSCIUTO | attivazione di Recensioni dei clienti su Google sulla conferma ordine |
| FEED-TITLES-1B | 27/11/2026 | SOURCE | A | [#699](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/699) | 13a48040 | SCONOSCIUTO | titoli del feed Google ricomposti con una regola piu fedele, pollici e citazioni |
| GOOGLE-MERCHANT-CENTER-FEED-1A | 26/11/2026 | SOURCE | A | [#698](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/698) | 3c9ec7cc | SCONOSCIUTO | feed Google conforme alle regole pubblicate, quattro campi nuovi del motore, guida al collegamento |
| FEED-EXAMPLES-1A | 26/11/2026 | SOURCE | A | [#697](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/697) | 01d0d8fd | SCONOSCIUTO | tre feed di esempio come dati: Google Merchant, Trovaprezzi 7Pixel, idealo |
| EXPORT-FEED-ENZO-GUIDE-1A | 26/11/2026 | SOURCE | A | [#696](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/696) | 790b5640 | SCONOSCIUTO | guida passo passo per Enzo, script `dati`, controlli di `verify` piu severi, disegni aggiornati |
| EXPORT-FEED-GESTIONALE-1A | 26/11/2026 | SOURCE | A | [#695](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/695) | 4cc000b1 | SCONOSCIUTO | task 4: schema corretto, routine per il gestionale, anteprima, impronta, consegna per Enzo |
| EXPORT-FEED-ENGINE-1A | 25/11/2026 | SOURCE | A | [#694](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/694) | 00a93c3a | SCONOSCIUTO | motore dei feed: `feed.aspx`, file pronto, un solo lavoratore |
| EXPORT-FEED-DB-1A | 25/11/2026 | SOURCE | A | [#693](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/693) | df803b88 | SCONOSCIUTO | dati dei feed: colonne di opzione, codice del link, export_colonne, export_stato |
| EXPORT-FEED-REPAIR-1A | 25/11/2026 | SOURCE | A | [#691](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/691) | 776bcc1c | SCONOSCIUTO | vecchi indirizzi dei feed completi e corretti |
| KS-H04-FEED-DESIGN-1A | 25/11/2026 | AUDIT E PROGETTO | A |  |  | SCONOSCIUTO | docs |
| EXPORT-AMAZON-CLOSE-1A | 25/11/2026 | SOURCE | A | [#687](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/687) | b5efd182 | SCONOSCIUTO | pagina export_amazon chiusa |
| EXPORT-SQL-PARAMS-1A | 25/11/2026 | SOURCE | A | [#684](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/684) | b3745654 | SCONOSCIUTO | iniezione SQL in export.aspx |
| AUTH-ATTEMPT-LIMIT-1A | 24/11/2026 | SOURCE | A | [#683](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/683) | 189be7a3 | SCONOSCIUTO | limite ai tentativi sulla password |
| PAYPAL-EXPIRED-ORDER-RETRY-1A | 24/11/2026 | SOURCE | A | [#679](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/679) | 35c0dde3 | SCONOSCIUTO | ordine PayPal abbandonato sostituibile |
| DB-MYSQL-8-4-UPGRADE-1A | 24/11/2026 | NON AVVIATO |  |  |  | SCONOSCIUTO | documentato |
| CATALOG-DOWNLOAD-1D | 24/11/2026 | SOURCE | A | [#673](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/673) | c4e7c743 | SCONOSCIUTO | Excel rifinito, descrizione azienda in prima pagina |
| CATALOG-DOWNLOAD-1C | 24/11/2026 | SOURCE | A | [#671](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/671) | 8baaef41 | SCONOSCIUTO | Excel: prezzi corretti, filtri; data del nome |
| CATALOG-DOWNLOAD-FILENAME-1A | 24/11/2026 | SOURCE | A | [#669](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/669) | 46d11455 | SCONOSCIUTO | nome del file del listino |
| LEGACY-PROMO-PAGES-RETIRE-1A | 24/11/2026 | SOURCE | A | [#665](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/665) | c8d38732 | SCONOSCIUTO | pagine promo legacy ridotte a ponti |
| WISHLIST-PRICE-DISPLAY-1A | 23/11/2026 | SOURCE | A | [#664](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/664) | 6c6f4458 | SCONOSCIUTO | la pagina Preferiti mostra il prezzo |
| AUTH-PASSWORD-CHANGE-REVOKES-CODES-1A | 23/11/2026 | SOURCE | A | [#663](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/663) | 2e31f5fe | SCONOSCIUTO | il cambio password revoca i codici di reset |
| WISHLIST-MYSQL8-GROUPBY-1A | 23/11/2026 | SOURCE | A | [#661](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/661) | 55b4cfb4 | SCONOSCIUTO | la pagina Preferiti si apre con ONLY_FULL_GROUP_BY |
| AUTH-PRIVATE-PAGES-NO-STORE-1A | 23/11/2026 | SOURCE | A | [#659](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/659) | 99565646 | SCONOSCIUTO | le pagine private non restano nella cache del browser |
| AUTH-LOGIN-SESSION-RENEW-1A | 23/11/2026 | SOURCE | A | [#657](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/657) | 7ed616e6 | SCONOSCIUTO | sessione nuova dopo l'accesso con password |
| CHECKOUT-ERROR-PANEL-STICKY-1A | 23/11/2026 | SOURCE | A | [#655](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/655) | c9b615b9 | SCONOSCIUTO | l'avviso «Ordine non inviato» non resta dopo la correzione |
| CHECKOUT-COD-REFUSAL-MESSAGE-1A | 23/11/2026 | SOURCE | A | [#653](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/653) | cdf5096e | SCONOSCIUTO | messaggio dedicato: contrassegno non offerto dalla spedizione scelta |
| CHECKOUT-COD-CARRIER-SERVER-CHECK-1A | 22/11/2026 | SOURCE | A | [#651](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/651) | 85fe0210 | SCONOSCIUTO | il server rifiuta il contrassegno se il vettore non lo offre |
| CHECKOUT-PAYMENT-FALLBACK-ORDER-1A | 22/11/2026 | SOURCE | A | [#649](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/649) | c1f966d0 | SCONOSCIUTO | nessun ordine col contrassegno quando il vettore non lo offre |
| SESSION-TIMEOUT-REGISTRATION-1A | 22/11/2026 | SOURCE | A | [#647](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/647) | 6fe7f2f8 | SCONOSCIUTO | la pagina di registrazione / dati non accorcia piu la sessione a 10 minuti |
| REGISTRATION-TITLE-SIGNED-IN-1A | 22/11/2026 | SOURCE | A | [#645](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/645) | c2eeebef | SCONOSCIUTO | la pagina dei dati dice «I tuoi dati» a chi e collegato |
| A11Y-HEADING-LEVELS-1B | 22/11/2026 | SOURCE | A | [#643](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/643) | 07eefbd0 | SCONOSCIUTO | dieci pagine informative e di accesso con un titolo principale h1 |
| A11Y-HEADING-LEVELS-1A | 22/11/2026 | SOURCE | A | [#641](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/641) | 7bfea777 | SCONOSCIUTO | carrello e area cliente con un titolo principale h1 |
| HOME-MOBILE-MENU-1B | 22/11/2026 | SOURCE | A | [#639](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/639) | a0013b4b | SCONOSCIUTO | menu del telefono: voce senza sottolivelli come collegamento diretto, posizione corrente segnata |
| STYLE-PRICE-STATES-1C | 22/11/2026 | SOURCE | A | [#637](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/637) | 79be1e64 | SCONOSCIUTO | anteprima rapida: sconto mostrato come nella scheda da cui si apre |
| STYLE-PRICE-STATES-1B | 22/11/2026 | SOURCE | A | [#635](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/635) | 0c13f25b | SCONOSCIUTO | anteprima rapida e suggerimenti di ricerca: prezzo non più rosso per una classe generica |
| PAYMENT-LOGOS-1B | 22/11/2026 | SOURCE | A | [#633](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/633) | 64dcd329 | SCONOSCIUTO | scheda prodotto: tolta la fascia dei riquadri a testo fisso |
| PAYMENT-LOGOS-1A | 21/11/2026 | SOURCE | A | [#631](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/631) | fdd98858 | SCONOSCIUTO | piede di pagina: marchi dei pagamenti solo per i metodi davvero nominati |
| PDP-OFFER-BOX-1A | 21/11/2026 | SOURCE | A | [#629](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/629) | c420061e | SCONOSCIUTO | scheda prodotto: riquadro d'acquisto con risparmio e scadenza dell'offerta |
| PDP-LAYOUT-ORDER-1A | 21/11/2026 | SOURCE | A | [#627](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/627) | d913e725 | SCONOSCIUTO | scheda prodotto su telefono: sezioni lunghe a scomparsa |
| HOME-MOBILE-HEADER-1A | 21/11/2026 | SOURCE | A | [#625](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/625) | ed9a03b5 | SCONOSCIUTO | intestazione su telefono più bassa, senza togliere funzioni |
| HOME-MOBILE-MENU-1A | 21/11/2026 | SOURCE | A | [#623](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/623) | 36f33e1b | SCONOSCIUTO | menu su telefono più compatto e ordinato |
| STYLE-TYPE-TITLES-1A | 21/11/2026 | SOURCE | A | [#621](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/621) | 313536bc | SCONOSCIUTO | un carattere e una scala dei titoli su tutto il sito |
| STYLE-PRICE-STATES-1A | 21/11/2026 | SOURCE | A | [#619](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/619) | 02d2c388 | SCONOSCIUTO | il colore del prezzo dice lo stato commerciale, uguale su HOME, elenco e scheda prodotto |
| STYLE-BASELINE-1A | 21/11/2026 | SOURCE | A | [#617](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/617) | f8d0491c | SCONOSCIUTO | strumento: fotografia riproducibile dello stile del negozio |
| CHECKOUT-SEND-RESEAL-DIVERGENCE-1A | 20/11/2026 | SOURCE | A | [#615](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/615) | 21819c73 | SCONOSCIUTO | l'ordine non parte con condizioni diverse dalla conferma mostrata |
| CART-DRAFT-RESTORE-OVERRIDES-CARRIER-1A | 20/11/2026 | SOURCE | A | [#613](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/613) | e0bc49bf | SCONOSCIUTO | dopo la conferma il cliente può cambiare vettore e pagamento |
| CART-SUMMARY-AFTER-INVALID-DELIVERY-1A | 20/11/2026 | SOURCE | A | [#611](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/611) | 1d04071f | SCONOSCIUTO | riepilogo senza gli importi del vettore non più valido |
| CART-INSURANCE-UNCHECK-ORDER-1A | 20/11/2026 | SOURCE | A | [#609](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/609) | 9fd36912 | SCONOSCIUTO | nessun importo di assicurazione per un vettore che non la offre |
| STYLE-TENANT-ACCENT-1B | 20/11/2026 | SOURCE | A | [#607](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/607) | bef62787 | SCONOSCIUTO | accento della vetrina su carrello, area cliente e documenti |
| STYLE-TENANT-ACCENT-1A | 20/11/2026 | SOURCE | A | [#605](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/605) | 57e35296 | SCONOSCIUTO | un solo colore di accento per vetrina |
| CART-SHIPPING-NUMERIC-READ-1A | 20/11/2026 | SOURCE | A | [#603](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/603) | 7e79207c | SCONOSCIUTO | assicurazione e contrassegno del vettore letti come numeri |
| CART-RECENT-LAYOUT-1B | 20/11/2026 | SOURCE | A | [#601](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/601) | 8f556bf7 | SCONOSCIUTO | schede dei «Visti di recente» del carrello allineate |
| CART-RECENT-PRICE-1A | 20/11/2026 | SOURCE | A | [#599](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/599) | 71308236 | SCONOSCIUTO | prezzi giusti nei «Visti di recente» del carrello |
| PHOTO-HOME-HOVER-SHARP-1A | 20/11/2026 | SOURCE | A | [#597](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/597) | ab057c57 | SCONOSCIUTO | seconda immagine delle schede della HOME nitida |
| PRODUCT-PHOTOS-SYSTEM-1A | 20/11/2026 | DOCS | A |  |  | SCONOSCIUTO | foto dei prodotti piu nitide e belle: il sistema |
| PDP-BUNDLE-PRICE-GAP-1A | 20/11/2026 | SOURCE | A | [#594](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/594) | 97e78e39 | SCONOSCIUTO | prezzi separati in «Spesso acquistati insieme» |
| UX-STYLE-DIRECTION-1A | 19/11/2026 | DOCS | A |  |  | SCONOSCIUTO | linea di stile del negozio, decisa con ChatGPT |
| CATALOG-DEAL-PROGRESS-1B | 19/11/2026 | SOURCE | A | [#591](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/591) | c7b45f38 | SCONOSCIUTO | barra delle vendite nelle schede in offerta dell'elenco |
| CART-BOTTOM-BLANK-LINES-1A | 19/11/2026 | SOURCE | A | [#589](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/589) | 50d2b22b | SCONOSCIUTO | via le due righe vuote in fondo al carrello |
| HOME-DEAL-PROGRESS-1A | 19/11/2026 | SOURCE | A | [#583](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/583) | 003a3431 | SCONOSCIUTO | barra delle vendite e scheda compatta nelle occasioni della HOME |
| AUTH-RESET-ISSUE-LOCK-1C | 19/11/2026 | SOURCE | A | [#579](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/579) | 3e744168 | SCONOSCIUTO | emissione dei codici di recupero sotto blocco |
| AUTH-EMAIL-CHANGE-PASSWORD-1B | 19/11/2026 | SOURCE | A | [#573](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/573) | aa2d8f21 | SCONOSCIUTO | password attuale per cambiare l'e-mail di accesso |
| AUTH-CREDENTIALS-OLD-PASSWORD-1A | 19/11/2026 | SOURCE | A | [#571](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/571) | a3109e01 | SCONOSCIUTO | dati di accesso: mai la password verso il browser |
| AUTH-SESSION-EXPIRED-NOTICE-1A | 19/11/2026 | SOURCE | A | [#564](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/564) | 3340bc9a | SCONOSCIUTO | a sessione scaduta il cliente legge perche e torna dov'era |
| KS-GOV-WORKFLOW-2026-11-19 | 19/11/2026 | DOCS | A |  |  | SCONOSCIUTO | nuovo metodo di lavoro: la catena vale per ogni task |
| BANCASELLA-CALLBACK-AUTH-1A | 19/11/2026 | SOURCE | A | [#561](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/561) | c7fa96e1 | SCONOSCIUTO | la conferma di pagamento della carta prova chi parla e non torna indietro |
| PAYPAL-RETURN-NULL-QUERY-1A | 19/11/2026 | SOURCE | A | [#560](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/560) | 222d85a5 | SCONOSCIUTO | il ritorno da PayPal non cade piu |
| KS-DASHBOARD-ORDERS-1B | 18/11/2026 | SOURCE | A | [#554](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/554) | 92ffe4ae | SCONOSCIUTO | Dashboard a riquadri e «I miei ordini» corretto |
| KS-GOV-SOCIAL-CHANNELS-DESIGN-1A | 18/11/2026 | DOCS | A |  |  | SCONOSCIUTO | canali social: schermata del gestionale per Enzo, adeguamento del database, coda del PO |
| PDP-REVIEW-STARS-1A | 18/11/2026 | SOURCE | A | [#552](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/552) | 0cbaa155 | SCONOSCIUTO | recensioni della scheda: stelle invertite e diciture non vere |
| PDP-TOOLS-1A | 18/11/2026 | SOURCE | A | [#551](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/551) | 3e59d2ff | SCONOSCIUTO | strumenti della scheda prodotto e contatto WhatsApp del sito |
| PDP-SECTIONS-RESTYLE-1A | 18/11/2026 | SOURCE | A | [#549](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/549) | 233bfb1b | SCONOSCIUTO | scheda prodotto a sezioni con indice, informazioni a gruppi, offerte ridisegnate |
| KS-QA-BROWSER-1B | 18/11/2026 | SOURCE | A | [#547](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/547) | 641a345d | SCONOSCIUTO | carrello, uscita e nome «La tua Dashboard» dopo il giro di prova del PO |
| KS-QA-BROWSER-1A | 18/11/2026 | SOURCE | A | [#546](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/546) | 2ba9e43d | SCONOSCIUTO | giro di prova nel browser reale e correzione dei difetti trovati |
| ORDER-WEB-LATER-PAYMENT-1A | 18/11/2026 | SOURCE | A | [#545](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/545) | 4824a051 | SCONOSCIUTO | ordine del sito col pagamento non riuscito ripagabile da MyAccount |
| KS-MYACCOUNT-1B | 18/11/2026 | SOURCE | A | [#544](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/544) | 2358cb29 | SCONOSCIUTO | pannello account con le utilita e lista documenti a schede |
| KS-MYACCOUNT-1A | 17/11/2026 | SOURCE | A | [#543](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/543) | 3c7082d7 | SCONOSCIUTO | avanzamento e tracking dell'ordine nel dettaglio, stile Amazon |
| ORDER-REMOTE-PAYMENT-1A | 17/11/2026 | SOURCE | A | [#542](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/542) | a9a113f0 | SCONOSCIUTO | «Paga adesso» in MyAccount per ordini cambiati o creati dal gestionale |
| PAYPAL-RESUBMIT-WORDING-1A | 17/11/2026 | SOURCE | A |  |  | SCONOSCIUTO | testi veri nei messaggi del pay-first |
| PAYPAL-FAILED-PAYMENT-GUIDE-1A | 17/11/2026 | SOURCE | A | [#539](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/539) | 747bb768 | SCONOSCIUTO | guida visuale nel carrello dopo un pagamento PayPal pay-first non riuscito |
| PAYPAL-VOID-ON-STOCK-1A | 17/11/2026 | SOURCE | A |  |  | SCONOSCIUTO | pay-first: se la giacenza e finita dopo l'autorizzazione PayPal, l'autorizzazione si annulla subito |
| PAYPAL-CAPTURE-REPRESENTATION-1A | 17/11/2026 | SOURCE | A | [#533](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/533) | fe9340cf | SCONOSCIUTO | il percorso CAPTURE accetta la rappresentazione documentata da PayPal |
| PAYPAL-ATTEMPTS-TABLE-1A | 17/11/2026 | SOURCE + SQL in docs | A | [#531](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/531) | d1048933 | SCONOSCIUTO | P2 del pay-first: tabella dei tentativi di pagamento PayPal |
| PAYPAL-AUTHORIZE-CLIENT-1A | 16/11/2026 | SOURCE | A | [#528](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/528) | a4f9c994 | SCONOSCIUTO | P1 del pay-first: client PayPal per autorizzare, incassare l'autorizzazione e annullare |
| PAYPAL-PAY-FIRST-DESIGN-1A | 16/11/2026 | DOCS | A | [#527](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/527) | 9ec16f01 | SCONOSCIUTO | progetto «l'ordine si salva solo se il pagamento PayPal va a buon fine» e numero progressivo |
| PAYPAL-FAIL-DIAGNOSTICS-1A | 16/11/2026 | SOURCE | A | [#526](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/526) | bc1de08f | SCONOSCIUTO | ogni fallimento del percorso PayPal lascia il motivo nel registro |
| PAYPAL-FIRST-PAYMENT-RUNBOOK-1A | 16/11/2026 | DOCS | A | [#525](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/525) | 27e2a996 | SCONOSCIUTO | piano di pubblicazione e primo pagamento PayPal reale |
| PAYPAL-TINYINT-FLAGS-1A | 16/11/2026 | SOURCE | A | [#524](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/524) | 03836d11 | SCONOSCIUTO | PayPal torna offribile dal carrello: i flag tinyint(1) si leggono come numeri; totale al centesimo |
| KS-B02F-FOOTER-PAYPAL-1A | 16/11/2026 | SOURCE | A | [#523](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/523) | 20c4e946 | SCONOSCIUTO | PayPal nel piede solo dove il carrello lo offre; trovato un difetto che oggi nasconde PayPal ovunque |
| KS-B02E-FOOTER-CARDS-1A | 16/11/2026 | SOURCE | A | [#522](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/522) | 5e43d3e2 | SCONOSCIUTO | regola dei gateway nel piede; la carta si nomina solo se il pagamento funzionera davvero |
| KS-B02D-FOOTER-PAYMENTS-1A | 16/11/2026 | SOURCE | A | [#521](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/521) | 98932298 | SCONOSCIUTO | il piede dice i metodi di pagamento veri dell'azienda |
| KS-A04-GUIDE-CLS-1A | 16/11/2026 | SOURCE | A | [#520](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/520) | fd74ac33 | SCONOSCIUTO | la guida acquisti della HOME non sposta piu la pagina quando parte il JavaScript |
| KS-A04-HOME-BODY-CLASS-1A | 16/11/2026 | SOURCE | A | [#519](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/519) | 82b3e27d | SCONOSCIUTO | la HOME porta le sue classi nell'HTML servito |
| KS-GOV-AGENTS-ARCHIVE-3A | 16/11/2026 | DOCS | A | [#518](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/518) | b223e959 | SCONOSCIUTO | regola «Schema unico» in allegato |
| KS-GOV-AGENTS-ARCHIVE-2A | 16/11/2026 | DOCS | A | [#517](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/517) | bf22d7e2 | SCONOSCIUTO | sezione Coordinamento in allegato |
| KS-A04-FOOTER-TOUCH-44-1A | 16/11/2026 | SOURCE | A | [#516](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/516) | 70755165 | SCONOSCIUTO | area di tocco di 44 px nei titoli del piede |
| KS-GOV-AGENTS-ARCHIVE-1A | 16/11/2026 | DOCS | A | [#515](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/515) | a4bdf6d6 | SCONOSCIUTO | AGENTS.md alleggerito |
| KS-GOV-FLOW-CANONICAL-1A | 16/11/2026 | DOCS | A | [#514](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/514) | 18ceca1f | SCONOSCIUTO | flusso di lavoro unico |
| KS-A04-CONTACT-LINKS-1A | 16/11/2026 | SOURCE | A | [#513](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/513) | 13698d43 | SCONOSCIUTO | un solo validatore per i link tel: e mailto: |
| KS-A04-FOOTER-ACCORDION-KBD-1A | 16/11/2026 | SOURCE | A | [#512](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/512) | 3a615cf1 | SCONOSCIUTO | le sezioni del piede si aprono da tastiera e con lo screen reader |
| KS-B02C-CONTATTACI-HOST-1A | 15/11/2026 | SOURCE | A | [#511](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/511) | eaf66184 | SCONOSCIUTO | la pagina Contattaci legge l'azienda dall'host, non dalla sessione |
| KS-B02B-FOOTER-LEGAL-1A | 15/11/2026 | SOURCE | A | [#510](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/510) | 6c997217 | SCONOSCIUTO | il piede mostra ragione sociale, P.IVA e sedi vere dell'azienda dell'host |
| KS-B02A-FOOTER-TRUTH-1A | 15/11/2026 | SOURCE | A | [#509](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/509) | 0af867d2 | SCONOSCIUTO | il piede dice solo cio che e vero per l'azienda |
| KS-A04-NAV-ACTIVE-1A | 15/11/2026 | SOURCE | A | [#508](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/508) | 9d4bdc49 | SCONOSCIUTO | voce attiva del menu principale dalla pagina corrente |
| KS-A04-FOCUS-NOT-OBSCURED-1A | 15/11/2026 | SOURCE | A | [#507](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/507) | f417809f | SCONOSCIUTO | focus non coperto dalla barra di acquisto fissa |
| KS-GOV-METHOD-OPTIMIZE-1A | 15/11/2026 | DOCS + STRUMENTI | A | [#506](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/506) | a2983246 | SCONOSCIUTO | metodo ottimizzato: ruoli, livelli S/M/L, budget di tempo |
| KS-A04-FOCUS-FORCED-COLORS-1A | 15/11/2026 | SOURCE + PROVA SMOKE | A | [#505](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/505) | 0e84c52c | SCONOSCIUTO | focus da tastiera sempre visibile e colori forzati; seconda applicazione della catena a tre passaggi |
| KS-A04-PALETTE-AA-1A | 15/11/2026 | SOURCE + PROVA SMOKE | A | [#503](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/503) | db01d121 | SCONOSCIUTO | rosso di marca e grigi del tema a contrasto AA; prima applicazione della catena a tre passaggi |
| KS-GOV-REVIEW-CHAIN-3STEP-1A | 15/11/2026 | DOCS | A |  |  | SCONOSCIUTO | catena di revisione a tre passaggi: ChatGPT, Claude, CODE |
| KS-A04-CATALOG-GREY-AA-1A | 15/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | riquadro e grigio del testo delle card del catalogo |
| KS-A04-RETTIFICA-MAGAZZINO-1A | 15/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | ritiro di `rettificaMagazzino.aspx` |
| KS-A04-SEARCH-COMPLETE-1A | 15/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | ritiro della maschera «Ricerca Avanzata» |
| KS-A04-HOME-CARDS-1A | 15/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | card della HOME come quelle del catalogo |
| KS-A04-HOME-DEADCODE-C-1A | 14/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | codice morto parte c |
| KS-A04-HOME-PRICE-AUDIT-1A | 14/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | audit di prezzi e sconti della HOME, visibilita degli articoli, rotazione a ogni richiesta |
| KS-A04-HOME-VETRINA-2A | 14/11/2026 | SOURCE + MISURE SMOKE | A |  |  | SCONOSCIUTO | vetrina HOME su desktop e tablet |
| KS-A04-HOME-PERF-1A | 14/11/2026 | SOURCE + MISURE SMOKE | A |  |  | SCONOSCIUTO | meno viaggi al database e meno byte per la HOME |
| KS-A04-HOME-VETRINA-1A | 14/11/2026 | SOURCE + MISURE SMOKE | A |  |  | SCONOSCIUTO | HOME piu corta da telefono: rail orizzontali |
| KS-A04-HOME-DEADCODE-1A | 14/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | codice morto della HOME e file mai referenziati |
| KS-A04-SEARCH-PANEL-UX-1A | 14/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | pannello dei suggerimenti della ricerca in alto |
| KS-A04-HOME-IMG-ENCODE-1A | 14/11/2026 | SOURCE + PROVA | A |  |  | SCONOSCIUTO | URL immagine sicuri negli attributi HTML |
| KS-A04-SEARCH-SUGGEST-UNPRICED-1A | 14/11/2026 | SOURCE + PROVA LAB E SMOKE | A |  |  | SCONOSCIUTO | suggerimenti della ricerca morti sul catalogo reale |
| KS-A03-DEPARTMENT-FILTERS-AUDIT-1A | 14/11/2026 | AUDIT DEI DATI + DOCS | A |  |  | SCONOSCIUTO | filtri per reparto |
| KS-A03-FILTER-BUTTONS-1A | 14/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | pulsanti del pannello filtri mobile |
| KS-A03-PDP-BUYBAR-1A | 14/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | batch 1 bis: barra fissa di acquisto sulla scheda mobile |
| KS-A03-CARDS-1A | 14/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | batch 2: card prodotto del catalogo |
| KS-A03-DEPARTMENTS-NAV-1A | 14/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | batch 3, seconda parte: barra dei reparti e riquadri di reparto |
| KS-A03-CATALOG-NAV-1A | 14/11/2026 | SOURCE + PROVA SMOKE | A |  |  | SCONOSCIUTO | batch 3, prima parte: filtri del catalogo |
| KS-A03-PDP-HIERARCHY-1A | 14/11/2026 | SOURCE + PROVA LAB | A |  |  | SCONOSCIUTO | batch 1: scheda articolo |
| KS-GOV-LAB-ADMIN-RECOVERY-1A | 12/11/2026 | DOCS ONLY |  | [#445](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/445) | ec584155 | SCONOSCIUTO | LAB locale |

SCONOSCIUTO = la pubblicazione non era tracciata prima del 29/11/2026 (CONSEGNA SERVER SOSPESA; alcune copie manuali del PO sono citate nel Masterplan): NON significa «non pubblicato». Da ora la colonna si aggiorna a ogni pubblicazione. Un task spezzato ha una riga per ciascuna parte; piu PR per un task = la prima PR qui, le altre nella voce del Masterplan.

## 3. Voci storiche del Masterplan con un formato diverso

Sezioni precedenti al modello di voce attuale (checkpoint, decisioni PO, stati di area). Riga = numero di riga del Masterplan al 29/11/2026.

| Riga | Titolo della sezione | PR citata |
| --- | --- | --- |
| 244 | AUTH-ATTEMPT-LIMIT-1A e AUTH-EMAIL-UNIQUE-1A — 24/11/2026 — STUDIO (NON AVVIATI) |  |
| 306 | CATALOG-DOWNLOAD-1B (task B, Excel) — 24/11/2026 — SOURCE (listino in XLS) | #667 |
| 318 | CATALOG-DOWNLOAD-1A (task A, PDF) — 24/11/2026 — SOURCE (scarica listino e offerte dalla dashboard) | #666 |
| 890 | UX-COMPACT-SPACING-SITEWIDE-1B (seconda tranche) — 19/11/2026 — SOURCE (schede dei correlati, griglie HOME, pagine di servizio su telefono) | #587 |
| 902 | UX-COMPACT-SPACING-SITEWIDE-1A (prima tranche) — 19/11/2026 — SOURCE (schede prodotto compatte e controlli sugli spazi) | #585 |
| 938 | AUTH-RESET-EMAIL-RACE-1C (parte a) — 19/11/2026 — SOURCE (codici di recupero annullati al cambio dell'e-mail) | #576 |
| 974 | AUTH-STAY-SIGNED-IN-2B (fase 2) â€” 19/11/2026 â€” SOURCE (Â«Resta collegatoÂ»: casella, rientro, uscita, cambio password) | #568 |
| 985 | AUTH-STAY-SIGNED-IN-2A (fase 1) — 19/11/2026 — SOURCE (servizio e tabella di «Resta collegato», inerti) | #566 |
| 1029 | PAYMENT-PAY-FIRST-BY-FLAG-1A (T1) — 18/11/2026 — SOURCE (il flag del metodo decide: mai un ordine creato contro il flag) | #558 |
| 1040 | KS-CATALOG-COMPACT-1A + PDP-PRINT-A4-1A — 18/11/2026 — SOURCE (titoli senza sfondo rosso, schede compatte, stampa A4 della scheda) | #556 |
| 1195 | PAYPAL-PAY-FIRST-PAGES-1A (P3a1, P3a2, P3b) — 17/11/2026 — SOURCE (pay-first nel checkout: l'ordine nasce solo dopo l'autorizzazione PayPal) | #534 |
| 1788 | KS-A04-SEARCH-LATENCY-1A — 14/11/2026 — SOURCE + PROVA LAB E SMOKE (una sola query pesante per suggerimento) — CRITICAL |  |
| 1812 | KS-A04-HOME-AUDIT-1A — 14/11/2026 — AUDIT + PIANO (HOME «effetto wow» e ricerca in alto) — DOCS | #486 |
| 1978 | KS-A03-PDP-NAVIGATION-AUDIT-1A — 14/11/2026 — AUDIT E PROPOSTA + DOCS |  |
| 1989 | KS-C01-LAB-BROWSER-CART-CHECKOUT-1A — 14/11/2026 — LAB TEST + DOCS |  |
| 2002 | KS-ENV-LOCAL-IIS-RESUME-1A — 14/11/2026 — AMBIENTE DI TEST LOCALE, DECISIONI DEL PO + DOCS | #474 |
| 2013 | KS-STD-CHECKOUT-COMPARATOR-TRACKERS-1A — 14/11/2026 — SOURCE ONLY |  |
| 2026 | KS-STD-RUNTIME-TENANT-DOMAIN-1A — 14/11/2026 — SOURCE ONLY |  |
| 2041 | KS-GOV-ALIGN-PROGRAM-1A — 13/11/2026 — SOLO `taikun`, ALLINEAMENTO CON IL PROGRAMMA DI ENZO + DOCS |  |
| 2057 | KS-DB-ORDER-CHAIN-DEBUG-REHEARSAL-1A — 13/11/2026 — PROVA COMPLETA SULLA COPIA DEBUG (SQLYOG), RISPOSTE PER ENZO DAL CODICE, NOTA `LiquidazioniCompresso` + DOCS |  |
| 2071 | KS-DB-ORDER-CHAIN-SQLYOG-CANONICAL-1A — 13/11/2026 — PRIMA ESECUZIONE REALE (COPIA DEBUG DEL PO, SQLYOG): CORREZIONE DEL CONFRONTO DEL TESTO + DOCS |  |
| 2091 | KS-DB-ORDER-CHAIN-UNIVERSAL-1A — 13/11/2026 — CATENA UNIVERSALE ORDINI PER I DATABASE DEL PO (SOLO LAB, NESSUN DATABASE OPERATIVO TOCCATO) + DOCS |  |
| 2128 | KS-GOV-UNIVERSAL-STANDARD-1A — 13/11/2026 — REGOLA «SCHEMA UNICO, CODICE STANDARD E UNIVERSALE» + SCRIPT DI SOLA LETTURA STANDARD + DOCS |  |
| 2137 | KS-DB-ROLLOUT-DIAG-1A — 13/11/2026 — FASE 0: DIAGNOSI DEL DATABASE LOCALE DEL PO (SOLA LETTURA) + DOCS |  |
| 2158 | CI-PRIVATE-REPO-1A — 13/11/2026 — CI E REGOLE DEI RAMI + DOCS | #464 |
| 2184 | KS-GOV-GESTIONALE-CONSULT-1A — 13/11/2026 — CONSULTAZIONE (SOLA LETTURA) + DOCS | #462 |
| 2208 | WEB-TOTALS-CART-READ-1A — 13/11/2026 — SOURCE + PROVA LAB + DOCS | #460 |
| 2240 | KS-GOV-LAB-TOTALS-APPLY-1A — 12/11/2026 — CICLO ADMIN LAB + MIGRAZIONE DEL TOTALE APPLICATA + DOCS | #459 |
| 2269 | ORDER-TOTALS-DB-SOURCE-1A — 12/11/2026 — MIGRAZIONE DATABASE (SOURCE) + PROVA LAB + DOCS |  |
| 2300 | WEB-TOTALS-DB-AUTHORITATIVE-1A — 12/11/2026 — ANALISI (SOLA LETTURA) + DOCS |  |
| 2318 | KS-GOV-LAB-ROUND-APPLY-1A — 12/11/2026 — CICLO ADMIN LAB + MIGRAZIONE DI ARROTONDAMENTO APPLICATA + DOCS | #455 |
| 2346 | ORDER-ROUNDING-HALF-UP-1A — 12/11/2026 — MIGRAZIONE DATABASE (SOURCE) + PROVA LAB + DOCS | #453 |
| 2386 | ORDER-ROUNDING-HALF-UP-1A — 12/11/2026 — ANALISI (SOLA LETTURA) + DOCS |  |
| 2404 | KS-GOV-LAB-P0B-APPLY-1A — 12/11/2026 — CICLO ADMIN LAB + MIGRAZIONE APPLICATA + DOCS | #451 |
| 2434 | KS-C01-ORDER-NUMBER-OUT-P0B-1A — 12/11/2026 — MIGRAZIONE DATABASE (SOURCE) + PROVA LAB + DOCS | #450 |
| 2471 | KS-C01-LAB-ORDER-CONCURRENCY-1A — 12/11/2026 — LAB TEST + DOCS | #449 |
| 2508 | KS-C01-LAB-ORDER-SQL-MATRIX-1A — 12/11/2026 — LAB TEST + DOCS | #448 |
| 2550 | KS-GOV-LAB-SHOW-ROUTINE-1A — 12/11/2026 — LAB + DOCS | #447 |
| 2570 | KS-C01-LAB-CART-OWNER-INDEXES-1A — 12/11/2026 — LAB DDL + DOCS | #446 |
| 2618 | KS-GOV-LAB-STARTUP-1A — 12/11/2026 — DOCS ONLY | #444 |
| 2632 | KS-C02-ADDRESS-OWNER-TENANT-BARRIER-1A — 12/11/2026 — SOURCE ONLY | #443 |
| 2648 | KS-GOV-CHATGPT-REVIEW-LAB-DB-1A — 12/11/2026 — DOCS ONLY | #442 |
| 2660 | KS-C02-TRACK-ORDER-TENANT-SCOPE-1A — 12/11/2026 — SOURCE ONLY | #441 |
| 2674 | KS-C02-WISHLIST-HEADER-OWNER-KEY-1A — 12/11/2026 — SOURCE ONLY | #440 |
| 2688 | KS-GOV-AUTONOMOUS-CLAUDE-CODE-1A — 12/11/2026 — DOCS ONLY |  |
| 2696 | KS-T09-ENZO-MERCHANDISING-HANDOFF-1A — 11/11/2026 — candidato DOCS ONLY |  |
| 2702 | KS-T08-CATALOG-SORT-SIGNALS-1A — 11/11/2026 — candidato SOURCE ONLY |  |
| 2714 | KS-CATALOG-DEPARTMENTS-UX-1A — 11/11/2026 — candidato SOURCE ONLY |  |
| 2726 | KS-C01-REPLAY-OUTCOME-CLARITY-1A — 11/11/2026 — candidato SOURCE ONLY |  |
| 2736 | KS-C01-ORDER-RECOVERY-NAVIGATION-1A — 10/11/2026 — candidato SOURCE ONLY |  |
| 2744 | KS-A02-CATALOG-VARIANT-FACET-ALTERNATIVES-1A — 10/11/2026 — candidato SOURCE ONLY |  |
| 2760 | KS-A02-CATALOG-VARIANT-FILTER-AUTHORITY-1A — 10/11/2026 — candidato SOURCE ONLY |  |
| 2774 | KS-C01-G3-FINAL-CLOSEOUT-1A — checkpoint prevalente 09/11/2026 |  |
| 2799 | 2026-11-09 — KS-MOBILE-SEARCH-REACHABILITY-1A REV2 QA-CLOSURE — candidato SOURCE / nuove review richieste |  |
| 2825 | 2026-11-08 — KS-CATALOG-MOBILE-FILTER-BATCH-1A — PR DRAFT — review in corso — gate IIS aperto |  |
| 2838 | KS-CATALOG-SEARCH-CONTEXT-1A — 2026-11-08 |  |
| 2848 | KS-GOVERNANCE-DUAL-REVIEW-ALIGNMENT-1A — 2026-11-08 | #426 |
| 2858 | KS-C01 G6 — COMMERCIAL PROFILE CONSISTENCY, 2026-11-08 |  |
| 2872 | KS-C01-LISTINO-AUTHORITY-1A — 2026-11-07 |  |
| 2884 | KS-F01-SHOPPING-ASSISTANT-UX-1E — 2026-11-07 |  |
| 2896 | KS-F01-SHOPPING-ASSISTANT-UX-1D — 2026-11-07 |  |
| 2912 | DOCS-COORDINATION-CLAUDE-1A — 2026-11-07 |  |
| 2916 | F01-1C REV2 — continuita tassonomica, 2026-11-07 |  |
| 2924 | F01-1C REV1 QUALITY & NON-REGRESSION — 2026-11-06 |  |
| 2938 | Decisione PO permanente su permessi e deroga ACL — 2026-11-07 |  |
| 2944 | F01 CATALOG-DRIVEN ADVISOR 1C — 2026-11-06 |  |
| 2971 | SHOPPING-ASSISTANT-NEED-TO-CHOICE-1B — 2026-11-06 |  |
| 2987 | SHOPPING-ASSISTANT-DECISION-JOURNEY-1A — 2026-11-06 |  |
| 3005 | MOBILE-SHOPPING-CHECKOUT-EXCELLENCE-1A — 2026-11-06 |  |
| 3023 | CATALOG-PDP-SHOPPING-CONTINUITY-1A — 2026-11-06 |  |
| 3037 | HOME-ADAPTIVE-EXPERIENCE-COMPLETION-1B — 2026-11-06 |  |
| 3056 | HOME-DISCOVERY-WITH-INCOMING-ONLY-1A — 2026-11-06 |  |
| 3068 | ACCOUNT-ORDER-CONTINUITY-1A — 2026-11-05 |  |
| 3080 | HOME-ARRIVALS-CTA-CLARITY-1A — 2026-11-05 |  |
| 3086 | HOME-OFFERS-CATALOG-HANDOFF-1A — 2026-11-05 |  |
| 3096 | HOME-HERO-MOBILE-USABILITY-1A — 2026-11-05 |  |
| 3111 | HOME-DIRECT-CATEGORIES-PREMIUM-1A — 2026-11-05 |  |
| 3126 | STOREFRONT-CARD-LAYOUT-STABILITY-1A — 2026-11-05 |  |
| 3143 | KS-A02-CATALOG-RANGE-FACET-ALIAS-1A — 2026-11-04 |  |
| 3153 | COMMERCIAL-PROMOTION-VARIANT-QTY1-PARITY-1A — 2026-11-02 |  |
| 3167 | COMMERCIAL-PDP-VARIANT-PARITY-1A — 2026-11-01 |  |
| 3181 | COMMERCIAL-VARIANT-IDENTITY-INTEGRITY-1A — 2026-10-31 |  |
| 3197 | Decisione PO — ORDINE ROADMAP PO 2026-10-30 |  |
| 3205 | SHOPPING-ASSISTANT-CATALOG-HANDOFF-1A — 2026-10-30 |  |
| 3231 | HOME-CATEGORY-DIRECT-ACCESS-1A — 2026-10-30 |  |
| 3248 | HOME-NAVIGATION-REAL-ASSORTMENT-1A — 2026-10-30 |  |
| 3258 | CART-REV1-FINAL-CLOSEOUT-1A — 2026-10-30 |  |
| 3270 | CART-NATIVE-SINGLE-OUTCOME-RECOVERY-1A — 2026-10-28 |  |
| 3280 | CART-BUNDLE-FAILURE-CLASSIFICATION-1A — 2026-10-28 |  |
| 3290 | QUICKVIEW-MODAL-STACKING-CONTEXT-1A — FOCUS-REV1, 2026-10-28 |  |
| 3298 | DOCUMENT-HISTORY-CALENDAR-CONTROLS-1A — 2026-10-27 |  |
| 3308 | ORDER-VAT-ID-SEMANTICS-P1-1A — FIX-AND-TEST 2026-10-27 |  |
| 3340 | STOREFRONT-PRODUCT-IMAGE-SLOTS-1A — 2026-10-27 |  |
| 3380 | REGORDER-SQL8-COMPAT-1A — 2026-10-26 |  |
| 3510 | REGISTRATION-ORDER-LAB-RUNTIME-1A — 2026-10-26 |  |
| 3549 | KEEPSTORE-ISOLATED-REGORDER-LAB-1A — 2026-10-25 |  |
| 3603 | KEEPSTORE-TEST-EMAIL-ISOLATION-1A — 2026-10-25 |  |
| 3627 | Chiusura login e CART-RUNTIME-CONTINUITY-1A — 2026-10-25 |  |
| 3657 | LOGIN-IIS-COMPATIBILITY-GATE-1A — 2026-10-24 |  |
| 3700 | REGISTRATION-FORM-CONTINUITY-1A — 2026-10-24 |  |
| 3730 | ACCOUNT-PROFILE-TENANT-SCOPE-1A — 2026-10-24 |  |
| 3752 | LOGIN-POST-ORIGIN-GUARD-1A — 2026-10-24 |  |
| 3772 | CART-RECOMMENDATIONS-COMMERCIAL-1A — 2026-10-24 |  |
| 3798 | HOME-CATALOG-DISCOVERY-1A — 2026-10-23 |  |
| 3838 | CI-FOUNDATION-1A — 2026-10-23 |  |
| 3850 | MYACCOUNT-RECENT-ORDERS-TENANT-SCOPE-1A — 2026-10-23 |  |
| 3864 | Decisione PO prevalente — Coupon in standby, 2026-10-23 |  |
| 3870 | Evidenza operativa storica — registrazione coupon (stato superato) | #379 |
| 4678 | Archivio dei checkpoint e delle decisioni precedenti | #346 |
| 5754 | Contratto operativo Germano / ChatGPT / Codex |  |
| 6256 | 1. Metodo ChatGPT + Codex |  |
| 6312 | 2. Regola ONSUS per refactor UI |  |
| 6336 | 3. Stato Git storico — prevale il checkpoint 2026-10-01 |  |
| 6461 | 4. Roadmap sintetica |  |
| 6504 | 5. Stato PayPal |  |
| 6625 | 6. Stato Document Detail |  |
| 6662 | 7. Stato My Orders / documenti.aspx |  |
| 6780 | 8. Stato Account Dashboard / myaccount.aspx |  |
| 6825 | 9. Stato Account Profile / my-account-edit.aspx |  |
| 7009 | 10. Stato Account Address / my-account-address.aspx |  |
| 7090 | 11. Debito UI residuo sidebar inline account |  |
| 7302 | 12. Stato Login / Registrazione / Reminder |  |
| 7908 | 13. Prossimi step consigliati |  |
| 7959 | 14. Guardrail permanenti |  |
| 7971 | Chiusura CART-MOBILE-RESPONSIVE-UX-1A |  |
| 7981 | Chiusura CART-REMOVE-TRANSACTION-HARDENING-1A |  |
| 7986 | Regola permanente multi-database KeepStore |  |
| 7994 | Checkpoint MULTI-STOREFRONT-CART-ISOLATION-1A |  |
| 8013 | Checkpoint MULTI-STOREFRONT-ORDER-PROVENANCE-EMAIL-1A |  |
| 8042 | Checkpoint storico MULTIPROVIDER-TENANT-EMAIL-TRANSPORT-1A — stato locale 2026-09-21 |  |
