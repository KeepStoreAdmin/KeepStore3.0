# Decisione PDP-ADD-OPENS-MINICART-1A (05/12/2026)

Livello L (aggiunta al carrello dalla scheda), ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5. Base e2031d6d. Misura: `01-misure.txt` (scheda: cassetto chiuso, solo messaggio; catalogo: cassetto aperto, fuoco su «Chiudi»).

| Punto | Esito | Prova |
| --- | --- | --- |
| Segnale dedicato, non `kind` (entrambi BLOCCANTE) | ACCOLTO | `single`/`multi` nascono anche da `aggiungi.aspx.vb:93`, `articoli.aspx.vb:2267` (delta negativi `:2400`) e ritorno su `carrello.aspx` (`StorefrontReturnUrlPolicy.vb:164`). Nuova sessione `ks_cart_feedback_open` = `main` (cart-set, aumento, `IsPdpReturnFor`) o `bundle` (bundle riuscito, ritorno `articolo.aspx`); tolta in entrambe le pulizie e scritta/tolta anche nel ramo bundle (Opus c3) |
| Attributo solo se messaggio visibile e pagina `articolo.aspx`; tolto all'inizio di `BindCartFeedback` (Opus D1, D9: attributi del Panel nel ViewState) | ACCOLTO | `Page.master.vb:2255`, `Request.FilePath` |
| Apertura confermata da `shown.bs.offcanvas` monouso registrato prima di `show()`; solo li si chiude il messaggio (entrambi BLOCCANTE) | ACCOLTO | Bootstrap 5.2+: `.show` dopo la transizione, `show()` annullabile. Senza cassetto o senza Bootstrap il messaggio resta |
| Nessuna apertura se la pagina torna dalla cronologia (Opus D2, C1) | ACCOLTO | la scheda non e `no-store` (`Page.master.vb:247`); `historyRestored()` esiste (`keepstore-cart-state.js:325`) |
| Apertura alla `load`, dopo il ripristino dello scroll (Opus D6, ChatGPT 1: precaricamento `z-index:12000`) | ACCOLTO | `restoreCartReturnScroll` riceve una funzione da chiamare dopo lo scroll |
| Ritorno del fuoco: bundle -> pulsante del bundle; poi CTA della barra se visibile; poi pulsante principale se usabile; altrimenti nessuno (ChatGPT BLOCCANTE, Opus CONSIGLIATO) | ACCOLTO | la barra chiama `main.click()` (`ks-pdp-buybar.js:84`): non serve un'origine salvata nel browser (Opus) |
| Conferma nel cassetto: titolo del messaggio in `[data-ks-mini-quantity-status]` (`textContent`, `data-state="saved"`), svuotata alla chiusura (entrambi) | ACCOLTO | regione `status` vuota `MiniCart.ascx:11`; stile gia presente `minicart-ui.css:382-384` |
| Successo dopo un tentativo fallito: togliere `cartfeedback` dal ritorno (Opus D7) | ACCOLTO | `Page.master.vb:1119` ritorno = `RawUrl`; `articolo.aspx.vb:211` mostrerebbe «non acquistabile» accanto al cassetto. Solo i due ritorni di successo (singolo e bundle) |
| Test che fissano la versione dello script (Opus C5) | ACCOLTO | `Test-PdpUx2A.ps1:87`, `Test-HomeRedesign2C.ps1:88` accettano anche la nuova |
| Banner dei cookie: aprire comunque (entrambi: nessun conflitto, `z-index` 1040 < 2000, nessun fuoco automatico) | ACCOLTO | `ks-consent.css:7`, `ks-consent.js:19-25`; non e una decisione commerciale |
| Limitare alla scheda (H1-b) | ACCOLTO | perimetro del task; H1-a SCARTATA (falsi positivi) |
| H2 aggiunta asincrona | SCARTATO | delta contro quantita assoluta, nessun beneficio in piu (entrambi) |
| Cassetto con piu di 10 righe; cassetto aperto da BFCache | RIMANDATO/ACCETTATO | nota «Mostrate N di M» gia presente; il catalogo si comporta gia cosi |
| Prova con lettore di schermo vero | LIMITE | albero di accessibilita di Edge (regione `status` e fuoco), nessun NVDA/VoiceOver |

Piano: `cart_add.aspx.vb` (segnale, pulizie, ritorno senza `cartfeedback`), `Page.master.vb` (attributo `data-ks-cart-feedback-open`), `keepstore-cart-state.js` (apertura dopo lo scroll, conferma, fuoco), `Page.master` (versione dello script).
Manifest: i quattro file, `Tools/Test-PdpAddOpensMiniCart.ps1` (nuovo), `Tools/Test-PdpUx2A.ps1`, `Tools/Test-HomeRedesign2C.ps1`, registro, Masterplan, `docs/decisioni/PDP-ADD-OPENS-MINICART-1A.md`.
Oracolo: sorgente + LAB (390 e 1280: «Acquista» -> cassetto aperto, riga con id/TCid/quantita giusti, conferma nel cassetto, messaggio chiuso, fuoco su «Chiudi»; Esc -> fuoco sul pulsante; scroll non nullo conservato; barra a 390; bundle; quantita uguale e diminuzione senza cassetto; ricarica e indietro senza cassetto; `show.bs.offcanvas` annullato -> messaggio resta; fallimento poi successo senza banner rosso).
Mutazioni: M01 segnale anche per `unchanged`, M02 apertura senza controllo della cronologia, M03 messaggio chiuso prima di `shown`, M04 attributo non tolto all'inizio, M05 `cartfeedback` non tolto.
Successo: test nuovo verde (rosso prima), correlati senza fallimenti nuovi, CI e precompilazione verdi. Limiti: LAB azienda 1, nessun lettore di schermo vero.

## Esito

A (SOURCE, non pubblicato). `Tools/Test-PdpAddOpensMiniCart.ps1` rosso sulla stable (5 controlli su 5), verde dopo: 5 controlli e 5 mutanti uccisi, LAB 29 controlli a 1280 e 390 con clic veri. Test adeguati: `Test-CartFeedbackKind` e `Test-SideCartQtyStepper` (nuova firma di `StoreStandardFeedback`), `Test-PdpUx2A` e `Test-HomeRedesign2C` (versione dello script). Nel browser senza finestra una pagina `hidden` ferma `requestAnimationFrame` e l'animazione della barra non finisce: il test porta la pagina in primo piano e spegne l'animazione. Correlati: 19 test, nessun fallimento nuovo (`Test-GoogleStoreWidget` fallisce identico sulla stable, aggiunto ai fallimenti noti). Limiti: LAB azienda 1, nessun lettore di schermo vero; se la `load` arriva dopo 5,8 s (messaggio gia chiuso) il cassetto non si apre e resta il comportamento di prima.
