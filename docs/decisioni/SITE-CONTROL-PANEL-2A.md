# Pannello del sito: mappa dei campi e regole dei prezzi (proposta)

Task `SITE-CONTROL-PANEL-2A`, richiesta del PO del 25/12/2026. **Stato: regole approvate dal PO il 25/12/2026 («Sì, B2C e B2B»), dopo una revisione che ha semplificato la prima proposta; la maschera attende ancora il suo sì.** Base letta: sito `21a3efda`, gestionale `f1bce65`, schema del LAB. La lista delle impostazioni resta in [KEEPSTORE_PANNELLO_SITO](../KEEPSTORE_PANNELLO_SITO.md).

## 1. Le 107 colonne di `aziende`: chi le usa e dove vanno

| Gruppo | Colonne | Decisione |
| --- | --- | --- |
| Prezzi e accesso, usate solo dal sito | `ListinoDefault`, `ListinoUser`, `IvaTipo`, `CanOrder`, `MagazzinoDefault` | si gestiscono nel pannello e **restano in `aziende`**; solo i valori delle nuove aziende sono campi nuovi |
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

1. **Le colonne nuove vanno in `aziende_ecommerce`**, tabella che nessuna routine del gestionale scrive. Vuoto = vale il campo di `aziende`: finché non si sceglie nulla il sito resta com'è.
2. **Il pannello diventa l'unico posto dove si cambiano.** In Dati Azienda le colonne del sito si nascondono dalla griglia: nascondere non rompe il salvataggio, e nessuno cambia per sbaglio il valore vecchio.
3. **Le colonne vecchie si tolgono solo alla fine**, quando ogni sito e ogni gestionale è aggiornato, rigenerando `Newaziende` e `Modaziende`. Non è urgente e può non servire mai.

## 3. Regole dei prezzi

Una sola scelta principale per azienda, `aziende_ecommerce.VenditaA`, e sei campi in tutto ([script](../PANNELLO_SITO_DB_SCRIPTS.md)). I valori dei privati restano dove sono in `aziende` (`ListinoUser`, `IvaTipo`, `CanOrder`): non si sposta e non si copia nulla.

| Impostazione | Colonna | Valori |
| --- | --- | --- |
| A chi vende il negozio | `VenditaA` | vuoto = come sempre; 1 solo privati (B2C), 2 privati e aziende, 3 solo aziende (B2B) |
| I prezzi si vedono | `PrezziSoloDopoAccesso` | 0 subito a tutti, 1 solo dopo l'accesso |
| Scritta al posto del prezzo | `TestoPrezziNascosti` | testo breve, vuoto = scritta predefinita |
| Condizioni della nuova azienda | `ListinoNuovaAzienda`, `IvaNuovaAzienda`, `OrdinaNuovaAzienda` | vuoto = come il nuovo privato; IVA 1 esclusa, 2 inclusa; ordina 1 subito, 0 dopo il via libera |

- **Chi si registra:** con 1 solo i privati, con 3 solo aziende e Pubblica Amministrazione (trattata come azienda). Con una scelta fatta, la partita IVA si controlla con la cifra di controllo, non con un registro esterno.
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

## 5. Funzioni nuove

| Funzione | A che serve | Quando |
| --- | --- | --- |
| Listino, IVA e ordini diversi per privato e azienda | un sito solo serve B2C e B2B | passo 1 |
| Controlli | segnala le scelte in contrasto (prezzi nascosti e cataloghi accesi, IVA esclusa ai privati) | passo 2, nel pannello |
| Aziende già iscritte al listino Pubblico | elenco da consultare; cambio in blocco non ora ([motivo](SITE-CONTROL-PANEL-3A.md)) | passo 3 |

**Scartate nella revisione del 25/12/2026:** «Vedi il sito come», ritorno automatico alle impostazioni di prima, ordine minimo, controllo VIES, prezzi per zona o per ora, effetti stagionali, editor libero della grafica, «chiedi il prezzo» su ogni articolo. Coupon e Groupon restano in STANDBY.

**Funzioni future già in roadmap che avranno il loro posto:** recensioni da approvare, newsletter, avviso di ritorno disponibile, carrello abbandonato, assistente AI, eventi TikTok, lingua inglese, sezioni della pagina iniziale.

## 6. Avvertenze

- Ai privati il prezzo va mostrato **con IVA**: «esclusa» va bene per un sito solo per aziende.
- Con i prezzi nascosti si perdono Google Shopping, comparatori e prezzo nei risultati di ricerca: ha senso per il B2B, non per un negozio al pubblico.
- Con la registrazione aperta chiunque si iscrive vede i prezzi. Per riservare quelli da rivenditore: listino di partenza prudente e listino giusto all'approvazione.

## 7. Ordine del lavoro

1. **Sito e database, B2C e B2B insieme** (sì del PO del 25/12/2026), in due consegne: `SITE-SALES-MODE-1A` (chi si registra, condizioni, permesso di ordinare controllato dal server) e poi i prezzi nascosti prima dell'accesso.
2. Maschera «Pannello del sito» in tre parti (Prezzi e clienti, Aspetto, Controlli) e correzione di Dati Azienda: prima la bozza, poi il sì del PO.
3. Aziende già iscritte: elenco da consultare; cambio di listino in blocco non ora ([motivo](SITE-CONTROL-PANEL-3A.md)).
4. Passi 2-6 della [lista](../KEEPSTORE_PANNELLO_SITO.md).
