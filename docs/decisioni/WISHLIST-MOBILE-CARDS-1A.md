# Decisione WISHLIST-MOBILE-CARDS-1A (livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Verifiche di CODE: grep di `main.js` (deleteFile lega `.remove` con `preventDefault`), clic vero sul LAB a 390 sulla X della stable: riga ancora nel database e nella pagina (`probe-wl-remove.ps1`); `documenti.aspx.vb:615-623` (thead con `TableSection`); `aziende.RigheArticoli` = 15 sul LAB (pager dalla sedicesima riga); 0 descrizioni con entita HTML; i test esistenti cercano `<td class="wishlist-item_action">`, `If IsWishlistRowPurchasable(e.Row.DataItem) Then Return` e il markup di `lblWishlistUnavailable` (restano identici).

## Punti
- ChatGPT soglia 991.98 come carrello e shell: ACCOLTO. Opus/ChatGPT thead assente (`HeaderRow` nel corpo): ACCOLTO, `UseAccessibleHeader` + `TableSection` in `GridView1_PreRender` (gira dopo ogni bind), pager in basso.
- BLOCCANTE struttura (pager e intestazione diventerebbero schede): ACCOLTO, `<RowStyle CssClass="ks-wl-row" />` e selettori `> tbody > tr.ks-wl-row > td`; larghezze 200/150/200, `min-width:100px` e `nowrap` del tema neutralizzati solo sotto la soglia.
- BLOCCANTE nomi: ACCOLTO. In `RowDataBound` prima del `Return`: rimuovi `aria-label` «Rimuovi <nome> dalla wishlist», quantita «Quantità di <nome>», casella `InputAttributes` «Seleziona <nome>», carrello `AlternateText` «Aggiungi <nome> al carrello»; ramo spento `AlternateText` «<nome> non disponibile» (ToolTip resta «Non disponibile»). Link dell'immagine `aria-hidden="true" tabindex="-1"`, `alt=""` (doppione del link del nome). Solo controlli server: codificano da soli. Nome = `Descrizione1` intero, vuoto -> «articolo».
- BLOCCANTE Opus rimozione al tocco (confermato dalla misura): ACCOLTO, icona `<i class='icon-close' aria-hidden='true'></i>` senza `remove`; mai classe `wishlist-item` sulle righe.
- Casella: `Text="Seleziona"` (costante, mai il nome: `Text` non e codificato), etichetta come area di tocco 44 px sotto la soglia: ACCOLTO.
- Intestazioni «Prodotto», «Prezzo», «Disponibilità», «Acquista»; rimuovi e immagine vuote come nel template ONSUS: ACCOLTO.
- Blocco morto di `account-ui.css`: SCARTATO in questo task (toccarlo cambia un foglio di tutte le pagine dell'area cliente e la versione in `Page.master`), resta inattivo.
- Immagine mancante di «Aggiungi selezionati» (Opus: decisione PO): RIMANDATO a nuova riga WISHLIST-MULTI-ADD-BUTTON-1A: difetto tecnico, non commerciale, altro meccanismo (barra in alto, gestore del batch).
- «Non disponibile» doppio, testi del GridView3 nascosto, indice di pagina condiviso col catalogo: RIMANDATO (opzionali, nessun effetto misurato).
- ViewState con PageSize grande: misura prima/dopo nel test (attributi per riga).

## Piano e manifest
`wishlist.aspx` (stile `ksWishlistCardStyles`, RowStyle, HeaderText, icona, link immagine, Text della casella), `wishlist.aspx.vb` (nomi in RowDataBound, thead in PreRender), nuovo `Tools/Test-WishlistMobileCards.ps1`, `Tools/Test-WishlistStockDisplay.ps1` (limite 155 px solo da 992 in su), documenti (registro, Masterplan, `docs/decisioni/WISHLIST-MOBILE-CARDS-1A.md`).

## Oracolo (rosso sulla stable, poi verde)
LAB con PROVA, 4 fixture + 14147 (`&` e virgolette), 21644, 20020 (255 caratteri) e righe fino a superare la PageSize (pager), tutto tolto alla fine. Larghezze 320, 360, 390, 430, 768, 1024, 1280: thead con le 4 intestazioni, nessuna `th` nel corpo; tutte le righe di dati con `ks-wl-row`, intestazione e pager no; sotto 992 ogni riga e una scheda visibile con tutti i controlli dentro lo schermo e dentro la scheda, tabella senza scorrimento (`scrollWidth <= clientWidth`), rimuovi, carrello ed etichetta della casella >= 44x44, pager visibile e non scheda; da 992 righe di tabella come prima; nomi decodificati uguali al nome del database per ogni riga; tocco vero sulla X a 390 -> riga tolta nel database e dopo il ricaricamento; tocco vero sull'etichetta -> casella spuntata. Mutanti sorgente: senza TableSection, selettore su ogni `tr`, icona con `remove`, nome generico nel ramo spento, casella con `Attributes`, area 44 tolta. Mutanti LAB: icona con `remove` (tocco rosso), selettore su ogni `tr` (pager scheda).

## Criterio di successo e limiti
Successo: oracolo verde, mutanti respinti, test wishlist correlati verdi. Limiti: Safari/VoiceOver non provati (semantica di tabella in `display:grid` come il carrello); nessuna variante sul LAB.

## Cambi dopo le misure (stesso meccanismo, nessuna nuova revisione)
- Soglia 1199.98 invece di 991.98: sulla stable a 1024 la pagina scorre (1040 px su 997) e quantita, casella e carrello escono dalla riga (larghezze fisse 200/150/200 del tema sotto 1200 nella colonna dell'account). Da 1200 tabella invariata.
- `EnableViewState="false"` su rimuovi, quantita, casella e carrello: i nomi per riga portavano il ViewState da 51.840 a 61.080 caratteri (15 righe); i controlli si ricreano a ogni richiesta (rebind in LoadComplete), dopo: 51.224. Test-WishlistUnavailableBuy -Lab (singolo, batch, rifiuti) e Test-WishlistStockDisplay -Lab verdi.
