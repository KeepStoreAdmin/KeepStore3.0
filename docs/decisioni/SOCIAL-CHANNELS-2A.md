# SOCIAL-CHANNELS-2A — decisione (13/12/2026, base f6371b82)
Livello M | ChatGPT xhigh eseguita | revisore Opus eseguito | esecutore Opus 5.5 high. Perimetro: popup via, facebookLink via, piede da social_buttons (pulsante fisso e scheda = SOCIAL-CHANNELS-2B, in coda).

## Punti (prova)
1. ACCOLTO doppio flag `enabled=1 AND show_footer=1` (ChatGPT+Opus; ENZO.md:139-150 inserisce canali con enabled=0, show_footer=1).
2. ACCOLTO elenco chiuso: facebook, instagram, tiktok, youtube, linkedin, x, threads, pinterest, telegram; scartati whatsapp/call/sms/email/link e codici storici (phishing con `link`). Telegram incluso: e un canale pubblico t.me, rischio nullo, chi spunta Piede lo vuole.
3. MODIFICATO «solo nome utente» (Opus): il gestionale reale (`frmCanaliSocial.vb` 339-362) controlla solo la lunghezza (<=255) e il dato reale di taikun e `https://www.instagram.com/taikunsrl/` (schermata PO). Regola: valore = nome utente, oppure URL https con host del canale (con o senza www/m) da cui si estrae il PRIMO segmento (linkedin: `company/<x>`; tiktok/youtube/threads: `@` tolto); il nome passa la regex del canale (almeno un alfanumerico, niente `..`) e l'indirizzo si RICOSTRUISCE canonico. Query, frammenti, altri host, `javascript:` = scartato.
4. ACCOLTO facebook = `https://www.facebook.com/<v>`, aria-label fisso per codice («Facebook», non social_name «Messenger»).
5. ACCOLTO ordine `button_order, id`, codice trim+minuscolo, duplicati: vince il primo (la chiave unica `uq_social_buttons_company_key` esiste sul LAB, misurato).
6. ACCOLTO lettura in App_Code (`KeepStoreFooterSocialLinks.vb`), cache `StorefrontTenantScopedCache` area propria per database+azienda dell'host; 1146 e 1054 = lista vuota memorizzata; altri errori Nothing non memorizzati, piede senza social. Uguaglianza sessione/host tolta (dati per azienda dell'host, guard `IsFooterTenantAllowed` resta) — SMENTITO ChatGPT con prova SiteFooter.ascx.vb:206.
7. ACCOLTO rimozione completa popup: Page.master 67-83, Page.master.vb 245, 1051-1061, 1645 (colonna), 1757, 2485-2506; KeepStoreCookieCatalog FacebookLike; test Test-MetaPixelConsent (76, 364), Test-CookieCatalog (52 -> 2,0; 96), CookieCatalogHarness (64, 71), Test-FooterTruth.
8. ACCOLTO overflow: `.ft-bottom .social-list` a capo e cerchi 44 px sotto 1200 in CSS KeepStore; prova browser 320/390.
9. ACCOLTO icone: file SVG in `Public/assets/images/social/` scaricati da Simple Icons (CC0, autorizzazione del PO 13/12/2026; LinkedIn non c'e piu in Simple Icons ed e ricavato dall'icona `linkin` del tema), usati come maschera CSS (`ks-footer-social.css`) cosi prendono il colore del collegamento; icona decorativa `aria-hidden`, nome accessibile sul collegamento. Scaricate anche le icone dei canali del pulsante fisso (WhatsApp, Messenger, Viber, Snapchat, LINE, VK) per SOCIAL-CHANNELS-2B.
10. SCARTATO tipi tinyint di company_id: misurato LAB = int (ChatGPT aveva ragione), il codice usa CAST solo sui flag.
11. RIMANDATO nota a Enzo: «Prova» apre m.me, il piede usa www.facebook.com (riga nel suo documento).

## Oracolo (test nuovo Test-FooterSocialLinks + FooterTruth aggiornato)
Esito: Test-FooterSocialLinks PASS (21 mutanti, LAB 9 controlli su tabella temporanea, nessun dato reale scritto). Funzione pura compilata: positivi per ogni codice, URL completo normalizzato, enabled=0/show_footer=0/codice escluso, valori `..`, `a/b`, `https://evil`, `https://www.instagram.com.evil.example/x`, `javascript:`, query, spazi, maiuscole, spareggio, duplicati, aria-label, codifica HTML. Caricatore: 1146/1054 -> vuoto memorizzato, altro errore non memorizzato. Sorgente: niente PopUpfacebook/LB_CancelFacebook/FacebookLike/facebookLink; piede chiama con l'azienda dell'host. Mutazioni: togli enabled, togli filtro azienda, togli database dalla chiave, accetta host estraneo, stacca caricatore-markup, memorizza errore. LAB: riga di prova con ripristino; browser 320 px.

## Limiti
Dopo la pubblicazione il piede e vuoto finche in social_buttons non si spuntano Abilitato+Piede (taikun: Instagram pronto). Nessuna modifica al database. CONSEGNA SERVER SOSPESA.
