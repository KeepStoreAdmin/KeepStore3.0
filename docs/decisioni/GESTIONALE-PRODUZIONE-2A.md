# GESTIONALE-PRODUZIONE-2A - Produzione completa: lavori, ordini, seriali, fasi (progetto)

**Stato: bozze APPROVATE dal PO il 26/12/2026 («Si, approvo le bozze, parti con il passo 1»). Passi 1 e 2 fatti il 26/12/2026 (`GESTIONALE-PRODUZIONE-LAVORI-1A`, `GESTIONALE-PRODUZIONE-SERIALI-1A`), schermate semplificate il 27/12/2026 (`GESTIONALE-PRODUZIONE-SEMPLICE-2B`), non ancora rilasciati.** Livello L.

**Richiesta del PO (26/12/2026).** Integrare la «Produzione»; le schermate di prova del 2010 si possono cancellare; deve servire a chi assembla computer, a un atelier di abiti da sposa e ad altre merceologie.

## Da dove si parte

- La distinta base (fase 1) e finita ed e nella versione rilasciata 2026.12.24.1.
- La Produzione di base (fase 2, `GESTIONALE-PRODUZIONE-1A`) e finita in `master` ma non rilasciata: fino al rilascio si vede ancora la maschera del 2010, che **non va usata** perche lo script gia eseguito ha tolto le sue routine.
- La base registra solo cio che e gia prodotto. Mancano: lavoro da fare, cliente e ordine, date, componenti cambiati per un solo pezzo, fasi, misure, numeri di serie, varianti, etichetta, scheda per il cliente.

## Che cosa si costruisce

Un solo oggetto, il **lavoro** (una riga di `produzione`), uguale per tutti i settori: Da fare, In lavorazione, Pronto, Annullato. «Produci subito» e stato tolto il 27/12/2026: si crea un lavoro e si preme «Pronto».

| Regola | Decisione |
|---|---|
| Magazzino | alla creazione il lavoro **impegna** i componenti; a Pronto scioglie il proprio impegno, scarica i componenti e carica il prodotto in una transazione; se manca un componente avvisa, non blocca |
| Impegno | si scrive in `articoli_giacenze.Impegnata` (il sito vende `Giacenza - Impegnata`) e anche sulla riga del lavoro, che e la fonte: si scioglie solo cio che il lavoro ha impegnato |
| Componenti | copia propria del lavoro, modificabile finche non e Pronto; la distinta non cambia |
| Ordini | `produzione.DocumentiRigheId`; elenco «Da ordini» dalle righe con `QntEvadibile` meno i lavori aperti, con la giacenza accanto; si avvisa se la riga cambia articolo o sparisce |
| Fasi | nessuna tabella nuova: il modello sono le righe di costo della distinta, nel lavoro diventano righe senza articolo con data e ora, fatta il, da chi, esterno; una prova d'abito e una fase |
| Campi su misura | due tabelle (definizione, valore) **comuni con l'Assistenza tecnica**: chi arriva prima le crea, l'altro le riusa |
| Numeri di serie | `produzione_seriali` legata alla riga del componente; con i seriali si fa un lavoro per pezzo |
| Taglie e colori | il rifiuto diventa per articolo con varianti, non per tutta l'azienda; la variante si sceglie nel lavoro |
| Stampe | foglio di lavoro con codice a barre, etichetta, scheda per il cliente senza costi e con l'azienda dell'ordine |

**Confine con l'Assistenza.** La riparazione, la sostituzione di un pezzo dopo la vendita e la modifica di un capo gia esistente stanno nell'Assistenza; il prodotto o il capo **nuovo** sta qui.

## Condizioni per il codice (dalle due revisioni, verificate)

1. La versione 1A non deve toccare i lavori aperti: `Stato` predefinito Pronto; `vproduzione` e «Correggi» contano solo pronti e annullati; `ProduzioneAnnulla` tiene la firma e rifiuta i non pronti; le routine nuove hanno nomi nuovi.
2. Alla chiusura la disponibilita e `Giacenza - (Impegnata - impegno proprio)`; all'annullo il controllo «gia uscito» tiene conto dell'ordine collegato.
3. I componenti di un lavoro aperto si cambiano solo da una routine, con controllo della giacenza prima e dopo.
4. `NProduzione` si assegna alla creazione; `DataPronto`, separata, e la data usata da «Correggi».
5. `Impegnata` oggi e fragile: il tasto della scheda articolo la azzera e il salvataggio della scheda la riscrive per intero (`Modarticoli_giacenze`). Le righe dei lavori servono a ricostruirla.
6. Banco sul LAB con istantanea e ripristino, due sessioni SQL (mai due gestionali), ogni stato intermedio controllato. Mutazioni: togliere l'impegno proprio, contare gli aperti in «Correggi», rileggere la distinta, annullare un aperto dalla 1A, ripetere la chiusura.

## Ordine

0. Rilascio di cio che e gia in `master` (condizioni «Prima del prossimo rilascio»).
1. Lavori, impegno, componenti modificabili, «Da ordini», foglio di lavoro.
2. **FATTO.** Numeri di serie, ricerca del seriale, etichetta, scheda per il cliente. Regole decise: un numero alla volta, salvato subito; mai piu numeri dei pezzi; se il numero e gia in un altro lavoro lo dice in rosso e si salva solo rileggendolo; finito un componente passa da solo al prossimo; alle domande si risponde solo col mouse o col dito, mai col lettore; da «Da ordini» si puo fare un lavoro per ogni pezzo; con piu pezzi nello stesso lavoro si avvisa che i numeri restano insieme; «da leggere» solo per gli articoli che nei documenti hanno gia avuto numeri di serie; la scheda non ha costi ne note e porta l'azienda dell'ordine; il numero nuovo e `P<anno>-<lavoro>`, con `-1`, `-2` se i pezzi sono piu di uno.
3. Fasi, prove con data e ora, campi su misura e abito ordinato al fornitore (sezione «Atelier»).
4. Taglie e colori.
5. Componenti da ordinare ai fornitori.

## Atelier: abito cucito oppure ordinato al fornitore

Risposta del PO (26/12/2026): il cliente ha entrambe le strade, **cuce** gli abiti e li **ordina al fornitore** con le misure. Ricerca sulle guide di BridalLive, EverywhereBridal e CloudBridal (pagine dei venditori, programmi non provati): il giro comune e ordine speciale con taglia e colore obbligatori, elenco di cio che non e ancora stato ordinato, ordine al fornitore, data di invio e numero di conferma, arrivo previsto, ricevimento, prove e modifiche, saldo prima della consegna.

**Proposta per il passo 3** (opinione, da confermare con le bozze): un solo lavoro con due provenienze, scelte alla creazione.

| | Cucito in casa | Ordinato al fornitore |
|---|---|---|
| Componenti | si, impegnati | nessuno |
| Magazzino | si muove a Pronto | non si muove dal lavoro: lo muove il documento di carico del fornitore, altrimenti l'abito entrerebbe due volte |
| Dati in piu | fasi di sartoria | fornitore, ordine al fornitore collegato, taglia, colore, misure e modifiche richieste, data di invio, numero di conferma, arrivo previsto e arrivo vero |
| Poi | prove, consegna | prove e modifiche dopo l'arrivo, consegna |

Tre cose servono in entrambi i casi: la **data della cerimonia** (diversa dalla consegna) con avviso quando l'arrivo previsto e troppo vicino; le **misure con la data in cui sono state prese**, perche cambiano; il **saldo** visibile prima di consegnare. L'ordine al fornitore si fa con il documento che il gestionale ha gia: nessun secondo ciclo acquisti.

## Limiti

Il sito oggi non vende un prodotto senza giacenza libera: un «ordine web da produrre» non esiste finche il PO non decide una vendita su ordinazione. Confronto con Katana, Odoo, BridalLive, CloudBridal e Danea Easyfatt fatto sulle pagine dei venditori, non provando i programmi. Le quattro distinte di prova del 2009-2010 le elimina il PO da «Distinta Base»: non serve uno script.
