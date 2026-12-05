# Decisione HOME-AI-GUIDE-2A (05/12/2026)

Livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5. Base c265fced. Misure: `01-misure-lab.txt`.

| Punto | Esito | Prova |
| --- | --- | --- |
| Famiglia a 5 livelli separa i prodotti per CPU, pollici, Wi-Fi (fatti 3-4) | ACCOLTO: famiglia = Settore/Categoria/Tipologia | `Knowledge.vb:432-434`; misura: tp 58/77/32 = 1 famiglia a 3 livelli, 6/5/3 a 5 |
| Formato famiglia anche in ricevute e browser (ChatGPT 1, Opus BLOCCANTE) | ACCOLTO | regex a 5 parti `Knowledge.vb:413`, `js:192`; si cambiano tutte e due |
| Tipologia mancante o -1 (ChatGPT 2, Opus) | ACCOLTO: valori <= 0 portati a 0, nessuna domanda se c'e uno 0 in qualunque posizione | oggi solo prefisso `0/` (`Knowledge.vb:230`); `-1` gia rifiutato da regex |
| Ricevute aperte durante il rilascio | ACCOLTO: `CurrentPolicyVersion` 1c.2 -> 1c.3 | id e ricevute legati alla versione (`:237`, `Policy.vb:118,133`) |
| Scelta del tipo per i pool misti (C) | ACCOLTO | server accetta e verifica gia ct/tp (`search_suggest.aspx.vb:207-221`) |
| Scelte filtrate dal resolver, ordine, limite 6, omonimi (Opus CONSIGLIATO, ChatGPT 4) | ACCOLTO | `CatalogTaxonomyResolver.Resolve`; ordine: posizione nel pool (rilevanza), poi conteggio, poi id (cambiato dopo la misura: per conteggio «Alimentatori per Notebook», 43, veniva prima dei notebook); nome uguale -> «(categoria)»; limite dichiarato, link al catalogo gia presente |
| Tipo azzerato a cambio di ricerca/reparto/modalita, mai nella brief v1 (ChatGPT, Opus BLOCCANTE) | ACCOLTO: tipo nello stato `advisor`, non nella brief | v1 rifiuta ct (`:1105`), validatore v1 a 6 chiavi (`js:188,273`); reset negli stessi punti dei criteri (`js:550,561,869,936`) |
| Link al catalogo con ct/tp nel validatore | ACCOLTO | `BuildCatalogUrl` scrive ct/tp (`:885-886`), `js:278-280` confronta |
| Gruppo/Sottogruppo come attributi (B) | RIMANDATO a HOME-AI-GUIDE-2B | etichetta per il cliente (Design Gate), valori «4G/LTE», «NO» ambigui per il parser, varianti (`:283,289`): meccanismo proprio |
| Proiezione da aggiungere (B) | SMENTITO | gia in `AppendSelect` (`:622`) |
| A+C non garantisce una domanda (entrambi) | ACCOLTO come limite | misura: marche 3 (tp58), 3 (tp77), 7 (tp32, oltre 6: nessuna domanda, esito legittimo) |
| Banco che non compila (entrambi BLOCCANTE) | ACCOLTO e fatto prima | 2 righe ferme a prima di #489 (`invalidProjection`, conteggio query 2->1): 981 PASS sul codice invariato |
| REV2 del banco | ACCOLTO: Gruppi/Sottogruppi diversi = famiglia omogenea con domanda; Categorie/Tipologie diverse = tassonomia richiesta | `Test-ShoppingAssistantKnowledgeEvidence.ps1:434-450` |
| 409 non universale (ChatGPT) | CONFERMATO, nessuna modifica | `Guided2Scope` contiene st/ct/tp (`:375-378`) |
| Collisione id Marca da HTML (Opus) | RIMANDATO (preesistente) in 2B | stesso meccanismo delle etichette |
| Isolamento azienda/listino | invariato | scope con database, azienda, listino, IVA (`:375`), nessuna cache |

Piano: `Knowledge.vb` Family a 3 livelli + zero in qualunque posizione + regex ricevute + versione; `search_suggest.aspx.vb` campo `typeChoices` (sempre presente, pieno solo con tassonomia richiesta e tp=0) e testi; `ks-shopping-guide.js` stato `advisor.type`, URL guided2 con ct/tp, validatore (chiave, scelte, ct/tp attesi, famiglia a 3 parti, link catalogo), blocco «Che tipo di prodotto cerchi?», pillola «Tipo: ... ×»; cache-buster `Default.aspx:755`; banco (REV2, fixture a 3 livelli); `ShoppingAssistantProgressiveResults.test.js` fixture a 3 livelli.
Manifest: i 4 file del sito, `Default.aspx`, banco, test JS, `Tools/Test-GuideFamilyQuestions.ps1` (nuovo), registro, Masterplan, decisione.
Oracolo: LAB rosso oggi (tp=58 tassonomia richiesta, nessuna domanda, nessuna scelta), verde dopo: tp=58 e tp=77 domanda «Marca»; q=notebook scelte con tp 58 e al massimo 6, coerenti col resolver; ct/tp incoerenti 400; browser: guida -> tipo -> domanda -> risposta -> risultati; cambio ricerca azzera il tipo; modalita v1 mai con ct. Mutanti: famiglia a 5 livelli, zero solo in testa, scelte senza resolver, tipo non azzerato al cambio di ricerca, validatore senza controllo ct/tp.
Criterio di successo: LAB e browser verdi, banco PASS, mutanti scoperti, test correlati senza nuovi fallimenti, precompilazione.
Limiti: domande solo «Marca» finche non arriva 2B; tipi con piu di 6 marche senza domanda; scelte dai primi 96 candidati; un tenant reale (LAB).

**Esito (05/12/2026).** `Tools/Test-GuideFamilyQuestions.ps1` PASS: sorgente 11 controlli e 5 mutanti (famiglia a 5 livelli, zero solo in testa, scelte senza resolver, tipo non azzerato, validatore senza ct/tp); LAB prima 6 fallimenti, dopo L1-L7 e W1-W6 verdi (domanda «Marca» su tp 58 e 77; «notebook» = 6 tipi, primo «Core i5» perche dati reali hanno notebook anche in un altro settore, «Notebook 15.xx» fra i primi due; 400 su catena incoerente e su v1 con ct; browser a 390 px); mutanti dal vivo famiglia a 5 livelli e tipo non azzerato scoperti. Banco 981 PASS e `-Rev2Only` 78 PASS; `-Rev1Baseline` riproduce per costruzione il difetto storico e resta rosso (documentato nel test). Pulsante del tipo senza numero tra parentesi (il conteggio e del pool, non del catalogo). 11 test correlati senza nuovi fallimenti; `Test-KeepStoreTenantReleasePlan` ora passa e lascia la lista dei fallimenti noti.
