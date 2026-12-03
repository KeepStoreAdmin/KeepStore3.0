# Decisione HOME-TOP-SEARCH-2A (M, base 055fff6a)

livello M | ChatGPT xhigh eseguita | revisore Opus eseguito | esecutore Opus 5.5

## Punti
1. `mode=marketplace` (ChatGPT BLOCCANTE): fatto ACCOLTO, blocco SCARTATO come blocco (Opus, verificato: `:122` e `:470` trattano a parte solo `guided` e `ai`, `marketplace` va nel ramo comune). Le chiavi si accendono con `Not guided AndAlso Not aiMode AndAlso Sort vuoto`, mai con `Mode = ""`; oracolo con l'URL reale `mode=marketplace&limit=10` e `limit=3`; mutante dedicato.
2. Codice/EAN esatto scavalcabile (entrambi BLOCCANTE): ACCOLTO. Nuova chiave `ExactId` (codice o EAN uguali alla richiesta) prima di tutte: guida v1, guided2, testata e pagina dei risultati (`SearchExactId`). guided2 senza `q` proietta `0 AS ExactId` (Opus c1, altrimenti 503).
3. Ordinamento scelto dal cliente (Opus): ACCOLTO. Testata: chiavi solo con `Sort` vuoto (F03 di `SearchSuggestCommercialContextHarness` resta valido). Catalogo: solo nel `Case Else` con `q`.
4. Testo delle forme (entrambi): ACCOLTO. Testata: `intent.SearchText` e `intent.Tokens` (gia senza «sotto 500»). Catalogo: `userCerca` con la stessa estrazione delle parole.
5. Query con il marchio prima (Opus c3): ACCOLTO con misura sul codice: il WHERE e un OR fra le parole, quindi «samsung tablet» porta custodie con la sola parola «samsung». Testata e catalogo aggiungono `Coverage` = quante parole originali (mai sinonimi) hanno una forma all'inizio di una parola di marchio o titolo, tra `IdTier` e `HeadRank`. `HeadRank` nella ricerca: titolo che inizia con la frase (2) o con una forma di una qualunque parola della richiesta (1); la guida resta sulla prima parola (invariata).
6. Funzione condivisa ed escape (entrambi): ACCOLTO. `App_Code/KeepStoreSearchHeadRank.vb`: estrazione parole (copia esatta di `ExtractTokens`), forme (radice + a/e/i/o), `EscapeLike` (`\`, `%`, `_`), proiezione con parametri propri legati da un adattatore (`@` o `?`). La guida usa le stesse forme. Mai `SqlEscapeLike` ne `?qPrefix` per le chiavi nuove.
7. Catalogo, «decidere prima della SELECT» (ChatGPT): SCARTATO (Opus, verificato `:1007` e `:1253-1256`): le colonne si proiettano sempre quando `userCerca` non e vuota e si usano solo nel ramo per rilevanza; fuori dal `ROW_NUMBER`, faccette (`strWhere2`) invariate.
8. «smartphone» (D) e seconda parola del titolo: limite dichiarato, nessuna euristica in piu. «sotto 500 notebook» con Invio va al catalogo senza interpretazione: limite (neutro).
9. 900 ms del redirect: problema preesistente; misura con `limit=3` su un codice reale prima e dopo.

## Piano
Manifest: `App_Code/KeepStoreSearchHeadRank.vb` (nuovo), `search_suggest.aspx.vb`, `articoli.aspx.vb`, `Tools/Test-TopSearchHeadRanking.ps1` (nuovo), `Tools/Test-GuideHeadNounRanking.ps1` e `Tools/Test-GuideRequirementMatch.ps1` (vincoli «header invariata» sostituiti), registro, Masterplan, `docs/decisioni/HOME-TOP-SEARCH-2A.md`.

## Oracolo
- Sorgente: condizione delle chiavi, ordine `ExactId, IdTier, Coverage, HeadRank` (guida `ExactId, IdTier, HeadRank[, ReqScore]`), zero in guided2, ramo del catalogo, parametri legati, escape.
- Modulo compilato: parole («sotto 500 notebook» via SearchText), forme, escape `no_ebook`, nessun valore nel testo SQL.
- LAB (`mode=marketplace&limit=10`): «notebook», «stampante», «tablet» con il prodotto nei primi 3; «cuffie» primo CUFFIE; «mouse» con 2 mouse veri nei primi 3 (MOUSE PAD non conta); «samsung tablet» con un TABLET nei primi 3; codice reale con `limit=3` primo e `strong.canRedirect`; `ordinamento=p_basso` e `p_popolarita`: sequenza di ID identica a prima su testata e catalogo; catalogo «notebook», «stampante», «tablet» con il prodotto nei primi 3; guida: parti LAB dei due test della guida verdi.
- Mutanti: chiavi solo con `Mode=""`; `ExactId` tolto; `ExactId` dopo `HeadRank`; chiavi anche con `Sort`; forme da `query`; escape `SqlEscapeLike`; guided2 senza `0 AS ExactId`; chiavi anche in `ai`.

## Criterio di successo e limiti
Successo: oracolo verde, mutanti rossi, test correlati verdi. Limiti: euristica sul titolo (accessorio con la parola in testa passa), parola a inizio parola e non a fine parola per `Coverage`, accenti dipendenti dalla collation, nessuna prova su produzione.
