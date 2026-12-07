# Decisione CATALOG-AVAILABILITY-THRESHOLD-1A (livello L, alzato da M)

Decisione PO 07/12/2026 (domanda di CODE): «Pochi pezzi» usa solo la soglia dell'azienda (`aziende.DispoMinima`, default 2); la scorta minima del gestionale e un livello di riordino interno. Livello L per regola (il carrello mostra l'HTML dell'helper; solo presentazione, nessuna logica del carrello). ChatGPT xhigh, Opus completo, esecutore Opus 5.5.

## Punti
1. Soglia dal prodotto in tre punti (`AvailabilityDisplayHelper.vb:102-103`, `:287-289`, `wishlist.aspx.vb:369-375`): ACCOLTO (entrambi), si toglie in tutti e tre.
2. Superfici: scheda, wishlist, PDF/XLS, confronto (modo 2), carrello: ACCOLTO. Misurato: `vcarrello` e `vcarrello_ordine` hanno `ScortaMinima` (information_schema LAB), quindi anche il carrello cambia con l'helper; nessun file del carrello toccato.
3. BLOCCANTE ChatGPT «copertura»: SCARTATO come blocco (Opus, verificato): il «Disponibile» del modo 1 per gli ospiti (`LegacyText`, :151-153, :253-254) e il distintivo dei suggerimenti (`search_suggest.aspx.vb:904`) non leggono nessuna soglia; mostrare «Pochi pezzi» anche li e un'altra scelta: riga nuova nel registro (AVAILABILITY-LEGACY-TEXT-1A, PROPOSTA).
4. `DispoMinima` in sessione solo al cambio azienda (`Page.master.vb:1712-1731`): fatto confermato, preesistente per tutti i campi dell'azienda, RIMANDATO (non peggiora).
5. Oracolo (BLOCCANTE di entrambi): ACCOLTO. Nuovo harness `Tools/AvailabilityThresholdHarness.vb` sull'helper reale con sessione finta: ScortaMinima 1 / netto 4 / soglia 5 «Pochi pezzi»; **ScortaMinima 10 / netto 8 / soglia 5 «Disponibile»**; netto 5 = soglia «Pochi pezzi», 6 «Disponibile»; DispoMinima assente o 0 -> 2 (netto 2 «Pochi pezzi», 3 «Disponibile»); esplicito con ScortaMinima 10 / netto 8 / tenant 5 «Disponibile»; due aziende (soglia 5 e 3, netto 4) «Pochi pezzi» / «Disponibile»; ARIA e testo visibile dallo stesso `StatusText`. LAB HTTP (scheda, catalogo, wishlist) resta come integrazione.
6. Mutazioni: helper che legge ancora `ScortaMinima`, `Math.Max(ScortaMinima, soglia)`, wishlist con la soglia della riga, esplicito con la soglia del prodotto: ACCOLTE (Opus). `<=` -> `<` solo caso limite.
7. S07 di `Test-PdpHierarchyAvailability.ps1` gia rosso sulla stable (misurato oggi): lo causa `WishlistAvailabilityHtml` (WISHLIST-STOCK-DISPLAY-1A) con `BuildFromValuesExplicit(..., 1)`, modo 1 = solo parole, non aggira la regola degli ospiti. ACCOLTO qui (stessa funzione): S07 accetta soltanto chiamate esplicite con modo letterale `1`, con mutante.
8. Harness storico `StorefrontCommercialBulkResolutionHarness.vb` (nessuno lo esegue; :189 attende 6 con netto 5): ACCOLTO l'allineamento a :189 e :191 senza contarlo come prova.
9. Blueprint `:328` e `:820` e commento `CompareCommercialSnapshotProvider.vb:333` descrivono la regola vecchia: ACCOLTO (Opus).
10. Togliere `ScortaMinima` dai SELECT: SCARTATO (il confronto la legge, :336; nessun guadagno misurato).

## Piano
Helper: `LowStockThreshold` solo `ResolveLowStockThreshold(0D, ctx)`; `BuildFromDataItemExplicit` solo `tenantLowStockThreshold` (default 2). Wishlist: soglia 0D, letture di `ScortaMinima` tolte. Test S07, harness storico, Blueprint, commento.

## Oracolo e successo
`Tools/Test-AvailabilityThreshold.ps1`: sorgente + harness con 4 mutanti comportamentali + LAB L01-L04; rosso sulla stable. Successo: verde su LAB e copia pulita, `Test-PdpHierarchyAvailability` verde, correlati verdi. Limiti: nessun articolo con scorta minima oggi (nessun cambio visibile ora); Chromium non serve (HTTP).
