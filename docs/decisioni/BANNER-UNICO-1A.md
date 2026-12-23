# Decisione BANNER-UNICO-1A — una sola gestione banner e posizioni banner sul sito

Progetto, livello L. ChatGPT GPT-6.3 Astra xhigh, revisore Opus 5.5 xhigh, esecutore Fable 5.2. Data: 21/12/2026.
**Versione rivista**, scelta dal PO il 21/12/2026 dopo la bozza grafica (revisione Opus della sola parte cambiata, nessun punto bloccante).
Questo file è il **contratto comune** fra sito, database e gestionale. Il dettaglio delle revisioni sta in `.ai-review/BANNER-UNICO-1A/` (locale).

## Richiesta del PO
Una sola maschera del gestionale (`frmBannerV2`, tabella `bannerv2`) per banner e slide; posizioni banner sul sito, una nel carrello, scelte sugli studi attuali. I dati vecchi di banner e slideshow non vanno salvati («posso fare tutto da zero»); vanno gestite azienda 1 e azienda 2. Versione rivista: meno posizioni, testo vero scritto dal sito, carrello come messaggio di servizio, conteggio dei click.

## 1. Posizioni
| `Posizione` | Nome | Dove | Immagine | Testo | Mostrati |
|---|---|---|---|---|---|
| 3 | Slide HOME | carosello in alto (esiste già) | 1200x560, facoltativa: senza immagine caricata il sito mostra `banner-predefinito-1200x560.jpg` | accanto all'immagine, sotto su telefono | tutti quelli visibili, nell'ordine (limite 24); oltre 5 la maschera avvisa |
| 4 | HOME coppia | sezione propria sotto lo slide, due riquadri affiancati; su telefono uno sotto l'altro | 600x300, facoltativa: senza immagine caricata il sito mostra `banner-predefinito-600x300.jpg` | sotto l'immagine | i primi 2 |
| 5 | HOME fascia | **riservata e spenta**: la maschera non la offre, il sito non la legge | - | - | - |
| 6 | Carrello | fascia in fondo al primo passo, dopo i pulsanti, e a carrello vuoto; mai in spedizione, pagamento e conferma | 320x160, facoltativa | accanto all'immagine | il primo |

- Il testo sta accanto o sotto l'immagine, **mai sopra** (regola già provata: HOME-REDESIGN-2A, HOME-SIDE-BANNERS-1A).
- Titolo = `Descrizione` (com'è oggi, è anche il testo alternativo dell'immagine); `Sottotitolo` e `TestoPulsante` sono facoltativi: vuoti = nessun sottotitolo e pulsante col testo calcolato dal collegamento, come oggi. Senza collegamento non c'è pulsante.
- La posizione 4 compare anche quando non ci sono slide (sotto l'introduzione). Un banner di posizione 4 non diventa mai una slide.
- Posizione 6: messaggio di servizio (promozione in corso, accessori, assistenza). Nel testo non si scrivono soglie di spedizione gratuita: quella regola la calcola il database.
- I codici 1 e 2 non si riusano. Nessun banner in catalogo, scheda prodotto e checkout (Baymard 2014-2026, NN/g 2026).
- Ogni riga vale per una sola azienda (`AziendeId`): il sito legge solo quelle dell'azienda risolta per la richiesta.

## 2. Database (task `BANNER-UNICO-DB-1A`)
Script unico, solo su `taikun` come `ks_taikun`, eseguito dal PO; gli altri database li allinea Enzo.

Colonne nuove di `bannerv2`, in fondo alla tabella:
| Nome | Tipo | NULL | Predefinito | Significato |
|---|---|---|---|---|
| `Abilitato` | tinyint(1) | no | 1 | 0 = il banner non si mostra |
| `DataInizio` | date | sì | NULL | primo giorno di pubblicazione; NULL = da subito |
| `DataFine` | date | sì | NULL | ultimo giorno compreso; NULL = senza scadenza |
| `ImmagineMobile` | varchar(300) utf8mb4 | sì | NULL | riservata alla posizione 5: oggi resta vuota e fuori dalla maschera |
| `Sottotitolo` | varchar(300) utf8mb4 | sì | NULL | testo sotto il titolo |
| `TestoPulsante` | varchar(60) utf8mb4 | sì | NULL | testo del pulsante; NULL = testo calcolato dal sito |

Le tre colonne di testo sono `utf8mb4` con collation `utf8mb4_0900_ai_ci`, come `Descrizione` (correzione `BANNER-UNICO-DB-1B` del 21/12/2026: la prima versione le creava in `latin1` e un simbolo o un'emoji faceva fallire il salvataggio); anche i parametri di testo di `NewBannerSito` e `ModBannerSito` sono dichiarati `utf8mb4`. Ogni futura colonna di testo di `bannerv2` va dichiarata con set di caratteri e collation.

Vista `vbannersito` (una sola regola per sito e gestionale; date sul giorno del server del database, `CURDATE()`):
- colonne: quelle di `bannerv2` tranne `Html` e `Coupon`, con `Ordinamento` NULL = 0, più `Stato` e `Visibile`;
- `Stato`, in ordine di precedenza: `disabilitato` (`Abilitato=0`), `scaduto` (`DataFine` passata, oppure `DataFine` prima di `DataInizio`), `programmato` (`DataInizio` futura), `attivo`; `Visibile` = 1 solo se `attivo`;
- ordine di lettura: `Ordinamento`, poi `ID` decrescente.

Routine dei banner:
- `NewbannerV2`, `ModbannerV2`, `DelbannerV2`: non si toccano (decisione di `BANNER-UNICO-DB-1A`). `NewbannerV2` restituisce l'ultimo id della tabella `banner` invece dell'id inserito, ma la maschera di oggi non usa quel valore (`frmBannerV2.vb:262-283`) e ricrearla ne cambierebbe proprietario e `sql_mode`. Negli altri database si copiano, non si rigenerano dalle colonne: devono restare a 9 parametri.
- Nuove `NewBannerSito` e `ModBannerSito`, parametri in quest'ordine, fisso dal primo rilascio (il gestionale li lega per posizione): `parAziendeId`, `parPosizione`, `parOrdinamento`, `parDescrizione`, `parImmagine`, `parLink`, `parTarget`, `parAbilitato`, `parDataInizio`, `parDataFine`, `parImmagineMobile`, `parSottotitolo`, `parTestoPulsante`, [`parId` solo in `Mod`], OUT `parRetVal` per ultimo. Tipi come le routine di oggi (`double` per i numeri, `varchar`, `date` con NULL, OUT `int`). Non toccano `Html` e `Coupon`. `ModBannerSito` ha la forma di `ModbannerV2` (l'UPDATE è l'ultima istruzione che tocca righe) e, se la modifica cambia l'azienda del banner, ne azzera i click. `NewBannerSito` restituisce l'id inserito. Le routine nuove hanno `sql_mode` stretta: un testo oltre la lunghezza o una data non valida danno errore, quindi una data vuota si passa come NULL, mai come stringa vuota.
- Lo script scrive le righe delle due routine in `sysparametristored`, col formato di `AggiornaDb` (che al primo avvio registra da solo anche `BannerSitoClick`). Dopo lo script il gestionale va riavviato. Script e prova: [docs/BANNER_UNICO_DB_SCRIPTS.md](../BANNER_UNICO_DB_SCRIPTS.md), `Tools/Test-BannerUnicoDb.ps1`.

Click:
- tabella `bannerv2_click`: `BannerId` int, `Giorno` date, `Click` int predefinito 0; chiave primaria (`BannerId`, `Giorno`). Nessun indirizzo, cookie o identificativo.
- routine `BannerSitoClick(parId, parAziendeId)`: una sola istruzione `INSERT ... SELECT` da `vbannersito` (banner dell'azienda e `Visibile=1`) `ON DUPLICATE KEY UPDATE Click = Click + 1`;
- vista `vbannersitoclick` (`BannerId`, `Click7`, `Click30`, `ClickTotale`), che parte da `bannerv2` (`LEFT JOIN` sui click): un banner senza click ha 0 e i click di un banner cancellato non compaiono; la legge solo la maschera.

Non si toccano e non si cancellano: `banner`, `slideshows`, `slideshows_parts`, `slideshow_new`, `pubblicita`, `pubblicitav2`, `pubblicita_aziende`, `pubblicita_click`. Il sito smette di leggere `slideshows`.

Gate prima dell'esecuzione su `taikun`: prova dello script sul LAB e banco del gestionale sul LAB con la maschera di oggi sullo schema esteso (nuovo, modifica, elimina, righe di posizione 4 e 6).

## 3. Sito
- `SITE-BANNER-SLOTS-1A` (FATTO il 21/12/2026, PR 967): lettura unica da `vbannersito` (`Visibile=1`, azienda risolta, posizioni ammesse 3, 4, 6, al massimo 60 righe per posizione) in `App_Code/StorefrontBannerSlots.vb`; HOME posizioni 3 e 4. Tre esiti: righe; vista assente (errore MySQL 1146, database non ancora allineato): la HOME legge le slide da `bannerv2` con la query di prima e non mostra i riquadri; ogni altro errore (1142 e 1356 compresi): nessun banner. `Sottotitolo` sta sotto il titolo, `TestoPulsante` vince sul testo calcolato dal collegamento (senza collegamento non c'è pulsante). I limiti (24 slide, 2 riquadri) si applicano dopo lo scarto dei banner senza file. Chiuso il `</style>` mancante di `Default.aspx`. Prova: `Tools/Test-HomeBannerSlots.ps1`. Prerequisito di pubblicazione su un database allineato: `SELECT` su `vbannersito` per l'account del sito.
- `SITE-BANNER-DEFAULT-IMAGE-1A` (FATTO il 21/12/2026, PR 968, richiesta del PO «Se l'immagine banner non è caricato, predisponi un'immagine di default»): un banner visibile di posizione 3 o 4 con `Immagine` vuota o NULL, oppure con il file assente nella cartella `banner/` del sito, esce con l'immagine predefinita della posizione (`/Public/assets/images/banner/banner-predefinito-1200x560.jpg`, `banner-predefinito-600x300.jpg`, versionate; ogni sito può sostituirle con le proprie). Se manca anche quel file il banner si salta. Vale solo con la lettura dalla vista: con la vista assente resta la lettura di prima. Le slide con la predefinita non si tolgono come doppioni; due slide con lo stesso file vero ne mostrano una. Un nome con caratteri non ammessi nei percorsi vale come file che manca. Nessuna predefinita nel carrello (posizione 6). **Prima di pubblicare:** i banner vecchi visibili il cui file non è sul server uscirebbero con l'immagine neutra (misura sul sito pubblicato, 21/12/2026: per l'azienda 1 un solo file presente fra quelli provati); vanno disabilitati o cancellati.
- `SITE-BANNER-SLIDESHOW-RETIRE-1A` (in coda): il sito smette di leggere `slideshows` (banner laterali accanto alla slide, promozione del primo laterale a slide, modo `full`), con la riscrittura delle prove che li nominano (`Test-HomeSideBanners`, `Test-HomeDeadCode`, `Test-StorefrontPricingAccountIsolation`, `Test-HomeHeroRotation` S02 e S06, `Test-HomeBannerTarget` S08). Sul LAB (copia di taikun del 07/12/2026) nessun laterale è attivo per le due aziende: il ritiro non cambia nulla di visibile.
- `SITE-BANNER-CART-1A` (FATTO il 23/12/2026): posizione 6, solo testo, immagine facoltativa e collegamento; nessun comando né postback. Il lettore non scarta le righe senza immagine. `App_Code/StorefrontCartBanner.vb` disegna il primo banner visibile; `carrello.aspx.vb` lo lega in fondo a `Page_PreRenderComplete` (passo e stato del carrello definitivi), solo al primo passo e a carrello vuoto, mai con il carrello non consultabile. Immagine solo dalla cartella `banner/`; link vuoto o non sicuro = nessun pulsante. Prova: `Tools/Test-SiteBannerCart.ps1`.
- `SITE-BANNER-CLICK-1A` (FATTO il 23/12/2026; ascoltatore su `document`, regole pure in `App_Code/StorefrontBannerClickPolicy.vb`, prova `Tools/Test-SiteBannerClick.ps1`): gestore `banner-click.ashx`, solo POST da `navigator.sendBeacon` su `click` e `auxclick` (agganciato al contenitore: il carosello gira in ciclo); il collegamento resta un `href` normale. Sessione in sola lettura, azienda risolta dall'host e uguale a quella della sessione, controllo di `Sec-Fetch-Site` e `Origin`, risposta 204, doppioni scartati in memoria (sessione e banner, 30 minuti, capienza limitata), errori nel registro senza dati sensibili e mai mostrati al cliente.
- Per tutte: copia leggera `light/<impronta>.jpg`, larghezza e altezza dichiarate, `loading="lazy"` sotto la piega, `Target` rispettato (`_blank` esterno, `_parent` interno, `_self` nessun link).
- Fuori dal progetto: visualizzazioni, pubblico per listino, condizioni sul totale del carrello, HTML libero.

## 4. Gestionale (task `GESTIONALE-BANNER-UNICO-1A`, sessione del gestionale)
Una sola maschera `frmBannerV2`:
- griglia letta da `vbannersito`, per azienda e posizione, con `Stato` (dal database, non ricalcolato), anteprima e click a 7 e 30 giorni da `vbannersitoclick`; filtro per azienda;
- posizione scelta fra 3, 4, 6 con nome e misura; al caricamento controllo del rapporto dell'immagine con avviso;
- campi: Azienda, Posizione, Ordinamento, Abilitato, DataInizio, DataFine, Immagine (facoltativa: senza immagine, nelle posizioni 3 e 4 il sito mostra la predefinita e la maschera lo dice; i nomi `banner-predefinito-*` sono riservati e la maschera li rifiuta, come i nomi che iniziano con `http`), Descrizione = titolo (obbligatoria), Sottotitolo, TestoPulsante (al massimo 30 caratteri), Link e tipo di link;
- «Duplica» anche verso l'altra azienda;
- avvisi: banner visibili oltre quelli mostrati dal sito (5 consigliati per la 3; 2; 1); niente soglie di spedizione nel testo della posizione 6; i click sono un minimo indicativo e nel carosello la prima slide parte avvantaggiata;
- copia leggera dell'immagine (`CopiaLeggera.vb`, KeepStoreRepo#15);
- salvataggio con `NewBannerSito` e `ModBannerSito` (`parImmagineMobile` sempre NULL);
- escono dalla maschera: campo Html e «Test html», pannelli del vecchio layout, scheda Pubblicità. Le voci di menu `frmSlideShow` e `frmBanner` (righe di `sysmenuitems`, filtrate per nome della maschera) si tolgono con uno script dati all'ultimo passo. Codice, colonne e tabelle restano.

## 5. Ordine
1. Database sul LAB, banco del gestionale, poi `taikun`.
2. Sito pubblicato (azienda 1 e azienda 2).
3. Maschera nuova rilasciata e script del menu.

Sviluppo di sito e maschera in parallelo dopo il punto 1. Un sito non aggiornato ignora `Abilitato`, le date e i testi nuovi: per questo la maschera si rilascia dopo il sito.

## 6. Limiti
- La firma delle routine nelle installazioni dei clienti non è verificabile da qui.
- Il permesso `EXECUTE` dell'account del sito su `BannerSitoClick` si verifica alla pubblicazione: se manca, il sito funziona e l'errore resta nel registro.
- I click sono un minimo indicativo (bloccatori, pressione lunga su telefono) e senza visualizzazioni non danno una percentuale.
- La frase dell'informativa sul conteggio aggregato dei click la decide il PO; nel codice non serve un consenso nuovo (nessun cookie né identificativo).
