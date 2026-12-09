# Decisione SEARCH-SUGGEST-REQUEST-INDEXER-1A

Livello **L** (alzato da S: i parametri letti governano promozioni, campagna e filtri commerciali, AGENTS.md Livelli; ChatGPT e Opus concordi). ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5.

## Punti
- H1, `SafeRequestValue` legge solo `Request.QueryString(key)`, senza `Form` ne `Request(key)`: ACCOLTO (ChatGPT e Opus). Il `Try` resta (`search_suggest.aspx:1` `ValidateRequest="false"`).
- Fatto 3 «ramo Form morto»: SCARTATO dai revisori, CONFERMATO da CODE: un GET con corpo di modulo valorizza `Form` (prova in scratchpad: `HttpRequest` sintetico con `_form` -> `Form("q")` e `Request("q")` = fromBody, metodo GET). Il 405 di `:112` non basta: si toglie anche `Form`.
- Chiamanti legittimi rotti: NESSUNO. `:112` respinge i non-GET prima di ogni lettura; `ReadFilters` solo da `:123`; JS solo GET con URL (`ks-page-flags.js:254-266,671`, `ks-shopping-guide.js:864`); `web.config` senza sezione `<rewrite>` (grep in sola lettura).
- Effetti reali in piu (Opus c1, ChatGPT): il cookie arriva anche nel `catalogUrl` «Vedi tutti» (`BuildCatalogUrl` :936-951) e decide `pid` diversamente da `SearchSuggestCommercialSupport.vb:71-79` (solo query) e `mode=guided` (:124): ACCOLTI come motivazione, chiusi da H1 senza altro codice.
- Oracolo: cookie (R00-R07, gia rosso), PIU modulo con corpo (`_form` via riflessione con precondizione `Form("q")` e `Request("q")`), PIU `Request.Params("q")` in R00 (Opus c3: il `Catch` nasconderebbe un mutante che lancia): ACCOLTI.
- `ServerVariables` nel test sintetico: SCARTATO (Opus: nessuna delle chiavi e una variabile del server; collezione interna non simulabile); coperto dal controllo di forma sotto.
- H3 su tutto il sito: RIMANDATO (riga `REQUEST-INDEXER-GATE-1A`: un test pertinente solo a questa pagina non protegge le altre). Qui solo il controllo di forma del corpo di `SafeRequestValue` nel `.ps1`, senza distinzione di maiuscole: contiene `Request.QueryString(key)` e nessun `Request(`, `.Form`, `.Params`, `.Item`, `.Cookies`, `ServerVariables`: ACCOLTO (Opus CONSIGLIATO 3).
- `p_offerta` tra i cookie di R01: SCARTATO dalla lista (non e una chiave letta, ChatGPT F2).
- `ks_recent` resta letto dal cookie: asserzione positiva con `ReadCookieValue`: ACCOLTO (opzionale, costo nullo). Asserzione `BuildCatalogUrl` senza `st`/`pid`/`inpromo` dal cookie: ACCOLTA.

## Piano e manifest
`search_suggest.aspx.vb` (una funzione), `Tools/SearchSuggestCommercialContextHarness.vb` (RunRequestSource), `Tools/Test-SearchSuggestCommercialContext.ps1` (controllo di forma), documenti.

## Oracolo e mutanti
Rosso prima (R01). Mutanti, ciascuno visto rosso: M1 rimettere `Request(key)`; M2 rimettere solo `Request.Form(key)`; M3 `Request.Params(key)`; M4 aggiungere `Request.Cookies(key)`; M5 `Request.ServerVariables(key)` (forma).

## Successo e limiti
Harness verde (650 + nuovi), mutanti rossi, LAB: cookie `q=monitor` senza `q` -> `"query":""`; con `q` in query invariato. Limiti: un alias `Dim r = Request` sfugge al controllo di forma; altre pagine non coperte (riga di coda).
