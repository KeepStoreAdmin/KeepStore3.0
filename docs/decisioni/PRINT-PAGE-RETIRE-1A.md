# Decisione PRINT-PAGE-RETIRE-1A (08/12/2026)

Livello **L** (accolto da ChatGPT e da Opus: il diff toglie una superficie che mostra prezzi e scrive `articoli.visite`; xhigh, Opus revisore ed esecutore gia usati). Mandato PO 08/12: «Ritirarla».

## Punti
- ACCOLTO B1 (ChatGPT e Opus) — validazione della query: `web.config:101` senza `requestValidationMode`, quindi modo 4.0; misura LAB: `promo_in_scadenza.aspx?x=<script>` = 302 verso `InternalError.htm`. Il ponte legge solo `context.Request.Unvalidated.QueryString.GetValues("id")`, mai `Request(`, `Params`, `Form`.
- ACCOLTO B2 — percorso `//`: destinazione normalizzata come `LegacyPromotionRoutePolicy.vb:78-83` (`""`, `/`, `Nothing` -> `/articolo.aspx`; `/shop` -> `/shop/articolo.aspx`).
- ACCOLTO B3 — falso verde: `Test-KeepStoreRetiredPages.ps1:64` non segnala exit diverso da 0 senza righe FAIL (letto). Corretto li e nel nuovo test (serve la riga `failures=0`).
- ACCOLTO C — sessione: `EnableSessionState="false"` nelle due direttive (grado CONSIGLIATO, come dice Opus: solo attesa del lock).
- ACCOLTO — POST/PUT con id valido nella query: 303; id solo nel corpo, mancante, doppio o non valido: 410 (`KeepStoreRetiredPage.WriteGone`).
- ACCOLTO — `TCid` lasciato cadere: la vecchia query filtrava solo `id` e `NListino` (`vers_stampabile.aspx.vb:21`).
- ACCOLTO — controllo B dedicato alla nuova classe; `art_stampabile.aspx` tolta da `$Kept`.
- RIMANDATO — `promo_in_scadenza.aspx.vb:14`, stesso 500 con una query ostile: riga in coda `LEGACY-BRIDGE-QUERY-VALIDATION-1A`.
- SCARTATO — prova di stampa visiva della scheda prodotto: il task non tocca la PDP.
- Limite dichiarato: con `curl --resolve 127.0.0.1` la richiesta e locale, quindi `Global.asax:25` salta risoluzione dell'azienda, 421 e canonico. La prova copre il solo gestore.

## Piano e manifest
- A `App_Code/KeepStoreRetiredProductPage.vb`:
  - pure `BuildTarget(ids, applicationPath)` (Nothing se non valido) e `StatusFor(method)`;
  - `ProcessRequest` senza `MyBase`: 301/303 con `RedirectLocation`, corpo soppresso, oppure 410.
- M `vers_stampabile.aspx`, M `art_stampabile.aspx`: sola direttiva `<%@ Page Language="VB" AutoEventWireup="false" EnableSessionState="false" Inherits="KeepStoreRetiredProductPage" %>`.
- D `vers_stampabile.aspx.vb`, D `art_stampabile.aspx.vb`. Ordine sul server: prima `App_Code`, poi i due `.aspx`, poi le eliminazioni.
- A `Tools/Test-PrintPageRetired.ps1` e A `Tools/KeepStoreRetiredProductPageHarness.vb`; M `Tools/Test-KeepStoreRetiredPages.ps1`.
- Documenti: inventario pagine, registro, Masterplan, `docs/decisioni/PRINT-PAGE-RETIRE-1A.md`.

## Oracolo
- **Unitario:**
  - id validi e non validi: vuoto, 0, -1, `1e3`, `12abc`, spazi, `+12`, overflow, due valori, Nothing;
  - percorsi: `/`, `/shop`, `/shop/`, Nothing;
  - metodi: GET/HEAD 301, POST/PUT 303;
  - `ProcessRequest` finto: `?id=20063&x=<script>` dà 301 a corpo vuoto, `?x=1` dà 410.
- **Sorgente:** le due direttive esatte, nessun `.aspx.vb`, la classe senza `Form`/`Session`/`MySql`/`MyBase.ProcessRequest`/`Request(`, con la sola lettura `Unvalidated.QueryString.GetValues("id")`.
- **LAB `-Lab`:**
  - entrambe le rotte, senza redirect e senza cookie;
  - GET/HEAD 301 a `/articolo.aspx?id=20063`, con `TCid` tolto e con un parametro `<script>`;
  - POST 303, compreso il ViewState rotto;
  - POST con id solo nel corpo 410;
  - `id=0`, `12abc`, id doppio, nessun id: 410.
- **Mutazioni (uccise prima su unitario o sorgente):** id doppio accettato, `12abc` accettato, POST 301, percorso `//`, `MyBase.ProcessRequest` ripristinato, lettura validata.

Successo: tutto verde, test rosso prima dell'implementazione, nessuna pagina vecchia raggiungibile.
