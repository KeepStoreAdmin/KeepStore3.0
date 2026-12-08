# Decisione LINK-SANITIZE-SITE-1A (08/12/2026)

Livello M confermato: sicurezza della sola descrizione HTML della scheda prodotto; nessun prezzo, ordine o database. ChatGPT xhigh e revisore Opus concordi sui fatti; nessuna decisione del PO.

## Misure di CODE (HtmlAgilityPack 1.4.6 del `Bin`, scratch; LAB in sola lettura)
- `<img src=x"onerror="alert(1)>` esce come `<img src="x"onerror="alert(1)">`; lo stesso con `title`.
- `<!-- --!><img src=x onerror=alert(1)> -->` per HtmlAgilityPack e un solo commento, scritto grezzo: il browser chiude il commento su `--!>`.
- Aggiungere `rel` dentro il ciclo lancia `InvalidOperationException`, quindi il `Catch` mostra la descrizione come testo. Sul LAB succede a 7 descrizioni con `_blank` senza `rel`.
- `HtmlEntity.DeEntitize("java&Tab;script")` va in `KeyNotFoundException`; `&#106` senza `;` non e decodificato da .NET (il browser si).
- `CreateNode("")` restituisce Nothing, ma `ReplaceChild` lo regge: nessuna caduta.
- LAB: 0 `href="#..."`; 704 descrizioni con `id` (688 `id="icecat...`), 8 con `name`, 11 con commenti. Nessun CSS o JS del sito usa quegli id.
- CSP: `'unsafe-inline'` in ogni `script-src` (`KeepStoreContentSecurityPolicy.vb:16,58`; Opus).

## Punti
1. ACCOLTO B1 (ChatGPT + Opus): l'uscita si **ricostruisce da zero**, mai `InnerHtml`.
   - Tag ammessi in minuscolo; `br` e `img` senza chiusura.
   - Commenti mai scritti; script, iframe, object, embed, link, meta e style tolti.
   - Altri tag: testo codificato come oggi.
   - Testo: grezzo con `<` trasformato in `&lt;`.
   - Un solo attributo per nome, il primo.
   - Attributi non URL (`alt`, `title`, `class`): grezzi con `"` trasformato in `&quot;`, fra virgolette doppie.
2. ACCOLTO B2: `href` e `src`.
   - Si decodifica una volta con `WebUtility.HtmlDecode`; se resta `&#` l'attributo si toglie.
   - Il valore deve passare `IsSafeLink` oppure `TryExternal`.
   - Si scrive `HtmlAttributeEncode` del valore decodificato, cosi il browser vede esattamente cio che e stato controllato. Superato «solo `&amp;`»: `?a=1&b=2` resta.
3. ACCOLTO C1: `target` solo `_blank`. `rel` normalizzato dopo il ciclo: tolto `opener`, aggiunto `noopener` su `a` con `_blank`.
4. ACCOLTO C2/C3 (Opus): `id` e `name` tolti dagli attributi ammessi. Prima `prd-review` nella descrizione catturava gli script della scheda e `name="cookie"` rompeva `document.cookie`; 0 ancore interne.
5. ACCOLTO H1: helper `App_Code/KeepStoreDescriptionHtml.vb` (`NormalizeDescription` e `Sanitize`), usato in `articolo.aspx.vb` da entrambi i chiamanti. Le funzioni private e `RemoveScriptBlocks` si spostano li.
6. ACCOLTO O2: `ProductCard.CleanUrl` e `main.aspx` non raggiungibili con gli ingressi attuali; nessuna modifica.
7. RIMANDATO O1: valori di `class` liberi (sovrapposizioni con il tema) e immagini http bloccate da `img-src` (606 descrizioni) vanno in coda: `PDP-DESCRIPTION-CLASS-IMG-1A`.
8. SCARTATO: restringere i selettori degli script (ChatGPT). Il rimedio minimo e nel filtro.

## Manifest
- A `App_Code/KeepStoreDescriptionHtml.vb`; M `articolo.aspx.vb` (solo spostamento e chiamate).
- A `Tools/Test-DescriptionHtml.ps1` e A `Tools/KeepStoreDescriptionHtmlHarness.vb`.
- Documenti: registro, Masterplan, `docs/decisioni/LINK-SANITIZE-SITE-1A.md`.

## Oracolo
- **Harness:**
  - vettori: entita numeriche, con e senza `;`; tab; `&Tab;`; `&colon;`; maiuscole; `vbscript:`, `data:`, `//host`, `http:host`; valore con `x"onerror=`; `title=x"onclick=`; `--!>`; href doppi; `_blank` con e senza `rel`; `rel="opener"`; `id`, `name` e `on*`;
  - casi buoni: `https://a/?x=1&amp;y=2`, `?a=1&b=2`, relativi, testo con entita;
  - **grammatica dell'uscita**: tolti i tag ammessi con attributi `="[^"<]*"`, non deve restare alcun `<`.
- **Sorgente:** `articolo.aspx.vb` senza `SanitizeHtmlAllowBasic` e `InnerHtml` della descrizione; l'helper senza `InnerHtml` e `OuterHtml`.
- **Mutazioni:** uscita via `InnerHtml`, valore URL grezzo in uscita, commenti scritti, `rel` aggiunto nel ciclo, `id` ammesso, controllo dello schema tolto.
- **LAB, una volta in scratch, sola lettura:** vecchio e nuovo sulle descrizioni HTML, confrontati sul DOM rianalizzato (nomi, attributi decodificati, testo); ogni differenza classificata per causa.
- **Browser:** la scheda di un articolo LAB con descrizione HTML si vede uguale.

Successo: tutto verde, test rosso prima dell'implementazione, differenze LAB solo delle cause previste. Limite: la prova nel browser con una descrizione ostile resta fuori (si usa la grammatica dell'uscita).
