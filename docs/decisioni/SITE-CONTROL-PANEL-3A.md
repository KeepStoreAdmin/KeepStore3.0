# Pannello del sito, passo 3: catalogo, accessi al sito, aziende già iscritte ed e-mail (PROPOSTA CORRETTA)

Task `SITE-CONTROL-PANEL-3A`, richiesta del PO del 27/12/2026; corretta il 28/12/2026 dopo l'autorevisione («Sì, correggi»). **Stato: la parte 1 è fatta nel gestionale il 28/12/2026 (`GESTIONALE-PANNELLO-CATALOGO-1A`, `74da725`, non rilasciata); le altre sono proposte, decide il PO, e non hanno codice.** Dati contati sulla copia del 23/12/2026, non sul database vero.

**Che cosa è cambiato il 28/12:** il cambio di listino in blocco esce dal piano; corretti i numeri delle aziende e la frase sugli IP degli ordini; aggiunta la password provvisoria; avvisi spenti all'inizio anche nella bozza; ogni negozio coi suoi numeri.

> **28/12/2026, decisione del PO, PREVALENTE sul resto di questo documento.** Alla proposta di togliere alcune funzioni ha risposto: «mi occorrono, si devono fare. […] Tutte queste funzioni non devono sparire o essere accantonate […] vai avanti nel creare schermata e codice». Sono quindi **tutte autorizzate e da costruire**: storico degli accessi con gli IP, «Accessi al sito», password provvisoria, elenco delle aziende, **cambio di listino in blocco** ed e-mail di avviso. Dove sotto si legge «proposta», «non si costruisce ora» o «resta fuori», vale questa riga; le cautele e i numeri restano validi.
>
> Difetti trovati lo stesso giorno, letti nel codice, da correggere nel pannello: chi aspetta l'approvazione da più di 60 giorni non compare; per approvare serve anche il permesso di cambiare il pannello; «Ha il sito» sta su ogni pagina ma vale solo per il gestionale; l'avviso sui file dei cataloghi non si chiude mai; «Accesso Utenti Web» si può ancora salvare. Disposizione nuova: Da fare, Vendita, Aspetto (con le scelte di «Catalogo»), E-mail, senza togliere funzioni.
>
> **28/12/2026 sera, decisioni del PO, PREVALENTI:** le righe dello storico **non si cancellano mai**; nella pagina Privacy **non si scrive nulla**; «Accessi al sito» **senza foglio per la denuncia**; la password provvisoria vale **72 ore**. Il rischio per le regole sui dati personali (informativa e durata) gli è stato detto, col consiglio di sentire il consulente prima di pubblicare.

## 1. Catalogo: disponibilità sul sito (fatta il 28/12/2026)

![Bozza della pagina Catalogo, dati d'esempio](site-control-panel-3a-catalogo.png)

| Dato | Dove sta | A che cosa serve |
| --- | --- | --- |
| Soglia «Pochi pezzi» | `aziende.DispoMinima`, una per negozio | solo al sito: fino a quel numero scrive «Pochi pezzi» |
| Pallino e scritta, oppure numeri | `aziende.DispoTipo` (1, 2) | solo al sito; i numeri li vede solo chi ha fatto l'accesso |
| Scorta minima | `articoli_giacenze.ScortaMinima`, una per articolo | solo al gestionale: riordino |

- **Il sito usa già la soglia giusta dal 07/12/2026** (`CATALOG-AVAILABILITY-THRESHOLD-1A`), mai la scorta minima.
- **Fatto:** pagina «Catalogo» nel pannello con le due scelte, anteprima e controllo della soglia; i due campi escono da Dati Azienda come gli altri sei (nascosti e mai scritti). Restano nelle stesse colonne: nessuno script.
- **La scorta minima a 2 non si tocca.** Oggi nel gestionale colora il pallino di Lista articoli; un avviso di riordino non esiste ed è un compito a parte.
- **Da decidere, la soglia:** oggi è 5 in entrambi i negozi. Per Taikun 1.188 articoli disponibili su 1.700 (70%) sarebbero «Pochi pezzi»; con 2 sarebbero 743 (44%). Calcolo sulle giacenze del magazzino 1, non contato sulle pagine del sito. Per Webaffare non è stato contato: la schermata non deve mostrare i numeri di un altro negozio.

## 2. Accessi al sito (proposta)

![Bozza di Accessi al sito, dati d'esempio](site-control-panel-3a-accessi.png)

**Perché.** «Accesso Utenti Web» va sostituita: il suo «Salva» riscrive tutte le righe mostrate (14.936 senza una ricerca, solo quelle trovate con una ricerca) e può riportare indietro dati cambiati nel frattempo. Letto nel codice, non provato dal vivo. **Fino ad allora non usare Modifica e Salva**; la scheda cliente ha già «Accesso web» con stato, ultimo accesso, accendi e spegni, invito.

**La schermata.** Si consulta e si cerca per cliente, e-mail, IP o ordine; mostra lo storico e gli altri clienti con lo stesso IP; apre la scheda; stampa un foglio per la denuncia. Stessa voce di menu e stessi permessi. La password scelta dal cliente non si vede mai.

**Password: due strade.**

1. **Link per e-mail** (esiste già): il cliente sceglie la sua. È la strada normale.
2. **Password provvisoria** (nuova), per chi è al telefono e non riceve l'e-mail: la crea il programma, si legge una volta sola, vale 24 ore e al primo accesso il sito obbliga a cambiarla. Prima si richiama il cliente al numero della scheda. Resta scritto chi l'ha data e quando, mai la password. Serve una modifica al sito: durata e cambio obbligatorio oggi non esistono in questa forma. Prima di scriverla si segue lo [standard dei segreti](../KEEPSTORE_SECRET_PROTECTION_STANDARD.md).

**Quali IP ci sono già.**

| Dato | Oggi |
| --- | --- |
| Accessi | solo l'ultimo di ogni cliente |
| Pagamenti con carta | registro Banca Sella: 454 righe, tutte con IP e data |
| Ordini con altri pagamenti | nessun IP trovato nel database |
| Registri del server del sito | probabile che li contengano, **da verificare** |

**Attenzione alle 454 righe:** non sono 454 clienti. Lo stesso registro contiene anche le conferme spedite dalla banca, che portano l'IP della banca, e più righe per lo stesso pagamento. Si usano solo quelle del cliente, collegate al suo ordine; quante sono resta da contare. Il campo tiene 20 caratteri: un indirizzo del tipo più nuovo (IPv6) può essere tagliato e non basta a risalire al cliente.

**Storico nuovo.** Il sito aggiunge una riga a ogni iscrizione, accesso e ordine. Si riusa la tabella `log` (UserName, DataOra, Ip, Evento), vuota e non usata: IP a 45 caratteri, più cliente, negozio e un indice, con uno script su `taikun`. Un errore nello storico non ferma mai accesso o ordine. Si riempie solo da quando è pubblicato.

**Da confermare con il legale:** conservazione (proposti 12 mesi, anche per gli IP già presenti), testo della pagina Privacy, uso del foglio per la denuncia.

**Limite.** L'IP non dice chi è la persona: lo dice l'operatore telefonico alle autorità; più clienti possono avere lo stesso IP.

## 3. Aziende già iscritte: solo da consultare

![Bozza dell'elenco, dati d'esempio](site-control-panel-3a-aziende.png)

**Il cambio di listino in blocco non si costruisce ora.** Il listino del cliente vale anche nei documenti del gestionale, non solo sul sito.

| Taikun, aziende abilitate | Totale | Hanno comprato in 2 anni | Entrate nel sito in 2 anni |
| --- | --- | --- | --- |
| Listino 1 | 2.226 | 277 | 3 |
| Listino 2 | 517 | 5 | 0 |
| Insieme | 2.743 | 282 | 3 |

«Comprato» = fattura, DDT o ordine; i preventivi non contano (le «300 attive» di prima li comprendevano). Passare dal listino 1 al 6 abbasserebbe il prezzo su 3.879 articoli su 4.363, **anche in negozio**; il conto comprende le offerte sul singolo articolo, non quelle per marca o categoria.

- **Si fa:** un elenco nella pagina «Clienti», da consultare. Si apre sul **listino di partenza del negozio scelto** (Taikun 1, Webaffare 10) e se ne può guardare un altro. Niente «Scegli tutte» e nessun cambio da qui: «Apri la scheda» e si cambia un cliente alla volta.
- **Se un giorno servirà il blocco:** prima mostra quanto cambiano prezzi e margine, agisce solo sulle righe visibili e scelte, salta le schede cambiate da altri e scrive il listino di prima nel registro.

## 4. E-mail di iscrizione e approvazione (proposta)

![Bozza degli avvisi, dati d'esempio](site-control-panel-3a-avvisi.png)

- **Oggi** all'iscrizione il sito scrive al cliente e il negozio ne riceve soltanto la copia nascosta; il cliente approvato non viene avvisato.
- **Tutto spento all'inizio.** Al negozio: nessuno, chi va approvato, ogni azienda, tutti; indirizzo proprio o e-mail del negozio. Al cliente: casella nella finestra «Approva».
- Le spedisce il sito, con la casella di [SITE-EMAIL-PANEL-1A](SITE-EMAIL-PANEL-1A.md): prima quella dev'essere pubblicata e provata. Il pannello ha già una pagina «E-mail»: consigliato mettere lì anche questi avvisi, da concordare con chi la segue.
- Tre colonne nuove in `aziende_ecommerce`. Un'e-mail non partita non annulla iscrizione o approvazione.

## 5. Ordine del lavoro

1. **Catalogo** nel pannello: fatto, solo gestionale, nessuno script.
2. **Storico degli accessi**: sito, script e pagina Privacy; si leggono anche gli IP dei pagamenti con carta.
3. **Accessi al sito** con la password provvisoria, e ritiro della vecchia schermata; poi le **e-mail**.
4. **Elenco delle aziende**, da consultare: solo gestionale, quando si vuole. Il cambio in blocco resta fuori.

Livello L per le parti 2, 3 e 4. Prima di scrivere si ricontrolla chi sta lavorando su `frmPannelloSito` e sulle pagine del sito toccate (accesso, iscrizione, password, conferma dell'ordine, privacy).

## 6. Quanto è affidabile

| Parte | Affidabilità | Perché |
| --- | --- | --- |
| Soglia separata dalla scorta minima | alta | riletta nel codice del sito |
| 70% di «Pochi pezzi» | media | calcolato sulle giacenze, non contato sulle pagine |
| Difetto di «Salva» | alta | letto nel codice, non provato dal vivo |
| Effetto del cambio di listino | medio-alta | senza le offerte per marca o categoria |
| IP dei pagamenti con carta | media | righe contate, ma cliente e banca non ancora separati |
| Storico, password provvisoria, e-mail, schermate | media | disegni: niente è costruito o provato |
