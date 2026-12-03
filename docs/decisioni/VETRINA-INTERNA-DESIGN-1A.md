# Decisione VETRINA-INTERNA-DESIGN-1A (L, ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5)

Livello alzato da M a **L** (ChatGPT e Opus): cambia la resa del prezzo e dei bollini di offerta; effort e revisore erano gia quelli di L.
Decisioni del PO (03/12, una domanda): bollini di offerta **solo con sconto vero**; testo **SOTTOCOSTO** (stessa parola di prima; responsabilita della vendita sottocosto regolare resta del PO dal gestionale).
Misure di CODE: `SafeLogoFileName` (`KeepStoreEmailTemplate.vb` 110-133) restituisce `logo.svg` per ogni valore non valido e il file esiste; LAB con 2 aziende e 2 host (`www.taikun.it` listino 1, `www.webaffare.it` listino 10, loghi diversi); CSS/JS a `?v=20261203` come in 4207a4d0; `.ks-prezzo--offerta .ks-prezzo__importo` ha fondo rosso (css 153-156).

| Punto | Esito | Prova / motivo |
|---|---|---|
| Tema ibrido: fondo #F5F5F5, foto e testo su schede bianche, testata chiara, invito su fascia scura #1F2933; CSS riscritto (niente rosso su rosso) | ACCOLTO | linea di stile 3.4; Opus (riflessi: niente grandi bianchi pieni a tutto schermo); prova sul TV vero = collaudo del PO |
| Testata FUORI da `#ksVetrina` (form a colonna: testata + vetrina che occupa il resto), `:first-child` delle schede intatto | ACCOLTO (BLOCCANTE) | ChatGPT + Opus; mutante dedicato senza JavaScript |
| Logo solo se `SafeLogoFileName(x) = x.Trim()` (Ordinal) e file esistente; altrimenti nome dell'azienda codificato; mai su fondo scuro | ACCOLTO (BLOCCANTE) | Opus: oggi un `logoWeb` vuoto mostrerebbe `logo.svg` |
| Versioni: CSS e JS `?v=20261203d`; bollino `?v=` = `File.GetLastWriteTimeUtc` (ticks) | ACCOLTO (BLOCCANTE) | stessi nomi di file: il TV terrebbe le immagini vecchie |
| Invito «Ti interessa? Chiedi informazioni al nostro personale» + «Codice X» (codificato, nascosto se vuoto, a capo ovunque) | ACCOLTO | codice gia pubblico nella scheda prodotto |
| Bollini di offerta (`offertaSpeciale.gif`, `superOfferta.png`, `sottocosto.jpg`) solo con sconto vero (`ShowsDiscount`); `novita.png` e file aggiunti dal PO sempre | ACCOLTO | decisione PO; helper `KeepStoreVetrinaInterna.ShowsBollino` con casi unitari |
| Bollini: stessi 4 nomi e formati, 800x400, Arial Bold di sistema (non Helvetica, licenza non verificabile), «SUPER» bianco, «SOTTOCOSTO»; strumento `Tools/New-KeepStoreBollini.ps1` | ACCOLTO | ChatGPT/Opus: contrasto giallo 3,66-4,19:1; linea di stile 3.1 |
| Test immagini: decodifica con System.Drawing, 800x400, formato = estensione; nessuna impronta (byte diversi fra build di Windows) | ACCOLTO | Opus (c4) |
| Test nel browser: due host (azienda e logo diversi, nessuno scambio), sovrapposizioni fra foto/titolo/prezzo/invito, bollino dentro la foto, contrasto calcolato sul fondo reale degli antenati, prezzo normale non rosso, totem anche senza JavaScript, scheda marcata cercata per titolo (non la prima) | ACCOLTO | ChatGPT + Opus (oracolo debole, query senza ORDER BY) |
| `ORDER BY` nella query | SCARTATO | cambia l'ordine voluto dal gestionale; il test non dipende piu dall'ordine |
| Immagini esterne bloccate dalla CSP; `ext` che conta `data:` | RIMANDATO / ACCOLTO | difetto preesistente fuori perimetro; l'oracolo esclude `data:` |
| Segni su OLED da testata fissa | LIMITE | la fascia cambia a ogni scheda (codice), ricarica a 60 minuti; il logo resta fermo: dichiarato |
| TV vecchi (Tizen/webOS): niente `gap` in flex | ACCOLTO | margini al posto di `gap` nelle file flessibili |

Mutanti (5): testata dentro `#ksVetrina` (senza JS nessuna scheda), codice non codificato, versione del bollino tolta, bollino di offerta senza sconto, logo valido sostituito dal ripiego `logo.svg`.
Criterio di successo: test statico e nel browser verdi su TV, totem, senza JavaScript e due host; mutanti uccisi; nessun errore, nessuna risorsa esterna. Gate di certezza: PASS (limite: resa sul TV vero = collaudo del PO).

Esecuzione: nel totem la terza riga del titolo restava tagliata a meta (titolo compresso nella colonna flessibile); test nuovo «titolo a righe intere» visto rosso, corretto con `flex-shrink: 0` sui blocchi del testo e righe 43/57 nel totem.
