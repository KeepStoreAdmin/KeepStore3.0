# Decisione HOME-AI-GUIDE-REQ-1A (03/12/2026)

Livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5. Base c5ab861e.

| Punto | Esito | Prova |
| --- | --- | --- |
| Riordino in VB sulle 97 righe gia lette (ipotesi B) | SCARTATO (entrambi) | non recupera il 98°; l'harness vuole ` LIMIT 6` (`SearchSuggestCommercialContextHarness.vb:243,259`) |
| Chiave `ReqScore` in SQL prima del LIMIT (Opus) | ACCOLTO | `REGEXP_LIKE` sulla vista provato sul LAB, collation utf8mb4_0900_ai_ci |
| Primo termine scartato (ipotesi A) | SMENTITO (entrambi) | tutti i termini utili sono requisiti («16gb notebook») |
| Contesto legato al numero (RAM, disco, pollici) | ACCOLTO (BLOCCANTE di entrambi) | «ram» si espande in «gb, ssd» (`search_suggest.aspx.vb:984-985`); modelli dedicati; «ddr3l 8gb» coperto |
| Confine sulle cifre («i5» in «i5-1035G1», non in «i50»; «24» non in «240hz») | ACCOLTO | `@tw '% 24%'` trovava «240hz» |
| Parole alfabetiche «contiene» (Opus) | ACCOLTO | un confine di parola perderebbe «2xHDMI» |
| Requisiti dai termini scritti dal cliente, non dai sinonimi | ACCOLTO | i sinonimi erano la causa del difetto |
| Prova dal server fino a `validate`, card e confronto | ACCOLTO (BLOCCANTE di entrambi) | `validate` scartava proprieta nuove (`ks-shopping-guide.js`); forma `{matched,unverified,exactCode}` invariata |
| Testo completo delle descrizioni, non quello accorciato | ACCOLTO | 180 e 80 caratteri |
| Varianti `TCId>0` con prova da Descrizione2 = `ambiguous` | ACCOLTO | la descrizione lunga e del prodotto padre |
| guided2 senza `ReqScore` | ACCOLTO (Opus) | parametro separato in `BuildOrderBy` |
| Cache-buster `Default.aspx` | ACCOLTO (Opus) | manifest allargato |
| «Touch screen : No» soddisfaceva «touch» | ACCOLTO (trovato da CODE nella prova visiva) | controllo di negazione in ogni modello alfabetico, verificato su MySQL, test U15 e mutante MT7 |
| Escludere o solo ordinare | solo ordinare (CODE) | escludere puo lasciare la guida vuota; la card dice quali requisiti mancano |

Esito: LAB rosso prima (RAM 16, monitor 24", prima i meno costosi, prova assente) e verde dopo, 15 controlli: «notebook 16 gb ram», «16gb notebook» e «notebook 16gb» con prima i meno costosi danno 5 notebook da 16 GB; «monitor 24 hdmi» 5 monitor 24"; «notebook i5 8gb» 4 i5 con 8 GB; controlli con il primo invariato; header identico; `requirements` solo nella guida. Sorgente: 17 prove sul riconoscitore e 7 mutanti scoperti. Tempi (mediana, 4 richieste): prima 2,1-3,5 s, dopo 2,0-2,9 s, nel rumore. Limiti: sinonimi e accenti diversi dai dati non si riconoscono; «economico» e «per studente» restano a HOME-AI-LLM-1A; file non pubblicati.
