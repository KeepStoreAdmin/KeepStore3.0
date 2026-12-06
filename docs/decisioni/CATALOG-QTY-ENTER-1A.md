scelte: livello L (catalogo, carrello vicino), ChatGPT xhigh, revisore Opus, esecutore Opus 5.5.

# CATALOG-QTY-ENTER-1A - decisione

## Fatto (misurato sul LAB, stable e0f14581)
Invio nella quantita di una scheda (spuntata o no, anche «abc»), sulla spunta della scheda o su «Solo disponibili» spuntata (sopra 1200 px): il browser fa l'invio implicito con il primo pulsante del modulo, `btnSearch` dell'intestazione; `ks-page-flags.js:802-806` lo prende e `resolveSearch` con ricerca vuota va a `buildCatalogUrl` = solo il reparto: filtri, spunte e quantita persi, carrello invariato. «+»/«-» e prezzi (DefaultButton) gia corretti.

## Punti
- ChatGPT H2 (Invio consumato, nessuna mutazione implicita del carrello): ACCOLTO, con Opus. H1 (Invio = Aggiungi selezionati) SCARTATO: con Invio in una riga non spuntata aggiungerebbe le altre righe (`articoli.aspx.vb:2140-2181` usa solo isSelected), la quantita e un obiettivo e puo ridurre, e un doppio Invio esporrebbe il resto aperto del registro.
- Opus BLOCCANTE «condizioni prima del preventDefault»: ACCOLTO. Riconosco il bersaglio, poi preventDefault sempre (anche repeat, Maiusc, Ctrl, Alt); escono solo isComposing/keyCode 229.
- Opus: «Solo disponibili» nello stesso task, Invio consumato (non = clic, AutoPostBack naviga subito; Spazio la cambia gia): ACCOLTO. Selettore `[data-ks-batch-key="disponibile"] input[type=checkbox]` (l'attributo sta sullo span, `articoli.aspx:137`).
- Opus: CssClass va sullo span, la casella e `input[type=checkbox]`: VERIFICATO (`ProductCard.ascx:61`, `articoli.aspx:451`). Selettore per le due strutture: `.card-product .ks-card-purchase-actions` e `.card-product .ks-catalog-card-actions`, ciascuna con `input.ks-qty` e `input[type=checkbox]`, con `matches` (niente `:is`).
- Un solo ascoltatore keydown in bolla su `#ksCatalogPage`, agganciato una volta (attributo di guardia), fuori da wireUpdatePanel; esce se defaultPrevented (ricerca nei filtri, pannello telefono in cattura). Quantita: normalizeQty sull'Invio (come al blur).
- Versione: nuovo `?v=20261206-catalog-qty-enter-1a` solo per catalog-product-flow.js (`articoli.aspx:630`); `Test-CatalogUnavailableBuy.ps1:73` controlla lo script con una versione qualunque `?v=AAAAMMGG-`, il resto resta su `$ver` (HOME/PDP/confronto invariati). Nessun sessionStorage nuovo (Test-CookieCatalog 0,1).
- enterkeyhint, doppio percorso di btnSearch: RIMANDATI (OPZIONALE, task separato).
- H4 senza JavaScript: NON VERIFICABILE e non cambia la scelta.

## Manifest
`Public/assets/keepstore/js/catalog-product-flow.js`, `articoli.aspx` (solo il ?v=), `Tools/Test-CatalogUnavailableBuy.ps1`, nuovo `Tools/Test-CatalogQtyEnter.ps1`, documenti (registro, Masterplan, `docs/decisioni/CATALOG-QTY-ENTER-1A.md`).

## Oracolo (rosso sulla stable)
Sorgente con mutanti: niente preventDefault; uscita su repeat o su shiftKey prima del preventDefault; selettore solo ProductCard; casella con `.form-check-input`; ascoltatore su ogni input; versione non cambiata.
LAB `?st=11&disponibile=1` a 1280: Invio (singolo, ripetuto, con Maiusc) nella quantita spuntata e non spuntata, sulla spunta, su «Solo disponibili» spuntata, e nella scheda di ripiego iniettata: stessa pagina (timeOrigin), stesso URL, spunte e quantita invariate («abc» -> 1), nessun POST/navigazione, carrello invariato. Controlli che restano: ricerca dell'intestazione con Invio va ai risultati, Invio nel prezzo applica il filtro, Invio su «+» incrementa, clic su «Aggiungi selezionati» aggiunge.

## Successo e limiti
Successo: oracolo verde, rosso sulla stable, test correlati senza nuovi fallimenti, CI verde. Limiti: provato su Chromium desktop; sul telefono Invio quasi non esiste (tastierino numerico), H2 lo copre comunque; Firefox/Safari non provati (stesso modello di eventi).

## Esito
A, SOURCE. `Tools/Test-CatalogQtyEnter.ps1` rosso sulla stable (8 fallimenti LAB), verde dopo (sorgente, 8 mutanti, 9 casi LAB); test correlati senza nuovi fallimenti (CatalogPdpShoppingContinuity e FocusVisible gia in baseline); CatalogUnavailableBuy, CatalogMultiselectKeep e SitePerf2C -Lab verdi. Non pubblicato: `Public/assets/keepstore/js/catalog-product-flow.js`, `articoli.aspx`.
