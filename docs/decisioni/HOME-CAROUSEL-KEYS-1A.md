# HOME-CAROUSEL-KEYS-1A — decisione (06/12/2026)

Livello M (ChatGPT xhigh, revisore Opus, esecutore Opus 5.5). Stable 68b29364.

| Punto | Esito | Prova |
| --- | --- | --- |
| Array di frecce: Invio non scorre (H1) | ACCOLTO | bundle `a===t.navigation.nextEl`; LAB 390: Invio 0 -> 0 in 5 caroselli (HOME e scheda) |
| Spazio fa scorrere anche la pagina (ChatGPT e Opus, BLOCCANTE) | ACCOLTO | LAB 390 stable: Spazio su freccia e pallino, y +710 px; il gestore di Swiper non chiama preventDefault |
| Correzione di Spazio: un ascoltatore delegato, solo preventDefault (Opus) | ACCOLTO | gestore di Swiper sull'elemento gira prima; la delega copre anche l'istanza ricreata dei recenti |
| Frecce `<button>` (H5) | SCARTATO | navigation mette `disabled` sui BUTTON alla fine: il fuoco cade sul body (Opus); tocca markup e stile |
| Etichette italiane con `Swiper.extendDefaults` (H2) | ACCOLTO, protetto da `if` | prova LAB: fusione profonda, istanze create dopo; nessuno script passa `a11y` proprio (grep) |
| Pallini dei recenti (H3), solo se l'elemento esiste | ACCOLTO | Default.aspx:759 ha la fila, articoli.aspx:543 no; LAB stable: 0 pallini |
| Recenti a gruppi come dichiarato dal markup (Opus CONSIGLIATO, «punto aperto») | ACCOLTO, decisione tecnica | Default.aspx:749 dichiara `data-pagination` 2/3/4/5; lo script dei recenti li perde (passo 1, 9 pallini per 10 schede). Si leggono gli stessi attributi; senza attributi (catalogo) resta 1. Non e una scelta commerciale: si rispetta cio che la pagina dichiara gia |
| Testo dei pallini | «Vai alla posizione {{index}}» | vero sia per le file a gruppi sia per le Marche (una posizione per pallino) |
| Oracolo «da rifare» (ChatGPT BLOCCANTE) | SCARTATO sulla bozza attuale | Opus: indice esatto da slideTo(start,0), Spazio da 0, pallini provati; righe citate superate |
| Banner in autoplay rende instabile `others()` (Opus) | ACCOLTO | home-default.js: autoplay 5,2 s con loop; si escludono le istanze con autoplay attivo |
| Prova di Spazio vuota se la pagina non puo scorrere (Opus) | ACCOLTO | precondizione `scrollY+innerHeight < scrollHeight-100`, altrimenti FAIL |
| S04 non prova il collegamento; mancano mutanti | ACCOLTO | controlli di sorgente sulle opzioni passate a Swiper + 6 mutanti |
| Pin Test-HomeMobileRails righe 94 e 145 | ACCOLTO | `Mutate-Text` lancia se manca la stringa |
| Test-HomeVetrinaWebEligibility:69 | NESSUNA MODIFICA | normalizzazione verso una baseline storica, test gia nei fallimenti noti |
| Selettori stringa `.nav-next-iconbox`, `.single-slide-*` | RIMANDATO (latente) | nessun markup li usa (Opus) |

Piano (manifest): `Public/assets/keepstore/js/carousel.js` (extendDefaults protetto; `firstEl()` al posto dell'array; ascoltatore keydown delegato su document: Spazio su `.swiper-button-next/.swiper-button-prev/.swiper-pagination-bullet` con role=button e non BUTTON -> solo preventDefault); `keepstore-recently-viewed.js` (paginazione se c'e `.sw-pagination-products`, slidesPerGroup da `data-pagination*`); versioni in `Page.master` (carousel.js) e `Default.aspx`, `articoli.aspx`, `articolo.aspx` (recently-viewed.js); `Tools/Test-HomeMobileRails.ps1` (pin); nuovo `Tools/Test-HomeCarouselKeys.ps1`.

Oracolo: LAB 390 e 1280, HOME (Occasione, Novita, I piu scelti, Visti di recente dopo 8 schede visitate) e scheda 20206 (Simili, Correlati): frecce singole, etichette italiane e nessuna «slide»; Invio e Spazio su avanti/indietro/pallino 2: indice esatto, pagina ferma (che poteva scorrere), altri caroselli fermi, fuoco sul controllo; recenti con pallini sotto 992 e clic vero sul pallino 2 all'indice atteso. Rosso sulla stable (44 fallimenti a 390). Mutanti: array ripristinato, preventDefault tolto, pallini esclusi dall'ascoltatore, paginazione non passata, extendDefaults dopo la prima istanza, slidesPerGroup dei recenti ignorato.

Successo: tutto verde a 390 e 1280; test correlati senza nuovi fallimenti. Limiti: solo Chromium; lettore di schermo non provato; Marche senza dati sul LAB.

## Esito

A (SOURCE, non pubblicato). `Tools/Test-HomeCarouselKeys.ps1`: sorgente verde con 6 mutanti respinti; LAB 390 e 1280 tutto verde (HOME con «Visti di recente» dopo 8 schede visitate, scheda 20206); rosso sulla stable (44 fallimenti a 390). Mutanti nel browser: senza `preventDefault` falliscono solo le 16 prove di Spazio (pagina che scende di ~710 px); con l'array di frecce e i recenti senza paginazione falliscono frecce singole, Invio, Spazio e pallini dei recenti. Nel test: un solo nuovo tentativo di messa a fuoco se WOW.js tiene il titolo nascosto (segnalato con INFO), attesa di assestamento prima di leggere la posizione della pagina. Resti nella riga HOME-CAROUSEL-KEYS-2A del registro.
