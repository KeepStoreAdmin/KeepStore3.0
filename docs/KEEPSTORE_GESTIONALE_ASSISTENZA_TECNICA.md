# Gestione assistenza tecnica - manuale di progetto

**Stato: PROGETTO v1 del 26/12/2026, da approvare dal PO. Nessun codice e nessuna modifica al database finché il PO non approva.**

Mandato del PO (26/12/2026): «creare un manuale dove voglio prima progettare tutto e poi partire con il codice». La funzione esiste nel gestionale ma non è mai stata usata né provata; i dati presenti sono di prova.

Come leggerlo: le sezioni 1-3 dicono da dove si parte, le 4-12 che cosa si costruisce, la 13 in che ordine, la 14 le decisioni che servono dal PO. Dove c'è scritto **proposta** la scelta è ancora aperta.

## 1. Obiettivo

Un solo posto per seguire un oggetto lasciato in riparazione, dal banco alla riconsegna.

- **Al banco:** accettare in circa un minuto, con ricevuta ed etichetta stampate. È un obiettivo da misurare col cronometro, non un risultato.
- **In laboratorio:** ogni tecnico vede che cosa deve fare, scrive che cosa ha fatto, i ricambi e i costi.
- **Per il cliente:** sa a che punto è la riparazione senza telefonare, approva il preventivo dal telefono, riceve un avviso quando è pronta.
- **Per il titolare:** margine di ogni riparazione, riparazioni ferme, oggetti non ritirati, compensi dei tecnici da pagare e pagati.
- **Per altri settori:** calzolaio, sartoria e abiti da sposa, orologi, biciclette, senza cambiare il programma.

**Fuori dal progetto (PO):** la gestione dei centri assistenza autorizzati dai marchi.

## 2. Che cosa esiste già

### 2.1 Maschere (menu Assistenza, `Forms/Interventi` di `KeepStoreRepo`)

| Maschera | A che cosa serve | Che cosa se ne fa |
| --- | --- | --- |
| `frmListaInterventi` | elenco delle schede per anno | si rifà (sezione 6.1) |
| `frmSchedaIn` | scheda con Entrata, Fasi di lavorazione, Ricambi, Uscita | si rifà e si divide in accettazione, scheda e consegna |
| `frmTipoBene`, `frmVarianti` | tipi di oggetto e lavorazioni con prezzo | si allarga: diventa «Tipi e riparazioni frequenti» |
| `frmTipoDocumentoInt` | tipi di documento d'acquisto del cliente | resta, dentro le impostazioni |
| `frmLiquidazioneCollaboratori` | compensi per collaboratore | si rifà (sezione 10) |
| `frmFirma`, `frmFirmaDesktop` | firma su tavoletta Wacom o col mouse | si riusano |
| `frmListImage` | foto della scheda | oggi non è raggiungibile: si riusa l'idea, si collega alla scheda |

### 2.2 Tabelle

| Tabella | Contenuto | Uso nel progetto |
| --- | --- | --- |
| `schedeinterventoin` | la scheda: cliente, oggetto, difetto, seriali, garanzia, firma, acconto | resta la tabella principale |
| `schedelavorazione` | fasi: stato, data, operatore, in sede o fuori, motivazione, costo | resta, è la cronologia |
| `statointerventi` | sette stati con il colore | si allarga (sezione 5) |
| `schedadocumenti` | ricambi della scheda | resta |
| `schedeinterventoout` | riconsegna e totali | resta, una sola per scheda |
| `schedatipobene`, `schedatipobenevariante` | tipi e lavorazioni con prezzo | si allargano: sono già le «riparazioni frequenti» |
| `schedainterventoin_varianti` | lavorazioni scelte per la scheda | resta |
| `schedelavorazionefoto` | foto | resta |
| `schedeinterventotipodocumento` | documento d'acquisto | resta |
| `tokencollaboratori` | compenso per tecnico e scheda, pagato sì/no | si allarga (sezione 10) |

### 2.3 Area del cliente

Esiste ed è in linea una pagina «Stato della riparazione»: con il codice della scheda mostra prodotto, stato, data dell'ultimo aggiornamento e note. Provata il 26/12/2026: funziona con il codice da solo; con l'indirizzo che il programma scrive oggi nel QR risponde «Riparazione non trovata». I sorgenti della pagina non sono in nessun repository: il repository `StatoRiparazioniWeb` è vuoto. Non risultano notifiche al cliente nel codice del gestionale letto: esiste solo la casella «SMS» sulla scheda.

### 2.4 Che cosa non funziona oggi

**Provato** sulla copia di prova del database o sulla pagina in linea:

1. L'elenco si apre vuoto finché non si cambia l'anno (`frmListaInterventi.vb:31,51`).
2. «Elimina» cancella solo la scheda e lascia nel database le sue fasi e la sua chiusura (`:172`).
3. La stessa scheda si può chiudere più volte, con importi diversi.
4. Il QR della ricevuta porta a un indirizzo sbagliato (`frmSchedaIn.vb:836,969`).

**Letto nel codice, non ancora riprodotto a maschera aperta:**

5. La quantità dei ricambi non moltiplica il prezzo (`frmSchedaIn.vb:595,1567,1600`).
6. Il totale non considera acconto, IVA e lavorazioni scelte (`:593-608`); le ore sono solo intere.
7. La consegna non crea un documento e non scarica i ricambi dal magazzino (`:346-391`).
8. Il numero della scheda è calcolato dal programma all'apertura (`:506`): due postazioni insieme possono avere lo stesso numero.
9. Il documento d'acquisto si perde in Modifica (`:225,443`); un salvataggio usa una colonna che non esiste (`:472`).
10. L'elenco non distingue le aziende.
11. Il pagamento di un compenso segna pagati tutti i tecnici della scheda.
12. La stampa richiede Word e ha testi, anno e indirizzo web fissi.

Conclusione: le **tabelle** sono una buona base, le **maschere** vanno rifatte. Correggerle una riga alla volta costerebbe di più e lascerebbe l'inserimento lento.

## 3. Confronto con i software esistenti

Pagine lette il 26/12/2026. Sono **dichiarazioni dei venditori**: nessun programma è stato provato.

| Software | Che cosa riprendiamo |
| --- | --- |
| [iRepairOS](https://i-repair.it/irepairos/) e [guida](https://i-repair.it/gestione-riparazione-cellulare/) | cliente dal numero di telefono; guasti già pronti per categoria; danni già presenti con foto; barra «che cosa manca»; preventivo con validità e scadenza; codice di sblocco cancellato alla consegna; collaudo firmato; avvisi per oggetti non ritirati a 30, 60 e 90 giorni. Dichiara 2 minuti per accettare un telefono |
| [Fix-Book](https://fix-book.it/funzionalita/ticket-commesse/) | stati con nome e colore propri; messaggio WhatsApp già scritto per ogni stato, spedito dall'operatore; preventivo accettato o rifiutato dal telefono, con il motivo; etichetta che riapre la scheda; storico per IMEI; rientro in garanzia collegato alla scheda di prima; muletto |
| [MyRepair](https://www.myrepair.it/moduli.aspx) | listino delle riparazioni con prezzo e tempo; collaudo per categoria; acconti e saldi in linea; richiesta di recensione dopo il ritiro; campi liberi. Dichiara circa 60 secondi per foto, codice, firma e controlli |
| [RepairOS](https://www.repairos.it/en/come-funziona) | area del cliente senza registrazione; ordine del ricambio collegato alla riparazione; ogni cambio di stato con data, ora e operatore. Dichiara circa 30 secondi per aprire una scheda |
| [Gestendo](https://www.gestendo.it/software-gestione-interventi/) | più acconti e scadenze per scheda; copia di una scheda; campi per settore |
| [Phonilab](https://phonilab.fr/it/faq/) | catalogo per categorie, marchi e modelli; stampa termica o A4 |
| [e-Share](https://www.e-share.me/faq/) | seriale e costo del singolo pezzo. La parte riparazioni non è descritta nelle pagine leggibili |
| [Zerocloud](https://zerocloud.it/dealer-it/) | rapporto d'intervento firmato. Orientato a chi vende informatica e telefonia |
| [RAD Repairs](https://radrepairs.com/documentation/tickets.html) | tasti «Crea», «Crea e stampa», «Crea e assegna a me»; controlli legati al tipo di guasto; «Le mie riparazioni»; ricambio ordinato = scheda in attesa ricambi |
| [RepairShopr](https://www.repairshopr.com/features) | cambio di stato e nota in un solo passaggio; etichetta stampata alla creazione; schermo da laboratorio che si aggiorna da solo |
| [RO App](https://roapp.io/work-order-software-20352/) | pacchetti lavoro + ricambi; ricambio riservato alla scheda; moduli con campi configurabili per settore |
| [RepairNexus](https://repairnexus.ca/repair-work-order-management/) | reclamo in garanzia legato alla riparazione originale. È per macchine industriali |
| [evidencija POS](https://evidencija-pos.com/features/inventory) | si vede quale pezzo è montato su quale riparazione |
| [TSF Computers](https://tsfcomputers.com/faq.html) | non è un gestionale ma un tecnico: il suo cliente vede lo stato con numero della pratica e ultime 4 cifre del telefono |
| [Confronto di i-repair](https://i-repair.it/gestionale-riparazioni-smartphone-confronto/) | scritto da un venditore che si dichiara di parte: utile solo come elenco di criteri |

**Dove possiamo fare meglio.** In nessuna delle pagine lette è descritto un compenso per riparazione con estratto e pagamento: al massimo ore, statistiche o provvigioni per agenti. Qui KeepStore può avere qualcosa in più. In più anagrafica, magazzino, documenti e sito sono già nostri: non serve importare niente.

**Che cosa non copiamo:** canoni e crediti, funzioni a pagamento a pezzi, lettura del telefono da cavo USB (forse più avanti), registro dell'usato.

## 4. Il percorso di una riparazione

```
 BANCO            LABORATORIO                                   BANCO
 Accettata  ->  Diagnosi  ->  [Attesa cliente]  ->  In lavorazione  ->  Collaudo  ->  Pronta  ->  Consegnata
                                  |  rifiuta            |      ^                                    |
                                  v                     v      |                                    v
                         Da restituire           [Attesa ricambi]                          Rientro in garanzia
                                                                                        (nuova scheda collegata)
```

- **Prezzo fisso** (vetro, batteria): si salta il preventivo, il prezzo è già accettato al banco.
- **Con tetto di spesa:** il cliente autorizza fino a un importo; il programma chiede il preventivo solo se si supera.
- **Da preventivare:** la scheda si ferma in «Attesa cliente» finché non risponde.
- **Mentre aspetta:** pellicola, orlo, tacco: accettazione, lavoro e incasso in una sola schermata, senza passaggi intermedi.
- **Rientro in garanzia:** nuova scheda collegata a quella di prima; il compenso già maturato segue la regola della sezione 10.

## 5. Gli stati

Oggi gli stati sono sette, con nome e colore. La **proposta** è separare due cose:

- il **nome** dello stato, che ogni negozio scrive come vuole («Dal calzolaio», «In prova»);
- la **fase**, fissa, che il programma usa per ragionare: Accettata, Diagnosi, Attesa cliente, Attesa ricambi, Lavorazione, Collaudo, Pronta, Consegnata, Chiusa senza riparazione.

Ogni stato dice anche: quale testo vede il cliente (o nessuno), quale avviso parte, dopo quanti giorni la scheda è «ferma». I sette stati di oggi si collegano alle fasi senza perderne nessuno.

Un cambio di stato è **un gesto solo**: stato, nota facoltativa, avviso al cliente sì/no. Restano sempre data, ora e operatore.

## 6. Schermate

I disegni qui sotto dicono contenuto e ordine, non l'aspetto. L'aspetto segue lo stile approvato ([sezione 7 delle schermate](KEEPSTORE_GESTIONALE_SCHERMATE.md#7-stile-keepstore-delle-maschere-decisione-po-14122026)); dopo le risposte del PO si prepara la bozza a colori con i pezzi veri, da approvare prima del codice.

### 6.1 Elenco riparazioni

```
[ Cerca: numero, cliente, telefono, IMEI, etichetta ........ ]
( Aperte 24 )( Mie 6 )( Attesa cliente 3 )( Attesa ricambi 5 )( Pronte 7 )( Ferme 4 )( Consegnate )( Tutte )
| N. | Ingresso | Cliente | Telefono | Oggetto | Difetto | Stato | Tecnico | Prevista | Da incassare |
[Nuova riparazione F2] [Apri] [Cambia stato F6] [Consegna F8] [Avvisa F9] [Stampa] ...        [Guida]
```

- Si apre sulle riparazioni **aperte**, di qualunque anno.
- Una lettura di etichetta o QR apre subito la scheda.
- «Ferme» raccoglie quelle senza movimento da troppi giorni e gli oggetti pronti non ritirati.
- Per il laboratorio c'è la **vista a colonne** per fase, da tenere su uno schermo: seconda fase, non subito.

### 6.2 Accettazione rapida (la schermata più importante)

```
1 CLIENTE    [ telefono, cognome o tessera ]  -> trovato: nome, ultime riparazioni | nuovo: solo nome e cellulare
2 OGGETTO    (Cellulare)(Tablet)(Notebook)(Console)(Altro)   Marca [ ]  Modello [ ]  IMEI/seriale [ ]
3 DIFETTO    (Vetro rotto)(Batteria)(Non carica)(Non si accende)(Bagnato)(Dati)   Note [ ]
4 CONDIZIONI (Graffi)(Ammaccature)(Non provabile)   LASCIA (Custodia)(SIM)(Caricatore)   Foto   Sblocco [ ]
5 ACCORDO    (Prezzo fisso 89,00)(Fino a ___)(Da preventivare)   Pronta il [ ]   Acconto [ ]
Manca: niente            [Salva e stampa F10]  [Salva e aggiungi un altro oggetto]  [Mentre aspetta]
```

Regole di velocità:

1. **Il cursore parte dal telefono.** Un numero già noto riempie tutto il cliente.
2. **Un tasto al posto di un testo.** I difetti cambiano col tipo di oggetto e portano prezzo, durata, garanzia e compenso proposti.
3. **Obbligatori solo:** nome, un recapito, tipo di oggetto, difetto, accordo sul prezzo. Una riga dice sempre che cosa manca.
4. **Il resto si completa dopo.** La scheda è valida e resta segnata «Da completare» in elenco.
5. **Marca e modello** si propongono da quelli già usati; l'IMEI si legge col lettore e se è già passato da noi lo dice subito.
6. **Salva e stampa** fa tutto insieme: numero, ricevuta, etichetta, avviso col collegamento.
7. **Un cliente con tre telefoni** non si riscrive tre volte.
8. **Tutto da tastiera;** i tasti grandi vanno bene anche col tocco.
9. **Lo scaffale e il tecnico** si possono indicare dopo.

Restano disponibili, in «Altri dati», tutti i campi di oggi che servono a pochi: documento d'acquisto, garanzia, salvataggio dei dati, secondo seriale.

### 6.3 Scheda di lavorazione

```
N. 1234  Cliente  Oggetto                                      Stato [ In lavorazione v ]   Tecnico [ ]
+ Riepilogo -----------+ + Lavoro ------------------------------------------------------------+
| difetto, condizioni, | | data  operatore  passo            minuti  nota interna   al cliente |
| foto, accordo,       | |-------------------------------------------------------------------- |
| cronologia avvisi    | | RICAMBI  codice/lettore   q.tà  costo  prezzo  disponibile  da ordinare|
+----------------------+ | COLLAUDO [x] schermo [x] audio [ ] ricarica [ ] rete               |
| Costo  Prezzo Margine| +--------------------------------------------------------------------+
[Passo F5] [Ricambio F7] [Foto] [Preventivo] [Pronta]                          [Salva] [Chiudi]
```

- Il tecnico scrive **un passo**: che cosa ha fatto, minuti, nota per sé e, se serve, nota per il cliente. Le due note sono sempre separate.
- **Lavoro fuori sede** (laboratorio esterno): dove, quando è partito, costo, giorni passati.
- **Ricambio che manca:** «Da ordinare» mette la scheda in «Attesa ricambi» e il pezzo in un elenco unico degli acquisti.
- **Costi e margine** si vedono solo con il permesso.
- **Collaudo:** l'elenco dei controlli dipende dal tipo di oggetto.

### 6.4 Consegna

```
N. 1234   Lavoro 60,00   Ricambi 45,00   Sconto 0,00   Totale 105,00   Acconto -20,00   DA PAGARE 85,00
Ritira (il cliente)(un'altra persona: nome, documento)   Garanzia [ 90 giorni ]   Pagamento [ ]   Firma
[Consegna e incassa F10]   [Consegna senza riparazione]
```

La scheda si consegna **una volta sola**; per correggere si riapre, con permesso e motivo. Totali e IVA li calcola il database, come per gli altri documenti.

### 6.5 Impostazioni assistenza

Una schermata sola, «elenco e scheda», con: tipi di oggetto e riparazioni frequenti (prezzo, minuti, garanzia, ricambio collegato, compenso); stati; controlli di accettazione e collaudo; campi del settore; testi delle stampe; testi degli avvisi; regole dei compensi.

## 7. Ricambi, magazzino e documento

Regola del gestionale: giacenze, numeri, IVA e totali li decide il database con i documenti. **Proposta**, da verificare sul codice prima di decidere:

- ogni riparazione con un importo ha un suo **conto**, cioè un documento interno di tipo «Riparazione» che **impegna** i ricambi;
- alla consegna il conto diventa scontrino o fattura con la normale trasformazione dei documenti, e solo allora i pezzi escono dal magazzino;
- il lavoro è una riga con un articolo di servizio, così entra nelle statistiche di vendita;
- l'acconto si registra come incasso, non come semplice nota.

Vantaggio: niente seconda contabilità dentro l'assistenza. Rischio: tocca documenti e magazzino, quindi è la fase più delicata e ha un sì del PO a parte.

## 8. Area del cliente sul sito

**Proposta:** una pagina sola dentro il sito KeepStore, valida per ogni azienda, al posto di quella separata di oggi. Il vecchio indirizzo continua a funzionare e rimanda alla nuova.

Il cliente ci arriva dal QR della ricevuta, dal collegamento dell'avviso o, se è registrato, da «Le mie riparazioni» nel suo account. Vede:

- a che punto è, con le fasi in parole semplici e la data prevista;
- il **preventivo**, da accettare o rifiutare, con data e ora registrate e scadenza;
- le note scritte per lui e, se il negozio vuole, le foto;
- quanto resta da pagare, orari e indirizzo; a consegna avvenuta la garanzia.

Regole: codice lungo e casuale nel collegamento, diverso dal numero della scheda; scritto a mano servono numero e ultime 4 cifre del telefono, con tentativi limitati; niente nome completo, telefono, IMEI intero o codice di sblocco nella pagina; pagina esclusa dai motori di ricerca; ogni negozio vede solo le sue. Pagare in linea è possibile in seguito, con un progetto a parte.

## 9. Avvisi al cliente

| Quando | Testo di esempio (modificabile) |
| --- | --- |
| Accettata | «Abbiamo preso in carico {oggetto}, riparazione {numero}. Segui qui: {collegamento}» |
| Preventivo | «Il preventivo per {oggetto} è di {importo}. Accetta o rifiuta qui: {collegamento}» |
| Attesa ricambi | «Abbiamo ordinato il ricambio, arrivo previsto {data}» |
| Pronta | «{oggetto} è pronto. Da pagare {importo}. Orari: {orari}» |
| Non ritirata | dopo 30, 60 e 90 giorni, con testo più deciso |
| Dopo la consegna | garanzia ed eventuale richiesta di recensione |

| Canale | Come funziona | Costo indicativo | Giudizio |
| --- | --- | --- | --- |
| E-mail | parte da sola dalla posta del negozio | nessuno in più | subito |
| WhatsApp con un clic | si apre la chat col testo pronto, l'operatore preme Invia | gratis | **subito**: il programma non sa se è stato consegnato |
| SMS automatico | fornitore italiano; il nome del negozio come mittente va [registrato AGCOM](https://alias.agcom.it/) | da circa 0,045 a 0,098 € a messaggio ([Aruba](https://www.aruba.it/listino-sms.aspx), [Skebby](https://www.skebby.it/prezzi/pacchetti-invio-sms/)) | secondo passo |
| WhatsApp automatico | [servizio ufficiale di Meta](https://developers.facebook.com/documentation/business-messaging/whatsapp/pricing): testi approvati da Meta, consenso del cliente, attivazione per ogni azienda | circa 0,025 € per gli avvisi di servizio secondo una [fonte terza](https://www.calypso.so/whatsapp-api-pricing/italy); regole in cambio dal 01/01/2027 | terzo passo, se i volumi lo giustificano |

- Prezzi IVA esclusa, letti il 26/12/2026 e da ricontrollare al momento della scelta.
- **Mai** programmi non ufficiali per WhatsApp: si rischia il blocco del numero del negozio.
- Ogni avviso resta scritto nella scheda: canale, testo, ora, operatore, esito. «Consegnato» solo se il fornitore lo conferma.
- Il cliente sceglie il canale all'accettazione. Gli avvisi sulla riparazione sono separati dalla pubblicità.
- Le credenziali dei fornitori sono per azienda e seguono lo [standard dei segreti](KEEPSTORE_SECRET_PROTECTION_STANDARD.md).

## 10. Compensi dei tecnici

**Come nasce.** Ogni riparazione frequente propone un compenso: importo fisso, percentuale sul lavoro o percentuale sul margine. Si può cambiare a mano, con permesso. Più tecnici sulla stessa scheda hanno ognuno il suo.

**Il suo percorso (proposta):**

```
Previsto  ->  Maturato (consegnata e pagata dal cliente)  ->  In pagamento  ->  Pagato (data, modo, nota)
                     |
                     v
             Annullato o stornato (rientro in garanzia, riparazione non riuscita)
```

**Schermata «Compensi tecnici».**

```
Tecnico [ tutti ]  Dal [ ] Al [ ]   ( Da pagare 340,00 )( Pagati )( Previsti )( Tutti )
| [x] | Consegna | N. | Cliente | Oggetto | Lavoro | Incassato | Compenso | Stato | Pagato il |
Scelti: 12 riparazioni, 180,00           [Paga i selezionati] [Estratto] [Correggi] [Esporta]
```

- **Paga i selezionati** crea un pagamento con data, modo e nota; riguarda **solo il tecnico scelto**.
- **Un pagamento fatto non si modifica:** si corregge con una riga in più o in meno, sempre tracciata.
- **Estratto riparazioni** per tecnico e periodo, stampato o in PDF, con le righe una per una e lo spazio per la firma di ricevuta.
- Il tecnico vede i **propri** compensi; quelli di tutti solo chi ha il permesso.
- Busta paga, ritenute e ricevute fiscali restano al consulente: il programma dà l'estratto.

## 11. Stampe con FastReport

Stesso metodo delle altre stampe del gestionale: modello `.frx` nella cartella `Stampe`, anteprima, PDF, logo dell'azienda. Word non serve più. Condizioni, importi e orari stanno nelle impostazioni dell'azienda, non nel modello.

| Stampa | Formato | Contenuto essenziale |
| --- | --- | --- |
| Ricevuta di accettazione | A4 con tagliando, oppure 80 mm | cliente, oggetto, difetto, condizioni, accessori, accordo, acconto, data prevista, condizioni, firma, QR |
| Etichetta | per stampante di etichette | numero, codice a barre, cognome, oggetto, data |
| Scheda laboratorio | A5 | difetto, note interne, controlli, spazio per appunti |
| Preventivo | A4 | lavori, ricambi, IVA, validità, firma |
| Rapporto di consegna | A4 o 80 mm | lavori fatti, ricambi montati, collaudo, garanzia, firma |
| Sollecito di ritiro | A4 | giorni passati, importo, termini |
| Estratto compensi | A4 | righe, totale, pagamento, firma |

Il codice di sblocco **non compare in nessuna stampa**.

## 12. Settori, privacy e database

### 12.1 Lo stesso programma per altri settori

Un **profilo di settore** cambia parole, campi, tasti e testi, non il programma. Si sceglie una volta e si può modificare.

| | Elettronica | Calzolaio | Sartoria, abiti da sposa |
| --- | --- | --- | --- |
| L'oggetto si chiama | Dispositivo | Scarpa, borsa | Capo |
| Dati propri | IMEI, sblocco, accessori | numero, colore, materiale | taglia, misure, tessuto, **data della cerimonia** |
| Tasti | Vetro, Batteria, Non carica | Tacco, Suola, Cucitura, Tinta | Orlo, Stringere, Cerniera, Ricamo |
| Passi tipici | diagnosi, riparazione, collaudo | lavorazione, finitura | prima prova, seconda prova, stiratura |
| Controlli finali | audio, rete, ricarica | incollaggio, simmetria | prova con il cliente |
| Particolare | rientri per IMEI | tanti pezzi piccoli, spesso «mentre aspetta» | **appuntamenti per le prove**, più acconti, consegna che non può slittare |

Per gli abiti da sposa la data della cerimonia comanda: in elenco le schede si ordinano per quella data e si segnala per tempo ciò che è in ritardo.

### 12.2 Dati personali e condizioni

- **Codice di sblocco:** facoltativo; meglio se il cliente sblocca davanti a noi o mette un codice provvisorio. Se si conserva: cifrato, visibile solo a chi lavora sulla scheda, cancellato alla consegna.
- **Firma:** si salva solo l'immagine, senza pressione né velocità. Per la firma con dati biometrici ci sono [regole specifiche del Garante](https://www.garanteprivacy.it/documents/10160/0/Linee+guida+in+materia+di+riconoscimento+biometricoe+firma+grafometrica.pdf).
- **Diritto alla riparazione:** il [D.Lgs. 25/09/2026 n. 176](https://www.normattiva.it/eli/id/2026/10/07/26G00191/ORIGINAL) (GU 233 del 07/10/2026) attua la direttiva UE 2024/1799. Il riparatore può dare al consumatore un modulo europeo gratuito con condizioni ferme per 30 giorni. La stampa del preventivo può predisporlo.
- **Oggetti non ritirati:** nessuna formula «dopo 90 giorni è nostro». Il riparatore non pagato ha diritti previsti dal [codice civile, art. 2756](https://www.brocardi.it/codice-civile/libro-sesto/titolo-iii/capo-ii/sezione-ii/art2756.html), con una procedura.
- **Da far leggere a un consulente** prima dell'uso: condizioni della ricevuta, garanzia sulla riparazione, preventivo, oggetti non ritirati, tempi di conservazione, consenso agli avvisi. Questo manuale non è un parere legale.

### 12.3 Database (proposta, nessuno script scritto)

Si riusano le tabelle esistenti. Le aggiunte si fissano fase per fase, con script per `taikun` eseguiti dal PO come `ks_taikun`.

| Dove | Che cosa si aggiunge |
| --- | --- |
| `schedeinterventoin` | scheda di origine (rientro), tecnico, codice lungo per il sito, tipo di accordo, canale di avviso, da completare, scaffale, data evento, collegamento al documento |
| `schedelavorazione` | minuti, nota per il cliente |
| `statointerventi` | fase, ordine, testo per il cliente, giorni di fermo |
| `schedatipobenevariante` | minuti, giorni di garanzia, articolo collegato, regola e valore del compenso |
| `schedadocumenti` | costo, da ordinare, passo di lavoro |
| `tokencollaboratori` | stato, data di maturazione, pagamento, nota |

Tabelle nuove, solo dove non c'è niente da allargare: campi e controlli del settore, loro valori, avvisi spediti, testi degli avvisi e delle stampe, pagamenti dei compensi. In più: numero della scheda assegnato dal database per azienda e anno; una sola consegna per scheda; indici sul collegamento alla scheda, che oggi mancano in quasi tutte le tabelle figlie.

I dati di prova si cancellano solo quando la nuova versione è pronta, con uno script mostrato prima al PO.

## 13. Ordine dei lavori

Ogni fase è un task con il flusso completo (analisi, revisioni, decisione, prove sulla copia del database) e finisce con qualcosa di usabile.

| Fase | Che cosa si può usare alla fine | Dipende da |
| --- | --- | --- |
| 0 | manuale approvato e bozza a colori di elenco e accettazione | risposte del PO |
| 1 | elenco, accettazione rapida, ricevuta, etichetta, impostazioni di base (già pensate per settore) | 0 |
| 2 | scheda di lavorazione, passi, ricambi, foto, collaudo, rientri | 1 |
| 3 | preventivo, consegna, incasso, documento e magazzino | 2 e sì del PO sulla sezione 7 |
| 4 | area del cliente, e-mail, WhatsApp con un clic | 1; l'accettazione del preventivo dalla 3 |
| 5 | compensi, estratto, pagamenti | 3 |
| 6 | profili Calzolaio e Sartoria, SMS automatici, vista a colonne, solleciti | 1-5 |

**Collaudo di ogni fase:** due aziende e due settori di prova, due postazioni insieme, sola lettura, tempi al banco misurati col cronometro.

## 14. Decisioni che servono dal PO

Accanto a ogni domanda c'è la **proposta**: se va bene basta dirlo.

| N. | Domanda | Proposta |
| --- | --- | --- |
| 1 | Alla consegna che cosa esce? | scontrino o fattura a scelta, dal conto della riparazione |
| 2 | Quando esce il ricambio dal magazzino? | impegnato quando lo si usa, scaricato alla consegna |
| 3 | Come si calcola il compenso? | importo fisso per tipo di riparazione, modificabile a mano |
| 4 | Quando matura il compenso? | a riparazione consegnata e pagata |
| 5 | Se l'oggetto rientra in garanzia? | nessun secondo compenso; il primo si toglie solo a mano |
| 6 | Quanti giorni di garanzia sulla riparazione? | 90, modificabili per tipo; testo da far vedere al consulente |
| 7 | Diagnosi se il cliente rifiuta il preventivo? | un solo importo per tipo di oggetto, deciso nelle impostazioni (il modulo di oggi ne riporta due diversi) |
| 8 | Quali avvisi per primi? | e-mail automatica e WhatsApp con un clic; SMS dopo |
| 9 | Dove si firma? | tavoletta o schermo già previsti; in alternativa sul telefono del cliente col QR |
| 10 | Quali stampanti al banco? | A4 per la ricevuta, una stampante di etichette |
| 11 | Il codice di sblocco? | facoltativo, cifrato, cancellato alla consegna |
| 12 | Più sedi o laboratori esterni? | laboratorio esterno sì, più sedi non subito |
| 13 | Quale secondo settore per la prova? | sartoria e abiti da sposa, il più diverso dall'elettronica |
| 14 | Area del cliente attuale | sostituirla con una pagina del sito; servono i sorgenti di quella di oggi |

Le risposte si scrivono qui, con la data, e diventano le regole del progetto.
