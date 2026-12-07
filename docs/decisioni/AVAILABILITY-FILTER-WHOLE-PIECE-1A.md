# Decisione AVAILABILITY-FILTER-WHOLE-PIECE-1A (M) — 07/12/2026

Livello M (ChatGPT xhigh, revisore Opus, esecutore Opus 5.5). Base stable `6b42c6da`.

## Punti
1. Soglia >= 1 su filtro catalogo `articoli.aspx.vb:1099-1100` (e sfaccettature via `strWhere2`), ordinamenti `:1242/:1246`, suggerimenti filtro `:815`, premio `:729` (anche ammissione AI `:595/:611`), distintivo `:904`, motivazione `:915` — ACCOLTO (ChatGPT D1/D3/D6, Opus a; difetto riprodotto sul LAB: L01-L03 rossi sulla stable).
2. Colonne `DOUBLE` — ACCOLTO (Opus, misurato: `articoli_giacenze` double(15,5), `vsuperarticoli` double(22,5)). Il confronto SQL e `ROUND(Giacenza-Impegnata,5)>=1` (e `ROUND(SuggestAvailable,5) >= 1`): misurato sul LAB con 1,001 - 0,001 (l'esempio 3,3 - 2,3 del revisore fa esattamente 1): sulle colonne `DOUBLE(15,5)` MySQL confronta a 5 decimali (`>=1` vero, ROUND difensivo nel catalogo e nei correlati), ma nei suggerimenti `GREATEST(CAST(0 AS DECIMAL(38,16)), Giacenza-Impegnata)` perde la scala e vale 0,9999999999999999 (`>=1` falso, l'helper Decimal dice 1 pezzo): li ROUND serve davvero. Caso 1,001/0,001 nel test (L07).
3. `SuggestAvailable` resta continuo — ACCOLTO (ChatGPT B, Opus: `VerifyRows` lo confronta con `AvailableQty`).
4. Guida JS `ks-shopping-guide.js:78` su entrambi i lati (`>= 1` / `< 1`, `null` escluso), `:308`, `:319`, `:702`, nuova versione `?v=` in `Default.aspx` — ACCOLTO (ChatGPT D2/A, Opus). Il JS va pubblicato insieme a `search_suggest.aspx.vb` (Opus c3): scritto nel registro.
5. Correlati `articolo.aspx.vb` sette `ORDER BY ((v.Giacenza-v.Impegnata)>0)` — ACCOLTO (ChatGPT D4 e Opus: il LIMIT precede `IsAvailable`, un 0,5 in offerta puo escludere un disponibile; stesse sostituzioni, nessun test le fissa). Prova: controllo sul sorgente (0 vecchie, 7 nuove); nessuna prova LAB (servirebbe una categoria piu grande del limite).
6. Harness `SearchSuggestCommercialContextHarness.vb`: 4 stringhe e predicato del modello (`>= 1D`) — ACCOLTO (ChatGPT, Opus: obbligo di esecuzione, non blocco).
7. Oracolo solo testuale — ACCOLTO (entrambi). Prove comportamentali: LAB HTTP (catalogo con e senza filtro, sfaccettatura marca, suggerimenti con e senza filtro e distintivo, casi 0,5 / 0,99999 / 1 / DOUBLE 1,001-0,001); `chooseQuestion` reale eseguita in Edge headless (nel PC non c'e Node) con mutazioni del sorgente JS eseguite (solo `>= 1`, solo `< 1`). Le stringhe restano controlli aggiuntivi; S13 richiede lo script presente con versione nuova.
8. Mutazioni SQL/VB (righe 1099, 1100, 815, 904) — eseguite una volta a mano sul LAB, devono far fallire L-check.
9. Premio della ricerca del catalogo `articoli.aspx.vb:949` sulla colonna memorizzata `Disponibilita>0` — RIMANDATO (Opus c1; misurato: 1663 righe su 4337 del listino 1 divergono gia oggi; cambiarlo sposta il ranking anche per i pezzi interi): nuova riga di registro CATALOG-SEARCH-AVAILABILITY-SCORE-1A. Stesso per la chiave `Disponibilita DESC` di `:1242`.
10. «Il carrello vende solo interi» (§1.1) — premessa corretta: l'aggiunta si, l'aggiornamento di riga no; resta CART-QTY-INTEGER-1A. STOP B di ChatGPT — SCARTATO (Opus: correzioni del test chiuse da CODE, nessuna decisione PO).
11. `validate` / `stock` / collegamento del JS: senza prova comportamentale (servirebbe un payload guidato completo) — limite dichiarato; coperti da stringhe e dalla stessa regola gia provata in `chooseQuestion`.

## Manifest
`articoli.aspx.vb`, `articolo.aspx.vb`, `search_suggest.aspx.vb`, `Public/assets/keepstore/js/ks-shopping-guide.js`, `Default.aspx`, `Tools/SearchSuggestCommercialContextHarness.vb`, `Tools/Test-TopSearchHeadRanking.ps1` (S5b fissava la vecchia chiave dell'ordinamento), `Tools/Test-AvailabilityFilterWholePiece.ps1` (nuovo), documenti.

## Oracolo e successo
Test nuovo rosso sulla stable, verde dopo; mutazioni JS (2) rilevate dal test, mutazioni SQL/VB (4) rilevate sul LAB; `Test-SearchSuggestCommercialContext` verde; riga di prova ripristinata identica. Limiti: 0 righe frazionarie reali; JS validate/etichetta senza prova comportamentale.
