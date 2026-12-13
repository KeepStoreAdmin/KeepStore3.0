# PAYPAL-WEBHOOK-CAPTURE-EVENT-1A - decisione (13/12/2026)

## Fatto
Gli eventi `PAYMENT.CAPTURE.*` degli ordini con documento e **senza** tentativo pay-first non sono piu la prova: il webhook rilegge l'ordine su PayPal, lo valida in modo stretto (come per `CHECKOUT.ORDER.APPROVED`), confronta l'id della capture e applica lo stato letto. Lettura non riuscita, capture non ancora visibile o ordine indietro rispetto all'evento: 503, nessuna scrittura, PayPal rimanda. `payee` assente nell'evento ammesso, presente ma diverso 409.

## Seguito: PAYPAL-WEBHOOK-CAPTURE-PAYFIRST-1A (PROPOSTA)
Ordini con tentativo pay-first (intent AUTHORIZE): l'evento senza `payee` riceve ancora 409; oggi li chiudono il ritorno del cliente e il ricontrollo del pagamento. Da decidere insieme:
- validatore dell'ordine AUTHORIZE (`CheckApprovedAuthorizeOrder`), non quello CAPTURE;
- ordine fra webhook e conclusione: se il webhook arriva prima, la e-mail di conferma dell'ordine non deve perdersi;
- tentativo allineato solo dopo che il documento risulta pagato.

## Limiti noti, gia presenti prima
Nessuna e-mail se un ordine pay-first e completato dal ricontrollo; errore 500 ripetuto in caso di doppio incasso dello stesso ordine; eventi di rimborso non gestiti; la forma reale di evento e ordine non e provabile senza un pagamento vero (in caso di differenze il webhook non scrive nulla).
