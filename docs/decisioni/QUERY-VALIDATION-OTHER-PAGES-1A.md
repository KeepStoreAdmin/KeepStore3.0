# Decisione QUERY-VALIDATION-OTHER-PAGES-1A — i ponti rinviano anche con query o corpo sporchi; consenso e feed leggono senza convalida (L)

livello L | ChatGPT xhigh eseguita | revisore Opus eseguito | esecutore Opus 5.5 high

## Fatti misurati da CODE (sito LAB, `b866c28b`)
- Con `<script>` in query o corpo vanno a `InternalError.htm` invece di rinviare: `search_complete`, `cambiapassword`, `pay_your_orders`.
- `x=1<2` passa la convalida, `<b` no: nell'oracolo si usano `<script>`, `<a` e `&#`.
- `password.aspx` anonimo: 302 `accessonegato.aspx`. Rinviare sempre a `password.aspx` da lo stesso risultato finale e lascia al master il ripristino del dispositivo ricordato.
- Cookie `ksprobe=<script>`: errore anche su `art_stampabile` (senza sessione, gestore senza ciclo). La convalida dei cookie scatta prima del gestore, quindi correggere `WriteChoice` non basterebbe: punto FUORI TASK, in coda.
- `web.config` non e tracciato (`.gitignore:2`).

## Punti
- **A** (classe in `App_Code`, la pagina diventa una sola direttiva con `EnableSessionState="false"`): ACCOLTO, entrambi i revisori. La classe `KeepStoreCatalogBridgePage` sta in `App_Code/KeepStoreBridgeRedirect.vb`, insieme all'aiuto `KeepStoreBridgeRedirect` (percorso relativo all'applicazione, mai `//`; 301/303/302 con `SuppressContent`). Nessuna menzione del nome della vecchia pagina nel nuovo file (controllo `Test-SearchCompleteRetired:55`).
- **B** (`pay_your_orders`: `ProcessRequest`, stessi header di cache e robots, 302 verso `<app>/documenti.aspx?t=4`, `EnableSessionState="false"`): ACCOLTO.
- **C**: SCARTATA l'ipotesi originale che legge la sessione (BLOCCANTE per entrambi: dispositivo ricordato, `accessonegato` non lo ripristina). ACCOLTA la correzione: 302 sempre verso `<app>/password.aspx`, senza query, senza sessione.
- **D** (consenso con `Unvalidated.QueryString`/`Form`): ACCOLTO.
  - Prova di comportamento con un harness (BLOCCANTE per ChatGPT, CONSIGLIATO per Opus): SCARTATA. La proprieta da garantire e sintattica: nessuna lettura di `context.Request.QueryString` o `context.Request.Form` convalidati. Il controllo sul sorgente con i mutanti la prova tutta, e il comportamento di `Unvalidated` lo provano sul LAB i tre ponti e il feed. Limite dichiarato.
  - Cookie: FUORI TASK (misura sopra), riga `COOKIE-VALIDATION-SITE-1A`.
- **E** (feed, `:881` e `:916`): ACCOLTO, con un caso H8 e un mutante Q1 in `Test-ExportFeedEngine`.
- Test esistenti da adeguare (BLOCCANTE per entrambi): ACCOLTO. `Test-SearchCompleteRetired` passa al nuovo contratto con mutanti equivalenti; `Test-MetaPixelConsent:89,327,330` passa alle stringhe `Unvalidated`. `Test-TikTokPixel` non si tocca (i cookie restano).
- `logout.aspx?x=<script>` non scollega (Opus): FUORI TASK, riga `LOGOUT-QUERY-VALIDATION-1A`.
- `@OutputCache` di `pay_your_orders.aspx` senza effetto: la direttiva resta; gli header li scrive il codice.

## Manifest
- A `App_Code/KeepStoreBridgeRedirect.vb`, `Tools/Test-QueryValidationBridges.ps1`.
- M `search_complete.aspx`, `cambiapassword.aspx` (solo la direttiva), `cambiapassword.aspx.vb`, `pay_your_orders.aspx` (solo la direttiva), `pay_your_orders.aspx.vb`, `consent.aspx.vb`, `App_Code/KeepStoreFeedService.vb`.
- M `Tools/Test-SearchCompleteRetired.ps1`, `Tools/Test-MetaPixelConsent.ps1`, `Tools/Test-ExportFeedEngine.ps1`.
- M inventario delle pagine ASPX, registro, Masterplan; A `docs/decisioni/QUERY-VALIDATION-OTHER-PAGES-1A.md`.

## Oracolo (`Test-QueryValidationBridges`, sito LAB con la guardia)
- **Casi**, per GET, HEAD e POST, puliti e con `%3Cscript%3E`, `%3Ca`, `%26%23` nella query e nel corpo:
  - `search_complete`: 301 (POST 303) verso `/articoli.aspx`;
  - `cambiapassword`: 302 verso `/password.aspx`; la catena anonima arriva poi a `/accessonegato.aspx`;
  - `pay_your_orders`: 302 verso `/documenti.aspx?t=4`, con `no-store` e `X-Robots-Tag noindex`.
- **Su ogni risposta:** corpo vuoto, nessun `Set-Cookie`, `nosniff`.
- **Sorgente:** nessuna lettura convalidata nei cinque punti, nessun `MyBase`.
- **Mutanti sul sito:**
  - `MyBase.ProcessRequest` nel ponte del catalogo;
  - query inoltrata;
  - POST 302;
  - `pay_your_orders` di prima;
  - `SetNoStore` tolto;
  - `cambiapassword` che legge la sessione;
  - consenso con `Form("s")` convalidato (sorgente).
- **Feed:** H8 e mutante Q1.

## Limiti
- Il consenso e provato sul sorgente (sul LAB e spento).
- Ramo non locale di `Global.asax` non provato sul LAB.
- Cookie sporchi e logout restano in coda.
