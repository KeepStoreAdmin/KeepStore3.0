# GESTIONALE-TAGLIE-COLORI-BASE-1A — taglie e colori: che cosa è fatto e che cosa resta (24/12/2026)

Controllo in sola lettura del gestionale e del sito, poi correzione di banco, codice a barre, inventario e cancellazione della variante. Stato nel [registro](../KEEPSTORE_TASK_REGISTER.md), script in [TAGLIE_COLORI_DB_SCRIPTS](../TAGLIE_COLORI_DB_SCRIPTS.md).

## Prima di accendere taglie e colori per un'azienda
1. Il PO esegue i blocchi `TAGLIE_COLORI_1A` e `VALORE_MAGAZZINO_1B` su `taikun`; Enzo allinea gli altri database.
2. Versione nuova del gestionale su tutte le postazioni.
3. Solo dopo si accende «taglie e colori».

## Decisioni
- Il conteggio d'inventario resta uno per articolo o variante, non per magazzino: basta a un piccolo negozio.
- Le routine di magazzino non cambiano: il `-1` serve agli articoli senza varianti; si corregge chi le chiama.
- Una variante si cancella solo senza pezzi, impegni, arrivi, documenti e carrelli degli ultimi 30 giorni.

## Resta da fare nel sito (riprodotto sul LAB, salvo dove detto)
- `TAGLIE-COLORI-SITO-1A` (24/12/2026: parte acquisto fatta con `VARIANT-PURCHASE-1A`; restano le etichette, `VARIANT-LABELS-1B`): il catalogo propone la prima variante anche se esaurita (`articoli.aspx.vb`, circa 1441); la wishlist cerca solo `TCId = -1`; e-mail d'ordine, pagina di conferma, MiniCart e checkout non mostrano taglia e colore (letto); in scheda la scelta della variante non è obbligatoria (letto).
- `ORDINE-WEB-DUE-MAGAZZINI-1A`: con giacenza in due magazzini l'ordine web raddoppia la riga e viene rifiutato, anche senza varianti (`varticoligiacenze`).

## Resta da fare nel gestionale (da decidere col PO)
- Ricerca F2 di vendita senza taglia e colore nelle righe (`vlistaricercarapida`); Storia articolo con movimenti moltiplicati (`vlogmovimentiarticolitc`); nella fattura elettronica taglia e colore escono come «Lotto» e «Scadenza» (solo con `TCInFattura = 1`: non accenderlo prima).
- Con taglie e colori attivi la scheda articolo non salva un articolo che non ha varianti (letto).
- Vendita al banco, anche senza taglie e colori (letto, non riprodotto): un errore sul piede arriva dopo che le righe sono già salvate; una riga omaggio si unisce a quella venduta; la ricerca F2 prende merce del magazzino 2 ma lo scarico è sempre dal magazzino 1; il pulsante «Reso» non ha funzione.
- SKU composta senza separatori (codice, colore, taglia): due varianti potrebbero avere la stessa.

## Che cosa non conviene fare
Prezzi o costi diversi per variante (lo schema ha un prezzo per articolo: si fanno due articoli), distinta base e produzione per variante, statistiche per variante.
