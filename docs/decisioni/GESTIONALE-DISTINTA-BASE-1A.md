# Progetto GESTIONALE-DISTINTA-BASE-1A — distinta base semplice per la piccola impresa

Progetto, livello L. ChatGPT GPT-6.3 Astra xhigh, revisore Opus 5.5 xhigh; questa fase (progetto e bozza delle maschere) su Opus 5.5, le fasi di codice con Fable 5.2. Data: 24/12/2026.
**PROPOSTA in attesa del sì del PO** e delle sue tre decisioni (paragrafo 7). Rivista il 24/12/2026 con le indicazioni del PO: i movimenti li decide già «Impostazione Documenti», il costo si prende dal calcolo che esiste già, la distinta resta semplice. Nessun codice, nessuno script, nessuna maschera modificata. Il dettaglio delle revisioni e la bozza delle schermate stanno in `.ai-review/GESTIONALE-DISTINTA-BASE-1A/` (locale).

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
- **Testata:** `articoli_padcom`, con la colonna nuova `TipoDistinta` char(1) NULL (K/A/S; NULL vuol dire nessuna distinta). `Tipo` C/P resta del programma vecchio e non si legge più. Prima si tolgono i doppioni, poi si mette UNIQUE(`ArticoliId`). Colonna nuova perché `Tipo` lo riscrive la scheda articolo.
- **Righe:** `articoli_distinta`, con quattro colonne nuove: `Ordine` int, `Note` varchar(200) utf8mb4, `Descrizione` varchar(100) utf8mb4 e `Costo` decimal(15,4). Le ultime due servono solo alla riga di costo, che non ha un articolo. `Qnt` diventa decimal(15,3). Si aggiunge UNIQUE(`pArticoliId`,`ArticoliId`) per le righe con articolo. La **riga di costo** (manodopera, imballo) ha `ArticoliId` = 0, una descrizione e un costo, e non muove mai il magazzino. Niente scarto.
- **Costo di 1 pezzo:** somma di quantità × costo di ogni componente, più le righe di costo. Il costo del componente è **lo stesso di «Valore Magazzino»**: `articoli_costi.CostoValorizzazione` (ultimo costo delle fatture d'acquisto, o costo medio se manca), scritto dalla routine esistente `AggiornaCostiArticoli`; per un articolo senza riga in `articoli_costi`, o con costo minore o uguale a zero, si usa `articoli.PrezzoAcquisto`. «Ricalcola i costi» chiama la stessa `AggiornaCostiArticoli`. La schermata mostra la data del calcolo. Quando si produce, il `PrezzoAcquisto` del prodotto diventa il costo della distinta: un prodotto fatto in casa non ha fatture d'acquisto, quindi dentro un'altra distinta porta il suo costo giusto, senza calcolo ricorsivo.
- **Salvataggio:** una routine fa tutto in una transazione: controlla i cicli (A dentro B dentro A, con WITH RECURSIVE e profondità massima 5), riscrive le righe e la testata. Niente trigger.
- **Aggiorna i prezzi:** una routine nuova mostra prima l'anteprima per listino (prezzo attuale, nuovo prezzo, differenza, con IVA, margine), poi scrive solo i listini spuntati.
  - *Ricarico*: costo × (1 + ricarico/100).
  - *Somma*: somma dei prezzi netti dei componenti (dopo i loro sconti) dello stesso listino, meno uno sconto kit facoltativo; gli sconti del prodotto su quel listino tornano a zero.
  - *A mano*: il prezzo lo scrive l'utente.
  - `Ricarico` = (prezzo − costo)/costo × 100, oppure 0 se il costo è 0.
  - IVA da `iva.valore`; `PrezzoRC` uguale alla scheda articolo; prezzi a 8 decimali come la scheda, arrotondamento al centesimo (regola dello Stato) solo nei riepiloghi.
  - Le offerte e le promozioni non si toccano. `AggiornaListini` non si usa più.
- **Maschere:**
  - «Distinte base» (elenco): `frmListaDistinta`.
  - «Distinta» (scheda con la griglia dei componenti, il riquadro dei costi, il riquadro dei prezzi per listino, «Puoi farne adesso», «Componente di»): `frmDistinta`.
  - Il dialogo «Aggiorna i prezzi».
  - Nella scheda articolo, la scheda «Distinta base» diventa un riepilogo di sola lettura con «Apri la distinta». Tolta la scelta a mano di Padre/Componente.
  - «Puoi farne» somma prima le quantità dello stesso componente, poi prende il minimo.
- **Stampa:** la distinta, con o senza costi.

## 4. Fase 2 — produzione e annullo
- Tabelle `produzione` e `produzione_righe`, con le quantità in decimal(15,3). Le righe copiano la composizione del giorno, quindi una distinta cambiata dopo non tocca le produzioni fatte. Si tolgono i tre trigger vecchi.
- Una routine «Produci» lavora in una transazione: blocca le righe di giacenza in ordine di id, carica il prodotto e scarica i componenti sul **magazzino 1** (lo stesso del banco e del sito), crea la riga di giacenza che manca e aggiorna il prezzo d'acquisto del prodotto. Ha un identificativo contro il doppio clic e il tasto resta spento mentre scrive.
- «Annulla produzione» rimette i componenti e toglie il prodotto, con le quantità salvate. Niente smontaggio separato.
- «Correggi» deve contare anche la produzione: va adeguato nella stessa release, altrimenti cancella i carichi.
- Maschere: «Produzione e montaggio» (`frmProduzione`, con le quantità che servono, quelle disponibili, quelle che mancano e «Produci solo N») ed elenco `frmListaProduzione`. I nomi restano gli stessi perché i permessi sono legati al nome.
- Stampa: foglio di produzione con le caselle da spuntare e i mancanti.
- Unica impostazione nuova: produzione con componenti mancanti, «blocca» oppure «avvisa» (decisione del PO). Non va in `aziende` senza rigenerare `ModAziende` nello stesso script e provare il salvataggio delle due aziende sul LAB.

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

Finché il task non c'è, la distinta salta i costi minori o uguali a zero e usa il `PrezzoAcquisto`, e mostra la data del calcolo.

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

## 8. Decisioni del PO prima della fase 1
1. Produzione con componenti che mancano: blocca oppure avvisa?
2. Sì a toccare `frmArticoli2` (scheda «Distinta base» e Tipo Padre/Componente)?
3. In «Somma dei componenti» gli sconti del prodotto si azzerano?

Già decise dal PO il 24/12/2026: niente kit virtuale (i movimenti li governa «Impostazione Documenti»); costo dal calcolo di Valore Magazzino; distinta semplice.
