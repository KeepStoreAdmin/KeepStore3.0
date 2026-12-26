# Decisione ORDER-WITHDRAWAL-ONLINE-1C (livello alzato da M a L: tocca la conferma d'ordine)
Revisione ChatGPT: GPT-6.3 Astra xhigh, eseguita. Revisione Claude: Opus 5.5 xhigh, eseguita. Esecutore: Opus 5.6 (modello della chat, non Fable).

## Punti
- ACCOLTO: il ripiego dell'e-mail (`OrderConfirmationEmail.vb` legacyBody e testo «Conferma … n.») perde l'informativa: i testi si calcolano prima della resa e vanno anche lì.
- ACCOLTO: niente lettura nuova in `LoadOrderEmailBrandData` (usata dalla ricevuta a video sotto il lock dei checkout); la query di oggi su RecessoAttivo si toglie da lì.
- ACCOLTO: stessa regola di recesso.aspx (tipo 4 e provenienza web), letta su `conn`, attesa 5 s, DOPO la lettura delle righe: se fallisce l'e-mail parte.
- ACCOLTO: testi in un file senza dipendenze, `App_Code/KeepStoreWithdrawalText.vb`; aggiunto a Test-PayPalWebhookFlow, il solo che compila l'e-mail intera.
- ACCOLTO: stesso formato dell'indirizzo per sito ed e-mail; «di questo sito» diventa «del nostro sito» con l'indirizzo nell'e-mail (testo nostro, non ancora approvato né pubblicato; condizioni esistenti intatte).
- ACCOLTO: elenco senza limite di 50 e senza ListaOrdineWeb.
- SCARTATO il modo proposto (colonna in più in BuildListSql): su un database senza `OrigineOrdine` cadrebbe tutto l'elenco. Al suo posto una lettura a parte, protetta, di tutti gli id web del cliente, solo se la funzione è accesa.
- ACCOLTO: area toccabile 44 px nel piede; stile sul controllo, non in ks-ui.css (mutanti di Test-FooterAccordion) né in Page.master (è nel lotto dei prezzi nascosti non pubblicato).
- ACCOLTO: numero d'ordine nel testo per i lettori di schermo; a capo delle esclusioni conservati; peso dell'e-mail misurato; mutazioni con il caso che deve fallire.
- SMENTITO: «PREVENTIVO» maiuscolo (arrivano solo «Preventivo» e «Ordine»); classe assente e test assente (esistono).
- RIMANDATO: elenco ordini e modulo senza JavaScript, avviso oltre i 20 ordini in recesso.aspx (preesistenti; dall'elenco ordini ora si raggiungono tutti).

## Manifest
App_Code: KeepStoreWithdrawalText.vb (nuovo), KeepStoreWithdrawal.vb, KeepStoreEmailTemplate.vb, OrderConfirmationEmail.vb; documenti.aspx(.vb); Public/ui/controls/SiteFooter.ascx; Tools (Test-OrderWithdrawal, Test-OrderWithdrawalSite, Test-PayPalWebhookFlow); documenti.
Nessun cambio a database, configurazione, condizioni pubblicate.

## Oracolo
Unità: stessi testi in sito, e-mail HTML e testo semplice; esclusioni su più righe codificate; resa fallita = informativa presente; modello senza termini = nessun byte diverso; id web di tutti gli anni, mai di altri clienti o aziende. Browser: piede visibile a 360/390/767 senza aprire gruppi, 44 px; scheda ordine; spento = niente.
Mutazioni: testo semplice senza termini; ripiego senza termini; spento ignorato; tipo o provenienza ignorati; azienda ignorata nell'elenco.
Limiti: se basti come supporto durevole lo dice il legale; nessuna e-mail vera inviata. Gate di certezza: PASS.
