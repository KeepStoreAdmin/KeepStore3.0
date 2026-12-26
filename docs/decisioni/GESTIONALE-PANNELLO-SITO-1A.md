# Decisione GESTIONALE-PANNELLO-SITO-1A (L) - 26/12/2026
Revisioni: ChatGPT GPT-6.3 Astra xhigh ESEGUITA, Claude Opus 5.5 xhigh ESEGUITA. Esecutore Opus 5.6 (accettato dal PO). Gate di certezza: PASS coi limiti in fondo.

## Punti
- **A (Dati Azienda) ACCOLTO, cambiato.** Niente rilettura e niente `ModAziende`: UPDATE diretto delle SOLE colonne cambiate, con l'Id originale e il valore letto nel WHERE (`<=>`, testi in utf8mb4_bin). Prova: `ModAziende` e un UPDATE semplice, nessun trigger su `aziende`, 107 colonne solo int e varchar (niente BLOB). 0 righe = conflitto, si annulla tutto. Id non modificabile, apertura e commit controllati, `ShowAnteprima` dopo la conferma. NULL contro testo vuoto = non cambiato. Le 6 colonne del pannello nascoste (con `Contains`) e mai scritte (12 par. 2.2, gia deciso dal PO).
- **B ACCOLTO, cambiato.** Confronto su TUTTI i campi del pannello, non solo sui cambiati (dipendenze «Come il privato»). Blocco della riga `aziende` con `FOR UPDATE SKIP LOCKED` ripetuto fino a scadenza (sez. 7 punto 40g; il `FOR UPDATE` semplice della proposta era sbagliato), poi `aziende_ecommerce`. Riga assente: INSERT solo se era assente alla lettura; chiave doppia = gia cambiata. Permesso letto prima, errore di lettura = negato (`IsUserEnabled` rende 1 in errore: si guarda `LastError`).
- **C ACCOLTO.** L'UPDATE ripete tutto: azienda, `CanOrder = 0`, `Abilitato = 1`, tipo cliente, 60 giorni, `Listino <=> visto`. Il blocco della scheda si GUARDA soltanto (`ControllaLock`), anche se e dello stesso operatore: mai preso, mai tolto. Listino proposto = quello della scheda.
- **D ACCOLTO**: colonne riconosciute per nome nella riga letta. **E ACCOLTO**: listino con almeno un prezzo; soli spazi = NULL. **F ACCOLTO**: nomi solo da `ClientiFornitori.Listini`.
- **G ACCOLTO.** `frmPrincipale.ApriForm` (mai `frmMain.`). Maschera gia aperta: si porta davanti, mai chiusa; se e aperta su un'altra voce lo si dice. Voce di menu assente: messaggio.
- **H ACCOLTO come limite**: filtro per negozio, testo «Nessuna modifica recente registrata»; il registro si scrive col negozio scelto, non con l'azienda di accesso.
- **Gestione Listini NON collegata** (cancella prezzi di tutte le aziende): «Articoli senza prezzo» dice solo il numero.
- **Banco ACCOLTO, cambiato**: niente ALTER sul LAB. Tutte le tabelle scritte sono TEMPORANEE nella connessione del programma; impronta delle tabelle vere prima e dopo. Binari Release.
- **Testo dell'anteprima e controllo cataloghi** corretti (prezzi nascosti con zero cataloghi).
- SCARTATO «CanOrder a funzione assente» e «un solo chiamante senza e» (smentiti dal codice). SCARTATO nero su #888888: e la regola del sito, il pannello deve dire il vero; sotto 4,5 avvisa. RIMANDATO: pulsante nella barra a sinistra; permesso proprio del pannello (oggi vale la regola di tutte le maschere).

## Manifest
Gestionale: `Forms/Utility/frmPannelloSito.vb/.Designer.vb/.resx`, `Forms/Utility/PannelloSito.vb`, `Forms/Anagrafica/frmAzienda.vb`, `Forms/Principale/frmMain.vb` (una parola), `KeepStore.vbproj`. Sito: documenti, `Tools/gestionale_standard.json`, script della voce di menu.

## Oracolo (banco sul LAB, tabelle temporanee)
P01 Dati Azienda aperta + cambio dal pannello + salvataggio (rosso sulla base); P02 stesso campo cambiato da due: fermato; P03 Id e commit; P04 salva solo cio che cambia, altra azienda identica; P05 qualsiasi campo cambiato da un altro: fermato e modifiche tenute; P06 riga assente; P07 colonne assenti; P08 sola lettura, negato, errore di permesso; P09 valori non validi; P10 approva (giusto, fornitore, altra azienda, vecchio, gia approvato, listino cambiato, scheda occupata); P11 anteprima uguale alle condizioni del sorgente vero del sito; P12 conferma prezzi e annulla; P13 cambio negozio e chiusura; P14 colore; P15 schermate.
Mutazioni: a) confronto col valore letto tolto in Dati Azienda; b) confronto tolto nel pannello; c) `AziendeId` tolto in Approva; d) filtro del tipo tolto in Approva; e) listino visto tolto in Approva.
Successo: tutto verde, 5 mutazioni rosse, LAB con impronte uguali, standard rispettato, immagini a 1280x720 guardate.

## Limiti
LAB, non produzione. Un gestionale vecchio ancora in uso riscrive le 6 colonne: il pannello si usa solo quando TUTTE le postazioni sono aggiornate. L'account del sito deve poter leggere `aziende_ecommerce` (1142/1143 = prezzi pubblici): da provare da visitatore dopo la prima accensione. Commit col blocco vero di un'altra connessione non provato (tabelle temporanee).

## Esito (26/12/2026)
Banco 305 su 305; P01 rosso sul programma di oggi; script del menu 15 su 15; mutazioni a-g tutte rosse (aggiunte f: errore di lettura del permesso ignorato, g: conferma dei prezzi tolta). Corretti guardando le immagini: scelta attiva poco visibile (linea rossa), scritta lunga tagliata nell'anteprima, colonna «Può ordinare» fuori a 1200 px, tre icone, spazi attorno a un codice che spegnevano Salva.

Revisione finale di Fable 5.2 sui prezzi (sola lettura, dopo la prima unione in `master`): nessun bloccante. ACCOLTI, visti rossi e corretti in `3c34720`: C1 in Approva il listino in basso poteva essere quello del cliente di prima; O1 un listino con prezzi solo su articoli non abilitati si poteva scegliere. SCARTATI: O2 (il valore effettivo di «Come il privato» si vede nell'anteprima), O3 (lo dice gia la «i» dell'IVA). Dubbio sul prezzo d'esempio chiuso: chiave unica articolo e listino.
