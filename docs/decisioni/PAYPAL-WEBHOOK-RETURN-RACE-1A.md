# PAYPAL-WEBHOOK-RETURN-RACE-1A - decisione (15/12/2026)

## Fatto
Il caso intermittente `approved_webhook_return_concurrent` aveva due cause distinte.

1. **Ambiente di prova.** Il MySQL usa e getta su named pipe con `Pooling=false` rifiuta a volte la connessione quando due richieste partono insieme (`Unable to connect to any of the specified MySQL hosts`): 9 fallimenti su 1000 gare senza pool, 0 su 400 con il pool gia aperto. Il test ora usa `Pooling=true;Minimum Pool Size=12`.
2. **Difetto del sito**, riprodotto forzando l'ordine delle due richieste: chi arrivava secondo su `TryBeginCapture` (o riceveva da PayPal il rifiuto della seconda capture) trattava l'incasso come fallito: il cliente tornava con `payreturn=ko` (lancio web non chiuso, niente invito Recensioni Google) e il webhook rispondeva 409.

Ora:
- `paypalreturn.aspx.vb` e `paypalcheckout.aspx.vb` rileggono il documento dell'utente: `ok` e lancio chiuso solo se esiste ed e pagato; altrimenti come prima.
- `paypalwebhook.aspx.vb` rilegge l'ordine su PayPal, lo valida e, solo con un incasso presente, applica lo stato con l'evento; 200 solo se l'applicazione riesce.

## Scelte scartate
Rispondere 200 nel webhook perche il documento risulta pagato (puo averlo pagato un altro incasso: PayPal smetterebbe di ritentare); cambiare `TryBeginCapture` nel repository (la rilettura basta).

## Limiti noti
- Se l'altro percorso non ha ancora concluso quando il secondo rilegge, resta `ko`/409: PayPal ripete il webhook e il dettaglio ordine segue lo stato del database.
- PayPal finto: nessun pagamento reale, nessuna prova su IIS.
- Fuori perimetro (task separato): un errore di database in `LoadForSystemByOrderId` puo far rispondere 202 `UNKNOWN_TRANSACTION` a un evento pay-first, che PayPal non rimanda.

## Prove
`Tools/Test-PayPalWebhookFlow.ps1`: 14 casi di gara (6 rossi prima della correzione) con le asserzioni su stato, evento e chiusura del lancio; 5 mutazioni sul meccanismo tutte rosse, 3 giri verdi. `Tools/Test-OrderRemotePayment.ps1` conta ora quattro chiusure del lancio nel checkout, tutte protette da `viaLaunch`.

## Da pubblicare
`paypalreturn.aspx.vb`, `paypalcheckout.aspx.vb` (usano solo funzioni gia esistenti) e `paypalwebhook.aspx.vb` (che va copiato **insieme** al gruppo di PAYPAL-PAYFIRST-EMAIL-SERVER-1A, non ancora pubblicato). CONSEGNA SERVER SOSPESA.
