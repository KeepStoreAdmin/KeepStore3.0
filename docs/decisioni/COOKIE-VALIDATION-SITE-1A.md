# Decisione COOKIE-VALIDATION-SITE-1A

livello L | ChatGPT xhigh (eseguita) | revisore Opus (eseguita) | esecutore Opus 5.5 high

**Fatto (LAB, 09/12/2026).** Basta l'intestazione `Cookie: ksprobe=<script>` e ogni pagina con sessione va su `InternalError`. Pila: `ValidateCookieCollection <- get_Cookies <- SessionIDManager.GetSessionID`, in modalità di convalida 4.0, la predefinita perché `web.config` non la imposta.

## Punti
- **ACCOLTO (ChatGPT, BLOCCANTE).** H1 è smontata: `Unvalidated.Cookies` è una copia (`UnvalidatedRequestValues.get_Cookies`: `newobj HttpCookieCollection`).
- **SCARTATO (Opus, raccomandazione).** H4, riscrivere l'intestazione `Cookie`. Misura sul LAB con il Global di prova:
  - dopo `Headers.Set`, `Headers` e `ServerVariables` sono ripuliti (8 caratteri);
  - la raccolta si costruisce però da `_wr.GetKnownRequestHeader` (`FillInCookiesCollection`) con il valore originale: il cookie sporco c'è ancora e la pagina va su `InternalError`;
  - `Headers.Remove` dà `NullReferenceException`.
- **ACCOLTO (scelta).** H7: in `Application_BeginRequest`, subito dopo `DemandRequestReady` e prima di `IsLocal`:
  - si prende la raccolta vera con il metodo interno `HttpRequest.EnsureCookies` (riflessione; .NET 4.8 non cambia più);
  - si tolgono i cookie il cui valore, **senza i caratteri NUL come fa `ValidateString`**, la regola del framework rifiuta: `RequestValidator.Current.InvokeIsValidRequestString(..., RequestValidationSource.Cookies, nome, ...)`;
  - se qualunque passo fallisce, la richiesta resta com'è oggi.
  - Misura con il prototipo: pagine 200 con `<script>`, `&#`, valori multipli e virgola; restano i cookie validi accanto (`a,b`) e `1 < 2`.
- **SCARTATO.** H5 (convalida dei cookie spenta) e H2 (modalità 4.5): richiedono `web.config` e spengono una difesa oppure lasciano in errore `AntiCsrfPage:26` e `PersistentAnonymousCartOwnerService:60` (ChatGPT e Opus concordi).
- **ACCOLTO come limite (Opus).** `Response.Cookies.Set/Remove` chiama `Request.ResetCookies`, che ricostruisce la raccolta dall'intestazione grezza (IL: `OnCookieCollectionChange -> ResetCookies`). In quella sola richiesta il cookie sporco ricompare, senza errore (convalida già fatta). Nessun valore di cookie è scritto nella pagina senza codifica (Opus).
- **ACCOLTO (limite).** Cookie omonimi: `Remove(nome)` toglie anche quello valido.
- **ACCOLTO (oracolo, BLOCCANTE di entrambi).** Il dettaglio è sotto.
- **ACCOLTO.** Lettori: 17 file (Meta CAPI e `search_suggest` `Request(key)`). Il secondo è una riga in coda.
- **FUORI TASK, segnalato al PO.** La `machineKey` locale è identica a quella di 8 commit pubblici: riga `SECURITY-MACHINEKEY-ROTATION-1A`.

## Manifest
- A `App_Code/KeepStoreRequestCookieFilter.vb`.
- M `Global.asax` (una riga).
- A `Tools/Test-CookieValidationSite.ps1`.
- Registro, Masterplan, decisione.

## Oracolo (LAB, guardia comune)
1. Visitatore con il cookie sporco: `/`, `articolo`, `privacy`, `login`, `carrello` danno 200, pagina completa (`</html>`), nessun `InternalError`. Sessione già scritta, poi `promo_in_scadenza` e `search_complete` rinviano.
2. Il cookie sporco (prima e dopo nel jar, anche a più valori) sopravvive all'accesso di PROVA: POST di `login` (pagina con anti-CSRF) riuscito, `documenti.aspx?t=4` dà 200 senza rinvio all'accesso e senza nuovo cookie di sessione.

**Mutanti sul sito:**
- m1, senza la chiamata;
- m2, sorgente `Headers`;
- m3, chiamata dopo `IsLocal`.

Pagine in errore, con la firma `ValidateCookieCollection` nel registro eventi.

- m4, raccolta svuotata: PROVA non resta collegato.
- m5, senza la pulizia dei NUL: solo sorgente (sul filo `http.sys` lo rifiuta prima, limite).

## Limiti
Cookie omonimi, ricostruzione dopo `Response.Cookies.Set/Remove`, NUL non provabile via HTTP. Nessuna pubblicazione.
