# Decisione CART-ARIA-ENCODE-1A (05/12/2026)

Livello L (carrello e riepilogo della conferma), ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5. Base d179db78. Misure: `03-conway-render.txt` (il radio Conway codifica da solo: valore gia codificato -> `&amp;amp;`), `07-esiti-misure.txt` (LAB, browser: nome del vettore e del pagamento «KS all&#39;indirizzo citt&#224; &amp; ...»; riepilogo corretto; dati di taikun tutti ASCII, nessun accento).

| Punto | Esito | Prova |
| --- | --- | --- |
| A: binding grezzo `aria-label='<%# Eval("Descrizione") %>'` sulle tre righe (entrambi) | ACCOLTO | `carrello.aspx:702,828,999`; unico altro lettore `carrello.aspx.vb:2721`; nessun JS legge l'`aria-label` dei radio (Opus) |
| B: togliere `HtmlDecode` dal riepilogo | SCARTATO | i pagamenti non vengono rilegati prima della conferma (solo `gvVettoriPromo`/`gvVettori` a `carrello.aspx.vb:883-884`, Opus e ChatGPT): una pagina aperta prima del rilascio porterebbe nel ViewState il valore codificato e senza `HtmlDecode` il riepilogo mostrerebbe `all&#39;...`. Con `HtmlDecode` il riepilogo accetta i due formati; il prezzo e solo un'entita scritta letteralmente nei dati (0 su taikun), che il riepilogo mostrerebbe decodificata. Uscita invariata `Server.HtmlEncode` |
| C: `Value`/`Checked` invariati | ACCOLTO | `value` del pagamento e gia grezzo (`:999`, Opus: fatto 6 corretto) |
| Oracolo: S02 a confronto esatto della riga del riepilogo (ChatGPT BLOCCANTE, Opus CONSIGLIATO) | ACCOLTO | M03 = `HtmlDecode` tolto |
| Ripristino del LAB per HEX originale e esito degli UPDATE (entrambi) | ACCOLTO | L08 confronta `HEX(Descrizione)` con l'originale |
| Mappa per `value` fra griglia promo e ordinaria (entrambi) | ACCOLTO | ogni radio con quel `value` deve avere il nome atteso |
| Divieto globale di entita nei nomi (ChatGPT: falso rosso) | ACCOLTO | L05 tolto: L03/L04 sono uguaglianze esatte col testo |
| Identita del LAB prima delle scritture (ChatGPT BLOCCANTE) | SCARTATO (Opus) | `Invoke-KeepStoreLabSql.ps1` collega solo 127.0.0.1:13317 con `VERIFY_CA` e l'account che esiste solo sul LAB |
| Togliere l'`aria-label` (le `<label for>` a `:723,847,1018` danno gia il nome) | RIMANDATO | il riepilogo legge l'attributo; servirebbe leggere la descrizione da un'altra fonte (DataKeys cambia il ViewState) |
| Prova del postback di una pagina vecchia (ChatGPT CONSIGLIATO) | NON NECESSARIA | coperta dalla scelta B (HtmlDecode tenuto) |

Piano: `carrello.aspx` le tre righe da `<%#:` a `<%#` sull'`aria-label`. Nessuna altra modifica: `carrello.aspx.vb` invariato.
Manifest: `carrello.aspx`, `Tools/Test-CartMethodNames.ps1` (nuovo), `Tools/known-baseline-failures.txt` (riga di `Test-CartShippingNumericRead` della PR 766 corretta: falliva perche il LAB non compilava; resta intermittente), registro, Masterplan, `docs/decisioni/CART-ARIA-ENCODE-1A.md`.
Mutazioni: M01 `<%#:` sul vettore promo, M02 sul pagamento, M03 `HtmlDecode` tolto dal riepilogo, M04 campo sbagliato, M05 `<%#:` sul solo vettore ordinario.
Successo: test nuovo verde (rosso prima: S01, L03, L04), correlati senza fallimenti nuovi, CI e precompilazione verdi. Limiti: LAB azienda 1, nessun lettore di schermo vero (albero di accessibilita di Edge), una descrizione con un'entita letterale nei dati comparirebbe decodificata nel riepilogo.

## Esito

A, SOURCE. Test nuovo rosso sulla base (S01; LAB L03 e L04 con le entita lette dal browser) e verde dopo: sorgente 3 controlli e 5 mutanti, LAB 8 controlli. Durante il task il LAB non compilava (`App_Code/KeepStoreConsentHost.vb` lasciato da `Test-HeadingLevels`, evento ASP.NET 3007): aggiunti `KeepStoreTikTokPixel.vb` e `KeepStoreTikTokPixelData.vb`, nessuna sovrascrittura. Per lo stesso motivo il motivo scritto per `Test-CartShippingNumericRead` fra i fallimenti noti nella PR 766 era sbagliato: con il LAB compilabile passano 36 casi su 36, ma il test e intermittente (un giro si ferma su F3 con i file stable, un altro su M29 con questo task, sempre nella scelta del pagamento); la riga ora dice questo. Limiti: LAB azienda 1, nessun lettore di schermo vero, un'entita scritta letteralmente nei dati comparirebbe decodificata nel riepilogo.