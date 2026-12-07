# Decisione CART-QTY-INTEGER-1A — il carrello accetta solo quantita intere da 1 a 9999 (L)

scelte usate: livello L | ChatGPT xhigh (eseguita) | revisore Opus (eseguito) | esecutore Opus 5.5 high

## Fatti verificati da CODE (oltre al pacchetto)
- Il difetto arriva all'ordine (Opus, verificato): «Aggiorna» con 0.5 salva 0,5; `controlla_articoli_quantita_zero` (`carrello.aspx.vb:6345`) vuole solo > 0; `ordine.aspx.vb:1323` richiama `RevalidateCurrentCart(..., Nothing)` che controlla solo gli override. ChatGPT «Fatto 6 SMENTITO» SCARTATO: `SendOrder:3611` ferma un solo POST, non il percorso «Aggiorna» poi checkout.
- Parser (ChatGPT e Opus, verificato `carrello.aspx.vb:66-79, 125`): «0.500» -> 500, «0.002» -> 2, «1e3» -> 1000, «1,125» -> 1125. Serve una regola sul TESTO, non solo sul valore.
- `vcarrello.Qnt` e `carrello.Qnt` sono DOUBLE(15,8) (LAB): `Eval("qnt")` in it-IT mostra «2» e «0,5». Gli interi passano la regola del testo.
- Con una riga non valida il motore asincrono non parte (`checkout-ui.js:518`) e i pulsanti «Aggiorna» restano visibili (`cart-ui.css:2732` li nasconde solo con `ks-cart-quantity-async-ready`): il cliente puo correggere o rimuovere (form separato).
- Gestionale: la tabella `carrello` e solo del sito. LAB: 5 articoli in KG, ma tutte le vie di aggiunta vendono gia solo interi: nessuna decisione del PO (D5) perche il task non cambia cosa si puo comprare, chiude solo l'aggiornamento.

## Punti
1. ACCOLTO — Regola unica nuova `App_Code/CartQuantityRule.vb`: `TryParseLineText` (Trim, `^[0-9]{1,4}$` CultureInvariant, `Integer.TryParse` None/Invariant, 1..9999) e `IsValidLineQuantity` (Decimal intero 1..9999); messaggio unico «Inserisci una quantità intera da 1 a 9999.» come `cart_quantity_async.aspx.vb:75`.
2. ACCOLTO — `carrello.aspx.vb`: `ReadCartRowFromItem` usa `TryParseLineText` (testo non valido = 0); `TryBuildCartQuantityMutationRequests` blocca con `IsValidLineQuantity` e il messaggio unico; `controlla_articoli_quantita_zero` usa `TryParseLineText`.
3. ACCOLTO — `CartMutationService.IsValidQuantity` = `IsValidLineQuantity` (aggiunta singola, a lotti, aggiornamento: quantita FINALE intera <= 9999; B e un cambio voluto, coerente con le vie di aggiunta).
4. ACCOLTO — `RevalidateCurrentCart`: nuovo parametro opzionale `enforceLineQuantityRule = True`; dopo gli override ogni riga deve rispettare `IsValidLineQuantity`, altrimenti blocco con il messaggio unico. Copre caricamento, aggiornamento, ordine (`ordine.aspx.vb:1323`).
5. ACCOLTO (variante) — Fusione al login (`CartOwnershipService.vb:113`) passa `False`: comportamento invariato (limite 9999999), nessuna riga ospite persa e nessun troncamento; la riga fusa oltre 9999 o storica frazionaria viene poi bloccata nel carrello finche il cliente non la corregge. SCARTATE le alternative di Opus (troncare a 9999 con avviso, lasciare la riga non fusa): cambiano dati o creano stati nuovi; quella scelta non chiede una decisione del PO perche non toglie nulla al cliente.
6. ACCOLTO — Testo di `Qnt_Errata` (`carrello.aspx:497-499`) sulla regola nuova.
7. SCARTATO — Messaggio di `articoli.aspx.vb:1917` per righe storiche frazionarie: caso solo storico, gia bloccato in sicurezza dal punto 3. RIMANDATO — formattazione Invariant del campo (gli interi DOUBLE escono gia come cifre), payload di idempotenza (con interi irrilevanti), conteggio dell'intestazione.

## Oracolo (test scritto prima, visto rosso): `Tools/Test-CartQuantityInteger.ps1`
- S: `CartQuantityRule` compilato da solo: testo «1», «9999», « 2 » ok; «0», «10000», «0.5», «0,5», «0.500», «0.002», «1e3», «+2», «-1», «1,125», cifre arabe, vuoto no; valore 1, 9999 ok; 0, 0.5, 1.5, 10000 no. Cablaggio nei punti 2-5 e testo di `Qnt_Errata`.
- L (`-Lab`, Edge, articolo 20063): «Aggiorna» con 0.5, 0,5, 1.5, 0.002, 1e3, 10000 -> riga ferma a 1 e messaggio; 2 accettato; riga scritta 0,5 sul LAB -> messaggio al caricamento e «Aggiorna» con 0,5 bloccato; correzione a 1 accettata; carrello svuotato.
- Mutazioni: M1 regex che ammette `.`/`,`; M2 senza controllo intero; M3 limite 9999999; M4 controllo per riga tolto dalla rivalidazione (L08); M5 `ReadCartRowFromItem` torna al parser monetario («0.002» -> 2).

## Criterio di successo e limiti
Nessuna quantita non intera o oltre 9999 entra o resta nel carrello senza blocco; ordine bloccato dalla stessa rivalidazione. Limiti: l'invio dell'ordine reale non si prova (serve login e checkout; coperto dalla stessa funzione di `ordine.aspx.vb:1323`); fusione oltre 9999 non provata dal vivo (comportamento invariato, controllo del sorgente). Nessun database, nessun gestionale.
