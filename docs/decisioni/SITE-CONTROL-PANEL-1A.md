# SITE-CONTROL-PANEL-1A — decisione

Modelli: ChatGPT GPT-6.3 Astra xhigh (nessun ripiego); revisore Opus 5.5 xhigh; esecutore Opus 5.6 (Fable non attivo nella sessione).
Perimetro di QUESTO passo: script del database + lettura del colore nel sito. La maschera del gestionale e il passo seguente: serve il si del PO su bozza, `frmMain` e voce di menu.

| Punto | Esito | Prova / correzione |
|---|---|---|
| Colonna dopo EcommerceAbilitato (Claude B1, ChatGPT A) | ACCOLTO | gli script del 20/12 vogliono DataCreazione 4 e DataModifica 5: colonna in coda, posizione 6. L'allineatore copia la posizione (`SchemaComparer.cs:182-196`) |
| Script vecchi a 5 o 6 colonne | SCARTATO | restano a 5: con la colonna nuova si fermano da soli, cosi il vecchio rollback non puo cancellare i colori. Il documento lo dice; i dati si scrivono col nuovo script `dati` |
| Ultima lettura buona senza limite (Claude B2, ChatGPT) | ACCOLTO | errore 1054/1146 = nessun colore subito; errore passeggero = ultima lettura per 15 minuti al massimo; una sola lettura per volta per database, gli altri usano il valore che c'e |
| Riga assente e flag (ChatGPT B1) | ACCOLTO | nessun valore implicito: lo script `dati` e la maschera chiedono 0 o 1 solo quando la riga manca; altrimenti il flag non si tocca |
| Due righe di `aziende` con lo stesso id (ChatGPT B2) | PARZIALE | lo script dati esige azienda unica; in lettura non serve, l'id arriva dall'host risolto e `AziendeId` e unico in tabella |
| Rollback (ChatGPT B3) | ACCOLTO | nuovo rollback della sola colonna, con il numero dei colori da perdere; privilegio ALTER controllato |
| «Apri» fuori da `ApriForm` (B4 di entrambi) | ACCOLTO, passo gestionale | solo tramite `ApriForm`; serve il si del PO per `frmMain` |
| Banco LAB distruttivo (Claude B4) | ACCOLTO | nessuna prova sul LAB condiviso: MySQL privato e temporaneo (`Tools/KeepStorePrivateMySql.ps1`) |
| Oracolo a un processo per caso (ChatGPT) | ACCOLTO | banco con due database, concorrenza, conteggio letture, orologio finto e lettura vera |
| Colore tolto = vale il server | ACCOLTO come regola | la precedenza resta database, server, foglio; la maschera lo scrive accanto al campo |
| Contrasto sui colori medi (#3498DB) | RIMANDATO | difetto del foglio gia pubblicato (soglia 0,65), task proprio; la maschera avvisera |
| Difetti della bozza (negozio fisso, Annulla, ripristino) | ACCOLTO, passo gestionale | sono della bozza HTML |
| `Coupon.master` | SCARTATO | STANDBY |

Manifest: `App_Code/KeepStoreSiteSettings.vb` (nuovo), `App_Code/KeepStoreTenantAccent.vb`, `Public/assets/keepstore/css/tenant-accent.css` (solo commento), `appSettings.config.example` (solo commento), `docs/PANNELLO_SITO_DB_SCRIPTS.md` (nuovo), `docs/AZIENDE_ECOMMERCE_DB_SCRIPTS.md` (nota), `docs/KEEPSTORE_PANNELLO_SITO.md` (nuovo: lista e passi), `Tools/Test-PannelloSito.ps1` (nuovo), `Tools/Test-TenantAccentPerSite.ps1` (doppione e casi), registro, Masterplan, `docs/decisioni/`.

Oracolo: (a) colore del database prevale su voce d'azienda e di negozio; vuoto o non valido = come oggi; (b) due database con lo stesso id non si mescolano; 40 richieste insieme = 1 lettura; scadenza 2 minuti; errore passeggero = colore tenuto e poi lasciato dopo 15 minuti; colonna o tabella tolta = nessun colore; (c) script veri sul MySQL privato: preflight non scrive, guardie, ripetizione, dati, rollback.
Mutazioni: precedenza invertita, chiave senza database, errore che svuota, limite dei 15 minuti tolto, blocco tolto, guardia tolta dall'ALTER, rollback senza numero.
Criterio: tutto verde, mutazioni prese, tabella assente = pagina identica a oggi. Limiti: IIS vero non provato; taikun lo aggiorna il PO.
Gate di certezza: PASS per questo passo. Aperte al PO, senza bloccare: bozza della maschera, `ApriForm` da Private a Friend, voce di menu.
