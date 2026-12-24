scelte: livello S | ChatGPT GPT-6.3 Astra effort high | revisore Opus 5.5 effort high | esecutore Opus 5.6

# Decisione NEWSLETTER-LAB-TESTS-1A (livello S, base b875a310, 25/12/2026)

## Fatti
- Dal 23/12/2026 il LAB e la copia di `taikun`: oggetti newsletter presenti (2 tabelle, 6 routine, 5 trigger). C00 di `Test-NewsletterConfirmation` e `Test-NewsletterRegistration` voleva un LAB vuoto e fermava le prove; la loro uscita cancellava gli oggetti con il rollback.
- `NewsletterConfermaRichiedi` cancella le richieste mai confermate scadute da 30 giorni, di chiunque: su un LAB pieno sono righe vere.

## Piano
- `Tools/KeepStoreLabNewsletterState.ps1` (nuovo): stato presenti (2/6/5) o assenti (0/0/0 e nessun indice, vista o registro), altro = stop; impronta di definizioni, dati e contatori; righe sintetiche tolte, righe a rischio messe da parte in `ks_nltest_conferme` e rimesse, `AUTO_INCREMENT` rimesso.
- Oggetti presenti: mai cancellati ne ricreati. Oggetti assenti: script dal documento e rollback alla fine, come prima.
- R10 (routine assente): solo la copia LAB del servizio chiama un nome che non esiste. R07 (nessun oggetto) resta quando gli oggetti li ha messi il test.
- `Newlogin` si rimette alla lunghezza trovata (prima sempre 15, anche se era 45).

## Punti di ChatGPT
- Indirizzi veri tolti dal modello LIKE: ACCOLTO in parte, il modello newsletter e `ks.<test>...@example.test` (dominio riservato); filtro per azienda SCARTATO (non aggiunge nulla).
- `Newlogin` 45 che diventa 15, ripristini dopo un C00 rosso: ACCOLTO.
- 0/0/0 con indice, vista o registro gia presenti: ACCOLTO (N15).
- Un errore del controllo C98 o del primo rollback saltava il resto: ACCOLTO.
- R07 perso: ACCOLTO, rimesso sul percorso assenti. Conteggio al posto della stringa vuota in R10a: ACCOLTO.
- Registro persistente delle fasi: SCARTATO, sproporzionato: dopo un'interruzione il giro successivo rimette le righe vere e toglie le sintetiche (N10-N11), resta solo il contatore avanzato; i file del sito li rimette `Sync-KeepStoreLabSite`, come per ogni altro test.
- Copia omonima estranea o Id discordante: SCARTATO, struttura diversa o codice doppio fermano l'INSERT e la copia resta.

## Punti di Opus (nessun bloccante)
- File del sito bloccato che salta la pulizia: ACCOLTO, ogni ripristino di file ha il suo `try` in entrambi i test.
- Copia di sicurezza rimasta e LAB ricaricato da un dump: ACCOLTO (N16, vista rossa prima). La copia porta la data di creazione di `newsletter_conferme`; se non coincide il test si ferma, non rimette nulla e chiede di togliere la tabella a mano.
- C98 di Confirmation senza valore quando gli oggetti li mette il test: ACCOLTO, ora solo con gli oggetti presenti.
- `Newlogin` lasciata a 15: gia corretto; sul LAB e a 15 (misurato).

## Prove
- LAB condiviso, 25/12/2026 00:40-00:47 (2/6/5): Confirmation PASS, Registration PASS (con R10a/R10b, C97, C98, C99).
- Mutazioni sul LAB: la pagina che conferma gia all'apertura del link fa fallire P1 e P2; la registrazione con la routine delle conferme che risponde fa fallire R10a e R10b. In entrambi i casi oggetti e dati tornano identici.
- Istantanea separata prima e dopo ogni giro: definizioni e date di routine e trigger, viste, `CHECKSUM TABLE`, `AUTO_INCREMENT`, `Newlogin` uguali.
- `Tools/Test-NewsletterLabState.ps1` (MySQL privato e temporaneo, 28 s): 14 controlli e 4 mutazioni su 4; copre anche il LAB senza oggetti, che sul LAB condiviso oggi non si puo provare senza cancellarli.
- `Tools/Test-LabSiteGuard.ps1` PASS.

## Limiti
- Rimettere il contatore cambia la data di creazione (`CREATE_TIME`) delle due tabelle, non struttura ne dati.
- Percorso assenti: provato l'aiuto con gli script veri, non il giro completo dei due test sul sito.
- Stesso presupposto del LAB vuoto nei test del solo database (`Test-NewsletterDb`, `Test-NewsletterOptinDb` verificati; `OriginDb`, `OwnerDb`, `ViewsDb` da controllare): NON AVVIATO.
