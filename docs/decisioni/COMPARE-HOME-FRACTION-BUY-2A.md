# Decisione COMPARE-HOME-FRACTION-BUY-2A (livello L)

La HOME decide pulsanti e numeri della disponibilita con la stessa riga che il carrello controlla: magazzino 1, TCId esatto (`OrderInventoryAvailabilityService.vb:87-88`). ChatGPT xhigh, Opus completo (SICURO sul piano), esecutore Opus 5.5.

## Punti
1. Somma di tutti i magazzini e varianti nel ramo non di scoperta (`Default.aspx.vb:1418-1422`, precedenza in :1625/:1633): ACCOLTO (entrambi). Riprodotto sul LAB con una riga di prova magazzino 2 su 18503: ospite e loggato vedono «Acquista», il loggato «Disponibili: 5»; caso positivo «Disponibili: 6» invece di 1.
2. Riga canonica in `LEFT JOIN` per tutti i gruppi non di scoperta (stessa sottoquery della scoperta, con alias, senza `Disponibilita`): ACCOLTO. Alias mancanti nella proposta: ACCOLTO (ChatGPT, Opus CONSIGLIATO).
3. Ripiego su `v.*` tolto (`COALESCE(stk.X,0)`; `AvailabilityWhereClause` = `GREATEST(0,G-I)` come la scoperta): ACCOLTO (Opus BLOCCANTE: riga con TCid NULL senza -1 -> pulsante che il carrello rifiuta). Nessun caso nel LAB: provato dal sorgente con mutante.
4. Filtro `(COALESCE(v.TCid,-1)=-1 OR v.TCid>0)` per tutti i gruppi (oggi solo scoperta, :1432): ACCOLTO (entrambi BLOCCANTE: `RenderActionButtons` :2853 manda -1 per ogni TCid <= 0). Caso LAB con TCId 0 aggiunto al test.
5. `HAVING COUNT(*)=1` ridondante con `idxTC`: tenuto per parita con scoperta e carrello (Opus). **Superato da SITE-HOME-COST-1A (14/12/2026):** join diretta sull'indice unico `idxTC` (stessa risposta, HOME del LAB 0,51 -> 0,35 s); il servizio del carrello non usa HAVING e rifiuta da se un'identita ambigua (`OrderInventoryAvailabilityService.vb:45`).
6. Anteprima rapida (D): chiusa da 2-4, ogni scheda con azioni ha la riga canonica (Opus); nessun attributo nuovo.
7. Confronto con TCid 0 normalizzato in SQL (E): SCARTATO qui, altra superficie; 0 righe TCId 0 nel LAB. Nuova riga di registro insieme a: varianti orfane in HOME (nessun controllo su `articoli_tagliecolori`), magazzino web contro `aziende.MagazzinoDefault` (decisione PO/Enzo), conteggio di `frmArticoli2.vb:1301` per Enzo.
8. Misura prima/dopo (domanda 1): sul LAB, 3.332 righe della vetrina (listino 1), 0 netti diversi, 0 esiti diversi, 0 TCid non ammessi: oggi nessun cambio visibile.
9. `cart_add` rifiutato nel caso negativo: OPZIONALE, SCARTATO (il carrello non cambia; il test prova che il pulsante non c'e).
10. Pulizia della fixture: gia per id e con una sola riga prima (Opus SMENTISCE il rilievo di ChatGPT sul file attuale).

## Piano
`Default.aspx.vb`: in `TryLoadProducts` una sola sottoquery canonica (INNER per la scoperta, LEFT per il resto); filtro TCid fuori dall'`If`; `StockWhereClause`/`ReservedWhereClause` = `COALESCE(stk.X,0)`, `AvailabilityWhereClause` = `GREATEST(0,...)`, nomi dei metodi invariati (tre test li compilano per nome), `NetStockSql` invariata. Test: `Test-HomeVetrinaDesktop.ps1` :82-85 e M22 riallineati.

## Oracolo e successo
`Tools/Test-HomeCanonicalStock.ps1`: sorgente (nessun `SUM(` su `articoli_giacenze`, `MagazziniId=1` e `TCId` nella join del ramo LEFT, nessun ripiego su `v.`, filtro TCid fuori dall'`If`) con mutanti (somma, senza magazzino, join senza TCId, ripiego, filtro solo nella scoperta). LAB HTTP: magazzino 2 (ospite e loggato senza pulsante, numeri del magazzino 1), netto 1 nel magazzino 1 (pulsante, «Disponibili: 1»), riga TCId 0 con 5 pezzi (nessun pulsante), ripristino identico. Rosso sulla stable (gia visto per i primi due). Successo: verde su LAB e copia pulita, test HOME correlati senza fallimenti nuovi. Limiti: dati reali senza casi oggi; varianti vere non provate (0 nel LAB).
