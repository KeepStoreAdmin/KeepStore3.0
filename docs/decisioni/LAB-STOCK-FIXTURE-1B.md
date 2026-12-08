# Decisione LAB-STOCK-FIXTURE-1B (M) — 08/12/2026

Livello M confermato (solo `Tools/`). ChatGPT xhigh e revisore Opus eseguiti; nessun disaccordo fra i due, nessuna decisione del PO.

## Punti
1. ACCOLTO (BLOCCANTE, entrambi) righe inserite: nuova `Add-OwnedStockRow` nell'aiuto. Dopo il lucchetto: rifiuta (magazzino 1, TCId -1); 0 righe per (articolo, magazzino, TCid) altrimenti `LAB_OWNED_ROW_EXISTS` (mai adottare); legge `M = MAX(id)`; scrive nel diario l'intenzione `OWNED MagazziniId=m TCId=t` con Id = M **prima** dell'INSERT; INSERT con guardia UUID e `ScortaMinima` = sentinella `4242.42424` (0 righe oggi; non pilota «Pochi pezzi», `AvailabilityDisplayHelper.vb:102-103`); nella stessa chiamata `ROW_COUNT()|LAST_INSERT_ID()` = `1|id>M`. Ripristino: DELETE per articolo+magazzino+TCid+`id > M`+sentinella+guardia, mai (1,-1); poi 0 righe con lo stesso predicato senza sentinella. Idempotente: funziona anche se l'INSERT non e avvenuto.
2. ACCOLTO (BLOCCANTE) L07 di HomeCanonical vacuo: richiede `$u.Count -gt 0`.
3. ACCOLTO (BLOCCANTE) Compare non carica `KeepStoreLabSiteHttp.ps1` (ridefinisce `Check`, `$root` assente): definisce `$tmp`, `$utf8`, `$labSql`; le sue SQL passano a `Invoke-SqlChecked`.
4. ACCOLTO (CONSIGLIATO) HOME: la rotazione spiega l'intermittenza (revisore: ~15% per corsa con 15 ricariche, ~0,06% con 40). `InOrdine` della fixture 900 (sopra il massimo 32 misurato), 40 ricariche, carte vuote = FAIL marcato `HOME_NON_OSSERVATO`, mai PASS; anche in Compare. Il test verifica «In arrivo: 900» nella scheda: prova che la vista legge la riga del magazzino 1.
5. ACCOLTO controllo delle colonne `ON UPDATE` dentro `Start-LabFixture` (Wishlist e Compare lo avevano).
6. ACCOLTO Wishlist: fotografia e impostazione completa di 21959 (1/1), 18503 (Giacenza 1, Impegnata per passo, esaurito = 1), 20063 (11/7, netto 4); precondizione 0 righe di PROVA nel carrello per i tre articoli (misurato 0) altrimenti stop; insert con `Get-WishlistInsertSql`; pulizie indipendenti (fixture, wishlist dei 3 articoli, carrello oltre `cartMax`), un controllo ciascuna. Articoli coincidenti rifiutati.
7. ACCOLTO Compare: fotografia di 18503 e 20063, 20063 netto 4, `finally` con pulizie in try separati (ripristino prima, poi browser, poi cartella).
8. ACCOLTO `Test-FixtureOrder`: tre test in piu, righe di commento ignorate, vietato `Invoke-LabSql`, `Add-OwnedStockRow` conta come scrittura; mutazione «lucchetto solo in un commento» respinta.
9. ACCOLTO (OPZIONALE) diario scritto su file temporaneo e poi sostituito.
10. SCARTATO togliere `-LabSite`: resta per i controlli propri dei file (ridondanti ma innocui); il lucchetto controlla la cartella predefinita, che e la stessa.
11. RIMANDATO pulizia wishlist non esclusiva per proprieta (righe nuove degli stessi articoli oltre il massimo, sotto lucchetto, utente di prova): peso basso, limite dichiarato. Altri scrittori fuori dalle giacenze (`Test-VetrinaInternaScreen` `articoli.Descrizione1`, `Test-ExportFeedEngine` `articoli.NoPromo`): fuori task, una riga nel registro.

## Piano e manifest
`Tools/KeepStoreLabStockFixture.ps1`, `Tools/Test-LabStockFixture.ps1`, `Tools/Test-WishlistUnavailableBuy.ps1`, `Tools/Test-HomeCanonicalStock.ps1`, `Tools/Test-CompareHomeFractionBuy.ps1`; registro, Masterplan, `docs/decisioni/LAB-STOCK-FIXTURE-1B.md`. Nessun file del sito.

## Oracolo e mutazioni
Rosso prima: `Test-LabStockFixture` (sorgente) con i tre test nella lista; `Test-WishlistUnavailableBuy -Lab` L10. Nuovi scenari `-Lab`: S6 riga posseduta inserita e tolta, S7 riga gia presente rifiutata, S8 processo interrotto dopo l'INSERT recuperato dal diario, S9 (1,-1) rifiutato. Mutazioni: M7 lucchetto in un commento, M8 ripristino OWNED ignorato, M9 precondizione tolta, M10 (1,-1) ammesso.
Successo: i tre test `-Lab` verdi (HomeCanonical due giri), `Test-LabStockFixture -Lab` verde con tutte le mutazioni scoperte, LAB come prima (righe, nessuna sentinella, nessun diario).
Limiti: il runner dei test correlati non passa `-Lab`; HOME resta probabilistica (fallimento dichiarato, non nascosto).
