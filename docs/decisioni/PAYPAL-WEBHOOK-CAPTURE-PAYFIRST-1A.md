# PAYPAL-WEBHOOK-CAPTURE-PAYFIRST-1A - decisione (13/12/2026)

## Fatto
Gli eventi `PAYMENT.CAPTURE.*` degli ordini con tentativo pay-first (intent AUTHORIZE) non ricevono piu `409 EVENT_MISMATCH`: seguono lo stesso percorso degli altri ordini (rilettura dell'ordine su PayPal), con il validatore della conclusione (`CheckApprovedAuthorizeOrder`) piu id dell'autorizzazione registrata, importo e valuta della capture, e coerenza fra riga PayPal e tentativo (`409 ATTEMPT_MISMATCH`).

- Il tentativo si allinea solo dopo il documento: un incasso `COMPLETED` lo conclude solo se il documento ha `Pagato=1` e il marcatore di quella capture; altrimenti `500` e PayPal ripete.
- Un evento arrivato mentre la riga PayPal non era ancora leggibile non conclude un tentativo che ha gia un documento (`500`).
- E-mail di conferma: se chiude il webhook, la prende una volta sola `ordine.aspx` al ritorno del cliente (`WEBHOOK` -> `EMAIL_AFTER_WEBHOOK`), sia a tentativo gia concluso sia durante l'incasso.

## Scelte scartate
Fidarsi dell'evento senza `payee` (la prova e l'ordine riletto). Invio dell'e-mail dal webhook (l'indirizzo scelto sta nella sessione del cliente).

## Limiti noti
- Nessuna e-mail se il cliente non torna sulla pagina dell'ordine dopo una chiusura del webhook (per esempio capture `PENDING` poi `COMPLETED`), ne quando chiude il ricontrollo del pagamento (preesistente).
- La presa dell'e-mail non si ripete se l'invio SMTP fallisce (come per ogni ordine).
- Un incasso fatto a mano dal cruscotto PayPal su un'autorizzazione che il sito sta annullando viene segnato `CAPTURED_ORPHAN` (riconciliazione a mano), anche se il documento risulta pagato.
- Eventi di rimborso non gestiti; forma reale di evento e ordine non provabile senza un pagamento vero (in caso di differenze il webhook non scrive nulla).

## Da pubblicare
`paypalwebhook.aspx.vb`, `ordine.aspx.vb`, `App_Code/PayPalPayFirstRecovery.vb`, `App_Code/PayPalPaymentAttempts.vb` (riavvio dell'applicazione). Contiene anche il file di PAYPAL-WEBHOOK-CAPTURE-EVENT-1A. CONSEGNA SERVER SOSPESA.
