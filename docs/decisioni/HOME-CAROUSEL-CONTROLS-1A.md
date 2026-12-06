# Decisione HOME-CAROUSEL-CONTROLS-1A (livello S, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

| Punto | Esito | Prova |
| --- | --- | --- |
| Frecce 44x44 a ogni larghezza, cerchio con bordo (ONSUS `_swiper.scss:120` 45x45, stile riga 60) | ACCOLTO | misura 16x16 / 10x16 |
| Non impostare `display` sulle frecce (`.swiper-button-lock` e `display:none` senza `!important`) | ACCOLTO (Opus) | swiper-bundle.min.css; il test aggiunge la classe e misura `display:none` |
| Pallini: `box-sizing` Bootstrap fa sparire il punto con padding | ACCOLTO (Opus, BLOCCANTE) | `Page.master:18`; si usa `box-sizing:content-box` sul solo pallino |
| Pallini delle Marche visibili anche sul computer (nessun `d-lg-none`) | ACCOLTO (ChatGPT, BLOCCANTE) | `Default.aspx:739`; regola su ogni pallino di `#ksHomePage`, a ogni larghezza |
| Geometria +8 sotto 768, +6 da 768 (non +8 ovunque) | ACCOLTO | 16+8 -> 8+24; 16+10 -> 8+24 |
| Pallini 24 e non 44 | DECISO 24 | WCAG 2.5.8 AA; stile riga 66 ammette, non impone 44; 6 pallini da 44 allungherebbero la fila di 36 px |
| Anello del focus dei pallini tagliato da `overflow:hidden` | ACCOLTO | `outline-offset:-2px`, anello dentro i 24 px |
| `forced-colors`: bordo sul riquadro da 24 (cerchi che si toccano) | ACCOLTO | bordo 0 sul pallino, punto disegnato da `::after` con bordo ButtonText / Highlight |
| Invio/Spazio sulle frecce non scorrono (array passato a Swiper, confronto `===`) | RIMANDATO, riga HOME-CAROUSEL-KEYS-1A | LAB: `keydown` Enter e Spazio sulla freccia, indice 0 -> 0 in tre caroselli a 390 e 1280; meccanismo JS |
| Etichette inglesi di Swiper | RIMANDATO, stessa riga | configurazione `a11y` in JS |
| «Visti di recente» ricreato senza paginazione | RIMANDATO, stessa riga | `keepstore-recently-viewed.js:158-173` |
| Riga del titolo di «I piu scelti» / «Visti di recente» cresce (+28 telefono, +14-19 sopra) | ACCETTATO | le frecce restano nella struttura voluta (`flex-direction:column` sotto 576) |
| Andata a capo delle azioni | MISURATO, ACCETTATO | a 320-414 titolo identico; fra 576 e ~610 le frecce vanno sotto il pulsante del catalogo (+44/+49 px, schermata pulita); da 640 identico |

## Piano
Nuovo blocco `<style id="ksHomeCarouselControlStyles">` in `Default.aspx` (HeadContent), marcatori `HOME-CAROUSEL-CONTROLS-1A`:
- `body.ks-page-home #ksHomePage .flat-title .box-btn-slide > .nav-swiper`: width/height 44, flex 0 0 44, bordo 1px `--line`, raggio 50%, `touch-action:manipulation`; nessun `display`.
- `body.ks-page-home #ksHomePage .sw-dot-default`: `margin-top:8px`; `.swiper-pagination-bullet`: `box-sizing:content-box`, padding 8 (7 da 768: punto 10), `background-clip:content-box`, `outline-offset:-2px`; gap 0.
- `@media (forced-colors: active)`: pallino `border:0`, `::after` col bordo.
Nessuna versione di foglio cambia; nessun altro file del prodotto.

## Oracolo (`Tools/Test-HomeCarouselControls.ps1`)
Clic a 5 px dal bordo sinistro a meta altezza (il cerchio non copre gli angoli). Sorgente con mutanti (frecce piccole, `display` sulle frecce, senza `content-box`, senza `background-clip`, padding 4, selettore senza Marche, senza `outline-offset`). LAB 320-1280: frecce >= 44x44 dentro il titolo senza sovrapposizioni; pallini >= 24x24 senza sovrapposizione, punto visibile 8/20 o 10/24; clic all'angolo della freccia e all'angolo del pallino 2 (`elementFromPoint`) cambiano diapositiva; freccia con `swiper-button-lock` resta `display:none`; titolo uguale alla stable in Occasione e Novita, al massimo +30 in I piu scelti; resto della sezione = stable +8 / +6 dove ci sono pallini. Rosso sulla stable.

## Limiti
Marche e Visti di recente senza dati sul LAB: coperti dal selettore (controllo di sorgente) e non dal browser. Solo Chromium headless con emulazione.

## Esito
A (SOURCE, non pubblicato). Test rosso sulla stable (41 fallimenti), verde dopo a 320/360/390/414/576/640/768/992/1280; 7 mutanti di sorgente respinti; nel browser respinti anche «senza content-box» (punto 0x0) e «display sulle frecce» (freccia bloccata visibile). Test correlati della HOME senza nuovi fallimenti. Resto nella riga HOME-CAROUSEL-KEYS-1A.
