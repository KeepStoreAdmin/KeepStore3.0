# PAYPAL-WEBHOOK-DB-ERROR-1A - decisione (15/12/2026)

## Fatto
`PayPalPaymentAttempts.LoadOne` cattura ogni eccezione e restituisce `Nothing`: per il webhook un errore del database sulla tabella dei tentativi pay-first era uguale a "nessun tentativo". Riprodotto rinominando la tabella durante la richiesta (5 casi rossi sul codice di `22b0bae4`):

- tentativo letto con errore e nessuna riga PayPal (pay-first prima dell'ordine): **202** `UNKNOWN_TRANSACTION`, PayPal non ripete. Un incasso orfano o un annullo dell'autorizzazione erano persi;
- prima lettura riuscita, seconda lettura (registrazione dell'incasso orfano) con errore: `NO_ATTEMPT` e **200** senza scrivere nulla;
- annullo di un tentativo `UNKNOWN` (era `VOIDING`): risolto, ma la rilettura non lo trova: `NO_ATTEMPT` e **200**, il tentativo resta in `VOIDING`;
- `CHECKOUT.ORDER.APPROVED` di un ordine pay-first: la seconda lettura con errore portava al percorso CAPTURE di sempre, fermato solo dal validatore (409 invece di "riprova").

## Correzione
- `PayPalPaymentAttempts.TryLoadForSystemByOrderId(orderId, ByRef attempt) As Boolean`: False = errore tecnico; True con `Nothing` = tentativo assente (anche per un riferimento non valido). Il flag di errore e un parametro di `LoadOne`, mai un campo condiviso. Le letture esistenti non cambiano.
- `paypalwebhook.aspx.vb`: lettura all'ingresso con errore -> **503** `LOOKUP_UNAVAILABLE` (come la riga PayPal non leggibile). `ORDER.APPROVED`: l'ordine dell'evento deve essere quello della riga (la riga si cerca anche per capture; altrimenti 409 `EVENT_MISMATCH`) e il tentativo e quello letto all'ingresso, senza seconda lettura. `LOOKUP_FAILED` e un errore sia nel percorso senza documento sia nell'allineamento del tentativo.
- `PayPalPayFirstRecovery`: `SyncAfterCaptureEvent` restituisce `LOOKUP_FAILED` su lettura non riuscita (e, dopo `ResolveUnknown`, anche se la riga non si trova); `HandleAuthorizationEvent` restituisce `NOT_RECORDED` se la rilettura dopo `ResolveUnknown` non trova il tentativo.

## Prerequisito
La tabella `paypal_checkout_tentativi` serve a **ogni** evento del webhook: senza la tabella ogni evento riceve 503 (prima il percorso di sempre continuava). Verificarla sul database di destinazione prima di pubblicare il file.

## Revisioni
- ChatGPT (xhigh): accolti contratto della lettura (azzeramento, input non valido = assente), entrambi i consumatori di `LOOKUP_FAILED`, prova delle riletture dopo `ResolveUnknown`, premessa di identita del punto C da verificare. Scartati: stato iniziale ambiguo del caso di annullo (il caso parte da `VOIDING`), "sempre 503" (`true_not_found_202` esiste gia).
- Claude Opus: accolti `LOOKUP_FAILED` nell'allineamento con documento (altrimenti 200 dopo il documento pagato), guardia di identita su `ORDER.APPROVED`, flag non condiviso, prerequisito della tabella, prova con trigger `BEFORE UPDATE` che sposta `LoginId`. Rimandati: `GetAuthorization` non riuscita -> `NO_CHANGE` -> 200 (guasto PayPal, task separato); `INSERT IGNORE` che declassa una chiave esterna (raro).

## Prove
`Tools/Test-PayPalWebhookFlow.ps1`: 13 casi nuovi (guasto per tutta la richiesta, guasto dopo la prima lettura, rilettura persa dopo `ResolveUnknown`, allineamento con documento, ordine di un'altra riga) e riconsegna dopo il ripristino. Pin G22/G24 di `Tools/Test-PayPalPayFirst.ps1` aggiornati. Limiti: PayPal finto, MySQL usa e getta, nessuna prova su IIS. CONSEGNA SERVER SOSPESA.
