# META_PIXEL_CONSENSO - consenso dei visitatori e pixel di Meta (primi due tagli)

Task `META-PIXEL-1A` (28/11/2026), primo taglio «1A», e `META-PIXEL-1B` (28/11/2026), evento `ViewContent` sulla scheda prodotto. Stato: **SOURCE, nulla pubblicato, SPENTO di default.** Questa guida dice cosa fa il codice, cosa decide il PO prima di accenderlo e cosa guardare alla prima accensione. Le regole italiane citate (Linee guida del Garante sui cookie, 10 giugno 2021) sono state lette da fonti secondarie il 28/11/2026: il testo legale e la cookie policy sono del PO.

## Cosa fa
- **Consenso.** Un cookie tecnico `__Host-KeepStoreConsent` (`v1:m1:<epoca>` accettato, `v1:m0:<epoca>` rifiutato; Secure, HttpOnly, SameSite=Lax, Path=/, 183 giorni) scritto SOLO dal server (`consent.aspx`). Il pixel non esce nemmeno nel codice della pagina senza un consenso valido. Cookie bloccati = il banner ricompare e il pixel non parte mai. Taikun.it e webaffare.it hanno scelte separate.
- **Banner.** Non modale, nessuna trappola del focus, «Rifiuta» e «Accetta» con lo stesso stile, X «Chiudi e rifiuta», collegamento all'informativa; sul cellulare e un foglio in basso (al massimo il 40% dell'altezza) sopra WhatsApp e la barra d'acquisto. Funziona anche senza JavaScript (modulo con POST). Non compare nel checkout, nei ritorni dai gateway e nelle pagine con segreti nell'indirizzo. «Gestisci cookie» nel footer lo riapre (serve JavaScript). Un rifiuto o la X fa scadere anche i cookie `_fbp` e `_fbc`.
- **Pixel.** `PageView` su HOME, catalogo e scheda prodotto (1A), piu `ViewContent` sulla sola scheda prodotto (1B), con l'ID `aziende.facebook_pixel_id` dell'azienda dell'host. Nessun dato personale: niente «accesso avanzato», niente raccolta automatica di pulsanti e campi (`autoConfig` falso prima di `init`: la newsletter e su ogni pagina), niente immagine `noscript` (manderebbe la visita senza consenso).
- **ViewContent (1B).** Sulla scheda prodotto, dopo `PageView` e nello stesso snippet: `fbq('track','ViewContent',{content_ids:['<id articolo>'],content_type:'product',value:<prezzo>,currency:'EUR'})`. L'id e quello dell'**articolo** (come nel feed), anche se la scheda mostra una variante. Il prezzo e il **prezzo pubblico lordo** (visitatore anonimo, listino predefinito dell'azienda, un pezzo), uguale a quello del markup per i motori di ricerca: mai il prezzo del rivenditore o del listino dell'account, anche se il visitatore e collegato. Il prezzo e arrotondato al centesimo (mezzo centesimo verso l'alto) e deve restare sopra zero e sotto un milione; se il prezzo pubblico non si risolve, **non parte nessun evento** (nemmeno col solo id). Nessun nome, descrizione o dato personale. La pagina deposita i dati una sola volta, subito dopo il markup per i motori di ricerca; il master li emette solo con consenso, interruttore, ID e risposta GET 200.
- **Sicurezza.** La CSP si compone in un solo punto: `script-src +https://connect.facebook.net` e `img-src +https://www.facebook.com` solo sulle pagine che emettono il pixel (misurato in un browser vero), insieme a quelle di Google se presenti. Le pagine con segreti nell'indirizzo (`resetpassword`, `ordine`, `bancasella`, `paypal*`, `login`, `documentidettaglio`) mandano `Referrer-Policy: strict-origin` (senza, il referrer interno e l'indirizzo intero e il pixel lo manderebbe a Meta nel campo `rl`; NON `no-referrer`: un modulo inviato da quella pagina partirebbe con `Origin: null` e il login e il banner lo rifiuterebbero).

## Come si accende (decide il PO)
Nel `web.config`, in `appSettings`: `<add key="KeepStore.MetaPixel.Enabled" value="true" />` (assente o diverso da `true` = spento: nessun banner, nessun pixel, nessun link nel footer, `consent.aspx` risponde 404). Vale per tutta l'applicazione IIS. Serve un ID pixel valido (10-17 cifre) nell'azienda dell'host.

**Prima di accenderlo:**
1. **Informativa privacy e cookie policy**: `privacy.aspx` deve dire che, con il consenso, il pixel di Meta misura le visite e mostra annunci, cosa viene inviato (indirizzo delle pagine di HOME, catalogo e scheda, anche la ricerca; identificativi dei cookie `_fbp` e `_fbc`), per quanto tempo (la scelta vale 183 giorni), il fornitore (Meta, con trasferimento fuori dall'UE) e come cambiare idea (`Gestisci cookie`). Il testo e del PO.
2. **Events Manager di Meta**: spegnere la corrispondenza automatica avanzata (e la raccolta automatica di eventi) per il pixel; il codice non la usa ma il pannello puo avere regole proprie.
3. Se il sito mostra anche il widget o il sondaggio di Google, vedi i limiti sotto.

**Alla prima accensione** (su HOME, catalogo e scheda, da computer e cellulare, in una finestra privata):
- senza scelta il banner c'e e nelle richieste di rete **non** compare nulla verso `facebook.com` o `facebook.net`;
- «Rifiuta» (e la X): il banner sparisce, nessuna richiesta a Meta, nessun cookie `_fbp`;
- «Accetta»: dopo il ricaricamento parte una richiesta `PageView` con l'ID del pixel, la console non mostra violazioni della CSP;
- «Gestisci cookie» riapre il banner; cambiare scelta funziona;
- il banner non copre WhatsApp, il minicarrello, la barra d'acquisto sul cellulare;
- se qualcosa va storto: togliere la riga di `web.config` (torna tutto spento).

## Limiti e cose da sapere
- **Nessuna prova su un pixel vero.** Il codice e provato con test e con una pagina di prova nel browser (banner su computer e cellulare, tastiera, riapertura); `PageView` verso Meta e stato misurato solo con un ID finto. Il banner non e stato visto da un cliente reale.
- **Una revoca non ferma le altre schede**: restano attive fino alla navigazione.
- **Il widget e il sondaggio di Google non sono legati a questo consenso** (task `1D`): il sondaggio carica `apis.google.com` sulla ricevuta senza interruttore e il widget (spento) non chiede consenso. Anche `Coupon.master` stampa uno script preso dal database (`statistiche_visite`).
- **Il vecchio pixel** di `ordine.aspx` e `aggiungi.aspx` (campagne per prodotto, `ks_fb_pixel*`, tutte scadute nel 2020 sul LAB) non e toccato: la CSP lo blocca. Mette nome, e-mail, telefono e indirizzo in chiaro nella pagina e, nel flusso Banca Sella, partirebbe prima del pagamento: va tolto con `Purchase` (task `1C`). `aggiungi.aspx` e codice morto (risponde 405 a ogni GET).
- **Come si conta `ViewContent`:** una volta per ogni caricamento della scheda (GET 200). Ricaricare la pagina, o rivedere la stessa scheda dopo `?cartfeedback=` o un cambio di variante che ricarica la pagina, conta di nuovo; tornare indietro con la cache di navigazione (BFCache) non lo rimanda. Meta non vede le visite senza consenso. Il prezzo e quello della variante mostrata (l'offerta piu bassa), mentre il feed prende la variante con il codice piu basso e puo usare un altro listino o un prezzo senza IVA: id e prezzo possono non coincidere con il catalogo di Meta finche non si decide il catalogo.
- **Non ci sono ancora** `Purchase` e `InitiateCheckout` (1C), `AddToCart`, Conversions API (serve un token per azienda: e un segreto, standard dei segreti) e il catalogo di Meta (e un esempio di feed).
- `rl` e `dl` portano a Meta l'indirizzo delle pagine consentite; per HOME, catalogo e scheda e l'indirizzo pubblico della pagina.
- **Referrer ridotto all'origine** dalle pagine elencate: i link da `login.aspx` verso `registrazione.aspx` e `remind.aspx` non portano piu l'indirizzo intero, quindi la scelta del master `Coupon.master` (che guarda se il referrer contiene «coupon», funzioni in STANDBY) puo cambiare: da verificare se si riattivano i coupon. I ritorni dai gateway non sono toccati.
- **Origin dietro un proxy che termina il TLS:** `consent.aspx` confronta l'Origin con lo schema e la porta della richiesta; se il sito sta dietro un proxy che passa HTTP al sito (schema diverso da quello del browser) il banner non si chiude mai, come il login.
- `webaffare.it` risponde senza CSP dal modulo: il banner non compare dove manca la CSP (e il pixel non parte).

CONSEGNA SERVER SOSPESA.
