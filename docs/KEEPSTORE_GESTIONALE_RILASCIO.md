# Gestionale KeepStore: modifiche, merge e rilascio senza attendere Enzo (PROPOSTA)

Stato: **PROPOSTA, non ancora in vigore.** Entra in vigore solo dopo tre passaggi:
1. Enzo risponde alle domande della sezione 5;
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
| Compilazione della versione | Claude, sul PC del PO | Versione con `KeepStore/UpdateVersion.ps1`, compilazione Release con Visual Studio e Janus del PO, `Installazione/KeepStoreSetup.exe` |
| Pubblicazione | PO | `Installazione/upload.bat`: e l'unico passo verso l'esterno, e le password dentro lo script le vede solo il PO (Claude non lo apre) |
| Registro | Claude | Una riga nel [registro](KEEPSTORE_TASK_REGISTER.md) per ogni rilascio, con la versione e lo SHA |

## 3. Rete di sicurezza: si torna sempre indietro

- **Codice.** Ogni rilascio ha un'etichetta Git `v<versione>` sullo SHA rilasciato; nessuna versione si cancella o si riscrive. Si torna indietro con un nuovo commit che ripristina, mai con reset o force.
- **Programma.** Il `KeepStoreSetup.exe` di ogni rilascio resta nella storia del repository e in una copia locale datata. Per tornare alla versione precedente si ripubblica quel file.
- **Database.** Le maschere di norma non cambiano il database. Se serve, vale la regola di sempre: script solo su `taikun` come `ks_taikun`, provato prima sul LAB, con backup prima.
- **Debug.** Al login il gestionale prende la stringa di connessione dell'azienda dall'archivio centrale (`frmAccessi`), quindi in Debug si collegherebbe al **database vero**. Le prove a mano partono solo quando la sezione 5, domanda 3, ha stabilito come puntare a un database di prova. Fino ad allora le prove si fanno solo con il banco di Claude sul LAB.

## 4. Lavorare in due sullo stesso `master`

Oggi Enzo scrive direttamente su `master` («Rilascio versione AAAA.M.G.N»). Regole proposte:
- (a) prima di ogni lavoro si parte dall'ultimo `master`;
- (b) prima di ogni rilascio si controlla che `master` non sia cambiato dall'ultima prova; se e cambiato, si riprova;
- (c) un solo rilascio alla volta: chi rilascia avvisa l'altro;
- (d) le modifiche di Enzo passano anche loro da un ramo e una PR, se lui e d'accordo.

## 5. Domande per Enzo (una volta sola)

1. **Programma di installazione:** con quale strumento e quale file di progetto crei `KeepStoreSetup.exe` (Inno Setup, progetto di installazione di Visual Studio, altro)? Il file di progetto e nel repository?
2. **Aggiornamento dei clienti:** dopo `upload.bat` come arriva la nuova versione ai clienti (aggiornamento automatico all'avvio, `frmGestioneAggiornamentiAziende`, installazione a mano)? Si puo rilasciare prima a una sola azienda di prova?
3. **Debug su un database di prova:** come si punta il gestionale in Debug a un database di prova invece di quello vero (`frmBackDoor`, un'azienda di prova nell'archivio centrale, altro)?
4. **Compilazione:** configurazione e piattaforma che usi per il rilascio (Release, x86 o Any CPU), passi prima della compilazione e licenza di Janus: basta Janus installato sul PC del PO?
5. **Lavoro in due:** sei d'accordo con le regole della sezione 4? Preferisci che anche i tuoi lavori passino da una PR?
6. **PR aperte:** le PR #1-#4 di KeepStoreRepo le unisci tu, oppure le uniamo noi con il primo rilascio di prova?

## 6. Primo rilascio di prova

Una sola modifica piccola, per esempio Canali social ([KeepStoreRepo#1](https://github.com/KeepStoreAdmin/KeepStoreRepo/pull/1)), rilasciata prima, se possibile, a una sola azienda di prova. Si controlla che l'aggiornamento arrivi, che il programma parta e che la maschera funzioni. Poi si prova il ritorno alla versione precedente.

Solo dopo questa prova le modifiche alla classe comune e ai documenti (#2-#4) entrano in un rilascio, una alla volta.

## 7. Quando entra in vigore

Con il si scritto del PO dopo i punti 5 e 6, `AGENTS.md` cambia nella decisione «Gestionale». Il testo «merge di Enzo» diventa: «merge e compilazione della versione fatti da Claude con il si del PO per ogni PR; pubblicazione fatta dal PO».

Le altre regole restano:
- una maschera, un ramo, una PR;
- la catena di revisione;
- niente segreti nel repository;
- niente database vero nelle prove.
