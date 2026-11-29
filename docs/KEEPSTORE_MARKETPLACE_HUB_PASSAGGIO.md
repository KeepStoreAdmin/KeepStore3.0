# Passaggio al progetto KeepStore Marketplace Hub (Amazon, eBay e marketplace)

Scritto da Claude Code (esecutore del sito KeepStore 3.0) il 29/11/2026, su richiesta del PO, per ChatGPT coordinatore del progetto **KeepStore Marketplace Hub** (`C:\KeepStoreMarketplaceHub`, `MANUALE_PROGETTO.md` e `MASTERPLAN.md`). Repository del sito: [KeepStoreAdmin/KeepStore3.0](https://github.com/KeepStoreAdmin/KeepStore3.0), ramo `frontend-rebuild` (pubblico: niente segreti ne dati personali).

## 1. Testo da incollare nel progetto Marketplace Hub

> Ciao ChatGPT. Sono il PO. Decisione del 29/11/2026: **Amazon, eBay e gli altri marketplace passano interamente al progetto Marketplace Hub.** Il progetto del sito KeepStore 3.0 (Claude Code) non tocca piu Amazon ed eBay: la **rimozione delle parti Amazon/eBay** dal sito e dal gestionale e le **nuove schermate** (Vendite multicanale) le progetti tu in questo progetto, con i tuoi task (U02, U03, X03, X04, E01-E05), con il flusso del repository proprietario e chiedendomi conferma prima di ogni ritiro.
>
> Claude Code mi ha preparato il quadro di cio che esiste gia nel sito e nel gestionale: leggi `docs/KEEPSTORE_MARKETPLACE_HUB_PASSAGGIO.md` nel repository `KeepStoreAdmin/KeepStore3.0` (ramo `frontend-rebuild`), che rimanda ai documenti di dettaglio. In sintesi:
> 1. **FEED comparatori (restano nel sito, non sono marketplace):** motore nuovo `feed.aspx` con file pronto, tabelle `export_opzioni`, `export_colonne`, `export_stato`, maschere del gestionale descritte per Enzo, tre feed di esempio, feed Google conforme. Tutto SOURCE, non ancora pubblicato. I vecchi `export.aspx` ed `export_csv.aspx` li ritira il progetto del sito (sostituiti da `feed.aspx`). Il tuo task X03 (riuso FEED) deve partire da questo contratto: prezzo = quello del sito per un visitatore anonimo per 1 pezzo; il calcolo dei comparatori e distinto dall'ATP del Hub.
> 2. **Amazon ed eBay oggi nel sito:** `export_amazon.aspx` e gia chiusa (410, PR 687); `amazon.aspx` ed `ebay.aspx` sono generatori storici senza link in ingresso; `import_amazon.asp.vb` e un residuo non compilato. **Non li tocca piu il progetto del sito: sono tuoi** (ritiro con ponte 410, dopo la verifica dei chiamanti e il si del PO).
> 3. **Amazon ed eBay nel gestionale** (`KeepStoreAdmin/KeepStoreRepo`): maschere `frmArticoliAmazon`, `frmImpostazioniAmazon`, `frmFeedForzato` (tabelle `ks_amazon_*`), `frmArticoliEbay`, `frmEbayUtilities` (tabelle `ks_ebay_*`); nel menu del database (`sysmenuroot` / `sysmenuitems`, permessi `profilioperatore_menubar`) i gruppi Amazon (3 voci) ed Ebay (2). Il menu si costruisce da `HelpMe.vb` e si apre da `frmMain.vb`: un ingresso si toglie dal database, non dal codice.
> 4. **Regole del sito da rispettare:** un solo schema per tutti i database (le modifiche si applicano solo su `taikun`, poi il programma di allineamento di Enzo aggiorna gli altri); la logica di business sta nel database; multi-azienda; nessun segreto nel repository; i token dei marketplace vanno custoditi come quelli del sito (nucleo `App_Code/KeepStoreDpapiSecretDeposit.vb`, un dominio per scopo); il gestionale si legge, non si scrive, senza un mandato del PO.
>
> Registra nel tuo MASTERPLAN chi fa cosa e dimmi se ti serve altro dal progetto del sito.

## 2. Cosa ha fatto il progetto del sito sui FEED (task chiusi, SOURCE, non pubblicati)

| Task | PR | SHA | Cosa | Dove leggere |
| --- | --- | --- | --- | --- |
| KS-H04-FEED-DESIGN-1A | (documenti) | - | audit dei feed comparatori e programma dei task 0-8: feed gratuiti, nessun comparatore nel codice, file pronto, XML, https, Amazon fuori dal programma | [KEEPSTORE_FEED_COMPARATORI_AUDIT_2026_11_25](KEEPSTORE_FEED_COMPARATORI_AUDIT_2026_11_25.md) |
| EXPORT-SQL-PARAMS-1A | [#684](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/684) | b3745654 | `export.aspx` con parametri SQL (chiusa un'iniezione) | Masterplan |
| EXPORT-AMAZON-CLOSE-1A | [#687](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/687) | b5efd182 | `export_amazon.aspx` risponde 410 | Masterplan |
| EXPORT-FEED-REPAIR-1A | [#691](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/691) | 776bcc1c | vecchi indirizzi dei feed completi e corretti (in attesa del motore nuovo) | Masterplan |
| EXPORT-FEED-DB-1A | [#693](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/693) | df803b88 | tabelle `export_opzioni`, `export_colonne`, `export_stato`, codice del link | [EXPORT_FEED_DB_TABLES](EXPORT_FEED_DB_TABLES.md), [EXPORT_FEED_DB_SCRIPTS](EXPORT_FEED_DB_SCRIPTS.md) |
| EXPORT-FEED-ENGINE-1A | [#694](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/694) | 00a93c3a | motore `feed.aspx` (`App_Code/KeepStoreFeedService.vb`), file pronto, un solo lavoratore, codici d'errore | [EXPORT_FEED_ENGINE](EXPORT_FEED_ENGINE.md) |
| EXPORT-FEED-GESTIONALE-1A | [#695](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/695) | 4cc000b1 | routine per il gestionale, anteprima, impronta | [EXPORT_FEED_GESTIONALE_ENZO](EXPORT_FEED_GESTIONALE_ENZO.md) |
| EXPORT-FEED-ENZO-GUIDE-1A | [#696](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/696) | 790b5640 | guida passo passo per Enzo (il gestionale passa `Select *` alle routine per posizione: mai colonne aggiunte a `export`) | [EXPORT_FEED_GESTIONALE_ENZO](EXPORT_FEED_GESTIONALE_ENZO.md) |
| FEED-EXAMPLES-1A | [#697](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/697) | 01d0d8fd | tre feed di esempio come dati (Google Merchant, Trovaprezzi 7Pixel, idealo), disabilitati | [EXPORT_FEED_ESEMPI](EXPORT_FEED_ESEMPI.md) |
| GOOGLE-MERCHANT-CENTER-FEED-1A | [#698](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/698) | 3c9ec7cc | feed Google conforme alle regole pubblicate, quattro campi nuovi del motore | [EXPORT_FEED_ESEMPI](EXPORT_FEED_ESEMPI.md) |
| FEED-TITLES-1B | [#699](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/699) | 13a48040 | titoli del feed Google ricomposti | Masterplan |

Stato di ogni task: [KEEPSTORE_TASK_REGISTER](KEEPSTORE_TASK_REGISTER.md) (registro unico). Dettaglio: voce del task nel [Masterplan](KEEPSTORE_MASTERPLAN_OPERATIVO.md). **Nulla e pubblicato sul server** (CONSEGNA SERVER SOSPESA); per andare in linea servono le migrazioni su `taikun`, il programma di Enzo e il passaggio dei comparatori ai nuovi link `feed.aspx?c=<codice>`.

## 3. Amazon ed eBay oggi: cosa esiste e chi lo fa

| Dove | Elemento | Stato oggi | Chi lo ritira |
| --- | --- | --- | --- |
| Sito | `export_amazon.aspx` | 410 (PR 687) | Hub (ritiro definitivo del ponte quando nessuno lo chiama) |
| Sito | `amazon.aspx` (generatore feed Amazon, circa 680 righe) | nessun link in ingresso | Hub |
| Sito | `ebay.aspx` (generatore feed eBay, circa 1.080 righe) | nessun link in ingresso | Hub |
| Sito | `import_amazon.asp.vb` | residuo non compilato | Hub |
| Gestionale | `frmArticoliAmazon`, `frmImpostazioniAmazon`, `frmFeedForzato` (tabelle `ks_amazon_*`) | in menu, gruppo Amazon (3 voci) | Hub (con Enzo) |
| Gestionale | `frmArticoliEbay`, `frmEbayUtilities` (tabelle `ks_ebay_*`) | in menu, gruppo Ebay (2 voci) | Hub (con Enzo) |
| Gestionale | `frmCambiaStati` (cambia anche stati di ordini Amazon) | in uso per i documenti | Hub da valutare (non togliere: serve ai documenti) |

Inventari completi (sola lettura, 29/11/2026): sito [KEEPSTORE_PAGINE_ASPX_INVENTARIO](KEEPSTORE_PAGINE_ASPX_INVENTARIO.md), gestionale [KEEPSTORE_GESTIONALE_SCHERMATE](KEEPSTORE_GESTIONALE_SCHERMATE.md) (160 maschere, menu, duplicati, prima proposta per aree). Il progetto del sito NON elimina le pagine e le maschere di questa tabella.

## 4. Cosa resta al progetto del sito

- Il motore dei FEED comparatori e le sue tabelle (il Hub li riusa con il task X03, senza duplicarli).
- Il ritiro dei vecchi `export.aspx` ed `export_csv.aspx` e delle pagine senza link non legate ai marketplace (task `LEGACY-PAGES-CLEANUP-1A`, deciso dal PO il 29/11/2026).
- Le regole di base: [AGENTS.md](../AGENTS.md) (flusso a sei passaggi con ChatGPT e revisore Opus prima del codice), [team e flusso](KEEPSTORE_TEAM_E_FLUSSO.md), [ripresa da GitHub](KEEPSTORE_RIPRESA_DA_GITHUB.md), [standard dei segreti](KEEPSTORE_SECRET_PROTECTION_STANDARD.md).

## 5. Come coordinarsi

- Un solo esecutore per copia di lavoro e ramo: se un task del Hub deve cambiare file del sito, lo dichiara e lo esegue Claude Code nel repository del sito, con la catena di revisione del sito; le schermate nuove del Hub stanno nel suo progetto.
- Prima di togliere una pagina o una maschera: chiamanti verificati (anche menu del database, callback esterni, link salvati dei clienti), ponte 410/301, prova e si del PO (stessa regola nei due progetti).
- Domande aperte per il PO (dal nostro inventario): i gruppi Amazon ed Ebay del gestionale sono ancora usati da qualche cliente? Le tabelle `ks_amazon_*` / `ks_ebay_*` contengono dati da conservare?
