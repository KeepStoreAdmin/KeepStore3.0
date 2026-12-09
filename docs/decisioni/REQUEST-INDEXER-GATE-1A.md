# Decisione REQUEST-INDEXER-GATE-1A

Livello S (ChatGPT xhigh, revisore Opus, esecutore Opus 5.5). Base 780da53f. Nuovo gate CI `REQUEST_INDEXER` che vieta nel sito le letture miste di HttpRequest (cercano anche cookie e variabili del server). Nessun file del sito cambia; oggi nessun uso da correggere.

## Punti
- Fatto 3 «0 occorrenze»: SMENTITO (ChatGPT, confermato da Opus): prima del taglio dei commenti R1 trova 3 righe (`SearchSuggestCommercialSupport.vb:66`, `carrello.aspx.vb:1559`, `search_suggest.aspx.vb:1237`), tutte commenti interi (misurato). Corretto qui.
- B1 taglio dei commenti che nasconde codice (XML literal VB con apostrofo, `"<%--"` in stringa di un handler): ACCOLTO. Si tolgono SOLO le righe di commento intere dei `.vb` (prima cosa non spaziale `'`, U+2018, U+2019 o `REM`); nessun taglio nei `.vb` che contengono `<%=` e nessun taglio nel markup e negli handler. Un commento in coda e ora un falso positivo a fail chiuso (oggi 0). Misurato: 0 `.vb` con `<%=`, nessuna occorrenza nel markup nemmeno nei commenti.
- B2 identificatori tra parentesi quadre (`[Request]`, `.[Item]`, `.[Params]`): ACCOLTO (Opus CONSIGLIATO, ChatGPT BLOCCANTE): nomi `\[?\bNome\b\]?`.
- B3 oracolo che salta il filtro delle estensioni (mutante «solo .vb» sopravvive): ACCOLTO. I casi passano da `Test-IsScanned` (stessa funzione dell'albero vero); casi espliciti vero/falso per ogni estensione, `Tools/`, `.js`, maiuscole; almeno un file per ogni estensione presente (`.vb .aspx .ascx .master .ashx .asax`), controllato anche con `-SkipMutants`.
- C1 falso positivo `Request_ (`: ACCOLTO (OPZIONALE): continuazione di riga riconosciuta solo come spazio + `_` + fine riga; `Request_` non e piu `Request`.
- C2 mutanti in CI: ACCOLTO (entrambi): il gate gira senza `-SkipMutants` (circa 3 s, misurato).
- Opus (c) parametri `req As HttpRequest` (7 in `App_Code/KeepStoreAnalyticsGetModule.vb` e `KeepStoreSecurity.vb`, misurato): ACCOLTO, `req` nelle regole come `Request` (oggi 0 letture miste con `req`).
- Opus (c) e ChatGPT `With Request ... .Item("q")`: ACCOLTO come R5: `With` seguito da un'espressione che finisce con `Request`, `req` o `Unvalidated` (oggi 0).
- `Unvalidated.Params`: SCARTATO come forma (non esiste, ChatGPT); resta coperto da R4 senza costo.
- Stringhe interpolate e su piu righe: nessun rischio con il taglio delle sole righe intere (Opus: in Bin non c'e il compilatore Roslyn, misurato 0 file CodeDom/roslyn).
- Analisi con Roslyn: RIMANDATO, non necessaria.

## Piano e manifest
`Tools/Test-RequestIndexerGate.ps1` (nuovo, ASCII CRLF), `Tools/Invoke-KeepStoreCiGates.ps1` (`Invoke-CiGate 'REQUEST_INDEXER' ... @()` prima di PRECOMPILE), registro, Masterplan, `docs/decisioni/REQUEST-INDEXER-GATE-1A.md`.

## Oracolo e mutazioni
Rosso prima: i casi nuovi (M17-M30) falliscono con la bozza. Mutazioni dell'implementazione da far fallire, una volta: (1) `Test-IsScanned` solo `.vb`; (2) R2 tolta; (3) senza `(?i)`; (4) taglio dei commenti in coda riattivato; (5) senza parentesi quadre; (6) R5 tolta. Criterio: albero vero PASS, ogni mutazione FAIL, CI verde con il gate nell'elenco.

## Limiti
Controllo testuale, non per tipi: alias con altri nomi (`Dim r = Request : r("q")`), `CallByName` e riflessione non sono visti; una stringa con `Request(` o un commento in coda danno un falso positivo (fail chiuso). Fuori scope: `Request.Form` su pagine solo GET.
