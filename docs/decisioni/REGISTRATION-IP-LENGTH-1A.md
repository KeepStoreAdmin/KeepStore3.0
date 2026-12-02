# Decisione REGISTRATION-IP-LENGTH-1A (L, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Punti aperti di Opus chiusi con misure: corpo di `Newlogin` (LAB, letto) usa `parUltimoIp` solo in `login.UltimoIp`; su `taikun` il PO ha cambiato solo l'intestazione (schermata SQLyog: `CREATE ... parUltimoIp VARCHAR(45)`, corpo invariato, LAB copia di taikun del 26/11); sessione del sito strict: R20 del task precedente (nome utente di 51 caratteri) faceva fallire `Newlogin` sul codice vecchio, quindi gli argomenti di CALL si assegnano in modo strict.

| Punto | Esito | Prova |
|---|---|---|
| Lettura della capacita con un comando separato, prima di costruire `Newlogin` | ACCOLTO (BLOCCANTE di entrambi) | `registrazione.aspx.vb:1061-1070`: `cmd` gia a meta; `Using` + `ExecuteScalar`, transazione `cmd.Transaction` |
| `SPECIFIC_SCHEMA = DATABASE()`, `ROUTINE_TYPE = 'PROCEDURE'` | ACCOLTO | schema unico, piu database sullo stesso server |
| Capacita positiva rispettata (al massimo 45); sconosciuta (nessuna riga, NULL, errore) = 15 | ACCOLTO | ChatGPT e Opus; 15 = comportamento di oggi |
| IP con zona fino a 50 caratteri = NULL | ACCOLTO | tetto 45 della colonna anche dentro `Fit` |
| IP vuoto o non valido = NULL senza leggere | ACCOLTO | OPZIONALE ma gratuito |
| Visibilita di `PARAMETERS` con `EXECUTE` | CONFERMATO da Opus (documentazione MySQL 8 e connettore che la legge gia); se non visibile = 15 | R25 sul LAB |
| Oracolo: funzione pura provata compilandola, casi limite e mutazioni vere | ACCOLTO | nuovo `App_Code/KeepStoreClientIpFit.vb` |
| S17 e M26 riscritti | ACCOLTO | `Test-NewsletterRegistration.ps1:104,135` |
| Ripristino del LAB come BLOCCANTE | SCARTATO come blocco, ACCOLTO come cura | ricreazione gia provata: stessa impronta f895860b..., DEFINER e sql_mode; nel test: controllo all'avvio, ripristino nel finally, registrazione di controllo dopo |
| DDL temporaneo sul LAB nel manifest | ACCOLTO | dichiarato sotto |

Piano: `App_Code/KeepStoreClientIpFit.vb` (nuovo: `EffectiveCapacity`, `Fit`), `registrazione.aspx.vb` (`AggiungiLogin` calcola l'IP prima di costruire il comando; `ReadNewloginIpCapacity` con comando proprio). Test: `Tools/Test-NewsletterRegistration.ps1` (U01-U08 sulla funzione pura compilata, S17 nuovo, R24 a 15 -> NULL, R25 a 45 -> IPv6 esatto, R25b dopo il ripristino -> registrazione riuscita).
Mutazioni (comportamento): tetto 45 tolto da `Fit`; capacita sconosciuta = 45; `Math.Min` tolto; capacita < 7 sostituita con 15. Sorgente: `DATABASE()` tolto; lettura col `cmd` condiviso.
LAB (solo prova): `Newlogin` ricreata a 45 e rimessa a 15 con lo stesso testo; guardia sull'impronta del corpo.
Limiti: IPv6 reale non provabile dal LAB (stub dell'indirizzo nella sola copia LAB); colonna `login.UltimoIp` 45 presupposta come gia fa `LoginAccessAuditRecorder`. Nessun database del cliente toccato da questo task.
Gate di certezza: PASS.
