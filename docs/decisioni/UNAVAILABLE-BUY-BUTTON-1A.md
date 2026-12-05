# Decisione UNAVAILABLE-BUY-BUTTON-1A (05/12/2026)

Livello L (pulsante del carrello nella scheda), ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5. Base 4b569cd3. Misure: `01-misure.txt` (12229 «Non disponibile», «Acquista» attivo, barra visibile a 390, rifiuto `not-added`), `02-parita.txt`.

| Punto | Esito | Prova |
| --- | --- | --- |
| Parita giacenza scheda/carrello (ChatGPT e Opus BLOCCANTE) | ACCOLTO, misurato | `02-parita.txt`: 4621 identita del LAB (copia di taikun), 0 differenze in entrambe le direzioni, 0 netti frazionari, Giacenza/Impegnata uguali in tutti i listini; TCid NULL (306) senza riga di giacenza = non disponibili da entrambe le parti. Limite: il LAB non ha varianti positive |
| Riduzione con `cart-set` e netto 0 (ChatGPT BLOCCANTE, Opus CONSIGLIATO) | ACCOLTO come decisione | una riduzione non rende l'articolo ordinabile (`OrderInventoryAvailabilityService.vb:200` rifiuta al checkout); si modifica dal carrello: «Vai al carrello» e il carrello laterale restano |
| Soglia: netto < 1, non solo `IsAvailable` (Opus c5) | ACCOLTO | la quantita del browser e intera >= 1 (`keepstore-product.js:37`); 0 casi frazionari misurati |
| Nome accessibile (entrambi) | ACCOLTO | pulsante senza `aria-label`/`title`: il nome e il testo visibile «Non disponibile» |
| Aspetto ancora attivo (entrambi) | ACCOLTO | nuovo `ks-pdp-unavailable.css` (nessun hover, `cursor:not-allowed`, senza `text-white`); `product-ui.css` non si tocca (9 test ne fissano la versione) |
| Pulsanti − e + (Opus c1) | ACCOLTO | nello stato non disponibile niente `data-ks-qty` (i gestori `product-ui.js:26-27` e `keepstore-product.js:44` non scattano) e `disabled`; campo `txtQty.Enabled` assegnato a ogni richiesta in `Page_PreRender` |
| `js-ks-cart-context`, `form`, `name`, `value` (Opus OPZIONALE, ChatGPT) | ACCOLTO | ramo separato: `type="button"`, nessun attributo d'invio, `id` invariato (la barra si nasconde da sola, `ks-pdp-buybar.js:38-40`) |
| «In arrivo» | ACCOLTO (Opus) | pulsante «Non disponibile», la riga di stato dice gia «In arrivo»: nessuna promessa di preordine |
| Postback neutro senza modello | ACCETTATO | ricade nel pulsante di oggi, il server rifiuta comunque; variante = redirect GET, recensione richiama `LoadPage` |
| Analytics AddToCart | SCARTATO | nessun evento AddToCart nel codice (Opus, `KeepStoreMetaPixel.vb`, `KeepStoreTikTokPixel.vb`) |
| Avviso non sempre presente, pagina vecchia, catalogo e HOME | RIMANDATO | fuori riga del registro; il catalogo resta un task a parte |

Piano: `articolo.aspx` (due rami del pulsante, attributi di − e +, link CSS), `articolo.aspx.vb` (`PdpBuyUnavailable`, `PdpQtyButtonAttributes`, `Page_PreRender`), nuovo `Public/assets/keepstore/css/ks-pdp-unavailable.css`.
Manifest: i tre file, `Tools/Test-PdpUnavailableBuyButton.ps1` (nuovo), registro, Masterplan, `docs/decisioni/UNAVAILABLE-BUY-BUTTON-1A.md`.
Oracolo: sorgente + LAB (390 e 1280). 12229: pulsante disabilitato `type=button` senza `form`/`name`, nome accessibile «Non disponibile», clic vero senza navigazione, quantita disabilitata, clic vero sull'icona di + senza cambio, barra assente a 390, sfondo invariato al passaggio del mouse; con `cartfeedback=not-added` messaggio e pulsante disabilitato insieme. 13473: «Acquista» attivo e aggiunta riuscita.
Mutazioni: M01 condizione invertita, M02 `form` nel ramo disabilitato, M03 `data-ks-qty` rimasto, M04 `txtQty.Enabled` non assegnato, M05 soglia `IsAvailable` al posto di netto < 1, M06 modello assente trattato come non disponibile.
Successo: test nuovo verde (rosso prima), correlati senza fallimenti nuovi, CI e precompilazione verdi. Limiti: LAB azienda 1, nessuna variante positiva, nessun lettore di schermo vero.

## Esito

A, SOURCE (05/12/2026). `Tools/Test-PdpUnavailableBuyButton.ps1` rosso sul codice di prima (16 fallimenti, l'articolo disponibile gia verde), verde dopo: 9 controlli di sorgente con 6 mutanti, 23 nel LAB a 1280 e 390. Aspetto controllato con uno screenshot a 390 (pulsante grigio, quantita attenuata, «Vai al carrello» e «Chiedi di essere avvisato» invariati). Non pubblicato: file `articolo.aspx`, `articolo.aspx.vb`, `Public/assets/keepstore/css/ks-pdp-unavailable.css` (nuovo).
