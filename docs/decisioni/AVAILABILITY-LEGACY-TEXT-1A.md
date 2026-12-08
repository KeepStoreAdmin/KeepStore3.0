# Decisione AVAILABILITY-LEGACY-TEXT-1A (livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

## Punti
- **H1 ACCOLTO** (entrambi i revisori). Per netto >= 1, `LegacyText` = `StatusText`, quindi «Pochi pezzi» o «Disponibile». Si cambia in due punti: `BuildFromValuesCore`, riga 152, e `BuildLegacyStatusText`, che riceve lo stato già calcolato; `BuildFromDataItem` e la versione esplicita lo passano. Sotto 1 pezzo resta la precedenza di oggi: Arrivo, poi arrivi, poi «In ordine», poi «Verifica disponibilita».
- **B2 ACCOLTO** (Opus: regola duplicata). Nel helper entrano due funzioni pubbliche:
  - `IsLowStock(net, soglia)` = `net >= 1 AndAlso net <= soglia`, usata da `ApplySyntheticStatus`;
  - `TenantLowStockThreshold(ctx)` = `ResolveLowStockThreshold(0D, ctx)`.
- **H2 ACCOLTO con guardia** (ChatGPT). `MapSuggestions` legge la soglia una volta sola e imposta `item.LowStock = IsLowStock(Availability, soglia)`. Il distintivo resta dentro `If Availability >= 1D`: dice «Pochi pezzi» se LowStock, altrimenti «Disponibile». La motivazione resta «disponibile», perché il prodotto si può comprare.
- **H3 ACCOLTO completo** (D4, verificato a `ks-shopping-guide.js:309-315`).
  - Il campo `lowStock` entra in `SerializeItemFields`.
  - `validate` rifiuta un valore che non sia booleano (se assente vale falso) e copia `lowStock: row.lowStock === true && row.availability >= 1`.
  - `stock()` mostra «Pochi pezzi», sia nelle schede sia nel confronto.
  - Nuova versione della guida in `Default.aspx`; S15 chiede solo una versione diversa.
- **C2 ACCOLTO.** Il distintivo «Pochi pezzi» nei suggerimenti prende la classe `is-low` in ambra, come lo stato di oggi: testo `#b45309` su `#fff7ed`, contrasto 4,7:1. Versione di `ks-page-flags.js` in `Page.master` portata a `20261208-low-stock-badge`, aggiunta ai quattro test che la fissano.
- **B1 ACCOLTO** (test esistenti verificati):
  - `AvailabilityFractionHarness` 07: con netto 1 il testo diventa «Pochi pezzi».
  - `Test-AvailabilityFraction`: gli agganci di B3 e B4 passano alle righe nuove, con lo stesso spostamento da `>= 1` a `> 0`.
  - `Test-AvailabilityFilterWholePiece`: S07 e S11 passano alle righe nuove; L06, L07 e L02 accettano «Pochi pezzi» come distintivo.
  - I test che fissano la versione di `ks-page-flags.js` aggiornati: `Test-MobileNavFlow1A`, `Test-SitePerf2B`, `Test-PriceStatesSurfaces`, `Test-SearchPanel`.
- **O1 SCARTATO.** `CssClassForLegacyStatus` non ha chiamanti e resta com'è.
- **O2.** `vers_stampabile` va in una riga del registro, fuori da questo task.
- **Fatto 4 VERIFICATO** sul LAB in sola lettura (UUID attestato): soglia 5 per entrambe le aziende, 1.215 articoli con netto fra 1 e 5.

## Manifest
`App_Code/AvailabilityDisplayHelper.vb`, `search_suggest.aspx.vb`, `Public/assets/keepstore/js/ks-shopping-guide.js`, `Public/assets/keepstore/js/ks-page-flags.js`, `Page.master`, `Default.aspx`.
Test: nuovi `Tools/Test-AvailabilityLegacyText.ps1` e `Tools/AvailabilityLegacyTextHarness.vb`; aggiornati i test citati.
Documenti: registro, Masterplan, `docs/decisioni`.

## Oracolo
- **Collaudo VB sul helper reale.** Ospite con soglia 5: netto 4 e 5 danno «Pochi pezzi», netto 6 «Disponibile». Soglia 3 con netto 4 dà «Disponibile». Soglia assente, 0 o "abc" vale 2. Coperti tutti e quattro gli ingressi. Sotto 1 pezzo i testi restano invariati. Il modo 2 resta invariato. `IsLowStock` provata con 0,99999, 1, soglia, soglia + 1.
- **Sorgente.** Distintivo dentro la guardia; `lowStock` serializzato; classe `is-low`.
- **Guida in Edge headless.** `validate` con lowStock assente, falso, vero e malformato, e vero con availability < 1. `stock` verificata attraverso il confronto.
- **Mutazioni:**
  - ripristino di 152;
  - ripristino di 258;
  - `<=` diventa `<`;
  - nessuna guardia >= 1 nel distintivo;
  - `lowStock` non copiato in `validate`.
- **Prima del rosso** compilo con una funzione segnaposto, così il rosso viene dal comportamento.

## Criterio di successo e limiti
Successo: un ospite non vede mai «Disponibile» accanto a «Pochi pezzi» per lo stesso articolo. Si prova sul LAB con suggerimenti e anteprima rapida della HOME.
Limiti: esportazioni e feed hanno parole proprie e sono valori per le macchine, quindi restano fuori; la stampa resta fuori.
