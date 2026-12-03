# Decisione VETRINA-INTERNA-REFRESH-1A (M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Richieste del PO (03/12/2026): far scorrere la vetrina; «Sistema anche la grafica ed il layout, adeguando alla tv o totem»; «utilizza i nuovi percorsi e non i vecchi, per le immagini ed altro». Misure di CODE: Edge headless sul LAB (prima: jQuery assente, schede impilate; plugin con jQuery 3.7.1 = errore `.load`; con 1.6.1 nessuna rotazione; script proprio = rotazione); bollini LAB 3, nomi semplici, nessun articolo senza bollino; regola dello sconto del sito `StorefrontPriceState.ShowsDiscount` (`App_Code/StorefrontPriceState.vb:18`).

| Punto | Esito | Prova |
|---|---|---|
| Via plugin, jQuery, easing, reset e font esterni; script e stile propri | ACCOLTO | prove 1-3; CSP `default-src 'self'` |
| Percorsi nuovi: stile `ThemeManager.Asset("css/vetrina-interna.css")`, script `ThemeManager.Asset("js/vetrina-interna.js")` (con `?v=`), bollini `/Public/assets/images/bollini/`, foto `ThemeManager.ProductImageUrl` (`/Public/assets/images/articoli/`) | ACCOLTO (PO) | niente piu `Images/vetrina_interna/` ne `Public/Bollini/` |
| Selettori: senza JavaScript la prima scheda visibile; con lo script solo `.ks-attiva` (stessa specificita) | ACCOLTO (BLOCCANTE ChatGPT, Opus) | prova 3 nascondeva tutto |
| Prezzo in testo it-IT «31,90 €» dallo stesso valore e arrotondamento di oggi; `data-ks-cents`; nullo = «Prezzo su richiesta» (linea di stile) | ACCOLTO (BLOCCANTE ChatGPT) | registro: prezzo accessibile |
| «OFFERTA» rossa e prezzo precedente barrato solo se `ShowsDiscount(PrezzoIvato, PrezzoPromoIvato)` | ACCOLTO (BLOCCANTE Opus) | linea di stile 3.2 |
| Test della TOTEM riscritto su `data-ks-slide` / `data-ks-cents` + testo visibile; S5 e M4 aggiornati | ACCOLTO (BLOCCANTE Opus) | `Test-VetrinaInterna.ps1:152-170` |
| Rosso solo come fondo (bianco su #D80027 = 5,3:1); barrato grigio #9a9a9a; carattere `Arial, sans-serif` scritto per esteso | ACCOLTO | Opus |
| Layout: 16:9 foto 55% a sinistra, 9:16 foto sopra; misure vmin; margine 5vmin; prezzo lungo = carattere piu piccolo | ACCOLTO | benchmark sez. 7 |
| Ricarica: alla fine di un giro passati 60 minuti, `fetch` no-store con tempo massimo; ricarica su 200 e 404, resta su errore di rete o 5xx | ACCOLTO (Opus c2-c3) | chiave revocata = la TV smette di mostrare prezzi riservati |
| Descrizione NULL senza errore; marca e titolo codificati (`Literal Mode="Encode"`); troncamento solo CSS (3 righe) | ACCOLTO | Opus, ChatGPT 4 |
| Bollino: un solo nome di file (niente `/ \ .. :` o controllo), `Uri.EscapeDataString`, file esistente, altrimenti nessuna immagine | ACCOLTO | dati LAB |
| Form server tenuto; wrapper con id e altezza | ACCOLTO | ChatGPT 1-2 |
| Foto con indirizzo esterno bloccate dalla CSP | LIMITE | `ThemeManager.vb:168`, come nel resto del sito |
| `loading="lazy"`, `lang="it"` | `lang` ACCOLTO; lazy SCARTATO (schede nascoste = immagine assente al cambio) | |
| Totem reale, browser del totem | LIMITE | Edge headless 1920x1080 e 1080x1920 |

Oracolo (browser LAB, vetrina di 3 articoli come fixture, titolo con `<b>` e apostrofo): nessun errore JS, nessuna violazione CSP, nessun src/href esterno nel DOM, una sola scheda nel viewport senza scorrimento, sequenza 0-1-2-0, senza JavaScript la prima visibile, prezzo testo = centesimi del database. Mutazioni: intervallo tolto, ritorno ciclico tolto, specificita sbagliata, codifica tolta, sconto senza regola.
Gate di certezza: PASS (limiti sopra).
