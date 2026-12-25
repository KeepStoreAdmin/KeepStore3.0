# REVIEW-MODERATION-1A — recensioni con voto basso in attesa di approvazione

**Regola del PO (25/12/2026):** aspettano l'approvazione «solo quelle con voto basso», «va bene 1 e 2 stelle»; interruttore spento all'inizio. Le altre escono subito.

## Come funziona

- Voce `KeepStore.ReviewModeration.Enabled` in `appSettings.config`. Assente, vuota o `false`: tutto esce subito, come prima. Qualunque altro valore, anche scritto male, trattiene le recensioni con 1 o 2 stelle.
- Colonna esistente `articoli_recensioni.Approvata`: 0 in attesa, 1 pubblicata, 2 nascosta. Il sito mostra solo 1 e scrive solo 0 o 1; il 2 lo scrive il gestionale. Nessun campo nuovo, nessuno script. Le recensioni gia pubblicate restano come sono.
- La pagina dichiara la regola e chi scrive una recensione trattenuta legge «Grazie! La tua recensione è in attesa di approvazione.»

## Pubblicazione

1. Copiare prima `App_Code/KeepStoreReviewModeration.vb`, poi `articolo.aspx.vb` e `articolo.aspx`. Senza la classe la scheda prodotto da errore.
2. **Non accendere l'interruttore** finche il gestionale non e rilasciato con la schermata «Recensioni articoli»: le recensioni resterebbero in attesa senza un posto dove approvarle.
3. La schermata e pronta in `KeepStoreRepo` `master` `bb643bf` (`GESTIONALE-RECENSIONI-1A`, tasto «Recensioni» in Lista articoli), **non ancora rilasciata**. Dopo il rilascio: `<add key="KeepStore.ReviewModeration.Enabled" value="true" />` in `appSettings.config`, con **lo stesso valore su tutti i siti dello stesso database**. Le recensioni sono dell'articolo, non dell'azienda: un sito spento pubblicherebbe anche per gli altri. Poi riciclo del pool e controllo che sotto «Scrivi una recensione» compaia la frase sulle recensioni con 1 o 2 stelle.
4. Per spegnere: valore vuoto. Quelle gia in attesa restano in attesa finche non si approvano.

## Rischio da verificare prima di accendere

Trattenere solo le recensioni negative rende la media piu alta per il tempo dell'attesa e puo essere contestato come scorretto verso i consumatori: il PO e avvisato e deve sentire il suo consulente. Le recensioni vere vanno approvate anche se negative; si bloccano spam, insulti e falsi.

## Rimandati

Messaggio di ringraziamento legato all'articolo (oggi un'altra scheda aperta nello stesso istante puo consumarlo) e doppioni inviati insieme da due sessioni: difetti gia presenti prima di questo task.
