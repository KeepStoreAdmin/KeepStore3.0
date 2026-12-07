# Decisione WISHLIST-QTY-ENTER-1A (livello S, stable 3813fc6f)

Revisioni: ChatGPT xhigh (risposta-chatgpt.txt), revisore Opus livello S (SICURO). Ogni punto verificato sul codice o sul LAB.

## Punti
- Piano A (script in linea dopo la GridView, un `keydown` sulla tabella, Invio consumato su `td.wishlist-item_action input.ks-qty` e `input[type=checkbox]`, uscite solo per composizione/229/defaultPrevented): ACCOLTO da entrambi. Nessun altro gestore della pagina agisce prima (Opus: main.js/shop.js senza keydown, ks-page-flags.js solo sull'input e sul pulsante della ricerca). CSP: `'unsafe-inline'` ripetuto in ogni `script-src` (`KeepStoreContentSecurityPolicy.vb:16`, `:58`).
- `keypress` da consumare: SCARTATO (Opus): con `preventDefault` sul keydown il browser non genera keypress ne invio implicito.
- Nessuna normalizzazione della quantita (diversamente dal catalogo): ACCOLTO, il server valida 1-9999 intero (`wishlist.aspx.vb:295`, `:418`).
- Tabella assente (wishlist vuota, `phTable` nascosto): il controllo `if (!table ...) return` in S01; script dentro il PlaceHolder, quindi non scritto se vuoto. Pager = postback completo, lo script si riaggancia.
- Oracolo (ChatGPT + Opus): ACCOLTI quantita 3 / vuota / «abc», Invio ripetuto, Maiusc e Ctrl, casella spuntata e non spuntata, fuoco conservato, Spazio che cambia ancora la casella, Invio sul carrello della riga che aggiunge (L06), Invio su «Aggiungi selezionati» che aggiunge (L03), ricerca dell'intestazione (L02); mutanti 5 (anche solo quantita e tutti gli input). Contraddizione del testo della proposta (riga 20): corretta, S01 vuole il riconoscimento del bersaglio prima di preventDefault.
- L06 di `Test-WishlistMultiAddButton.ps1` non controllava l'URL: ACCOLTO, ora vuole `/wishlist.aspx`.
- Limite del telefono: corretto (ChatGPT e Opus): la quantita non ha `inputmode`, esce la tastiera completa con «Vai» (keydown 13, bloccato); tastiere IME con 229 restano un rischio residuo, come nel catalogo.
- Effetto sui validatori (Opus): con quantita vuota oggi il keypress del validatore mostra «!»; dopo, Invio non fa nulla e il «!» compare al clic. Accettato, il server valida.
- `EmptyDataTemplate` dentro GridView3 (Opus): fuori perimetro, nessun effetto.

## Manifest
`wishlist.aspx` (solo lo script), `Tools/Test-WishlistQtyEnter.ps1` (nuovo), `Tools/Test-WishlistMultiAddButton.ps1` (L06 con l'URL), documenti.

## Oracolo
Rosso sulla stable: S01 e tutti i casi L01 (Invio -> `/articoli.aspx`); verdi sulla stable L02, L03, L05, L06. Mutante LAB: selettore su tutti gli input (L06 deve fallire).

## Successo e limiti
Test verde sul candidato, test correlati senza nuovi fallimenti. Limiti: Chromium (CDP); IME con 229; senza JavaScript resta il comportamento di oggi.
