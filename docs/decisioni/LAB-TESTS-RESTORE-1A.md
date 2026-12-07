# Decisione LAB-TESTS-RESTORE-1A: i quattro test che scrivono nel sito LAB partono solo da un LAB allineato, uno alla volta, e falliscono se non lo rimettono a posto (S)

livello S | ChatGPT xhigh eseguita | revisore Opus eseguito | esecutore Opus 5.5 high

## Fatti decisivi (verificati)
- Il piano di `Sync-KeepStoreLabSite.ps1` legge solo i file tracciati (`:175`) e salta quelli cancellati nella copia di lavoro (`:180`). Una classe nuova non ancora aggiunta a Git resta invisibile.
- Il primo `Sync-Site` sta dentro un `try` il cui `finally` scrive (PriceStates `:186-187`, HeadingLevels `:228-229`, TenantAccent `:245-246`, PdpOfferBox `:198-201`). Una guardia messa li scriverebbe comunque.
- TenantAccent esce in base a `$sourceFailed`, `$e2e` e `$mutantFail` (`:330`). Il ripristino fallito finisce solo in un `catch` muto (`:323`).
- Il runner lancia fino a 4 test insieme (`Run-KeepStoreRelatedTests.ps1:4,71`). Dopo 480 s usa `Kill()` (`:87-88`) e il `finally` non gira. PriceStates, PdpOfferBox e HeadingLevels chiudono all'avvio ogni Edge `ks-edge-` (`:184`, `:195`, `:224`).
- Il piano scrive con `Write-Host`. Chiamato nello stesso processo darebbe zero righe, cioe un falso PASS (Opus).

## Punti
- Guardia `Tools/KeepStoreLabSiteGuard.ps1`: ACCOLTA.
  - `Get-LabSiteDrift` lancia il piano come processo figlio. La deriva e vuota solo con uscita 0 **e** con la riga `LAB_SYNC_PLAN`, togliendo i soli file propri del test (uguaglianza esatta, minuscole, `/`).
  - Aggiunge alla deriva i file non tracciati della copia di lavoro (codice, CSS, JS) assenti o diversi nel LAB, e i file tracciati cancellati nella copia di lavoro ma presenti nel LAB.
- Posizione: la guardia va PRIMA del `try`, e in PriceStates dopo `-SkipSite`. ACCOLTO (BLOCCANTE per entrambi).
- TenantAccent: ripristino con confronto byte per byte e file assenti verificati come assenti, dentro la condizione d'uscita. ACCOLTO.
- Concorrenza: ACCOLTO.
  - `Lock-LabSiteTests` tiene `C:\Temp\KeepStoreLabSiteTests.lock` aperto con `FileShare None` per tutta la vita del processo; il sistema lo rilascia anche dopo un `Kill`.
  - Se il lucchetto e preso, o c'e `KeepStoreLabSiteSync.lock`, il test si ferma con `LAB_BUSY`.
  - `Sync-KeepStoreLabSite.ps1 -Apply` e `-Restore` rifiutano (`LOCKED`) mentre un test tiene il lucchetto.
  - Il runner lancia da soli i test che caricano la guardia, con nient'altro in parallelo. Dopo un `Kill` di uno di loro stampa di ricontrollare il LAB col piano.
- Messaggio della guardia: «commit sul ramo del task, poi `Tools/Sync-KeepStoreLabSite.ps1 -Apply`». ACCOLTO (Opus).
- D, il divieto di lanciarli: CADE, con guardia, lucchetto e runner in serie.
- Collegamenti nel percorso e `ShotDir` dentro il sito: SCARTATI (OPZIONALE per Opus; il LAB e una cartella locale e il piano li controlla gia in `-Apply`).
- Edge chiuso agli altri test lanciati a mano in parallelo: resta la regola «mai test col browser in parallelo». Il runner ora li isola.
- `$siteBefore` morto in PdpOfferBox: fuori perimetro.

## Manifest
- `Tools/KeepStoreLabSiteGuard.ps1` (nuovo);
- `Tools/Test-LabSiteGuard.ps1` (nuovo);
- i quattro test;
- `Tools/Sync-KeepStoreLabSite.ps1`, solo il lucchetto dei test;
- `Tools/Run-KeepStoreRelatedTests.ps1`;
- documenti.

## Oracolo e mutanti (`Test-LabSiteGuard.ps1`)
Funzione, su repository e sito finti con `-TestSite`:
- deriva vuota se differisce solo un file proprio;
- non vuota con:
  - un altro file diverso;
  - un file mancante;
  - un file di codice solo-LAB;
  - un file nuovo non tracciato;
  - un tracciato cancellato ma presente nel LAB;
  - un piano che fallisce;
- lucchetto: il secondo processo riceve `LAB_BUSY` e il lucchetto torna libero dopo l'uscita.

Comportamento:
- un test lanciato con il LAB non allineato esce 1 e il sito resta byte per byte com'era;
- `Sync -Apply` rifiuta mentre un test tiene il lucchetto.

Sorgente:
- nei quattro test la guardia sta prima del `try`;
- TenantAccent non ha piu il `catch` muto;
- il runner ha la regola di serie.

Mutanti: filtro dei propri file per prefisso, uscita del piano ignorata, non tracciati ignorati, lucchetto non tenuto, guardia dentro il `try`.

LAB: TenantAccent e PdpOfferBox senza mutazioni (i piu brevi) girano verdi col LAB allineato, e dopo il piano resta a zero.

## Limiti
- Il test di sorgente controlla la posizione della guardia, non ogni percorso di scrittura.
- PriceStates e HeadingLevels non sono lanciati interi (lunghi). Il loro cambiamento e identico a quello di PdpOfferBox.
