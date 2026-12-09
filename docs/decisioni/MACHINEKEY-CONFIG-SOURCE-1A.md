# Decisione MACHINEKEY-CONFIG-SOURCE-1A (L | ChatGPT xhigh | revisore Opus | esecutore Opus 5.5 high)

Base: origin/frontend-rebuild 0ef7cd3d (sezione 9 dello standard presente: PR 828). Misura CODE (.NET 4.8, OpenMappedWebConfiguration, chiavi finte): configSource letto; file mancante, `..`, configSource+chiave in linea = errore; RestartOnExternalChanges True.

## Punti
- ChatGPT/Opus "nessun cliente scollegato" SMENTITO: ACCOLTO. Il cambio del web.config riavvia l'applicazione; Session InProc (accesso, contesto PayPal, gettoni VenditeMulticanale legati a SessionID) si perde. Restano validi ViewState e gettoni ordine/checkout (chiavi identiche). Manuale: un'ora di poco traffico.
- "Cookie di accesso" fra i consumer: ACCOLTO (login in Session, dispositivo ricordato senza MachineKey). Testo corretto.
- BLOCCANTE selezione applicazioni + (Opus) ricorsione che aggiunge sezioni MachineToApplication in sottocartelle (500): ACCOLTO. Solo `<physicalPath>\web.config` delle `application` di applicationHost, nessuna ricorsione, percorsi completi deduplicati senza maiuscole; con -AllIisSites solo i web.config che hanno gia una machineKey; aggiunta solo con -SitePath esplicito.
- BLOCCANTE scrittura non transazionale: ACCOLTO in forma minima. Preflight di tutti i siti prima di scrivere; machineKey.config gia presente con chiave in linea = STOP; sezione dentro location o piu di una = STOP; prova su copia temporanea fuori dal webroot letta da .NET con le impronte attese; poi machineKey.config (temp + rinomina, non referenziato = nessun riavvio), poi web.config (temp + File.Replace). Ripristino in ordine inverso. Mutazione con -TestFailAfterFile.
- Copie fuori dal webroot, accesso solo Amministratori e SYSTEM, elenco con impronte: ACCOLTO.
- BLOCCANTE ripristino di chiave compromessa: ACCOLTO come regola (Opus CONSIGLIATO): -Restore rifiuta una copia con impronta bruciata.
- BLOCCANTE HTTP/ACL: RIDIMENSIONATO a CONSIGLIATO (Opus): il file eredita i permessi del web.config, che contiene gia la stringa di connessione; produzione risponde 404 su *.config. Lo script ricorda il controllo GET /machineKey.config = 404 (404.7) sul dominio e sul Default Web Site. Nessuna regola .config nell'esempio (duplicato = 500.19, Opus).
- XmlDocument cambia i byte: ACCOLTO. Si sostituisce solo il testo dell'unico elemento (esattamente una occorrenza, altrimenti STOP), codifica/BOM conservati; controllo XML dopo.
- Tutti gli attributi conservati (compatibilityMode, applicationName, dataProtectorType...): ACCOLTO, copiati nel file tranne configSource.
- Guardia: ACCOLTO. `machinekey.config` fra i percorsi privati (riga 230, diff e artefatti, ogni livello, maiuscole); nei .example il tag ammesso solo una volta e solo nella forma esatta configSource; altrove vietato come oggi. .gitignore senza `/`, maiuscole indifferenti.
- Valori interpolati nel .ps1 (KEY_OR_TOKEN_LITERAL): ACCOLTO, attributi con SetAttribute; impronte bruciate predefinite (16 cifre, non segrete) + parametro -BurnedPrints; il test usa chiavi generate al momento.
- Precompile che oscura "machineKey.config": OPZIONALE, SCARTATO (innocuo).
- Ordine per il PO: prima lo script su ogni sito, poi il nuovo web.config standard. Nel manuale.
- Esecuzione sul server mentre CONSEGNA SERVER e sospesa: decisione del PO, che ha chiesto il task; e configurazione di sicurezza, non pubblicazione del sito. Lo script parte in sola simulazione.

## Piano e manifest
`web.config.example` (riga configSource), `.gitignore`, `Tools/Test-DatabaseSecretsGuard.ps1` (+ casi nel self-test), `Tools/Set-KeepStoreMachineKeyFile.ps1`, `Tools/Test-MachineKeyConfigSource.ps1`, docs (standard sezione 9, registro, Masterplan, decisioni). Nessuna pagina, App_Code o database.

## Oracolo (visto rosso prima)
Cartelle sintetiche: in linea -> file con stesse impronte, web.config uguale salvo la riga (byte), BOM/CRLF; idempotenza; bruciata -> nuova; assente con -SitePath -> aggiunta, con -AllIisSites -> ignorata; collisione, location, doppia -> STOP senza scritture; interruzione dopo il primo file -> sito ancora valido (.NET legge la chiave in linea); -Restore ok, -Restore di copia bruciata rifiutato; nessun valore in output; selezione da applicationHost sintetico senza sottocartelle e senza doppioni. Guardia: esempio esatto PASS, con chiave/attributi extra/doppio REJECT, machineKey.config in qualunque cartella REJECT. Mutazioni: niente controllo bruciata; web.config prima del file; ricorsione; attributo extra accettato; nome file non privato.

Criterio di successo: gate CI PASS, test verde, mutazioni rosse. Limiti: nessuna prova su IIS reale (il PO esegue -WhatIf poi -Apply); i web.config locali e del LAB non cambiano.
