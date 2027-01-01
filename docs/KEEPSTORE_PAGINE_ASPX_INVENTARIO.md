# KEEPSTORE_PAGINE_ASPX_INVENTARIO - pagine e controlli del sito (inventario 29/11/2026)

**Aggiornamento 29/11/2026 (LEGACY-PAGES-CLEANUP-1A, PR 709):** dieci pagine senza chiamanti ritirate con il ponte 410; i vecchi export restano (chiamati dal gestionale e dai comparatori); `vetrina_interna` resta (task del PO dopo il SEO); `art_stampabile` resta (e gia un ponte).

**Aggiornamento 08/12/2026 (LEGACY-BRIDGE-QUERY-VALIDATION-1A):** i ponti `promozioni`, `promo` e `promo_in_scadenza` sostituiscono `ProcessRequest` senza il ciclo della pagina e leggono la query senza convalida: una query o un corpo con `<script>` danno il rinvio e non la pagina d'errore. Stesso difetto ancora su `search_complete`, `cambiapassword`, `pay_your_orders` (riga `QUERY-VALIDATION-OTHER-PAGES-1A`).

**Aggiornamento 08/12/2026 (PRINT-PAGE-RETIRE-1A):** `vers_stampabile` e `art_stampabile` ritirate con il si del PO («Ritirarla»): una sola direttiva sul ponte `KeepStoreRetiredProductPage` (GET/HEAD 301, altri metodi 303 verso `articolo.aspx?id=N`; id mancante o non valido 410); nessun chiamante nel sito ne nel gestionale, la scheda prodotto si stampa con il suo pulsante.

Inventario prodotto dal task `KS-GOV-TEAM-1A` (sottoagente in sola lettura, base `frontend-rebuild` 05d20c95). Serve al passaggio 1 del flusso (`docs/KEEPSTORE_TEAM_E_FLUSSO.md`): prima di toccare una pagina si confronta con le esistenti e si decide se modificarla o sostituirla. **E un controllo preliminare, non un'autorizzazione a eliminare**: zero link interni non prova che una pagina non sia usata (callback esterni, link salvati, caricamento dinamico). Ogni eliminazione e un task proprio, con il si del PO, un ponte (301/410) e prove su POST, postback, autenticazione, azienda e callback. Si aggiorna quando un task aggiunge, sostituisce o ritira una pagina.

## Inventario (Inventario pagine e controlli (sola lettura, 2026-11-29))

Totale 100 file (aspx/ashx/master/ascx, radice e sottocartelle, esclusi Tools, Bin, obj, .claude, .ai-review). Metodo: link in ingresso cercati per nome file in .vb/.aspx/.ascx/.master/.js/.config/Global.asax, **escludendo** le liste bianche `StorefrontReturnUrlPolicy.vb`, `PostLoginReturnUrlPolicy.vb`, `StorefrontCanonicalHostPolicy.vb`, `KeepStoreConsent.vb`, `KeepStoreContentSecurityPolicy.vb` (elencano molte pagine ma non sono link). Interruttori appSettings del sito: `KeepStore.StaySignedIn.Enabled`, `KeepStore.HardeningModule.Enabled`, `KeepStore.Sitemap.*`; altri interruttori sono sui dati (flag per azienda in tabella: Groupon/Coupon, feed, pixel, widget Google). Colonna prova = file:riga o conteggio link in ingresso (n. file che citano la pagina).
Date = ultimo commit (YYYY-MM-DD). "Spazio" non usato.

## Catalogo, ricerca, HOME

| file | a cosa serve | stato | prova | ultimo commit | raccomandazione |
|---|---|---|---|---|---|
| Default.aspx | HOME del negozio | ATTIVA | Page.master + 54 file | 2026-11-22 | tenere |
| articoli.aspx | catalogo, filtri, ricerca, offerte (`inpromo=1`) | ATTIVA | 39 file in ingresso | 2026-11-22 | tenere |
| articolo.aspx | scheda prodotto (PDP) | ATTIVA | 44 file in ingresso | 2026-11-22 | tenere |
| articolix.aspx | vecchia scheda articolo (HTTP 500) | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |
| compare.aspx | confronto prodotti | ATTIVA | Page.master, catalog_cart_async.aspx.vb | 2026-11-22 | tenere |
| compare-commercial-snapshot.ashx | JSON prezzi commerciali del confronto | ATTIVA | compare.aspx | 2026-10-11 | tenere |
| catalog-menu.ashx | pannelli del menu Catalogo del computer (categorie e tipologie), senza sessione, memorizzabile con la versione giusta | ATTIVA | `SiteHeader.ascx.vb` (`data-ks-menu-src`), `ks-page-flags.js` (task SITE-PERF-2B) | 2026-12-05 | tenere |
| search_suggest.aspx | suggerimenti di ricerca (JSON) | ATTIVA | Default.aspx, ks-page-flags.js, ks-shopping-guide.js | 2026-10-21 | tenere |
| search_complete.aspx | ricerca avanzata ritirata, 301 verso catalogo | PONTE | sola direttiva, classe `KeepStoreCatalogBridgePage` (App_Code/KeepStoreBridgeRedirect.vb), 301/303 anche con query sporche; 0 link | 2026-12-08 | fatto: ponte senza file .vb (QUERY-VALIDATION-OTHER-PAGES-1A) |
| promozioni.aspx | shim 301 verso `articoli.aspx?inpromo=1` | PONTE | promozioni.aspx.vb:23-24; Blueprint:524 | 2026-09-16 | tenere (ponte per segnalibri) |
| promo.aspx | ponte 301/303 verso catalogo offerte (PR 665) | PONTE | promo.aspx.vb:21-22 | 2026-11-24 | tenere |
| promo_in_scadenza.aspx | ponte 301/303 verso catalogo offerte | PONTE | promo_in_scadenza.aspx.vb:23-24 | 2026-11-24 | tenere |
| settore_disabilitato.aspx | messaggio settore non attivo | ATTIVA | articoli.aspx.vb (1 link) | 2026-02-26 | tenere |
| vers_stampabile.aspx | ponte 301 alla scheda prodotto | PONTE | nessun link (PDP usa `window.print()`), 0 risultati nei gestionali | 2026-12-08 | ritirata (PRINT-PAGE-RETIRE-1A) |
| art_stampabile.aspx | ponte 301 alla scheda prodotto | PONTE | 0 link | 2026-12-08 | ritirata (PRINT-PAGE-RETIRE-1A) |
| listino-catalogo.aspx | scarica listino/catalogo PDF e XLS | ATTIVA | KeepStoreAccountTiles.vb (tessera account) | 2026-11-24 | tenere |
| listini.aspx | gestione listini cliente (GridView, GROUP BY non rigoroso) | LEGACY | 0 link; STANDBY PO 2026-11-24 (START_HERE) | 2026-02-26 | chiedere al PO (non toccare: standby deciso) |
| Listino_Personalizzato.aspx | pagina vuota (solo content placeholder) | LEGACY | aspx 7 righe, 0 link | 2026-02-26 | eliminare con ponte |
| Setup_Listino_Personalizzato.aspx | setup listino personalizzato (SQL diretto) | LEGACY | 0 link | 2026-02-26 | chiedere al PO |
| vetrina_interna.aspx | vetrina per TV o totem: link creato dal gestionale (`frmBollini`), una scheda a tutto schermo per articolo, rotazione ogni 10 secondi | ATTIVA | aperta dal gestionale `frmBollini.vb:35,47,74` (vista `vArticolixVetrinaInterna`) | 2026-12-03 | VETRINA-INTERNA-TOTEM-1A (listino pubblico, altri con `&k=`) e VETRINA-INTERNA-REFRESH-1A (grafica TV 16:9 e totem 9:16, stile e script in `Public/assets/keepstore/`, bollini in `Public/assets/images/bollini/`, nessuna risorsa esterna) |
| lastminute.aspx | countdown JS «last minute» | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |
| wellcome.aspx | iframe sul volantino di un negozio terzo | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |
| soundmp3.aspx | pagina audio di prova | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |
| xml_banner.aspx | feed XML di banner (tabella vecchia pubblicita) | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |
| click.aspx | contatore clic banner | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |
| icecat.aspx | prova di arricchimento schede da Icecat | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |
| icecat_consult.aspx | consultazione Icecat | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |
| main.aspx | pagina testo da tabella `pagine` (CMS) | INCERTO | link da registrazione.aspx:802,819 e Coupon.master:271; non dal Page.master | 2026-02-26 | chiedere al PO |

## Carrello, checkout, ordine

| file | a cosa serve | stato | prova | ultimo commit | raccomandazione |
|---|---|---|---|---|---|
| carrello.aspx | carrello e passi di checkout | ATTIVA | 17 file in ingresso | 2026-11-23 | tenere |
| aggiungi.aspx | aggiunta al carrello (percorso storico, anche flusso Groupon) | ATTIVA | 3 file (articoli.aspx.vb ...) + carrello.aspx | 2026-11-28 | tenere |
| cart_add.aspx | aggiunta al carrello POST con CSRF (303) | ATTIVA | 7 file; cart_add.aspx.vb:17,488 | 2026-03-25 | tenere |
| cart_quantity_async.aspx | quantita carrello asincrona | ATTIVA | carrello.aspx | 2026-09-29 | tenere |
| cart_state_async.aspx | stato MiniCart asincrono | ATTIVA | Page.master, ks-minicart-quantity.js | 2026-09-28 | tenere |
| catalog_cart_async.aspx | aggiunta carrello asincrona da catalogo/HOME | ATTIVA | articoli.aspx, Default.aspx, Page.master.vb | 2026-09-02 | tenere |
| ordine.aspx | conferma e invio ordine | ATTIVA | 13 file | 2026-11-28 | tenere |
| pagamento.aspx | ritorno/sceglie pagamento dopo ordine | ATTIVA | documentidettaglio.aspx, Page.master.vb, coupon_opzioni | 2026-02-26 | tenere |
| pay_your_orders.aspx | redirect a "ordini da pagare" | PONTE | pay_your_orders.aspx.vb (ProcessRequest, 302 no-store); SiteFooter.ascx | 2026-12-08 | tenere (e sostituire il link del footer con documenti.aspx?t=4) |
| condizioni-vendita.aspx | condizioni di vendita | ATTIVA | SiteFooter.ascx, carrello.aspx | 2026-11-22 | tenere |

## Account e accesso

| file | a cosa serve | stato | prova | ultimo commit | raccomandazione |
|---|---|---|---|---|---|
| login.aspx | accesso | ATTIVA | 18 file | 2026-11-19 | tenere |
| logout.aspx | uscita | ATTIVA | Page.master.vb, KeepStoreAccountTiles.vb | 2026-11-18 | tenere |
| registrazione.aspx | registrazione nuovo cliente | ATTIVA | login.aspx, Coupon.master | 2026-11-22 | tenere |
| newsletter-conferma.aspx | conferma dell'iscrizione alla newsletter dal link dell'e-mail (pulsante, nessuna scrittura al GET); NEWSLETTER-DOUBLE-OPTIN-1A, nessuna pagina esistente faceva questo | NUOVA | NewsletterConfirmationService.vb | 2026-11-30 | tenere |
| registrazioneok.aspx | esito registrazione | ATTIVA | registrazione.aspx.vb | 2026-10-16 | tenere |
| remind.aspx | richiesta recupero password | ATTIVA | login.aspx, resetpassword | 2026-11-22 | tenere |
| resetpassword.aspx | reimposta password con codice; anche scelta della password dall'invito | ATTIVA | PasswordResetTokenService.vb, KeepStoreAccessInvite.vb | 2026-12-25 | tenere |
| invito-accesso.ashx | spedisce al cliente l'invito a scegliere la password chiesto dal gestionale (solo POST in HTTPS, senza sessione, biglietto usa e getta) | ATTIVA | gestionale, scheda «Accesso web» (`ClientiFornitori.vb`) | 2026-12-25 | tenere |
| posta-negozio.ashx | riceve dal gestionale la casella che spedisce le e-mail del negozio, la prova e salva la password cifrata; verifica e messaggio di prova (solo POST in HTTPS, senza sessione, biglietto usa e getta) | ATTIVA | gestionale, «Pannello del sito», pagina «E-mail» (da costruire) | 2026-12-27 | tenere |
| controllo-pagamenti.ashx | controllo dei pagamenti fermi: riprende, libera, avvisa il negozio (solo POST in HTTPS, senza sessione, nessun dato in ingresso o in uscita, al massimo ogni 5 minuti per azienda) | NUOVA | `ks-payment-check.js` da `Page.master` (SITE-STALLED-PAYMENTS-1A) | 2027-01-01 | tenere |
| posta-recessi.ashx | spedisce al cliente l'e-mail «pacco arrivato» o «rimborso registrato» che il negozio ha deciso dal gestionale (solo POST in HTTPS, corpo = numero del reso, una sola volta); ORDER-WITHDRAWAL-STATE-EMAIL-1A | NUOVA | gestionale, schermata «Resi» | 2026-12-28 | tenere |
| password.aspx | cambio password da collegato | ATTIVA | 9 file | 2026-11-22 | tenere |
| cambiapassword.aspx | vecchio cambio password, ora ponte | PONTE | cambiapassword.aspx.vb (ProcessRequest, 302 a password.aspx); AccountSidebar.ascx.vb lo riconosce soltanto, il link va gia a password.aspx | 2026-12-08 | fatto: ponte verso password.aspx (QUERY-VALIDATION-OTHER-PAGES-1A) |
| accessonegato.aspx | sessione scaduta / accesso negato | ATTIVA | 20 file | 2026-11-19 | tenere |
| myaccount.aspx | hub area cliente | ATTIVA | 16 file | 2026-11-22 | tenere |
| my-account-edit.aspx | modifica dati account | ATTIVA | datiutente.aspx, Page.master.vb | 2026-11-22 | tenere |
| my-account-address.aspx | indirizzi account | ATTIVA | 7 file | 2026-11-18 | tenere |
| datiutente.aspx | dati utente (1205 righe, anche profilo) | INCERTO | solo AccountSidebar.ascx.vb; sovrapposto a my-account-edit | 2026-11-22 | chiedere al PO (possibile DUPLICATO di my-account-edit) |
| wishlist.aspx | preferiti | ATTIVA | articoli.aspx.vb, Page.master.vb | 2026-11-23 | tenere |
| wishlist_add.aspx | aggiunta ai preferiti | ATTIVA | 4 file | 2026-03-25 | tenere |
| stato-riparazione.aspx | pagina del cliente con lo stato della riparazione (solo lettura, solo col codice) | ATTIVA dopo la pubblicazione | r/default.aspx, QR e messaggi del gestionale | 2026-12-28 | tenere |
| r/default.aspx | indirizzo corto: rimanda a stato-riparazione.aspx | ATTIVA dopo la pubblicazione | QR dei tagliandi del gestionale | 2026-12-28 | tenere |
| recesso.aspx | recesso online dal contratto | ATTIVA (visibile solo se accesa per azienda) | SiteFooter.ascx, documenti.aspx, documentidettaglio.aspx.vb, condizioni-vendita.aspx, OrderConfirmationEmail.vb | 2026-12-26 | tenere |
| track-your-order.aspx | traccia ordine | ATTIVA | SiteFooter.ascx | 2026-11-22 | tenere |
| consent.aspx | endpoint consenso cookie | ATTIVA | Page.master.vb, ks-consent.js; ProcessRequest consent.aspx.vb:9 | 2026-11-28 | tenere |

## Documenti

| file | a cosa serve | stato | prova | ultimo commit | raccomandazione |
|---|---|---|---|---|---|
| documenti.aspx | elenco documenti e ordini | ATTIVA | 16 file | 2026-11-22 | tenere |
| documentidettaglio.aspx | dettaglio documento e ricevuta | ATTIVA | 14 file | 2026-11-28 | tenere |

## Pagamenti

| file | a cosa serve | stato | prova | ultimo commit | raccomandazione |
|---|---|---|---|---|---|
| bancasella.aspx | avvio pagamento Banca Sella | ATTIVA | ordine.aspx.vb, documentidettaglio.aspx.vb | 2026-02-26 | tenere |
| BancaSella/comunication.aspx | notifica server Banca Sella (callback) | ATTIVA | invocata dall'esterno, 0 link interni | 2026-01-06 | tenere (endpoint esterno, mai ritirare senza avvisare) |
| BancaSella/responseClient.aspx | ritorno cliente Banca Sella | ATTIVA | invocata dall'esterno; redirect a pagamento.aspx:49 | 2026-01-06 | tenere |
| paypalpay.aspx | avvio PayPal (pay-first) | ATTIVA | ordine.aspx.vb, PayPalPayFirst.vb | 2026-11-17 | tenere |
| paypalcheckout.aspx | checkout PayPal da documento | ATTIVA | documentidettaglio.aspx.vb, ordine.aspx.vb | 2026-05-21 | tenere |
| paypalreturn.aspx | ritorno PayPal | ATTIVA | paypalcheckout.aspx.vb, PayPalPayFirst.vb | 2026-05-21 | tenere |
| paypalrecheck.aspx | ricontrollo stato PayPal | ATTIVA | 0 link interni, redirect paypalrecheck.aspx.vb:40; citata nelle policy | 2026-05-24 | tenere |
| paypalwebhook.aspx | webhook PayPal | ATTIVA | endpoint esterno, paypalwebhook.aspx.vb:221 | 2026-09-22 | tenere |

## Export, feed, comparatori

| file | a cosa serve | stato | prova | ultimo commit | raccomandazione |
|---|---|---|---|---|---|
| feed.aspx | motore feed nuovo (file pronto, XML) | ATTIVA | KeepStoreFeedService.vb; feed.aspx.vb:7 | 2026-11-25 | tenere |
| export.aspx | vecchio export comparatori | PONTE | ritirata da EXPORT-LEGACY-RETIRE-1A (27/12/2026), sostituita da `feed.aspx` | 2026-12-27 | tenere (410) |
| export_csv.aspx | vecchio export CSV | PONTE | idem | 2026-12-27 | tenere (410) |
| export_amazon.aspx | export Amazon chiuso, risponde 410 | PONTE | export_amazon.aspx.vb:9-12 | 2026-02-26 | tenere (410) |
| amazon.aspx | generatore feed Amazon (683 righe, SQL storico) | LEGACY, FERMA 503 (SITE-MARKETPLACE-PAGES-HALT-1A, 14/12/2026) | 0 link; Amazon fuori programma (PO 2026-11-25) | 2026-02-26 | per riattivarla si toglie l'override ProcessRequest; eliminare con ponte (410), chiedere al PO |
| ebay.aspx | generatore feed eBay (1082 righe) | LEGACY, FERMA 503 (SITE-MARKETPLACE-PAGES-HALT-1A, 14/12/2026) | 0 link | 2026-02-26 | per riattivarla si toglie l'override ProcessRequest; chiedere al PO |
| robots.aspx | robots.txt per host | ATTIVA | Global.asax, StorefrontSeoEndpointHandler.vb | 2026-09-18 | tenere |
| sitemap.aspx | sitemap per host | ATTIVA | Global.asax, StorefrontSeoEndpointHandler.vb; 301 a sitemap.aspx.vb:112 | 2026-02-26 | tenere |

## Servizio, informazioni, errori

| file | a cosa serve | stato | prova | ultimo commit | raccomandazione |
|---|---|---|---|---|---|
| Contattaci.aspx | contatti e modulo | ATTIVA | 13 file | 2026-11-22 | tenere |
| about.aspx | chi siamo | ATTIVA | privacy.aspx; Page.master | 2026-11-22 | tenere |
| faq.aspx | FAQ | ATTIVA | SiteFooter.ascx | 2026-11-22 | tenere |
| privacy.aspx | informativa | ATTIVA | Page.master.vb, carrello.aspx | 2026-11-22 | tenere |
| 404.aspx | pagina di errore 404 | ATTIVA | citata in web.config:80,125 (commenti: nessun loop) | 2026-11-22 | tenere |
| diagnostic.aspx | diagnostica con token fisso nel codice | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |
| barcode.ashx | immagine codice a barre | ATTIVA | coupon_esito_acquisto.aspx | 2026-02-26 | tenere (legato a coupon: STANDBY) |
| codebar.ashx | codice a barre GIF (doppione di barcode.ashx) | PONTE | ritirata il 29/11/2026: risponde sempre 410 (`App_Code/KeepStoreRetiredPage.vb`), codice tolto (task LEGACY-PAGES-CLEANUP-1A, PR 709) | 2026-11-29 | tenere il ponte |

## Coupon / Groupon (STANDBY per decisione PO: non toccare)

Interruttore: flag azienda `Groupon`/`Coupon` letto in Page.master.vb:1600,1691 (`Abilita_Groupon`); flusso Groupon in aggiungi.aspx.vb:131,154.

| file | a cosa serve | stato | prova | ultimo commit | raccomandazione |
|---|---|---|---|---|---|
| Coupon.master | master dei coupon | DORMIENTE | usata da coupon_utente, lista_coupon | 2026-10-23 | chiedere al PO |
| coupon.aspx | elenco coupon | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | coupon_dettagli.aspx, coupon_opzioni | 2026-02-26 | chiedere al PO |
| coupon_dettagli.aspx | dettaglio coupon | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | lista_coupon, coupon.aspx | 2026-02-26 | chiedere al PO |
| coupon_opzioni.aspx | opzioni acquisto coupon | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | coupon_dettagli.aspx | 2026-10-23 | chiedere al PO |
| coupon_esito_acquisto.aspx | esito acquisto coupon | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | ordine.aspx.vb, coupon_utente | 2026-06-16 | chiedere al PO |
| coupon_stampa.aspx | stampa coupon | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | coupon_esito_acquisto.aspx | 2026-02-26 | chiedere al PO |
| coupon_utente.aspx | coupon dell'utente | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | Coupon.master, coupon_esito_acquisto | 2026-02-26 | chiedere al PO |
| lista_coupon.aspx | lista coupon | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | Coupon.master | 2026-02-26 | chiedere al PO |
| ordine_coupon.aspx | ordine coupon | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | pagamento.aspx.vb, Page.master.vb | 2026-02-26 | chiedere al PO |
| carrello_groupon.aspx | carrello Groupon | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | aggiungi.aspx.vb:131-154, ok_groupon | 2026-02-26 | chiedere al PO |
| ok_groupon.aspx | esito Groupon | DORMIENTE, FERMA 503 (SITE-COUPON-PAGES-HALT-1A, 15/12/2026) | solo carrello_groupon.aspx.vb | 2026-02-26 | chiedere al PO |

## Master e controlli

| file | a cosa serve | stato | prova | ultimo commit | raccomandazione |
|---|---|---|---|---|---|
| Page.master | master unica del negozio | ATTIVA | usata da quasi tutte le pagine | 2026-11-28 | tenere |
| Public/ui/controls/SiteHeader.ascx | intestazione e menu | ATTIVA | registrata in Page.master (controllo) | 2026-11-22 | tenere |
| Public/ui/controls/SiteFooter.ascx | piede, pagamenti, link legali | ATTIVA | Page.master | 2026-11-28 | tenere |
| Public/ui/controls/MiniCart.ascx | mini carrello | ATTIVA | Page.master | 2026-10-23 | tenere |
| Public/ui/controls/ProductCard.ascx | scheda prodotto in elenco | ATTIVA | catalogo/HOME | 2026-11-21 | tenere |
| Public/ui/controls/ProductDetailView.ascx | vista dettaglio prodotto | INCERTO | non verificata la registrazione (ultimo commit 2026-05-10) | 2026-05-10 | chiedere al PO (verificare se articolo.aspx lo usa) |
| Public/ui/controls/Breadcrumb.ascx | briciole di pane | ATTIVA | catalogo/PDP (da confermare) | 2026-10-06 | tenere |
| Public/ui/controls/AccountSidebar.ascx | barra laterale area cliente | ATTIVA | pagine account | 2026-11-18 | tenere |

Nota: per i cinque controlli i "link in ingresso" si basano su registrazione `<%@ Register %>`/`LoadControl`, non cercata per nome file; la riga e deduzione dall'uso noto (controlli base). I due segnati INCERTO/da confermare vanno verificati prima di agire.

## Conteggio per stato

ATTIVA 53, PONTE 7 (search_complete, promozioni, promo, promo_in_scadenza, pay_your_orders, vers_stampabile, art_stampabile; piu export_amazon = 8), DORMIENTE 11 (coupon/Groupon), LEGACY 17, DUPLICATO 4 (cambiapassword, export, export_csv, codebar.ashx), INCERTO 3 (main, datiutente, ProductDetailView) (conteggi arrotondati sulle righe sopra; PONTE = 6 con export_amazon).

## Duplicati e legacy: proposta

| pagina | proposta |
|---|---|
| export.aspx, export_csv.aspx | sostituite da feed.aspx; eliminare con ponte 410/301 e togliere `Public/Export`: richiede il si del PO (docs: ROADMAP:31 dice "non si eliminano" finche il motore nuovo non e pronto; MASTERPLAN:142,154) |
| amazon.aspx, ebay.aspx | generatori storici fuori programma (Amazon dichiarato fuori, PO 2025-11-25); eliminare con ponte 410 dopo si del PO |
| art_stampabile.aspx | FATTO 08/12/2026: ponte 301 alla scheda prodotto (PRINT-PAGE-RETIRE-1A) |
| cambiapassword.aspx | sostituire con password.aspx (togliere il riferimento in AccountSidebar.ascx.vb) |
| codebar.ashx | duplicato di barcode.ashx: eliminare |
| articolix.aspx | rotta (500): ponte 301 verso articolo.aspx, chiedere al PO |
| lastminute, wellcome, soundmp3, vetrina_interna, Listino_Personalizzato | scarti senza link: eliminare con ponte 404/410 |
| diagnostic.aspx | token fisso nel codice: eliminare (e un rischio se qualcuno imposta il token) |
| xml_banner.aspx + click.aspx, icecat.aspx + icecat_consult.aspx, Setup_Listino_Personalizzato.aspx | senza link: chiedere al PO |
| listini.aspx | STANDBY deciso dal PO il 2026-11-24: non toccare |
| datiutente.aspx vs my-account-edit.aspx | possibile sovrapposizione: chiedere al PO |

## Gia ritirate secondo i documenti (non rifare)

- `promozioni.aspx` ritirata come UI e ridotta a shim 301 (Blueprint 524; AI_ASSISTED_SEARCH_BLUEPRINT:183).
- `promo.aspx` e `promo_in_scadenza.aspx` ponti 301/303 (PR 665, MASTERPLAN:334-336).
- `export_amazon.aspx` 410 (PR 687, ROADMAP:216); `import_amazon.asp.vb` residuo non compilato, da cancellare con si del PO (MASTERPLAN:196,202).
- `search_complete.aspx` ricerca avanzata ritirata e ponte 301 (PR 500); dal QUERY-VALIDATION-OTHER-PAGES-1A e una sola direttiva senza file .vb.
- `rettificaMagazzino.aspx`: gia cancellata, risponde 404 (PR 501, START_HERE); non e piu nell'elenco.
- `listini.aspx`: NON ritirata, in standby (START_HERE, ROADMAP:301, MASTERPLAN:294).
- Coupon/Groupon: STANDBY (AGENTS.md); nessun lavoro finche il PO non autorizza.
- Vecchi `export.aspx`/`export_csv.aspx`: restano fino a decisione PO (EXPORT_FEED_ENGINE.md:39, MASTERPLAN:142).
