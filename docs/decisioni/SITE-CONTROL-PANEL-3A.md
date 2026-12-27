# Pannello del sito, passo 3: disponibilità, accessi al sito, aziende già iscritte ed e-mail (PROPOSTA)

Task `SITE-CONTROL-PANEL-3A`, richiesta del PO del 27/12/2026. **Stato: la parte 1 è richiesta dal PO; le parti 2, 3 e 4 sono proposte, decide il PO. Nessun codice scritto.** Base letta: sito `3bec120f`, gestionale `e926835`, LAB copia del 23/12/2026. Bozze disegnate col kit, «STILE CONFORME».

## 1. Disponibilità sul sito (richiesta dal PO)

| Dato | Dove sta | A che cosa serve |
| --- | --- | --- |
| Soglia «Pochi pezzi» | `aziende.DispoMinima`, una per negozio | solo al sito: fino a quel numero scrive «Pochi pezzi» |
| Pallino e scritta, oppure numeri | `aziende.DispoTipo` (1, 2) | solo al sito; i numeri li vede solo chi ha fatto l'accesso |
| Scorta minima | `articoli_giacenze.ScortaMinima`, una per articolo | solo al gestionale: riordino |

- **Il sito è già a posto dal 07/12/2026** (`CATALOG-AVAILABILITY-THRESHOLD-1A`): nessuna pagina decide «Pochi pezzi» con la scorta minima, nemmeno il carrello (il vecchio semaforo è spento). Restava la regola vecchia in una voce storica del Masterplan, ora segnata come superata.
- **Resta da fare:** pagina «Catalogo» nel pannello con le due scelte, anteprima e controllo della soglia; `DispoTipo` e `DispoMinima` escono da Dati Azienda come gli altri sei campi (nascosti e mai scritti). Restano nelle stesse colonne di `aziende`: nessuno script.
- **Il valore 2 della scorta minima** sta su 18.462 righe di giacenza su 18.486 e non si tocca. Nel gestionale oggi colora soltanto il pallino di Lista articoli: **un avviso di riordino non esiste**, è un compito a parte.
- **Da decidere:** la soglia oggi è 5 in entrambi i negozi; 1.188 articoli disponibili su 1.700 (70%) mostrano «Pochi pezzi». Con 2 sarebbero 743 (44%).

## 2. «Accesso Utenti Web» (proposta)

**Fatti.** (a) Salva riscrive **tutti** gli accessi in elenco con i valori letti all'apertura (`frmLoginUser.vb`, `SalvaDati`, routine `Modlogin`): chi nel frattempo è entrato o ha cambiato password torna ai dati di prima, compresi data, IP e numero di accessi. (b) Mostra le password e le spedisce per e-mail. (c) La scheda cliente ha già «Accesso web» con stato, ultimo accesso, accendi e spegni, e invito per scegliere la password: mancano IP e numero di accessi. (d) Il sito conserva **solo l'ultimo** accesso, e l'IP di un ordine non è scritto da nessuna parte.

**Proposta.** Una schermata nuova, «Accessi al sito», al posto della vecchia: si consulta, si cerca per cliente, e-mail, IP o ordine, mostra lo storico e gli altri clienti con lo stesso IP, apre la scheda, manda il link per la password, stampa un foglio per la denuncia. Mai la password. Stessa voce di menu e stessi permessi. Nella scheda cliente si aggiungono IP, numero di accessi e storico.

**Storico.** Il sito aggiunge una riga a ogni iscrizione, accesso e ordine. Si riusa la tabella `log` (UserName, DataOra, Ip, Evento), che è vuota e che né sito né gestionale usano: si allarga l'IP a 45 caratteri e si aggiungono cliente, negozio e un indice, con uno script su `taikun`. Conservazione proposta 12 mesi, da scrivere nella pagina Privacy (parere del legale). Un errore nello storico non ferma mai accesso o ordine.

**Limite.** L'IP non dice chi è la persona: lo dice l'operatore telefonico alle autorità, con data e ora esatte; più clienti possono avere lo stesso IP.

## 3. Aziende già iscritte (bozza)

- Sul LAB, negozio 1: 2.743 aziende abilitate sono ancora nei listini 1 e 2; **300** hanno comprato o sono entrate negli ultimi 2 anni. L'elenco si apre su quelle.
- Si scelgono le aziende, si sceglie il listino, conferma col numero. Cambia solo `utenti.Listino`; IVA e permesso di ordinare restano. Mai tutte in automatico.
- Regole di «Approva»: listino con prezzi veri, scheda bloccata o cambiata da altri = saltata e detta, tutto dentro un salvataggio, listino di prima nel registro cliente per cliente.

## 4. E-mail di iscrizione e approvazione (bozza)

- **Oggi** all'iscrizione scrive solo al cliente; il negozio non riceve nulla e il cliente approvato non viene avvisato.
- **Al negozio:** nessuno, chi va approvato, ogni azienda, tutti; indirizzo proprio o e-mail del negozio. Spento finché non si sceglie.
- **Al cliente:** casella nella finestra «Approva», già spuntata se lo si vuole. La spedisce il sito, con lo stesso canale dell'invito (`invito-accesso.ashx`): nessuna password di posta nel gestionale.
- Tre colonne nuove in `aziende_ecommerce`. Un'e-mail non partita non annulla iscrizione o approvazione.

## 5. Ordine del lavoro

1. Catalogo nel pannello (parte 1) e aziende già iscritte (parte 3): solo gestionale, nessuno script.
2. Storico degli accessi (parte 2, sito e script): prima di tutto il resto della parte 2, perché i dati si raccolgono solo da quando è pubblicato.
3. Schermata «Accessi al sito» e ritiro della vecchia.
4. E-mail (parte 4): sito, script e gestionale.

Livello L. Pagine del sito toccate: `login.aspx.vb` o `App_Code/LoginAccessAuditRecorder.vb`, `registrazione.aspx.vb`, il punto dopo la conferma dell'ordine, `privacy.aspx`. Il 27/12/2026 nessuna PR aperta recente le tocca; si ricontrolla prima di scrivere.
