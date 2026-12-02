# Decisione VETRINA-INTERNA-TOTEM-1A (L, ChatGPT xhigh, revisore Opus x2, esecutore Opus 5.5)

Decisioni del PO (02/12/2026): task scelto «Vetrina interna»; poi, vista la maschera del gestionale, **chiave segreta per azienda nel link** per i listini diversi dal pubblico (finche Enzo non aggiorna il gestionale funziona solo il pubblico).
Misure di CODE: difetto riprodotto (LAB, `?n=2` = 15 articoli col listino riservato, `Test-VetrinaInterna.ps1` rosso); `{0:C}` it-IT = `12,99 €` e `Substring(2)` mostra cifre sbagliate; CSP della risposta `default-src 'self'` (blocca jQuery, easing e font esterni: lo scorrimento oggi non parte, fuori scope); `aziende` salvata dal gestionale per posizione (`frmAzienda.vb:72`, `HelpMe.vb:6717`, Opus) = chiave in tabella nuova.

| Punto | Esito | Prova |
|---|---|---|
| Listino solo dall'azienda dell'host; `n` assente = pubblico; `n` una sola volta, solo cifre, altrimenti 404 | ACCOLTO | ChatGPT 3, Opus; `NumberStyles.None` invariante |
| `n` diverso dal pubblico: `k` una sola volta, 48 esadecimali, uguale (XOR a lunghezza fissa) alla chiave dell'azienda; tabella assente (1146), riga assente, errore = 404 | ACCOLTO | Opus sez. 7 |
| `n` pubblico con `k` sbagliata: si mostra (k ignorata) | DECISO | il pubblico lo vede gia chiunque |
| Binding: `Handles Me.Load`, parametro a ogni richiesta, ramo negato `DataSourceID=""` + `Visible=False`, `TrySkipIisCustomErrors`, `EnableViewState="false"` | ACCOLTO | ChatGPT C, Opus |
| Tabella `vetrina_interna_chiavi`, script come i feed (8.0.19+, binlog STATEMENT bloccato, CHECK 48 hex maiuscoli, UNIQUE, chiave esplicita nello script dati), rollback con conferma, rotazione documentata | ACCOLTO | Opus sez. 7; `docs/EXPORT_FEED_DB_SCRIPTS.md` |
| Referrer `strict-origin` e noindex tramite gli elenchi esistenti; `Cache-Control: private, no-store` con listino riservato | ACCOLTO | header misurati sul LAB (modulo attivo) |
| Cifre del prezzo da `Decimal`, centesimi `AwayFromZero`; nullo, <= 0 o oltre 99999,99 = slide senza cifre | ACCOLTO | Opus; regola dello Stato (AGENTS) |
| Oracolo: centesimi per slide = attesi dal database per il listino mostrato; diverso dal pubblico; mutazioni eseguite sul LAB | ACCOLTO (BLOCCANTE di entrambi) | |
| Guida per Enzo: link `https://`, `&k=` sempre | ACCOLTO | Opus |
| CSP che blocca gli script esterni | RIMANDATO, detto al PO | task separato «aggiornare la vetrina» (script in locale) |
| Encoding delle descrizioni, accessibilita | RIMANDATO | stesso task separato |
| Prova delle promozioni dal dump | SCARTATO | ChatGPT ha letto il dump con dati personali: prova non usata, violazione annotata, divieto scritto nei pacchetti |
| Percorso remoto (301/421) e azienda 2 | LIMITE | LAB solo 127.0.0.1; l'azienda 2 non ha un host valido nel LAB |

Piano: `App_Code/KeepStoreVetrinaInterna.vb` (nuovo, funzioni pure: lettura di n e k, confronto della chiave, cifre del prezzo); `vetrina_interna.aspx(.vb)`; `App_Code/KeepStoreContentSecurityPolicy.vb` e `App_Code/StorefrontCanonicalHostPolicy.vb` (una voce ciascuno); `docs/VETRINA_INTERNA_DB_SCRIPTS.md` (script + guida Enzo); test esteso.
Gate di certezza: PASS (limiti dichiarati sopra).
