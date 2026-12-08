scelte: livello M | ChatGPT xhigh (eseguita) | revisore Opus (eseguita) | esecutore Opus 5.5

# Decisione HOME-SIDE-BANNERS-1A

## Verificati da CODE
- `Page.master:40-41`: `HeadContent` prima di `theme-overrides.css`.
- `theme-overrides.css:3855`: `min-height: 180px` con `#ksHomePage`.
- `tenant-accent.css:99`: `.tf-btn.text-white` prende l'accento.
- `Test-HomeRedesign2A.ps1:80-84`: S05 vuole il blocco 576-991 nella pagina.
- `Default.aspx.vb:313-315`: promozione del primo laterale; ne resta al massimo uno.
- LAB: `slideshows.titolo` e `descrizione` vuoti per entrambe le aziende.

## Punti
- **BLOCCANTE cascata (ChatGPT e Opus): ACCOLTO con classi nuove.**
  - Classi `ks-home-side-card`, `ks-home-side-media`, `ks-home-side-body`, `ks-home-side-title`, `ks-home-side-copy`, `ks-home-side-cta`. Tolte `cls-category style-abs hover-img img-box img-style content box-sale-wrap ks-home-side-banner`.
  - Nessuna regola esistente le raggiunge. Blocco `<style id="ksHomeSideBannerStyles">` nella pagina.
- **BLOCCANTE pulsante e focus su fondo chiaro: ACCOLTO.**
  - Pulsante `tf-btn btn-line`, senza `text-white`.
  - Focus `3px solid #1d2733`: offset 3px sul pulsante, -3px sul link dell'immagine.
- **Description (ChatGPT BLOCCANTE, Opus CONSIGLIATO): ACCOLTO, condizionale.**
  - Si mostra sotto il titolo, su 2 righe al massimo, solo se non è vuota.
  - È vuota se coincide con il titolo (senza maiuscole), in `PrepareSideBannerRows`.
  - Non è una decisione del PO: nessun contenuto si perde.
- **Distintivo «In evidenza»: TOLTO.** Testo fisso, già sul banner in alto.
- **Titolo:** `p`, come i banner oltre il primo. Oggi è un `h6` che salta i livelli.
- **Immagine:**
  - intera, con `HeroImageSizeAttributes` (misure reali);
  - `loading="lazy"`, senza `lazyload` e `data-src`;
  - nessun secondo `class`;
  - `width: 100%; height: auto`;
  - ripiego `aspect-ratio: 2/1; object-fit: contain` per `img.ks-home-hero-img-unsized`.
- **Link calcolato una volta:** `SafeText(Eval("LinkUrl"))`, come il banner in alto. Il secondo `HtmlDecode` sparisce, con lo stesso esito del banner in alto.
- **Schede alte uguali:** griglia `stretch`, scheda flex a colonna, pulsante `margin-top: auto`.
- **Un solo laterale:** resta a mezza larghezza a sinistra, come oggi. Il 600x300 non si ingrandisce. È una scelta grafica minima e reversibile.
- **Blocco 576-991 di `Default.aspx:96-101`:** via, perché era solo per i laterali. S05 di `Test-HomeRedesign2A` passa a: blocco assente oppure senza regole del banner.
- **Oracolo (ChatGPT e Opus): ACCOLTO.**
  - Immagine dentro il link e link dentro la scheda.
  - Rapporto pari al naturale, nessun antenato che taglia, nessun `transform`.
  - `layout-shift` con `PerformanceObserver`.
  - Casi con un laterale, proporzioni miste, titolo lungo senza spazi, focus da tastiera.
- **Stile inline `grid-template-rows` (VB:688): RIMANDATO.** Innocuo.
- **«40%» smentito:** il taglio è 1,6%, 0,3% e 36,5%. Il danno vero è il pannello sopra l'immagine. Testo corretto nel Masterplan.

## Manifest
- Codice: `Default.aspx` (ripetitore laterale, blocco di stile, via il blocco 576-991), `Default.aspx.vb` (Description doppia).
- Test: nuovo `Tools/Test-HomeSideBanners.ps1`; aggiornati `Test-HomeHeroRotation` (S06) e `Test-HomeRedesign2A` (S05).
- Documenti.

## Oracolo
**Sorgente, sempre.**
- Nel ripetitore nessuna classe vecchia e nessun 540/398.
- `HeroImageSizeAttributes` presente.
- Testo dopo la chiusura del link.
- Due `SafeText(Eval("LinkUrl"))` e nessun `ResolveLink`.
- Blocco di stile con: `height: auto`, `aspect-ratio: 2 / 1`, focus scuro, `margin-top: auto`.
- `PrepareSideBannerRows` svuota il doppione.

**LAB** (righe di prova 900001-900004, poi cancellate).
- Casi: due laterali, 600x300 e `banner-3.jpg` 730x202 come proporzione diversa.
- Larghezze 360/390/768/1280:
  - rapporto mostrato pari al naturale (±2%);
  - immagine dentro il link, il link dentro la scheda;
  - pannello sotto l'immagine;
  - pulsanti colpibili e allineati in basso;
  - colore del pulsante non bianco su bianco;
  - focus visibile da tastiera;
  - nessuno scorrimento orizzontale;
  - CLS dei laterali < 0,01.
- Un solo laterale (azienda 1 senza banner in alto non si può: si prova la scheda singola con una riga).

**Mutanti:**
- classe `ks-home-side-banner` rimessa sulla scheda;
- `object-fit: cover` con altezza fissa;
- pannello `position: absolute`;
- `text-white` sul pulsante;
- doppione della Description non tolto;
- `ResolveLink` rimesso.

## Successo e limiti
**Successo:** annuncio intero e leggibile, testo mai sopra, a ogni larghezza.

**Limiti:**
- nessun dispositivo reale;
- dati di prova (le presentazioni reali sono scadute il 31/01/2026).
