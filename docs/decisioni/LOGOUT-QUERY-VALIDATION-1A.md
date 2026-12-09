# Decisione LOGOUT-QUERY-VALIDATION-1A

Livello L (uscita dall'accesso), ChatGPT xhigh, revisore Opus, esecutore Opus 5.5. Base `216c8e37`.

## Punti
- ACCOLTO H1 (ChatGPT e Opus): `ProcessRequest` sostituito; con query non vuota (letta da `Request.Url.Query`, mai dalle raccolte convalidate) rinvio 303 a `<app>/logout.aspx` senza query (`KeepStoreBridgeRedirect.Send`), poi uscita: `KeepStoreStaySignedInWeb.SignOut`, `Session.Clear/Abandon` (sessione controllata non vuota, in `Try`), `Cache-Control: no-store`; nessun parametro inoltrato. Senza query `MyBase.ProcessRequest` come oggi.
- SCARTATO H2: farebbe `Abandon` anche sui postback, che oggi non lo fanno (`logout.aspx.vb:12`).
- ACCOLTO no-store sul 303 (ChatGPT BLOCCANTE, Opus CONSIGLIATO): una riga; `noindex` resta da `Global.asax:128-132` (verificato, per percorso).
- ACCOLTO ordine: prima `Send` (che chiama `Response.Clear`), poi uscita e no-store, cosi il `Set-Cookie` del dispositivo e l'intestazione restano comunque sul 303; il test li legge sul 303 stesso.
- ACCOLTI tutti i rilievi sul test (entrambi): "uscito" = esattamente 302 ad `accessonegato`, "collegato" = 200 senza `Location`, altro = errore; login preliminare fallito = errore, non mutante ucciso; controllo positivo del dispositivo (replay in jar nuovo) prima dell'uscita; mutanti che compilano (m2 senza uscita, m3 senza `Clear` e `Abandon`, m4 senza `SignOut`, m5 senza no-store) e pretendono il 303; m1 da `git show 216c8e37:logout.aspx.vb`; regex della destinazione sull'host del LAB; HEAD e POST con query; test aggiunto a `$accountWriters` di `Test-LabSiteGuard`.
- CONFERMATO senza cambio (entrambi): `SignOut` non garantisce la revoca (azienda non risolta, servizio sospeso): comportamento esistente, invariato.
- RIMANDATO `ExpireSessionCookie` (Opus OPZIONALE): oggi non lo chiama neppure l'uscita pulita; il login rinnova gia l'identificativo (PR 657). Nessuna riga.
- RIMANDATO logout via GET (uscita forzata da un altro sito): esistente, riga `LOGOUT-POST-ONLY-1A` PROPOSTA.

## Limiti
POST con corpo sporco e senza query resta alla pagina di errore (nessun rischio: un'uscita mancata su una richiesta ostile). Revoca del dispositivo come prima.

## Manifest
M `logout.aspx.vb`; A `Tools/Test-LogoutQueryValidation.ps1`; M `Tools/Test-LabSiteGuard.ps1` (una riga); registro, Masterplan, `docs/decisioni/LOGOUT-QUERY-VALIDATION-1A.md`.

## Oracolo
Test rosso sul file di prima (m1), verde sul nuovo; 5 mutanti uccisi per la causa giusta.
