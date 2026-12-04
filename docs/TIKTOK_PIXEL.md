# TIKTOK_PIXEL - pixel di TikTok con il consenso per finalita (TIKTOK-PIXEL-1A)

Task `TIKTOK-PIXEL-1A` (04/12/2026). Stato: **SOURCE, nulla pubblicato, SPENTO di default.** Stesso meccanismo del pixel di Meta ([META_PIXEL_CONSENSO](META_PIXEL_CONSENSO.md)): questa guida dice soltanto cio che e diverso e cosa decide il PO prima di accenderlo. Il testo del banner e dell'informativa e una **bozza** da approvare (task `PRIVACY-TEXT-APPROVAL-1A`).

## Cosa fa
- **Finalita `t` nel consenso `v3`.** Le finalita sono ora `m` Meta, `s` sondaggio Google, `t` TikTok, `w` widget Google (in quest'ordine). Le scelte gia registrate restano valide per Meta e Google; quando TikTok si accende il banner ricompare una volta per chiedere la nuova finalita, con la casella spenta. TikTok e Meta si accettano e si rifiutano **ognuno per se**.
- **Pixel.** Sulle sole HOME, catalogo e scheda prodotto, solo con interruttore acceso, codice valido per l'azienda dell'host, consenso `t` accettato e risposta GET 200: lo snippet ufficiale con `ttq.load('<codice>')` e `ttq.page()`. Prima della scelta non si scarica nulla da TikTok (niente `holdConsent`). Mai `identify`, mai immagine `noscript`, mai nomi di prodotti.
- **ViewContent sulla scheda.** `ttq.track('ViewContent',{contents:[{content_id:'<id articolo>',quantity:1,price:<prezzo>}],content_type:'product',value:<prezzo>,currency:'EUR'})` con gli **stessi dati** dell'evento di Meta: id dell'articolo e prezzo pubblico lordo (visitatore anonimo, listino predefinito, un pezzo, mezzo centesimo verso l'alto). Prezzo non risolto = nessun evento.
- **Revoca.** Ogni volta che TikTok non e accettato scadono `_ttp`, `ttcsid`, `ttclid` e ogni `ttcsid_<codice>` ricevuto (anche di un codice vecchio), sull'host e sui domini padre; indipendente da Meta.
- **CSP.** Solo sulle pagine che emettono il pixel: `script-src` e `img-src` con `https://analytics.tiktok.com https://analytics-ipv6.tiktokw.us https://ads.tiktok.com` (`connect-src` era gia aperto). Nessun `frame-src` per gli schemi delle app (non serve in un browser normale).
- **Informativa.** Riga «TikTok: _ttp, ttcsid, ttcsid_*, ttclid» con lo stesso testo del banner e collegamento all'informativa di TikTok, solo se TikTok e acceso per l'azienda dell'host.
- **Codice per azienda.** Tabella dedicata `aziende_tiktok_pixel` (una riga per azienda), non una colonna in `aziende`: il gestionale salva `aziende` per posizione e una colonna nuova sposterebbe i valori. Lettura separata dalla query delle aziende, cache 10 minuti; tabella assente o errore = nessun codice per 60 secondi, sito integro.

## Come si accende (decide il PO, in quest'ordine)
1. **Testo.** Approvare banner e informativa (task `PRIVACY-TEXT-APPROVAL-1A`).
2. **Database (`taikun`, collegato come `ks_taikun`).** Eseguire dal [documento degli script](TIKTOK_PIXEL_DB_SCRIPTS.md) preflight, forward e verify; poi lo script `imposta` con l'id dell'azienda e il codice del pixel (lettere maiuscole e cifre, 16-32 caratteri). Gli altri database li allinea Enzo.
3. **Events Manager di TikTok.** Per il pixel spegnere **Automatic Advanced Matching** e **Enhanced Data Postback** (il codice non manda dati personali, ma il pannello puo raccoglierne da solo dai moduli della pagina, newsletter compresa).
4. **Clienti collegati.** Decidere se misurare anche i clienti che hanno fatto l'accesso (oggi si, come Meta).
5. **Interruttore.** Nel `web.config`, in `appSettings`: `<add key="KeepStore.TikTokPixel.Enabled" value="true" />` (assente o diverso da `true` = spento: nessuna finalita, nessun pixel). Togliere la riga riporta tutto spento.

**Alla prima accensione** (finestra privata, computer e cellulare): senza scelta nessuna richiesta verso `tiktok`; «Accetta tutti» = richiesta `events.js` e un evento `page` (sulla scheda anche `ViewContent`) senza violazioni della CSP nella console; «Solo tecnici» o TikTok spento in «Configura i cookie» = nessuna richiesta e cookie `_ttp`/`ttcsid*` scaduti; Meta continua a funzionare per conto suo.

## Limiti
- Provato sul LAB con un codice finto e la rete di TikTok bloccata: la coda `window.ttq` e giusta, ma l'arrivo degli eventi a TikTok e gli archivi del browser dell'SDK vero si vedono solo alla prima accensione.
- Il cookie `_ttp` di TikTok sul dominio `.tiktok.com` non si puo cancellare dal nostro sito.
- Un codice cambiato lascia valide le scelte; un ritorno alla versione precedente del sito rende non valide le scelte con `t` (il banner ricompare per tutti): si chiude in sicurezza.
- Fuori da questo task: evento `Purchase` (TIKTOK-PIXEL-1B), invio dal server (TIKTOK-EVENTS-API-1A), campo nella maschera aziende del gestionale (proposta per Enzo).

## Per Enzo (proposta, nessuna scrittura nel gestionale)
Nella maschera dell'azienda, scheda Marketing, un campo «Codice pixel TikTok» che legge e scrive la tabella `aziende_tiktok_pixel` (`AziendeId` int, chiave; `PixelId` varchar(32) ascii, NOT NULL, default vuoto, lettere maiuscole e cifre 16-32 o vuoto; `DataModifica` timestamp automatico). Vuoto = TikTok spento per quell'azienda. Non aggiungere colonne alla tabella `aziende`.
