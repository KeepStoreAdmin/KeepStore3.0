# Decisione SITE-PERF-2C4 — scheda: «Spesso acquistati insieme» senza i LIKE su tutto il listino (M)

scelte usate: livello M | ChatGPT xhigh | revisore Opus | esecutore Opus 5.5. Resta M: senza cache non c'e nessuna nuova chiave azienda/listino (motivo del CONSIGLIATO L di ChatGPT decaduto).

| Punto | Esito | Prova |
| --- | --- | --- |
| Cache 120 s fra richieste (ipotesi A) | SCARTATO | testo vecchio, nuove righe mancanti, errore=vuoto, carichi concorrenti (ChatGPT, Opus); lettura per richiesta ~75-130 ms misurata |
| Lettura UNA volta per richiesta, solo se code/description hanno parole | ACCOLTO | sezione 7; flag `_companionTextIndexLoaded` |
| D «mai articoli in piu» | SMENTITO, corretto | con sovrainsieme e stessi dati nella stessa richiesta l'insieme prima del LIMIT e identico; nessuna cache = nessun testo vecchio |
| B regola del sovrainsieme (Opus c1) | ACCOLTO regola F | per campo: maiuscolo ASCII, si tengono solo `[A-Z0-9]`; testo con caratteri > 0x7F scomposto NFKD, segni/formato/simboli tolti, lettere o cifre senza forma ASCII = riga sempre candidata (la prima regola, ogni non ASCII = candidato, dava 1.127-1.221 candidati sulle descrizioni italiane e quindi sempre il ripiego); F contiene entrambe le forme del LIKE (togliere caratteri aggiunge corrispondenze). Collazione misurata `utf8mb4_0900_ai_ci` su tutti i 6 campi; tab e CHAR(1) non ignorati dal LIKE (misura 0) |
| Non riusare `NormalizeAffinityText` sui campi | ACCOLTO | toglie HTML (VB:1149) |
| Stesse parole del SQL (Opus) | ACCOLTO | `BuildTokenWhere` restituisce l'elenco usato (prime 10 valide) |
| Caricamento fallito (ChatGPT, Opus) | ACCOLTO | Try/Catch locale -> Nothing -> query di prima senza `v.id IN` |
| > 1000 candidati | ACCOLTO | query di prima |
| `NOT (v.id=?id AND v.TCid=?currentTcid)` letterale | ACCOLTO | invariato, nessun filtro anticipato |
| `v.TCid DESC` nell'ORDER BY | RIMANDATO | cambierebbe l'ordine di oggi; pari merito fra TCid dello stesso id dichiarati fuori dalla parita (oggi gia non deterministici) |
| taglia/colore | invariati | fuori perimetro (2 e 3 LIKE, premessa corretta) |
| Oracolo: TCid, baseline obbligatoria, status, visite, flag reali | ACCOLTO | T corretto (L00, L05, L06, U04-U11b); regex TCid gia giusta (Opus) |
| Oracolo SQL differenziale (Opus CONSIGLIATO) | ACCOLTO in forma ridotta | unitario sulla regola F + parita HTML 21 schede; LAB senza TCid>0 (limite) |
| Manifest + `App_Code/PdpCompanionTextIndex.vb` | ACCOLTO | |

**Piano.** Nuovo `App_Code/PdpCompanionTextIndex.vb` (righe id + tre stringhe per gruppo campi in forma F con separatore, flag non ASCII; `FindCandidateIds(tokens, code, descr, variant)` id distinti crescenti). `articolo.aspx.vb`: `BuildTokenWhere` riempie un elenco delle parole usate; `AddCompanionCandidates` per code/description: indice della richiesta (lettura sulla stessa connessione, Try locale), candidati; 0 candidati = nessuna query; >1000 o indice Nothing = query di prima; altrimenti stessa query + `AND v.id IN (?cand0..)`.

**Oracolo.** `Tools/Test-PdpCompanionSearch.ps1` (unitario U01-U15, statico S01-S08, LAB L01-L06 con baseline della stable). Mutazioni: ramo non ASCII tolto; forma compatta (si tengono '-'); descrizioni escluse dalla passata code; `v.id IN` tolto (tempo); WHERE LIKE tolto (S03); catch locale tolto (S08).

**Successo.** 21 schede uguali alla stable; mediane 21733 e 19895 <= 0,40 s (soglia corretta dopo la misura: la lettura dell'elenco costa ~95 ms). **Limiti:** LAB, un database, nessun TCid > 0 nel listino; pari merito fra TCid; ricerca del catalogo fuori (resta SITE-PERF-2C).

## Esito

A, SOURCE (12/12/2026). Test-PdpCompanionSearch rosso sulla stable 62b2c057 (U00, S01-S08, L04), verde dopo; 6 mutazioni rosse (non ASCII, forma compatta, descrizioni nella passata code, filtro `v.id IN`, WHERE LIKE, catch locale). LAB con fotografia della stable e visite ripristinate: 21 schede uguali; id 21733 0,88 -> 0,34-0,38 s, id 19895 0,45 -> 0,30 s; candidati 6-148 per passata, lettura dell'elenco ~95 ms. Correlati: Test-PdpBundleTotal, Test-PdpBundlePriceGap verdi. Non pubblicato: file `App_Code/PdpCompanionTextIndex.vb` (nuovo), `articolo.aspx.vb`.

**Nota SITE-PDP-COMPANION-INDEX-CACHE-1A (16/12/2026).** La cache fra richieste resta scartata (impronta CRC32 con falsi uguali, impronta robusta 28-47 ms). Il testo dell'indice si legge ora dagli articoli abilitati con la variante del magazzino 1 (sovrainsieme delle righe della vista di ogni listino, 81 -> 50 ms); deve restare un sovrainsieme di `vsuperarticoli`: `Test-PdpCompanionSearch` L07 lo misura.
