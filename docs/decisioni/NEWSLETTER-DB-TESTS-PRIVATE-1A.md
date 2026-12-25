# NEWSLETTER-DB-TESTS-PRIVATE-1A

**Livello S** (solo strumenti di prova). ChatGPT GPT-6.3 Astra `high`, revisore Opus 5.5, esecutore Opus 5.6. Richiesta del PO: «Sì, mettili in sicurezza» (seguito di [NEWSLETTER-LAB-TESTS-1A](NEWSLETTER-LAB-TESTS-1A.md)).

## Problema
`Test-NewsletterDb`, `OriginDb`, `OwnerDb` e `ViewsDb` cominciano e finiscono con il rollback degli script della newsletter. Il LAB condiviso contiene ormai quegli oggetti: lanciati lì, li avrebbero cancellati per tutte le sessioni. `OptinDb` si fermava al primo controllo, quindi non provava più nulla.

## Decisione
I cinque test girano su un MySQL privato e temporaneo, creato e cancellato a ogni giro da `Tools/KeepStorePrivateMySql.ps1`. Gli script SQL dei documenti e il sito non cambiano.

| Punto | Esito |
|---|---|
| Il test può finire su un altro server (ChatGPT, Opus) | ACCOLTO: rete spenta e named pipe col nome casuale del giro; il client usa solo quella. Misurato: `skip_networking = 1`, porta 0 |
| Password casuale per root (Opus) | SCARTATO: serviva con il TCP; con la pipe non c'è una porta da scambiare |
| Il processo figlio di mysqld sopravvive a un'interruzione (Opus) | ACCOLTO: `--no-monitor` (un processo solo) dentro un Job di Windows; provato uccidendo il test |
| Account limitato invece di root (entrambi) | ACCOLTO: `ks_prova`, stessi permessi dell'account del LAB; root solo per avvio e spegnimento |
| Le due connessioni «concorrenti» erano in fila, per il mutex del LAB (ChatGPT) | ACCOLTO: tag unici, e la seconda deve aver aspettato almeno 500 ms |
| Un errore del server passa per mutazione vista (ChatGPT) | ACCOLTO in parte: un server morto prima della fine è un FAIL. Gli altri oracoli dei mutanti restano com'erano |
| Base sintetica oltre 1.000 destinatari, azienda 2 con listino 10 non vuota | ACCOLTO: 3.000 clienti inventati |
| EXPLAIN guardava anche gli indici solo candidati | ACCOLTO: si controlla l'indice scelto |
| `OptinDb` cancella dopo D00 (ChatGPT) | SCARTATO: `$opt` è ancora nullo quando D00 ferma il test |
| `EXCEPT` non vede i doppioni identici | RIMANDATO: limite già presente, non legato alla sicurezza |
| Controllo AST nei gate (ChatGPT) | SCARTATO, sproporzionato: basta un controllo del testo (`Test-PrivateMySql.ps1`) nei gate della CI |

## Prove (25/12/2026, i cinque test insieme)
- `Db` PASS, 9 mutazioni su 9, 237 s; `OptinDb` 6 su 6, 56 s; `OriginDb` 9 su 9, 95 s; `OwnerDb` 7 su 7, 77 s; `ViewsDb` 8 su 8, 121 s.
- Due connessioni insieme: la seconda ha aspettato 1.478 ms.
- LAB condiviso: istantanea di oggetti e dati newsletter identica prima e dopo; nessun mysqld in più rimasto acceso.
- `Test-NewsletterLabState` PASS (4 mutazioni su 4). `Test-PrivateMySql` PASS: test ucciso a metà, server morto, 5 mutazioni del sorgente, mutazione senza Job.

## Limiti
- Clienti inventati: non si misurano più tempi e piani sui 16.000 clienti veri.
- Come prima: log binario spento, nessun proprietario davvero diverso, nessuna prova dei permessi reali di `ks_taikun`.
- Il controllo del testo riconosce i test che caricano un rollback della newsletter; non segue chiamate indirette.
