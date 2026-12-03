# HOME-AI-LLM-1A — Assistente shopping con un modello di intelligenza artificiale (documento di progetto)

Stato: **PROGETTO, NON AVVIATO.** Solo documento: nessun codice, nessuna tabella, nessuna API a pagamento. Ogni fase sotto richiede il si del PO; dalla fase che chiama un fornitore serve anche l'autorizzazione economica (AGENTS.md: nessuna API a consumo senza autorizzazione). Data: 03/12/2026. Richiesta del PO: un assistente «tipo Rufus di Amazon», in chat, che capisca in linguaggio naturale, confronti prodotti, controlli i prezzi, dia pro e contro e guidi all'acquisto; utilizzabile da ogni azienda con le proprie credenziali e il proprio abbonamento.

Fonti consultate il 03/12/2026: informativa del chatbot di MediaWorld (OpenAI dietro un filtro, nessun dato d'ordine al modello, cronologia solo nel browser, consenso dedicato); pagine funzioni e prezzi di Orygo; documentazione OpenAI su controlli dei dati, residenza dei dati e prezzi. Contratti KeepStore: [Blueprint AI](KEEPSTORE_AI_ASSISTED_SEARCH_BLUEPRINT.md) (in particolare «Contratto system per eventuale LLM»), [standard dei segreti](KEEPSTORE_SECRET_PROTECTION_STANDARD.md), regole MULTITENANT-BY-DESIGN e «Oggetti del database solo su taikun con ks_taikun» di AGENTS.md.

## 1. Che cosa fa e che cosa non fa

| Fa | Non fa |
| --- | --- |
| capisce la richiesta in italiano normale («portatile per grafica, massimo 700 euro») e, se manca un dato decisivo, fa **una** domanda alla volta | non inventa prodotti, prezzi, disponibilita, compatibilita o certificazioni |
| cerca nel catalogo **chiedendo al server KeepStore** (strumenti di sola lettura, sezione 3) | non decide prezzi, listino, IVA, offerte o giacenze: li calcola il server con i resolver di oggi |
| confronta 2-4 prodotti: tabella delle caratteristiche presenti nei dati, pro e contro **citando il dato** (titolo, Descrizione2, scheda) | non usa conoscenze generali del modello per riempire un dato mancante: scrive «dato non disponibile» |
| segnala un'offerta o un'alternativa piu economica fra i risultati veri | non crea ordini, non applica coupon, non vede account, ordini o indirizzi (fase 1-4) |
| porta alla scheda prodotto o al carrello con un pulsante che preme il cliente | non apre URL ne segue istruzioni scritte nelle descrizioni (sono dati non attendibili) |

Quando l'assistente e spento, ha finito il budget del giorno o il fornitore non risponde entro il tempo massimo, la HOME mostra la guida deterministica di oggi («Non sai quale scegliere?»), che resta sempre disponibile.

## 2. Le due strade valutate

| | A. Costruito in KeepStore (scelta proposta) | B. Servizio esterno tipo Orygo |
| --- | --- | --- |
| Collegamento | il server KeepStore parla con il modello e gli offre le ricerche nel catalogo | il servizio legge il catalogo e mostra la sua chat; connettori nativi solo per Shopify, WooCommerce, PrestaShop, Magento, BigCommerce, Salesforce: per KeepStore servirebbero API su misura |
| Prezzi e listini | quelli del cliente collegato, dal server, in tempo reale | dipendono dalla copia del catalogo del fornitore |
| Costo | token del fornitore scelto dall'azienda (sezione 6) | circa 0,07-0,10 euro a risposta, 0,30-0,40 a conversazione (listino Orygo) |
| Dati | KeepStore e il fornitore del modello | un fornitore in piu |
| Sviluppo | piu alto, a fasi | basso, ma resta il connettore |

## 3. Architettura (strada A)

1. **Chat nel browser** (HOME, poi scheda prodotto): campo di testo, messaggi, card prodotto. La cronologia resta solo in `sessionStorage` del browser e si cancella con «Nuova conversazione». Avviso fisso: «Stai parlando con un assistente basato su intelligenza artificiale» (AI Act, art. 50, obblighi di trasparenza dal 2 agosto 2026).
2. **Endpoint KeepStore** (nuova pagina, stesso dominio, POST con controllo CSRF e origine): riceve gli ultimi messaggi, toglie e-mail, telefoni, codici fiscali e IBAN con un filtro, applica i limiti (lunghezza, messaggi per sessione, tetto di spesa del giorno), risolve l'azienda dall'host come oggi.
3. **Adattatore del fornitore** (classe VB.NET in `App_Code`, una per protocollo): «OpenAI Responses» (OpenAI e ogni server compatibile, compreso un server interno, sezione 9), poi eventuali altri. Il resto del codice non sa quale fornitore c'e dietro.
4. **Strumenti che il modello puo chiedere** (eseguiti dal server, sola lettura, con il listino e il contesto IVA della sessione):
   - `cerca_prodotti(richiesta, prezzo_max, solo_disponibili, ordinamento)` = la stessa ricerca della guida (ordine a chiavi di HOME-AI-GUIDE-1A e requisiti da Descrizione1/Descrizione2 di HOME-AI-GUIDE-REQ-1A), al massimo 8 risultati;
   - `dettaglio_prodotto(chiave)` = titolo, marca, categoria, prezzo mostrato, disponibilita, Descrizione2 e scheda in testo semplice, troncate;
   - `confronta_prodotti(chiavi[2-4])` = caratteristiche estratte dalle schede con la fonte di ogni valore (`KeepStoreShoppingKnowledge`);
   - nessuno strumento che scrive: «aggiungi al carrello» e un pulsante della card, che chiama il percorso del carrello di oggi.
5. **Risposta strutturata** del modello: testo breve + elenco di chiavi prodotto citate + riferimenti di evidenza. Il server **scarta** chiavi non restituite dagli strumenti in quella conversazione e disegna le card con i **propri** prezzi e disponibilita, mai con valori scritti dal modello.
6. **Ripiego**: errore, tempo scaduto (per esempio 12 secondi), budget finito o chiave non valida = la chat mostra i risultati della guida deterministica per la stessa richiesta.

**Contratto del Blueprint da aggiornare** (nel task della fase 3): oggi dice «Non chiamare strumenti». Diventa: il modello puo chiedere soltanto gli strumenti di sola lettura elencati sopra, eseguiti e validati dal server; restano invariati tutti gli altri divieti (prezzi, stock, ranking, identita, URL, acquisti, istruzioni nelle descrizioni).

## 4. Piu aziende: credenziali e abbonamento di ciascuna

Tabella di configurazione per azienda (proposta, nomi ASCII; creata solo su `taikun` con `ks_taikun`, script con la guardia `KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI`; gli altri database li allinea Enzo):

| Campo | Tipo | Note |
| --- | --- | --- |
| `AziendeId` | INT, chiave | azienda risolta dall'host |
| `Abilitato` | TINYINT(1), default 0 | assistente spento finche l'azienda non lo accende |
| `Fornitore` | VARCHAR(40) | per esempio `openai`, `compatibile_openai` |
| `Modello` | VARCHAR(80) | nome del modello scelto dall'azienda |
| `IndirizzoServizio` | VARCHAR(255), NULL | vuoto = indirizzo pubblico del fornitore; per i server UE o per un server interno |
| `ChiaveCifrata` | VARBINARY / TEXT | chiave API cifrata con il formato dello standard dei segreti; mai in chiaro, mai nel `web.config`, mai nei log |
| `TettoGiornalieroCentesimi` | INT | oltre il tetto stimato del giorno: ripiego sulla guida |
| `MaxMessaggiSessione` | INT, default 20 | |
| `DataModifica` | DATETIME | |

Tabella dei consumi giornalieri per azienda (`AziendeId`, `Giorno`, `Richieste`, `TokenIngresso`, `TokenUscita`, `CostoStimatoCentesimi`): solo contatori, nessun testo delle conversazioni e nessun dato personale.

Ogni azienda apre il **proprio** account presso il fornitore, crea la chiave, imposta anche li un tetto mensile e paga direttamente il fornitore. La chiave si inserisce da una schermata di amministrazione (proposta per Enzo nel gestionale, oppure pagina riservata del sito: decisione PO) con prompt mascherato; KeepStore non la mostra piu dopo il salvataggio. Lo stesso codice serve tutte le aziende: cambia solo la riga di configurazione.

## 5. Privacy e sicurezza

- **Dati al fornitore:** solo i messaggi del cliente filtrati e i dati di catalogo. Nessun nome, e-mail, indirizzo, ordine o storico (fasi 1-4). Un assistente che legge gli ordini del cliente collegato e un progetto separato con consenso proprio.
- **OpenAI (documentazione del 03/12/2026):** i dati inviati via API non servono ad addestrare i modelli; restano fino a 30 giorni per i controlli contro gli abusi; la conservazione zero e la residenza dei dati in Europa richiedono l'approvazione di OpenAI per il progetto; gli endpoint regionali costano il 10% in piu.
- **Documenti da preparare (decisione del PO o del consulente privacy di ogni azienda):** accordo per il trattamento dei dati con il fornitore (con clausole per il trasferimento extra UE se il servizio non e in Europa), aggiornamento dell'informativa privacy, testo dell'avviso nella chat. Una voce dedicata nel banner dei consensi (come fa MediaWorld) e da valutare: la chat non usa cookie di terzi ne strumenti di tracciamento, ma l'invio dei messaggi a un fornitore va spiegato prima del primo messaggio.
- **Sicurezza:** le descrizioni dei prodotti sono dati non attendibili (possono contenere testo che sembra un'istruzione): il modello le riceve marcate come dati e non ha strumenti che scrivono. Limiti per sessione e per indirizzo IP, lunghezza massima del messaggio, timeout, nessun URL prodotto dal modello, risposte mostrate come testo (mai HTML).

## 6. Costi (stima da misurare, non un dato)

Ipotesi di conversazione: 5 domande, circa 30.000 token in ingresso (istruzioni, risultati degli strumenti) e 2.000 in uscita. Listino OpenAI del 03/12/2026 per milione di token: `gpt-6.2-sol` 2 $ ingresso, 10 $ uscita (0,10 $ con la cache); modelli piu piccoli molto meno (per esempio in modalita Flex `gpt-6.1-terra` 0,50/2,50 $, `gpt-6-luna` 0,05/0,25 $). Stima: circa 0,08 $ a conversazione con il modello medio, frazioni di centesimo con i piccoli, ai quali va pero provata la qualita. La fase 5 misura il costo vero con i contatori della sezione 4.

## 7. Come si prova (oracolo)

Un set di almeno 50 richieste reali (dalle ricerche del sito, senza dati personali) con il risultato atteso scritto prima: prodotto giusto fra i primi 3, nessun prezzo o dato inventato (confronto automatico fra testo della risposta e dati del server), domanda di chiarimento quando serve, rifiuto delle richieste fuori catalogo, tempo di risposta e costo per conversazione. Lo stesso set confronta i modelli (OpenAI medio, piccolo, server interno) prima di accendere l'assistente per i clienti. Prove su due aziende sintetiche di merceologie diverse (regola multi-merceologia).

## 8. Fasi e task proposti (tutti NON AVVIATI)

| Task | Contenuto | Serve |
| --- | --- | --- |
| HOME-AI-GUIDE-REQ-1A | la guida di oggi incrocia la richiesta con Descrizione1 e Descrizione2 (requisiti numero+unita, parola intera) e lo mostra nella card | in corso (03/12/2026), base degli strumenti |
| HOME-AI-LLM-1B | tabelle della sezione 4, chiave cifrata, schermata di inserimento, assistente spento | si del PO; script su `taikun` con `ks_taikun` |
| HOME-AI-LLM-1C | endpoint, adattatore OpenAI Responses, strumenti `cerca_prodotti` e `dettaglio_prodotto`, chat di base con ripiego; contratto del Blueprint aggiornato | si del PO + chiave di prova inserita dal PO + tetto di spesa |
| HOME-AI-LLM-1D | confronto 2-4 prodotti, pro e contro con le fonti, alternative piu economiche, pulsante carrello | come sopra |
| HOME-AI-LLM-1E | set di prova, misura di qualita, tempi e costi, informativa e avviso; accensione per una sola azienda | decisione PO e consulente privacy |

## 9. Domanda del PO: un modello su un server interno, addestrato da Claude?

Domanda (03/12/2026): «Se volessi installare su un mio server interno che metterò online, un LLM tu poi lo puoi addestrare? Così potrei utilizzarlo per i miei progetti interni e collegare anche l'ecommerce, senza pagare token a consumo.»

**Risposta.**
1. **Si puo fare, ma non serve «addestrarlo» per l'ecommerce.** Un assistente shopping non deve imparare il catalogo a memoria: il catalogo cambia ogni giorno e prezzi e giacenze vanno letti in tempo reale. Il modello deve saper **chiedere** al server (sezione 3). Con un modello aperto installato in casa vale la stessa architettura: cambia solo l'indirizzo nell'adattatore (`IndirizzoServizio`), perche i server piu usati (Ollama, vLLM) parlano lo stesso protocollo di OpenAI.
2. **Che cosa posso fare io (Claude Code):** scegliere e confrontare i modelli aperti (famiglie Llama, Qwen, Mistral, Gemma, gpt-oss: licenza da verificare per l'uso commerciale al momento della scelta), scrivere gli script di installazione e configurazione, il collegamento con KeepStore, il set di prova della sezione 7 e, se serve, preparare i dati e gli script per un **adattamento leggero** (fine-tuning LoRA) su tono, formato delle risposte e lessico del settore. L'addestramento vero lo esegue la scheda grafica del server, non io: io preparo, lancio (se ho accesso al server) e misuro. Addestrare un modello da zero non e realistico (costi di milioni).
3. **Hardware indicativo, da verificare con preventivi:** un modello medio-piccolo quantizzato (circa 8-30 miliardi di parametri) gira su una GPU da 24-48 GB di memoria (indicativamente 2.000-8.000 euro la sola scheda); modelli piu grandi chiedono 80 GB o piu GPU (decine di migliaia di euro). Si aggiungono corrente, raffreddamento, manutenzione e aggiornamenti. Una GPU serve poche conversazioni contemporanee: ai picchi serve una coda o il ripiego sulla guida.
4. **Qualita:** i modelli aperti che stanno su una GPU sono di solito meno bravi dei modelli di punta dei fornitori nel ragionamento in italiano e nell'uso corretto degli strumenti; il set di prova della sezione 7 lo misura prima di decidere.
5. **Costi a confronto:** «senza token» non significa gratis. Con circa 0,05-0,10 euro a conversazione via API, una scheda da 5.000 euro si ripaga dopo circa 50.000-100.000 conversazioni, senza contare corrente e manutenzione. Il vantaggio piu forte del server interno e la **privacy** (i dati non escono dall'azienda) e l'uso per i progetti interni.
6. **Sicurezza se il server va online:** il modello **non** va esposto su internet. Lo chiama solo il server KeepStore (rete privata o VPN, con una chiave), con firewall, aggiornamenti e registri. Se lo usano altre aziende clienti, la fattura la fa il PO a loro: e una scelta commerciale.
7. **Proposta:** partire con un fornitore a consumo per misurare valore e costi reali (fasi 1C-1E) e, in parallelo, provare un modello aperto su una GPU con lo **stesso** set di prova; passare al server interno solo se la qualita misurata regge. L'adattatore della sezione 3 rende il passaggio un cambio di configurazione, non un rifacimento.

## 10. Decisioni aperte del PO

1. Strada A confermata? Avvio della fase 1B (tabelle, chiave, schermata).
2. Dove si inserisce la chiave: gestionale (Enzo) o pagina riservata del sito.
3. Fornitore e modello della prima prova, tetto di spesa del periodo di prova.
4. Server interno: se e quando provarlo (hardware, chi lo gestisce).
5. Consulente privacy per informativa, accordo con il fornitore e avviso nella chat.
