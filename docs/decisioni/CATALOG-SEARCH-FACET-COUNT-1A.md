# Decisione CATALOG-SEARCH-FACET-COUNT-1A (livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Problema: con una ricerca `q` le quattro query dei filtri (marche, tipologie, gruppi, sottogruppi) usano una condizione piu stretta di quella dei risultati (`articoli.aspx.vb:917-920`, `:962-966` contro `:906-916`, `:951-960`): voci mancanti e conteggi in difetto. Misura sulla pagina vera (`03-stable.txt`): 13 marche su 15 con `Numero` diverso dai risultati che danno scegliendole (es. `?q=cavo` Philips 161 contro 185), EZVIZ assente da `?q=cavo`, Tipologie vuoto su `?q=cavo&mr=391`.

## Punti
- ChatGPT, sonde non rappresentative (sinonimi di `IntelligentSearch`): ACCOLTO per le cifre (788/304 e 29/85 erano della sonda con `%cavo%`; quelle della pagina sono 1379 risultati e 77 marche), SCARTATO come bloccante: il difetto e provato sulla pagina vera (Opus concorda).
- ChatGPT e Opus, prefisso `vsuperarticoli.`: ACCOLTO. Nella query dei risultati i nomi senza prefisso vengono da `vsuperarticoli` (FROM), la query dei filtri la unisce gia con `Nlistino` e conta `count(DISTINCT varticolibase.id)`: stesso insieme per costruzione. Misura: sul listino 1 testi delle due viste uguali su 4.337 righe (`04-views.sql`), 21 articoli con piu righe (contati una volta).
- Opus CONSIGLIATO 1, un solo costruttore puro: ACCOLTO. `Private Shared Function BuildCatalogSearchWhere(columnPrefix, tokenCount)` sostituisce `mainWhereBuilder` e `filtersWhereBuilder`; i parametri restano aggiunti nel ciclo di oggi. `DescrizioneHTML` resta solo nel punteggio.
- Opus CONSIGLIATO 2 e ChatGPT, oracolo sulle alternative e su tutti i filtri: ACCOLTO (vedi oracolo). Insiemi di ID: SCARTATO come superfluo (conteggi per ogni voce di ogni filtro con e senza un filtro scelto bastano a distinguere i mutanti); pagine promo fuori dall'invariante (join promo per articolo nei filtri, per riga nei risultati).
- Opus/ChatGPT, tempi: ACCOLTO con soglia: mediana di `?q=cavo` e `?q=hdmi samsung` al piu +20% o +250 ms (prima 1,036 s e 1,089 s, `06-before.txt`); oltre, STOP e cache/indice in un task proprio.
- Opus (c)2, `Impegnata` NULL: misura 0 righe NULL su 4.337 (`05-null.sql`): nessuna divergenza, fuori perimetro.
- Opus (c)4, `Test-SitePerf2C -Lab` vedra voci diverse su `?q=cavo`: atteso, si rifa la fotografia della stable non serve (si legge la differenza solo su quella pagina).
- H3 (rimozione del filtro proprio con le regex): CONFERMATO da entrambi; coperto dall'oracolo con un filtro scelto.

## Piano
1. `articoli.aspx.vb`: nuova funzione condivisa; `searchWhereMain = BuildCatalogSearchWhere("", searchTokens.Count)`, `searchWhereFilters = BuildCatalogSearchWhere("vsuperarticoli.", searchTokens.Count)`; spariscono i due builder.
2. Nuovo `Tools/Test-CatalogSearchFacetCount.ps1`.

Manifest: `articoli.aspx.vb`, `Tools/Test-CatalogSearchFacetCount.ps1`, registro, Masterplan, `docs/decisioni/CATALOG-SEARCH-FACET-COUNT-1A.md`.

## Oracolo (rosso sulla stable)
- S01 la funzione, compilata dal sorgente con VBCodeProvider: con prefisso `""` e 0/1/2 parole testo uguale carattere per carattere a quello della stable (catturato in `07-expected.txt`); con `vsuperarticoli.` uguale allo stesso testo con ogni colonna prefissata, nessun nome di colonna nudo.
- S02 le due chiamate presenti, nessun `filtersWhereBuilder`.
- LAB: su `?q=X` (cavo, hdmi, usb, caricatore) e `?q=X&mr=A`, `?q=X&tp=T`: per voci campione di ciascuno dei quattro filtri, `Numero` = risultati della pagina con quella voce scelta (con l'altro filtro scelto incluso); EZVIZ in `?q=cavo`; `?q=cavo&mr=391` Tipologie con la 476 = 3; risultati delle pagine con ricerca invariati rispetto alla stable (numero trovati).
- Mutanti: testo stretto di oggi per i filtri; prefisso dimenticato su una colonna; `DescrizioneLunga` tolta; parentesi finale spostata; ultima parola persa (ciclo a `tokenCount - 2`); chiamata dei filtri con `""`.

Criterio di successo: S01-S02 verdi, mutanti rilevati, LAB verde, soglia dei tempi rispettata. Limiti: un solo database (LAB, listino anonimo), pagine promo non coperte dall'invariante.

## Piano cambiato dopo la misura dei tempi (revisione Opus ripetuta sulla sola parte cambiata, `delta-piano.md`)
La condizione completa nelle query dei filtri dava conteggi giusti ma `?q=cavo` 1,036 -> 1,604 s (soglia superata): la condizione costa ~150-230 ms per valutazione e la pagina la valutava 5 volte. Nuovo piano, ATTUATO: `BuildCatalogSearchWhere(tokenCount)` solo per i risultati (testo identico, provato); i filtri usano ` AND varticolibase.id IN (/*ks-catalog-search-ids*/) `, sostituito nel gestore `CatalogDataSource_Selecting` con gli id letti una volta per richiesta (`SELECT DISTINCT vsuperarticoli.id ... Nlistino=?NListino` + la stessa condizione). Opus: BLOCCANTE errore della query degli id -> ACCOLTO (`Try/Catch`, log senza dati, `e.Cancel` sui filtri; LAB con la query rotta: 200, 1379 risultati, nessun filtro). CONSIGLIATO 1 (testi per articolo o per variante) -> CHIUSO con la definizione di `vsuperarticoli` sul LAB: Codice, Ean, Descrizione1/2/Lunga da `articoli`, marca e tassonomia dalle loro tabelle, nessun join con taglie e colori (schema comune). CONSIGLIATO 2 (segnaposto non sostituito) -> S03 + M07. CONSIGLIATO 3 -> M05 (memoria), M06 (errore), M08 (prezzi non disponibili), L02 anche con `disponibile=1`, ricerche ampie misurate; TC=1 con taglia/colore e postback: NON coperti (limite dichiarato: non misurati; la query degli id non dipende da taglia, colore o postback, che restano nelle condizioni dei filtri come prima). Nome del campo `catalogSearchIdsCache` (VB non distingue le maiuscole: `catalogSearchIdList` collideva con la funzione, errore di compilazione visto sul LAB).
Tempi (mediana, LAB): `?q=cavo` 1,036 -> 0,941; `?q=hdmi samsung` 1,089 -> 1,013; `?q=cavo&mr=297` 0,342 -> 0,501 (+159 ms); `q=nero` 0,76 -> 0,65; `q=cavo hdmi usb nero` 1,60 -> 1,49; `q=de` (3.894 risultati) 0,97 -> 1,23 (+240 ms): entro +250 ms. LAB: 86 PASS (`09-lab.txt`), risultati di 9 pagine con ricerca uguali alla stable (L01).

## Esito
A, SOURCE (non pubblicato). `articoli.aspx.vb` + `Tools/Test-CatalogSearchFacetCount.ps1`. Test nuovo rosso sulla stable 0fedd90b, verde sul candidato (3 controlli, 8 mutanti); LAB 86 controlli verdi; `Test-CatalogSearchFacetState -Lab` verde; test correlati: nessun fallimento nuovo (12 gia noti sulla stable). I file `.ai-review` citati restano locali. Limiti: un solo database (LAB, listino anonimo), taglie e colori e pagine promo non misurati, `q=de` +240 ms.
