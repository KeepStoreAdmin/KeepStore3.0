# Decisione HOME-VAT-NOTICE-POSITION-1A (03/12/2026)

Livello S, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5. Base 5de3e64d.

| Punto | Esito | Prova |
| --- | --- | --- |
| A nota in fondo, fratello delle marche dentro `section#ksHomePage` | ACCOLTO (entrambi) | marche nascondibili da sole `Default.aspx.vb:485-486`; nessun JS/CSS legge il pannello |
| B classi esistenti `text-center py-3` sul pannello, `mb-0` sul paragrafo | ACCOLTO | Bootstrap del tema; sfondo e testo invariati |
| C prezzi netti solo a professionisti | SMENTITO (entrambi) | `StorefrontPriceDisplayContextProvider.vb:68,89`: l'anonimo eredita `aziende.IvaTipo`; 1 = IVA esclusa |
| C misura | fatto | LAB: aziende 1 e 2 `IvaTipo=2` (anonimi IVA inclusa); 4121 utenti `IvaTipo=1` vedono IVA esclusa dopo l'accesso; card senza suffisso IVA (`Default.aspx.vb:2503-2505`) |
| C correzione | ACCOLTO (minima, Opus) | quando `IsVatExcluded` il sottotitolo di «Occasione Imperdibile» aggiunge « Prezzi IVA esclusa.» (Literal `Mode="Encode"`); con IVA inclusa nessun testo in piu: la richiesta del PO resta soddisfatta per tutti gli anonimi di oggi |
| Oracolo debole (sezione esterna, d-none, Literal non server, contenuto dopo) | ACCOLTO BLOCCANTE | test riscritto: abbinamento aperture/chiusure, figlia diretta, ultimo contenuto, attributi server, 7 mutanti compresi i controesempi di ChatGPT |
| Affermazione normativa | NON VERIFICABILE, ritirata | nessuna conclusione di legge nei documenti |
| Regex con `ID` primo attributo | ACCOLTO | attributi letti in qualunque ordine (`Get-Attr`) |
| Prova a 320/360 px | ACCOLTO | prova nel browser 1280, 390 e 360 |

Piano: (1) `Default.aspx` sposta il pannello invariato (piu le classi) dopo `HomeBrandsSection`; aggiunge `litHomeOffersVatNote` nel sottotitolo delle offerte. (2) `Default.aspx.vb` dopo la riga 172 imposta `litHomeOffersVatNote.Text` solo se `IsVatExcluded`. (3) test.
Manifest: `Default.aspx`, `Default.aspx.vb`, `Tools/Test-HomePriceNotePosition.ps1`, registro, Masterplan, decisione.
Oracolo: test statico rosso prima (P5, P6, P8), verde dopo; mutanti MT1-MT7 + MT8 nota offerte sempre accesa / mai accesa (controllo del codice). Browser sul LAB: nota ultima prima del footer, nessuna nota sopra le offerte (anonimo IVA inclusa).
Criterio di successo: test PASS con 8 mutanti scoperti, browser come sopra, precompilazione OK.
Limiti: con IVA esclusa la riga breve sta solo sulle offerte (le altre sezioni hanno titolo proprio, il carrello indica «Prezzi IVA esclusa» `carrello.aspx.vb:3146`); prova con utente netto non eseguita nel browser (solo codice).

Esito: test PASS con 11 mutanti scoperti (MT1-MT11); LAB nel browser a 1280, 390 e 360 px: nota ultima figlia visibile di `section#ksHomePage` subito sopra il footer, centrata, nessuno scorrimento orizzontale, anonimo IVA inclusa senza riga nelle offerte.
