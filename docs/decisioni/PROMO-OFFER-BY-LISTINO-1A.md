# Decisione PROMO-OFFER-BY-LISTINO-1A (L, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Mandato PO 2026-12-08: le offerte valgono per listino su ogni azienda dello stesso database, come il sito vecchio.

## Punti
- ChatGPT A/WHERE da ricostruire: ACCOLTO. :532 e :168 diventano `WHERE COALESCE(o.Abilitato,0)=1` / `WHERE COALESCE(offer_header.Abilitato,0)=1`; :76 e :169 si tolgono.
- ChatGPT BLOCCANTE 1 (oracolo debole): ACCOLTO come prova, senza nuovo harness. Prove reali gia esistenti: Test-CommercialPromotionVariantQty1Parity (SQL vero emesso, casi company-other/list-other/owner/future/expired, parita catalogo-resolver-carrello) e Test-ExportFeedEngine sul LAB (resolver reale) con atteso scritto a mano: `altra-azienda` (azienda 2, listino 10-11) ora -30%; nuovo `altra-azienda-altro-listino` (azienda 2, listino 1-1) prezzo pieno. Test statico rafforzato con DataInizio.
- ChatGPT BLOCCANTE 2 (UtentiId tra aziende): SCARTATO con prova. utenti.Id PK globale, un solo AziendeId; vlogin.AziendeId = utenti.AziendeId (LAB, definizione vista); login filtra AziendeID (login.aspx.vb:266). Un'offerta riservata resta visibile solo al suo cliente.
- Cache: ACCOLTO invariato (chiave con azienda = partizione piu fine, mai errata).
- Prefiltro HOME v.InOfferta: gia senza azienda (voffertearticoli da AggiornaOfferte2): nessuna modifica.
- Opus (c) BLOCCANTE byte-equivalenza harness :809-815 (+ copia in Qty1Parity): ACCOLTO, l'atteso applica alla baseline .Replace delle sole clausole azienda.
- Oracoli da aggiornare: Test-CartRecentPrice:53, Test-ExportFeedExamples.Site:185, Test-StorefrontPromotionParity:780, harness:737: ACCOLTO.
- Opus OPZIONALI (InOfferta senza UtentiId in vetrina/export; AListino=0): RIMANDATI, preesistenti. Ordini di azienda 2 con offerte create in azienda 1: segnalato al PO, come il sito vecchio.

## Piano e manifest
App_Code/ProductPromotionEligibilityResolver.vb, App_Code/StorefrontPromotionCatalogProvider.vb; test: Test-PromotionOfferByListino.ps1 (nuovo), SearchSuggestCommercialContextHarness.vb, Test-CartRecentPrice.ps1, Test-ExportFeedEngine.ps1, Test-ExportFeedExamples.Site.ps1, Test-StorefrontPromotionParity.ps1; docs: AGENTS.md (MULTITENANT), Blueprint :1095, registro, Masterplan.

## Oracolo e mutazioni
Statico rosso prima (4 FAIL visti). Mutazioni: rimettere :532; rimettere :76; togliere DaListino nel provider; WHERE orfano (SQL non valido -> Qty1Parity rosso).
Successo: statico + SearchSuggest + Qty1Parity verdi; LAB: resolver azienda 2 listino 10 > 0 offerte.
Limiti: nessuna modifica a DB o gestionale; pubblicazione a cura del PO (2 file App_Code).
