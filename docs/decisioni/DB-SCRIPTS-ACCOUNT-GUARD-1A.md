# Decisione DB-SCRIPTS-ACCOUNT-GUARD-1A (portato da S a L su ChatGPT e Opus; ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Richiesta del PO (03/12/2026): gli script devono valere solo con `ks_taikun` su `taikun`; il preflight eseguito come `adminroot` diceva OK. Misure di CODE sul LAB: `CREATE TABLE` con `DEFAULT (HEX(RANDOM_BYTES(24)))` e `CHECK` funziona dentro `PREPARE`; il confronto normale di `CURRENT_USER()` non distingue le maiuscole (`KS_CLAUDE_LAB` = `ks_claude_lab`), quello `BINARY` si; con `--force` il client prosegue ed esce con 0, quindi il rifiuto si riconosce dal nome dell'errore e dallo stato invariato.

| Punto | Esito | Prova |
|---|---|---|
| Parametri dichiarati `taikun`/`ks_taikun` in testa a ogni blocco (anche sola lettura) | ACCOLTO | regola schema unico (parametri in testa) |
| Ogni scrittura in `PREPARE` con il controllo completo ripetuto (niente `@ks_go` vecchio) | ACCOLTO (BLOCCANTE di ChatGPT e Opus) | G1-G6 con il client in `--force`: nessuna scrittura |
| Confronto `BINARY`, `COALESCE(DATABASE(), '')`, parametro NULL = stop | ACCOLTO | misura maiuscole; G4 |
| Preflight: prima `DatabaseOk`/`AccountOk` senza leggere `aziende`, poi lo stop | ACCOLTO | Opus |
| Rotazione: `@ks_azienda = NULL` da compilare, `ROW_COUNT()` subito dopo `EXECUTE` | ACCOLTO | G7, G8 |
| Rollback: conferma consumata prima del controllo | ACCOLTO | G5, K9 |
| `-Force` nello strumento del LAB solo su richiesta | ACCOLTO | Opus, punto (1) provabile |
| Script `dati` sugli altri database: Enzo cambia solo le due righe dei parametri | DECISO | regola schema unico; precedente dei feed |
| Routine e trigger (non in `PREPARE`): controllo in testa + «Halt on error», scritto in AGENTS | ACCOLTO | AGENTS:317 |
| Vecchie consegne (newsletter, ordini) | RIMANDATO | gia eseguite; la regola vale per ogni script nuovo |
| Due server con lo stesso nome di database e utente | LIMITE | il preflight mostra `@@server_uuid` |

Mutazioni: controllo sempre vero, AND->OR, confronto non binario, scrittura fuori dal controllo (statiche, 4) + G1-G6 sul LAB. Gate di certezza: PASS.
