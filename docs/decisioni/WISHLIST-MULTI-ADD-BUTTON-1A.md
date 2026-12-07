# Decisione WISHLIST-MULTI-ADD-BUTTON-1A (livello S, stable 17c6ac47)

Revisioni: ChatGPT xhigh (risposta-chatgpt.txt), revisore Opus (livello S). Ogni punto verificato sul codice o sul LAB.

## Punti
- A (Button con lo stesso ID, `OnClick`, `CausesValidation="false"`, `UseSubmitBehavior="true"`, gestore `EventArgs`): ACCOLTO da entrambi; il gestore non usa `e` (`wishlist.aspx.vb:399`); nessun CSS/JS tratta il controllo come immagine (Opus). `CausesValidation="false"` decisivo: validatori sulla quantita in ogni riga (`wishlist.aspx:225-226`), mutante M1.
- B (Invio): BLOCCANTE di ChatGPT declassato con misura: l'Invio nella quantita va al primo submit del modulo, `btnSearch` dell'intestazione (`SiteHeader.ascx:83`, `ks-page-flags.js:802`), oggi come domani. Misura LAB sulla stable: quantita a fuoco, Invio -> `/articoli.aspx`, carrello invariato (L06 verde sulla stable). Il test L06 lo ripete sul candidato. Il difetto in se (quantita e spunte perse, come nel catalogo prima di CATALOG-QTY-ENTER-1A) e preesistente: RIMANDATO, nuova riga WISHLIST-QTY-ENTER-1A.
- C (testo leggibile): ACCOLTO come verifica. Un `input type=submit` non va a capo da solo (Opus), margine ~0 a 320 px. L02 controlla `scrollWidth <= clientWidth`; se fallisce, una regola `white-space: normal` locale in `wishlist.aspx` (nessun file CSS nuovo).
- D (POST dei test): ACCOLTO; `KeepStoreLabSiteHttp.ps1:50` scarta i submit, quindi in `Test-WishlistUnavailableBuy.ps1:215/:223` si invia `name = value` del pulsante.
- Qnt decimale: ACCOLTO (ChatGPT), Opus lo smentisce sul regex: risolto con `CAST(Qnt AS DECIMAL(18,4))` nel test.
- Prova con due righe e quantita diverse (ChatGPT CONSIGLIATO, Opus OPZIONALE): ACCOLTO, L04 aggiunge 20063 x2 e 14147 x1 (nome con & e virgolette).
- Wishlist vuota senza messaggio: RIMANDATO, gia in WISHLIST-FORM-STATE-1A.
- Doppio invio: invariato rispetto all'ImageButton (nessuno dei due si spegne al clic): SCARTATO dal task.
- Regola morta `account-ui.css:131-143` (`ks-page-wishlist`): SCARTATO, nessun effetto oggi.

## Piano e manifest
`wishlist.aspx` (Button), `wishlist.aspx.vb` (firma), `Tools/Test-WishlistMultiAddButton.ps1` (nuovo), `Tools/Test-WishlistUnavailableBuy.ps1` (due POST), documenti.

## Oracolo
Sorgente S01-S02 con 4 mutanti (validazione, gestore, testo, firma). LAB 320/1280/390: L01 submit con testo e nessuna immagine, L02 44 px e testo intero, L03 tocco senza spunte -> messaggio, L06 Invio -> carrello invariato, L04 due spunte -> carrello esatto, L05 ripristino. Stable: rossi S01, S02, L01 (3 larghezze); verdi L03, L04, L06 (equivalenza del comportamento). Mutante LAB: `CausesValidation` tolto.

## Successo e limiti
Test verde sul candidato, Test-WishlistUnavailableBuy -Lab verde. Limiti: Safari/VoiceOver non provati; zoom del testo non provato.
