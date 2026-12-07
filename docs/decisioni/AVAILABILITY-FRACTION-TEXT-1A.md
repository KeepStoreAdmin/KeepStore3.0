# Decisione AVAILABILITY-FRACTION-TEXT-1A (L, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Problema: con netto (Giacenza - Impegnata) fra 0 e 1 pezzo `AvailabilityDisplayHelper` diceva «Disponibile» / «Pochi pezzi» e `IsAvailable` vero (JSON-LD InStock, punteggio dei correlati, schede, file del catalogo, niente «Chiedi di essere avvisato»), mentre «Acquista» e spento sotto 1 pezzo netto e `cart_add.aspx.vb:373` aggiunge solo pezzi interi. Riprodotto sul LAB (articolo 20063, riga 32532, Impegnata 10,5): scheda e catalogo «Pochi pezzi», JSON-LD InStock.

## Punti
- Soglia unica netto >= 1 nei quattro punti dell'helper (stato `:230`, `IsAvailable` `:242`, `LegacyText` `:152`, `BuildLegacyStatusText` `:255`): ACCOLTO (ChatGPT A e Opus confermano; nessun test esistente si rompe, misurato da Opus su 5 harness/test).
- ChatGPT BLOCCANTE «carrello tradizionale accetta 0,5 in aggiornamento»: fatto CONFERMATO (`carrello.aspx.vb:3041`, `:5052`, `CartMutationService.vb:991`), bloccante SCARTATO: quel percorso modifica una riga gia entrata con pezzi interi; con netto 0,5 nessun cliente puo aggiungere l'articolo (pulsanti spenti, `cart_add` solo interi). Riga di registro separata CART-QTY-INTEGER-1A (L).
- ChatGPT BLOCCANTE ripristino LAB su tre campi: ACCOLTO prima del giro -Lab: impronta di tutte le 9 colonne e controllo 0 trigger (misurati sul LAB).
- Oracoli (HTML visibile, JSON-LD del solo prodotto per sku, Disponibilita memorizzata diversa dal netto, mutante `> 1D`): ACCOLTI, gia nel test.
- Formattatore «0.##» (0,99999 -> «Disponibili: 1» con «Non disponibile»): ACCOLTO (Opus C2): solo `AvailableQtyText` troncato a due decimali (`Decimal.Truncate(q * 100D) / 100D`); interi invariati.
- «Chiedi di essere avvisato» (`articolo.aspx.vb:1862`) ora compare con netto 0,5: ACCOLTO come effetto voluto, oracolo LAB aggiunto (presente con 0,5, assente con 1).
- Opus C1 filtro «Solo disponibili» e suggerimenti (`articoli.aspx.vb:1098-1099`, `search_suggest.aspx.vb:729`, `:815`) ancora `> 0`: RIMANDATO a riga AVAILABILITY-FILTER-WHOLE-PIECE-1A (altre due superfici e quattro asserzioni dell'harness dei suggerimenti; 0 casi reali oggi). Limite dichiarato.
- Testo del modo 1 diverso dallo stato («Verifica disponibilita» / «Non disponibile»): esisteva gia con netto 0, invariato. JSON-LD senza BackOrder: OutOfStock corretto. Feed su giacenza lorda: fuori scope (decisione nel task dei feed).
- Fixture: articolo 20063 (non 18503 come scritto nel pacchetto).

## Piano e manifest
`App_Code/AvailabilityDisplayHelper.vb` (quattro soglie >= 1D + troncamento del numero disponibile), nuovi `Tools/Test-AvailabilityFraction.ps1` e `Tools/AvailabilityFractionHarness.vb`, documenti (registro, Masterplan, decisioni).

## Oracolo
Harness sull'helper reale: 18 controlli (0,5 con e senza arrivi, data di arrivo, 0,99999 -> «0.99», 1 e 1,5 «Pochi pezzi», 6 «Disponibile», 0 invariato, modo 2 numeri veri, percorsi a valori/esplicito, Disponibilita memorizzata 2). Mutanti B1-B4 (ciascuna soglia a `> 0D`), B5 (`> 1D`), B6 (troncamento tolto). LAB: L01-L03 ospite scheda/JSON-LD/catalogo, L04 PROVA numeri veri, L05 netto 1 Pochi pezzi/InStock, L06 ripristino identico, L07 avviso presente con 0,5 e assente con 1.

## Criterio di successo e limiti
Test verde su helper reale e LAB, mutanti rossi, test correlati senza nuovi fallimenti. Limiti: 0 righe frazionarie reali sul LAB; filtro «Solo disponibili» e suggerimenti nella riga successiva; quantita frazionaria nel carrello in CART-QTY-INTEGER-1A.
