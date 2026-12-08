scelte: livello M | ChatGPT xhigh | revisore Opus completo | esecutore Opus 5.5 high (invariate)

# Decisione LAB-WRITERS-REST-1A (livello M, stable 499bce83, 09/12/2026)

## Punti
- H2 (controllo per singola chiamata in Invoke-KeepStoreLabSql -Write): SCARTATO. ChatGPT e Opus concordano, verificato:
  Test-WishlistGroupBy.ps1:75/121 cancella e poi ripristina con chiamate separate; KeepStoreLabSiteHttp.ps1:20 non guarda
  $LASTEXITCODE, quindi un rifiuto a meta perderebbe righe in silenzio. Le harness scrivono con connessione diretta
  (AuthAttemptLimitHarness.vb:115 DROP TABLE login_attempt_limits; StaySignedInLabHarness.vb:99; ResetIssueLockLabHarness.vb:138).
- H1 marcatore PID: SCARTATO con H2 (non serve: il lucchetto si tiene per tutto il processo).
- H3 mutex KeepStoreLocalLabSql: ACCOLTO invariato. Ordine: lucchetto file senza attesa, poi mutex (nessuna attesa circolare).
- Conteggio 15 test con guardia: SMENTITO, sono 25 (misurato). Pacchetto superato.
- Opzione B di Opus: ACCOLTA, ristretta agli SCRITTORI dell'account: un test entra solo col lucchetto comune se modifica
  l'account PROVA o le tabelle di accesso (login, login_attempt_limits, login_remembered_devices, login_password_reset_tokens,
  trigger su login). Criterio riproducibile: Test-*.ps1 senza guardia con scritture SQL su quelle tabelle o che avvia una delle tre
  harness. Esito: 11 test = AuthAttemptLimit, AuthAttemptLimitPages, AuthEmailUnique, CredentialsOldPassword, EmailChangePassword,
  EmailChangeRevokesResetCodes, NewsletterRegistration, PasswordChangeRevokesResetCodes, ResetIssueLock, StaySignedIn, StaySignedInPages.
  Esclusi (righe a parte): i Newsletter*Db (solo righe sintetiche KSNL*), i test che fanno solo login come PROVA (lettori).
- Test con sito (HTTP): Enter-LabSiteTest (lucchetto + allineamento), file propri = quelli che riscrivono. Solo database
  (harness: AuthAttemptLimit, ResetIssueLock, StaySignedIn): Lock-LabSiteTests, senza controllo del sito.
- Posizione: dopo l'uscita -SkipLab e prima di ogni fotografia, scrittura, richiesta HTTP o harness; mai dentro un try.
- Exit code distinto, controllo di @@server_uuid, Invoke-Sql che fallisce sull'esito: RIMANDATI (non servono a B; righe in coda).
- CIM: misurato 116-722 ms per processo padre; non serve piu.

## Piano e manifest
M: i 11 Test-*.ps1 sopra (solo le righe della guardia), Tools/Test-LabSiteGuard.ps1 (controllo e prova dal vivo). Docs.

## Oracolo
1. Sorgente (AST): in ciascuno degli 11, la guardia e caricata prima, e un if di primo livello o nel ramo LAB (non in funzione,
   non in try) che esce 1; nessuna chiamata LAB (Invoke-Sql/Http/Login, Get-Scalar, Invoke-Lab, & $labSql, chiusura delle
   funzioni del file) e nessuna lettura/scrittura di file del sito precede la guardia.
   Mutanti per ogni test: guardia tolta, in commento, spostata in fondo, dentro il primo try successivo (8 test), dopo la
   fotografia dei file del sito (3 test): 44, tutti respinti.
2. Dal vivo (-Lab, parte 4): con il lucchetto tenuto da Test-LabSiteGuard, ognuno degli 11 esce 1 con LAB_BUSY; impronta prima/dopo
   uguale (CHECKSUM TABLE delle 4 tabelle di accesso e di utenti, trigger su login, tabelle ks_test%, hash dei file del sito propri).
3. Test esistenti: un giro di 2 test migrati senza lucchetto (devono passare come prima).

## Limiti
I lettori (login come PROVA) restano senza guardia: un loro login puo ancora cadere mentre uno scrittore gira. Gli 11 diventano
esclusivi nel runner (piu lenti in parallelo). Test-CredentialsOldPassword e Test-LoginSessionRenew hanno fallimenti noti.
