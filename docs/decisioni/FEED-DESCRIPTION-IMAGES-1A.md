# Decisione FEED-DESCRIPTION-IMAGES-1A

Livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5. Base `f3ae2d6d`.

## Misure di CODE (LAB, articoli)
- `&lt;img` nelle descrizioni: 0 (HTML e Lunga). Icone sempre in `<img ... src=`: 586 righe HTML e 35 Lunga, tutte quelle con `/images/icecat/`. In `href`: 0. Con query: 0. Altri file `/images/icecat/`: 0.
- `bk*.jpg` dentro gli stili (`url('Images/Icecat/bk.jpg')`, relativo): 273 HTML e 31 Lunga. Nei feed non hanno mai funzionato (relativi al sito del marketplace): limite, fuori perimetro.

## Punti
- ACCOLTO (entrambi): riconoscimento selettivo, solo il valore di `src` dentro `<img`, percorso ancorato (`(https?:)?//host` facoltativo, poi `/?images/icecat/(yes|no).png`, query o frammento tolti, stesse virgolette), `\s` prima di `src` (mai `data-src`). Scarta `yes.png.bak`, `/x/Images/...`, URL gia nuovo (idempotente), testo, `href`. Niente albero HTML (H2 SCARTATA: cambia il contenuto commerciale).
- ACCOLTO Opus: la funzione sta in `KeepStoreFeedEngine.vb` (pura, solo Regex): l'harness del motore compila solo quel file; `KeepStoreDescriptionHtml.vb` fuori dal manifest. SCARTATO il manifest di quattro file di ChatGPT: sono tre.
- ACCOLTO: base assoluta `https://<dominio del feed><base dell'applicazione>`; base dell'applicazione da `VirtualPathUtility.ToAbsolute("~/")` (pagine vecchie, come le immagini dei prodotti) e da `HttpRuntime.AppDomainAppVirtualPath` (motore nuovo, proprieta del contesto). Host non valido (`Uri.CheckHostName` Unknown) o vuoto: testo invariato (H3: mai URL radicato).
- ACCOLTO: motore vecchio, una chiamata dove si leggono `DescrizioneLunga` e `DescrizioneHTML` (prima di `TrasformaTestoXHtml`, copre i tre segnaposto e `google=1`); motore nuovo, dopo `CleanText` per `descrizionelunga` e per `descrizionehtml`/`descrizionelungahtml` in entrambi i rami di `StripHtml`.
- SMENTITO in parte (ChatGPT, «con StripHtml=1 c'e difetto»): meccanismo vero, 0 casi nei dati; la chiamata dopo `CleanText` lo copre comunque. Il riordino di `CleanText` resta fuori (difetto esistente, nessun caso).
- ACCOLTO: `EngineVersion` E3 -> E4 (cache dei file pronti), harness e mutante aggiornati.
- ACCOLTO prove: casi unitari nell'harness del motore (positivi, negativi, idempotenza, base, host invalido, `TokenValue` su Lunga, Html con e senza tag tolti); nuovo test LAB `Tools/Test-FeedDescriptionIcons.ps1` per `export.aspx` e `export_csv.aspx` con due feed sintetici filtrati su articoli veri con icone: dopo la decodifica, numero di URL nuovi = conteggio SQL indipendente, nessun `/images/icecat/` vecchio; mutanti sulle pagine (chiamata tolta per colonna, chiamata dopo la codifica). Il sito LAB ha il motore nuovo dopo la sincronizzazione del ramo.
- ACCOLTO Opus (c1), da riferire al PO: pubblicare la cartella nuova e questo task PRIMA di togliere `Images/icecat`; i marketplace tengono l'HTML importato fino alla nuova lettura del feed.
- Limite dichiarato: descrizioni un po' piu lunghe (circa 20 caratteri per icona); i tagli esistenti (`Left(...,100)`, `MassimoCaratteri`) cadono in punti diversi. Entita dentro l'URL (`&#47;`) non riconosciute (0 nei dati).

## Manifest
M `App_Code/KeepStoreFeedEngine.vb`, `App_Code/KeepStoreFeedService.vb` (una riga: base nel contesto), `export.aspx.vb`, `export_csv.aspx.vb`, `Tools/ExportFeedEngineHarness.vb`, `Tools/Test-ExportFeedEngine.ps1`; A `Tools/Test-FeedDescriptionIcons.ps1`; registro, Masterplan, decisione.
