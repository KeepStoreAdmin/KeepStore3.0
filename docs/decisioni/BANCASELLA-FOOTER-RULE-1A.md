# Decisione BANCASELLA-FOOTER-RULE-1A — la carta nel piede con la regola dell'avvio

Livello L; ChatGPT xhigh; revisore Opus; esecutore Opus 5.5. Base stable 35d1e370.

Gate: PASS. Punto aperto di Opus (WHERE della vista) chiuso con misura LAB: `vbancasella_azienda` filtra solo `bancasella_impostazioni_azienda.Attivo = 1`.

## Punti
- Togliere la sottoquery del conteggio per azienda da PaymentMethodsSql: ACCOLTO (entrambi). Il piede nomina la carta solo con una riga attiva distinta valida per azienda e metodo: SelectStartLogin restituisce quel login (riga 723) prima del ripiego. Differenze SQL/VB solo piu severe (TAB, collazione, aziende duplicate).
- BLOCCANTE conteggio SELECT 7->6 (ChatGPT, confermato Opus): ACCOLTO.
- Mutazioni L13/L13b/L13c da togliere (Opus: altrimenti MUTATION_NOT_APPLIED): ACCOLTO; nuova L13R che reintroduce il conteggio, uccisa da K08, K09, K17.
- K08, K09 foot true: ACCOLTO. Nuovo K17 (metodo M LOGIN1 attivo + altro metodo O LOGIN2 attivo, O disabilitato in pagamentitipo): cart true, foot true.
- Gemelli in Test-BancaSellaStart (K09: LOGIN1 con altro metodo spento; K17: LOGIN1 con altro metodo attivo LOGIN2): ACCOLTO, fissano piede si => negozio scelto sul selettore vero.
- Commenti prodotto :130-136 e test :624-625: ACCOLTO. Roadmap :312: SCARTATO, e testo storico di KS-B02.
- «L'avvio funziona» precisato: il piede garantisce la scelta del negozio, non l'esito del pagamento (tentativo, importo): ACCOLTO come limite.
- K12 rendering con identita duplicate: invariato e fuori perimetro (OPZIONALE).
- Login Unicode accettato da REGEXP con collazione _ci (Opus c.2): preesistente, NON VERIFICATO, RIMANDATO come rilievo.

## Oracolo
Test-FooterPayments: statico e LAB rossi sulla stable per K08/K09/K17 attesi true; verdi dopo; L13R rossa. Test-BancaSellaStart: gemelli. Correlati con Run-KeepStoreRelatedTests.

## Limiti
Cache del piede 10 minuti; nessuna prova con la banca vera.

## Esito
A, SOURCE (13/12/2026). Test-FooterPayments rosso sul codice di prima (frammento della regola), verde dopo con differenziale LAB (K01-K17) e L13R rossa; Test-BancaSellaStart con A19/A20. Un file da pubblicare.
