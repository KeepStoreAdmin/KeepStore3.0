# Decisione PDP-DESCRIPTION-CLASS-IMG-1A

Livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5. Base `a8e34efa`.

## Punti
- ACCOLTO H1 (entrambi): `class` tolto dagli attributi ammessi. Verificato (Opus): nessuna regola `.title` globale, la descrizione non usa classi del sito; `stretched-link`/`position-fixed` di Bootstrap potevano coprire la pagina.
- ACCOLTO BLOCCANTE 1 (entrambi): contratto proprio per `img src`, deciso prima di scrivere `<img`, `href` invariato:
  - alias finiti sul percorso esatto (`Uri.AbsolutePath`, senza maiuscole, qualunque host, query e frammento mai copiati): `/images/icecat/yes.png` e `/images/icecat/no.png` -> asset del sito `Images/icecat/...`, con `alt` «Sì»/«No» solo se l'alt originale e vuoto (immagine con significato fisso servita dal sito, non dato inventato). Nessun host nel codice (MULTITENANT);
  - relativo ammesso solo con regola stretta: niente `:`, `%`, `\`, `?`, `#`, niente `.` nei segmenti intermedi, ultimo segmento con estensione png/jpg/jpeg/gif/webp (`/logout.aspx`, `logout.aspx/x.png`, `logout%2Easpx` tolti);
  - ogni altra immagine (esterna, `data:`, non conforme) tolta per intero, senza testo (SCARTATO l'alt come testo: 20 su 30 valgono «image»).
- ACCOLTO BLOCCANTE 2 (Opus): l'URL scritto e radicato con la base dell'applicazione (`/` o `/sottocartella/`), mai relativo al documento (PathInfo di `articolo.aspx/a/b`) ne `~`. Base: `HttpRuntime.AppDomainAppVirtualPath`, `/` fuori da IIS; overload `Sanitize(html, appBase)` per l'harness. `articolo.aspx.vb` invariato.
- ACCOLTO BLOCCANTE 3: harness e test nel manifest (aspettative, grammatica senza `class`, mutante `id-ammesso`).
- ACCOLTO CONSIGLIATO link vuoto: un `<a>` rimasto senza contenuto non si scrive.
- ACCOLTO oracolo sui dati (Opus 4): filtro nuovo, in sola lettura, sulle 599 descrizioni LAB: `<img` attese 9.639, 0 `http`, 0 `class=`.
- 606 contro 599: 606 era la misura di LINK-SANITIZE su un'altra copia; oggi (copia del 07/12) 599 descrizioni effettive (593 in `DescrizioneHTML`, 35 in `DescrizioneLunga` per campo).
- RIMANDATI: sezione vuota (OPZIONALE), icone sotto tag non ammessi (solo se la misura mostra perdita), feed (`KeepStoreFeedEngine.vb:566` invia ancora le icone esterne) -> riga `FEED-DESCRIPTION-IMAGES-1A`.

## Limiti
Un'immagine assoluta verso lo stesso sito (`https://<dominio>/x.png`) viene tolta: oggi 0 casi; l'host non si confronta. Immagini relative di altri database ammesse solo con la regola stretta.

## Manifest
M `App_Code/KeepStoreDescriptionHtml.vb`, `Tools/KeepStoreDescriptionHtmlHarness.vb`, `Tools/Test-DescriptionHtml.ps1`; registro, Masterplan, `docs/decisioni/PDP-DESCRIPTION-CLASS-IMG-1A.md`.

## Oracolo e mutanti
Harness aggiornato prima, rosso sul filtro di oggi. Mutanti: `class` ammesso, solo basename, query copiata, relativo libero, base ignorata, alt grezzo come testo, secondo `src`, link vuoto scritto.
