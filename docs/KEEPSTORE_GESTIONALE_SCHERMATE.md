# KEEPSTORE_GESTIONALE_SCHERMATE - maschere del gestionale e proposta di riorganizzazione (29/11/2026)

Inventario e prima proposta del task `KS-GOV-TEAM-1A`, letti in SOLA LETTURA dai repository privati del gestionale `KeepStoreAdmin/KeepStoreRepo` (master) e `KeepStoreAdmin/KeepStoreRepository2` (main), su mandato del PO (consultazione permanente, AGENTS.md). Nessuna scrittura sul gestionale ne sul database: la riorganizzazione delle schermate e una **proposta per il PO e per Enzo**, da decidere. Le tabelle sono ricavate dal codice con ricerche testuali (approssimate dove le maschere usano viste e routine) e il gestionale apre maschere anche in modo dinamico: «mai aperta» e un'analisi statica da confermare. Il PO ha chiesto (29/11/2026) una gestione meno dispersiva e piu intuitiva: le domande in fondo servono a scegliere la direzione.

## Inventario (Inventario del gestionale KeepStore (sola lettura) - 2026-11-29)

Fonti: `KeepStoreAdmin/KeepStoreRepo` (master, clone temporaneo depth 1 in %TEMP%, poi cancellato), `KeepStoreAdmin/KeepStoreRepository2` (main, solo elenco file via API) e la configurazione del menu letta in sola lettura dal LAB (`sysmenuroot`, `sysmenuitems`, nessun dato personale). Nessun segreto copiato. Le tabelle sono estratte da SELECT/INSERT/UPDATE e CALL nel codice (approssimate: molte maschere usano viste e routine). Legenda: **[W]** = scrive una tabella condivisa col sito.

## 0. Fatti generali
- KeepStoreRepo: 160 maschere (`KeepStore/Forms/<area>/frm*.vb`, 17 cartelle); ultimo commit 2026-11-24.
- KeepStoreRepository2: **ultimo commit 2025-08-12** (nessun commit negli ultimi 60 giorni). Copia vecchia dello stesso progetto (`KeepStore/KeepStore/Forms`, 154 maschere) piu Amazon/, Keepstore_FatturaElettronica/, KS/, KS_TEST/, ImpostazioniGriglie/, SvuotaDb/ e 38.7k file di icone. Non e la fonte attuale.
- `aziende_email_transport` e `carrello`: **nessun riferimento** nel gestionale (0 hit). Sono tabelle del sito che il gestionale non conosce.
- Nel repo c'e anche `MySqlSchemaAligner` (programma di Enzo che allinea gli schemi) e `AutoStoredProcedure/CreaStoreProcedure`.

## 1. Menu principale
- **Dove e definito**: `Forms/Principale/frmMain.vb` (titolo "Menu"; barra Janus `bBarMenu` a gruppi, ribbon `rbContainer` solo per la barra attivita). La barra NON e nel designer: la costruisce `Moduli/HelpMe.vb:1022` `CostruisciMenu`, che chiama le routine `MenuRoot` e `MenuItem` sulle tabelle **`sysmenuroot`** (gruppi) e **`sysmenuitems`** (Descrizione, NomeMaschera, Proprieta, Valore). Apertura: `frmMain.vb:335` `ApriForm`, che risolve la voce da `sysmenuitems` (`frmMain.vb:347`) e istanzia la maschera per nome.
- **Permessi per operatore**: tabella `profilioperatore_menubar` (stato -1 nascondi, 1 visualizza, 2 disabilitato), modificata da `frmPermessiOperatoriBase.vb:94-166`; controllo `IsUserEnabled` a `frmMain.vb:357`.
- **Com'e oggi (dal LAB, specchio di taikun)**: **20 gruppi, 99 voci, profondita 2** (gruppo > voce, nessun sottomenu). Voci per gruppo: Anagrafica 16, Utility 15, Contabilita 13, BannerWeb 9, Gestione Magazzini 7, Documenti 5, Gestione Agenti 5, Assistenza 4, Documenti-OneClick 3, Pagamenti Web 3, Policy di Accesso 3, Amazon 3, Offerte e Promo 2, Statistiche 2, Manutenzione 2, Ebay 2, Produzione 1, Contratti 1, Spedizioni 1, Uscita 1.
- **Duplicati e voci morte**:
  - `frmSettori2` e aperta da 6 voci (Settori, Categorie, Tipologie, Gruppi, Sotto Gruppi, Marche) con Proprieta/Valore NULL: la distinzione sta nel testo della voce (`ApriForm` cerca per `descrizione`), non in un parametro: fragile.
  - `frmListaUtenti2` aperta da 4 voci in 4 gruppi (Clienti e Fornitori, Lista Casse, Agenti, Operatori), con Proprieta=ProfiloUtenti.
  - `frmDocumenti2` aperta da "Documenti Ingresso" e "Documenti Uscita".
  - **Voci morte**: `frmChiusura` (voce "Uscita": gestita a mano in `ApriForm`) e `frmImpostazioniGriglia` (nel repo il file ha uno spazio nel nome, `frmImpostazioniGriglia .vb`) non risultano come maschere con quel nome.
  - Gruppi di una sola voce: Uscita, Produzione, Contratti, Spedizioni.
  - Gruppi di prodotti probabilmente dismessi: **Amazon** (3 voci; sul sito `export_amazon.aspx` e gia 410) ed Ebay (2).
  - Maschere mai istanziate (analisi statica, non in menu): `frmDocumento3`, `frmOfferta`, `frmNewSpeedSearch`, `frmCreaBuonoSconto`, `frmPAYPALCHECKOUT_IMPOSTAZIONI AZIENDA`.
  - 73 maschere non sono nel menu: in gran parte finestre figlie legittime (frmArticoli2, frmUtente, frmDocumento2...).

## 2. Inventario schermate per area
Formato: maschera "titolo" | tabelle principali | **[W]** scrive condivise col sito. Cartelle: `KeepStore/Forms/...`

### Anagrafiche
- frmListaUtenti2 "Gestione Utenti" (60k) | utenti, vutenti, utentitipo, city_registry | **[W] utenti** (i clienti web sono utenti).
- frmUtente "Utente" (39k) | accessi, utentitipo, city_registry (scheda; modificata il 2026-11-23).
- frmLoginUser "Pannello riabilitazione utenti web" | vlogin2, utenti | **[W] utenti**.
- frmAzienda "Dati Azienda" | `Select * from aziende` in griglia (`frmAzienda.vb:28`) | **aziende** (griglia modificabile).
- frmGestioneAggiornamentiAziende | aziende | **[W] aziende**. frmGestioneFoto "Gestione Immagini Web" | aziende. frmGestioneListini | articoli_listini, articoli_listini_descrizione, aziende, utenti | **[W] aziende, utenti** (listino per utente).
- frmListiniAbilitati "Listini Gestiti" | articoli_listini_descrizione.
- frmListaBanche2/frmBanca2 | banche. frmListaUM | unitadimisura. frmIva | iva.

### Articoli, listini, promozioni
- frmListaArticoli (19k) e **frmArticoli2 "Scheda Articolo" (140k)** | articoli, articoli_giacenze, articoli_listini, articoli_correlati, articoli_padcom, articoli_provvigioni, articoli_tagliecolori, categorie, colori | **[W] articoli** (e foto via FTP, `HelpMe.FtpFoto`).
- frmSettori2 (41k) Settori/Categorie/Tipologie/Gruppi/Sottogruppi/Marche | settori, categorie, tipologie, gruppi, marche, trmacro | tassonomia del catalogo web.
- frmTaglieColori | taglie, colori. frmDistinta / frmListaDistinta | articoli_distinta, articoli_padcom.
- frmListaOfferte "Gestione Offerte" (33k) + frmOfferta2 (36k) + frmPeriodoOfferte | offerte, offertadettaglio, voffertearticoli | promozioni del sito (la tabella si chiama `offerte`).
- frmBuoniSconto / frmBSconto (38k) | buoni_sconti, buoni_sconti_righe | buoni sconto condivisi col sito. frmCreaBuonoSconto (48k) pare una versione piu nuova non collegata.
- frmListaSpedizioniGratis / frmSpedizioneGratis (22k) | articoli, articoli_listini_descrizione, vettori_operazioni | **[W] articoli**.
- frmTagArticoli / frmTagArticoli_Dett | articoli_tag.
- frmExportArticoli "Esportazione Articoli" | articoli, varticolilistini | **[W] articoli**.

### Documenti e ordini
- frmDocumenti2 "Lista Documenti" (42k) | documenti, documentipie, documentirighe, configurazionereportdocumenti, inviadocumenti | **[W] documenti**.
- **frmDocumento2 "Documento" (459k, designer di 3.768 righe)** | documenti, documentipie, documentirighe, articoli, aziende, bancasella_ordini_pagati, controllaarrotondamento | **[W] documenti, documentipie, documentirighe**; `controllaArrotondamento` allinea il gestionale al totale web.
- frmDocumento3 (370k, "non ancora utilizzabile"): mai istanziata.
- frmDocRapido, frmDocumentoWizard + frmConfiguratoreT/R (OneClick) | documentirapidi, configuratore, configuratoredettaglio, documentiwizard.
- frmVenditaBanco (56k) | vvenditabancor. frmPrelevaDoc (documentirighe), frmImportRigheDoc, frmCambiaStati (**[W] documenti**, anche stati ordini Amazon), frmRecuperoDoc (**[W] documenti, documentipie**), frmListaDocInterrotti, frmAllineaContabilita, frmTracking, frmStampaListaDocumenti ("Lista Documenti XML"), frmParametriDoc (tipodocumenti, documentistati_contatori), frmContatori / frmContatoriAnno, frmCheckNumerazione, frmImpostazioniOrdiniEsterni (documenti, documentipie, documentirighe).
- Assistenza: frmSchedaIn (75k), frmListaInterventi, frmTipoBene, frmVarianti, frmTipoDocumentoInt, frmLiquidazioneCollaboratori, frmFirma | schedeinterventoin e simili.
- Produzione: frmListaProduzione, frmProduzione | produzione, articoli_distinta. Contratti: frmListaContratti, frmContratto | contratto.

### Magazzino
- frmRettificaInventario (articoli_giacenze, articoli_inventariati), frmManutenzioneArticoli (34k, **[W] articoli**), frmValoreMagazzino, frmArticoloHistory, frmArticoloInDoc, frmSerials / frmSeriali2, frmSpeedSearch / frmSpeedSearch2 / frmNewSpeedSearch (ricerca articolo), frmGeSpe "Gestione Spedizioni" (velencodocumenti, utenti).

### Pagamenti e vettori
- frmTipoPagamento2 "Tipi di Pagamento" | pagamentitipo, documenti | **[W] pagamentitipo**. frmModalitaPagamento | pagamentimodalita.
- frmVettori | vettori | **[W] vettori**. frmVettoriCosti | vettoricosti.
- Pagamenti Web: frmImpostazioniBancaSella (bancasella_impostazioni_azienda), frmBancaSella (log: bancasella_log), frmPayPalImpostazioni (32k, tabella paypal_checkout_account tramite `PayPalCheckoutRepository.vb`).

### E-commerce, web, export, feed
- **frmSettaggiExport "Settaggio Export Web" (lista) e frmSettaggiExportGest (31k)** | export, export_filtri, exportcampi, vexport_filtri, varticoli | **[W] export, exportcampi** (tabelle del feed del sito). La Gest si apre dalla lista (`frmSettaggiExport.vb:39,52`), non dal menu. Il gestionale non conosce `export_opzioni` ne le routine nuove del sito.
- frmCanaliSocial "Canali social" (29k, nuova) | aziende, social_buttons, social_buttons_rules | **[W] social_buttons**.
- BannerWeb: frmBanner + frmBannerV2 (banner, pubblicita, bannerv2, pubblicitav2), frmSlideShow (slideshows, slideshows_parts), frmPopup, frmSfondi, frmPartners (partners, aziende), frmBollini "Vetrina Interna" (bollini_vetrina, vetrinainterna), frmListaMailing / frmMailing (mailing, 33k).
- Mail: frmMailConfig / frmListaMailConfig | `mailconfig` (non `aziende_email_transport`), frmSendMail.
- Marketplace: frmArticoliAmazon, frmImpostazioniAmazon, frmFeedForzato (ks_amazon_*); frmArticoliEbay, frmEbayUtilities (ks_ebay_*).

### Configurazione e utilita
- frmPermessiOperatori / frmPermessiOperatoriBase / frmDuplicaProfilo (utentitipo, profilioperatore_menubar), frmImpostaColori (sysvisualizzazione), frmImpostazioniGriglia, frmGestioneStampe, frmBackup / frmRestore, frmUnlock.

### Contabilita (13 voci; tocca il sito solo in lettura di documenti*)
- frmListaScadenze, frmIncassiePagamenti (50k), frmPN, frmInsPn, frmPartitari, frmContabilizza (legge documenti, documentipie, documentirighe), frmCorrispettivi, frmSaldi, frmFineAnno, frmRigeneraScadenza, frmConti / frmConto, frmCausaliContabili, frmPagamento / frmPagamentoM, frmScontrini, frmWiz_Scadenza, frmCollegaScadenze.

### Agenti e statistiche
- frmProvvigioni, frmLiquidazioneAgenti, frmFatturatoAgenti, frmStatisticaAgenti, frmAgenteClienti, frmAgentiClientiArticoli; frmStatistica, frmListaZone / frmZona.

## 3. Problemi di usabilita (con prove)
1. **Maschere duplicate o morte**: frmDocumento2 (459k) e frmDocumento3 (370k, `frmDocumento3.designer.vb:4375` "non ancora utilizzabile", mai istanziata); frmOfferta mai usata (`frmListaOfferte.vb:421` apre solo frmOfferta2); frmNewSpeedSearch mai usata; frmCreaBuonoSconto mai istanziata; vecchia maschera PayPal `frmPAYPALCHECKOUT_IMPOSTAZIONI AZIENDA.vb:6`.
2. **Coppie quasi uguali**: frmBanner / frmBannerV2 (stesso titolo "Gestione Banner", `frmBannerV2.Designer.vb:1092`, `frmBanner.Designer.vb:1330`, entrambe in menu); frmSpeedSearch / frmSpeedSearch2 scelte a runtime in `frmDocumento2.vb:3990-3996`; frmPermessiOperatori e frmPermessiOperatoriBase (due voci in Policy di Accesso); frmPagamento / frmPagamentoM (entrambe "Registrazione", `frmPagamento.Designer.vb:611`, `frmPagamentoM.Designer.vb:459`); frmStatistica / frmStatisticaAgenti (stesso titolo "Statistica articoli", `Designer.vb:1264` e `1099`); frmSerials / frmSeriali2 (titolo "Seriali"); frmSettaggiExport / frmSettaggiExportGest; frmMailConfig + frmListaMailConfig + frmMailing + frmSendMail.
3. **Funzioni sparse**: (a) spedizioni: Vettori e Spedizioni Gratis in Anagrafica, costi dentro frmVettori, Gestione Spedizioni in un gruppo a parte, Tracking fuori menu. (b) pagamenti: Tipi di Pagamento (Anagrafica), Modalita (fuori menu), Banca Sella e PayPal (Pagamenti Web), Banche (Anagrafica). (c) prezzi e promozioni: Gestione Listini (Utility), Listini Gestiti (fuori menu), Offerte e Buoni Sconto (Offerte e Promo), Spedizioni Gratis (Anagrafica). (d) sito web: BannerWeb (9 voci) piu Canali Social, Tag Articoli, Accesso Utenti Web, Impostazioni Export e Gestione Mail in Utility, Esporta Articoli in Gestione Magazzini. (e) utenti: 4 voci in 4 gruppi per la stessa maschera.
4. **Flussi a piu finestre**: export feed = lista, poi Gest (`frmSettaggiExport.vb:39`); offerte = lista, periodo, offerta2; documento = lista, documento, ricerca articolo, scheda articolo (`frmArticoli2.vb:789`); utente web = lista utenti, frmUtente, poi frmLoginUser per riabilitare.
5. **Nomi poco chiari**: gruppo "Utility" con 15 voci eterogenee; "Documenti-OneClick" con "Wizard", "Impostazioni Configurazioni", "Gestione Configurazioni"; "Documenti Ingresso/Uscita"; "Lista Documenti XML"; refusi ("Gesione Articoli", "Bakup Dati", "Elenco Cofigurazione Email", "Permessi Opertatori Base"); file con spazio nel nome.
6. **Selezione fragile**: le voci si risolvono per testo (`frmMain.vb:347`, `descrizione='...'`): rinominare una voce rompe l'apertura.
7. **Maschere monolitiche**: frmDocumento2 459k, frmArticoli2 140k, frmSchedaIn 75k: ogni correzione tocca file enormi.
8. **Regole condivise in piu punti**: arrotondamento, numerazione e giacenze toccati nella maschera documento (`controllaArrotondamento`) oltre che in routine del database.

## 4. Commit degli ultimi 60 giorni (dal 2026-09-30)
**KeepStoreRepository2: nessuno** (ultimo 2025-08-12, "Aggiornamento e nuove implementazioni per CreaStoredProcedure").
**KeepStoreRepo: 20 commit.** Rilevanti per il sito:
- 2026-11-24 `1958a0f1` "#Commit dopo release 2026.11.23.1": **frmCanaliSocial.vb nuova** (scrive social_buttons e social_buttons_rules), **frmDocumento2.vb** (il rollback del documento esegue SQL salvato, operazione "sql").
- 2026-11-23 `c2962a3c` rilascio 2026.11.23.1: frmUtente.vb.
- 2026-11-14 `623ae588` rilascio 2026.11.14.1: HelpMe.vb.
- 2026-11-12 `cc18e460` e `563b8645`: **maschera account PayPal** (PayPalCheckoutRepository.vb, frmPayPalImpostazioni.vb, MSqlConnection.vb).
- 2026-11-11 `ffe59f7c` BugFix articoli (foto): frmArticoli2.vb, **frmDocumento2.vb**, HelpMe.vb; `6eea4c03` rilascio (script).
- 2026-11-08 `0e00f2a9` fix documenti e manutenzione articoli: **frmDocumento2.vb**, frmManutenzioneArticoli.vb.
- 2026-11-03 `5a7a0cc1`: **frmDocumento2.vb**.
- 2026-10-29 `2f7e5077`, 10-22 `606530ae`, 10-20 `44709fe0`, 10-15 `f4595642`: frmArticoli2.vb (articoli e foto; listini mancanti).
- 2026-10-20 `af434136`: classe FTP (upload foto).
- 2026-11-10 `cfe68253` (scadenze negative: frmIncassiePagamenti, frmListaScadenze; non tocca il sito), 10-15 `094b6084` e `b6967775`, 10-14 `c01e4102`, 10-02 `946580a1`: ricerca multicombo e lista articoli, rettifica inventario, contabilita.
- 2026-09-30 `8b33e921`: inizio del nuovo PayPal (frmMain, MSqlConnection).
Nessun commit tocca schema, routine o SQL versionati (AutoStoredProcedure e MySqlSchemaAligner invariati), ne le maschere export/feed, vettori, pagamentitipo o aziende_email_transport. Eventuali campi creati a mano sul DB non sono versionati: da chiedere a Enzo. Fonti: `gh api .../commits?since=2026-09-30`, file per commit via `commits/<sha>`.

## 5. Prima proposta di riorganizzazione
Principio: 8 aree con un hub ciascuno (lista in alto, dettaglio a schede), 8 gruppi di menu invece di 20, e voci che si aprono per **chiave tecnica stabile** (NomeMaschera piu Valore) e non per testo.
1. **Clienti e Fornitori**: una maschera Anagrafiche con filtro tipo (clienti, fornitori, agenti, operatori, casse); scheda con tab Dati / Indirizzi / Listino / Accesso web (assorbe frmLoginUser).
2. **Catalogo**: Articoli, tassonomia (Settori, Categorie, Marche, Tag) in un albero unico, Taglie e Colori, Distinta, Foto, Unita di misura; magazzino (rettifica, valore, storia) come tab.
3. **Prezzi e promozioni**: Listini + Listini gestiti, Offerte, Buoni sconto, Spedizione gratis in una maschera a schede con elenco "attive oggi".
4. **Vendite e documenti**: lista documenti unica con filtro ingresso/uscita/ordini web, Vendita al banco, Wizard e Documento rapido; Preleva, Recupera, Cambia stato come azioni della lista.
5. **Pagamenti e spedizioni**: tipi e modalita di pagamento, Banca Sella, PayPal, vettori e costi, spedizioni e tracking in un hub a tab.
6. **Sito web**: Banner (una sola versione), Slideshow, Popup, Sfondi, Partners, Vetrina interna, Canali social, Mailing, Mail, Export/feed in un hub "Sito".
7. **Contabilita**: lasciata com'e, solo riordinata.
8. **Azienda e sistema**: Dati azienda, Contatori, Parametri documenti, Permessi (base e avanzati unificati), Colori, Griglie, Backup/Restore, Aggiornamenti aziende.
Da eliminare previa conferma: frmDocumento3, frmOfferta, frmNewSpeedSearch, frmCreaBuonoSconto, vecchia maschera PayPal, voci morte (frmChiusura, frmImpostazioniGriglia), gruppi Amazon ed Ebay se dismessi.

### Domande per il PO
1. Amazon (3 voci) ed Ebay (2): ancora usati da qualche cliente o da togliere dal menu (il sito ha gia chiuso export_amazon)?
2. Le maschere mai istanziate (frmDocumento3 e le altre) si possono cancellare dal repository del gestionale? Decide Enzo?
3. Il nuovo menu a 8 gruppi va fatto nel gestionale (nuove righe di `sysmenuroot` e `sysmenuitems` per tutti i database) o resta un documento di indirizzo per Enzo?
4. Gli operatori usano Banner o BannerV2? Per vettori e pagamenti preferisci un hub unico a tab o due maschere vicine?
5. Quale area ha priorita per il sito: Sito web (export/feed, social, mail) o Pagamenti e spedizioni?
6. Il gestionale deve conoscere le tabelle nuove del sito (`export_opzioni`, `aziende_email_transport`, `carrello`) o restano solo da web?

## 6. Metodo per modificare le maschere del gestionale (decisione PO 14/12/2026)
Modello: maschera Canali social, [KeepStoreRepo#1](https://github.com/KeepStoreAdmin/KeepStoreRepo/pull/1). Scopo: lavorare sulle maschere senza danni al progetto principale di Enzo.
1. **Autorizzazione per maschera.** Il repository del gestionale resta in sola lettura; una maschera si modifica solo con il si del PO per quella maschera (o gruppo di maschere nominato), mai per estensione.
2. **Una maschera, un ramo, una PR.** Ramo `task/<NOME-TASK>` creato dall'ultimo `master`; PR verso `master` con descrizione completa (cosa cambia, prove, limiti). Mai commit o push su `master`, mai force push.
3. **Solo i file di quella maschera** (`.vb`, `.Designer.vb`, `.resx`). Classi comuni, menu (`frmMain`, `sysmenuitems`), riferimenti del progetto, altre maschere, schema e routine del database: solo con un si esplicito del PO per quella PR.
4. **Il merge lo fa Enzo.** Rivede la PR su GitHub, se vuole la prova in Visual Studio passando al ramo, poi preme Merge; la maschera entra nella sua prossima release. Se non la unisce, `master` resta com'era. Correzioni richieste da Enzo: nuovi commit sullo stesso ramo.
5. **Prove su una copia.** Clone e compilazione in `C:\Temp`, banco di prova sul database LAB con le tabelle ripristinate identiche; mai il database vero. Le copie si cancellano dopo il merge.
6. **Designer di Visual Studio.** Sul PC del PO c'e Visual Studio Community 2026 con Janus WinForms v4 4.0.52 (la versione del gestionale): compilare in Debug|Any CPU e aprire la maschera nel Designer; mai salvare dal Designer (segna la maschera modificata all'apertura e puo riscrivere `.Designer.vb`). L'IDE concede a Claude solo clic: il doppio clic iniziale lo fa il PO.
7. **Sovrapposizioni.** Prima di partire si chiede se Enzo sta lavorando sulla stessa maschera; in quel caso si parte dopo il suo lavoro. GitHub segnala comunque un conflitto prima del merge.
8. **Registro.** Ogni maschera ha la sua riga nel [registro](KEEPSTORE_TASK_REGISTER.md) con PR e stato del rilascio (merge di Enzo e release del gestionale).

## 7. Stile KeepStore delle maschere (decisione PO 14/12/2026)
Vale per ogni maschera nuova o restilizzata, sempre con il metodo della sezione 6 (si del PO per maschera). Tavole di riferimento (proposte, standard ed esempi Lista articoli e Modifica documento): tela privata del PO «Stile KeepStore per il gestionale». Il PO vuole uno stile originale e riconoscibile come KeepStore, mai copiato da Microsoft o da Windows 11. Chi usa il gestionale ha spesso piu di 40 anni e porta gli occhiali: niente bianco puro, niente colori accesi, testo scuro, ma senza ingrandimenti (testo a 15-16 px e righe da 38 px scartati: «sembra uno zoom»).
1. **Identita (stile C+ «Argento KeepStore»).** Argento spazzolato nella barra del titolo e nella barra dei pulsanti; intestazione con anello argentato e K rossa, titolo, sottotitolo e linea rossa sotto; titoli dei riquadri come targhette con due rivetti; triangolo rosso nell'angolo in alto a destra di ogni riquadro e del tasto principale; due barre oblique rosse (dalla K) nell'intestazione e nella barra di stato; tasti in rilievo con icona e scorciatoia (F2 Nuovo, F3 Modifica, Canc Elimina, F9 Esporta; la guida con Maiusc+F1, vedi punto 9); barra di stato in basso.
2. **Colori.** Fondi grigio perla (finestra `#DCDFE3`, riquadri `#E9EBEE`), campi avorio `#F7F7F4`, mai `#FFFFFF`; testo `#15181F`, etichette `#2B303B`, testo tenue al minimo `#5A6170`; rosso KeepStore tenue `#B5302A`; riga selezionata giallo tenue `#EFD674` con testo nero e barra rossa a sinistra (mai rosso o blu su giallo acceso). I «Colori Maschere» del gestionale (`frmImpostaColori`, tabella `sysvisualizzazione`: `coloreRGB`, `sfondogriglia`, `testogriglia` per azienda) danno solo una sfumatura all'argento e i colori delle righe alternate; rosso e giallo restano fissi. Righe consigliate: `#F1F1EE` e alternate `#E6E3D6`.
3. **Carattere.** Solo Segoe UI (oggi Tahoma e Verdana in almeno 12 grandezze). Titolo della maschera 14 pt grassetto; titolo del riquadro 9,75 pt grassetto; griglie e campi 9,75 pt; pulsanti 9,75 pt semigrassetto; etichette e intestazioni di colonna 9 pt semigrassetto; note, navigatore e barra di stato 9 pt. Mai sotto 9 pt.
4. **Altezze e spazi (scala 100 %).** Riga di griglia e intestazione di colonna 28 px; riga per filtrare 26 px («Scrivi per filtrare», corsivo); campo 26 px con l'etichetta 3 px sopra; fra campi 12 px in orizzontale e 8 in verticale; margine interno dei riquadri 12 px (18 sopra, per la targhetta); fra riquadri 20 px; intestazione 56 px (anello 38); barra dei pulsanti 52 px (tasti 38, icone 20); barra di stato 22 px.
5. **Griglie.** Numeri, importi e quantita allineati a destra; importi e totali con 2 decimali e il simbolo €; i decimali dei prezzi unitari restano quelli del calcolo del gestionale (da concordare con Enzo). Testo lungo tagliato con «…» e intero al passaggio del mouse. **Colonne ridimensionabili** (`AllowSize`) con il bordo fra due intestazioni visibile: una piccola maniglia «||» che, sotto il mouse, diventa una barra rossa con il puntatore a doppia freccia (richiesta del PO del 14/12/2026).
6. **Leggibilita.** Chi vede meno ingrandisce tutto il gestionale con la scala di Windows (125 %, 150 %): le maschere devono scalare insieme, senza sovrapposizioni. Si e No nelle griglie si riconoscono anche senza colori (spunta o casella vuota).
7. **Realizzazione.** WinForms con Janus 4.0.52 e disegno personalizzato dove serve, come Canali social; nel primo task si verifica come Janus permette di disegnare intestazioni e bordi delle colonne prima di promettere l'effetto. Prima applicazione: Canali social ([KeepStoreRepo#1](https://github.com/KeepStoreAdmin/KeepStoreRepo/pull/1)), con il si del PO.
8. **Navigazione e intuitivita (decisione PO 15/12/2026: «Sì, tutte»).** Modello: tavole «Migliorata · Lista articoli» e «Migliorato · Modifica documento». (a) **Percorso della maschera** nella barra del titolo («Documenti › Fatture immediate › N. 495»). Il «Vai a» con Ctrl+K e **escluso** (decisione PO 15/12/2026: mentre si inserisce una fattura non si passa a un'altra maschera, si perderebbero dati). (b) **Schede collegate** sotto l'intestazione (per esempio Articoli · Varianti · Listini · Giacenze · Movimenti; nel documento Testa e righe · Piede · Pagamenti · Spedizione · Storico), con la scheda attiva segnata in rosso. (c) **Ricerca** in alto (Ctrl+F) e **filtri attivi visibili** come etichette rimovibili («Settore: Telefonia ×») con «Azzera filtri»; filtri rapidi come pulsanti uniti; viste salvate e scelta delle colonne. (d) **Pannello dell'elemento selezionato** a destra della lista (per un articolo: foto, prezzo, costo, disponibili, impegnati, in arrivo, sul sito, in vetrina) con «Apri scheda» (Invio). (e) **Stato leggibile senza aprire**: disponibilita con pallino verde, arancio o rosso piu il numero; icone globo (sul sito) e stella (in vetrina); righe disattivate in grigio con l'etichetta «Disattivato»; riga sotto il mouse evidenziata in azzurro tenue. (f) **Documenti**: percorso dello stato in alto (Bozza, Registrata, Spedita, Pagata), avviso «Modifiche non salvate», riepilogo sempre visibile (imponibile, IVA, totale grande, pagamento con il suo stato), una riga di informazioni sotto il cliente (cliente dal, ultimo documento, fido libero), asterisco rosso sui campi obbligatori, azioni rapide (invia per e-mail, anteprima di stampa, duplica). (g) **Scorciatoie** scritte sui tasti e nella barra di stato (Invio apre, F3 modifica, Ctrl+F cerca; nel documento F5, F6, F10, F12). Le parti che sono funzioni nuove e non solo grafica (viste salvate, pannello con le giacenze, stato del documento, riga del cliente) si costruiscono maschera per maschera, ognuna con il si del PO e, per i dati, con Enzo.
9. **Guida e aiuto sui campi (richiesta PO 15/12/2026).** Modello: tavole «Standard · Guida e aiuto sui campi» ed «Esempio · Documento con la guida aperta». (a) **Icona della guida**, uguale in ogni maschera: anello argento con «?» rosso e la scritta «Guida», sempre in alto a destra dell'intestazione; si apre con un clic o con **Maiusc+F1**, mai con F1, che nel gestionale cerca nel campo (cliente, destinazione e altri: 9 usi misurati, frmDocumento2 righe 705 e 778). Apre un pannello a destra, che non copre i campi e si chiude con Esc: **A cosa serve** (1-2 righe), **Come si usa** (3-5 passi), **Campi principali**, tasti della maschera. (b) **Aiuto sul campo** solo sui campi importanti (obbligatori; quelli che cambiano prezzi, totali, magazzino o pagamenti; quelli non ovvi): una piccola «i» accanto all'etichetta. Il riquadro (nome, a cosa serve, come si usa, «Attenzione» solo se serve) compare col mouse sulla «i», con Maiusc+F1 dentro il campo oppure da solo entrando nel campo; la comparsa automatica e accesa per chi inizia e si spegne dal pannello della guida. Il campo attivo ha il bordo rosso. (c) **Testi** brevi, in italiano semplice, con verbi diretti («Scrivi», «Premi»); salvati come dati, modificabili senza ricompilare (dove salvarli si decide con Enzo); scritti maschera per maschera leggendo il codice reale del campo, mai inventati.
10. **Campi esistenti e codice collaudato (decisione PO 15/12/2026).** Si rispettano tutti i campi che esistono: nessuno tolto, rinominato o spostato nell'ordine di Tab, stessi tasti (F1 cerca nel campo, F5, F6, F10, F12 e gli altri della maschera). Il codice dei campi (eventi di tastiera, validazioni, calcoli, ricerche) contiene funzioni gia collaudate: il restyling cambia aspetto e disposizione, non la logica. Il codice si **ammoderna in modo graduale**, maschera per maschera quando la si rivede, mai con una riscrittura in blocco: prima si fissa il comportamento di oggi con prove (stessi dati, stessi risultati su totali, arrotondamenti, giacenze, numerazione), poi si ottimizza (codice duplicato in funzioni comuni, query parametrizzate, interfaccia che non si blocca durante letture lunghe, regole condivise col sito nel database), una PR per maschera con il merge di Enzo. Il cambio di piattaforma (oggi .NET Framework 4.8 e Janus 4.0.52) e un task a se, con il si del PO e di Enzo, non una conseguenza del restyling.
11. **Idee approvate (PO 15/12/2026, da costruire maschera per maschera, NON AVVIATE).** (a) Anteprima con la barra spaziatrice su una riga di un elenco, solo dove lo spazio non serve gia (nelle griglie con caselle di spunta lo spazio le spunta; `Keys.Space` e gia usato nei filtri di tastiera di 6 maschere di Contabilita). (b) Avvisi dal sito in tempo reale (ordini web da evadere, incassi PayPal, articoli finiti venduti online). (c) Numeri chiave in cima agli elenchi, che diventano filtri con un clic. (d) Controlli mentre si scrive (partita IVA, codice fiscale, IBAN, CAP) con la spunta verde. (e) «Fatto · Annulla» per 10 secondi al posto di «Sei sicuro?», solo per azioni reversibili e mai fiscali. (f) Viste personali salvate per utente. (g) Storico della scheda (chi ha cambiato cosa e quando; serve un registro nel database, con Enzo). (h) Assistente intelligente (ricerca in italiano normale, descrizioni degli articoli da rivedere): costo e privacy dei dati dei clienti da decidere col PO. **Regola per tutte:** nessuna funzione cambia maschera, apre finestre che bloccano o prende il cursore mentre l'utente inserisce dati; gli avvisi restano discreti e si aprono solo quando l'utente li sceglie.
