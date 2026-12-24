# Progetto GESTIONALE-DISTINTA-BASE-1A — distinta base semplice per la piccola impresa

Progetto, livello L. ChatGPT GPT-6.3 Astra xhigh, revisore Opus 5.5 xhigh; questa fase (progetto e bozza delle maschere) su Opus 5.5, le fasi di codice con Fable 5.2. Data: 24/12/2026.
**APPROVATO dal PO il 24/12/2026** («Sì, parti»), con le sue decisioni (paragrafo 8). **Fase 1, database: fatta in sorgente e provata sul LAB** (`GESTIONALE-DISTINTA-BASE-DB-1A`, [script e guida](../DISTINTA_BASE_DB_SCRIPTS.md)) ed **eseguita su `taikun` dal PO il 24/12/2026**; **maschere della fase 1 fatte il 24/12/2026** (`GESTIONALE-DISTINTA-BASE-MASCHERE-1A`, gestionale `master` `c5b3b73`); stampa della distinta fatta il 24/12/2026 (`GESTIONALE-DISTINTA-BASE-STAMPA-1A`, `master` `164a803`); le tre parti sono nella versione 2026.12.24.1 del gestionale (`81ff8cc`); **fase 2, produzione e annullo: fatta il 24/12/2026** (`GESTIONALE-PRODUZIONE-1A`, `master` `557ef18`, non rilasciata; script del database da eseguire su `taikun`). Il paragrafo 3 riporta la forma decisa dopo le revisioni del database (ChatGPT e Opus sul codice reale). La bozza delle schermate e il dettaglio delle revisioni stanno in `.ai-review/` (locale).

## Richiesta del PO (24/12/2026)
Distinta base (DBA) per la piccola impresa, la bottega e il piccolo commerciante, in modalità semplificata.
- Tre casi: kit da vendere, produzione o montaggio, solo calcolo del costo.
- Il prezzo del padre cambia al salvataggio, scegliendo ogni volta fra somma dei componenti, ricarico e prezzo a mano.
- Il magazzino del padre e dei componenti si muove secondo un'impostazione.
- Maschere, tabelle e stampe da zero, nello stile delle maschere (sezione 7 di [KEEPSTORE_GESTIONALE_SCHERMATE](../KEEPSTORE_GESTIONALE_SCHERMATE.md)).
- La scheda «Distinta» dell'articolo e la Produzione si ripensano insieme.
- Le maschere e tabelle di oggi sono del 2010, mai finite: si parte da zero.

## 1. Fatti che decidono il progetto (gestionale `master` 3213893, LAB del 23/12/2026)
- Le tabelle di oggi sono `articoli_distinta` (padre, componente, quantità; 30 righe di prova del 2009-2010), `articoli_padcom` (Tipo C/P), `produzione`, `produzione_righe`, `produzione_seriali` (vuote) e l'interruttore `aziende.Distinta` (0 per le due aziende).
- La scheda articolo riscrive `articoli_padcom.Tipo` (C/P) a ogni salvataggio (`frmArticoli2.vb`, `SalvaPadreComponente`), anche dai PC con il programma vecchio. `articoli_padcom` non ha chiavi uniche: oggi 5 articoli hanno doppioni.
- La routine `AggiornaListini` usa l'id dell'IVA come percentuale. La routine `Distinta` legge con INNER JOIN `articoli`, quindi una riga senza articolo sparisce.
- Il riallineo del magazzino usato davvero è «Correggi» (`frmArticoloInDoc.vb`): ricalcola la giacenza dai soli documenti. Cancellerebbe ogni carico o scarico fatto fuori dai documenti. `AllineaTuttaGiacenza` non la chiama nessuno.
- `AggiornaMagazzino` (senza taglia e colore) aggiorna la riga di giacenza ma non la crea se manca. I tre trigger di `produzione_righe` filtrano solo l'articolo e muovono tutti i magazzini e le varianti.
- Un documento del gestionale chiede sempre utenza e pagamento e ha un solo segno di magazzino: non va bene per una produzione, che carica e scarica insieme.
- In `documentirighe` la chiave unica `UniqueIDX` (articolo, prezzo, quantità e altri campi) fa scontrare le righe uguali; vendita al banco, prelievo da altri documenti e sito non conoscono le righe componente.
- Il salvataggio dell'azienda passa i valori per posizione a `ModAziende`. Una colonna nuova in `aziende` senza rigenerare la routine fa salvare l'azienda 2 sopra la 1.
- `articoli_distinta`, `articoli_giacenze` e `articoli_listini` non hanno l'azienda: la distinta vale per tutto il database.
- Il sito non legge le tabelle della distinta. La sua disponibilità è giacenza meno impegnato del magazzino 1.

## 2. Che cosa si fa: tre tipi, due fasi
| Tipo (`TipoDistinta`) | Che cosa è | Magazzino |
|---|---|---|
| K Kit | confezione da vendere (cesto, box, bomboniera) | ha una giacenza sua: si prepara con «Prepara…», che carica il kit e scarica i componenti |
| A Assemblato | prodotto montato o prodotto in bottega | uguale: «Produci…» carica il prodotto e scarica i componenti |
| S Solo costo | serve a calcolare costo e prezzo | non si muove |

Kit e assemblato sono articoli con la loro giacenza: quando li vendi, il documento scarica, impegna o non muove secondo il suo tipo, come già deciso in **Impostazione Documenti** (`tipodocumenti`: Movimento, Segno, Impegna Scarico, Impegna Arrivo). La distinta **non aggiunge regole ai documenti** e non ha un kit «virtuale» che scarica i componenti alla vendita (indicazione del PO del 24/12/2026). Documenti, vendita al banco, prelievo e sito non cambiano.

## 3. Fase 1 — distinta, costo e prezzi
- **Testata:** `articoli_padcom`, con la colonna nuova `TipoDistinta` char(1) NULL (K/A/S; NULL vuol dire nessuna distinta nuova) e un indice non unico sull'articolo. Le distinte nuove hanno sempre `Tipo` = C: così un PC col programma vecchio non le mostra nelle sue liste, e le due routine vecchie (`Newarticoli_distinta`, `DelDistinta`) rifiutano di toccarle. Niente UNIQUE e nessuna pulizia dei doppioni (5 articoli): il salvataggio aggiorna tutte le righe dell'articolo, quindi i doppioni restano innocui e non si cancella nessun dato.
- **Righe:** `articoli_distinta`, con tre colonne nuove: `Descrizione` varchar(100) utf8mb4 e `Costo` decimal(15,5), che servono solo alla riga di costo, e `Note` varchar(200) utf8mb4; un indice non unico sul componente per «Dove è usato». Niente colonna `Ordine`: le righe si riscrivono a ogni salvataggio nell'ordine della griglia, quindi l'ordine è l'`id`. `Qnt` resta com'è (3 decimali; nessuna riga ne ha di più). Niente UNIQUE: il componente ripetuto lo rifiuta il salvataggio. La **riga di costo** (manodopera, imballo) ha `ArticoliId` = 0, una descrizione e un costo, e non muove mai il magazzino. Niente scarto.
- **Costo di 1 pezzo:** somma di quantità × costo di ogni componente, più le righe di costo. Il costo del componente è **lo stesso di «Valore Magazzino»**: `articoli_costi.CostoValorizzazione` (dal task `GESTIONALE-COSTI-ARTICOLI-1A` la media dell'ultimo mese di acquisti, paragrafo 5), scritto dalla routine esistente `AggiornaCostiArticoli`; per un articolo senza riga in `articoli_costi`, o con costo minore o uguale a zero, si usa `articoli.PrezzoAcquisto`. La schermata mostra la data del calcolo. **Il costo del prodotto con distinta va in `articoli_costi`** (la stessa tabella, con la data dell'ultimo acquisto vuota) a ogni salvataggio, per tutte le distinte nuove e fino a 5 livelli: così «Valore Magazzino», le statistiche e una distinta che contiene quel prodotto leggono lo stesso costo, con una regola sola. `articoli.PrezzoAcquisto` non si scrive.
- **Salvataggio:** `DistintaBaseSalva` fa tutto in una transazione sua (mai dentro una transazione del programma): controlli, cicli (A dentro B dentro A) e livelli (massimo 5), righe, testata, costi. `DistintaBaseElimina` elimina una distinta. Un blocco con nome impedisce due salvataggi insieme. Niente trigger e niente funzioni.
- **Aggiorna i prezzi:** la routine `DistintaBasePrezzi` mostra prima l'anteprima per listino (prezzo attuale, nuovo prezzo, differenza, con IVA, margine), poi scrive solo i listini spuntati.
  - *Ricarico*: costo × (1 + ricarico/100).
  - *Somma*: somma dei prezzi netti dei componenti (dopo i loro sconti) dello stesso listino, meno uno sconto kit facoltativo; gli sconti del prodotto su quel listino tornano a zero.
  - *A mano*: il prezzo netto lo scrive l'utente; gli sconti del prodotto su quel listino tornano a zero.
  - `Ricarico` = (prezzo − costo)/costo × 100, oppure 0 se il costo è 0.
  - IVA da `iva.valore`; `PrezzoRC` uguale alla scheda articolo; prezzi a 8 decimali come la scheda, arrotondamento al centesimo (regola dello Stato) solo nei riepiloghi.
  - Le offerte e le promozioni non si toccano. `AggiornaListini` non si usa più.
- **Maschere:**
  - «Distinta base» (elenco): `frmDistinta`, la maschera a cui punta già la voce di menu (riga 33 di `sysmenuitems`): così il menu non cambia in nessun database. `frmListaDistinta` è stata tolta (non era nel menu).
  - «Distinta base - scheda» (griglia dei componenti e delle righe di costo, riquadro con costo di un pezzo, prezzo e margine sul listino 1, «Puoi farne adesso», «Componente di»): `frmDistintaScheda`.
  - Il dialogo «Aggiorna i prezzi»: `frmDistintaPrezzi`.
  - Letture dalle viste, chiamate alle routine e frasi in italiano per i rifiuti del database: classe `DistintaBase`. Il permesso è uno solo, quello della maschera `frmDistinta` (negato o sola lettura valgono anche per scheda e prezzi).
  - Due operatori: la scheda prende il blocco dell'articolo (`locktable`, lo stesso della scheda articolo) e prima di salvare confronta le righe con quelle lette all'apertura; due salvataggi nello stesso istante li mette in fila il database (il secondo aspetta fino a 10 secondi, poi dice di riprovare e non scrive niente).
  - Una distinta nuova o convertita non si produce con la maschera «Produzione» di oggi: serve la fase 2. Una distinta che ne contiene un'altra la conta al costo salvato, fino a «Ricalcola i costi» o al salvataggio successivo.
  - Nella scheda articolo, la scheda «Distinta base» diventa un riepilogo di sola lettura con «Apri la distinta». Tolta la scelta a mano di Padre/Componente.
  - «Puoi farne» somma prima le quantità dello stesso componente, poi prende il minimo.
- **Stampa (fatta il 24/12/2026, `GESTIONALE-DISTINTA-BASE-STAMPA-1A`):** tasto «Stampa» nell'elenco e nella scheda, anche in sola lettura; si stampa la distinta salvata, comprese quelle vecchie. Domanda «Stampo anche i costi?» (Invio = senza costi), poi l'anteprima di FastReport come per i documenti; modello `Stampe\DistintaBase.frx`, logo e dati dell'azienda come nei documenti. Senza costi gli importi non entrano nei dati della stampa e le voci di costo (manodopera) restano senza importo. Il totale è lo stesso della scheda: somma esatta, arrotondata una volta sola; se un componente non ha costo il foglio lo dice.

## 4. Fase 2 — produzione e annullo (fatta il 24/12/2026, `GESTIONALE-PRODUZIONE-1A`)
- **Database** ([script e guida](../PRODUZIONE_DB_SCRIPTS.md), da eseguire su `taikun`): le tabelle `produzione` e `produzione_righe` che c'erano già, con undici colonne in fondo e le quantità a decimali. Tolti i tre trigger e le sei routine del 2010.
- `ProduzioneSalva` lavora in una transazione sola: blocca le righe di giacenza in ordine di articolo, carica il prodotto e scarica i componenti sul **magazzino 1**, crea la riga di giacenza che manca, copia la composizione e il costo del giorno. **Non scrive `PrezzoAcquisto`**: il costo resta quello della distinta (paragrafo 3). Un identificativo unico impedisce la doppia registrazione.
- `ProduzioneAnnulla` rimette i componenti e toglie il prodotto con le quantità salvate; la produzione resta fra le annullate. Niente smontaggio separato. Le produzioni del programma vecchio si vedono ma non si annullano.
- «Correggi» conta anche le produzioni non annullate, e non perde più i movimenti uguali dello stesso documento: sulla copia di `taikun` sono 21 articoli, la cui giacenza cambierà al primo «Correggi».
- **Maschere:** elenco `frmListaProduzione` («Fatte» e «Annullate»), `frmProduzione` («Nuova produzione»: serve, disponibile, manca, «Produci solo N») e tasto «Produci» nella scheda della distinta. I nomi restano gli stessi perché i permessi sono legati al nome.
- **Stampa:** un solo foglio con le caselle da spuntare, senza costi, prima di produrre (con i mancanti) e dopo.
- Componenti mancanti: il programma **avvisa** e lascia proseguire (decisione del PO del 24/12/2026).
- Tolti rispetto alla maschera del 2010: data a scelta (è sempre oggi), numero scritto a mano, numeri di serie, tasto «Controllo» e tre stampe.

## 5. Il calcolo dei costi che esiste già (verificato sul LAB il 24/12/2026)
Le fonti sono due, entrambe solo sulle fatture d'acquisto (`tipodocumenti.Usanelcalcolacosti` = Fattura Immediata ACQ. e Fattura Differita ACQ.; i DDT d'acquisto non contano due volte). Per entrambe `importo` è il netto della riga dopo gli sconti (17.081 righe su 17.083).
- **Valore Magazzino** usa la vista `ValoreMagazzino` sopra `articoli_costi`, scritta da `AggiornaCostiArticoli`: costo medio sull'ultima finestra di 6 mesi con acquisti, ultimo costo, valorizzazione = ultimo costo, oppure il medio.
- **Statistica Articoli** usa la funzione `CostomedioAcquistoPeriodo`: media del solo mese prima dell'ultimo acquisto, sulla `DataProtocollo`.

Il calcolo è giusto nell'impostazione, ma ha difetti da correggere in un task a parte (routine del database, livello L, non dentro la distinta):
1. **425 articoli hanno un costo negativo.** Ci sono 546 righe con importo negativo e quantità positiva, cioè abbuoni o storni scritti come riga dello stesso articolo. Quando cadono nell'ultima data, falsano ultimo costo e medio.
2. **227 articoli hanno, nell'ultima data d'acquisto, righe con prezzi diversi.** L'ultimo costo diventa una riga qualunque: l'UPDATE con JOIN non decide quale.
3. **Il calcolo è fermo al 17/03/2026** e si rifà solo a mano (fino a 5 minuti). Con `REPLACE` un articolo che esce dal calcolo resta col valore vecchio.
4. **1.829 articoli attivi non hanno costi:** per questi vale il `PrezzoAcquisto`.
5. **Le due schermate danno due costi medi diversi per lo stesso articolo:** 6 mesi sulla `DataDocumento` contro 1 mese sulla `DataProtocollo`.

**Decisione del PO (24/12/2026):** «Statistica Articoli e Valore Magazzino devono utilizzare lo stesso ragionamento, costo d'acquisto di un prodotto a 1 mese». Un solo calcolo per le due schermate, sul periodo di 1 mese (oggi è quello di «Statistica Articoli»; «Valore Magazzino» usa 6 mesi). Lo fa il task `GESTIONALE-COSTI-ARTICOLI-1A` (in coda, con la sua catena di revisioni), che corregge anche i punti 1-3 e fa richiamare `DistintaBaseRicalcolaCosti` dopo il calcolo. La distinta non cambia: legge sempre `articoli_costi`.

**Fatto il 24/12/2026 (`GESTIONALE-COSTI-ARTICOLI-1A`, da eseguire su `taikun`):** `AggiornaCostiArticoli` calcola con la regola di `CostomedioAcquistoPeriodo` (media pesata del mese che finisce con l'ultimo acquisto, `DataProtocollo`); costo usato = media; niente costo per chi non ha più acquisti validi; un prodotto con distinta tiene il costo della distinta, rifatto sui costi nuovi nella stessa transazione. Le statistiche non cambiano. «Valore Magazzino» chiede se aggiornare i costi quando non sono di oggi; «Ricalcola i costi» della distinta rifà prima gli acquisti, poi le distinte. [Script](../COSTI_ARTICOLI_DB_SCRIPTS.md).

Resta com'era: la distinta salta i costi minori o uguali a zero e usa il `PrezzoAcquisto`. Dal task `GESTIONALE-VALORE-MAGAZZINO-PREZZO-1A` (24/12/2026) anche Valore Magazzino usa il `PrezzoAcquisto` per gli articoli senza nessun costo calcolato; dal task `GESTIONALE-COSTO-SCHEDA-E-TAGLIE-1A` anche Statistica Articoli: fatture a 1 mese, altrimenti il costo salvato, altrimenti la scheda. Finché lo script non è eseguito, dopo «Aggiorna costi» un prodotto con distinta che ha anche fatture d'acquisto torna al costo d'acquisto fino al ricalcolo successivo.

## 6. Che cosa si è tolto perché da grande impresa
- scarto;
- costo medio e ultimo costo;
- più magazzini;
- smontaggio separato;
- soglie e regole configurabili;
- kit virtuale e assemblaggio automatico alla vendita (li governa già «Impostazione Documenti»);
- un calcolo dei costi nuovo (si usa quello di Valore Magazzino);
- cinque stampe (ne restano due).

## 7. Regole che restano
- Oggetti del database solo su `taikun` come `ks_taikun`, con script del PO; gli altri database li allinea Enzo.
- Prove solo sul LAB, con istantanea e ripristino identici.
- Maschere in DESIGN TIME, stile sezione 7.
- Un solo ramo `lavoro-claude`.
- Mai file `.exe` o `.pdb` nei commit.
- Rilascio del PO ed Enzo.
- Toccare `frmArticoli2` e togliere i controlli della vecchia scheda richiede il sì del PO per quella maschera (sezione 6).

## 8. Decisioni del PO (24/12/2026)
1. Produzione con componenti che mancano: il programma **avvisa**, non blocca.
2. **Sì** a toccare `frmArticoli2` (scheda «Distinta base» e scelta Padre/Componente).
3. «Somma dei componenti»: il PO ha chiesto un consiglio. Applicato: gli sconti del prodotto su quel listino vanno a zero, perché i componenti entrano già al loro prezzo netto e tenerli vorrebbe dire scontare due volte; lo sconto del kit è il campo «sconto kit». Il PO può cambiarlo prima delle maschere.
4. «Statistica Articoli» e «Valore Magazzino» usano lo stesso costo d'acquisto, a 1 mese (paragrafo 5).
5. Maschere: via libera il 24/12/2026 (elenco, scheda della distinta, dialogo dei prezzi, scheda articolo). Due salvataggi insieme: il secondo aspetta e poi avvisa (il «semaforo» è il blocco con nome della routine).

Già decise dal PO il 24/12/2026: niente kit virtuale (i movimenti li governa «Impostazione Documenti»); costo dal calcolo di Valore Magazzino; distinta semplice.
