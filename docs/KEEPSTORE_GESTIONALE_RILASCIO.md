# Gestionale KeepStore: modifiche, merge e rilascio senza attendere Enzo (PROPOSTA)

Stato: **PROPOSTA, non ancora in vigore.** Entra in vigore solo dopo tre passaggi:
1. Enzo risponde alle domande della sezione 5 (fatto: risposte del 17/12/2026, completate dal PO il 18/12/2026);
2. il primo rilascio di prova (sezione 6) va a buon fine;
3. il PO scrive il suo si.

Fino ad allora vale il [metodo della sezione 6](KEEPSTORE_GESTIONALE_SCHERMATE.md#6-metodo-per-modificare-le-maschere-del-gestionale-decisione-po-14122026): il merge lo fa Enzo.

Richiesta del PO (17/12/2026): «Vorrei essere autonomo al 100% nel modificare le schermate del gestionale, cambiare il layout, implementare nuove funzioni, fare i test in debug, e poi poter fare in autonomia il merge e poi rilasciare la release dell'intero progetto keepstore […] Il tutto dovrà essere fatto in sicurezza senza perdere l'originale progetto ove qualche cosa non andasse bene.» Risposta alla proposta: «Sì, preparala».

## 1. Che cosa fa ogni schermata, oltre al restyling

Decisione del PO, 17/12/2026: «dovrai fare i test alle funzionalità, migliorare il codice e migliorare le funzioni attuali e suggerire nuove funzioni in quella schermata».

Ogni lavoro su una maschera comprende cinque cose:
- (a) lo stile KeepStore ([sezione 7](KEEPSTORE_GESTIONALE_SCHERMATE.md#7-stile-keepstore-delle-maschere-decisione-po-14122026));
- (b) la prova di tutte le sue funzioni sul LAB;
- (c) la correzione dei difetti trovati, con la catena di revisione;
- (d) il miglioramento delle funzioni esistenti;
- (e) un elenco di funzioni nuove utili per quella schermata.

Le funzioni nuove restano proposte finche il PO non dice si.

## 2. Chi fa che cosa

| Passo | Chi | Cosa |
| --- | --- | --- |
| Codice | Claude | Ramo `task/<NOME>` dall'ultimo `master`, catena di revisione, banco di prova sul LAB, PR |
| Prova a mano | PO | Visual Studio, Debug (F5) **sul database di prova**, 5-10 passi scritti da Claude |
| Merge | Claude, con il si del PO | PR verso `master`, mai force push, mai riscrittura della storia |
| Compilazione della versione | Claude, sul PC del PO | Ultimo `master` in una copia dedicata al rilascio, compilazione **Release x86** completa con Visual Studio e Janus del PO (il programma si installa in `C:\Program Files (x86)\KeepStore`) |
| Pubblicazione | PO | Doppio clic su `Installazione/Rilascio.bat` (fa tutto lo script `Rilascio.ps1`, sezione 5.1): setup con Inno Setup, caricamento sui due server con `upload2.bat`, versione nel database centrale, commit e push del ramo. E l'unico passo verso l'esterno: Claude non lo esegue, non apre `upload.bat` ne `upload2.bat` (contengono le password) e non usa la connessione al database centrale che lo script decifra dal sorgente |
| Registro | Claude | Una riga nel [registro](KEEPSTORE_TASK_REGISTER.md) per ogni rilascio, con la versione e lo SHA |

## 3. Rete di sicurezza: si torna sempre indietro

- **Codice.** Ogni rilascio ha un'etichetta Git `v<versione>` sullo SHA rilasciato; nessuna versione si cancella o si riscrive. Si torna indietro con un nuovo commit che ripristina, mai con reset o force.
- **Programma.** `Rilascio.ps1` mette nel commit «Rilascio versione X» anche `Installazione/KeepStoreSetup.exe`: il setup di ogni rilascio resta nella storia del repository; in piu una copia locale datata. Per tornare indietro il modo pulito e un **nuovo rilascio** con un commit che ripristina il codice precedente: la versione sale e i clienti si aggiornano come sempre. In emergenza si puo ricaricare il setup precedente e rimettere la sua versione nel database: il programma confronta le versioni con «diversa», non con «piu nuova», quindi propone l'aggiornamento anche verso la versione precedente (da provare una volta, con Enzo).
- **Database.** Le maschere di norma non cambiano il database. Se serve, vale la regola di sempre: script solo su `taikun` come `ks_taikun`, provato prima sul LAB, con backup prima.
- **Debug.** Al login il gestionale prende la stringa di connessione dell'azienda dall'archivio centrale (`frmAccessi`). Risposta di Enzo: per le prove in Debug si sceglie il database `debug`; `taikun` solo per prove in **sola lettura**. In Debug il controllo degli aggiornamenti e spento (`frmAvvio.vb`, `#If Not DEBUG`). Il banco di Claude resta sul solo LAB.

## 4. Lavorare in due sullo stesso `master`

Oggi Enzo scrive direttamente su `master` («Rilascio versione AAAA.M.G.N»). Regole proposte:
- (a) prima di ogni lavoro si parte dall'ultimo `master`;
- (b) prima di ogni rilascio si controlla che `master` non sia cambiato dall'ultima prova; se e cambiato, si riprova;
- (c) un solo rilascio alla volta: chi rilascia avvisa l'altro;
- (d) le modifiche di Enzo passano anche loro da un ramo e una PR, se lui e d'accordo.

## 5. Risposte di Enzo (17/12/2026, riportate dal PO) e verifiche sul codice

| Domanda | Risposta di Enzo | Verifica sul codice di `master` (8ac2a2a) |
| --- | --- | --- |
| 1. Programma di installazione | Visual Studio Community; i file sono nel repository | Il setup lo crea **Inno Setup 6** (`ISCC.exe`) dallo script `Z:\Sviluppo - Enzo\KeepStore\KeepStoreNewSetup.iss`, che e sul disco di Enzo e **non e nel repository**; sul PC del PO mancano sia Inno Setup sia lo script |
| 2. Aggiornamento dei clienti | `upload.bat` porta il `.exe` in una cartella del server di keepstore.it; poi si cambia la versione nella tabella delle versioni; all'avvio i clienti vedono un messaggio, scaricano e si aggiornano da soli | `frmAvvio.vb`: solo per le aziende con `Aggiornabile`, confronta `connessioni.versioni.versioneeseguibile` (una riga, uguale per tutti) con la versione del programma e scarica `https://www.keepstore.it/aggiornamenti/KeepstoreSetup.exe`. `Rilascio.ps1` aggiorna la tabella da solo dopo il caricamento. Non esiste un rilascio a una sola azienda |
| 3. Debug su un database di prova | In Debug si sceglie il database `debug`; `taikun` solo per prove in sola lettura | nessun automatismo nel codice: lo si sceglie al login |
| 4. Compilazione | Release **x86** completa; installazione in `C:\Program Files (x86)\KeepStore` | `Rilascio.ps1` legge `KeepStore\bin\x86\Release\KeepStore.exe`; `KeepStore/UpdateVersion.ps1` porta la versione ad AAAA.M.G.N |
| 5. Lavoro in due | Si, d'accordo con le regole della sezione 4 | anche i lavori di Enzo passeranno da una PR |
| 6. PR aperte | Le 4 PR le uniamo noi con il primo rilascio di prova | vedi sezione 6 |

### 5.1 Che cosa fa `Rilascio.bat` (letto in `Installazione/Rilascio.ps1`, senza aprire gli script di caricamento)
1. Controlla i file, legge la versione di `KeepStore.exe` e quella pubblicata; con `-Prova` si ferma qui.
2. Compila il setup con Inno Setup.
3. Carica il setup sui due server con `upload2.bat`; se fallisce, la versione nel database non cambia.
4. Scrive la nuova versione in `versioni` e la rilegge.
5. `git add -u`, commit «Rilascio versione X» e push del **ramo corrente**: si lancia solo da una copia pulita su `master`, senza altre modifiche.

### 5.2 Completamento (risposte del PO, 18/12/2026)
1. **Inno Setup** e installato sul PC del PO. I due script sono stati copiati in `C:\KeepStore_DeskTop_ENZO\KeepStoreRepo\Installazione`, una copia locale vecchia (ramo `FixDocumentiChatGPT`, 03/11/2026) che non serve per il rilascio. `KeepStoreNewSetup.iss` (quello usato da `Rilascio.ps1`) non contiene password, ma ha i percorsi fissi `C:\Sviluppo\KeepStoreRepo`: entra nel repository con la PR di preparazione del rilascio, con percorsi relativi alla copia. `KeepStoreSetupSFTP.iss` contiene host, utente e password del server in chiaro e non e usato da `Rilascio.ps1`: **non entra mai nel repository**.
2. **Database delle prove:** il LAB locale (decisione del PO). Per la prova a mano Claude prepara un avvio di prova che apre le maschere collegate al LAB, senza login e senza archivio centrale, sul modello dei banchi.

### 5.3 Preparazione del primo rilascio (21/12/2026, KeepStoreRepo#20)
1. **Script.** `KeepStoreNewSetup.iss` entra nel repository con percorsi relativi. `Rilascio.ps1` usa i controlli di `RilascioControlli.ps1` prima di aprire il database, anche con `-Prova`: copia su `master` uguale a GitHub e indice vuoto; modificati solo i file della compilazione; exe con la versione di `AssemblyInfo.vb`; nessun sorgente piu recente dell'exe; librerie della Release con la versione voluta dall'exe; nessun file scritto dal programma nella Release; versione maggiore di quella pubblicata (anche con `-Si`). Dopo `upload2.bat` scarica il setup dall'indirizzo dei clienti e lo confronta con quello compilato; se differisce il database non cambia. Commit dei soli file attesi ed etichetta `v<versione>`. Prove: `Installazione/Test-RilascioControlli.ps1` (47, senza database ne server).
2. **Compilazione sul PC del PO.** Copia pulita dedicata (`git clone --branch master`), poi con MSBuild di Visual Studio: `-t:Restore -p:RestorePackagesConfig=true` e `-t:Rebuild -p:Configuration=Release -p:Platform=x86 -p:ReferencePath=<cartella FastReport 2024.2>`. Enzo compila con FastReport **2024.2** installata, il PC del PO ha solo la 2020.1: senza `ReferencePath` l'exe userebbe la 2020.1 e la Release non conterrebbe FastReport. La cartella e una copia delle dll 2024.2 gia distribuite dal setup dell'11/12. Mai avviare `KeepStore.exe` dalla copia di rilascio.
3. **Prova a mano.** Avvio di prova sul LAB: `C:\Temp\KeepStoreAvvioProva\AvvioProva.cmd` (sei maschere vere, senza login ne rete, LAB rimesso identico alla chiusura).

### 5.4 Versione 2026.12.21.2 pubblicata (21/12/2026)
1. **Come.** Il PO ed Enzo l'hanno pubblicata a mano partendo da GitHub, con il programma di pubblicazione che Enzo si e creato, non con `Rilascio.bat`. Su `master`: `2dfd72b` «commit prima del rilascio» (`AssemblyInfo.vb`, `frmListaArticoli.resx` risalvato dal Designer, exe e pdb di KS_RIMEDb) e `588facd` «Rilascio versione 2026.12.21.2» (`KeepStoreSetup.exe` e `AssemblyInfo.vb`), etichetta `v2026.12.21.2`. Contiene tutte le PR del gestionale fino a KeepStoreRepo#20. La versione scritta nel database centrale l'ha aggiornata il programma di Enzo (non verificata da Claude).
2. **Dopo.** Da questa versione nessun commit contiene file `.exe` o `.pdb` ([regola del PO del 22/12/2026](KEEPSTORE_GESTIONALE_SCHERMATE.md#6-metodo-per-modificare-le-maschere-del-gestionale-decisione-po-14122026), punto 11): `Rilascio.ps1`, che oggi mette il setup nel commit, si adegua con il task `GESTIONALE-GIT-NO-EXE-1A`. Restano: il controllo del gestionale installato su un PC e la scelta fra `Rilascio.bat` e il programma di Enzo per i prossimi rilasci.

### 5.5 Versione 2026.12.28.1 pubblicata (28/12/2026, 16:54)
1. **Come.** Pubblicata da Enzo (riferito dal PO) da `master`, commit `a9baa931`. Su GitHub: `82f93b78` «Rilascio versione 2026.12.28.1», etichetta `v2026.12.28.1`; rispetto ad `a9baa931` cambiano solo versione, setup e programma di allineamento. Il commit contiene `KeepStoreSetup.exe`: è la prassi di tutti i commit di rilascio controllati, dal 03/11/2026 a oggi, ma va contro la regola del 22/12/2026 (punto 2 di 5.4). Serve per tornare indietro: decide il PO se tenerlo.
2. **IN ATTESA: niente da eseguire per ora** (decisione del PO, 28/12/2026, 17:24): gli script si eseguono alla fine del progetto, dopo le prove sul LAB, e l'elenco si rifà con le versioni finali. Fino ad allora l'elenco delle riparazioni non si apre nella versione pubblicata. **Alla fine** vale l'ordine della [sezione 9](#9-assistenza-tecnica-ordine-alla-fine-del-progetto-28122026), con un solo allineamento. Per la posta (3b e 4b) restano solo gli altri negozi. I passi 7, 8 e 9 della sezione 8 vengono dopo.
3. **Non provato:** avvio della versione pubblicata visto da Claude, ritorno al setup precedente.

## 6. Primo rilascio di prova (con le 4 PR, risposta di Enzo)

Il rilascio arriva a tutte le aziende aggiornabili insieme: la prova si fa **prima** di pubblicare.
1. **Unione.** Claude controlla che le PR si uniscano senza conflitti sull'ultimo `master` e le unisce nell'ordine #2 (MSqlConnection), #3 (Documenti), #4 (Allinea contabilita), #1 (Canali social). Prima di ogni unione rifa compilazione e banchi sul LAB sul risultato combinato. Mai force push, mai riscrittura della storia.
2. **Compilazione.** Release x86 dall'ultimo `master`, in una copia dedicata e pulita.
3. **Prova a mano del PO** sul LAB, con l'avvio di prova (sezione 5.2) e 5-10 passi scritti da Claude: Canali social, salvataggio di un documento, Allinea contabilita (F4).
4. **Pubblicazione.** Il PO lancia `Rilascio.bat` da una copia pulita e aggiornata di `master` (non quella del 03/11), con Inno Setup installato e `KeepStoreNewSetup.iss` nel repository.
5. **Controllo.** Il PO apre il gestionale installato su un PC, conferma l'aggiornamento proposto e prova le stesse maschere; Claude scrive la versione e lo SHA nel registro.
6. **Ritorno indietro**, se serve: nuovo rilascio con un commit che ripristina (sezione 3).

## 7. Quando entra in vigore

Con il si scritto del PO dopo i punti 5 e 6, `AGENTS.md` cambia nella decisione «Gestionale». Il testo «merge di Enzo» diventa: «merge e compilazione della versione fatti da Claude con il si del PO per ogni PR; pubblicazione fatta dal PO».

Le altre regole restano:
- una maschera, un ramo, una PR;
- la catena di revisione;
- niente segreti nel repository;
- niente database vero nelle prove.

## 8. Prossimo rilascio: lista unica (27/12/2026)

Richiesta del PO: «metti tutto in modo che Enzo possa solo fare la pubblicazione e l'eseguibile nuovo». Parte da `master` dopo il rilascio 2026.12.24.1; commit `a9baa931ae3bf9f0894640827920c6bf7ef2d435`, compilato in Release (0 errori). Se `master` avanza, vale il commit scritto nel [registro](KEEPSTORE_TASK_REGISTER.md).

**STATO: RILASCIATA il 28/12/2026 (versione 2026.12.28.1, sezione 5.5).** I passi che restano si fanno nell'ordine della [sezione 9](#9-assistenza-tecnica-ordine-alla-fine-del-progetto-28122026): prima il programma su tutte le postazioni, poi tutti gli script, poi **un solo allineamento**. La tabella qui sotto resta per i dettagli e i motivi, non per l'ordine.

**Che cosa contiene di nuovo.** Clienti e Fornitori (scheda nuova, Sedi, Banche, Rapporto, Agenti, Accesso web, Situazione, invito al cliente), taglie e colori, Produzione con lavori, ordini e numeri di serie, Assistenza tecnica (elenco, accettazione, lavorazione, consegna firmata, incassi, impostazioni, tagliandi nuovi), Recensioni, Resi, Pannello del sito con le pagine «Catalogo» ed «E-mail», Vetrina interna, Gestione listini, la «i» sui campi, ricerca e «Scegli colonne».

| N. | Chi | Che cosa | Perche in quest'ordine |
|---|---|---|---|
| 1 | PO | Sito: copiare i file di `UTENTI-INVITO-ACCESSO-1A` sui negozi che non li hanno ancora, e i 18 file di `ORDER-WITHDRAWAL-ONLINE-1A` e `-1C`, tutti insieme (elenchi nelle righe del registro) | il tasto «Invia l'invito» e la schermata «Resi» usano il sito |
| 2 | PO | Prova a mano del programma nuovo (elenco sotto) | dopo la pubblicazione l'aggiornamento arriva a tutte le aziende insieme |
| 3 | PO, gestionali chiusi, `taikun` come `ks_taikun` | Script dell'Assistenza tecnica: [ASSISTENZA_DB_SCRIPTS](ASSISTENZA_DB_SCRIPTS.md), GIA ESEGUITO su `taikun` dal PO il 27/12/2026, verify `ASSISTENZA_DB_VERIFY_OK` (riferito dal PO): niente da fare. Quello della Produzione e gia stato eseguito | senza, le schermate nuove dell'Assistenza non salvano |
| 3a | PO, gestionali chiusi, `taikun` come `ks_taikun` | **Per l'assistenza vale la [sezione 9](#9-assistenza-tecnica-ordine-alla-fine-del-progetto-28122026).** Script unico di accettazione e lavorazione, versione del 28/12/2026 (note e testi più lunghi, note sull'oggetto, marca e modello nuovi): [ASSISTENZA_LAVORAZIONE_DB_SCRIPTS](ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md), DA ESEGUIRE per intero anche se una versione precedente fosse già stata eseguita: preflight, forward, routine e verify (`ASSISTENZA_LAVORA_VERIFY_OK`); mai il rollback | senza questa versione, da `7cede54` in poi accettazione e lavorazione non si aprono e non salvano |
| 3a-bis | PO, gestionali chiusi, `taikun` come `ks_taikun` | Script della consegna, del gettone e della pagina web: [ASSISTENZA_CONSEGNA_DB_SCRIPTS](ASSISTENZA_CONSEGNA_DB_SCRIPTS.md), subito dopo il 3a: preflight, forward, routine e verify (`ASSISTENZA_CONSEGNA_VERIFY_OK`); mai il rollback | senza, da `824c79a` in poi l'elenco delle riparazioni e la consegna non funzionano |
| 3b | PO, `taikun` come `ks_taikun` | Script della posta, GIA ESEGUITO su `taikun` il 28/12/2026 (`POSTA_NEGOZIO_VERIFY_OK`): [POSTA_NEGOZIO_DB_SCRIPTS](POSTA_NEGOZIO_DB_SCRIPTS.md), blocchi preflight, forward e verify (`POSTA_NEGOZIO_VERIFY_OK`); mai il rollback | senza, la pagina «E-mail» dice «Archivio da aggiornare» e il resto funziona |
| 3c | PO, `taikun` come `ks_taikun` | E-mail dei resi: [RECESSO_EMAIL_STATI_DB_SCRIPTS](RECESSO_EMAIL_STATI_DB_SCRIPTS.md), blocchi preflight, forward e verify; mai il rollback | senza, «Resi» funziona ma non propone le e-mail di pacco arrivato e rimborso |
| 4 | PO | Lanciare il programma di allineamento per gli altri database, partendo da `taikun` | il programma e uno solo per tutti; Enzo non ha passi sul database (decisione PO 26/12/2026). Superato: vale il passo 4 della [sezione 9](#9-assistenza-tecnica-ordine-alla-fine-del-progetto-28122026) |
| 4b | PO | Sito: i 7 file di `SITE-EMAIL-PANEL-1A` (elenco nella riga del registro); su taikun, webaffare e pittureshabby la pagina risponde già (28/12/2026), restano gli altri negozi; prima taikun e webaffare, poi gli altri negozi | la password la prova e la salva il sito; senza questi file la pagina «E-mail» avvisa e non cambia niente |
| 4a | PO | Sito, tutti i negozi, dopo l'allineamento: i 9 file di `ASSISTENZA-CONSEGNA-WEB-4` (elenco nella riga del registro), prima del rilascio di Enzo. L'utente del database di ogni sito deve poter eseguire `AssistenzaStatoWeb`. Prova: `/r/?0000000000` deve mostrare «non trovata» con la grafica del negozio | i tagliandi nuovi portano il QR di questa pagina |
| 4c | PO | Sito: i 7 file di `ORDER-WITHDRAWAL-PRINT-1A` e `ORDER-WITHDRAWAL-STATE-EMAIL-1A` (elenchi nelle righe del registro), tutti insieme | l'e-mail la spedisce il sito; senza questi file il programma lo dice e il reso si salva lo stesso |
| 5 | **Enzo** | Superato: vale il passo 1 della [sezione 9](#9-assistenza-tecnica-ordine-alla-fine-del-progetto-28122026) | Nessun `.exe` o `.pdb` nei commit |
| 6 | PO, `taikun` come `ks_taikun`; negli altri database la voce si ripete a mano, l'allineamento non copia i dati | Voce di menu «Resi»: [GESTIONALE_RESI_MENU_DB_SCRIPTS](GESTIONALE_RESI_MENU_DB_SCRIPTS.md) | prima del rilascio la voce non aprirebbe niente |
| 6b | PO, `taikun` come `ks_taikun`; negli altri database come il passo 6 | Voce di menu «Pannello del sito»: [GESTIONALE_PANNELLO_SITO_MENU_DB_SCRIPTS](GESTIONALE_PANNELLO_SITO_MENU_DB_SCRIPTS.md). Solo quando **tutte** le postazioni hanno il programma nuovo e il sito ha i 46 file di `SITE-HIDDEN-PRICES-1A` | una postazione vecchia, salvando Dati Azienda, può cancellare le scelte del pannello |
| 7 | PO, quando vuole | Recensioni: accendere `KeepStore.ReviewModeration.Enabled`; taglie e colori: accendere TC per azienda; recesso online: accenderlo dopo il si del legale | interruttori spenti: niente cambia da solo |
| 8 | PO, quando **tutte** le postazioni hanno il programma nuovo | Vetrina interna, negozio Taikun: scegliere un listino riservato, premere «Blocca link riservati» e rifare i link delle TV che lo usano | la chiave attuale va cambiata per prudenza (27/12/2026); il tasto si vede solo dopo aver scelto un listino riservato |
| 9 | PO, quando **tutte** le postazioni hanno il programma nuovo | Solo da allora creare listini nuovi. Fino ad allora, nella vecchia «Gestione listini», non usare «-» e poi «Salva» | la vecchia cancella i prezzi di un listino in tutti i negozi |

**Gia eseguiti su `taikun`, da non rifare:** distinta base, costi e Valore Magazzino, produzione di base, lavori e numeri di serie della Produzione (`_1B_`, 27/12/2026, riferito dal PO), taglie e colori, recesso online (26/12/2026, `RECESSO_VERIFY_OK`), Assistenza tecnica (27/12/2026, `ASSISTENZA_DB_VERIFY_OK`, riferito dal PO).

**Da NON eseguire adesso:** gli script dell'anagrafica internazionale con blocchi `_1C_` ([UTENTI_INTERNAZIONALI_DB_SCRIPTS](UTENTI_INTERNAZIONALI_DB_SCRIPTS.md)): hanno condizioni proprie e il rilascio non li richiede.

**Prova a mano del PO (passo 2), col programma vero:**
1. Clienti e Fornitori: le quattro griglie, controllo VIES, stampa ed esportazione dell'elenco; una sede eliminata e ripristinata; un IBAN giusto e uno sbagliato; pagamento, sconto con le date, «Togli agente»; spegnere e riaccendere un accesso; «Invia l'invito» a un cliente di prova con un indirizzo proprio.
2. Recensioni in Lista articoli: nascondere e ripubblicare, «Apri articolo», Esporta.
3. Il mouse su una «i» di una maschera qualunque.
4. Un reso di prova; un lavoro di produzione creato, stampato, aperto col lettore di codici a barre e annullato.
5. Pannello del sito: cambiare il colore e guardare il sito dopo 2 minuti; in «Aspetto» aprire Banner, Settori e Canali social, in «Da fare» il riquadro «Da sistemare»; Dati Azienda: cambiare un campo e salvare.
6. Numeri di serie, con il **lettore vero** e la **stampante di etichette vera**: leggere due pezzi in un lavoro (la schermata passa da sola al componente dopo), premere «Pronto» e, con la domanda aperta, leggere un codice: non deve succedere niente; si risponde col mouse o col dito. Poi «Etichetta» (100 x 50 mm, crea da sola il numero che manca) e rileggerla nella casella di ricerca dell'elenco, stampare la scheda per il cliente.
7. Prima nota, «Elimina», con una fattura di prova contabilizzata e pagata da «Incassi e Pagamenti» (elimina davvero: non usare documenti veri). Sul movimento della fattura deve rifiutare; eliminando prima l'incasso la scadenza torna da pagare; poi il movimento della fattura si elimina. Serve la versione con `5281167` (GESTIONALE-PRIMA-NOTA-COLLEGATI-1A).
8. Fattura di prova pagata con un acconto (non usare documenti veri): aprendola deve dire che non si puo modificare e perche; «Salva» non deve cambiare niente. Dopo «Scollega» in Lista scadenze torna modificabile e l'acconto torna disponibile per intero in «Collega». Serve la versione con `4bcaafc` (GESTIONALE-ACCONTI-RISALVA-1A e GESTIONALE-SCOLLEGA-ACCONTI-1A). Poi una scadenza di prova incassata da «Incassi e pagamenti»: «Scollega» deve fermarsi e dire di eliminare prima l'incasso, con la data del movimento; eliminato il movimento da Prima nota la scadenza torna da pagare da sola. Serve la versione con `bbd32ea` (GESTIONALE-SCOLLEGA-INCASSO-1A). Infine «Modifica» sulla stessa scadenza incassata: la maschera non deve aprirsi e deve dire che cosa fare; su una scadenza da pagare «Modifica» salva e si chiude da sola. Serve la versione con `fd6d0b1` (GESTIONALE-SCADENZA-MODIFICA-PAGATA-1A). Infine «Elimina» sulla stessa scadenza incassata: deve rifiutare e dire che cosa fare, senza cancellarla. Serve la versione con `6182eb7` (GESTIONALE-SCADENZA-ELIMINA-1A). Poi una scadenza di prova divisa in più rate e ancora da pagare: «Elimina» deve chiedere conferma dicendo rata, importo e data, con i bottoni «Elimina la rata» e «Annulla»; con Invio o «Annulla» non deve cancellare. Infine, con due PC: aprire la stessa scadenza di prova in «Incassi e pagamenti» su tutti e due, salvare sul primo, poi sul secondo: il secondo deve dire che la scadenza non è più da incassare e non salvare niente. Serve la versione con `a9baa93` (GESTIONALE-INCASSI-RATA-1A).
9. Vetrina interna (serve la versione con `d083436`): togliere due articoli e premere «Rimetti i 2 articoli» (tornano col loro bollino); «Apri articolo», poi chiudere. Col **lettore vero**: leggere due volte un codice (la prima trova, la seconda aggiunge) e poi toglierlo; leggere due volte un codice **sconosciuto** (non deve aggiungere niente); cliccare un articolo dell'elenco e poi leggere un codice (deve finire nella ricerca); premere «Togli dalla vetrina» e leggere un codice con la domanda aperta (deve restare aperta), poi «Annulla» col mouse; «Apri vetrina»; «Copia link» e aprirlo sulla TV vera. Una postazione col programma vecchio, premendo Salva in quella maschera, riscrive l'elenco intero: aggiornarle tutte insieme.
10. Assistenza, «Accettazione»: da «Altro», «Impostazioni», scegliere stampante e carta e premere **Prova** su ogni riga; poi una riparazione di prova con «Salva e stampa»: si apre la firma, poi escono i fogli e il modulo A4 deve essere gia firmato. Se c'e la **tavoletta**, sceglierla in «Firma del cliente» e firmare col dito. Serve la versione con `f4c692a` (GESTIONALE-ASSISTENZA-2A).
    Poi, sulla stessa riparazione, «Lavorazione»: un lavoro, un ricambio letto col **lettore vero**, una spesa, «WhatsApp» verso un numero proprio, «Pronta» coi controlli; infine «Consegna»: il totale deve essere quello della lavorazione; segnare i pezzi resi, «Paga dopo», firmare; cercarla in «Da incassare», riaprirla, «Incassa» e ritrovarla in «Incassate». Inquadrare col telefono il QR del tagliando. Serve la versione con `824c79a` (GESTIONALE-ASSISTENZA-4) e i passi 3a, 3a-bis e 4a.

10. Pannello del sito, «E-mail», negozio Taikun: «Casella e password», «Verifica il collegamento», «Torna alle e-mail», poi «Invia una prova» e guardare se arriva nella casella del negozio. Solo dopo webaffare e, scrivendo la password e premendo «Controlla e salva», gli altri negozi. Serve la versione con `5b196af` (GESTIONALE-PANNELLO-TRATTO-2A) e i passi 3b e 4b.
11. Gestione listini (versione con `05c0d0b`, script dello storico già eseguito): scegliere un listino conosciuto e confrontare i numeri; in «Cambia prezzi» scrivere 5 e **leggere soltanto** l'anteprima; in «Da controllare» copiare un codice con «C» e aprire «Modifica articolo»; aprire «Confronta» e «Storico»; premere «Nuovo» e poi «Annulla». Non creare un listino di prova: non si elimina.
12. Pannello del sito, «Aspetto», riquadro «Disponibilità degli articoli» (prima era la pagina «Catalogo»): leggere quanti articoli direbbero «Pochi pezzi», scegliere il numero (consigliato 2), salvare e guardare un articolo sul sito in una finestra anonima nuova. Serve la versione con `74da725` (GESTIONALE-PANNELLO-CATALOGO-1A).
13. Resi: aprire un recesso ricevuto e premere «Stampa» (due fogli: istruzioni, poi etichetta e tagliando); leggere il codice a barre col **lettore vero** nella ricerca. Poi, su un recesso di prova con un indirizzo **proprio**, segnare «Pacco arrivato», Salva, «Salva e avvisa» e guardare se l'e-mail arriva. Serve la versione con `1a29e7e` e i passi 3c e 4c.
    Dopo gli script dell'assistenza e delle garanzie, una garanzia di prova «Lo ripariamo noi»: la scheda si apre già compilata; sulla ricevuta stampata, inquadrare il **QR col telefono**; poi in «Resi» «Riconsegna» con un pezzo nuovo: la riparazione deve risultare chiusa. Serve la versione con `d1f066f` (GESTIONALE-RESI-RIPARAZIONE-1A).
    Poi l'elenco nuovo: la prima riga dice che cosa fare, «Apri», segnare un passo su un reso di prova, «Salva», «Torna all'elenco»; stringere la finestra con la scheda aperta: i passi devono restare in vista. Al banco, «Nuovo reso» deve chiedere se il cliente ha già avuto i soldi, il cambio o il buono. Serve la versione con `49aa253` (GESTIONALE-RESI-TRATTO-2A): resi e garanzie si aprono da una finestra sola, «Nuovo reso»; provarla anche dal tasto «Reso» della Vendita al Banco con una vendita già iniziata, che deve restare com'era.
14. Contabilità, su scadenze e acconti **di prova**: in «Incassi e pagamenti» scrivere un importo più alto di quello della scadenza e premere Salva: deve rifiutare con il messaggio dei due importi e lasciare la maschera aperta; corretto l'importo, salva. In Lista scadenze «Collega» con un acconto: deve dire «Scadenza collegata!»; con la stessa scadenza aperta in «Collega» su due postazioni, la seconda deve rifiutare. Serve la versione con `e8eab57` (GESTIONALE-COLLEGA-SOVRAINCASSO-1A).
15. Menu nuovo e Lista articoli: entrare con **due operatori** con permessi diversi e controllare che ognuno veda le sue voci; aprire una voce per area; cercare una voce scrivendone il nome; mettere e togliere una stella; stringere la finestra. In Lista articoli cercare un codice col **lettore vero**, passare fra Abilitati, Disattivati e Tutti, cambiare le colonne e riaprire. Provare su un portatile e, se si usa, in **desktop remoto**. Serve la versione con `11abffc` (GESTIONALE-RESTYLING-MODELLO-1A).
16. «Accessi al sito» (prima «Accesso Utenti Web»), su un cliente **di prova**: cercarlo con l'e-mail, scegliere la riga, in «Accesso» cambiare «Può ordinare», «Salva» e rimetterlo com'era. Poi «Password provvisoria», leggerla e **provarla sul sito** entro le 72 ore: è l'unica prova che non si è potuta fare prima. Serve la versione con `b5d05ae` (GESTIONALE-ACCESSI-TRATTO-1A); lo storico completo si vede dopo lo script degli accessi e la pubblicazione dei file del sito.
17. Magazzino, su **due articoli di prova**: in «Rettifica Inventario» scrivere la quantità contata del primo, «Aggiorna Giacenze», «Accetta», «Salva»: cambia solo quello, il secondo resta com'era. Rifarlo vendendo un pezzo da un'altra postazione prima di salvare: deve dire «Da ricontare» e non toccarlo. In «Articoli nei documenti» usare «Conta questo articolo» e rimettere la quantità giusta. Infine una vendita al banco di prova: nei movimenti dell'articolo risulta scarico. Serve la versione con `5d68b53` (GESTIONALE-CONTI-MAGAZZINO-1A)
18. Scheda articolo, su un articolo **di prova**: scegliere un conto vendite diverso dal conto acquisti, salvare, riaprire e controllare che sia rimasto; controllare che gli articoli correlati e le date della spedizione gratis siano ancora quelli; cambiare una foto e guardarla sul sito. Poi in Strumenti, esportazione articoli, togliere la spunta «Export» su **una sola** riga dell'articolo di prova e premere il tasto in basso a destra: la spunta deve sparire da tutte le sue righe. Riaprire l'elenco, salvare l'articolo dalla Scheda e controllare che la spunta sia ancora tolta. Serve la versione con `a326c9b` (GESTIONALE-SCHEDA-ARTICOLO-DIFETTI-1A, GESTIONALE-SCHEDA-NON-ESPORTA-1A e GESTIONALE-ESPORTA-ARTICOLI-RIGA-1A).
19. «Aziende e listini», su **un solo cliente di prova**: cercarlo, spuntarlo, scegliere il nuovo listino, leggere i conti, premere «Cambia listino» e confermare; controllare il listino nella scheda del cliente e i prezzi entrando sul sito con quel cliente; poi «Torna al listino di prima» e ricontrollare. Serve la versione con `686836b` (GESTIONALE-AZIENDE-TRATTO-1A).
20. «Lista documenti in uscita», su **un ordine di prova**: sceglierlo e leggere sotto le sue righe; «Tracking», scrivere un codice e controllare che sia finito su quell'ordine; «Stampa» e chiudere l'anteprima; «Mail» a un indirizzo proprio; «Modifica», chiudere senza salvare; «Abilita il cambia stato», spuntare due documenti di prova, cambiare lo stato e rimetterlo. Aprire anche «Lista documenti in ingresso». Serve la versione con `dae8a3f` (GESTIONALE-LISTA-DOCUMENTI-TRATTO-1B).
21. Corrispettivi, su **un giorno di prova**: scrivere gli importi, «Contabilizza», aggiungere l'incasso e salvare; in Prima nota devono esserci due movimenti «Corrispettivo». Riaprire lo stesso giorno da una **seconda postazione** lasciata aperta da prima e riprovare: deve rifiutare. Poi «Cancella» sul giorno: spariscono tutti e due. Aggiornare **tutte le postazioni insieme**: una versione vecchia può ancora raddoppiare. Serve la versione con `2c04ee4` (GESTIONALE-CONTABILITA-DIFETTI-1A).
22. Vendita al Banco, con **articoli di prova**: leggere due codici col **lettore vero**; «Modifica» su una riga e cambiare i pezzi; un omaggio; «Salva la vendita» in contanti e controllare che il numero detto sia quello del documento nella lista; «Stampa»; controllare la giacenza dei due articoli. Salvare **da due postazioni insieme**: i due numeri devono essere diversi e giusti. Poi un reso. Finché non è corretta la prima nota, con un documento contabile non usare «Arrotonda». Serve la versione con `11d1c15` (GESTIONALE-BANCO-TRATTO-1A).
23. Ingresso, **su un solo computer e prima di tutti gli altri** (`GESTIONALE-OPERATORI-ARCHIVIO-1A`, versione con `95206fc`): aprire KeepStore con la password giusta, poi chiudere e provare quella sbagliata e il campo vuoto; con Ctrl+L il programma si copre e l'azienda resta la stessa; rientrare. Poi aprire un documento, un articolo e la prima nota con una persona a «Solo vedere»: si leggono e non si salvano.
24. Fattura elettronica (`GESTIONALE-XML-SPECIFICHE-110-1A`, versione con `598e255`): creare l'XML della **prima fattura vera** del giorno, caricare su Aruba **solo quella** e aspettare che Aruba la accetti; poi le altre. Se la scarta, fermarsi e riferire il codice dell'errore.
25. Contabilità dei documenti (`GESTIONALE-CONTABILITA-UNIONE-1A`, versione con `592b4d4`), **dopo gli script** e con **due documenti di prova**: uno di vendita e uno di acquisto con «Arrotonda»; in Prima nota dare e avere devono essere uguali e deve esserci la riga sul conto degli abbuoni. Cambiare il pagamento e risalvare: le scadenze devono sommare al totale. Poi aprire lo stesso documento da **due computer**: il secondo deve rifiutare e dire chi lo ha aperto.
26. Settori e Recensioni (`GESTIONALE-CLASSIFICAZIONE-RECENSIONI-1A`, versione con `d083436`): creare una **marca di prova** con una sua immagine, salvare e guardarla sul sito, poi spegnerla; provare a uscire senza salvare. In Recensioni nascondere una recensione e rimetterla. Con un operatore che può solo guardare, i tasti che cambiano non devono lavorare.

**Attenzione, finché non esce la versione con `b5d05ae`:** nella vecchia «Accesso Utenti Web» non premere Modifica e Salva. Il salvataggio riscrive tutte le righe mostrate, non solo quella cambiata. Per un cliente si usa la scheda in Clienti e Fornitori, «Accesso web».

**Attenzione, fino a questo rilascio:** in «Rettifica Inventario» non usare «Aggiorna Giacenze» con «Accetta»: porta a zero anche gli articoli non contati.

**Pulizia della vecchia Produzione.** Le schermate del 2010 non sono piu nel programma. Restano quattro distinte di prova (GALAXY LE140, SMALL GX2612, ACTIVE C2615, ACTIVE E2625): il PO le toglie, se vuole, da «Distinta Base» con «Elimina»; e definitivo. Le tre vecchie routine dei numeri di serie le ha tolte lo script della Produzione; la tabella `produzione_seriali` resta ed e quella usata adesso.

**Ritorno indietro.** Il programma: sezione 3. Lo script dei lavori ha il suo rollback, che si rifiuta se ci sono lavori aperti: prima si chiudono o si annullano.

## 9. Assistenza tecnica: ordine alla fine del progetto (28/12/2026)

**IN ATTESA:** niente da eseguire finché il PO non dice che il progetto è finito; la serata la decide lui. Quest'ordine vale per tutto il rilascio finale e sostituisce quello delle sezioni 5.5 e 8. **La sequenza intera non è ancora provata in LAB:** si prova una volta sola, con gli script definitivi, insieme al giro completo di garanzie e resi (obbligatorio: l'ultimo, del 29/12/2026, è verde ma in parte precede l'ultima correzione di `GESTIONALE-RESI-RIPARAZIONE-1A`), e poi si scrive la lista unica per il PO.

**Prima della serata.** I file del sito del passo 1 della sezione 8 e i 46 file di `SITE-HIDDEN-PRICES-1A` già sui siti; programma di allineamento ricompilato da `master` `26abde2` o successivo; copia di sicurezza di ogni database.

| N. | Chi | Che cosa |
|---|---|---|
| 1 | **Enzo** | Dopo l'audit della [sezione 10](#10-prima-di-ogni-rilascio-audit-critico) e il sì di GERMANO: versione finale da `master`, al commit scritto nell'audit (almeno `b653322`, e solo dopo le condizioni qui sotto su Distinta base e documenti), da una copia pulita, versione nuova. **Si pubblica solo la compilazione Release x86, mai la Debug.** Prima di pubblicare, dal programma appena compilato, stampare una fattura in PDF e guardare tutte le pagine: se c'è una scritta che non fa parte della fattura, o manca un dato, non si pubblica e si avvisa GERMANO |
| 2 | PO | Ogni postazione di ogni negozio: aprire KeepStore, rispondere **Sì** all'aggiornamento, controllare il numero di versione, chiudere. Spuntare l'elenco qui sotto: con un No resta la versione vecchia. Nessuno apre «Operatori» prima della fine del passo 4 |
| 3 | PO, gestionali chiusi, `taikun` come `ks_taikun` | Tutti gli script, uno dopo l'altro, ognuno col suo verify e mai i rollback: [accettazione e lavorazione](ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md) (`ASSISTENZA_LAVORA_VERIFY_OK`); [consegna](ASSISTENZA_CONSEGNA_DB_SCRIPTS.md) (`ASSISTENZA_CONSEGNA_VERIFY_OK`); [e-mail dei resi](RECESSO_EMAIL_STATI_DB_SCRIPTS.md); [garanzie](GARANZIA_DB_SCRIPTS.md) (`GARANZIA_VERIFY_OK`); voci di menu [«Resi»](GESTIONALE_RESI_MENU_DB_SCRIPTS.md) e [«Pannello del sito»](GESTIONALE_PANNELLO_SITO_MENU_DB_SCRIPTS.md). Poi [storico degli accessi](ACCESSI_SITO_DB_SCRIPTS.md) (`ACCESSI_VERIFY_OK`) e [avvisi per le iscrizioni](AVVISI_ISCRIZIONE_DB_SCRIPTS.md) (`AVVISI_VERIFY_OK`), poi [compensi degli agenti](AGENTI_COMPENSI_DB_SCRIPTS.md) (`AGENTI_COMPENSI_DB_VERIFY_OK`) e, nello stesso documento, l'ordine del sito (`AGENTI_ORDINE_SITO_DB_VERIFY_OK`), poi [storico dei listini](LISTINI_STORICO_DB_SCRIPTS.md) (`LISTINI_STORICO_VERIFY_OK`): **solo per questo serve Enzo** prima e dopo, perché crea trigger (errore 1419, come scritto nel documento). Poi il [conto vendite degli articoli](CONTO_VENDITE_DATI_DB_SCRIPTS.md) (`CONTO_VENDITE_VERIFY_OK`): cambia solo dati, quindi l'allineamento non lo porta negli altri database, dove si ripete a parte. Poi la [spedizione gratis dimenticata su 20 articoli](SPEDIZIONE_GRATIS_SCADUTA_DB_SCRIPTS.md) (`SPEDIZIONE_GRATIS_VERIFY_OK`): anche questo cambia solo dati e vale solo per `taikun`; serve la versione con `ca21f73`, altrimenti salvare un articolo può cancellare di nuovo la data di fine. Poi l'[archivio degli operatori](https://github.com/KeepStoreAdmin/KeepStoreRepo/blob/master/docs/script-database/OPERATORI_ARCHIVIO_DB_SCRIPTS.md) (`OPERATORI_VERIFY_OK`, nel deposito privato del gestionale; `GESTIONALE-OPERATORI-ARCHIVIO-1A`): solo con tutte le postazioni già aggiornate. Poi i [conti di «Arrotonda»](PRIMA_NOTA_ARROTONDA_DB_SCRIPTS.md) (`ARROTONDA_VERIFY_OK`): due campi e due valori. Poi, **non ancora eseguiti**: i [blocchi fra operatori, F9](F9_BLOCCHI_DB_SCRIPTS.md) (`BLOCCHI_VERIFY_OK`; tre campi vuoti su una tabella), e subito dopo [«Riapri» della Produzione](PRODUZIONE_RIAPRI_DB_SCRIPTS.md) (`PRODUZIONE_RIAPRI_DB_VERIFY_OK`): il blocco `verify` si lancia con lo stesso account dello script; da quel momento non si rieseguono più i blocchi 1B dei lavori di produzione. Poi la voce di menu [«Scadenze»](GESTIONALE_SCADENZE_MENU_DB_SCRIPTS.md) (`SCADENZE_MENU_VERIFY_OK`), solo con il programma nuovo già installato. Gli script dei lavori ancora aperti si aggiungono qui |
| 4 | PO | **Primo controllo**, su `taikun`, sola lettura: `SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE' AND LEFT(TABLE_NAME, 3) = 'mh_';` Con **25** si prosegue (`001-schema.sql` del Marketplace è già su `taikun`); con un altro numero ci si ferma. Poi solo «Confronta», su ogni database: vedi «Funzioni e trigger» e «Cancellazioni» qui sotto. Poi mettere la spunta **«Commenta le istruzioni DROP»**, premere «Genera script», «Salva script...» e **aspettare il sì di Claude** che lo legge. Poi **un solo allineamento** da `taikun`: ogni database deve dare «OK», con un errore quel negozio resta chiuso; poi di nuovo «Confronta»: possono restare solo le cancellazioni previste. Poi, dallo stesso documento, [controllo dopo l'allineamento e trigger vecchi della produzione](PRODUZIONE_TRIGGER_VECCHI_DB_SCRIPTS.md): il controllo su `taikun` e in ogni altro database, lo script solo negli altri database (`PRODUZIONE_TRIGGER_OK`) e **solo se GERMANO ha dato il sì** a questa eccezione: la regola è che gli altri database li cambia soltanto il programma di allineamento. Per i trigger dello storico dei listini Enzo riaccende la fiducia ai creatori anche per questi minuti. **Poi, una volta per ogni negozio, prima di riaprire:** in «Operatori» il proprietario sceglie sé stesso, ruolo «Titolare», e salva; da quel momento solo il Titolare gestisce gli operatori. Subito dopo controlla ogni persona: Cognome e Nome nella casella giusta, ruolo scelto |
| 5 | PO (deciso il 28/12/2026). In ogni altro database, con il suo utente, prima di riaprire | Blocco `20261228_ASSISTENZA_DB_4_dati.sql` di [ASSISTENZA_CONSEGNA_DB_SCRIPTS](ASSISTENZA_CONSEGNA_DB_SCRIPTS.md), cambiando solo le due righe in alto: deve uscire `ASSISTENZA_DATI_OK`; senza, la numerazione dell'anno ripartirebbe da 1. Poi le tre voci di menu («Resi», «Pannello del sito», [«Scadenze»](GESTIONALE_SCADENZE_MENU_DB_SCRIPTS.md)): l'allineamento copia la struttura, non i dati. Poi il blocco `dati` di [PRIMA_NOTA_ARROTONDA](PRIMA_NOTA_ARROTONDA_DB_SCRIPTS.md), cambiando solo le due righe in alto: deve uscire `ARROTONDA_DATI_OK`. Poi il [conto vendite degli articoli](CONTO_VENDITE_DATI_DB_SCRIPTS.md), con i suoi blocchi e il numero letto in quel database: deve uscire `CONTO_VENDITE_VERIFY_OK` |
| 6 | PO, tutti i negozi | I 9 file del sito di `ASSISTENZA-CONSEGNA-WEB-4` e i 7 del passo 4c della sezione 8 (righe del registro). Poi, tutti insieme, i 17 file di `SITE-ACCESS-HISTORY-1A` e `SITE-SIGNUP-NOTICES-1A` (registro), **presi solo da una versione che contiene `SITE-TEMPORARY-PASSWORD-REUSE-1A`** ([#1182](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/1182), corregge `password.aspx.vb`): prima di allora la password provvisoria e gli avvisi non funzionano. L'utente del database del sito deve poter eseguire `AssistenzaStatoWeb` |
| 7 | PO | In «Permessi operatori»: dare a sé «Impostazioni e gettoni», ai tecnici togliere i prezzi e la schermata dei permessi. In «Impostazioni» dell'assistenza: tipo di documento dei ricambi («Crea») e cliente generico; in «Tabelle e prezzi» il prezzo al km. Prova a mano, compresi i tre controlli sugli agenti scritti qui sotto, poi si riapre |

**Funzioni e trigger: due avvisi (30/12/2026).** Un server può rifiutare la creazione di funzioni e trigger.
1. **Prima della serata** ripetere la lettura di controllo su **ogni server** che ospita un database, non solo su quello di `taikun`: l'esito di uno non vale per gli altri.
2. **Prima di allineare** fare «Confronta». Se elenca funzioni o trigger e su quel server la creazione è bloccata, **fermarsi e non applicare**: il programma prima toglie l'oggetto e poi lo ricrea, e se la seconda parte viene rifiutata l'oggetto manca. Si riparte quando il blocco è tolto.

**Cancellazioni nell'allineamento (02/01/2027).** Il programma parte con le cancellazioni **attive**: ciò che esiste solo nel negozio verrebbe eliminato, tabelle e dati compresi. Per questo la spunta «Commenta le istruzioni DROP» si mette sempre, **prima** di «Genera script»; se la si mette dopo, premere di nuovo «Genera script». Nello script restano attive alcune righe `DROP` seguite dalla loro ricreazione: sono giuste, non si tocca niente a mano. Prima di «Esegui script» Claude legge il file salvato e controlla tre cose: nessuna cancellazione attiva senza ricreazione, nessuna colonna accorciata (il programma lo farebbe senza avvisare), nessun riferimento a un altro database. Se «Confronta» mostra **solo in destinazione** una tabella, una colonna, un indice, una chiave esterna, una vista, una procedura, una funzione, un evento o un trigger diverso dai tre qui sotto, **fermarsi** e mandare l'elenco a Claude. Sono previsti soltanto i tre trigger `CaricaArticoloPadreProduzione`, `ScaricaArticoliDaProduzione` e `CaricaArticoliDaProduzione`, che toglie lo script a parte, e le nove procedure vecchie `Newproduzione`, `Modproduzione` e `Delproduzione`, anche con `_righe` e `_seriali`, che possono restare. Il programma inoltre non confronta le regole `CHECK` delle tabelle che esistono già: le confronta il controllo dopo l'allineamento; se una è diversa ci si ferma.

**Perché un allineamento solo.** Garanzie e voce «Pannello del sito» vogliono tutte le postazioni aggiornate: installando prima, la condizione vale già quando partono gli script, e l'allineamento li porta tutti insieme. Il programma nuovo si apre anche senza script (controllato leggendo il codice, da provare): Resi, garanzie e operatori controllano che cosa c'è nel database; l'assistenza avvisa e non salva, e resta ferma fino al passo 5.

**Compensi degli agenti (`GESTIONALE-AGENTI-CALCOLO-1A`).** Vale l'ordine unico, senza eccezioni. Il programma nuovo senza lo script avvisa «Non riesco a calcolare la percentuale dell'agente» e la riga resta a zero: dal passo 2 fino all'allineamento del passo 4 non si salvano documenti con un agente. Il programma vecchio funziona anche con lo script già eseguito, quindi una postazione in ritardo non dà errori (provato sul LAB; il programma nuovo senza script è solo letto nel codice). Dopo l'allineamento e prima di riaprire, tre controlli:
1. **In ogni database**, sola lettura, deve uscire **2**; con un altro numero quel negozio resta chiuso e si ripete «Confronta»:
   `SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND ROUTINE_NAME IN ('ProvvigioneAgente','ProvvigioneAgenteLeggi');`
2. **In ogni negozio**, dal gestionale, un documento di prova con un agente che ha una percentuale: il compenso deve comparire. Se esce «Non riesco a calcolare la percentuale dell'agente», all'utente del gestionale manca il permesso sulle procedure (lo dà Enzo): il conteggio dice che ci sono, non che si possono usare.
3. **Su ogni sito**, un ordine di prova con un cliente che ha un agente: se fallisce, manca il permesso all'utente del sito (lo dà Enzo).

La versione `caa5020` non va usata: cerca una funzione che su `taikun` non si può creare.

**Conti di «Arrotonda» (`GESTIONALE-CONTABILITA-UNIONE-1A`).** Vale l'ordine unico, senza eccezioni. Il programma nuovo senza lo script salva tutti i documenti; quelli con «Arrotonda» danno un avviso e restano senza prima nota (provato): dopo lo script si registrano da «Contabilizza». Il programma vecchio con lo script già eseguito lavora come prima (letto nel codice).

**Produzione e Distinta base: condizione prima del rilascio (`GESTIONALE-PRODUZIONE-UNICA-1A`).** La versione finale si compila solo dopo che in `master` sono entrate anche le correzioni della Distinta base e dei suoi prezzi: GERMANO ha scelto il 02/01/2027 di unirle insieme alla grafica nuova. Il commit minimo del passo 1 si aggiorna allora. Gli script F9 e «Riapri» si eseguono nella stessa serata del programma, con tutte le postazioni aggiornate.

**Documenti: seconda condizione prima del rilascio.** La versione finale si compila solo dopo che in `master` sono entrate anche le correzioni gravi dei documenti. Anche per queste si aggiorna allora il commit minimo del passo 1.

**Da decidere prima della serata.** GERMANO dice se i tre trigger vecchi si tolgono negli altri database con lo script a parte. Senza il suo sì lo script non si esegue, i trigger restano e in quei negozi la Produzione si ferma con un messaggio.

**Ancora da provare prima della serata.** La sequenza intera; lo script che toglie i trigger vecchi lanciato da SQLyog e con un utente senza il permesso sui trigger; il programma di allineamento vero con la spunta «Commenta le istruzioni DROP». Finché mancano, l'audit della sezione 10 non può dare «PRONTO».

**Se manca una postazione.** Quella postazione **resta chiusa finché non è aggiornata**: dopo gli script il programma vecchio non salva più l'assistenza. Gli altri passi si fanno lo stesso, ma per prudenza, finché ne manca una, nessuno registra garanzie (il programma vecchio le mostra come recessi dal sito e può cambiarne lo stato) e non si aggiunge la voce «Pannello del sito», finché non è aggiornata. La voce si aggiunge dopo, a mano in ogni database: non serve un altro allineamento.

**Elenco delle postazioni da spuntare.** Qui resta vuoto: il repository è pubblico, i nomi si scrivono solo sulla copia del PO.

| Negozio | Postazione | Versione letta | Aggiornata | Chiusa |
|---|---|---|---|---|
| | | | ☐ | ☐ |
| | | | ☐ | ☐ |
| | | | ☐ | ☐ |

## 10. Prima di ogni rilascio: audit critico

Regola di GERMANO del 30/12/2026, PERMANENTE. Prima di pubblicare, Claude rilegge il lavoro in modo critico e indipendente, senza dare per buone le proprie conclusioni, e consegna a GERMANO un rapporto breve in parole semplici. **Il rilascio lo decide solo GERMANO:** un verdetto «Pronto» non è un permesso di pubblicare.

**Verdetto, uno solo:**
- **PRONTO:** nessun problema aperto che tocchi dati, soldi, accessi o il lavoro di ogni giorno.
- **CONDIZIONATO:** si può pubblicare solo dopo le condizioni elencate, ognuna con chi la fa e come si controlla.
- **BLOCCATO:** c'è almeno un problema grave, oppure manca una prova indispensabile. Una prova non eseguita non vale mai come superata.

**Che cosa contiene il rapporto:**
1. Commit esatto e script compresi.
2. Problemi trovati, dal più grave, con l'effetto pratico.
3. Prove **superate**, **fallite** e **non eseguite**, in tre elenchi separati; per le ultime, il motivo.
4. Rischi che restano, distinguendo ciò che è verificato da ciò che è supposto.
5. Backup: di che cosa, chi lo fa, e se è stato controllato che si possa riaprire.
6. Ripristino: i passi per tornare indietro, chi li fa, e se sono stati provati.

Se dopo il rapporto cambiano il commit o gli script, il verdetto decade: si ricontrolla ciò che è cambiato e se ne dà uno nuovo.
