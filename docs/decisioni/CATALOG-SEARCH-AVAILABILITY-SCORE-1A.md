# Decisione CATALOG-SEARCH-AVAILABILITY-SCORE-1A — la ricerca del catalogo premia chi e disponibile davvero (M)

scelte usate: livello M | ChatGPT xhigh (eseguita) | revisore Opus (eseguito) | esecutore Opus 5.5 high

## Fatti verificati da CODE
- LAB: `Disponibilita` = 0 in tutte le 18.411 righe di `articoli_giacenze` e nelle 4.337 di `vsuperarticoli` (listino 1); gestionale la scrive solo a 0 negli INSERT. Il premio di 600 non scatta mai; `Disponibilita DESC` in `P_disponibilita` non ordina nulla (oggi: disponibili, offerte, id decrescente; misurato su 6 ricerche).
- Vista: 0 righe con `Giacenza` o `Impegnata` NULL, 3.039 con netto negativo.
- La query e solo di `articoli.aspx.vb` (Opus: HOME, vetrina, wishlist hanno query proprie). `Disponibilita` resta proiettata (`:982`, la card la passa all'helper che la ignora) e resta il controllo NULL di `SearchSuggestCommercialSupport.vb:242` (non e ranking).

## Punti
1. ACCOLTO — Premio `:949`: `ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1` (forma di `:1100`, allineata a card, sfaccettature e suggerimenti; Opus OPZIONALE accolto, ChatGPT NULL: 0 righe divergenti, asimmetria con `:1099/:1246` dichiarata).
2. ACCOLTO (variante) — `P_disponibilita` `:1242`: `(ROUND(Giacenza-Impegnata,5)>=1) DESC, InOfferta DESC, (Giacenza-Impegnata) DESC, id DESC`. Si toglie la chiave morta e il netto entra DOPO le offerte: l'ordine visto oggi (disponibili, offerte) non cambia, a parita di offerta prima chi ha piu pezzi invece dell'id. SCARTATA la forma «piu pezzi prima delle offerte» (Opus c1): toglierebbe peso alle offerte, decisione commerciale non chiesta.
3. ACCOLTO — Esempi di B riscritti: CASE a primo ramo vero (marca 1600, D1 2600, D2 1000 non raggiungibili); le fasce iniziali distano >= 100.000, il premio non supera mai chiavi di testa ne fasce; decide fra articoli della stessa fascia testuale con differenza < 600 di visite/bonus (le visite fino a 999 possono ancora vincere: effetto moderato, misurato).
4. ACCOLTO — `Tools/Test-AvailabilityFilterWholePiece.ps1` S03 (`:33`) aggiornato alla nuova chiave, conservando il controllo sul vecchio `>0`.
5. SCARTATO — `Tools/Test-CatalogSortSignals.cjs` come gate (storico, richiede baseline). NON VERIFICABILE altri database con `Disponibilita` valorizzata da altri: non cambia il piano (la fonte diventa il netto ovunque).

## Oracolo (test scritto prima, visto rosso): `Tools/Test-CatalogSearchAvailabilityScore.ps1`
- S: nuove espressioni presenti, `COALESCE(Disponibilita,0)>0` e `Disponibilita DESC` assenti, premio dopo le chiavi di testa.
- L (`-Lab`, riga 32532 dell'articolo 20063, impronta e ripristino come PR 793): (1) ricerca in cui l'articolo ha concorrenti della stessa fascia entro 600: posizione a netto 4 migliore che a netto 0,5 (sulla stable uguale: rosso); (2) netto 0,5 non prende il premio (mutazione `>0` rossa); (3) `P_disponibilita` filtrato per marca: a Giacenza 1000 l'articolo sale fra i non in offerta (sulla stable resta per id: rosso).
- Mutazioni: premio tolto, ritorno a `Disponibilita`, soglia `>0`, chiave del netto crescente.
- Misura prima/dopo sulle prime 12 posizioni di 6 ricerche (rilevanza e `P_disponibilita`), riportata nella voce del Masterplan.

## Limiti
Il ranking cambia per tutte le aziende che usano il catalogo (voluto: e l'intenzione del codice, mai attiva). Nessun database, nessun gestionale, nessun prezzo.
