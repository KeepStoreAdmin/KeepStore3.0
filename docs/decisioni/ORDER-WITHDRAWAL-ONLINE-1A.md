# Decisione ORDER-WITHDRAWAL-ONLINE-1A (L) — 26/12/2026
ChatGPT gpt-6.3-astra xhigh, revisore Opus 5.5 xhigh: eseguite. Esecutore Opus 5.6 (PO avvisato). Ogni punto verificato sul codice.

ACCOLTI
1. Due tabelle, dichiarazione immutabile, chiave unica (AziendeId, ChiaveRichiesta), riferimento opaco, testo della ricevuta salvato, esito/data/tentativi separati per ricevuta e avviso al negozio, scritti «da inviare» nella stessa transazione. Terza tabella SCARTATA: bastano le colonne.
2. Prima istruzione della transazione = SELECT ... FOR UPDATE sull'ordine con id+UtentiId+AziendeId; poi ricerca della stessa chiave, poi residuo. Attesa breve; errore 1205 = messaggio e dati conservati.
3. Resolve + VerifyAccount + CanAccessDocument a ogni operazione; righe verificate sull'ordine; CanPlaceOrder non usato.
4. CSRF: AntiCsrfPage.RejectPostBack (AntiCsrfPage.vb:94-108) reindirizza senza fermare la pagina: la pagina nuova controlla nel gestore e mostra un messaggio.
5. Sessione scaduta alla conferma: messaggio, accesso con ritorno (PostLoginReturnUrlPolicy) e modulo libero gia compilato. Mai scarto silenzioso.
6. Modulo libero: numero + anno + nome + e-mail + prodotti a testo; sempre registrato, stessa risposta, nessun collegamento automatico e nessun consumo del residuo. Ricevuta completa a schermo, stampabile; via e-mail SOLO se numero+anno+e-mail corrispondono a un ordine dell'azienda (stesso criterio di track-your-order, nessuna informazione in piu): nessuna posta a estranei. Altrimenti risponde il negozio. Limiti per ora: azienda, impronta IP, e-mail; oltre il limite indica il canale alternativo.
7. Mai negare per termine, stato (anche annullato) o P.IVA: solo note per il negozio.
8. Senza tabelle o con interruttore spento: informazioni e contatto, mai una ricevuta.
9. Manifest esteso: PostLoginReturnUrlPolicy, Test-FooterTruth, Test-CheckoutConsentRecovery.
SCARTATI con prova
- «classificazione posta chiusa / non verificabile»: TenantEmailDeliveryService:241-245 accetta ogni nome valido.
- «consenso scoperto nell'altro ramo»: carrello.aspx:1419-1420 non ha il pulsante d'ordine.
- RequiresAdministrativeCopy (revisore, 4): l'avviso al negozio e una e-mail distinta con ContactRequest (destinatario implicito = negozio), cosi i due esiti restano separati.
RIMANDATI: ripiego LIKE di condizioni-vendita.aspx.vb:38 (preesistente; recesso.aspx usa l'azienda dell'host); correzione comune di AntiCsrfPage; gestionale = 1B.

PIANO: interruttore per azienda in aziende_ecommerce, spento di serie (RecessoAttivo, RecessoSpeseCliente, RecessoIndirizzo, RecessoEsclusioni): i file si possono pubblicare senza cambiare nulla; si accende dopo il si del legale. Ordine: approvazione della schermata -> script -> test rosso -> codice -> mutazioni -> LAB -> CI.
ORACOLO: come proposta punto 3, piu due connessioni concorrenti, stessa chiave con contenuto diverso, sessione scaduta, POST senza ViewState, 1205, limite superato. Mutazioni: filtro azienda, filtro utente, blocco, riga di altro ordine, chiave ignorata.
SUCCESSO: recesso parziale e totale salvati una volta, ricevuta con data e ora, negozio avvisato, nessun dato altrui.
GATE: PASS sul da farsi tecnico. Aperti e del PO: schermata del gestionale (fissa stati e campi), testo legale prima dell'accensione.
LIMITI: art. 54-bis riguarda i contratti da interfaccia online: pulsante sugli ordini web, modulo libero per tutti; nessuna consulenza legale.

AGGIUNTE del 26/12 notte, dopo «Bozza approvata» del PO sulla schermata «Resi» del gestionale (il codice del sito non cambia approccio, quindi nessun nuovo giro di revisione)
- Motivi impostabili («si devono impostare e poterle anche personalizzare»): tabella recessi_motivi per azienda, distinta per sito e banco; nel recesso resta la copia del testo. Sempre facoltativi: un motivo sconosciuto o di un'altra azienda si scarta, il recesso si salva lo stesso.
- Motivo «problema del prodotto»: il sito non scrive che la rispedizione e a carico del cliente (possibile garanzia legale); decide il negozio.
- Resi al banco: Origine 3, scritti solo dal gestionale, mai mostrati al cliente e mai spediti per e-mail; RigaOrdineId toglie i pezzi dal residuo online. Aggiunte EsitoId, Importo, Telefono, RegistratoDa, RecessoGiorniBanco.
- Prove aggiunte: 4 casi e 2 mutazioni (motivo di un'altra azienda, resi al banco non contati). Trovato e corretto col browser: l'avviso del passo 1 restava al passo 2.
