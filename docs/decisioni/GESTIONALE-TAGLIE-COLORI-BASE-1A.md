# GESTIONALE-TAGLIE-COLORI-BASE-1A — taglie e colori: che cosa è fatto e che cosa resta (24/12/2026)

Controllo in sola lettura del gestionale e del sito, poi correzione di banco, codice a barre, inventario e cancellazione della variante. Stato nel [registro](../KEEPSTORE_TASK_REGISTER.md), script in [TAGLIE_COLORI_DB_SCRIPTS](../TAGLIE_COLORI_DB_SCRIPTS.md).

## Prima di accendere taglie e colori per un'azienda
1. **Fatto il 25/12/2026** (verify OK e allineamento riferiti dal PO): blocchi `TAGLIE_COLORI_1A`, `TAGLIE_COLORI_LISTE_1A` ([guida](../TAGLIE_COLORI_LISTE_DB_SCRIPTS.md)) e `ORDINE_DUE_MAGAZZINI_1A` ([guida](../ORDINE_DUE_MAGAZZINI_DB_SCRIPTS.md)) su `taikun` (`VALORE_MAGAZZINO_1B` risulta già eseguito il 24/12/2026); altri database allineati.
2. **Da fare:** versione nuova del gestionale su tutte le postazioni (`v2026.12.24.1` non contiene `3278e82`) e pubblicazione del sito (`VARIANT-PURCHASE-1A` e `VARIANT-LABELS-1B`).
3. Solo dopo si accende «taglie e colori»; per un cliente di abbigliamento `TCInFattura` va a 2.

## Decisioni
- Il conteggio d'inventario resta uno per articolo o variante, non per magazzino: basta a un piccolo negozio.
- Le routine di magazzino non cambiano: il `-1` serve agli articoli senza varianti; si corregge chi le chiama.
- Una variante si cancella solo senza pezzi, impegni, arrivi, documenti e carrelli degli ultimi 30 giorni.

## Resta da fare nel sito (riprodotto sul LAB, salvo dove detto)
- `TAGLIE-COLORI-SITO-1A` (fatto il 24/12/2026 con `VARIANT-PURCHASE-1A` e `VARIANT-LABELS-1B`, non pubblicato; quello che segue è lo stato di prima): il catalogo propone la prima variante anche se esaurita (`articoli.aspx.vb`, circa 1441); la wishlist cerca solo `TCId = -1`; e-mail d'ordine, pagina di conferma, MiniCart e checkout non mostrano taglia e colore (letto); in scheda la scelta della variante non è obbligatoria (letto).
- `ORDINE-WEB-DUE-MAGAZZINI-1A`: chiuso il 24/12/2026 nel database ([guida](../ORDINE_DUE_MAGAZZINI_DB_SCRIPTS.md)). `AggiornaMagazzino` crea la riga del magazzino 2 solo per le varianti; senza variante un documento sul magazzino 2 non muove nessuna giacenza se la riga manca (1.141 righe di documento nel 2026 nella copia di `taikun`).

## Resta da fare nel gestionale (da decidere col PO)
- Chiusi con `GESTIONALE-TAGLIE-COLORI-LISTE-1A` (24/12/2026): ricerca F2, storia articolo, fattura elettronica. «Lotto» e «Scadenza» (`TCInFattura` 1) sono un uso voluto dei due campi, non un errore; per l'abbigliamento si usa `2`.
- Ricerca F2: il clic su un sottogruppo dell'albero non trova niente, anche senza taglie e colori (le viste non hanno `SottoGruppiId`); ora la maschera lo dice. Storia articolo: la ricerca con un apostrofo non funziona (letto).
- Fattura elettronica: `ForXml` traduce gli accenti minuscoli in sigle che XML non accetta; oggi non succede perché i testi passano in maiuscolo, ma le maiuscole accentate si perdono (letto).
- Le schede di intervento non tengono la variante (letto).
- Con taglie e colori attivi la scheda articolo non salva un articolo che non ha varianti (letto).
- Vendita al banco, anche senza taglie e colori (letto, non riprodotto): un errore sul piede arriva dopo che le righe sono già salvate; una riga omaggio si unisce a quella venduta; la ricerca F2 prende merce del magazzino 2 ma lo scarico è sempre dal magazzino 1; il pulsante «Reso» non ha funzione.
- SKU composta senza separatori (codice, colore, taglia): due varianti potrebbero avere la stessa.

## Che cosa non conviene fare
Prezzi o costi diversi per variante (lo schema ha un prezzo per articolo: si fanno due articoli), distinta base e produzione per variante, statistiche per variante.
