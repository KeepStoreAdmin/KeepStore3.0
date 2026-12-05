# Decisione CART-REMOVE-NAMES-1A (05/12/2026)

Livello L (pagina del carrello; nessuna logica cambia), ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5. Base 45bc7b90. Misure: `01-misure-lab.txt` (nomi uguali su ogni riga per «Rimuovi», «−», «+», campo, «Aggiorna»), `03-`/`05-*.sql` in sola lettura sul LAB: 21 articoli con spedizione gratis attiva (13735 disponibile, listino anonimo 1), 2779 descrizioni con `"`, `'`, `<` o `&` (13473 con virgolette, 14554 con apostrofo, disponibili), 0 articoli con due o piu varianti.

| Punto | Esito | Prova |
| --- | --- | --- |
| Perimetro: i cinque controlli nei due Repeater (entrambi) | ACCOLTO | `carrello.aspx:285-291,305-307` e `:406-412,426-428`; il cassetto li nomina gia tutti (`MiniCart.ascx.vb:362-369`) |
| Codifica: grezzo sui controlli server, codificato a mano sull'HTML letterale (entrambi, BLOCCANTE Opus 2) | ACCOLTO | `aria-label` di `asp:TextBox`/`asp:Button` va in `Attributes`, che codifica (`carrello.aspx.vb:2721` decodifica un valore scritto con `<%#:` a `:702`); `<button>` di «Rimuovi» con `HtmlAttributeEncode`/`HtmlEncode` |
| `aria-label` su «Rimuovi», uguale a `title` e testo nascosto (Opus c) | ACCOLTO | il glifo `.icon-close:before` sta sul pulsante (`icomoon/style.css:52`); come `MiniCart.ascx:51` |
| Funzione pura `Shared`, non riuso del cassetto (entrambi) | ACCOLTO | `MiniCart.ascx.vb:130` e `Private Shared` di un altro controllo |
| Variante nel nome solo se c'e, marca esclusa (Opus) | ACCOLTO | `taglia`/`colore` nella riga (`CartAuthoritativeReadModel.vb:146-151`); la descrizione contiene spesso gia la marca; il cassetto non mette la variante (annotato, non toccato) |
| Ripiego con descrizione vuota (ChatGPT OPZIONALE) | ACCOLTO | testo di oggi, piu la variante se presente |
| Oracolo deterministico (entrambi, BLOCCANTE) | ACCOLTO | funzione compilata e provata con casi esatti (`Nothing`, `DBNull`, spazi, `&"'<`, entita letterale, variante, descrizione vuota); sorgente: binding contati nei due Repeater; LAB: righe dei due Repeater (13735 gratis, 13473, 14554) con il nome dall'albero di accessibilita del browser, confronto col testo decodificato |
| Divieto assoluto di `&amp;amp;` (ChatGPT BLOCCANTE) | DECLASSATO (Opus) | sarebbe un falso rosso con un'entita letterale nei dati: si confronta il valore decodificato col testo atteso |
| Prova senza script con postback di «Aggiorna» (entrambi, CONSIGLIATO) | ACCOLTO | script disattivati, cambio quantita, «Aggiorna», nomi riletti sulla pagina restituita |
| `Test-MobileCheckoutContinuity` legge `LB_Aggiorna`/`tbQta` ed e fra i fallimenti noti (Opus) | ACCOLTO | si controlla che fallisca solo per il motivo noto |
| ViewState (Opus) | MISURA | `__VIEWSTATE` prima e dopo, riportato |
| `<%#:` su `aria-label` di controlli server a `:702,828,999` (Opus) | RIMANDATO | possibile doppia codifica per vettori e pagamenti: nuova riga in coda |
| Varianti sul LAB | LIMITE | nessun articolo con varianti nei dati: provate solo dalla funzione |

Piano: `carrello.aspx.vb` funzione `BuildCartRowLabel(azione, descrizione, taglia, colore, ripiego)` (`Public Shared`, spazi compressi) e due involucri codificati per l'HTML letterale; `carrello.aspx` nei due Repeater: «Rimuovi» (`aria-label`, `title`, testo nascosto), «−», «+» (`aria-label` codificato), `tbQta` e `LB_Aggiorna` (`aria-label` grezzo). Nessuna classe, `id`, `name`, `value` o logica cambia.
Nomi: «Rimuovi X», «Diminuisci quantità di X», «Aumenta quantità di X», «Quantità di X», «Aggiorna quantità di X», con X = descrizione[, variante]; ripieghi «Rimuovi articolo», «Diminuisci quantità», «Aumenta quantità», «Quantità articolo», «Aggiorna quantità».
Manifest: i due file, `Tools/Test-CartRowNames.ps1` (nuovo), registro, Masterplan, `docs/decisioni/CART-REMOVE-NAMES-1A.md`.
Mutazioni: M01 «Rimuovi» fisso nel Repeater gratis, M02 `<%#:` sul campo (doppia codifica), M03 descrizione vuota senza ripiego, M04 variante ignorata, M05 «Aggiorna» senza il testo visibile.
Successo: test nuovo verde (rosso prima), correlati senza fallimenti nuovi, CI e precompilazione verdi. Limiti: LAB azienda 1, nessun lettore di schermo vero (albero di accessibilita di Edge), varianti non nei dati del LAB.

## Esito

A, SOURCE. Test nuovo rosso sul codice di prima (36 fallimenti) e verde dopo: sorgente 3 controlli e 5 mutanti, LAB 46 controlli (righe dei due Repeater, nomi dall'albero di accessibilita, senza script con postback di «Aggiorna»). Due correzioni del solo test durante la prova: il controllo «nessun testo fisso» ora cerca `title="Rimuovi articolo"` e `>Rimuovi articolo</span>` (il ripiego nel binding contiene lo stesso testo), e i nomi letti includono «Aggiorna», che e un `<input type="submit">`. `Convert.IsDBNull` al posto di `IsDBNull` perche la funzione compila anche fuori dalla pagina. ViewState 54 316 -> 57 176 caratteri. Limiti: LAB azienda 1, nessun lettore di schermo vero, varianti provate solo dalla funzione.