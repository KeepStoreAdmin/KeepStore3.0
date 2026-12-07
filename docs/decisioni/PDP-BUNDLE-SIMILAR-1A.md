# Decisione PDP-BUNDLE-SIMILAR-1A: «Spesso acquistati insieme» senza alternative (L)

livello L (alzato da M: cambia il lotto che «Acquista tutti» manda al carrello) | ChatGPT xhigh eseguita | revisore Opus eseguito | esecutore Opus 5.5 high

## Decisioni del PO (07/12/2026)
- Solo complementari.
- Gruppo automatico ma senza articoli dello stesso tipo; gli abbinamenti scritti a mano sempre per primi.
- I colori della stessa serie di toner e cartucce restano.

## Fatti verificati
- Il companion serve solo al gruppo (`articolo.aspx.vb:393`, `:395`).
- Il companion raccoglie fino a 50 candidati (`:833`). Le passate per codice e descrizione girano sempre e possono riempire i 50 posti; quelle per marca, categoria e tipologia girano solo se ne restano liberi (`:843-847`).
- Il ripiego "compatibili" cerca prima la stessa tipologia (`:1170`).
- Le relazioni esplicite nel LAB sono 6. 720 articoli sono cartucce o toner a colori.
- `Test-PdpCommercialVariantParity.ps1:228` sostituisce `BindProductRelations(row As DataRow)`: la firma resta invariata.

## Punti
- **Regola in una classe pura** `App_Code/ProductBundleRules.vb`. ACCOLTO (B3 Opus, BLOCCANTE ChatGPT). Contiene:
  - `IsSameType`: stesso `Id`; oppure tipologie > 0 uguali; oppure una tipologia <= 0 e stessa categoria > 0 (B2 Opus).
  - `IsAutomaticAllowed`: no se il corrente non ha né tipologia né categoria; altrimenti sì se non è dello stesso tipo, oppure se è della stessa serie a colori (decisione del PO).
  - Stessa serie a colori: tutti e due hanno un colore, i colori sono diversi, il candidato contiene almeno un token di codice o descrizione del corrente e non è lo stesso `Id`.
  - `Compose`: prima il corrente, poi le liste esplicite, poi le automatiche (solo se ammesse); tutte filtrate per acquistabilità, deduplicate per chiave, tetto 4 su tutto il gruppo.
- **Precedenza.** Manuali, compatibili espliciti, collegati espliciti, poi companion, ripiego dei compatibili, ripiego dei collegati; i Simili escono. ACCOLTO.
  - Con il tetto unico 4 la vecchia sequenza 4/3/3/3/3 sparisce (BLOCCANTE di ChatGPT).
  - `BindProductRelations` passa le liste esplicite e quelle di ripiego separate. Simili e Correlati ricevono le stesse liste di oggi.
- **Filtro prima del taglio (B1 Opus).** ACCOLTO.
  - In `LoadCompanionProducts`, dopo le passate per codice e descrizione, si tolgono i candidati non ammessi.
  - Se restano posti liberi girano marca e categoria con `v.TipologieId<>?tp` nel WHERE quando la tipologia è > 0. La passata per tipologia si salta.
  - Il filtro in memoria resta comunque l'autorità finale.
- **Varianti sorelle.** ACCOLTO: lo stesso `Id` è sempre "stesso tipo" ed è escluso dagli automatici.
- **Testo introduttivo.** ACCOLTO (CONSIGLIATO ChatGPT): «Articoli da abbinare a questo prodotto: li aggiungi al carrello con un solo clic.»
- **Una sola variante nelle fonti esplicite.** RIMANDATO (OPZIONALE; 0 varianti nel LAB).
- **Una query nuova per il gruppo.** SCARTATA: basta il companion filtrato. La misura sul LAB dirà quanti prodotti perdono la sezione.

## Manifest
`App_Code/ProductBundleRules.vb` (nuovo), `articolo.aspx.vb`, `articolo.aspx` (testo), `Tools/Test-ProductBundleRules.ps1` (nuovo), `Tools/Test-PdpBundleTotal.ps1` (S01, M04, articoli del LAB rimisurati, controllo dello stesso tipo), `Tools/Test-PdpUx2C.ps1` se 20033 cambia, documenti.

## Oracolo e mutanti
- `Test-ProductBundleRules` compila la sola classe e confronta le sequenze `(id, TCid)` di 12 casi:
  - manuali della stessa tipologia tenuti;
  - automatici dello stesso tipo esclusi;
  - tipologia 0 del candidato con la stessa categoria esclusa;
  - corrente senza tipologia né categoria: niente automatici;
  - serie a colori ammessa;
  - stesso colore escluso;
  - variante sorella esclusa;
  - precedenza;
  - tetto 4;
  - duplicati;
  - non acquistabili.
- Mutanti: precedenza invertita, tetto 3, filtro applicato ai manuali, filtro saltato, tipologia 0 ammessa, eccezione dei colori tolta, variante sorella ammessa.
- `Test-PdpBundleTotal` sul LAB:
  - nessuna scheda automatica dello stesso tipo, con il tipo letto dal database;
  - almeno un prodotto con un automatico e una serie di toner con più colori;
  - ordine delle schede non riordinato.

## Esito (07/12/2026)
- LAB, 82 prodotti: 59 gruppi cambiati, 79 restano a 4 schede, 1 perde il gruppo (software senza complementari).
- Nel LAB non ci sono abbinamenti scritti acquistabili: la precedenza sui dati veri e provata con una riga di prova (16339-10513), poi tolta.

## Limiti
- "Complementare" resta un'approssimazione: tipologia diversa non garantisce che l'articolo serva insieme al prodotto.
- Il gruppo può sparire su molti prodotti (misura nel rapporto).
