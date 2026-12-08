# Decisione LAB-STOCK-FIXTURE-1A (M) — ChatGPT xhigh eseguita, revisore Opus eseguita, esecutore Opus 5.5

Misure di CODE (LAB, UUID verificato): QUOTE riletto = valore salvato su 18462 righe x 5 colonne, anche riscritto in una tabella TEMPORARY DOUBLE(15,5) (0 differenze); nessun trigger su `articoli_giacenze`/`wishlist`; su `articoli` 2 trigger (AggiornaArticolo AFTER UPDATE: ricalcola `abilitato` di settori e categorie, lo stesso che scatta a ogni visita della scheda, `articolo.aspx.vb:2046`); visite 20063 = 3101, 21070 = 991 (`LEAST(visite,999)` nel punteggio, `articoli.aspx.vb:956`, e chiave `visite DESC`, `:1250`).

| Punto | Esito | Prova |
|---|---|---|
| Fixture impostata, non pinnata; ripristino da fotografia QUOTE (A, B, D) | ACCOLTO | fatti 1-4 del pacchetto; misura sopra |
| Esattezza binaria (ChatGPT BLOCCANTE) | ACCOLTO e CHIUSO con la misura; il controllo del ripristino usa `col <=> 'valore'` (uguaglianza esatta, NULL compresi) | misura TEMPORARY |
| Impronta con CONCAT_WS che salta i NULL (Opus) | ACCOLTO: la verifica non usa piu l'impronta testuale | bozza :32 |
| Lucchetto prima della fotografia (entrambi) | ACCOLTO: `Enter-LabSiteTest -OwnFiles @()` -> fotografia -> scritture nel try | `KeepStoreLabSiteGuard.ps1:102` restituisce false: `exit 1` esplicito |
| Letture '' e pulizia wishlist (entrambi, BLOCCANTE) | ACCOLTO: letture controllate, si cancella solo `id_wishlist > max letto AND id_utente AND id_articolo`; MAX 0 accettato | `Test-AvailabilityThreshold.ps1:112,144-148`, `Test-WishlistStockDisplay.ps1:109` |
| Ripristino fallito -> uscita 0 (Opus BLOCCANTE) | ACCOLTO: ogni test fa `Check $restored`, ripristino giacenze e pulizia wishlist in try separati, `Close-LabSite` sempre | bozza :79 |
| Guardia UUID sull'INSERT (registro, entrambi) | ACCOLTO: `INSERT ... SELECT x.u, x.a FROM (... UNION ALL ...) x WHERE @@server_uuid = '...'`, aiuto comune | `:130`, `:129` |
| Oracolo del premio (ChatGPT CONSIGLIATO, Opus c1 visite) | ACCOLTO in forma misurabile: fotografia delle visite di 20063/21070; L00 con visite pari (200/200) attende B davanti (vantaggio di base d <= 0), poi 300/200 per L01-L03 (A davanti prova d > -100): con il test verde il vantaggio di A sta in (0, 100], quindi senza il premio A resterebbe davanti. Visite rimesse dalla fotografia | `articoli.aspx.vb:956,1250` |
| Ipotesi C (pareggio 7 + nB) | SCARTATO (Opus): il netto non e chiave della rilevanza, basta A >= 1; B e X/Y come relazioni (netto B >= 1, X > Y >= 1, offerta 0, X.id < Y.id) | `:1250` |
| Diario della fotografia (Opus c2) | ACCOLTO: `C:\Temp\KeepStoreLabStockFixture.pending.txt` scritto prima della prima scrittura, cancellato dopo il ripristino verificato; se c'e all'avvio si ripristina da li (righe validate: tabella in elenco, interi, assegnazioni solo numeri tra apici o NULL) | interruzioni del processo |
| Invoke-Sql condiviso | NON toccato (36 test, conteggio di ChatGPT giusto); `Invoke-SqlChecked` nel nuovo aiuto | `KeepStoreLabSiteHttp.ps1:16` |
| Test-GuardPosition non riusabile (entrambi) | ACCOLTO: controllo nuovo nel nuovo `Tools/Test-LabStockFixture.ps1` (Enter < Start-LabFixture < Add-StockSnapshot < prima scrittura, ripristino nel finally, niente SQL non controllato) con mutante M6; `Test-LabSiteGuard.ps1` non toccato | `:146-153` |
| Runner senza -Lab | RIMANDATO/noto: la prova LAB si lancia a mano; i cinque diventano esclusivi nel runner | `Run-KeepStoreRelatedTests.ps1:67,82` |
| Altri scrittori di 18503 senza guardia (Opus c3); `Test-WishlistUnavailableBuy` rotto dalla copia (c4) | RIMANDATO: righe nel registro | `Test-WishlistUnavailableBuy.ps1:183,208` |

Piano: `Tools/KeepStoreLabStockFixture.ps1` (Invoke-SqlChecked, Get-StockSnapshot, Get-VisitsSnapshot, Set-StockRow con rilettura, Set-Visits, Restore-Snapshot con `<=>`, diario, Get-WishlistInsertSql); i cinque test usano l'aiuto; `Tools/Test-LabStockFixture.ps1` nuovo (ordine nei cinque test; con -Lab l'aiuto vero sul LAB e le mutazioni, tutto rimesso).
Fixture: Filter/Fraction 20063 = 11/7/in arrivo 30; Threshold = 11/7/30 e ScortaMinima 1; Search 20063 = 11/7; Wishlist 20063 11/7/30, 21959 1/1/0, 18503 1/1/32, 22070 0/0/0.
Oracolo e mutazioni (una volta, in Test-LabStockFixture): M1 ripristino a valori fissi -> rosso; M2 client finto che stampa `ksval 1` ed esce 3 -> Invoke-SqlChecked deve fermarsi; M3 INSERT senza guardia con UUID sbagliato -> righe inserite (rosso), con guardia 0; M4 Set-StockRow senza rilettura con 1.000001 -> nessun LAB_SET_FAILED (rosso); M5 diario ignorato -> riga non rimessa (rosso); M6 lucchetto dopo la fotografia -> controllo d'ordine rosso.
Successo: le cinque prove -Lab verdi sul LAB allineato, righe e visite identiche alla fotografia, wishlist di PROVA come prima, lista dei fallimenti noti invariata.
Limiti: certifica il LAB; i fatti di sola lettura (21070, 21393, 21665, azienda 5:2, 21959/18503 come articoli) possono ancora cambiare con una copia, e allora il test si ferma rosso, mai verde per errore; le visite di 20063 crescono a ogni scheda aperta (come prima).
