# PAYPAL-WEBHOOK-CAPTURE-EVENT-1A - decisione (13/12/2026)

## Fatto
Gli eventi `PAYMENT.CAPTURE.*` degli ordini con documento e **senza** tentativo pay-first non sono piu la prova: il webhook rilegge l'ordine su PayPal, lo valida in modo stretto (come per `CHECKOUT.ORDER.APPROVED`), confronta l'id della capture e applica lo stato letto. Lettura non riuscita, capture non ancora visibile o ordine indietro rispetto all'evento: 503, nessuna scrittura, PayPal rimanda. `payee` assente nell'evento ammesso, presente ma diverso 409.

## Seguito
Ordini con tentativo pay-first: fatti con [PAYPAL-WEBHOOK-CAPTURE-PAYFIRST-1A](PAYPAL-WEBHOOK-CAPTURE-PAYFIRST-1A.md).

## Limiti noti, gia presenti prima
Nessuna e-mail se un ordine pay-first e completato dal ricontrollo; errore 500 ripetuto in caso di doppio incasso dello stesso ordine; eventi di rimborso non gestiti; la forma reale di evento e ordine non e provabile senza un pagamento vero (in caso di differenze il webhook non scrive nulla).
