# Decisione ORDER-DETAIL-PAYMENT-HERO-1A — intestazione del dettaglio ordine dallo stato del pagamento

Livello L; ChatGPT xhigh; revisore Opus; esecutore Opus 5.5. Base stable 1a942c1b. Testi approvati dal PO il 12/12/2026 (tabella del revisore Opus, «Ordine annullato» vince anche se pagato).

## Punti
- Stati 1 e 5 non sono «in verifica» (ChatGPT e Opus BLOCCANTE; `ordine.aspx.vb:617-627`: 1 = da pagare online o incasso in corso o PayPal PENDING, 5 = pagamento successivo disponibile): ACCOLTO, 1 e Pagato=2 «Pagamento da confermare», 5 «Pagamento da completare"; etichette 1/5 della panoramica allineate («Da confermare», «Da completare»).
- Stato 3 «in attesa di pagamento» falso per il pay-first rifiutato (Opus): ACCOLTO, titolo sul pagamento.
- Seconda spunta verde e colori del kicker fissi (BLOCCANTE): ACCOLTO, classe di stato su `.ks-confirm-hero`, icona dal risolutore con `aria-hidden`, regole in order-ui.css (buster nuovo; Test-OrderProgress e Test-OrderRemotePayment adattati al buster).
- Stato sconosciuto: ChatGPT BLOCCANTE, Opus CONSIGLIATO (nessuno scrive fuori 0-5): ACCOLTO come neutro («Riepilogo ordine»).
- Stato 0 non prova un metodo offline (ordine del gestionale pagato a distanza, ritorno prima della chiamata server-to-server): resta «come oggi» per decisione del PO (bonifico/contrassegno); l'avviso in alto con `payreturn=ok` continua a dire che si sta verificando. LIMITE dichiarato.
- Avviso sopra l'hero dalla sola querystring (CONSIGLIATO): ACCOLTO, il testo segue lo stato risolto nel binding (`OnPreLoad`), `payreturn` decide solo se mostrarlo.
- Esito testuale prima del pagato e stampato senza codifica (`documentidettaglio.aspx:133`, testo della banca esterno): ACCOLTO, pagato prima dell'esito e `HtmlEncode`.
- Il risolutore va valutato nelle espressioni di binding, non in `Page_Load`/`DataBound` (ChatGPT, Opus): ACCOLTO.
- Testi tecnici di `UltimoEsitoPagamentoWeb` in parole per il cliente: RIMANDATO (perimetro, il PO non l'ha chiesto); la codifica si fa ora.
- KeepStoreRepository2 non in locale: limite.

## Piano e manifest
`App_Code/KeepStoreOrderHeroState.vb` (nuovo, risolutore puro: Pagato, StatoPagamentoWeb, StatiId, contesto post-ordine -> tipo, classe, icona, badge, titolo, testo, avviso); `documentidettaglio.aspx` (hero, `HtmlEncode` dell'esito, buster); `documentidettaglio.aspx.vb` (funzioni hero via risolutore, avviso, etichette 1/5, pagato prima dell'esito); `Public/assets/keepstore/css/order-ui.css` (stati); `Tools/Test-OrderDetailPaymentHero.ps1` (nuovo); Test-OrderProgress e Test-OrderRemotePayment (buster). Documenti.

## Oracolo e mutazioni
Unitario sul risolutore compilato: matrice Pagato {0,1,2} x stato {0..5, 9} x StatiId {1,3} x contesto {si,no} con le attese della tabella approvata; statico (hero e avviso usano il risolutore, nessun `Request` nel risolutore, icona non fissa nel markup, esito codificato, CSS per ogni classe). Mutazioni: M1 annullato non vince; M2 Pagato<>0 = pagato; M3 sconosciuto = confermato; M4 avviso dalla querystring; M5 spunta fissa nel disegno; M6 esito prima del pagato. Rendering a 390 px sul LAB con un documento di prova se disponibile.

## Successo e limiti
Nessun «Ordine confermato» con pagamento non riuscito/annullato/da confermare/da completare. Limiti: stato 0 = come oggi; testi tecnici dell'esito invariati (solo codificati).

## Esito

A, SOURCE (12/12/2026). Test-OrderDetailPaymentHero rosso sulla stable 1a942c1b (S01-S12), verde dopo; 7 mutazioni rosse. Correlati verdi: OrderProgress (28 mutanti), OrderProgressLayout, OrderRemotePayment (53 mutanti), OrderRemotePaymentLayout, MetaPixelConsent, SessionExpiredNotice e altri; Test-AccountLayout (Dashboard ACTIVE_COUNT 11) fallisce identico sulla stable: aggiunto ai fallimenti noti. Non pubblicato.
