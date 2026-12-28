# Decisione EXPORT-LEGACY-RETIRE-1A (27/12/2026, base 1b238605, livello L)

ChatGPT GPT-6.3 Astra xhigh: eseguita (ha visto solo il pacchetto, non i sorgenti: difetto del mio pacchetto). Revisore Opus 5.5 xhigh: eseguita, SICURO con D1-D3 obbligatori. Esecutore: Opus (Fable non attivo, detto al PO).

## Punti
- D1 / B2 (.vb lasciati sul server) ACCOLTO: `Get-KeepStoreReleaseManifest.ps1` da FAIL se un file eliminato e ancora presente; `Sync-KeepStoreLabSite.ps1` lo mette in quarantena. Quindi sul server si copiano due .aspx e si tolgono due .aspx.vb, con copia di sicurezza dei quattro. Ritorno indietro = rimettere i quattro file.
- D2 (controllo B11) ACCOLTO: verificato in `Test-KeepStoreRetiredPages.ps1`, `$Kept` contiene le due pagine.
- D3 (C02 e C12 di Test-HiddenPrices) ACCOLTO: verificato alle righe 248 e 280.
- D4 / B1 (copertura E1) ACCOLTO: E1 diventa un confronto SQL di codice, EAN e disponibilita su tutto il feed 9301, con un mutante sulla query. Icone: SCARTATO, gia nel banco unitario e nei suoi mutanti.
- D5 (ritorno indietro sul LAB) ACCOLTO: un solo test che dichiara propri i quattro file e rimette i byte originali.
- D6 / C1 (HEAD, POST, no-store) ACCOLTO, stesso test. D7 (commento) RIMANDATO: per una riga di commento non si ripubblica il motore dei feed.
- Cache del 410 SCARTATO: `KeepStoreRetiredPage.vb` manda NoCache e NoStore.
- B3 (consegna indiretta) ACCOLTO come fatto: il ritiro esce con la prima consegna cumulativa. Accettabile: registri 8 su 8 su quattro siti senza letture esterne e parole del PO «si possono anche cancellare, non li uso piu».
- C2 (il ritorno indietro rimette prezzi vecchi) ACCOLTO: solo come rimedio d'emergenza, scritto nei documenti.
- Versioni vecchie del gestionale installate, entropic: NON VERIFICATI, coperti dalla decisione del PO.

## Piano e manifest
Modificati: export.aspx, export_csv.aspx (sola direttiva del ponte); Test-KeepStoreRetiredPages, Test-ExportFeedEngine, Test-ExportFeedExamples (+ .Site), Test-HiddenPrices, Test-LabSiteGuard; documenti.
Eliminati: export.aspx.vb, export_csv.aspx.vb; Test-ExportFeedRepair, Test-ExportSqlParams, Test-FeedDescriptionIcons.
Nuovo: Test-ExportLegacyRetired.ps1 (HTTP sul LAB).
Nessuna modifica a database, feed.aspx, gestionale. Le righe dei vecchi feed nel database NON si toccano.

## Oracolo e mutazioni
Rosso sulla base (200 con importi), verde dopo. Mutazioni: code-behind rimesso, .vb rimasto, esclusione tolta, stato 200, giacenza letta male dalla query del motore.

## Criterio di successo e limiti
Test pertinenti verdi, CI verde sullo SHA esatto, canonica allineata. Limite: registri di 7 giorni; il LAB non prova IIS di produzione. Gate di certezza: PASS.
