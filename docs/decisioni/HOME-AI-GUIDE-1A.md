# Decisione HOME-AI-GUIDE-1A (03/12/2026)

Livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5. Base b5dc4f0e.

| Punto | Esito | Prova |
| --- | --- | --- |
| Premio sommato (ipotesi A/B) | SCARTATO (entrambi) | non puo superare una fascia: «STAMPANTI ...» resta sotto «TONER STAMPANTE» (8600000, `search_suggest.aspx.vb:610`); «notebook 15 pollici» resta all'accessorio con `@qWord` |
| Ordinamento a chiavi (Opus) | ACCOLTO | `ORDER BY IdTier DESC, HeadRank DESC, <ordine attuale>` solo per guided e guided2; `RankScore`, `strong`, `AiScoreThreshold` e header invariati. MySQL: DISTINCT + alias nell'ORDER BY provato sul LAB (6 «STAMPANTE ...» HeadRank 2) |
| IdTier | ACCOLTO | 1 se Codice o EAN e esatto, prefisso o parola di `@qExact/@qPrefix/@qWord` (le fasce >= 8700000): codice ed EAN restano primi |
| Frase intera, «hard disk» contro «HARD CASE PER HARD DISK» (ChatGPT) | ACCOLTO | HeadRank 2 = titolo uguale alla frase o `frase + ' %'`; sul LAB nessun titolo «hard ...» diverso da «hard disk» (misura), caso coperto dalla regola |
| Singolare e confine di parola (ChatGPT, Opus) | ACCOLTO | HeadRank 1 = titolo uguale a una forma o `forma + ' %'`; forme: prima parola di `ExtractTokens`, e se `SingularizeToken` la cambia radice+a/e/i/o; mai sinonimi («stampante» porta toner, `SearchSynonyms`); «carte» non premia «CARTUCCIA» |
| Lista vuota, q vuota in guided2 (Opus) | ACCOLTO | nessuna parola utile = nessuna forma; guided2 senza q proietta `0 AS IdTier, 0 AS HeadRank` (`:273`) |
| «Prima i meno costosi» nei modi guidati (Opus, ChatGPT) | ACCOLTO, decisione di CODE | chiavi prima del prezzo: il client lo propone «mantenendo gli altri criteri» (`ks-shopping-guide.js:83-84`) e il tetto di prezzo dal piu economico (`:81-82`) altrimenti escluderebbe i notebook; nessuna regola di prezzo cambia; harness `:265` chiede solo `PrezzoFinale ASC` |
| guided2: famiglie miste, `taxonomyRequired`, domande sospese | RIMANDATO, limite | `KeepStoreShoppingDecisionPolicy.vb:221-223`, il client invia solo `st` (`ks-shopping-guide.js:116`): non si risolve con l'ordine; in coda come task separato |
| Test che fissano il sorgente storico | gia fallimenti noti | `known-baseline-failures.txt:3` e `:27` |
| Fatti 1-3 «non verificabili» per ChatGPT | misurati da CODE | `01-probe-before.txt`, test rosso salvato, SQL del LAB (notebook 25, stampanti 33, tablet 10 articoli distinti) |
| Oracolo debole (entrambi) | ACCOLTO | almeno 3 risultati con confine di parola; controlli con l'id del primo (o titolo che inizia con la frase); header «notebook» identico alla misura di prima; «notebook 15», «??», guided2 st=2 senza q, p_basso |
| LLM / «ricerca AI» | RIMANDATO al PO | nessun consumer LLM (Blueprint); API a pagamento solo con il si del PO |

Piano: `search_suggest.aspx.vb` (1) funzione `GuidedHeadProjection(parameters, query)` che aggiunge i parametri `@hp/@hpw/@hdN/@hdwN` (con `EscapeLikeValue`) e restituisce `, <IdTier> AS IdTier, <HeadRank> AS HeadRank`; (2) `BuildOrderBy(filters, guidedKeys)` antepone le due chiavi; (3) BuildSearchResult le usa solo se `guided`; BuildGuided2Result sempre (0/0 senza q). Test `Tools/Test-GuideHeadNounRanking.ps1` riscritto.
Manifest: `search_suggest.aspx.vb`, `Tools/Test-GuideHeadNounRanking.ps1`, registro, Masterplan, decisione.
Oracolo: LAB rosso oggi (B1 x4, B3), verde dopo; statico con mutanti: chiavi tolte, chiavi anche all'header, sinonimi fra le forme, confine di parola tolto, HeadRank prima di IdTier, nessun controllo sulla lista vuota.
Criterio di successo: LAB verde (target, controlli, header identico, casi limite 200), mutanti scoperti, test correlati della ricerca (`Test-SearchSuggestCommercialContext.ps1`) senza nuovi fallimenti, precompilazione.
Limiti: titoli che non iniziano con il tipo di prodotto o con punteggiatura subito dopo la parola («NOTEBOOK,») non salgono; guided2 resta con le domande sospese sulle famiglie miste; header e articoli.aspx al task 4.

Esito: LAB rosso prima (B1 x5, B5, B3) e verde dopo, 15 controlli: notebook, stampante, tablet, cuffie e «notebook 15» con i prodotti chiesti nei primi 3, «prima i meno costosi» e guided2 con notebook, «??» e guided2 senza q HTTP 200, controlli invariati (smartphone: primo ora un titolo «SMARTPHONE ...»), header identico. Sorgente: 6 mutanti scoperti. Test correlati: nessun nuovo fallimento; `Test-ShoppingAssistantKnowledgeEvidence` non compila anche sulla stable b5dc4f0e (aggiunto a `known-baseline-failures.txt`). HOME nel browser a 1280 e 390 px.
