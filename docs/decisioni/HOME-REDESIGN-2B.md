# Decisione HOME-REDESIGN-2B (04/12/2026, base 9b6d0788, livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Verificati sul codice: rail dei reparti `theme-overrides.css:3379-3396` (card 112 px fisse: a 390 nessuna card tagliata visibile, a 360/430 si), colonne esplicite residue `:1675-1681`, `:1780-1782`, `:3245-3248`; maiuscolo e taglio a 2 righe `:951-962`; intestazione in colonna per tutta la HOME `:1703-1707`; titolo categorie 22 px contro 20 px dei reparti (`type-scale.css:41`, `:557-563`); `data-ks-sector-count` gia sulla sezione (`Default.aspx.vb:351`); `alt` dell'icona = nome visibile (`Default.aspx.vb:2256`, usato anche nel menu del banner `Default.aspx:313`). Prototipo CODE sul LAB (CSS iniettato, 16 reparti): due righe con colonna `(100% - 2*10px)/3.4` -> 6 reparti interi + 2 tagliati a 360/390/430, nessun nome troncato, nessuna parola spezzata, nessuno scorrimento della pagina. Margine su L11 di 2A (altezza pagina): 272/274/136/638 px a 360/390/430/1280.

| Punto | Esito | Prova / motivo |
| --- | --- | --- |
| Colonne esplicite residue (C+O, BLOCCANTE) | ACCOLTO | `grid-template-columns: none` nella stessa regola della griglia a due righe |
| Regole al loro posto, non in coda (O, BLOCCANTE) | ACCOLTO | modifico i blocchi VETRINA-1A (telefono) e VETRINA-2A (da 768 px); aggiorno Test-HomeMobileRails e Test-HomeVetrinaDesktop; nessun blocco sotto il marcatore 2A |
| Oracolo dalla cascata reale (C, BLOCCANTE) | ACCOLTO | nuovo `Test-HomeRedesign2B.ps1`: sorgente con mutazioni + misure nel browser della pagina vera |
| Nomi interi (C BLOCCANTE, O CONSIGLIATO) | ACCOLTO | niente maiuscolo, fino a 3 righe, `overflow-wrap: break-word`; oracolo: nessun nome tagliato e nessuna parola piu larga della card |
| Pochi reparti (O) | ACCOLTO | con 1-6 reparti griglia ferma per righe (1, 2 o 3 colonne), nessuno scorrimento; due righe scorrevoli da 7 |
| Due righe contro griglia ferma con 16-18 | DECISO da CODE | due righe: griglia ferma +350 px (pagina appena accorciata), lista completa gia nel menu del telefono; ordine per colonne come il menu |
| Ordine 1/3/5 (C+O) | ACCOLTO come limite | segue l'ordine del menu, non alfabetico |
| Intestazione (C CONSIGLIATO) | ACCOLTO | solo reparti, sotto 768: titolo e link sulla stessa riga con ritorno a capo, link >= 44 px, sottotitolo nascosto |
| Titolo categorie (O) | ACCOLTO | 16 px anche sotto 768, categorie a pillola su una fila scorrevole (stesso aspetto del desktop) |
| Focus tagliato (C+O, gia esistente) | ACCOLTO | padding 6 px della fila con margine -6 px |
| Nome letto due volte (O) | ACCOLTO | `alt=""` in `RenderHomeSectorMedia` (manifest + `Default.aspx.vb`): il nome e gia nel testo del link |
| Barra nascosta col mouse (O) | ACCOLTO | barra sottile con `(pointer: fine)` |
| Versione CSS fissata in 4 test (C+O) | ACCOLTO | nuova versione e test aggiornati |
| Maiuscole miste delle categorie | RIMANDATO | dato del gestionale, nota al PO |
| Tablet 768-1199 mai misurato (O) | ACCOLTO | misura con emulazione a 820 e 1024; griglia da 768 invariata salvo maiuscolo |
| Titolo categorie come livello semantico (C+O, OPZIONALE) | SCARTATO | id, `aria-labelledby` e salto dell'intro restano come sono |
| Riferimento VB:349 di ChatGPT | SMENTITO in parte (O) | la visibilita delle categorie e `Default.aspx.vb:355-360` |

**Piano.** (1) CSS telefono nel blocco VETRINA-1A: due righe scorrevoli da 7 reparti, griglia ferma 1-6, nomi interi, focus, barra col mouse, intestazione dei reparti, categorie a pillola; (2) CSS da 768 nel blocco VETRINA-2A: niente maiuscolo, spazio prima delle categorie; (3) `alt=""`; (4) versione in `Page.master`; (5) test.
**Manifest.** `Default.aspx.vb`, `Page.master`, `theme-overrides.css`; test `Test-HomeRedesign2B.ps1` (nuovo), `Test-HomeMobileRails.ps1`, `Test-HomeVetrinaDesktop.ps1`, `Test-HomeCardsParity.ps1`, `Test-HomeRedesign2A.ps1`; documenti.
**Oracolo e mutazioni.** Sorgente: colonne none tolte, maiuscolo rimesso, taglio a 2 righe, soglia dei pochi reparti tolta, `alt` col nome, versione invariata. LAB a 360/390/430 (telefono), 744, 820 e 1024 (emulati), 1280: nessuno scorrimento della pagina, con 16 reparti >= 5 interi e >= 1 tagliato al bordo sul telefono, nessun nome tagliato o parola spezzata, card >= 44 px, categorie su una fila, reparti + categorie non piu alti di oggi + 40 px, caso 4 reparti simulato (griglia ferma, nessuno scorrimento).
**Esecuzione.** Colonna limitata a 140 px (a 744 px la sezione cresceva di 45 px), spazio sotto l'intestazione e fra reparti e categorie ridotto come da 768 px; sul telefono la pillola mostra solo la categoria (con il reparto i nomi lunghi andavano a capo); aggiornati anche Test-HomeCardsParity e Test-HomeVetrinaDesktop (versione).
**Successo.** Reparti riconoscibili e scorribili, nomi interi, pagina non piu lunga. **Limiti:** ordine per colonne, iOS non provato, maiuscole miste delle categorie dal gestionale.
