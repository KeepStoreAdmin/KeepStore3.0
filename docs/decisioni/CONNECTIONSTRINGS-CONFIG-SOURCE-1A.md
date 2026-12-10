# Decisione CONNECTIONSTRINGS-CONFIG-SOURCE-1A (L) — base 3a8b3d8f

scelte: livello L | ChatGPT xhigh (eseguita) | revisore Opus (eseguito) | esecutore Opus 5.5 high

Misura di CODE (punto aperto 1): con `<connectionStrings configSource="connectionStrings.config" />` .NET 4.8 (`OpenMappedWebConfiguration`) restituisce `SectionInformation.ConfigSource = connectionStrings.config`, tutte le voci (anche `clear`) e `ElementInformation.Source` = percorso completo del file esterno. Punto aperto 2 chiuso scegliendo i nomi dal modello (sotto), non serve la prova a zero voci. Punto aperto 3: la cifratura e gia «task futuro» per parola del PO; appSettings in coda e detto al PO.

## Punti
1. Sito invariato (anche i 132 binding `<%$ ConnectionStrings %>`, risolti da .NET): ACCOLTO, prova revisori + misura.
2. Sezione cifrata (BLOCCANTE di entrambi): ACCOLTO come STOP. Lo script si ferma con `configProtectionProvider`/`EncryptedData`; il lettore rifiuta la sezione esterna cifrata; `Set-DatabaseProtectedConfiguration.ps1:44` invariato. RSA mai applicata sul server: nessun sito oggi si ferma.
3. Stati univoci (BLOCCANTE Opus, contraddizione ChatGPT): ACCOLTO. configSource = nome esatto, nessun altro attributo, file presente, .NET legge almeno una voce non vuota = GIA FATTO; ogni altra forma = STOP. Nessuna sezione: IGNORATO con -AllIisSites, STOP con -SitePath (niente da generare).
4. Guardia e .gitignore (BLOCCANTE Opus): ACCOLTO. `connectionstrings\.config` tra i nomi privati; regola `.gitignore` senza `/` e insensibile alle maiuscole; casi nel self-test.
5. Permessi del file (BLOCCANTE ChatGPT, CONSIGLIATO Opus): ACCOLTO in forma minima: il temporaneo riceve la DACL del web.config prima del `Move`, poi lo SDDL del file deve coincidere, altrimenti ERRORE senza toccare il web.config.
6. Prova gerarchica (BLOCCANTE ChatGPT, CONSIGLIATO Opus): ACCOLTO in forma minima: la copia di prova usa il NUOVO web.config completo + il file + gli altri file `configSource` dello stesso sito; si confronta l'insieme completo (ordine, nome, provider, valore) letto da .NET nella cartella originale e nella copia; STOP se la sezione e dentro `location`, fuori da `configuration` o compare piu di una volta nel testo. Il confronto vale per l'app radice: le applicazioni figlie non sono bersagli (come PR 829).
7. Ripristino e modifiche concorrenti (CONSIGLIATO entrambi): ACCOLTO. Il manifest registra lo SHA-256 del web.config dopo l'applicazione; `-Restore` rifiuta se e cambiato e cancella il `connectionStrings.config` creato.
8. Identita del database per sito (nessuno l'aveva visto, Opus): ACCOLTO. In uscita per sito: numero di voci, nomi e impronta 16 hex di server+porta+database della voce `EntropicConnectionString`; mai valori. Il manuale vieta di copiare `connectionStrings.config` fra siti.
9. Temporaneo con estensione `.config` (OPZIONALE Opus): ACCOLTO, costo nullo (`ks-tmp-<guid>.config`, bloccato da IIS).
10. Precompilazione (CONSIGLIATO Opus, F ChatGPT): ACCOLTO. Con `configSource` nell'esempio, nomi/provider e valori vietati si leggono da `connectionStrings.config.example`; nessuna delle due fonti = errore.
11. `connectionStrings.config.example` con `clear` e voce vuota: ACCOLTO (modello manuale per il PO).
12. Chiamanti: Email, Meta CAPI, carrello persistente, harness usano il lettore: coperti dai casi del lettore. ACCOLTO.
13. Redirect-* mai col web.config standard; appSettings diversi per sito: ACCOLTO nel manuale e nel report; appSettings in coda (`APPSETTINGS-PER-SITE-1A`), non qui.
14. «Uguale ovunque» detto con precisione (OPZIONALE ChatGPT): ACCOLTO nel manuale.

## Piano e manifest
`web.config.example`, `connectionStrings.config.example` (nuovo), `.gitignore`, `Tools/KeepStoreConfigurationReader.vb`, `Tools/Set-KeepStoreConnectionStringsFile.ps1` (nuovo), `Tools/Test-ConnectionStringsConfigSource.ps1` (nuovo), `Tools/Test-DatabaseProtectedConfiguration.ps1`, `Tools/Test-DatabaseSecretsGuard.ps1`, `Tools/Test-KeepStorePrecompileSafe.ps1`, `docs/KEEPSTORE_SECRET_PROTECTION_STANDARD.md`, registro, Masterplan, `docs/decisioni/`.

## Oracolo e mutazioni
Test-ConnectionStringsConfigSource (script): sposta 2 voci + clear, insieme identico; GIA FATTO; altro nome/attributi = STOP; file presente diverso = STOP, identico = RIPRESA; cifrata = STOP; location = STOP; guasto dopo il file = web.config intatto e ripresa; ACL uguale; -Restore e rifiuto se cambiato; sentinelle per server, utente, password, database mai in uscita. Test-DatabaseProtectedConfiguration: esterno esatto accettato (Source = file), altri nomi/percorsi, esterno cifrato, Source diversa rifiutati. Mutazioni: lettore che accetta ogni nome; script che scrive il web.config prima del file; script che perde `clear`/provider; output col valore; guardia senza il nome.

## Limiti
Nessuna esecuzione sul server da CODE; RSA fuori perimetro; LAB e siti locali restano in linea.

Esito mutazioni: rosse web.config prima del file, `clear` perso, valore in uscita, permessi non copiati, nome privato tolto dalla guardia, nome libero nel lettore (tutti i tre controlli del nome). Equivalente: togliere i due controlli di cifratura del lettore (il lettore rifiuta comunque e la chiave assente non viene creata; i controlli restano come difesa esplicita).
