# Decisione SITE-PERF-2C5 — ricerca del catalogo: risultati ristretti agli id gia letti per i filtri

Livello M; ChatGPT xhigh; revisore Opus; esecutore Opus 5.5. Base stable 294c2506.

## Punti
- ChatGPT/Opus «costo in piu se la ricerca resta vuota dopo altri filtri»: ACCOLTO, misurato: `q=cavo&mr=428` (marca senza cavi) oggi 0,035 s; con la lettura anticipata degli id +0,22 s. Il segnaposto si aggiunge SOLO se `strWhere` e vuoto prima della ricerca e non c'e la campagna promo: allora «risultati vuoti» = «id vuoti» e la lettura degli id serve comunque alle faccette quando ci sono risultati. Con altri filtri (marca, settore, categoria, disponibili, prezzo, varianti, ricondizionati, spedizione gratuita) la query resta quella di oggi (con la marca e gia 0,37 s).
- Ramo separato (Opus c1, d): ACCOLTO. Nuovo blocco dopo quello delle faccette, solo `sender Is sdsArticoli` e con il nuovo commento; blocco esistente e `CatalogSearchIdList` intatti (Test-CatalogSearchFacetCount S03 invariato). Lettura non riuscita = commento lasciato (query di oggi), mai annullare i risultati.
- Limite 5.000 solo sul filtro nuovo (ChatGPT BLOCCANTE): ACCOLTO; numero degli id in un campo `catalogSearchIdsCount` scritto con la cache, `"NULL"` = 0 id = `IN (NULL)`.
- Nomi dei segnaposti senza sovrapposizione (Opus c2): ACCOLTO, `/*ks-catalog-search-id-filter*/`.
- Commento aggiunto dopo `catalogSearchIdsSql`, `BuildCatalogSearchWhere` intatta: ACCOLTO.
- «WHERE valutato una volta»: SMENTITO, corretto: resta in tutte e due le query, la query dei risultati lo valuta solo sulle righe degli id.
- Pareggi in `p_offerta`, `p_codice`, `p_descrizione` (nessuna chiave finale univoca): l'ordine fra righe a pari merito non e definito gia oggi e puo cambiare col piano; ACCETTATO come limite, il test confronta quelle pagine come insieme di id se il testo differisce.
- Oracolo (togliere solo i token per richiesta; confronto id/TCid/prezzo; caso vuoto dopo i filtri; soglia come differenza dalla stable): ACCOLTO: pagina intera senza ViewState/EventValidation/gettoni; aggiunte `q=cavo&mr=428`, `q=cavo&ordinamento=p_codice`; mediana di `?q=cavo` salvata nella fotografia, guadagno >= 0,12 s.
- Lettura in due tempi (dato cambiato fra le due query): RIMANDATO come limite (gia vero per le faccette). Errore della query dei risultati non gestito fuori da promo/prezzo unitario (Opus c3): limite gia esistente, rischio non aumentato in modo apprezzabile. TC=1 che rifa il WHERE nelle basi varianti: fuori perimetro.
- Test statico vuoto (BLOCCANTE di processo): ACCOLTO, statico completato e visto rosso prima del codice.

## Piano e manifest
`articoli.aspx.vb`: costante e campo; segnaposto solo nel ramo «nessun altro filtro»; blocco nuovo nel gestore; conteggio in `CatalogSearchIdList` (una riga). `Tools/Test-CatalogSearchIdFilter.ps1` (nuovo). Documenti.

## Oracolo e mutazioni
Statico S01-S07; LAB: 13 ricerche uguali alla stable (pareggi come insieme), guadagno >= 0,12 s. Mutazioni: M1 segnaposto anche con altri filtri; M2 filtro su tutti i datasource; M3 nessun limite; M4 lettura fallita annulla i risultati; M5 segnaposto dentro `catalogSearchIdsSql`.

## Successo e limiti
Pagine uguali, `?q=cavo` piu veloce di almeno 0,12 s; vuoto dopo i filtri invariato. Limiti: LAB, un database; pareggi; lettura in due tempi.

## Esito

A, SOURCE (12/12/2026). Test-CatalogSearchIdFilter statico rosso sulla stable 294c2506 (S01, S02, S04, S05, S07), verde dopo; LAB: 14 ricerche uguali alla stable, `?q=cavo` 0,878 -> 0,708 s; `q=cavo&mr=428` invariato (0,036 s). Mutazioni M1-M5 rosse. Correlati verdi: CatalogSearchFacetCount (con le sue mutazioni), CatalogSearchFacetState, CatalogSearchAvailabilityScore; Test-CatalogSearchContext richiede una cartella di prove del browser, non eseguito (la casella di ricerca non cambia). Non pubblicato: `articoli.aspx.vb`.
