# Decisione ICECAT-ASSETS-MOVE-1A

Livello S, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5. Base `535167b7`.

## Punti
- ACCOLTO H1 (entrambi): `git mv` dei 6 file `Images/icecat/*` -> `Public/assets/images/icecat/*`, contenuto identico (blob uguali); nel filtro cambia solo la destinazione dei due alias, la chiave (percorso dei dati) resta. SCARTATO H2 (cancellare `bk*.jpg`): il PO ha chiesto di spostare la cartella con il contenuto.
- BLOCCANTE di Opus (manifest di rilascio: la riga R chiede di togliere il vecchio nome) -> DECISIONE DEL PO 09/12/2026: «No, la tolgo subito». Sui server la cartella vecchia si toglie; il manifest si applica com'e. Effetto dichiarato: i feed (`KeepStoreFeedEngine.vb:566`, non filtrati) e chiunque legga le descrizioni fuori dalla scheda perdono le icone finche non si chiude `FEED-DESCRIPTION-IMAGES-1A`.
- ACCOLTO OPZIONALE di Opus, reso utile dalla decisione: gli alias valgono anche per il percorso relativo `Images/icecat/yes.png`/`no.png` (con o senza `/` iniziale), cosi un dato relativo non punta piu alla cartella tolta (oggi 0 sul LAB).
- ACCOLTO ordine di pubblicazione (entrambi): prima `Public/assets/images/icecat/*`, poi `App_Code/KeepStoreDescriptionHtml.vb`, poi via `Images/icecat`.
- ACCOLTO oracolo (entrambi): il test legge le destinazioni del dizionario e verifica che ognuna sia un file versionato; i 6 file nuovi hanno i blob della base; `git ls-files Images/icecat` vuoto (mai il disco). Mutanti: destinazione `yes` vecchia, `no` vecchia, destinazione inesistente, `yes`/`no` scambiati, alias relativo tolto.
- OPZIONALE sync interrotto: limite noto dello strumento (`-Restore`), nessun cambio.
- Commento del filtro aggiornato.

## Manifest
R 6 file `Images/icecat/*` -> `Public/assets/images/icecat/*`; M `App_Code/KeepStoreDescriptionHtml.vb`, `Tools/KeepStoreDescriptionHtmlHarness.vb`, `Tools/Test-DescriptionHtml.ps1`; registro, Masterplan, decisione.
