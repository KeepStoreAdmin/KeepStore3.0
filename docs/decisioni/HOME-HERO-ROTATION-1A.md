# Decisione HOME-HERO-ROTATION-1A (livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Verificato sul codice (328199af): Default.aspx.vb:716 SliceTable 0,1; :2307 ResolveLink e :891-915 NormalizeProjectLink senza codifica; Default.aspx:382/383/392/409/410/420 attributi fra apici senza SafeText (SafeText = HtmlEncode, :2246); swiper-bundle emette `touchStart` con l'evento puntatore, `disableOnInteraction` ferma solo su trascinamento/transizione; Test-GuideNoShift.ps1:259 e Test-PhotoHomeHoverSharp.ps1:46 fissano `20261120-hover-full1a`.

## Punti
- ChatGPT/Opus BLOCCANTE attributi non codificati: ACCOLTO. SafeText su href e src del banner in alto e dei laterali (stesse righe, stesso difetto). Prova: Default.aspx:382,392,410,420.
- BLOCCANTE pausa: ACCOLTO. Pulsante Pausa/Avvia con `autoplay.stop()/start()`; tocco non-mouse (`touchStart`, pointerType != mouse) = stop; frecce/punti fermano (disableOnInteraction true); stato del pulsante sincronizzato con gli eventi autoplayStart/Stop; gestori registrati una sola volta (marcatore sull'elemento, initHome gira a ogni resize, home-default.js:244-247). Hover mouse: pauseOnMouseEnter. Focus dentro: pause/resume solo se in corsa.
- BLOCCANTE cache-buster: ACCOLTO. Nuovo `?v=` di home-default.js e aggiornamento dei due test che lo fissano.
- Tetto 8: SCARTATO. Si mostrano tutti i banner con file presente, nel limite gia esistente della query (LIMIT 24): nessun nuovo taglio arbitrario; il PO ha chiesto che i banner scorrano, non un numero.
- h1 e priorita: ACCOLTO. Solo la slide 1 ha `<h1>` e `fetchpriority="high"`; le altre `<p>` con la stessa classe e `loading="lazy"`, Swiper `lazyPreloadPrevNext:1`.
- Comandi 44 px, punti come gli altri caroselli (sw-dot-default), CSS nel blocco inline di Default.aspx (niente Page.master): ACCOLTO.
- Comandi senza JavaScript: ACCOLTO in forma diversa: barra dei comandi in flusso sotto il banner, resa dal server solo con >1 slide, `visibility:hidden` finche Swiper non aggiunge `swiper-initialized` (spazio riservato, nessun salto, non raggiungibile col Tab).
- Etichette A11y nell'istanza (Banner precedente/successivo, Vai al banner N): ACCOLTO.
- Riquadro alla stessa altezza fra slide (vuoto sotto il bordo): ACCOLTO (slide height auto + banner 100%).
- prefers-reduced-motion: nessun avvio automatico, pulsante su «Avvia». Cambio di preferenza a pagina aperta: RIMANDATO (OPZIONALE).
- Pausa fuori schermo: RIMANDATO (OPZIONALE).
- Target «No Link» del gestionale ignorato dal web: RIMANDATO a riga propria del registro (cambia il comportamento dei link, decisione separata).
- Test-HomeRedesign2A legge il primo img/h1 del DOM: si misura sul LAB; se il loop lo rompe si punta sulla slide attiva (nel manifest solo se serve).
- Fallback laterale (BindHome :313-315) invariato.

## Piano
1. Test `Tools/Test-HomeHeroRotation.ps1` (sorgente + `-Lab`), visto rosso.
2. Default.aspx.vb: GetHeroSlides senza SliceTable; helper per prima slide.
3. Default.aspx: h1/p, priorita, SafeText, barra comandi, stile inline, cache-buster.
4. home-default.js: autoplay 6000, stop al tocco, pulsante, focus, reduced-motion, a11y, gestori una volta.
5. Test fissati aggiornati; test correlati HOME.
Manifest: Default.aspx, Default.aspx.vb, Public/assets/keepstore/js/home-default.js, Tools/Test-HomeHeroRotation.ps1, Tools/Test-GuideNoShift.ps1, Tools/Test-PhotoHomeHoverSharp.ps1, documenti (registro, Masterplan, docs/decisioni).

## Esito (08/12/2026)
A. Test-HomeHeroRotation: sorgente e 9 mutanti; -Lab verde a 390/768/1280 (L01-L16), compreso Avvia col mouse sopra con movimento ridotto (difetto trovato nella rilettura e corretto). Test correlati della HOME verdi; Test-ProductImageUrlSafety e Test-TypeScale rossi anche sulla stable (Tools/known-baseline-failures.txt). Non pubblicato.

## Oracolo e mutazioni
LAB con 8 banner di prova (immagini distinte in banner/) piu quello esistente: 9 slide nell'ordine di Ordinamento, 1 h1, 1 fetchpriority, href/src codificati (banner con apostrofo nel Link), avanza da solo; Pausa poi mouse e focus fuori, attesa > ritardo: fermo; Avvia: riparte; tocco: ferma; azienda 2 non vede i banner dell'azienda 1; reduced-motion: fermo. Mutazioni: SliceTable 0,1; h1 su tutte; senza SafeText; pausa con pause(); senza stop al tocco; gestori a ogni init; senza reduced-motion.

Successo: tutte le prove verdi a 390/768/1280, nessun salto (CLS) dalla barra. Limiti: 7 immagini reali su 8 mancano nel LAB (fixture), banner laterali non provati dal vivo (nessuna riga nel LAB).
