# Gestione assistenza tecnica - manuale di progetto

**Stato al 27/12/2026: fase 1 e aggiunte 1B in `master` del gestionale, non rilasciate; script del database eseguito su `taikun` dal PO, verifica superata (`ASSISTENZA_DB_VERIFY_OK`, riferito dal PO). Fase 2, passo 1 (banco più semplice): scritto e provato sul LAB, vedi [6.8](#68-banco-più-semplice-passo-1-della-fase-2) e [13.4](#134-banco-più-semplice-2a-che-cosa-cè). Passo 2 (lavorazione in una sola schermata): [13.5](#135-lavorazione-in-una-sola-schermata-2b-che-cosa-cè). Richieste del PO del 27/12 sera (livelli, impostazioni, cambio importo, garanzia di 15 giorni): in `master` `95e9771`, non rilasciate, con uno script unico da eseguire prima, vedi 13.6. Passo 3 (domicilio) da fare ([13.3](#133-fase-2-ordine-scelto-dal-po-27122026)).**

Mandato del PO (26/12/2026): «creare un manuale dove voglio prima progettare tutto e poi partire con il codice». La funzione esiste nel gestionale ma non è mai stata usata né provata; i dati presenti sono di prova.

Come leggerlo: le sezioni 1-3 dicono da dove si parte, le 4-12 che cosa si costruisce, la 13 in che ordine, la 14 le decisioni prese dal PO e quelle ancora aperte. Dove c'è scritto **proposta** la scelta è ancora aperta.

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

Esiste ed è in linea una pagina «Stato della riparazione», un'applicazione separata nella cartella `Assistenza` di un solo sito. Il PO ne ha copiato il contenuto il 26/12/2026: ci sono la pagina e il programma compilato, non il codice sorgente. Il repository `StatoRiparazioniWeb` è vuoto. La pagina è piccola e si è potuta leggere lo stesso:

- con il codice della scheda mostra stato, data e nota dell'ultima fase; con l'indirizzo che il programma scrive oggi nel QR risponde «Riparazione non trovata» (provato);
- la riga «Prodotto» resta sempre vuota;
- la nota mostrata è la **stessa che il tecnico scrive per sé**: note interne e note per il cliente vanno separate;
- legge **un solo database**, quello configurato in quel sito: le altre aziende con un database proprio non possono usarla;
- non ha preventivo, firma, logo, né notifiche.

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

### 2.5 Il modulo di carta usato oggi

Il PO ha consegnato il 26/12/2026 il suo modulo Word: un foglio con numero progressivo già stampato, parte per il negozio e tagliando per il cliente. È la prova di che cosa serve davvero al banco. Ogni campo ha un posto nel programma:

| Sul modulo | Nel programma |
| --- | --- |
| Numero prestampato con la lettera | lo assegna il database al salvataggio, nella forma `0001/2027` (6.2) |
| Cognome e nome o ragione sociale, cellulare, e-mail | riquadro 1; e-mail facoltativa |
| Telefono fisso, città, eventuale riferimento | «Altri dati» |
| Laboratorio interno o esterno | «Chi lo ripara» |
| Accettazione presa da, data | da soli: operatore collegato e ora del salvataggio |
| Riparazione in garanzia | quarta scelta dell'accordo sul prezzo |
| Tipo di prodotto, marca e modello, seriale o IMEI | riquadro 2, con gli stessi tipi del modulo |
| Accessori | riquadro 4: ogni accessorio può avere il suo tagliando |
| Password o PIN | codice di sblocco, cifrato |
| Descrizione del problema | riquadro 3: tasti e testo libero |
| Spesa preventiva accettata, acconto, pagato | riquadro 5: «Fino a», acconto. «Pagato» si segna alla consegna o con «Mentre aspetta» |
| Copia dei dati, diagnosi disco, aggiornamento, ripristino | quattro tasti nel riquadro 3 |
| Intervento effettuato, ore, copia riuscita, firma del tecnico | scheda di lavorazione: passi, minuti, collaudo, nome del tecnico |
| Costo e documento della riparazione | consegna |
| Condizioni, privacy, firme | firma al banco e modulo A4 |
| Tagliando di riconsegna | tagliando del cliente da 80 mm, oppure parte bassa del modulo A4 |

**Da correggere nei testi di oggi, prima di copiarli:**

- il costo se il preventivo non è accettato compare con **due importi diversi**, e contrasta con la decisione 7 (diagnosi gratuita): si toglie;
- un consenso unico copre riparazione e offerte commerciali: vanno separati, perché per riparare il consenso non serve e per le offerte deve essere libero;
- le frasi che escludono ogni responsabilità, quella sui tre mesi e quella sul foro competente sono deboli verso un privato: le guarda il consulente (12.2);
- il cliente firma il ritiro con lo stesso foglio dell'accettazione: nel programma sono due firme in due momenti.

### 2.6 Il registro e il listino in Excel usati oggi

Il PO ha autorizzato il 26/12/2026 la lettura del registro delle assistenze dell'anno e del listino riparazioni. Sono stati ricavati solo conteggi e struttura; importi e dati dei clienti non entrano in questo documento, che è pubblico.

| Nel registro | Nel programma |
| --- | --- |
| Numero, data, cliente, tipo di prodotto, nota | accettazione |
| EXT | laboratorio esterno: non è raro, circa una riparazione su sei |
| Intervento chiuso | consegna |
| Retribuzione e il suo «sì» accanto | gettone; il «sì» si interpreta come «pagato», da confermare |
| Assistenza, ricambio, guadagno | importo al cliente, costo del ricambio e guadagno = importo - ricambio - gettone: la formula del registro torna su tutte le righe |
| Totali a fine pagina | **Riepilogo** per mese, tecnico e tipo: importi, ricambi, gettoni, guadagno. Sostituisce il registro |

**Che cosa insegnano i dati:**

- i cellulari sono circa la metà del lavoro, poi notebook, computer e console;
- sui cellulari contano schermo, batteria e copia dei dati; sui computer formattazione e installazione di programmi; sulle console pulizia e joypad. **I tasti dei difetti partono da qui**;
- il gettone è quasi sempre lo stesso importo fisso: si propone quello e si cambia solo quando serve;
- nel registro ci sono numeri ripetuti: è il motivo per cui il numero lo assegna il database;
- ci sono anche **interventi a domicilio**, con una numerazione a parte e un gettone diverso: oggi il progetto non li copre (sezione 14).

**Il listino** ha una riga per modello e una colonna per riparazione, in tre versioni: costo del ricambio, prezzo della riparazione, prezzo di vendita del solo ricambio. Quindi **il prezzo dipende dal modello**, non solo dal difetto: serve un listino vero, non un prezzo per tasto (6.6).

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

## 4. Il percorso, passaggio per passaggio

```
 BANCO            LABORATORIO                                   BANCO
 Accettata  ->  Diagnosi  ->  [Attesa cliente]  ->  In lavorazione  ->  Collaudo  ->  Pronta  ->  Consegnata
                                  |  rifiuta            |      ^                                    |
                                  v                     v      |                                    v
                         Da restituire           [Attesa ricambi]                          Rientro in garanzia
                                                                                        (nuova scheda collegata)
```

### 4.1 Tabella dei passaggi

| | Passaggio | Chi | Che cosa fa la persona | Che cosa fa il programma | Esce |
| --- | --- | --- | --- | --- | --- |
| 1 | Riconoscere il cliente | banco | scrive il cellulare (o il cognome) | cerca nelle riparazioni passate e in Clienti; se non c'è basta il nome | niente |
| 2 | Descrivere l'oggetto | banco | tocca il tipo, scrive marca e modello, legge l'IMEI | propone marche e modelli già usati; se l'IMEI è già passato mostra la scheda di prima | niente |
| 3 | Dire il difetto | banco | tocca uno o più tasti, aggiunge una frase | propone prezzo, durata, garanzia e gettone | niente |
| 4 | Segnare danni e pezzi | banco | tocca danni e accessori, fa una foto se serve | prepara un tagliando per ogni pezzo | niente |
| 5 | Accordarsi sul prezzo | banco | conferma «Fino a», acconto e data | dice che cosa manca | niente |
| 6 | Firmare e salvare | banco e cliente | il cliente firma, F10 | assegna il numero, registra l'acconto, avvisa | tagliandi, e-mail, WhatsApp |
| 7 | Diagnosi | tecnico | legge il tagliando col lettore, scrive il passo e i minuti | registra ora e nome, confronta il totale con l'importo accettato | niente |
| 8 | Chiedere al cliente (solo se si supera l'importo) | tecnico o banco | scrive la proposta in parole semplici | ferma la scheda in «Attesa cliente», registra la risposta e l'ora | avviso |
| 9 | Ricambi | tecnico | legge o scrive il pezzo; se manca «Da ordinare» | impegna il magazzino; mette il pezzo nell'elenco acquisti | niente |
| 10 | Riparazione | tecnico | un passo per volta | somma minuti, costi e margine | niente |
| 11 | Collaudo | tecnico | spunta i controlli del tipo di oggetto | non lascia segnare «Pronta» se manca un controllo obbligatorio | niente |
| 12 | Pronta | tecnico | «Pronta» | mette la scheda fra le pronte, avvia i giorni per il ritiro | avviso |
| 13 | Riconsegnare i pezzi | banco | legge i tagliandi dei pezzi | segnala il pezzo che manca | niente |
| 14 | Incassare | banco | scontrino o fattura, pagamento | crea il documento, scarica i ricambi, toglie l'acconto | documento, foglio di consegna |
| 15 | Gettone | banco | niente | segna maturato il gettone del tecnico | estratto, a richiesta |

### 4.2 I modi di accordarsi

- **«Fino a» (il modo normale, decisione PO):** al banco si capisce il problema, si dà un prezzo indicativo e il cliente lo conferma. Il tecnico ripara fino a quell'importo senza chiedere. Se serve di più la scheda si ferma e si avvisa il cliente; se non accetta e non si ripara, **non paga niente**.
- **Prezzo fisso** (vetro, batteria): il prezzo è già quello finale.
- **Preventivo:** la scheda si ferma in «Attesa cliente» finché non risponde.
- **In garanzia:** il cliente non paga; si collega la riparazione di prima oppure il documento d'acquisto.

### 4.3 I casi particolari

| Caso | Che cosa succede |
| --- | --- |
| Il cliente dà solo nome e cellulare | è la normalità: la scheda è completa così (sezione 6.2) |
| Notebook con alimentatore, telefono con custodia | un tagliando per pezzo, stesso numero, «1 di 2» e «2 di 2» |
| Tagliando staccato o rovinato | «Tagliandi» nella scheda ristampa anche uno solo |
| Un cliente lascia due oggetti da riparare | «Salva e aggiungi oggetto»: due numeri, cliente scritto una volta |
| Un cliente con lo stesso cellulare di un familiare | il programma mostra tutti i nomi con quel numero e si sceglie |
| Il cliente chiede la fattura | «Dati per la fattura», in accettazione o alla consegna |
| Rifiuta la spesa in più | «Da restituire», consegna senza riparazione, niente da pagare; l'acconto si rende |
| Perde il tagliando | si cerca per cellulare o nome e si chiede un documento; resta scritto |
| Ritira un'altra persona | nome e documento di chi ritira |
| Oggetto senza riparazione possibile | chiusura con motivo; il gettone si decide a mano |
| Mentre aspetta | accettazione, lavoro e incasso in una sola schermata |
| Rientro in garanzia | nuova scheda collegata; per il gettone il programma chiede (sezione 10) |
| Pezzo pronto che nessuno ritira | dopo i giorni scelti la scheda passa fra le «Ferme» e si prepara il sollecito |

## 5. Gli stati

Oggi gli stati sono sette, con nome e colore. La **proposta** è separare due cose:

- il **nome** dello stato, che ogni negozio scrive come vuole («Dal calzolaio», «In prova»);
- la **fase**, fissa, che il programma usa per ragionare: Accettata, Diagnosi, Attesa cliente, Attesa ricambi, Lavorazione, Collaudo, Pronta, Consegnata, Chiusa senza riparazione.

Ogni stato dice anche: quale testo vede il cliente (o nessuno), quale avviso parte, dopo quanti giorni la scheda è «ferma». I sette stati di oggi si collegano alle fasi senza perderne nessuno.

Un cambio di stato è **un gesto solo**: stato, nota facoltativa, avviso al cliente sì/no. Restano sempre data, ora e operatore.

## 6. Schermate

La bozza a colori (`.ai-review/GESTIONALE-ASSISTENZA-1A/bozza`, area locale, 26/12/2026) copre elenco, accettazione per elettronica e abiti da sposa, tagliandi, scheda di lavorazione, consegna, compensi dei tecnici e modulo A4. Controllo dello stile «STILE CONFORME»; nelle schermate nessun testo tagliato a 1280x720. C'è anche il listino riparazioni; mancano le altre impostazioni e il riepilogo mensile. Dove differisce dai disegni qui sotto vale la bozza.

I disegni qui sotto dicono contenuto e ordine, non l'aspetto. L'aspetto segue lo stile approvato ([sezione 7 delle schermate](KEEPSTORE_GESTIONALE_SCHERMATE.md#7-stile-keepstore-delle-maschere-decisione-po-14122026)).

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
1 CLIENTE    [ cellulare ] [ cognome e nome ] [ e-mail ]  -> trovato: ultime riparazioni | nuovo: niente altro da scrivere
2 OGGETTO    (Cellulare)(Tablet)(Notebook)(Console)(Altro)   Marca [ ]  Modello [ ]  IMEI/seriale [ ]
3 DIFETTO    (Vetro rotto)(Batteria)(Non carica)(Non si accende)(Bagnato)(Dati)   Note [ ]
4 CONDIZIONI (Graffi)(Ammaccature)(Non provabile)   LASCIA (Custodia)(SIM)(Caricatore)   Foto   Sblocco [ ]
5 ACCORDO    (Fino a ___)(Prezzo fisso)(Preventivo)(In garanzia)   Acconto [ ]   Pronta il [ ]
TAGLIANDI    (Cliente)(Notebook)(Alimentatore)
Manca: niente            [Salva e stampa F10]  [Salva e aggiungi un altro oggetto]  [Mentre aspetta]
```

**Il numero (deciso dal PO il 26/12/2026).** Quattro cifre e anno: `0001/2027`, `0002/2027`. Riparte da 0001 ogni 1° gennaio e lo assegna il database al salvataggio, per azienda: due postazioni insieme non possono avere lo stesso. Oltre 9999 continua con cinque cifre. Se si comincia ad anno iniziato, nelle impostazioni si scrive il prossimo numero. Il campo di oggi tiene 8 caratteri e il nuovo numero ne ha 9: va allargato.

**Il prezzo nei tasti.** Scelti marca e modello, i tasti prendono il prezzo dal listino di quel modello («Batteria», «Schermo AAA+», «Schermo OLED»). Se il listino non ha un prezzo il tasto resta, senza importo, e lo si scrive a mano.

**Il cliente senza anagrafica (richiesta del PO del 26/12/2026).** Quasi sempre il cliente lascia cognome, nome e cellulare, raramente l'e-mail. L'anagrafica di Clienti e Fornitori vuole anche codice fiscale o partita IVA, indirizzo e codice SDI, e **deve continuare a volerli**, perché serve alle fatture. Quindi l'assistenza non crea più clienti in anagrafica:

- nome, cellulare ed e-mail si scrivono **nella scheda di riparazione**; codice fiscale e SDI non si chiedono;
- la **rubrica dell'assistenza** è l'elenco dei clienti delle riparazioni passate: alla seconda visita basta il cellulare. Non è un archivio nuovo da tenere aggiornato;
- la ricerca guarda insieme rubrica e Clienti e dice da dove viene ogni nome. Se il cliente esiste già in anagrafica la scheda si collega a lui;
- solo se vuole la **fattura** si preme «Dati per la fattura»: si apre Clienti e Fornitori con nome, cellulare ed e-mail già scritti e si completa il resto; al salvataggio la scheda si collega da sola;
- con lo **scontrino** l'anagrafica non serve mai.

La scheda di oggi ha già i campi per nominativo, telefono e cellulare e accetta una scheda senza cliente in anagrafica; manca solo l'e-mail. Scartate due strade: allentare i controlli dell'anagrafica (entrerebbero clienti non fatturabili) e usare in anagrafica il tipo «Clienti Assistenza» (i clienti incompleti comparirebbero in documenti, statistiche e sito).

Regole di velocità:

1. **Il cursore parte dal telefono.** Un numero già noto riempie tutto il cliente.
2. **Un tasto al posto di un testo.** I difetti cambiano col tipo di oggetto e portano prezzo, durata, garanzia e compenso proposti.
3. **Obbligatori solo:** nome, un recapito, tipo di oggetto, difetto, accordo sul prezzo. Una riga dice sempre che cosa manca.
4. **Il resto si completa dopo.** La scheda è valida e resta segnata «Da completare» in elenco.
5. **Marca e modello** si propongono da quelli già usati; l'IMEI si legge col lettore e se è già passato da noi lo dice subito.
6. **Salva e stampa** fa tutto insieme: numero, tagliando per il cliente, un tagliando per ogni pezzo, e-mail se c'è col collegamento; WhatsApp si apre col testo pronto.
7. **Un cliente con tre telefoni** non si riscrive tre volte.
8. **Tutto da tastiera;** i tasti grandi vanno bene anche col tocco.
9. **Lo scaffale e il tecnico** si possono indicare dopo.

Restano disponibili, in «Altri dati», tutti i campi di oggi che servono a pochi: documento d'acquisto, garanzia, salvataggio dei dati, secondo seriale.

### 6.3 Scheda di lavorazione

**Sostituita dalla schermata a cinque tasti scritta il 27/12/2026 ([13.5](#135-lavorazione-in-una-sola-schermata-2b-che-cosa-cè)).** Il disegno sotto resta come idea di partenza; foto, laboratorio esterno, «Da ordinare» e margine coi permessi non sono scritti.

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
- **Ricambio libero (decisione PO):** se il pezzo non è in archivio si scrive a mano, con quantità, **costo mio** e **prezzo al cliente**. Entra in totale e margine, non muove il magazzino. Un tasto permette di farne un articolo in seguito.
- **Superato l'importo accettato:** la riga del totale diventa rossa e la scheda chiede di avvisare il cliente prima di andare avanti.
- **Ricambio che manca:** «Da ordinare» mette la scheda in «Attesa ricambi» e il pezzo in un elenco unico degli acquisti.
- **Costi e margine** si vedono solo con il permesso.
- **Collaudo:** l'elenco dei controlli dipende dal tipo di oggetto.

### 6.4 Consegna

```
PEZZI [x] 1 di 2 Notebook  [ ] 2 di 2 Alimentatore   -> manca un pezzo
N. 1234   Lavoro 60,00   Ricambi 45,00   Sconto 0,00   Totale 105,00   Acconto -20,00   DA PAGARE 85,00
Ritira (il cliente)(un'altra persona: nome, documento)   Garanzia [ 90 giorni ]   Pagamento [ ]   Firma
[Consegna e incassa F10]   [Consegna senza riparazione]
```

I **pezzi** si leggono col lettore: se ne manca uno il programma lo dice e non lascia consegnare finché non si segna il motivo. La scheda si consegna **una volta sola**; per correggere si riapre, con permesso e motivo. Totali e IVA li calcola il database, come per gli altri documenti.

### 6.5 Compensi tecnici

Elenco per tecnico e periodo, con «Da pagare», «Previsti», «Pagati». Ogni riga mostra oggetto, minuti, incassato e gettone; la colonna «Da controllare» segnala gli importi cambiati a mano e le riparazioni rientrate. Si spuntano le righe, si paga e si stampa l'estratto. Regole nella sezione 10.

### 6.6 Impostazioni assistenza

Una schermata sola, «elenco e scheda», con: tipi di oggetto e riparazioni frequenti (prezzo, minuti, garanzia, ricambio collegato, compenso); stati; controlli di accettazione e collaudo; campi del settore; testi delle stampe; testi degli avvisi; regole dei compensi.

**Listino riparazioni.** Griglia come il foglio Excel di oggi: modelli sulle righe, riparazioni sulle colonne, con tre viste (prezzo al cliente, costo del ricambio, guadagno previsto). Per ogni casella: minuti, garanzia, gettone e, se c'è, l'articolo di magazzino da cui prendere il costo. «Importa da Excel» carica il listino esistente; «Aumenta i prezzi» cambia una marca o una colonna in percentuale, con anteprima. Il prezzo di vendita del solo ricambio resta quello dell'articolo di magazzino.

## 7. Ricambi, magazzino e documento

Regola del gestionale: giacenze, numeri, IVA e totali li decide il database con i documenti. **Deciso dal PO il 26/12/2026:** alla consegna scontrino o fattura a scelta; il ricambio è impegnato quando si usa e scaricato alla consegna; il ricambio scritto a mano è ammesso e non tocca il magazzino. **Come farlo (proposta, da verificare sul codice):**

- ogni riparazione con un importo ha un suo **conto**, cioè un documento interno di tipo «Riparazione» che **impegna** i ricambi;
- alla consegna il conto diventa scontrino o fattura con la normale trasformazione dei documenti, e solo allora i pezzi escono dal magazzino;
- il ricambio scritto a mano diventa una riga descrittiva del documento, con il suo prezzo; il costo resta solo nella scheda;
- il lavoro è una riga con un articolo di servizio, così entra nelle statistiche di vendita;
- l'acconto si registra come incasso, non come semplice nota;
- lo **scontrino** non ha un cliente in anagrafica: come registrarlo e scaricare i ricambi va verificato sulle maschere Corrispettivi e Scontrini, che esistono già. È il punto aperto più importante della fase 3.

Vantaggio: niente seconda contabilità dentro l'assistenza. Rischio: tocca documenti e magazzino, quindi è la fase più delicata e ha un sì del PO a parte.

## 8. Area del cliente sul sito

**Scelta (il PO ha lasciato la valutazione a CODE il 26/12/2026): la pagina sta nel sito di ogni azienda, non per tutti su un dominio solo.** La cartella `Assistenza` non si copia dominio per dominio: si scrive **una pagina nel sorgente comune del sito**, che ogni negozio ha già con il suo indirizzo.

| | Nel sito di ogni azienda (scelta) | Tutti su un solo dominio |
| --- | --- | --- |
| Il cliente vede | il nome e il logo del negozio dove ha lasciato l'oggetto | un sito che non conosce |
| Database | quello del negozio, già collegato | servono gli accessi a tutti i database in un posto solo |
| Se si ferma | si ferma un negozio | si fermano tutti |
| Aggiornamenti | insieme al sito, una volta sola nel sorgente | un programma in più da mantenere |
| Account del cliente | «Le mie riparazioni» nello stesso accesso | impossibile senza un secondo accesso |

- Il QR usa l'indirizzo dell'azienda della scheda (`aziende`), mai un indirizzo scritto nel programma.
- La pagina di oggi non si ottimizza: si riscrive nella tecnologia del sito. Il vecchio indirizzo rimanda alla nuova finché serve; poi la cartella si toglie, con il sì del PO.
- Un'azienda **senza sito** stampa la ricevuta senza QR e usa e-mail e WhatsApp. Un servizio centrale per questi casi si valuta solo se qualcuno lo chiede.

Il cliente ci arriva dal QR della ricevuta, dal collegamento dell'avviso o, se è registrato, da «Le mie riparazioni» nel suo account. Vede:

- a che punto è, con le fasi in parole semplici e la data prevista;
- il **preventivo** o la richiesta di spesa in più, da accettare o rifiutare, con data e ora registrate e scadenza;
- la **firma dell'accettazione**, quando al banco si sceglie «Telefono del cliente»: un QR valido pochi minuti, le condizioni da leggere e la firma col dito;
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
| E-mail | parte da sola dalla posta del negozio | nessuno in più | **subito** (deciso dal PO) |
| WhatsApp con un clic | si apre la chat col testo pronto, l'operatore preme Invia | gratis | **subito** (deciso dal PO): il programma non sa se è stato consegnato |
| SMS automatico | fornitore italiano; il nome del negozio come mittente va [registrato AGCOM](https://alias.agcom.it/) | da circa 0,045 a 0,098 € a messaggio ([Aruba](https://www.aruba.it/listino-sms.aspx), [Skebby](https://www.skebby.it/prezzi/pacchetti-invio-sms/)) | dopo, se serve |
| WhatsApp automatico | [servizio ufficiale di Meta](https://developers.facebook.com/documentation/business-messaging/whatsapp/pricing): testi approvati da Meta, consenso del cliente, attivazione per ogni azienda | circa 0,025 € per gli avvisi di servizio secondo una [fonte terza](https://www.calypso.so/whatsapp-api-pricing/italy); regole in cambio dal 01/01/2027 | dopo, se i volumi lo giustificano |

- Prezzi IVA esclusa, letti il 26/12/2026 e da ricontrollare al momento della scelta.
- **Mai** programmi non ufficiali per WhatsApp: si rischia il blocco del numero del negozio.
- Ogni avviso resta scritto nella scheda: canale, testo, ora, operatore, esito. «Consegnato» solo se il fornitore lo conferma.
- Il cliente sceglie il canale all'accettazione. Gli avvisi sulla riparazione sono separati dalla pubblicità.
- Le credenziali dei fornitori sono per azienda e seguono lo [standard dei segreti](KEEPSTORE_SECRET_PROTECTION_STANDARD.md).

## 10. Compensi dei tecnici

**Come nasce (deciso dal PO).** Ogni riparazione frequente propone un **importo fisso**, che si cambia a mano perché dipende dal lavoro e dal tempo impiegato: accanto al compenso la scheda mostra i minuti scritti dai tecnici. Chi cambia l'importo resta scritto. Più tecnici sulla stessa scheda hanno ognuno il suo.

**Rientro in garanzia (deciso dal PO: caso per caso).** All'apertura del rientro il programma mostra il gettone della prima riparazione e chiede: lascia com'è, togli il primo, dai un gettone anche per il rientro. Nessuna scelta è automatica; finché non si risponde la scheda resta segnata.

**Il suo percorso:** matura quando la riparazione è consegnata **e** pagata (deciso dal PO).

```
Previsto  ->  Maturato (consegnata e pagata dal cliente)  ->  In pagamento  ->  Pagato (data, modo, nota)
                     |
                     v
             Annullato o stornato (deciso caso per caso)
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
| Tagliando per il cliente | termica 80 mm | numero, oggetto, difetto, danni, **numero ed elenco dei pezzi lasciati**, importo accettato, acconto, data prevista, QR |
| Tagliando per ogni pezzo | termica 80 mm | numero grande, «1 di 2», codice a barre, nome del pezzo, cognome; sul primo anche il difetto. Sostituisce l'etichetta |
| Modulo di accettazione | A4 o PDF per e-mail | sostituisce il modulo Word: tutti i campi della sezione 2.5, condizioni, privacy, firme e, in basso, il tagliando da staccare |
| Scheda laboratorio | A5 | difetto, note interne, controlli, spazio per appunti |
| Preventivo | A4 | lavori, ricambi, IVA, validità, firma |
| Rapporto di consegna | A4 o 80 mm | lavori fatti, ricambi montati, collaudo, **testo della garanzia del tipo di riparazione**, firma |
| Sollecito di ritiro | A4 | giorni passati, importo, termini |
| Estratto compensi | A4 | righe, totale, pagamento, firma |

Stampanti al banco del PO: una A4 e una termica da 80 mm. Le due stampanti si scelgono per postazione.

**Tagliandi dei pezzi.** Si stampano da soli: uno per l'oggetto e uno per ogni accessorio che resta separato (non per SIM e scheda memoria, troppo piccole). Prima di salvare si può togliere quello che non serve; dalla scheda si ristampano in ogni momento. Ogni pezzo ha un codice a barre suo, così alla consegna si sa quale manca. **Attenzione alla carta:** quella normale da 80 mm non è adesiva, quindi va fissata col nastro; esistono rotoli termici adesivi, da usare solo se il modello della stampante li accetta (da verificare).

**Garanzia (deciso dal PO):** 30, 60 o 90 giorni, proposta dal tipo di riparazione e modificabile. I testi per tipo esistono già: il PO li consegna e si caricano nelle impostazioni.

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

### 6.7 Creazione rapida del listino (progetto, non scritto)

Richiesta del PO del 27/12/2026: da progettare ora, da scrivere più avanti. Oggi il listino si riempie una casella alla volta; con molti modelli è lento. Tre strumenti, tutti dentro la maschera «Listino»:

1. **Importa da Excel.** Si sceglie il file e l'oggetto (cellulare, tablet...). Il programma legge la prima riga come nomi delle riparazioni e la prima colonna come modelli, mostra un'anteprima con tre colori (nuovo, cambia, uguale) e scrive solo dopo «Conferma». Modelli e riparazioni che non esistono si creano; un prezzo vuoto nel file non cancella quello che c'è. Prima di scrivere dice quante caselle cambiano.
2. **Copia da un modello.** Sul modello scelto: «Copia i prezzi da...» prende prezzi, costo del ricambio, minuti, garanzia e compenso di un altro modello dello stesso oggetto; si può copiare tutto o solo le caselle vuote.
3. **Aumenta i prezzi.** Una percentuale (o un importo) su un oggetto, una marca, un modello o una riparazione, con arrotondamento a scelta (all'euro, ai 5 euro, a ,90) e anteprima prima/dopo. Ogni cambio di massa lascia la data e chi lo ha fatto, e si annulla con «Torna a prima» finché non se ne fa un altro.

Regole: i prezzi restano IVA compresa; le riparazioni già accettate tengono il prezzo detto allora al cliente; nessuna tabella nuova (bastano quelle del listino, più una voce in `schedaimpostazioni` per l'ultimo cambio di massa). Da decidere col PO quando si farà: il formato del file Excel di partenza e se i prezzi del file sono con o senza IVA.

### 6.8 Banco più semplice (passo 1 della fase 2)

Richiesta del PO: «Devi rendere tutto semplice ed intuitivo nelle schermate e nel processo di utilizzo. Non essere troppo macchinoso.» Difetti trovati riguardando le schermate della fase 1: nove tasti nell'elenco, tre tasti di salvataggio, due caselle senza nome, due spunte che si contraddicono nelle stampe, firma da chiedere dopo e modulo da ristampare.

**Accettazione**

- Un tasto grande, **Salva e stampa** (F10). In un menu accanto, **Altro**: «Salva e aggiungi un altro oggetto» e «Salva senza stampare».
- Con «Salva e stampa» di una riparazione nuova: si salva (nasce il numero), si apre il foglio della firma, poi escono le stampe. Il modulo esce già firmato. Se il cliente non firma, o la firma non si salva, le stampe escono lo stesso con la riga per firmare a penna: la riparazione è già al sicuro.
- Il foglio della firma mostra i **dati della riparazione e il testo delle condizioni**: il cliente legge quello che firma, e resta legato alla riparazione proprio il testo che ha visto. Se le condizioni non si leggono dal database la firma non si chiede.
- Il foglio vuoto non si conferma: resta aperto e lo dice. Le due firme si salvano insieme. Con «aggiungi un altro oggetto» quella dei dati personali vale per lo stesso cliente, le condizioni si firmano per ogni oggetto.
- La firma non si chiede quando si corregge una riparazione già salvata, né con «Salva senza stampare»: si fa dall'elenco, da «Altro», finché la riparazione non è consegnata. Correggendo una riparazione già firmata il programma avvisa di rifare la firma se è cambiato l'accordo.
- «Garanzia e tecnico» è una riga che dice che cosa è scelto; i campi si aprono solo con «Cambia».
- Le due caselle accanto ai tasti si chiamano «Altro danno» e «Altra cosa».

**Elenco**

- Sei tasti: Nuova, Apri, Lavorazione, Consegna, Stampa, Altro. In «Altro»: Firma del cliente, Codice di sblocco, Listino, Impostazioni, Raggruppa, Scegli colonne.
- La riga «Trascina qui una colonna per raggruppare» è chiusa: si apre da «Altro».

**Impostazioni, per questo computer**

| Voce | Scelte |
| --- | --- |
| Carta dei tagliandi | rotolo 80 mm, rotolo 58 mm, etichetta adesiva 62 x 29, etichetta adesiva 50 x 30, foglio A4 |
| Carta del modulo | sempre A4 |
| Quando salvi | Non stampare, Anteprima, Stampa subito (al posto delle due spunte) |
| Prova | un tasto per ogni stampa: esce un foglio di esempio con le scelte che si vedono, anche prima di salvarle |
| Firma del cliente | Non chiederla, Sullo schermo del programma, oppure uno degli altri schermi collegati (tavoletta). Se quello scelto non è collegato si firma sullo schermo del programma, con un avviso |

Il tagliando per il cliente non va su un'etichetta adesiva: ci stanno numero, oggetto e codice, non l'accordo. Nessuna modifica al database: le voci nuove stanno nella tabella `schedaimpostazioni` che c'è già.

### 12.2 Dati personali e condizioni

- **Codice di sblocco:** facoltativo; serve a provare l'oggetto dopo la riparazione (chiamata, microfono, altoparlante, rete). **Decisioni del PO (26 e 27/12/2026): resta in archivio, senza scadenza, con regole leggere.** Com'è fatto: PIN o password, oppure segno sui nove punti; cifrato nel database con una chiave dell'azienda che sta nello stesso database (tabella `schedaimpostazioni`); lo vede solo chi può cambiare le riparazioni; mai in stampe, avvisi o area del cliente. Limiti accettati dal PO: chi ha accesso al database e al programma può rimetterlo in chiaro; non c'è traccia di chi lo apre; non si cancella da solo. La maschera di prima non lo scrive e non lo stampa più in chiaro.
- **Firma:** si salva solo l'immagine, senza pressione né velocità. Per la firma con dati biometrici ci sono [regole specifiche del Garante](https://www.garanteprivacy.it/documents/10160/0/Linee+guida+in+materia+di+riconoscimento+biometricoe+firma+grafometrica.pdf).
- **Diritto alla riparazione:** il [D.Lgs. 25/09/2026 n. 176](https://www.normattiva.it/eli/id/2026/10/07/26G00191/ORIGINAL) (GU 233 del 07/10/2026) attua la direttiva UE 2024/1799. Il riparatore può dare al consumatore un modulo europeo gratuito con condizioni ferme per 30 giorni. La stampa del preventivo può predisporlo.
- **Oggetti non ritirati:** nessuna formula «dopo 90 giorni è nostro». Il riparatore non pagato ha diritti previsti dal [codice civile, art. 2756](https://www.brocardi.it/codice-civile/libro-sesto/titolo-iii/capo-ii/sezione-ii/art2756.html), con una procedura.
- **Da far leggere a un consulente** prima dell'uso: condizioni della ricevuta, garanzia sulla riparazione, preventivo, oggetti non ritirati, tempi di conservazione, consenso agli avvisi. Questo manuale non è un parere legale.

### 12.3 Database

Si riusano le tabelle esistenti. Le aggiunte si fissano fase per fase, con script per `taikun` eseguiti dal PO come `ks_taikun`.

**Fase 1 (script scritto e provato sul LAB il 26/12/2026, da eseguire su `taikun`):** [ASSISTENZA_DB_SCRIPTS](ASSISTENZA_DB_SCRIPTS.md). Quindici colonne in fondo a `schedeinterventoin`, quattro tabelle nuove (pezzi lasciati, modelli, listino per modello, tasti delle condizioni), indici, routine `AssistenzaSalva` che assegna il numero. Rispetto alla proposta qui sotto, verificato sul database e sul codice: il numero della scheda è già `NumIntervento` (`NumUnivoco` è il codice per il sito e non si tocca); `schedatipobenevariante` **non si allarga**, perché il programma di oggi ne passa le colonne per posizione, e il listino per modello sta in una tabella sua; difetto, accessori e condizioni restano a 100 caratteri finché è in uso la maschera di oggi; il codice di sblocco lo scrive la routine, già cifrato dal programma.

**Aggiunte del 27/12/2026 (stesso script, una sola esecuzione):** tre colonne in più (`SbloccoTipo`, `SbloccoCifrato`, `CondizioniFirmate`) e la tabella `schedaimpostazioni` (una riga per voce: per l'azienda le condizioni del modulo, il prossimo numero e la chiave dei codici di sblocco; per il computer le stampe). `impostazionistampanti` e `aziende` non si toccano: il programma di oggi ne legge le colonne per posizione. La chiave dei codici la crea il programma al primo uso, non lo script: se il programma di allineamento copiasse i **dati** di `schedaimpostazioni` da `taikun` agli altri database, la voce `ChiaveSblocco` va esclusa (ogni azienda ha la sua).

Proposta per le fasi successive:

| Dove | Che cosa si aggiunge |
| --- | --- |
| `schedeinterventoin` | e-mail del cliente, testi più lunghi per difetto e accessori (oggi 100 caratteri), pezzi lasciati e pezzi resi, richieste del cliente, indice sul cellulare, scheda di origine (rientro), tecnico, codice lungo per il sito, tipo di accordo, canale di avviso, da completare, scaffale, data evento, collegamento al documento |
| `schedelavorazione` | minuti, nota per il cliente |
| `statointerventi` | fase, ordine, testo per il cliente, giorni di fermo |
| `schedatipobenevariante` | minuti, giorni di garanzia, articolo collegato, regola e valore del compenso |
| Listino per modello | oggi il prezzo è solo per tipo e riparazione: serve il modello. Prima si verifica se bastano gli articoli di servizio e i listini esistenti, poi si decide se allargare `schedatipobenevariante` |
| `schedadocumenti` | costo, da ordinare, passo di lavoro |
| `tokencollaboratori` | stato, data di maturazione, pagamento, nota |

Tabelle nuove, solo dove non c'è niente da allargare: campi e controlli del settore, loro valori, avvisi spediti, testi degli avvisi e delle stampe, pagamenti dei compensi. In più: numero della scheda assegnato dal database per azienda e anno; una sola consegna per scheda; indici sul collegamento alla scheda, che oggi mancano in quasi tutte le tabelle figlie.

**Campi del settore in comune con la Produzione:** le due tabelle (definizione, valore) sono le stesse di [GESTIONALE-PRODUZIONE-2A](decisioni/GESTIONALE-PRODUZIONE-2A.md): chi arriva prima le crea, l'altro le riusa. Riparazione o modifica di un oggetto che esiste già: Assistenza; prodotto o capo nuovo: Produzione.

I dati di prova si cancellano solo quando la nuova versione è pronta, con uno script mostrato prima al PO.

## 13. Ordine dei lavori

Ogni fase è un task con il flusso completo (analisi, revisioni, decisione, prove sulla copia del database) e finisce con qualcosa di usabile.

| Fase | Che cosa si può usare alla fine | Dipende da |
| --- | --- | --- |
| 0 | manuale con le decisioni (fatto) e bozza a colori approvata | sì del PO sulla bozza |
| 1 | elenco, accettazione rapida, tagliandi da 80 mm e modulo A4, firma su tavoletta e schermo, impostazioni di base (già pensate per settore) | 0 |
| 2 | scheda di lavorazione, passi, ricambi anche scritti a mano, foto, collaudo, rientri | 1 |
| 3 | consegna, incasso, scontrino o fattura, magazzino, garanzia con i suoi testi | 2 |
| 4 | area del cliente nel sito, e-mail automatica, WhatsApp con un clic, spesa in più da accettare, firma sul telefono | 1; la spesa in più dalla 2 |
| 5 | gettoni, estratto, pagamenti | 3 |
| 6 | profilo Sartoria e abiti da sposa con le prove, vista a colonne, solleciti | 1-5 |

**Collaudo di ogni fase:** due aziende e due settori di prova, due postazioni insieme, sola lettura, tempi al banco misurati col cronometro.

### 13.1 Fase 1: che cosa c'è nel programma

Scritta il 26/12/2026, gestionale `master` `e926835`, **non rilasciata**. Prima del rilascio servono sul database gli [script della fase 1](ASSISTENZA_DB_SCRIPTS.md); senza, l'elenco lo dice e non scrive niente.

| Parte | Che cosa fa | Dove |
| --- | --- | --- |
| Elenco riparazioni | ricerca per numero, cliente, telefono, IMEI o tagliando; filtri per stato coi conteggi; tasti Nuova, Apri, Lavorazione, Consegna, Stampa, Firma, Listino | `frmListaInterventi` |
| Accettazione al banco | cliente riconosciuto dal cellulare, senza anagrafica; oggetto, marca e modello; danni e cose lasciate a tasti; quattro modi di accordarsi; prezzo dal listino; un tagliando per pezzo; il numero lo assegna il database | `frmAccettazione`, routine `AssistenzaSalva` |
| Tagliandi | 80 mm: uno per il cliente e uno per ogni pezzo, con QR | `Stampe/AssistenzaTagliando.frx` |
| Modulo di accettazione | A4 su una pagina, QR, firme del cliente, riga del ritiro da firmare a penna | `Stampe/AssistenzaModulo.frx` |
| Firma | due firme sullo schermo (condizioni, dati personali), con la frase di ciò che si firma e il tasto «Non firma»; col secondo schermo si apre lì | `frmFirmaDesktop` |
| Listino | per ogni oggetto: modelli, prezzo di ogni riparazione (per tutti o per modello), costo del ricambio, minuti, garanzia, compenso; tasti dei danni e delle cose lasciate | `frmListinoRiparazioni` |

**Prove (LAB, dati sintetici).** Quattro giri di collaudo: 706 controlli, 704 riusciti; i 2 che restano sono un margine del banco sulla colonna «Ingresso», che nelle immagini si legge intera. 5 mutazioni su 5 prese. Tempi: elenco con 1000 riparazioni 0,5 s, accettazione 0,9 s, salvataggio 0,06 s, listino 0,7 s. Due aziende, sola lettura, due salvataggi insieme. Database tornato identico dopo ogni giro. Controllo dello stile: STANDARD RISPETTATO sulle tre maschere.

**Che cosa non c'è ancora, rispetto alla bozza.**
- Lavorazione e consegna aprono la maschera di prima (fasi 2 e 3).
- La firma si chiede dall'elenco, dopo aver salvato; il modulo va ristampato per averla sul foglio. La firma del ritiro è a penna.
- Le condizioni non si leggono sullo schermo della firma: il cliente le legge sul modulo.
- La maschera della consegna (quella di prima) non toglie da sola l'acconto: l'elenco lo dice prima di aprirla (fase 3).
- La creazione rapida del listino è solo progettata (6.7).
- Rinviati: «Avvisa il cliente», «Esporta», «Mentre aspetta», foto, dati per la fattura, «Cambia stato», numero scritto a mano, «Elimina» (tolto: una riparazione si chiude, non si cancella).
- Lo script non carica modelli, prezzi e tasti: si scrivono dal Listino.

**Non provato.** Stampante termica da 80 mm, lettore di codici, tavoletta e secondo schermo veri. Le stampe di prova portano «DEMO VERSION» della copia di FastReport di questo PC: da ricontrollare sulla build di rilascio. A 1280x720 gli stati lunghi in grassetto dell'elenco e alcuni nomi lunghi del listino finiscono coi puntini (si leggono allargando la finestra).

### 13.2 Aggiunte del 27/12/2026 (1B)

Chieste dal PO dopo aver visto la fase 1. Stesso script del database, da eseguire una volta sola.

Gestionale `master` `510816e`, **non rilasciato**. Prima del rilascio: lo [script](ASSISTENZA_DB_SCRIPTS.md) su `taikun`, a gestionali chiusi.

| Parte | Che cosa fa | Dove |
| --- | --- | --- |
| Codice di sblocco | in accettazione il tasto «Sblocco» apre una finestra: PIN o password, oppure il segno sui nove punti (col mouse o con le cifre 1-9), oppure «Nessun codice». Dall'elenco il tasto «Sblocco» lo mostra a chi può cambiare le riparazioni. Nel database è cifrato; non esce in nessuna stampa | `frmSblocco`, `SegnoCarta`, `AssistenzaImpostazioni` |
| Impostazioni | per questo computer: stampante, copie, «esce quando salvi» e anteprima, separati per tagliando del cliente, tagliandi dei pezzi e modulo A4. Per l'azienda: condizioni stampate sul modulo e prossimo numero | `frmImpostazioniAssistenza`, tabella `schedaimpostazioni` |
| Condizioni sul modulo | il testo delle impostazioni esce sul modulo A4 (anche su due pagine). Quando il cliente firma, il testo di quel momento resta legato alla riparazione: cambiare le condizioni dopo non cambia i moduli già firmati | `Stampe/AssistenzaModulo.frx`, colonna `CondizioniFirmate` |
| Prossimo numero | si può far partire la numerazione dell'anno da un numero scelto (per chi arriva dal registro di carta); non torna mai indietro | routine `AssistenzaSalva` |
| Elenco | il tasto «Altro» raccoglie Listino, Impostazioni e Raggruppa; prima di aprire la consegna, se c'è un acconto, l'elenco dice quanto resta da incassare; i testi tagliati si leggono fermando il mouse sulla casella | `frmListaInterventi` |
| Maschera di prima | il campo della password non si vede più e non viene più scritto; la sua stampa esce vuota | `frmSchedaIn` |

**Stampante mancante o spenta:** la stampa esce in anteprima con un avviso, non si perde.

**Prove (LAB, dati sintetici).** Database: 28 controlli, 3 mutazioni nuove viste. Maschere: cinque giri, l'ultimo completo dell'elenco con 148 controlli; 4 mutazioni su 4 prese; percorso fino a «Consegnata» nella maschera di prima; due aziende separate; LAB tornato identico. Revisione indipendente del codice: un errore bloccante (le Impostazioni non si aprivano) e tre difetti su avviso e firme, corretti e riprovati. Controllo dello stile: STANDARD RISPETTATO sulle cinque maschere.

**Limiti.** La chiave dei codici sta nello stesso database: chi ha database e programma li rimette in chiaro (scelta del PO). Un operatore senza profilo ha permesso pieno e vede i codici. I codici scritti prima nella colonna `Password` restano dove sono. A 1280 «Oggetto» e «Difetto» lunghi finiscono coi puntini (si leggono col mouse); una larghezza data a mano si perde al cambio di filtro; rimettendo una colonna da «Scegli colonne» l'elenco si riassesta al primo filtro. Stampa diretta su una stampante vera, termica da 80 mm, tavoletta e secondo schermo: non provati.

### 13.3 Fase 2: ordine scelto dal PO (27/12/2026)

Ordine A, un pezzo alla volta, ognuno provato prima di passare al seguente:

1. **Banco più semplice** ([6.8](#68-banco-più-semplice-passo-1-della-fase-2)).
2. **Lavorazione in una sola schermata:** in alto cliente, oggetto e importo massimo; sotto un solo elenco di lavori, ricambi e spese; tasti «Ho fatto», «Ricambio», «Spesa», «Chiedi al cliente», «Pronta»; collaudo a tasti; nota interna e nota per il cliente separate.
3. **Interventi a domicilio** nella stessa schermata: indirizzo, chiamata, tariffa a tempo, ricambi, spese (parcheggi, autostrada, varie).

La consegna con i testi delle garanzie (fase 3) viene dopo e chiede un sì del PO.

### 13.4 Banco più semplice (2A): che cosa c'è

Scritto il 27/12/2026, gestionale `master` `f4c692a`, **non rilasciato**. Nessuno script nuovo per il database.

| Parte | Che cosa fa | Dove |
| --- | --- | --- |
| Accettazione | «Salva e stampa» salva, fa firmare e stampa; «Altro» per gli altri due salvataggi; «Garanzia e tecnico» chiuso finché non serve | `frmAccettazione` |
| Firme | un solo giro per accettazione ed elenco | `AssistenzaFirme`, `frmFirmaDesktop` |
| Elenco | sei tasti, il resto in «Altro» | `frmListaInterventi` |
| Impostazioni | carta, «Quando salvi», «Prova», schermo della firma | `frmImpostazioniAssistenza` |
| Stampe | un modello per carta: rotolo 80 e 58, etichette 62 x 29 e 50 x 30, foglio A4 | `Stampe/AssistenzaTagliando*.frx`, `Stampe/AssistenzaEtichetta*.frx` |

**Cambia da solo:** senza impostazioni il modulo A4 ora esce in anteprima col salvataggio, perché è il foglio firmato. Una stampa messa su «Non stampare» dall'elenco si vede in anteprima.

**Prove (LAB, dati sintetici).** Giro completo: 1208 controlli, 1207 riusciti; quello che resta è il limite già noto di «Scegli le colonne» (13.2). Cinque errori messi apposta nel codice, tutti scoperti. Firma prima delle stampe e modulo già firmato, guasto dopo il salvataggio senza doppioni, permessi dei tasti nel menu, ogni carta col QR leggibile e senza testi tagliati. LAB tornato identico. Revisioni: due sul progetto, una sul codice finito (nessun bloccante, tre ritocchi fatti: la firma non si rifà su una riparazione consegnata, nome dello schermo scelto, spegnimento di Windows col foglio aperto).

**Limiti.** Il testo dell'informativa sui dati personali non si legge sullo schermo: va tenuto al banco finché il PO non consegna il testo del consulente. Sulle etichette i nomi lunghi finiscono coi puntini. Non provati: stampanti vere, tavoletta e secondo schermo veri, uso al banco.

### 13.5 Lavorazione in una sola schermata (2B): che cosa c'è

Scritto il 27/12/2026, gestionale `master` `b3a5be5`, **non rilasciato**. Prima del rilascio serve lo [script della lavorazione](ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md): senza, la schermata avvisa e non salva.

| Parte | Che cosa fa | Dove |
| --- | --- | --- |
| Lavorazione | in alto cliente, oggetto e quanto resta dell'importo accettato; un solo elenco; cinque tasti: «Ho fatto», «Ricambio», «Spesa», «Chiedi al cliente», «Pronta». Ogni gesto si salva subito | `frmLavorazione`, `AssistenzaLavoro` |
| Ho fatto | propone le riparazioni concordate, col prezzo detto al cliente e i minuti del listino | |
| Ricambio | nome a mano, codice col lettore o «Cerca»; «Manca» mette in attesa ricambi. **La giacenza del magazzino non cambia** | |
| Chiedi al cliente | frasi pronte; apre WhatsApp o copia, il messaggio lo manda l'operatore; «Accetta» con la cifra, «Rifiuta» | |
| Pronta | ogni controllo ha una risposta (va bene, non va, non provabile) prima di «Segna pronta» | |
| Listino | controlli del collaudo e frasi si scelgono per tipo di oggetto; senza, ne valgono di già pronti | `frmListinoRiparazioni` |
| Elenco | in cima le scadute, poi oggi, future, senza data, in attesa del cliente; quelle in attesa del cliente non sono in ritardo | `frmListaInterventi` |
| Consegna | resta la maschera di prima; ora si rifiuta di salvare se la riparazione cambia mentre è aperta, e avvisa se il lavoro è già nel totale, se il cliente ha rifiutato o se si supera la cifra accettata | `frmSchedaIn` |

**Regole.** Superata la cifra accettata una sola domanda. In garanzia il prezzo proposto è zero. «Togli l'ultima» toglie solo l'ultima riga e resta scritto; il cliente non legge più il lavoro tolto. La nota interna non esce mai sul riepilogo. Due postazioni insieme: la seconda viene avvisata e rilegge.

**Prove (LAB, dati sintetici).** Giro completo 1367 controlli: restano rossi il limite già noto di «Scegli le colonne» e tre controlli del caso V1, che pretendevano la versione ferma (ora cambia apposta) e sono stati corretti. Dopo i ritocchi della revisione, giro mirato 206 su 206 e script del database riprovato. Cinque errori messi apposta nel programma e quattro nello script (questi prima dei ritocchi): tutti scoperti. LAB tornato identico.

**Limiti.** Se si alza la cifra accettata dopo la firma, il modulo ristampato mostra la cifra nuova accanto alla firma vecchia: nella storia restano cifra di prima, ora e operatore. Non provati: lettore vero, WhatsApp vero, uso al banco. Dal magazzino si prende un articolo alla volta.

### 13.6 Richieste del PO dopo averla vista (3A): che cosa c'è

In `master` `95e9771`, con i ritocchi di `GESTIONALE-ASSISTENZA-MODELLO` `7cede54` (28/12/2026), **non rilasciato**. Prima del rilascio serve lo [script unico dell'assistenza](ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md), che sostituisce quello della sola lavorazione e vale anche dove quello fosse già stato eseguito.

| Parte | Che cosa fa | Dove |
| --- | --- | --- |
| Accettazione in due schede | «Cliente, oggetto e prezzo» ha quello che serve sempre; «Danni, cose lasciate e garanzia» si completa quando si vuole. Testi più grandi, riassunto sempre visibile | `frmAccettazione` |
| Cliente | due telefoni scritti a gruppi, una nota fino a 500 lettere, con due righe in vista; il cliente si ritrova da tutti e due i numeri; se il numero è di un altro nome si propone, non si sovrascrive | |
| Marca e modello | si scelgono dall'elenco o si scrivono. Se sono nuovi compare la spunta «Tieni in elenco», già accesa: al salvataggio entrano in elenco, senza doppioni, e il prezzo tenuto nel listino resta su quel modello. Senza spunta valgono solo per quella riparazione. La marca nasce **spenta** nell'anagrafica: il sito non cambia. Si può aggiungere anche da «Tabelle» | `AssistenzaSalva` |
| Note sull'oggetto | sotto marca e modello, fino a 500 lettere (colore, memoria, segni). Le legge anche chi ripara, in cima alla lavorazione; non si stampano | `NoteOggetto` |
| Che cosa non va | tre righe, 500 lettere, Invio va a capo | |
| Riparazioni e prezzi | si sceglie o si scrive al momento, col prezzo battuto nella riga; «Tieni nel listino» la conserva per le volte dopo. Il prezzo detto al cliente non cambia se poi cambia il listino | |
| Altro danno, Altra cosa, Chiede anche | tre righe; le prime due fino a 250 lettere per voce e 1000 in tutto, «Chiede anche» fino a 1000. Con la spunta «Tieni in elenco» (spenta) la voce diventa un tasto di quell'oggetto dal salvataggio in poi, con un nome fino a 50 lettere. Sul tagliando di un pezzo il nome si ferma a 100 lettere | `schedatipobenevoci` |
| Numero | nasce al salvataggio, dentro il database: con più postazioni insieme nessun doppione e nessun buco | `AssistenzaSalva` |
| Tabelle e prezzi | si parte dall'oggetto (computer, abito, scarpa): sotto ci sono solo le sue riparazioni, i suoi modelli, i suoi danni e le sue cose lasciate | `frmListinoRiparazioni` |
| Impostazioni | tre schede: stampe e firma; messaggi (WhatsApp ed e-mail del negozio, testo) e condizioni; operatori, garanzia e prossimo numero | `frmImpostazioniAssistenza` |
| Livelli | Tecnico (nessun importo, né in elenco né in lavorazione né nella storia), Banco (tutto), Amministratore (tutto e le impostazioni). Senza scelta vale Banco | `AssistenzaImpostazioni` |
| Riga del tecnico | entra senza prezzo, «da valorizzare»: il prezzo lo mette il banco | `frmLavorazione` |
| Cambio importo | tasto «Importo»: nuovo totale, motivo (ricambio, manodopera, richiesto dal cliente, altro) e come ha detto sì; resta nella storia con prima e dopo | `frmLavorazione` |
| Garanzia | 15 giorni dalla consegna per tutti, modificabili nelle impostazioni e al banco; se la riparazione ha i suoi giorni in «Tabelle e prezzi» valgono quelli. Le riparazioni già registrate non cambiano | |

**Da sapere.** Le domande non rispondono alla tastiera: un lettore di codici non può confermare da solo. Le tabelle valgono per tutte le aziende dello stesso database. Rinominare una riparazione cambia il nome anche dove è già stata usata. I livelli li applica il programma, non il database: chi entrasse nel database vedrebbe i prezzi. WhatsApp parte dal numero collegato sul PC; quello delle impostazioni è scritto nel messaggio.

**Prove.** LAB: giro completo di 1605 controlli, due rossi: un'attesa della prova rimasta alla misura vecchia (corretta e rilanciata, verde) e un limite già noto dell'elenco (sotto). Script provato da zero e partendo da quello del 27/12, con tre postazioni che salvano insieme cinque volte: quindici numeri di fila. Dieci errori messi apposta, tutti scoperti. LAB identico alla fine.

**Limiti.** Nell'elenco, se si nascondono colonne a mano, le larghezze non si ridistribuiscono bene (difetto di prima). Non provati: stampanti, lettore, tavoletta e secondo schermo veri, WhatsApp e posta veri. I giorni di garanzia sono quelli del lavoro: il testo per i consumatori va visto dal consulente.

### 13.7 Consegna firmata, incassi, gettone, pagina web e tagliando nuovo (4): che cosa c'è

In `master` `824c79a` (28/12/2026), **non rilasciato**. Prima del rilascio serve lo [script della consegna](ASSISTENZA_CONSEGNA_DB_SCRIPTS.md), dopo quello di accettazione e lavorazione.

| Parte | Che cosa fa | Dove |
| --- | --- | --- |
| Consegna | una schermata: che cosa paga, che cosa ritira, chi ritira. La firma dichiara che ha controllato e che funziona (o che ritira non riparato). Sullo schermo o su carta; si ristampa il foglio | `frmConsegna`, `AssistenzaConsegna` |
| Paga dopo | si può ritirare senza pagare; quando il cliente paga si preme «Incassa» | |
| Da incassare, Incassate | due tasti in alto a destra nell'elenco. In basso: quanto resta, quanto è stato incassato questo mese e il totale dell'elenco. L'acconto è già dentro il totale e si conta nel mese del saldo. Il tecnico non li vede | `frmListaInterventi` |
| Gettone del tecnico | solo a importo fisso. Lo mette da sola la consegna di una riparazione riuscita con un tecnico: l'importo di «Tabelle e prezzi» o, se manca, quello delle impostazioni. L'amministratore lo cambia sulla scheda; 0 lo toglie. Si paga solo quando il cliente ha pagato | `AssistenzaGettone` |
| Pagina del cliente | a che punto è, passi, data prevista, garanzia e contatti del negozio, WhatsApp compreso. Mai prezzi, nomi, telefoni, seriali o note interne. Visibile 90 giorni dalla consegna, modificabili | `stato-riparazione.aspx` |
| Link corto | `https://sito-del-negozio/r/?CODICE`, dieci fra cifre e lettere, senza servizi esterni. Nel QR, nel messaggio al cliente e scritto sul tagliando; «Cambia link» annulla quello vecchio | `r/default.aspx`, `AssistenzaWeb` |
| Che cosa hai fatto | lo legge anche il cliente sulla pagina, se non c'è una nota per lui: la schermata lo dice | `frmLavorazione` |
| Tagliando | rifatto per 80 e 58 mm: logo o nome, numero in negativo, date, dettagli in due colonne, importi in un riquadro, QR grande. Quello dei pezzi non ha importi | `AssistenzaTagliando.frx`, `AssistenzaTagliando58.frx` |

**Da sapere.** I due tasti degli incassi contano solo le consegne fatte con la schermata nuova: quelle del programma di prima non dicono se sono state pagate. Il link ha il «?» perché senza servirebbe toccare la configurazione dei siti. La pagina funziona solo dopo la copia dei file sul sito: consegnare QR prima di allora porta a una pagina che non c'è.

**Prove.** LAB: 1820 controlli, un solo rosso, il limite già noto delle larghezze dell'elenco; nove errori voluti tutti scoperti; QR letto 30 volte su 30 a 203 e 600 punti; LAB identico alla fine.

**Limiti.** Non provati: stampante termica, lettore e tavoletta veri, il telefono del cliente sul sito pubblicato. Il testo della dichiarazione di ritiro va visto dal consulente.

### 13.8 Permessi, interventi dal cliente e ricambi dal magazzino (5 e 6): che cosa c'è

Tutto in un solo rilascio, insieme al lotto 4 (decisione del PO del 28/12/2026). Il database sta negli stessi due script: [accettazione e lavorazione](ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md) e [consegna](ASSISTENZA_CONSEGNA_DB_SCRIPTS.md).

| Parte | Che cosa fa | Dove |
| --- | --- | --- |
| Permessi | niente archivio di operatori né password in più: vale l'utente con cui si entra nel gestionale. In «Permessi operatori» quattro voci: usa l'assistenza, vede i prezzi, consegna e incassa, cambia impostazioni e gettoni. L'ultima serve scritta: senza un sì esplicito vale no. Sostituisce i tre livelli del 13.6 | `frmPermessiAssistenza` |
| Una sola accettazione | in alto «In laboratorio» o «Dal cliente»; stesso elenco, stessi numeri | `frmAccettazione` |
| Tariffario | seconda scheda di «Tabelle e prezzi»: chiamata con minuti compresi, scatto, km compresi, prezzo al km. Nasce con 50 euro con la prima ora, 25 euro ogni 30 minuti, 5 km compresi, più IVA; il prezzo al km è vuoto e lo scrive il PO. Si copia nella scheda e lì si cambia | `schedatariffe` |
| Tempo e km | dalle, alle, km: il conto lo fa il database, IVA compresa; ogni scatto iniziato si paga; gli importi si possono cambiare | `AssistenzaEsterno` |
| Modulo dal cliente | foglio A4 da compilare e firmare a mano | `AssistenzaEsterno.frx` |
| Ricambi dal magazzino | con un documento e un cliente generico scelti nelle impostazioni, il ricambio preso dal magazzino esce subito dalla giacenza, su un documento a prezzo zero, uno per riparazione. Se si toglie dalla lavorazione, torna. Il tasto «Crea» prepara il tipo di documento | `AssistenzaRicambio`, `AssistenzaRicambiTipo` |

**Da sapere.** I permessi valgono per tutte le aziende dello stesso database. Il ricambio esce quando si usa, non alla consegna come scritto nella sezione 7: un pezzo già montato non deve risultare vendibile sul sito. Il documento dei ricambi è di tipo «Interno»: non conta fra le vendite, non va in contabilità, non compare nell'elenco Documenti; il numero si legge in basso nella lavorazione. Il ricambio scritto a mano non muove niente. Un articolo con taglie e colori resta solo sulla scheda e la schermata lo dice. Se qualcuno cambia il documento fuori dall'assistenza, il programma si rifiuta di muovere altri pezzi invece di sbagliare la giacenza.

### 13.9 Da fare dopo questo lotto

Niente di quello che era previsto si accantona (regola del PO, 28/12/2026). In ordine:

0. **Logo del sito nelle stampe: FATTO** (28/12/2026, `039bed9`). Tagliandi 80 e 58 mm, scheda A4, foglio di consegna e modulo dal cliente; la pagina web lo usava già. Senza logo esce il nome del negozio.
1. **Riparazione in garanzia da un reso: FATTA, lato assistenza** (28/12/2026, `877c97e`, non rilasciata). `RiparazioneDaReso.Apri` apre l'accettazione già compilata, in garanzia e senza prezzo; se la richiesta ha già la sua riparazione la riapre. In lavorazione «Tornata ai resi» segna quello che non si può riparare: si riprende in «Resi», e i resi possono chiuderla senza firma. Il cliente non riceve un secondo tagliando: il codice QR sta sulla ricevuta della garanzia. Il tasto dentro «Resi» lo mette il lavoro sulla garanzia.
1b. **Assistenza esterna** (richiesta del PO, decisioni 56 e 57): nome nuovo, campi del modulo del PO, foglio A4 a riquadri. In progetto.
2. **Avvisi al cliente** ([sezione 9](#9-avvisi-al-cliente)): e-mail automatica ai passaggi scelti.
3. **Area del cliente** ([sezione 8](#8-area-del-cliente-sul-sito)): accettare una spesa in più dal telefono.
4. **Foto** dell'oggetto e **rientri** in garanzia collegati alla riparazione di prima.
5. **Testi delle garanzie** per tipo di riparazione; scontrino o fattura dalla consegna.
6. **Settori:** profilo Sartoria con le prove; vista a colonne; solleciti di ritiro.
7. **Creazione rapida del listino** ([6.7](#67-creazione-rapida-del-listino-progetto-non-scritto)).

## 14. Decisioni del PO

Risposte del PO del 26/12/2026: sono le regole del progetto.

| N. | Argomento | Decisione |
| --- | --- | --- |
| 1 | Documento alla consegna | scontrino o fattura, a scelta |
| 2 | Ricambi e magazzino | impegnato quando si usa, scaricato alla consegna; ammesso anche il ricambio scritto a mano, con costo e prezzo di vendita |
| 3 | Calcolo del gettone | precisato dalla 40 (prima: fisso per tipo di riparazione, modificabile a mano secondo lavoro e tempo) |
| 4 | Quando matura | riparazione consegnata e pagata |
| 5 | Rientro in garanzia | si valuta caso per caso |
| 6 | Garanzia | sostituita dalla 39 (prima: 30, 60 o 90 giorni per tipo); testi già pronti del PO |
| 7 | Diagnosi | gratuita: prezzo indicativo confermato al banco, si ripara fino a quell'importo, se si supera si avvisa prima; se il cliente non accetta non paga |
| 8 | Avvisi | e-mail automatica e WhatsApp con un clic |
| 9 | Firma | tavoletta, schermo o telefono del cliente col QR; la schermata esistente è da provare bene |
| 10 | Stampanti | A4 e termica da 80 mm |
| 11 | Codice di sblocco | facoltativo, conservato in archivio |
| 12 | Sedi | laboratorio esterno in pochi casi; più sedi non subito |
| 13 | Secondo settore | abiti da sposa |
| 14 | Pagina del cliente | dentro il sito; dove metterla lo valuta CODE: nel sito di ogni azienda (sezione 8) |
| 15 | Cliente al banco | bastano nome e cellulare, e-mail se c'è; la soluzione è la rubrica dell'assistenza, senza anagrafica (6.2) |
| 16 | Tagliandi | uno per ogni pezzo da appiccicare, con lo stesso numero (11) |
| 17 | Metodo | prima il progetto completo, punto per punto, poi il codice; si può rifare tutto da zero |
| 18 | Numerazione | `0001/2027`, riparte ogni anno (6.2) |
| 19 | Codice di sblocco (27/12/2026) | PIN oppure segno; salvato nel database con la sua chiave, regole leggere; nessuna scadenza; tolto dalla maschera di prima |
| 20 | Condizioni sul modulo (27/12/2026) | testo nelle impostazioni, uno per azienda, stampato sul modulo A4 |
| 21 | Stampe (27/12/2026) | nelle impostazioni, per computer: stampante, copie e che cosa esce, per tagliandi da 80 mm e modulo A4 |
| 22 | Creazione rapida del listino (27/12/2026) | da progettare ora (6.7), da scrivere più avanti |
| 23 | IVA (27/12/2026) | 22%, letta dall'aliquota predefinita dell'archivio, mai scritta nel codice; i prezzi al cliente sono IVA compresa |
| 24 | Stampante termica (27/12/2026) | nelle impostazioni si sceglie il tipo di carta (6.8) |
| 25 | Testi delle garanzie (27/12/2026) | personalizzabili nelle impostazioni; escono alla consegna (fase 3) |
| 26 | Interventi a domicilio (27/12/2026) | sì, nello stesso programma: tariffario a tempo, ricambi e spese varie |
| 27 | Ordine della fase 2 (27/12/2026) | ordine A: banco, lavorazione, domicilio (13.3) |
| 28 | Semplicità (27/12/2026) | schermate e percorso semplici e intuitivi, niente di macchinoso |
| 29 | Ritiro (27/12/2026) | il cliente firma il ritiro e dichiara di aver controllato che tutto funzioni |
| 30 | Documento dei ricambi (27/12/2026) | tipo di documento dedicato e cliente generico, scelti nelle impostazioni dell'assistenza |
| 31 | Livelli (27/12/2026) | il tecnico non vede i prezzi: solo sblocco, cliente e recapiti, oggetto, seriale, problema e passi |
| 32 | Tabelle (27/12/2026) | tutto parametrizzabile, per qualunque mestiere |
| 33 | Numero (27/12/2026) | si assegna solo al salvataggio, anche con tre postazioni insieme |
| 34 | Gettone (27/12/2026) | a ogni chiusura, solo l'amministratore; la percentuale è tolta dalla 40 |
| 35 | Cambio dell'importo (27/12/2026) | gestito in lavorazione, con motivo e consenso |
| 36 | Domicilio (27/12/2026) | chiamata fissa più scatti di 30 minuti |
| 37 | WhatsApp (27/12/2026) | il numero si imposta nel programma |
| 38 | Pagina del cliente (27/12/2026) | QR e link da inviare; visibile 90 giorni, modificabili nelle impostazioni |
| 39 | Garanzia (27/12/2026) | 15 giorni per tutti, modificabile, dalla consegna |
| 40 | Gettone (28/12/2026) | solo a importo fisso: uno predefinito nelle impostazioni, modificabile sulla singola scheda |
| 41 | Ritiro senza pagare (28/12/2026) | ammesso; il gettone resta in sospeso e nell'elenco delle riparazioni si vede che cosa è incassato e che cosa è da incassare |
| 42 | Danni già presenti (28/12/2026) | una tabella da cui sceglierli; si riempie anche dall'accettazione con «Tieni in elenco» |
| 43 | Permessi (28/12/2026) | si gestiscono operatore per operatore dalla schermata dell'assistenza |
| 44 | Prezzo sul documento dei ricambi (28/12/2026) | zero: l'incasso resta solo sulla riparazione |
| 45 | Pagina del cliente (28/12/2026) | WhatsApp fra i contatti, grafica curata |
| 46 | Link (28/12/2026) | abbreviato con funzioni interne, gratis e senza iscrizioni |
| 47 | Tagliando 80 mm (28/12/2026) | rifatto con un aspetto professionale |
| 48 | Script (28/12/2026) | si eseguono tutti insieme, alla fine |
| 49 | Permessi (28/12/2026, sostituisce la 43) | quelli del gestionale, legati all'utente con cui si entra; nessun operatore separato nell'assistenza |
| 50 | Tariffe dal cliente (28/12/2026) | tariffario modificabile, richiamato nella scheda; di partenza 50 euro più IVA con la prima ora e 25 euro più IVA ogni 30 minuti; oltre 5 km un tanto al km, variabile |
| 51 | Dal cliente (28/12/2026) | modulo stampato e firmato a mano |
| 52 | Una maschera sola (28/12/2026) | assistenza interna ed esterna insieme |
| 53 | QR nella lavorazione (28/12/2026) | in «Scrivi al cliente», accanto al messaggio col link, si vede anche il codice QR; compare da solo se la riparazione ha già il suo codice |
| 54 | Operatori e permessi (28/12/2026) | la revisione di tutta la schermata operatori è un lavoro a parte; qui restano solo le quattro voci dell'assistenza |
| 55 | Numeri delle riparazioni vecchie (28/12/2026) | nessuno ha mai usato la funzione vecchia; il blocco dei dati negli altri database lo esegue il PO |
| 56 | Nome (28/12/2026) | «Assistenza esterna», mai «dal cliente», nelle schermate e sul foglio |
| 57 | Assistenza esterna (28/12/2026) | riguarda reti, stampanti, consegna e installazione di computer: la schermata gestisce i campi del modulo del PO e il foglio A4 ha riquadri e aree distinte |

**Ancora aperto:**

- interventi dal cliente: prezzo al km oltre i 5 km compresi;
- importi del registro e del listino in Excel: se sono con o senza IVA, da cui dipende il guadagno mostrato;
- testi delle garanzie per tipo, che il PO consegna (fase 3); listino delle altre marche oltre ad Apple, se esiste;
- condizioni e privacy del modulo: testo definitivo dopo il consulente (non blocca le prove);
- stampante termica: marca e modello, per provarla davvero.
