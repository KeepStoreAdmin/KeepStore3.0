# Decisione LEGACY-BRIDGE-QUERY-VALIDATION-1A (08/12/2026)

**Livello L** (rialzato da S su richiesta di ChatGPT: instradamento delle vecchie pagine promozioni). ChatGPT xhigh; revisore Opus completo; esecutore Opus 5.5. Nessuna decisione del PO aperta.

## Misure di CODE (LAB, stable 3c3d0d50)
- Prova rossa: `Tools/Test-LegacyPromoPagesRetired.ps1` esteso. Gli 8 casi con `<script>` danno 302 `InternalError.htm` (GET, HEAD, POST, sui tre ponti); i 3 controlli del sorgente falliscono; gli altri 21 casi sono gia verdi.
- `X-Robots-Tag` e le intestazioni di sicurezza vengono da `Global.asax:101-131` e da `KeepStoreHardeningModule`, che non dipendono dal ciclo della pagina. Ponte gia fatto con `ProcessRequest` (`vers_stampabile`): stesse intestazioni.
- Stesso difetto (302 `InternalError.htm`) su `search_complete.aspx`, `cambiapassword.aspx` e `pay_your_orders.aspx`. `consent.aspx` e `feed.aspx` sul LAB rispondono 404/503 senza azienda configurata, quindi non sono confrontabili.

## Punti
1. ACCOLTO A (ChatGPT + Opus). In ognuno dei tre code-behind, `Page_PreInit`/`Page_Load` diventa `Public Overrides Sub ProcessRequest(ByVal context As HttpContext)`, senza `MyBase`.
   - La query si legge solo da `context.Request.Unvalidated.QueryString`. Tutto passa da `context.` (Opus c2: `Request`/`Response` di `Page` non sono inizializzati).
   - Causa confermata: `DeterminePostBackMode` legge la raccolta convalidata prima di `PreInit` (ChatGPT, IL).
   - Precedenti: `export_amazon`, `feed`, `consent`.
2. ACCOLTO B: la risposta resta scritta in ciascuno dei tre file. La riga `Response.StatusCode = If(permanentNavigation, 301, 303)` resta letterale, con `context.` davanti, e nessun file `App_Code` viene toccato.
3. ACCOLTO C, con una precisazione: `pid=0` vuol dire nessun filtro. La regola di `LegacyPromotionRoutePolicy` resta invariata.
4. ACCOLTO d1 BLOCCANTE (entrambi): tolto il mutante HTTP `M01_MASTER_KEPT`, che con l'override sopravvive sempre. Il controllo che il markup sia una sola direttiva resta.
5. ACCOLTO d2: un mutante conta come ucciso solo se il caso di controllo `promo.aspx GET` resta 301 e nessuna richiesta ha stato 0 (errore di curl o di compilazione).
6. ACCOLTO d3: il controllo del sorgente vieta `Request.`/`Response.` senza `context.`.
7. ACCOLTI gli altri casi (OPZIONALE e ChatGPT, sezione 3):
   - `pid=0`;
   - `pid=3&PID=4`;
   - `pid=99999999999`;
   - `?=5`;
   - POST con la query `<script>` e un corpo innocuo;
   - HEAD con `<script>` sugli altri due ponti;
   - `X-Content-Type-Options` presente;
   - mutante `MyBase` su `promozioni`.
8. ACCOLTO c1: `Test-StorefrontPromotionRouteRetirement` non arriva mai ai controlli sul testo (baseline nota). Verifico a mano le righe 193-196 e `Test-StorefrontPromotionParity` 561-562 sul diff: la direttiva di `promozioni.aspx` non cambia, il file contiene ancora `BuildModernPath` e `Response.StatusCode = If(...)`, e non contiene `MySql` ne `Session(`.
9. ACCOLTO c6: inventario delle pagine (righe 27-29) e commenti dei code-behind aggiornati.
10. RIMANDATO c5: `search_complete`, `cambiapassword`, `pay_your_orders`, `consent`, `feed` in coda come `QUERY-VALIDATION-OTHER-PAGES-1A`.
    - Hanno contratti diversi: sessione e 302, e `search_complete` ha un suo test.
    - Nessuna domanda al PO: la riga resta PROPOSTA.
11. SCARTATO: `validateRequest="false"` o `<location>` in `web.config`. Indebolisce tutto il sito e tocca un file protetto (entrambi i revisori).
12. LIMITE dichiarato: il ramo non locale di `Global.asax:25` (scelta dell'azienda e canonicalizzazione prima del ponte) non si prova sul LAB.

## Manifest
- M `promo.aspx.vb`, `promo_in_scadenza.aspx.vb`, `promozioni.aspx.vb`, `Tools/Test-LegacyPromoPagesRetired.ps1`.
- Documenti: `docs/KEEPSTORE_PAGINE_ASPX_INVENTARIO.md`, registro, Masterplan, `docs/decisioni/LEGACY-BRIDGE-QUERY-VALIDATION-1A.md`.

## Oracolo
- Test LAB: tutti i casi verdi, nessun cookie, corpo vuoto, controlli del sorgente.
- 8 mutanti, tutti uccisi in modo discriminante:
  - M02 query ignorata;
  - M03 302;
  - M04 promozioni convalidata;
  - M05 scadenza convalidata;
  - M06 `MyBase` su promo;
  - M07 query persa;
  - M08 `MyBase` su promozioni;
  - M09 `Request` senza `context`.
- Successo: rosso sulla stable (visto), verde con la correzione, gate della CI.
