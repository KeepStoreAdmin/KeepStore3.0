# Pannello del sito: mappa dei campi e regole dei prezzi (proposta)

Task `SITE-CONTROL-PANEL-2A`, richiesta del PO del 25/12/2026. **Stato: PROPOSTA, in attesa del sì del PO; nessun codice, database o maschera modificato.** Base letta: sito `21a3efda`, gestionale `f1bce65`, schema del LAB. La lista delle impostazioni resta in [KEEPSTORE_PANNELLO_SITO](../KEEPSTORE_PANNELLO_SITO.md).

## 1. Le 107 colonne di `aziende`: chi le usa e dove vanno

| Gruppo | Colonne | Decisione |
| --- | --- | --- |
| Prezzi e accesso, usate solo dal sito | `ListinoDefault`, `ListinoUser`, `IvaTipo`, `CanOrder`, `MagazzinoDefault` | si gestiscono nel pannello, valore nuovo in `aziende_ecommerce` |
| Catalogo e carrello, solo sito | `DispoTipo`, `DispoMinima`, `RigheArticoli`, `AbilitaBuoniScontiCarrello`, `ScadenzaPassword` | come sopra, passo 3 |
| Misure e pubblicità, solo sito | `facebook_pixel_id`, `google_merchant_id` | come sopra, passo 2 |
| Aspetto e testi del sito | `Icona_web`, `Css`, `Condizioni_vendita`, `Descrizione` | pannello, passo 3 |
| Usate da sito e gestionale | `TC`, `TCInFattura`, `Listini`, `Logo`, `LogoWeb`, `Distinta`, `Decimali`, `URL1`, `URL2`, `Path`, `Ftp*`, `Smtp` e accessi, `Condizioni_privacy`, `PreviewArticolo` | **restano in `aziende`**; il pannello può mostrarle, non spostarle |
| Dati dell'azienda e fatturazione | ragione sociale, indirizzi, `Sl_*`, `Piva`, `Iban`, `NomeBanca`, `SwiftCode`, `email_pec`, `codice_sdi`, `FE_*`, `AutoContabilizza`, `OrdinamentoRigheDoc` | restano in Dati Azienda |
| Caricate dal sito ma senza effetto | nove `Vetrina*` | non si spostano |
| Mai lette da nessuno dei due | `Organization`, `OrganizationPangora`, `EventPangora`, `AccountPaypal`, `facebookLink`, `SL_Telefono`, `SL_Email`, `Annotazione1-4`, `FE_RagioneSocialeTrasmittente` | non si spostano |
| Coupon e Groupon, in STANDBY | `Coupon`, `Groupon`, `descrizione_servizio_coupon`, `Copyright`, `logo_*`, `link_logo_*`, `statistiche_visite`, `AccountIwBank` | non si toccano |

Per cliente esistono già `utenti.Listino`, `utenti.IvaTipo`, `utenti.CanOrder`, `utenti.Abilitato`, `utenti.MagazziniID`, `login.AbilitaListino` (scarico dei listini): si cambiano nella scheda cliente del gestionale. I nomi dei listini stanno in `articoli_listini_descrizione`.

## 2. Perché non si aggiungono né si tolgono colonne in `aziende`

Dati Azienda legge `select * from aziende` e salva con `Modaziende` passando i valori **per posizione** (`HelpMe.vb`, `AggiornaDati`; 107 colonne, 107 parametri più uno di ritorno). Una colonna in più o in meno, senza rigenerare la routine, sposta i valori: salvataggio fallito oppure riga sbagliata. Lo stesso vale per i siti non ancora aggiornati, che leggono quelle colonne per nome. Quindi:

1. **Colonne nuove in `aziende_ecommerce`** (tabella che nessuna routine del gestionale scrive), tutte NULL: NULL = vale il campo di `aziende`. Lo script copia i valori di oggi: il giorno dopo il sito mostra gli stessi prezzi.
2. **Il pannello diventa l'unico posto dove si cambiano.** In Dati Azienda le colonne del sito si nascondono dalla griglia: nascondere non rompe il salvataggio, e nessuno cambia per sbaglio il valore vecchio.
3. **Le colonne vecchie si tolgono solo alla fine**, quando ogni sito e ogni gestionale è aggiornato, rigenerando `Newaziende` e `Modaziende`. Non è urgente e può non servire mai.

## 3. Regole dei prezzi

| Impostazione | Colonna proposta in `aziende_ecommerce` | Valori |
| --- | --- | --- |
| I prezzi si vedono | `PrezziSoloDopoAccesso` | 0 subito a tutti, 1 solo dopo l'accesso |
| Scritta al posto del prezzo | `TestoPrezziNascosti` | testo breve, vuoto = «Registrati o accedi per vedere i prezzi» |
| Si può registrare | `RegistrazioneSoloAziende` | 0 chiunque, 1 solo aziende con partita IVA |
| Listino del visitatore | `ListinoVisitatore` | numero del listino |
| Listino dei nuovi iscritti | `ListinoNuovoPrivato`, `ListinoNuovaAzienda` | numero del listino |
| IVA nei prezzi | `IvaVisitatore`, `IvaNuovoPrivato`, `IvaNuovaAzienda` | 1 esclusa, 2 inclusa (come `IvaTipo`) |
| Può ordinare | `OrdinaNuovoPrivato`, `OrdinaNuovaAzienda` | 1 subito, 0 dopo l'approvazione |

- **Alla registrazione** il sito scrive nell'anagrafica del cliente listino, IVA e permesso di ordinare, scelti in base al tipo di iscritto che il modulo chiede già (Privato, Azienda, Pubblica Amministrazione). Da lì in poi comanda la scheda del cliente.
- **I clienti già iscritti non cambiano**: listino e IVA sono scritti nella loro scheda. Sul LAB i clienti abilitati dell'azienda 1 sono 3.438 con IVA esclusa e 4.478 con IVA inclusa. Un cambio in blocco è un'azione a parte, con elenco, conteggio e conferma.
- **Oggi registrarsi non cambia i prezzi**: visitatore e nuovo iscritto hanno lo stesso listino in entrambe le aziende del LAB.
- **Listini rivenditore (5-9)**: su 1.715 articoli attivi e disponibili costano meno del Pubblico nell'89-90% dei casi e uguale nel resto, quindi sono adatti alle nuove aziende. «Pubblico Registrato» (2) costa meno solo nel 26%.
- **Il permesso di ordinare va controllato anche dal server** nel checkout e alla creazione dell'ordine, non solo nel carrello.

### Con i prezzi solo dopo l'accesso

Il blocco si fa sul server, in un punto unico del contesto dei prezzi, e il prezzo non esce dalla pagina in nessuna forma (nemmeno nel codice sorgente). Superfici: pagina iniziale, catalogo, scheda, confronto, ricerca con suggerimenti, guida acquisti, visti di recente, carrello e risposte JSON, spedizione gratuita nella testata, stampa e scarico dei listini, vetrina interna, dati per i motori di ricerca, pixel, cataloghi.

| Punto | Regola proposta |
| --- | --- |
| Pulsante «Acquista» del visitatore | diventa «Accedi o registrati»; il carrello del visitatore è chiuso anche sul server |
| Sconti, barrati, conto alla rovescia, offerte a quantità | nascosti |
| Filtro e ordinamento per prezzo | tolti al visitatore, ignorati se scritti nell'indirizzo |
| Cataloghi per Google, Meta e comparatori | fermi, con avviso nel pannello |
| Dati per i motori di ricerca | articolo sì, prezzo no |
| Vetrina interna | solo con la sua chiave |

**Prova decisiva:** opzione accesa sul LAB, poi ricerca del prezzo noto di un articolo in tutte le risposte date a un visitatore: zero risultati.

## 4. Maschere del gestionale

- **Si aprono dal pannello, sono complete:** Banner del sito, Settori, Canali Social, Vettori, Spedizioni Gratis, Tipi di Pagamenti, PayPal, Banca Sella, Offerte, Taglie e Colori, Impostazioni Export, Vetrina Interna, SlideShow, Clienti e Fornitori.
- **Prima si correggono, poi si aprono:** Gestione Listini (togliere un listino cancella i prezzi di tutte le aziende del database), Accesso Utenti Web (da rifare).
- **Restano fuori:** Banner vecchio, Popup, Sfondi, Partners (il sito nuovo non li usa), Imposta Colori (colori del gestionale), Amazon ed eBay (marketplace, non sito).
- **Mancano del tutto:** elenco dei nuovi iscritti da approvare, cambio di listino in blocco, recensioni da approvare, impostazioni dei prezzi.
- Il pannello apre le altre schermate solo con `ApriForm`, che controlla i permessi dell'operatore.

## 5. Funzioni nuove proposte

| Funzione | A che serve | Quando |
| --- | --- | --- |
| Listino, IVA e ordini diversi per privato e azienda | un sito solo serve B2C e B2B | con i prezzi |
| Situazione | dice che cosa è acceso e segnala le scelte in contrasto (prezzi nascosti e cataloghi accesi, IVA esclusa ai privati) | con i prezzi |
| Nuove aziende da approvare | elenco con partita IVA, si sceglie il listino e si approva; il cliente riceve un'e-mail | subito dopo |
| Vedi il sito come | visitatore, nuovo iscritto o un cliente preciso, in sola lettura | subito dopo |
| Controllo della partita IVA nel registro europeo VIES | meno iscrizioni finte tra le aziende | dopo |
| Ordine minimo per le aziende | evita ordini B2B in perdita | dopo |
| Avviso a tempo (ferie, ritardi) | testo con inizio e fine, si spegne da solo | dopo |
| Storia delle modifiche | chi, che cosa, quando, e ritorno al valore di prima | dopo |

**Scartate:** prezzi diversi per zona o per ora, effetti stagionali, editor libero della grafica, «chiedi il prezzo» su ogni articolo (con la registrazione aperta è più lento per il cliente). Coupon e Groupon restano in STANDBY.

**Funzioni future già in roadmap che avranno il loro posto:** recensioni da approvare, newsletter, avviso di ritorno disponibile, carrello abbandonato, assistente AI, eventi TikTok, lingua inglese, sezioni della pagina iniziale.

## 6. Avvertenze

- Ai privati il prezzo va mostrato **con IVA**: «esclusa» va bene per un sito solo per aziende.
- Con i prezzi nascosti si perdono Google Shopping, comparatori e prezzo nei risultati di ricerca: ha senso per il B2B, non per un negozio al pubblico.
- Con la registrazione aperta chiunque si iscrive vede i prezzi. Per riservare quelli da rivenditore: listino di partenza prudente e listino giusto all'approvazione.

## 7. Ordine del lavoro dopo il sì

1. Script su `aziende_ecommerce`, regole dei prezzi nel sito e prova sul LAB (livello L, catena completa).
2. Maschera «Pannello del sito» con Situazione, Prezzi e accesso, Aspetto; colonne del sito nascoste in Dati Azienda.
3. Nuove aziende da approvare e «Vedi il sito come».
4. Passi 2-6 della lista esistente.
