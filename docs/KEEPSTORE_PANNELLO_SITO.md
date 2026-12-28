# Pannello del sito nel gestionale: lista delle impostazioni e passi

Richiesta del PO del 25/12/2026: l'ecommerce non ha un suo pannello, quindi **ogni impostazione, opzione, colore e personalizzazione si gestisce dal gestionale**, in un'area unica. Questo documento è la lista di riferimento (codice del sito `72453a82`, gestionale `f1bce65`). Lo stato dei passi sta solo nel [registro](KEEPSTORE_TASK_REGISTER.md).

**Regole.** (1) Una scelta commerciale o grafica sta nel database, per azienda, e si cambia dal pannello. (2) Restano sul server password, chiavi, sicurezza, percorsi, prestazioni e diagnosi. (3) Prima le tabelle che ci sono: `aziende_ecommerce` per le impostazioni nuove, `aziende` per quelle che ha già. (4) Una schermata che esiste non si rifà: il pannello la apre, con i permessi di sempre. (5) Il pannello mostra solo ciò che funziona davvero.

> **25/12/2026, passo Prezzi e accesso:** mappa delle 107 colonne di `aziende`, regole dei prezzi (visibili subito o dopo l'accesso, listino e IVA per visitatore, privato e azienda), funzioni nuove e ordine del lavoro in [SITE-CONTROL-PANEL-2A](decisioni/SITE-CONTROL-PANEL-2A.md) (regole approvate dal PO il 25/12/2026, maschera ancora da approvare). Prevale sulla riga «Listino dei visitatori» della sezione 3.

## 1. Il colore del negozio

Il sito sceglie in quest'ordine: colore salvato dal gestionale (`aziende_ecommerce.ColoreAccento`), voce `KeepStore.Theme.AccentColor` di `appSettings.config`, foglio `tenant-accent.css`. Si salva un colore solo: tonalità più scura, testo sui pulsanti e collegamenti li ricava il foglio. Prezzi, offerte ed errori restano rossi. Il cambio si vede in circa 2 minuti, senza copiare file e senza riavvii. Script: [PANNELLO_SITO_DB_SCRIPTS](PANNELLO_SITO_DB_SCRIPTS.md).

## 2. Già nel gestionale, sparse in più menu: il pannello le apre

| Area | Schermate |
| --- | --- |
| Aspetto e pagina iniziale | Banner del sito, SlideShow, Settori, Articoli (spunta Vetrina) |
| Catalogo | Offerte, Taglie e Colori, Gestione Listini |
| Carrello e spedizioni | Vettori, Spedizioni Gratis, Buoni Sconto |
| Pagamenti | Tipi di Pagamenti, Impostazioni PayPal, Impostazioni Banca Sella |
| Contatti e messaggi | Canali Social, MailingList |
| Pubblicità | Impostazioni Export (cataloghi Google, Meta, comparatori) |
| Clienti | Accesso Utenti Web, Vetrina Interna |

## 3. Da portare nel pannello

| Passo | Impostazione | Dove sta oggi |
| --- | --- | --- |
| 1 | Colore del negozio | server; dal 25/12 anche database |
| 1 | L'azienda ha il sito (sì/no) | `aziende_ecommerce.EcommerceAbilitato`, solo con uno script |
| 2 | Pixel Meta: codice, acceso o spento, invio dal server | codice in `aziende`, interruttori sul server |
| 2 | Pixel TikTok: codice, acceso o spento | `aziende_tiktok_pixel`, interruttore sul server |
| 2 | Google: codice Merchant, badge, sondaggio | codice in `aziende`, interruttori sul server |
| 3 | Logo, icona del browser, telefono, e-mail del sito e di assistenza | `aziende` (griglia con nomi tecnici), e-mail di assistenza sul server |
| 3 | Disponibilità a parole o numeri, soglia «Pochi pezzi», articoli per pagina, taglie e colori accesi | `aziende`: DispoTipo, DispoMinima, RigheArticoli, TC. La soglia **non** è la scorta minima dell'articolo, che serve solo al riordino ([passo 3](decisioni/SITE-CONTROL-PANEL-3A.md)) |
| 3 | Listino dei visitatori e dei nuovi iscritti, prezzi con o senza IVA, magazzino, chi può ordinare | `aziende`: ListinoDefault, ListinoUser, IvaTipo, MagazzinoDefault, CanOrder |
| 3 | Campo buono sconto nel carrello, condizioni di vendita, scadenza password | `aziende` |
| 3 | Tempi di «In arrivo» (7 o 14 giorni), giorni di consegna del sondaggio Google (5) | scritti nel programma |
| 4 | Pagina iniziale: sezioni accese, ordine, titoli, numero di prodotti, giorni per «novità» (90) | scritti nel programma |
| 5 | Barra in alto, piede, Chi siamo, Domande frequenti, Privacy | scritti nel programma |
| 6 | E-mail automatiche: casella, password, verifica, prova e stato | `aziende_email_transport`; pagina «E-mail» fatta (`GESTIONALE-EMAIL-PANNELLO-1A`, `master` `0e31f8c`), sito e gestionale da pubblicare; [progetto con bozza](decisioni/SITE-EMAIL-PANEL-1A.md) |
| 6 | Recensioni: attesa per 1 e 2 stelle e schermata per approvarle | interruttore sul server, nessuna schermata |

## 4. Campi che oggi si compilano ma sul sito non fanno nulla

Le nove colonne `Vetrina*` di `aziende` (caricate e mai usate), Popup, Sfondi, `facebookLink`, `ks_fb_pixel`. Partners, `logo_footer`, `copyright`, statistiche e sigilli valgono solo per le pagine coupon, in STANDBY. Non entrano nel pannello: o si collegano al sito con un task proprio, o si tolgono.

## 5. Restano sul server

Password e chiavi (posta, PayPal, Banca Sella, Meta, IndexNow), protezioni e limite dei tentativi, «resta collegato», compressione, cache, mappa del sito, registri e diagnosi, percorsi del tema, Vendite Multicanale, data di validità del consenso Meta.

## 6. Schermata

Fatta il 26/12/2026 (`GESTIONALE-PANNELLO-SITO-1A`, `KeepStoreRepo` `master` `3c34720`, non rilasciata): BannerWeb › Pannello del sito. Contiene le scelte dei passi «Prezzi e accesso», colore e codici Meta e Google; apre Banner, Settori, Canali social e Impostazioni Export con i permessi di sempre. «Gestione Listini» non è collegata: il suo salvataggio cancella prezzi di tutte le aziende. Se l'azienda non ha ancora una riga la schermata chiede se ha il sito, senza un valore già scelto; si scrivono solo i campi cambiati. Decisione: [GESTIONALE-PANNELLO-SITO-1A](decisioni/GESTIONALE-PANNELLO-SITO-1A.md). Non ancora nel pannello: le altre righe della sezione 3. Dal 28/12/2026 c'è anche la pagina «Catalogo» (`74da725`, non rilasciata): disponibilità a parole o numeri e soglia «Pochi pezzi». Proposta: pagina «Clienti», [SITE-CONTROL-PANEL-3A](decisioni/SITE-CONTROL-PANEL-3A.md).

## 7. Trovati durante il censimento, a parte

- **Contrasto:** con un colore medio (per esempio `#3498DB`) il foglio mette testo bianco con contrasto circa 3,1:1, sotto 4,5:1. Soglia in `tenant-accent.css`.
- **Vettore «tutto gratis»:** -1 per l'azienda 1 e -2 per tutte le altre, scritto in `CartShippingRules.vb`.
