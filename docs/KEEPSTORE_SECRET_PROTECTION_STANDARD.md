# KeepStore — standard comune di protezione dei segreti

Decisione PO: 2026-10-20. Task: `KEEPSTORE-SECRET-STANDARD-CONTRACT-1A`, DOCS-ONLY.
Questo e il contratto tecnico canonico per sito, gestionale e configurazioni. La regola permanente di applicazione vive in [AGENTS](../AGENTS.md); stato e priorita in [START_HERE](KEEPSTORE_START_HERE.md) e [PRODUCT_ROADMAP](KEEPSTORE_PRODUCT_ROADMAP.md). Nessuna migrazione e autorizzata da questo documento.

## 1. Ambito, autorita e stati

Prima di cambiare password/token, form credenziali, connessioni o consumer esterni, classificare il dato e consultare questo contratto e la mappa del paragrafo 7. Esaminare soltanto le superfici coinvolte nel manifest, aggiungendo progressivamente quelle incontrate. Vietate nuove persistenze in chiaro, funzioni crittografiche isolate e conversioni automatiche fuori scope. Non richiedere al PO un promemoria della regola.

| Stato | Significato e situazione corrente |
| --- | --- |
| CURRENT IMPLEMENTED | E-mail: `EmailCredentialStore.vb`, DPAPI LocalMachine, envelope KSEMAIL1 e CredentialReference dpapi-v1; deposito esterno alla webroot, scope identita database/azienda/scopo. #362: lettore strumenti e protezione esplicita RSA disponibili nel sorgente, non configurazioni operative cifrate dal batch. |
| TARGET APPROVATO | KSAES2 come destinazione comune dei segreti reversibili; adattatore Protected Configuration per connectionStrings; contratto interoperabile sito/gestionale. Decisione progettuale, non runtime installato. |
| DA IMPLEMENTARE | Specifica crittografica completa, componente condiviso, adattatori, adeguamento Tools, distribuzione chiavi, migrazione e prove dei consumer pertinenti. |
| DEPLOYED | Richiede evidenza per ambiente/tenant/versione. Lo storico Taikun e-mail DPAPI attesta soltanto i flussi web TRANSACTIONAL indicati nel Masterplan; non altri tenant o INVIADOCUMENTI. Nessun deploy KSAES2 attestato. #362 CHIUSA A / SOURCE INTEGRATED, nessun deploy implicito. |

`EMAIL_CONNECTION_VERIFIED` e un esito SMTP (TLS, autenticazione e QUIT, senza invio), non una funzione crittografica. L'evidenza non attesta la protezione di altre credenziali.
Il runtime e-mail attuale e gli strumenti RSA rimangono invariati fino a un intervento autorizzato specifico.

## 2. Segreti riutilizzabili — target KSAES2

DB, SMTP, API e altri servizi richiedono un valore protetto reversibile o un riferimento opaco al deposito protetto, mai la riproposizione del segreto al client. Il target PO e AES-256-CBC con HMAC-SHA256, secondo Encrypt-then-MAC, chiavi separate per cifratura e autenticazione, salt e IV casuali, versione della chiave e contesto autenticato.

- Riutilizzare un nucleo comune o un contratto interoperabile tra C# e VB.NET con vettori di test comuni. Nessuna copia di AES_Encrypt nelle pagine. Questa decisione non autorizza introdurre C# o nuove librerie nel runtime WebForms/VB.NET.
- Autenticare envelope e contesto atteso prima di decifrare o usare il plaintext; verificare il tag senza confronti dipendenti dal contenuto. Associare il contesto atteso dal consumer autorevole, non fidarsi del solo contesto dichiarato nel payload.
- Un KSAES2 malformato, non autenticato, di versione sconosciuta o di scope errato fallisce chiuso: nessun tentativo automatico AES storico, DPAPI alternativo o plaintext.
- Quando il componente di un ambito sara implementato e adottato, tutte le nuove scritture di quell'ambito useranno il formato finale. Letture legacy soltanto mediante percorso esplicito, limitato e revisionato nel mandato di migrazione, mai dopo un KSAES2 invalido.
- Separare scope e chiavi per installazione/tenant/scopo; sistema comune non significa chiave comune fra clienti. Le chiavi restano fuori dai dati protetti, dal repository, dai template e dal client, con accessi minimi.
- DPAPI puo custodire localmente materiale chiave; non e il formato interoperabile del dato. LocalMachine non sostituisce le ACL e non garantisce portabilita del recupero.
- Versionare formato e chiavi senza cancellare le chiavi necessarie ai dati ancora validi. Errori sanitizzati, nessun segreto in log, argv, stdout, transcript, HTML/JSON o temporanei non protetti. Nessuna promessa di azzeramento totale delle stringhe CLR.
- Recupero: backup cifrato separato, responsabilita e ACL definite, ripristino verificato sul contesto destinatario prima dell'adozione. Il vecchio segreto esposto non e rollback permanente; invalidazione delle credenziali resta un intervento operativo distinto.

**DA FORMALIZZARE PRIMA DELL'IMPLEMENTAZIONE:** layout binario/envelope e codifica, lunghezze e limiti, padding, derivazione delle chiavi e ruolo/parametri del salt, sorgente casuale, composizione autenticata di versione/key-id/IV/ciphertext/contesto, serializzazione canonica del contesto, politica versioni e ciclo di vita chiavi. Il nome KSAES2 non dimostra che tale specifica sia completa. Nessun parametro storico e inventato qui.

Prima dell'adozione serviranno vettori comuni C#/VB.NET, rifiuto delle manomissioni di ogni elemento autenticato, chiave/versione/scope errati, input malformati e limiti, assenza di fallback e perdite nei messaggi, recupero e compatibilita dei consumer reali. Sono requisiti futuri, NON prove eseguite da questo task.

### Riferimento AES storico

Il mandato PO descrive `AesUtility(1).cs`: AES-256-CBC, SHA256(key), IV casuale anteposto e Base64; decrypt con tentativo automatico del formato storico; HMAC assente. E un riferimento di compatibilita, non il componente da distribuire invariato e non KSAES2. In questo task non e attestata la lettura diretta dell'allegato ne calcolato un suo hash.
Il link di conversazione condivisa non era leggibile nella sessione ChatGPT secondo il mandato: non ne e attestata la lettura integrale. La decisione KSAES2 e recepita dall'autorizzazione PO corrente, senza attribuire prove a quel link.

## 3. Password di autenticazione utenti

Una password usata per verificare il login richiede hashing dedicato per password, con salt e costo adeguati al sistema approvato; non KSAES2 reversibile e non SHA-256 semplice. L'uniformita riguarda classificazione, interfaccia, autorizzazione, errori e gestione del ciclo di vita. Login/reset/schema e relativo legacy restano invariati in questo task; non si dichiara gia migrata l'autenticazione. Un eventuale intervento segue contratto auth, manifest e autorizzazione propri.

## 4. Configurazione DB e bootstrap

Preservare il contratto delle pagine:

```vb
ConfigurationManager.ConnectionStrings("EntropicConnectionString")
```

TARGET: un adattatore `ProtectedConfigurationProvider` protegge la sezione `connectionStrings` riutilizzando il nucleo comune; risoluzione/decrittazione trasparenti tramite le API native .NET Framework. Nessun secondo resolver o riscrittura delle connessioni nelle pagine. `Password=<ciphertext>` non e una password direttamente decifrabile dal provider MySQL.

Dipendenze da risolvere insieme prima dell'adozione:

1. Provider e dipendenze caricabili prima della lettura della configurazione; packaging e bootstrap compatibili con Web Site .NET Framework 4.8, senza presumere la disponibilita anticipata di App_Code.
2. Materiale chiave accessibile prima di aprire il DB, senza query al medesimo DB; scope installazione/scopo disponibile al bootstrap. Configurazione condivisa non implica poter usare una chiave tenant richiesta prima che il tenant sia risolto.
3. Adeguare `Tools/KeepStoreConfigurationReader.vb`, oggi limitato al provider protetto RSA, caricatore, wrapper, tool di protezione e consumer e-mail/cleanup/parity, con prove reali di lettura protetta. Il supporto attuale a configurazioni esplicite non protette non e un fallback da decrypt fallito.
4. Preservare nome connessione, provider dati, server/porta/database e identita derivate per e-mail e carrello. Nessun cambio di host/account o logica commerciale implicito.
5. Template senza segreti o key material; configurazione operativa privata preservata, mai sovrascritta da template o pacchetto. Test sintetici senza credenziali/chiavi operative.

Dal 2026-12-10 la sezione puo stare nel file esterno `connectionStrings.config` (sezione 10): le API native la risolvono uguale, il lettore degli strumenti la accetta solo in chiaro e con quel nome esatto, e il futuro adattatore dovra cifrare quel file.

RSA resta l'implementazione software esistente della #362, non il nuovo formato comune target. Nessuna nuova attivazione RSA operativa automatica; un futuro mandato dovra scegliere esplicitamente il percorso coerente con il target e gestire la transizione. Non riaprire #362 ne dichiarare che abbia cifrato il web.config operativo.

## 5. Schermate e handoff Enzo

Specifica funzionale da adottare nel gestionale e nelle superfici pertinenti; non un pannello gia implementato:

- Mostrare credenziale configurata/non configurata e stato della verifica; input nuova credenziale mascherato, mai precaricato.
- Sostituzione esplicita con conferma quando pertinente. Campo vuoto significa nessuna sostituzione, mai cancellazione implicita; la revoca e un'azione distinta dal salvataggio.
- Valore salvato mai restituito in HTML, JSON o campi nascosti; nessuna chiave master al client. Mascherare un input non cifra il dato nel database.
- Verifica server-side pertinente al consumer, con esito e codice sanitizzati, senza messaggi raw. Verificare autorizzazione del soggetto e isolamento tenant; nessuna identita database/azienda/scopo arbitraria dal client.
- Nel DB conservare il valore protetto o un riferimento opaco secondo il contratto del consumer; l'e-mail corrente continua a usare CredentialReference e deposito DPAPI esterno.
- Enzo riusa il contratto comune; origine configurazione, distribuzione/custodia chiavi e identita del processo devono essere specificate nel futuro handoff. Non presumere un servizio gia esistente; nessun nuovo servizio IIS/infrastruttura da questa decisione.

Il [manuale e-mail Enzo](MULTIPROVIDER_TENANT_EMAIL_CONFIG_ENZO.md) resta il riferimento del dominio e delle operazioni SMTP consentite. INVIADOCUMENTI e la distribuzione gestionale non diventano certificati per effetto di questa specifica.

## 6. Applicazione progressiva e focus

Ogni task pertinente: classificare la finalita, consultare mappa/contratto, dichiarare CURRENT/TARGET e aggiornare solo le superfici del manifest, conservando compatibilita e gate operativi. Se la specifica/componente necessario manca, non improvvisare crittografia: esplicitare la dipendenza circoscritta prima della modifica pertinente.
Nessuna scansione generale, dump o ricerca di credenziali reali. Riutilizzare finding e mappa esistenti; niente conversione massiva, avvisi o bonifiche ripetuti sulle esposizioni pregresse e nessun blocco delle funzionalita indipendenti. La decisione PO non dichiara bonificate o invalidate credenziali storiche.

#362 CHIUSA A / SOURCE INTEGRATED al commit `76d97a2c004f7661b61e66d6f744f1fb7e8d1231`; hardening operativo non completato implicitamente. `TENANT-RELEASE-PACKAGE-1A` SOSPESO PER DECISIONE PO: manifest, rilevatore e guida conservati; nessuna esecuzione o rigenerazione richiesta ora.
Prossimo batch funzionale resta `SHOPPING-ASSISTANT-GUIDED-ENTRY-1A`, NON AVVIATO, con nome/privacy e due merceologie da definire/approvare nel relativo mandato. Nessun micro-task di audit viene creato da questo documento.

## 7. Mappa progressiva senza valori

Questa mappa riusa superfici note; non e un nuovo censimento e non contiene valori, identificativi operativi di account o riferimenti reali a credenziali.

| Ambito | File/campo gia noto | Consumer | Protezione corrente | Destinazione | Dipendenze | Task/stato |
| --- | --- | --- | --- | --- | --- | --- |
| Nucleo DPAPI comune | App_Code/KeepStoreDpapiSecretDeposit.vb (DPAPI-SECRET-CORE-1A) | Depositi protetti: SMTP web (v1 su file, v2 nel database); poi token Meta CAPI (META-CAPI-1B) | DPAPI LocalMachine; dominio = header 8 byte ASCII + etichetta versionata `KeepStore.<parti>.v<n>` senza "\|"; entropia SHA256(UTF8(etichetta \| contesto grezzo)); envelope header+blob; esiti Ok/Formato/DPAPI/Payload; cattura solo CryptographicException | Nucleo KSAES2 quando specificato | Specifica KSAES2; lo script `Tools/Set-EmailTransportCredential.ps1` ha ancora una seconda implementazione PowerShell dello stesso formato (debito, verificato da prova incrociata PS<->VB in `Tools/Test-KeepStoreDpapiSecretDeposit.ps1`) | CURRENT implementato (SOURCE); unica sede ammessa di ProtectedData nel runtime |
| Token Meta Conversions API | file `C:\ProgramData\KeepStore\MetaConversions\<identita database>\<azienda>\<pixel>.bin` (nessun campo nel database) | App_Code/KeepStoreMetaConversions.vb (`KeepStoreMetaConversionsCredential.Read`, letto a ogni invio) | DPAPI LocalMachine tramite il nucleo comune (dominio KSMCAPI1 / KeepStore.MetaConversionsToken.v1, contesto identita\|azienda\|pixel); deposito con `Tools/Set-KeepStoreMetaConversionsToken.ps1` (ponte VB compilato in memoria coi file del sito, nessuna seconda implementazione del formato; file in sola lettura ai pool indicati, cartelle solo Amministratori e SYSTEM) | Nucleo KSAES2 quando specificato | Specifica KSAES2; prova di lettura con l'identita reale del pool non eseguita (serve un account di prova) | CURRENT implementato (SOURCE, META-CAPI-1B e 1C); nulla depositato su un server |
| SMTP web | App_Code/EmailCredentialStore.vb; aziende_email_transport.CredentialReference | Resolver e trasporto e-mail tenant-scoped | DPAPI LocalMachine tramite il nucleo comune (dominio KSEMAIL1 / KeepStore.EmailCredential.v1, formato storico invariato), dpapi-v1; scope DB/azienda/scopo. Dal 27/12/2026 anche dpapi-v2 (KSEMAIL2 / KeepStore.EmailCredential.v2): busta cifrata nella colonna stessa, legata a nome del database, azienda, scopo, server, porta, protezione e utente; scritta solo da `/posta-negozio.ashx`; nessun ripiego fra i due formati | Nucleo KSAES2 con riferimento/deposito protetto | Specifica, custodia chiavi, interoperabilita, migrazione autorizzata | CURRENT implementato; target da implementare; deploy solo nei limiti del Masterplan |
| Configurazione DB | web.config: connectionStrings/EntropicConnectionString | ConfigurationManager; App_Code/SearchSuggest.vb | File privato non versionato; nessuna cifratura operativa attestata dal Batch A | Adattatore Protected Configuration KSAES2 | Bootstrap senza DB, provider caricabile, chiavi, Tools e prove | #362 CHIUSA A / SOURCE INTEGRATED; adattatore DA IMPLEMENTARE |
| Strumenti DB | Tools/KeepStoreConfigurationReader.vb e Import-KeepStoreConfigurationReader.ps1 | Provisioning/verifica e-mail, cleanup carrelli, bulk/parity | API .NET; protezione RSA supportata; input esplicito non protetto compatibile | Lettura protetta col nuovo adattatore, fail-closed | Compilazione/wrapper/tool RSA e prove dei consumer reali | #362 integrata; adeguamento futuro non eseguito |
| Login utente | login.aspx.vb / Page.master.vb; superfici reset e contratto auth/hash legacy | Autenticazione storefront | Verifica password legacy invariata; guard POST/origine aggiuntivo, distinto dalla protezione del segreto | Hash per password dedicato, non AES reversibile | Contratto auth/reset, compatibilita e migrazione autorizzata | LOGIN-POST-ORIGIN-GUARD-1A candidato SOURCE ONLY: nessun nuovo hash/cifratura/token; migrazione password e rigenerazione sessione restano aperte |
| Dispositivo ricordato (Â«Resta collegatoÂ») | App_Code/KeepStoreStaySignedIn.vb e KeepStoreStaySignedInWeb.vb; cookie `__Host-KeepStoreStay`; tabella `login_remembered_devices` (TokenHash, CredentialStamp) | Page.master.vb (ripristino), login.aspx.vb, logout.aspx.vb, password.aspx.vb | Codice casuale di 32 byte solo nel cookie (Secure, HttpOnly, SameSite=Lax); nel database solo SHA-256 legato a database e azienda e HMAC-SHA256 delle credenziali; primitive del framework; nessun valore nei registri | Invariata (token opaco, non segreto riutilizzabile: non KSAES2) | Chiave `KeepStore.StaySignedIn.Enabled` e tabella create dal PO | #566 fase 1, AUTH-STAY-SIGNED-IN-2B fase 2: SOURCE, spento per default |
| Gestionale/INVIADOCUMENTI | Origine configurazione del consumer esterno non attestata | Gestionale e processo esterno | Non certificata dal runtime web | Contratto interoperabile comune e UI del paragrafo 5 | Responsabile Enzo, identita processo, distribuzione chiavi, prove e rollback | Specifica funzionale; nessuna implementazione/deploy attestati |

Aggiungere solo la superficie effettivamente incontrata nel task pertinente (inclusi eventuali token/API); nessuna affermazione di copertura completa della piattaforma. machineKey e riscrittura della cronologia restano perimetri separati, senza rotazioni implicite.

## 8. Fonti e limiti

Fonti normative di progetto: mandato PO corrente, [AGENTS](../AGENTS.md), [Masterplan](KEEPSTORE_MASTERPLAN_OPERATIVO.md), [runbook DB](KEEPSTORE_DB_CREDENTIALS_HARDENING_RUNBOOK.md) e [manuale e-mail](MULTIPROVIDER_TENANT_EMAIL_CONFIG_ENZO.md). Riscontri sorgente mirati: EmailCredentialStore per DPAPI/envelope/scope; KeepStoreConfigurationReader per il vincolo RSA. Nessun test operativo o lettura di segreti da questo task.

Riferimenti esterni consultati 2026-10-20:
- L'estensione tramite provider personalizzato e prevista da [Microsoft: Implementing a Protected Configuration Provider](https://learn.microsoft.com/en-us/previous-versions/aspnet/wfc2t3az%28v%3Dvs.100%29); non prova che l'adattatore KeepStore esista.
- L'integrita da accompagnare alla cifratura CBC e discussa in [OWASP Cryptographic Storage](https://cheatsheetseries.owasp.org/cheatsheets/Cryptographic_Storage_Cheat_Sheet.html); non certifica la specifica KSAES2 ancora incompleta.
- La distinzione tra hashing delle password e cifratura reversibile segue [OWASP Password Storage](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html). Scelta e parametri implementativi restano nel futuro mandato auth.

Il contratto approvato non equivale a implementazione revisionata, test superati o DEPLOYED. Non dichiarare tutti i segreti del sistema bonificati.

## 9. machineKey dei siti (decisione PO 2026-12-09, PERMANENTE)

**Che cos'e.** La `machineKey` del `web.config` e la chiave segreta con cui ASP.NET firma e cifra cio che il sito consegna al browser e poi si riprende: il ViewState delle pagine e i gettoni di KeepStore (conferma d'ordine `OrderConfirmationTokenService`, controllo anti-falsificazione del checkout in `carrello.aspx.vb`, ritorno dal pagamento in `PayPalPayFirst.vb`, criteri della guida acquisti, vendite multicanale). Chi conosce la chiave puo fabbricare un ViewState valido e far eseguire codice al server: e un segreto al pari delle password.

**Regole.**
- **Una chiave diversa per ogni sito, che vive soltanto sul server, nel file `machineKey.config` accanto al `web.config` del sito** (`MACHINEKEY-CONFIG-SOURCE-1A`). Il `web.config` standard contiene solo il riferimento a quel file (attributo `configSource` della sezione `machineKey`, unica forma ammessa in `web.config.example`), e la stringa di connessione sta a sua volta in `connectionStrings.config` (sezione 10). Senza `machineKey.config` il sito non parte (errore di configurazione, mai una chiave sbagliata). Il file e escluso da Git a ogni livello e la guardia dei segreti lo rifiuta nel diff e nei pacchetti; IIS non lo serve (estensione `.config` bloccata).
- La chiave che compare nella storia del repository (pubblico) e **bruciata**: non deve stare su nessun server. Il 09/12/2026 il PO l'ha sostituita sui quattro siti che la usavano (taikun, webaffare, pittureshabby, ndafood) con chiavi nuove e diverse.
- **Passaggio al file separato, una volta per server, come Amministratore, in un'ora di poco traffico:** `Tools\Set-KeepStoreMachineKeyFile.ps1 -AllIisSites` (simulazione: elenca per ogni sito SPOSTATA / NUOVA / GIA FATTO / IGNORATO / STOP con le sole impronte), poi lo stesso con `-Apply`. Tratta solo il `web.config` della radice di ogni sito IIS, mai le sottocartelle; conserva le stesse chiavi e tutti gli attributi; una chiave bruciata, automatica o vuota diventa nuova; un solo STOP ferma tutto prima di scrivere. Scrive prima `machineKey.config`, poi il `web.config` (un riavvio per sito: i clienti collegati rientrano; ViewState e gettoni d'ordine restano validi perche la chiave e la stessa). Copie dei `web.config` in `C:\KeepStoreBackup\machinekey-<data>` (solo Amministratori e SYSTEM); `-Restore <cartella> -Apply` le rimette, ma rifiuta una copia con chiave bruciata. Un sito nuovo senza chiave: `-SitePath <cartella> -Apply`. **Ordine:** prima lo script su ogni sito, poi il nuovo `web.config` standard; copiato su un sito non ancora passato, quel sito non parte finche non si esegue lo script. Dopo: `https://<sito>/machineKey.config` deve rispondere 404, anche dal Default Web Site.
- Nient'altro dipende dalla chiave: database, gestionale, dati salvati e password dei clienti non cambiano. Serve una chiave uguale su piu server solo se lo stesso sito gira su piu server (oggi no).

**Come si genera e si cambia (sul server, come Amministratore).** Valori casuali da generatore crittografico: `validationKey` 64 byte (128 caratteri esadecimali, `validation="HMACSHA256"`), `decryptionKey` 32 byte (64 caratteri, `decryption="AES"`). Con il file separato basta cancellare `machineKey.config` dopo averlo copiato e rieseguire lo script con `-SitePath` (oppure sostituire i due valori nel file): si genera una chiave nuova. A mano: Per generare una coppia nella sola console del server:

```powershell
$r=[Security.Cryptography.RandomNumberGenerator]::Create(); $v=New-Object byte[] 64; $d=New-Object byte[] 32; $r.GetBytes($v); $r.GetBytes($d); 'validationKey="' + (($v|%{$_.ToString('X2')}) -join '') + '" decryptionKey="' + (($d|%{$_.ToString('X2')}) -join '') + '"'
```

Per confrontare due chiavi si usa l'impronta (prime 16 cifre dello SHA-256 del valore in maiuscolo), mai il valore. **Effetti del cambio:** il sito si riavvia; i clienti collegati rientrano; un pagamento PayPal in corso in quei minuti e i link di conferma ordine degli ultimi 7 giorni non valgono piu; nessun dato si perde. **Quando cambiarla:** se compare fuori dal server (repository, chat, copia condivisa), se un server e stato violato, se lascia l'azienda chi l'ha vista.

## 10. Stringhe di connessione dei siti (decisione PO 2026-12-10, PERMANENTE)

**Regola.** La sezione `connectionStrings` di ogni sito vive soltanto sul server, nel file `connectionStrings.config` accanto al `web.config` (`CONNECTIONSTRINGS-CONFIG-SOURCE-1A`). Il `web.config` contiene solo `<connectionStrings configSource="connectionStrings.config" />` (forma di `web.config.example`); il modello vuoto del file e `connectionStrings.config.example`. .NET permette una sola sezione per file esterno, per questo e un file separato da `machineKey.config`. Il sito non cambia: le 190 letture `ConfigurationManager.ConnectionStrings(...)` e i binding `<%$ ConnectionStrings:... %>` leggono il file in modo trasparente. Senza il file il sito non parte (errore di configurazione, mai un database sbagliato). Il file e escluso da Git a ogni livello e maiuscola, la guardia dei segreti lo rifiuta nel diff e nei pacchetti, IIS non lo serve (estensione `.config`).

**Passaggio, una volta per server, come Amministratore, in un'ora di poco traffico:** `Tools\Set-KeepStoreConnectionStringsFile.ps1 -AllIisSites` (simulazione: per ogni sito SPOSTATA / RIPRESA / GIA FATTO / IGNORATO / STOP con numero e nomi delle voci e l'impronta del database, cioe le prime 16 cifre dello SHA-256 di server, porta e database: mai valori), poi lo stesso con `-Apply`. Tratta solo il `web.config` della radice di ogni sito IIS; i siti senza stringhe (per esempio i `redirect-*`) restano IGNORATI. Sposta la sezione cosi com'e (`clear`, `remove`, tutte le voci, anche `MarketplaceSalesConnectionString`) e prova su una copia che .NET legga le stesse voci, nello stesso ordine, con gli stessi provider e valori. STOP, prima di scrivere qualunque sito, se la sezione e cifrata (la cifratura e un task futuro), dentro `location`, ripetuta (anche in un commento), senza voci, con un `configSource` diverso dal riferimento esatto, oppure se il file esiste gia con contenuto diverso. Scrive prima il file, con gli stessi permessi del `web.config`, poi il `web.config` (un riavvio per sito: i clienti collegati rientrano). Copie dei `web.config` in `C:\KeepStoreBackup\connectionstrings-<data>` (solo Amministratori e SYSTEM); `-Restore <cartella> -Apply` le rimette e toglie il file creato, ma rifiuta un sito il cui `web.config` e cambiato dopo lo spostamento. Dopo: `https://<sito>/connectionStrings.config` deve rispondere 404.

**Ordine e web.config standard.** Prima `Set-KeepStoreMachineKeyFile.ps1` e `Set-KeepStoreConnectionStringsFile.ps1` su ogni sito, poi si puo copiare `web.config.example`, rinominato `web.config`, sui siti KeepStore (mai sui `redirect-*`, che hanno un loro web.config). Dopo `Set-KeepStoreAppSettingsFile.ps1` (APPSETTINGS-PER-SITE-1A) anche `appSettings` (tema, email di assistenza, sitemap, interruttori) vive in `appSettings.config` accanto al `web.config`, solo sul server, e il `web.config` dei negozi puo diventare identico: lo script tocca solo i negozi KeepStore (riconosciuti dal riferimento a `connectionStrings.config`; le altre applicazioni sono `IGNORATO`), sposta la sezione cosi com'e, prova con .NET che chiavi, ordine e valori restino gli stessi, scrive il `web.config` solo se e ancora quello del controllo e stampa per ogni negozio l'impronta del `web.config` risultante e il numero di versioni diverse (1 = tutti identici); `-Restore` rifiuta se il PO ha gia cambiato `web.config` o `appSettings.config`. Con `configSource` un `appSettings.config` mancante e un errore di configurazione, non un ripiego silenzioso del file; dopo ogni modifica di `appSettings.config` si ricicla il pool del sito. Unico valore da non copiare fra negozi: `KeepStore.Sitemap.Audit.Token` (nuovo o vuoto; l'audit e spento per default). **Mai copiare `connectionStrings.config` da un sito a un altro**: il secondo sito userebbe il database del primo senza alcun errore; l'impronta del database stampata dallo script serve a controllarlo.

**Nuovo negozio (MACHINEKEY-NEW-SITE-1A).** Sul server, come Amministratore: (1) cartella del sito con i file della release; (2) `web.config` copiato da un negozio KeepStore gia attivo o da `web.config.example` (contiene gia i tre riferimenti) e `appSettings.config` copiato da un negozio simile o da `appSettings.config.example`, cambiando tema, email di assistenza e sitemap del nuovo negozio e lasciando vuoto (o rigenerando) `KeepStore.Sitemap.Audit.Token`; lo script `Set-KeepStoreAppSettingsFile.ps1 -SitePath <cartella>` deve poi dire `GIA FATTO` con la stessa impronta del `web.config` degli altri negozi; (3) `connectionStrings.config` copiato da `connectionStrings.config.example` o da un altro negozio, cambiando **ogni** voce con i dati del database del nuovo negozio (un file copiato e non cambiato collega in silenzio il database dell'altro); (4) **mai copiare `machineKey.config`**: `Tools\Set-KeepStoreMachineKeyFile.ps1 -SitePath <cartella>` (simulazione: deve dire `CREATA`) e poi lo stesso con `-Apply` (deve dire `FATTO`) creano il file con una chiave nuova e casuale e con gli stessi permessi del `web.config`, senza toccare il `web.config`. Con il solo `-AllIisSites` un riferimento senza file resta STOP (puo essere un sito esistente col file perso: una chiave nuova fa rientrare i clienti). `-Restore <copia> -Apply` toglie il file creato solo se contiene ancora la chiave creata. (5) Si apre il sito solo dopo lo script; se era gia stato aperto si ricicla il suo pool. (6) `https://<sito>/machineKey.config`, `/connectionStrings.config` e `/appSettings.config` devono rispondere 404.

**Strumenti.** `Tools/KeepStoreConfigurationReader.vb` accetta la sezione esterna solo con il nome esatto `connectionStrings.config`, nella stessa cartella del `web.config`, senza reparse point, in chiaro (rifiuta `configProtectionProvider` ed `EncryptedData` prima che .NET apra il file) e con la voce che proviene da quel file; la forma in linea resta accettata (LAB e siti locali). `Set-DatabaseProtectedConfiguration.ps1` continua a rifiutare la sezione esterna. Cifrare il file e il task futuro concordato col PO (sezione 4).
