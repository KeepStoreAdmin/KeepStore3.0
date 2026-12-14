# PAYPAL-PAYFIRST-EMAIL-SERVER-1A - decisione (14/12/2026)

## Fatto
Negli ordini pay-first la conferma d'ordine parte dal server: dal webhook dopo aver allineato il tentativo, dal ricontrollo del pagamento (anche per un ordine gia pagato con invio ancora dovuto) e dal ritorno del cliente. Una sola volta: `PayPalPaymentAttempts.ClaimOrderEmail` porta `UltimoEsito` da `EMAIL_DUE` (conclusione del sito) o `WEBHOOK` a `EMAIL_CLAIMED`, solo con documento dell'azienda pagato con quella capture.

- La composizione sta in `App_Code/OrderConfirmationEmail.vb` (spostata da `ordine.aspx.vb`; per l'ordine normale riceve dalla sessione gli stessi ingressi di prima: confronto identico byte per byte).
- `App_Code/PayPalPayFirstOrderEmail.vb` legge tutto dal documento: azienda, destinatario, indirizzo (`documenti.DestinazioneMerci`, ripiego sulla rubrica), note codificate, modo IVA dell'account, collegamenti e immagini sul sito dell'azienda.
- Il messaggio si compone prima della presa: un errore di composizione non brucia l'invio. L'esito dell'e-mail non cambia la risposta a PayPal.
- Nessuna modifica di schema, database o `web.config`.

## Scelte scartate
Richiamare `ordine.aspx` dal webhook (serve la sessione del cliente); far creare al webhook una pagina ordine; inviare i tentativi conclusi prima di questo task (vuoti o `EMAIL_AFTER_WEBHOOK`: nessuna e-mail a posteriori).

## Limiti noti
- Al piu un tentativo d'invio: un errore SMTP o un arresto dopo la presa perde l'e-mail (resta la riga nel registro `ordine-email`).
- Nessuna e-mail se l'account non e piu valido per l'azienda (la presa resta libera), se l'azienda non ha un sito (`URL1`/`URL2`) o se l'incasso e fatto a mano dal cruscotto (`CAPTURED_ORPHAN`, `UNKNOWN`).
- Il webhook attende l'invio SMTP (tempo massimo del profilo e-mail dell'azienda).
- `ordine.aspx` nel pay-first e provata sui sorgenti; l'invio e provato con un trasporto finto. Nessuna e-mail o pagamento reale.

## Da pubblicare (tutti insieme, riavvio dell'applicazione)
`App_Code/OrderConfirmationEmail.vb`, `App_Code/PayPalPayFirstOrderEmail.vb`, `App_Code/PayPalPaymentAttempts.vb`, `App_Code/PayPalPayFirstFinish.vb`, `App_Code/PayPalPayFirstRecovery.vb`, `App_Code/PayPalPaymentState.vb`, `ordine.aspx.vb`, `paypalwebhook.aspx.vb`. Comprende i file di PAYPAL-WEBHOOK-CAPTURE-EVENT-1A e -PAYFIRST-1A. CONSEGNA SERVER SOSPESA.
