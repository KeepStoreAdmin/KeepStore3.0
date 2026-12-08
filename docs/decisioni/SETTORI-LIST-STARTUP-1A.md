# Decisione SETTORI-LIST-STARTUP-1A

livello S | ChatGPT xhigh (eseguita) | revisore Opus (eseguita) | esecutore Opus 5.5 high

**Fatto riprodotto sul LAB.** Settore di prova con due categorie omonime senza articoli: Default, articoli e privacy rimandano a `InternalError.htm` per un visitatore nuovo; il registro eventi (1309) riporta `ArgumentOutOfRangeException` in `Settore.controllaSottoLivelli`, lo stesso errore del sito nuovo del PO.

## Punti
- **ACCOLTO.** H1: togliere la chiamata (`Page.master.vb:1047-1049`). La lista non ha lettori; il menu usa `CatalogMenuProvider`, che raggruppa per id e regge nomi NULL (Opus 3).
- **ACCOLTO.** H2: cancellare `Settore.vb`, `Categoria.vb` e `SottoLivello.vb`, codice morto (riferimenti cercati da ChatGPT e Opus e con git grep). La correzione per id resta SCARTATA: manterrebbe codice senza utenti.
- **ACCOLTO.** Diagnosi corretta: anche due tipologie omonime adiacenti danno lo stesso errore, su qualunque sito, non solo su uno nuovo. L'indice 1 dell'array non si raggiunge.
- **ACCOLTO.** Connessione mai chiusa con zero righe (Opus c): sparisce con la cancellazione.
- **ACCOLTO.** BLOCCANTI di ChatGPT sul test:
  - l'attesa del sito usa `search_complete.aspx`, ponte senza master;
  - `AUTO_INCREMENT` viene letto prima (stats_expiry 0) e rimesso, con verifica;
  - il mutante vale solo con la firma nel registro eventi (eccezione, metodo, percorso del sito);
  - poi codice nuovo, con pagine 200 e lo stesso menu della base.
- **ACCOLTO.** Opus: `Ordinamento` di prova unico. Misura: un settore del LAB ha già 9999, quindi la prova usa 10007.
- **ACCOLTO.** S3 controlla l'uscita di git (1 = nessuna corrispondenza).
- **SCARTATO.** Interruttore `Abilitato` (Opus 4). Prima e dopo bastano già: la base senza righe di prova dà 200, poi con le righe di prova il codice vecchio va in errore con la firma e il codice nuovo dà 200.
- **SCARTATO.** `d87ecb47` come prova: tolto dalla motivazione.
- **RIMANDATO.** Etichetta vuota nel menu per categorie con nome NULL: estetica, non blocca l'avvio.

## Piano e manifest
- M `Page.master.vb` (3 righe).
- D `App_Code/Settore.vb`, `App_Code/Categoria.vb`, `App_Code/SottoLivello.vb`.
- A `Tools/Test-SettoriListStartup.ps1`.
- Registro, Masterplan, decisione.

**Rilascio:** `Page.master.vb` e le tre cancellazioni sempre insieme. Le classi senza il master nuovo non compilano.

## Oracolo e mutanti
- Test LAB: S1-S3, B1, F1, M1 (codice della stable rimesso: errore con firma), G1, G2, Z1.
- Mutanti sul sorgente:
  - chiamata rimessa nel master: S1 rosso;
  - classe rimessa: S2 e S3 rossi.

## Successo e limiti
**Successo:** test PASS, gate sulla copia pulita (precompilazione senza le classi), CI verde.

**Limiti:**
- Il sito del PO non è provato direttamente: stessa causa, riprodotta sul LAB.
- Errore `KeepStoreDescriptionHtml` su taikun e webaffare: pubblicazione parziale (manca `App_Code/KeepStoreDescriptionHtml.vb`), nessuna modifica del codice.
