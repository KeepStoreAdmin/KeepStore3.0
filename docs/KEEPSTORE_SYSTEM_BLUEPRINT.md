# KeepStore System Blueprint

## Checkout G6 — profilo commerciale verificato e draft v5, 2026-11-08

La validazione autenticata di `Page.master.vb` applica listino e valori fiscali del reader `vlogin` gia verificato anche alle sessioni ordinarie; conserva controllo owner/tenant, idratazione legacy, normalizzazione e riuso del marker nella medesima richiesta. Nessuna lettura aggiuntiva del profilo o modifica ai provider commerciali.

`CheckoutDraftState` interno v5 include `CommercialProfileFingerprint` nella firma complessiva, nella copia e nei controlli strutturali. La primitiva di fingerprint esistente serializza in modo deterministico/invariante CompanyId, PriceListId, DisplayMode, ExemptionId, VatOverride normalizzato (NULL distinto da0) e ReverseChargeEnabled del `StorefrontPriceDisplayContextProvider.GetCurrent` autenticato e coerente con l'identita checkout. La descrizione dell'esenzione non e inclusa: aggiornamenti del solo testo non invalidano il draft. Nessuna formula fiscale nuova. Il token browser MachineKey conserva il formato opaco esistente `v4`, distinto dalla versione del draft server-side.

Il carrello non sigilla un draft senza un profilo valido. `TryReadSelectionForRetry` rifiuta profilo corrente mancante/diverso, oltre a draft v4, fingerprint mancante o alterato. Nell'ordine il confronto segue `TryRead` e `ValidateAuthoritativeSelections`, precede ripristino fiscale in Session e claim/transazione: un mismatch usa il retirement/flash/dispatcher `CartChanged` esistente, ritorna alla revisione del carrello e consente un nuovo request id. Nessun effetto documento/email/gateway prima del gate; rivalidazione listino in transazione #423 invariata. I retry non riapplicano silenziosamente selezioni accettate con un profilo precedente.

[Prove e limiti SOURCE](KEEPSTORE_MASTERPLAN_OPERATIVO.md#ks-c01-g6--commercial-profile-consistency-2026-11-08): normalizzazione e controllo reali con I/O isolato, non attestazione IIS/MySQL o protezione contro cambiamenti gestionali successivi alla lettura della richiesta. Nessun cambiamento a schema/SP, configurazioni, gateway, persistenza Session/InProc o reinvio email; G2/G3/G4/G5 restano separati. PR DRAFT, nessun merge/deploy autorizzato. **CONSEGNA SERVER SOSPESA.**

## Comandi nativi checkout mobile — candidato 2026-11-06

`MOBILE-SHOPPING-CHECKOUT-EXCELLENCE-1A`, base `a64eb4f76ca68ece3f26e87aefc295ef6075cff3`: le due azioni riga `LB_Aggiorna`, `btAggiorna`, `btContinua`, `btnVaiConfermaOrdine`, `btnModificaCheckout` e `btInviaOrdine` diventano Button WebForms con UseSubmitBehavior=true. ID/naming container, Click/CommandName, CausesValidation, ValidationGroup e OnClientClick restano quelli esistenti. Senza JavaScript il browser invia il nome del submitter; WebForms inoltra allo stesso handler, senza nuovo endpoint o __EVENTTARGET costruito dal client. Consenso e validatori checkoutSubmit rimangono autorevoli sul server. Entrambi i comandi riga Aggiorna delegano gia all'aggiornamento globale di tutti i repeater.

Lo stepper conserva i tre LinkButton e il relativo helper tipizzato: non e una seconda navigazione nativa senza JavaScript. Il solo link GET `carrello.aspx` nel noscript offre il ritorno al carrello; i comandi delle fasi offrono avanzamento/modifica/invio nativi. Nessuna nuova session key o logica di avanzamento. Spinner, prevenzione doppio invio, placeFinalConfirmActionsForMobile e feedback delle quantita sono invariati.

Miniature carrello con descrizione prodotto come AlternateText codificato dal controllo Image; select Citta collegata al label visibile; note collegate a titolo, istruzioni e contatore esistenti. Valori, selezioni, limiti, indirizzi e note persistite conservati. CSS/JS, MiniCart/PDP, mutazioni, snapshot e validazioni server sono riusati invariati. [Manifest, Design Gate e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#mobile-shopping-checkout-excellence-1a--2026-11-06); nessuna nuova certificazione IIS/MySQL o commerciale.

## Continuita accessibile catalogo e confronto — candidato 2026-11-06

`CATALOG-PDP-SHOPPING-CONTINUITY-1A`, base `9d77586ec2aaf19aa5858a94a3d7aaef380ffa39`: il TextBox server `ProductCard.tbQuantita` conserva ID, naming container, valore, dimensioni e flusso nativo; aggiunge soltanto `aria-label="Quantità da acquistare"`. I pulsanti di rimozione generati per drawer e pagina confronto ricevono `Rimuovi <titolo prodotto>` tramite l'escaping HTML gia esistente, senza cambiare indici, storage, eventi o dati commerciali.

Il renderer della sola pagina confronto cattura il focus immediatamente prima di sostituire le card, non all'avvio della richiesta. Conserva URL prodotto, tipo di azione, posizione e scroll orizzontale: su snapshot mantiene prodotto/azione; se l'azione scompare usa il dettaglio dello stesso prodotto; dopo rimozione usa il successivo o il precedente; quando la shell diventa vuota sposta il focus sul link catalogo visibile. Focus esterno alla griglia non viene acquisito; soltanto nello svuotamento e considerato anche il controllo della shell che sta per essere nascosto. Ripristino con `preventScroll` e scrollLeft entro i limiti effettivi del nuovo contenuto; nessuna nuova richiesta, retry o mutazione carrello.

Il CSS desktop del tema nasconde le azioni rapide fino all'hover. Nel solo foglio esistente `catalog-product-flow.css`, `#ksCatalogPage #gridLayout article.card-product:focus-within .list-product-btn li` ripristina opacita/visibilita e azzera la traslazione: entrando con Tab dal link immagine, le azioni wishlist/Quick View/confronto diventano raggiungibili senza mouse. Nessuna nuova geometria, azione, evento o modifica alla modale; fuori dalla griglia catalogo il comportamento resta invariato.

Cache-buster JS `20261106-catalog-pdp-shopping-continuity-1a` in `articoli.aspx`, `articolo.aspx` e `compare.aspx`; stesso valore per il CSS `catalog-product-flow.css` in `articoli.aspx`. `Default.aspx` e `Page.master` restano invariati: la HOME con asset gia in cache puo mantenere l'etichetta precedente ed e fuori dalla copertura del batch; codice aggiornato al successivo caricamento dell'asset compatibile con i consumer esistenti. Nessuna nuova query, libreria, endpoint, foglio CSS o autorita commerciale. Snapshot/NotVerified/CTA autorevoli, quantita, immagini e varianti conservano i loro contratti. Il solo ritorno focus Quick View #395 riattiva la stessa card tramite il link immagine prima di focalizzare il trigger: guardie su navigazione, documento, overlay, focus esterno e trigger invalido restano precedenti. Nessun timer o nuovo listener. [Manifest e limiti delle prove](KEEPSTORE_MASTERPLAN_OPERATIVO.md#catalog-pdp-shopping-continuity-1a--2026-11-06); nessuna certificazione globale di accessibilita o runtime IIS/MySQL.

## Identificativi IVA degli ordini Web — candidato 2026-10-27

ORDER-VAT-ID-SEMANTICS-P1-1A, base93f41c88: documentirighe.iva riferisce iva.id, mai una percentuale. Il candidato Carrello_Documento persiste pIdIvaRC -> pidEsenzioneIva -> parIva secondo condizioni/prevalenza RC/esenzione/ordinario esistenti. pValoreIvaRC/pValoreEsenzioneIva/parValoreIva restano aliquote nelle formule preesistenti. Firma19, transazione del chiamante, tenant, numerazione annua/tipo, inventario, DEFINER/SQL SECURITY e metadati invariati; nessun nuovo resolver/calcolo fiscale.

Migrazione nuova con backup e readback completi, fingerprint/firma/metadati e quiescenza prima del DROP/CREATE non transazionale; rollback dal precedente CREATE con inventario. Solo LAB attestato: shared memory temporanea sotto require_secure_transport ON, uso DPAPI interno, configurazione ripristinata, nessun account/grant/password nuovo. SQL pubblici con placeholder DEFINER, senza dati d'installazione o segreti; produzione richiede attestazione/autorizzazione distinta.

A tecnico LAB per ordinario22%/ID1, RC0%/ID701, esenzione0%/ID702 e priorita RC: procedure/viste reali, due ordini browser offline Taikun/list1 e Webaffare/list10, receipt/dettaglio/replay/WEB/impegno/proprieta e cattura a soli metadati. Non certifica regimi ulteriori o fiscalita produttiva; candidato SOURCE ONLY per review. Eccezione PO al guard solo sui quattro nomi di sorgenti SQL della migrazione; contenuti sempre scansionati e artifact SQL bloccati. [Evidenze e rollback](KEEPSTORE_MASTERPLAN_OPERATIVO.md#order-vat-id-semantics-p1-1a--fix-and-test-2026-10-27). CONSEGNA SERVER SOSPESA.


Documento tecnico permanente del progetto KeepStore 3.0.

## Regola immagini prodotto Img1–Img6

Contratto permanente introdotto da STOREFRONT-PRODUCT-IMAGE-SLOTS-1A, 2026-10-27: StorefrontProductImageSlots normalizza sei URL di visualizzazione mantenendo le posizioni e tutti i duplicati. Ogni mancanza usa l'ultima fotografia valida precedente; vuoti iniziali usano la prima valida successiva come cover senza spostare le posizioni. Nessuna fotografia valida usa il placeholder ThemeManager esistente. A→A,A,A,A,A,A; A,B→A,B,B,B,B,B; A,B,C,D→A,B,C,D,D,D; A,vuoto,C→A,A,C,C,C,C; sei fotografie→invariate; vuoto,B,C→B,B,C,C,C,C. NULL/Nothing/DBNull/spazi, sentinel img1…img6 e file locali mancanti non producono placeholder intermedi se esiste una foto valida.

Unico resolver comune a PDP/main/thumbs, preview, Home e Catalogo/cover-hover-quick-view; ThemeManager conserva autorita su URL/file/placeholder. Cache di risoluzione per richiesta, nessuna scrittura o copia fisica e nessun contesto commerciale memorizzato. vsuperarticoli espone soloImg1–4: PDP/correlati/catalogo/recenti leggono5/6 da articoli nello stesso SQL tramite join per PK; Home dalla join aBase gia presente. Nessuna query N+1, modifica vista/schema o modifica a prezzi, IVA, listini, stock, paging e filtri. Slideshow e miniature condividono le sei posizioni; zoom/PhotoSwipe/Swiper e CSS/JS rimangono invariati. Le card a foto singola non ricevono una griglia di sei miniature.

Separazione SEO obbligatoria: BuildStructuredDataProductImages continua a lavorare sui campi originali con validita/canonicalita e deduplica preesistenti. Il padding visuale non genera sei immagini distinte nei dati strutturati. Nuovo helper App_Code obbligatorio nella consegna dei cinque consumer; nessuna dipendenza aggiunta o cache-buster JS/CSS.

102 controlli deterministici su VB/System.Web e precompile safe4.8 PASS, non certificazione browser/MySQL. Per decisione PO non eseguiti smoke browser o runtime; collaudo personale desktop/smartphone su1/4/6 foto, vuoti e copertina mancante prima del merge. Riferimento gestionale funzione immagini.txt non reperito nel percorso indicato: finding img4.Tag/lastimage conservato come segnalazione PO non riverificata, eventuale intervento gestionale separato. [Evidenze, manifest e handoff](KEEPSTORE_MASTERPLAN_OPERATIVO.md#storefront-product-image-slots-1a--2026-10-27). Base f9fb9ce4/PR#391 integrata, immagini candidato DRAFT; P1 fiscale ancora aperto e bloccante deploy. **CONSEGNA SERVER SOSPESA**.

## Decisione fiscale e gate produttivo — FINAL-DOCS 2026-10-26

PR #391 tecnicamente A per SQL8 e percorso IVA ordinario verificato sul documento166621/ordine2-2026; nessuna nuova modifica o prova runtime nel consolidamento documentale. Documento166620 conserva il proprio errore storico senza rettifiche. Il finding REGORDER-PROCEDURE-VAT-IDENTIFIER-F06 assume il nome canonico **ORDER-VAT-ID-SEMANTICS-P1-1A**, task P1 separato **NON AVVIATO** e blocco alla pubblicazione produttiva fino alla certificazione dei percorsi reverse charge/esenzione, **non collaudati end-to-end**. Nei rami speciali la procedura versionata puo persistere percentuali come ID, con rischio di join assente o classificazione errata silenziosa. Prima di una correzione occorrono riscontro della procedura installata e contratti fiscali; implementazione/migrazione reversibile e test dedicati restano fuori dalla #391. L'esito standard non autorizza deploy o rettifiche dei documenti. [Decisione PO](KEEPSTORE_MASTERPLAN_OPERATIVO.md#regorder-sql8-compat-1a--final-docs-2026-10-26). Stessa PR DRAFT, stable/main invariati e merge subordinato ad autorizzazione specifica; **CONSEGNA SERVER SOSPESA**.

## IVA standard laboratorio e rami fiscali separati — 2026-10-26

REGORDER-LAB-VAT-FIXTURE-1A: anagrafica/listini sintetici allineati a identificativo IVA1/aliquota22%, senza modificare dizionario, codice o procedura. Prima del POST il carrello restituisce Iva1/ValoreIva22, RC/esenzione=-1; nuovo documento166621/tipo4/n.2/2026/WEB, azienda-cliente-listino1/1/1 e riga549885 Q2 con iva1, netto20/lordo24,40. Vista canonica, conferma e dettaglio coerenti; spedizione5/IVA totale5,50/commissione2,01/totale32,51, stock100/impegno4/disponibile96. Replay senza duplicati e owner ammesso/Webaffare autenticato negato; email catturata una sola volta (4→5), corpo non conservato dal sink. Documento166620 e audit storici integralmente immutati, fiscalmente non certificati mantenuti.

Finding separato P1 SOURCE ONLY: Carrello_Documento versionata assegna pValoreIvaRC/pValoreEsenzioneIva al campo documentirighe.iva nei rami RC/esenzione raggiungibili, non i rispettivi ID; else standard usa parIva ed e stato verificato. I Valore sono percentuali nel calcolo imposta; rischio di join a codice errato o NULL. Nessun test dei rami speciali, fix a procedura o diagnosi produttiva. [Condizioni e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#regorder-lab-vat-fixture-1a--2026-10-26). Rettifica listini mantenuta, soli costi temporanei ripristinati; sorgenti lab ripristinati e configurazione intatta. Cinque manuali fuori staging, PR #391 DRAFT/head d12ee224/stable/main invariati, nessun commit/push/PR update/merge/deploy. CONSEGNA SERVER SOSPESA; checkpoint sotto storici.

## Primo documento lab e limite IVA — 2026-10-26

Tipo 4 con Web/impegno e dipendenze sintetiche predisposto, sorgente invariato. Un solo documento 166620/tipo 4/n.1/2026, azienda-cliente-listino 1/1/1 e OrigineOrdine WEB; una riga/quantita 2/netti 10/20, totale 32,51, giacenza 100/impegno 2. Replay senza nuovi documenti, riserva o email; richiesta nuova COMPLETED e precedente RETRY_REQUIRED intatto. Owner ammesso e Webaffare negato, una nuova email CAPTURED_TEST_ONLY. Numerazione web da MAX annuo del gruppo contatore + 1 (successivo calcolato 2); contatorianno resta 1 perche non consumato da questo percorso, senza correzione manuale.

Certificazione B sulla relazione IVA della fixture: articoli_listini.iva=22 raggiunge documentirighe.iva, ma il dizionario contiene soltanto id 1 con aliquota 22%. vdocumentirighe esige il join per ID e produce lordi NULL, resi a zero nella conferma/vuoti nel dettaglio. Netti e totale persistiti non sono persi; non e una prova di regressione del candidato o di guasto produttivo. Controllo preventivo omesso, documento/audit preservati senza riparazioni retroattive o nuovo ordine. [Evidenze, limiti e misura preventiva](KEEPSTORE_MASTERPLAN_OPERATIVO.md#regorder-lab-doctype-fixture-1a--2026-10-26). Fondazioni documentali mantenute, solo costi temporanei ripristinati e staging lab annullato; cinque manuali fuori staging, nessun commit/merge/deploy. CONSEGNA SERVER SOSPESA; seguono checkpoint precedenti.

## Checkpoint offline successivo alla REV2 — 2026-10-26

Il completamento temporaneo delle sole fixture pagamento/vettore permette al candidato d12ee224 della PR #391 di raggiungere il riepilogo reale: netto prodotti 20,00, spedizione 5,00, IVA 5,50, commissione offline 2,01, totale 32,51. Nessun nuovo codice, schema o policy. L'unico invio finale non crea documento: TipoDocumentiId effettivo 4, assente nella fixture che contiene solo tipo 1; il primo guard inventario della Carrello_Documento ottiene -1 invece di ImpegnaQnt=1. Stato tecnico RETRY_REQUIRED, nessun retry/replay o modifica automatica ai tipi documento. Non e una prova di regressione SQL/produzione. Prima della certificazione ordine serve allineare la fixture documentale al contratto runtime e alle dipendenze, fuori dal delta dati gia eseguito.

Fixture commerciali e riga carrello ripristinate, sorgenti lab riportati alla baseline, contatore/stock invariati; conservato un record tecnico di retry per evidenza. Ordine, origine WEB, impegno, email ordine e isolamento del documento non certificati. [Matrice e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#ripresa-offline--fixture-pagamento-vettore-e-primo-invio). Nessuna integrazione/deploy; CONSEGNA SERVER SOSPESA. Le sezioni seguenti precedono questo checkpoint.

## REV2 pagamento deterministico — PR #391, 2026-10-26

Le tre viste sono attestate mediante confronto esatto blob versionato/statement del provisioning eseguito con successo e metadati colonne live; fingerprint conservati, nuovo SHOW CREATE VIEW non disponibile e non sostituito da un falso readback. Pagamento: costi generali sul tipo, collegamento cliente come autorizzazione, nessun override personale nel modello. sdsPagamento usa EXISTS per evitare righe moltiplicate dagli utenti e filtra azienda/importo/abilitazione prima delle configurazioni; banca della stessa azienda/pagamento, copie identiche deduplicate e alternative ambigue o incomplete escluse. Nessun nuovo resolver: i venti campi legacy, autorita checkout/PayPal e calcoli spese restano quelli esistenti; nessun ANY_VALUE, cambio vista o SQL mode. La struttura storica del join bancario non basta a dichiarare una contaminazione operativa, non riprodotta nel DB persistente privo di configurazioni attive.

[Prove REV2](KEEPSTORE_MASTERPLAN_OPERATIVO.md#rev2-resume--attestazione-viste-e-pagamento): 27 controlli/10 SQL read-only e precompile 4.8 PASS, positivi commerciali con CTE esplicite. Query vettori eseguibili senza 1055 e invariate. POST reale Carrello → Spedizione e pagamento 200; fixture senza fasce vettore e con massimali offline zero, quindi opzioni assenti e riepilogo/ordine non raggiunti. Nessun ordine, replay o modifica alle configurazioni commerciali per forzare il risultato; totale prodotti 20,00 + IVA 4,40. Test ripulito, sorgenti lab ripristinati, stessa PR DRAFT e nessun merge/deploy; CONSEGNA SERVER SOSPESA. I checkpoint sotto precedono la REV2.

## REV1 carrello SQL rigoroso — PR #391, 2026-10-26

Entrambe le sdsPromo selezionano esplicitamente identita articolo/TC/offerta/dettaglio/listino, prezzi base/promo, IVA RC e condizioni. DISTINCT interno elimina copie esatte dei join; filtro TC normalizzato e listino prima della deduplica, ordinamento esterno conserva la precedenza quantita/multipli con discriminanti finali deterministici. I dettagli distinti restano candidati, nessuna riga commerciale aggregata. Riusati senza modifiche rPromo_ItemDataBound e ProductPromotionDisplayHelper per l'autorizzazione effettiva; nessun nuovo motore promozionale. I due parametri TCId leggono tbTCID della riga carrello server.

[Evidenze REV1](KEEPSTORE_MASTERPLAN_OPERATIVO.md#rev1--due-sdspromo-e-prosecuzione-checkout): 38 controlli/9 SQL MySQL CTE read-only, handler/helper reali con I/O autorizzativo esplicitamente simulato e precompile 4.8 PASS. Carrello standard e spedizione gratuita GET 200 reali, quantita/prezzi/totale coerenti; nessuna offerta persistente attiva nel dataset browser. Il proseguimento pagamento incontra un nuovo 1055 su vpagamentitipo.UtenteId (sdsPagamenti SELECT * / GROUP BY id), fuori REV1 e non corretto. Ordine/documento, origine WEB, numerazione, impegno, IVA/spedizione finali e isolamento del documento restano non certificati. Dati di test rimossi e staging lab ripristinato integralmente; candidato canonico nella stessa PR DRAFT, nessun merge/deploy. Le evidenze del checkpoint sotto sono riusate e il suo blocco sdsPromo e superato; CONSEGNA SERVER SOSPESA.

## Compatibilita SQL rigorosa — candidato REGORDER-SQL8-COMPAT-1A, 2026-10-26

LoadCandidates deduplica la stessa proiezione in una derived table e ordina all'esterno: contratto TC, prezzo/IVA/RC, parametri e lock invariati. Catalogo: tre facet per identita/descrizione/ordine, gruppo con ID concatenati e minimo ordine di presentazione; arrivi aggregati per articolo/data e poi per articolo prima del join. Il listing non aggrega valori commerciali: ROW_NUMBER sceglie una riga intera tra i candidati gia filtrati per listino/ricerca/facet/prezzo/TC; priorita positiva-TC/minimo TC/ArticoliListiniId riusata dai recenti catalogo, poi offer-detail-ID. Sort whitelist e paginazione si applicano alla selezione per articolo. La scelta arbitraria del vecchio GROUP BY id non e un'autorita commerciale da riprodurre; testate coerenza riga e identita, nessun ANY_VALUE, modifica fiscale o nuovo resolver. SQL mode invariato.

[Prove e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#regorder-sql8-compat-1a--2026-10-26): 230 controlli/16 SQL MySQL CTE read-only, 23 scenari carrello, precompile 4.8 e 21 GET browser catalogo PASS. Add nativo PROVA lab riuscito, ma GET carrello incontra un altro 1055 su Giacenza: query sdsPromo nel markup fuori manifest, nessun fix. Zero ordini e nuova email, riga test rimossa; documento, pagamento, IVA/spedizione finali, origine WEB e isolamento ordine non certificati. Staging candidato lab ripristinato dopo prove, file canonici sul branch per PR DRAFT; infrastruttura/registrazione pregresse riusate. Nessun deploy, CONSEGNA SERVER SOSPESA.

## Esito registrazione/ordine nel laboratorio — 2026-10-26

REGISTRATION-ORDER-LAB-RUNTIME-1A e B sul percorso ordine, A per registrazione standard/rifiuto duplicato/login/area cliente/cattura email nel perimetro sintetico. WebForms e DB reali; geografia via WCF reale ma risposte SOAP sintetiche su loopback. Non certifica il servizio geografico esterno. Schema/fixture lab completati nei soli punti documentati nel [Masterplan](KEEPSTORE_MASTERPLAN_OPERATIVO.md#registration-order-lab-runtime-1a--2026-10-26); configurazione temporanea ripristinata esattamente e listener/sonda rimossi. Nessun nuovo contratto commerciale o codice applicativo introdotto.

Il resolver prezzi del carrello fallisce su MySQL 8.0.46 con errore 3065 (SELECT DISTINCT/ORDER BY, CartPriceRevalidationHelper.vb:303); rollback e zero righe. Catalogo facet marche fallisce 1055 con ONLY_FULL_GROUP_BY. Modi SQL e query invariati: prove sintetiche di sorgente pregresse non certificano compatibilita con questo server reale. Ordine, documento, numerazione, impegno, IVA/spedizione/pagamento finali, OrigineOrdine, idempotenza e autorizzazione cross-tenant del documento NON COLLAUDATI. Distinzione account/azienda/listino 1/1 e 2/10 verificata, senza trasformarla in prova dell'ordine.

Residuo IPv6 chiuso sul percorso on-link disponibile: controllo non vincolato senza rifiuto locale, socket del pool negato 10013; host-local ammesso distinto da egress. Nessuna route globale o accesso Internet necessario. DB prima dei POST vincolato all'UUID/porta lab, richieste browser esclusivamente ai due host locali e SMTP catturato, nessun gateway LIVE. Pubblicazione parziale App_Code riferita dal PO separata dalla certificazione produttiva; ULTERIORI CONSEGNE SERVER SOSPESE. Il checkpoint infrastrutturale seguente precede questo collaudo.

## Laboratorio registrazione/ordine — provisioning e isolamento attestati A, 2026-10-26

Implementazione ambientale temporanea: nuovo sito/pool 40390 su HTTPS loopback :18843 e MySQL distinto su 127.0.0.1:13317, dati e credenziali esclusivamente sintetici. Due aziende/listini 1/1 e 2/10 nello stesso DB lab; nessun dato operativo copiato. Schema versionato e cinque definizioni canoniche correnti installati come schema fresco, non migrazione produttiva certificata. Credenziale web limitata agli oggetti lab e a tre tabelle geografiche sintetiche, REQUIRE SSL; eventi/sincronizzazioni/gateway LIVE assenti nella fixture. TLS DB VerifyCA con CA dedicata, prova positiva e negativa .NET A; nessun cambio del trust store Windows.

Copia di 1508 file runtime versionati, configurazione privata cifrata con provider nativo e chiave dedicata soltanto al laboratorio; non adozione operativa del target KSAES2 ne riuso di chiavi produttive. Dipendenza BouncyCastle.Crypto 1.9 gia richiesta da MySql.Data 8.0.33 aggiunta soltanto al Bin lab dopo riproduzione del caricamento fallito; BouncyCastle.Cryptography usata da MailKit preservata. Manifest/hash e firma strong-name verificati, firma NuGet non attestata; nessuna modifica al repository applicativo/GAC/provider o calcolo commerciale.

Primo probe fermato sulla dipendenza ora ripristinata; ripresa r1 verifica nel pool reale dei due host DB TLS/lettura/scrittura con rollback, accesso al DB sistema negato, egress IPv4 negato, cattura email a conteggi e rifiuto SMTP nativo. Descrittore invalido 503 prima del gestore e ripristino byte/ACL attestati. IPv6: NetworkUnreachable e nessuna default route, non prova di enforcement su percorso IPv6 routabile. Completate le fixture sintetiche di presentazione e FK Iva vettore; GET login finali 200/TLS rigoroso sui due host, sorgenti/configurazione e fingerprint Smoke invariati. Sonda rimossa, laboratorio attivo; ricevuta `ISOLATED_LAB_IIS_DB_EMAIL_ATTESTED`. Nessun POST di registrazione/checkout/ordine o pagamento, nessuna certificazione commerciale o produzione. Il contratto e il primo preflight seguenti sono storico; [stato effettivo e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#keepstore-isolated-regorder-lab-1a--2026-10-25).

## Storico del contratto iniziale — laboratorio non provisionato al preflight 2026-10-25

KEEPSTORE-ISOLATED-REGORDER-LAB-1A richiede istanza MySQL, dati/credenziali/porta/directory e sito/pool IIS dedicati; il KeepStoreSmoke esistente resta sul DB condiviso senza modifiche. Nessuna copia di dati personali o segreti produttivi. Prima dei POST: attestare schema/procedure/trigger e assenza dipendenze cross-database/job/sincronizzazioni; impedire e verificare l'egress verso DB produttivo, SMTP e gateway LIVE. La cattura #390 richiede attestazione server/ACL reale e fail-closed, non unicamente un nome host o una porta diversi. Snapshot di utenti, documenti, stock e numerazioni soltanto nel DB lab certificato.

Stato effettivo B: strumenti MySQL 8.0.46 portabili disponibili ma nessuna nuova istanza creata; token Windows non elevato e appcmd in lettura negato con exit 5 su redirection.config. Mancano provisioning/attestazione IIS e confinamento rete amministrativi, quindi nessun test registrazione/ordine avviato. Ripresa dello stesso mandato in contesto amministrativo autorizzato, senza bypass dei controlli. [Matrice, prove e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#keepstore-isolated-regorder-lab-1a--2026-10-25). Questi sono requisiti futuri, non una configurazione installata o certificata.

## Isolamento email di test — #390 SOURCE INTEGRATED, attivazione distinta, 2026-10-25

PR #390 integrata a `8b17b29254df8f71d3e1c08578ca8af9f123d7eb`; contratto e prove del candidato sotto conservati. Il testo originario che descrive descrittore/ACL come futuri si riferisce al preflight del 25/10; al 26/10 sono predisposti e attestati esclusivamente nel nuovo laboratorio 40390. Nessuna attivazione su KeepStoreSmoke o produzione, nessun invio esterno.

La variabile di processo WAS `KEEPSTORE_TEST_ISOLATION`, assente/vuota, conserva il percorso nativo senza letture di attestazione. Il valore esatto `SMOKE` richiede identita server reale: macchina, root application ID `/LM/W3SVC/<id>/ROOT`, site ID, APP_POOL_ID, physical path e SID dell'identita ApplicationPoolIdentity. Header, hostname, porta e dati client non attivano il meccanismo. Qualunque valore non vuoto diverso da SMOKE o attestazione incoerente fallisce chiuso.

Descrittore futuro `%ProgramData%/KeepStore/TestIsolation/site-<id>.xml`, otto attributi esatti (version, mode, machine, siteId, applicationId, pool, physicalPath, captureDirectory), version=1/mode=SMOKE. XML con DTD vietato e limite 16 KiB; destinazione catture vincolata a `captures/site-<id>`. Directory/descrittore con proprietario amministratori/SYSTEM e nessuno scrittore non fidato; il pool puo scrivere soltanto nella directory catture, senza poterne cambiare le ACL. Percorsi reparse rifiutati, readiness del sink verificata prima delle operazioni applicative. Nessuno di questi descrittori/ACL e stato creato ora.

Global.asax chiama la barriera prima del Try/Catch e dell'uscita IsLocal: 503/no-store e Response.End interrompono realmente il lifecycle, con eccezione terminale di riserva; CompleteRequest da solo non e usato come arresto. La facciata sceglie il trasporto di cattura prima di costruire il trasporto nativo o leggere la connessione; anche il costruttore a dipendenze esplicite rispetta la decisione corrente. Il confine SMTP nativo rifiuta Deliver/VerifyConnection, creazione sessione e Connect/Authenticate/Send quando il marcatore di processo e presente.

Il sink salva una ricevuta con conteggi To/Cc/Bcc e flag di destinatario/copia amministrativa richiesta, senza espandere il profilo ReplyTo, aprire SMTP o caricare credenziali. Nessun indirizzo, oggetto, corpo, allegato, dato account o correlation chiamante persiste. Successo della cattura: Status=Succeeded dell'operazione, Code=CAPTURED_TEST_ONLY, Phase=test-capture, SecurityMode=NO_SMTP; non EMAIL_SENT e non prova di consegna. Sink guasto: errore, nessun fallback. La facciata e i chiamanti produttivi senza marcatore conservano composizione, profili, credenziali, copie amministrative e invio precedenti.

[Prove e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#keepstore-test-email-isolation-1a--2026-10-25): 158 asserzioni dedicate, System.Web reale con pagina mutativa sintetica e SEO stub; identita/attestazioni/ACL positive modellate, nessuna certificazione IIS effettiva. Compilazione safe 4.8 PASS, 355 input. L'isolamento email non impedisce gli effetti Newutenti o Carrello_Documento sul DB condiviso: attivazione e dati restano gate distinti, nessuna registrazione/ordine reale autorizzata da questo candidato. CONSEGNA SERVER SOSPESA.

## Evidenza runtime prevalente — login e carrello, 2026-10-25

Login chiuso A tecnico PO nel perimetro Taikun/PROVA, senza ripetere le prove pregresse (27/27 browser e cinque POST negativi; Referer contraddittorio wire-only). CART-RUNTIME-CONTINUITY-1A verifica il codice esistente su IIS/DB condiviso: stato autorevole CartAuthoritativeReadModel/cart_state_async, mutazioni native owner-scoped e migrazione CartOwnershipService. **87/87 asserzioni runtime PASS**, baseline vuota, due righe identificate/rimosse, quantita 1/2/3 e riletture da contesti isolati. Anonimo IVA inclusa e PROVA IVA esclusa; netto/lordo, subtotale articoli e MiniCart coerenti dopo login. Nessuna simulazione DB o nuovo contratto runtime; combinazioni fiscali/promozionali ulteriori e totale ordine non certificati.

Playwright/Edge via pipe, strict TLS, serverAddr 127.0.0.1:8443, profilo temporaneo e credenziali soltanto manuali; nessuna copia di cookie/stato. Redirect opaco MiniCart verificato tramite snapshot/persistenza senza inventare codice HTTP o reinviare il POST. Ripristino delle sole righe test tramite UI, audit e append del log conservati. [Matrice e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#chiusura-login-e-cart-runtime-continuity-1a--2026-10-25), [autorizzazione permanente TEST/PROVA](KEEPSTORE_MASTERPLAN_OPERATIVO.md#autorizzazione-po-ai-test-applicativi-testprova). Ordini/pagamenti/email non eseguiti, nessun deploy; KS-C01/KS-C02 PARZIALI, CONSEGNA SERVER SOSPESA.

## Continuita form — REGISTRATION-FORM-CONTINUITY-1A, 2026-10-24

La sola registrazione standard (`TypeOf Me.Master Is PageMaster`) usa ClientID emessi dal naming container reale per filtri, messaggi e coppie fatturazione/spedizione. Helper e inizializzazioni tollerano controlli non renderizzati; filtri numerici CAP e alfanumerici fiscali conservano gli alfabeti precedenti. Listener installati una sola volta, anche con reinizializzazione; composizione IME preservata. Invio viene prevenuto soltanto nei campi editabili a riga singola; pulsanti, radio, checkbox, select, link e textarea mantengono il comportamento nativo.

I radio server uguale/diverso restano l'autorita: il client copia la sola coppia modificata per azione utente quando uguale e selezionato e diverso non lo e. Nessuna copia all'avvio o verso campi assenti, disabilitati/read-only; valori e visibilita restituiti dal postback non sono ricostruiti dal client. CheckedChanged, AutoPostBack CAP/comune/provincia, validatori e `registrazione.aspx.vb` restano invariati. Label associate e nomi accessibili usano i controlli effettivi; stili limitati a `.ks-auth-register[data-ks-registration-form="standard"]`, target/focus e tabelle mobile senza cambiare altre schermate auth. I rami speciali conservano gli script precedenti e non sono oggetto di nuovi collaudi coupon.

[Manifest, Design Gate e prove](KEEPSTORE_MASTERPLAN_OPERATIVO.md#registration-form-continuity-1a--2026-10-24): 301 controlli statici/native System.Web, 808 JavaScript VM, 111 Chrome e precompile safe PASS; Tech/Food a cinque viewport, 11 POST deliberati senza duplicati al ricevitore HTTP isolato. Controlli e attributi AutoPostBack native, naming container distinti; hosting intrinsics/capacita browser espliciti nella fixture consentono il rendering reale degli handler. Stato server, binding dati e dispatcher postback sintetici: nessuna certificazione ciclo pagina IIS, account, database, email o password. Candidato SOURCE ONLY dalla stable #387, review indipendente e CI sullo SHA effettivo prima del merge; consegna server sospesa.

## Confine profilo — ACCOUNT-PROFILE-TENANT-SCOPE-1A, 2026-10-24

La pagina `my-account-edit.aspx.vb` consuma la convalida per-request della master #359: marker esatto per database/azienda/login/utente/azienda autenticata/listino, ID positivi e azienda coerente con il tenant gia risolto nel contesto. Nessun nuovo lookup auth/tenant o valore client autorizza il profilo; hidUtentiId resta espositivo. Scope assente o cambiato impedisce lettura/scrittura senza pulire/modificare la sessione autenticata.

Il DDL versionato assegna AziendeId a utenti, non a login. Lettura e UPDATE applicano congiuntamente login PK, utenti PK, u.AziendeId e abilitazione di entrambi. Proiezione da login JOIN utenti equivalente ai campi usati di vlogin, evitando le sue join non necessarie. Save: la lettura preesistente viene eseguita con FOR UPDATE nella stessa transazione dei due UPDATE; lo scope viene ricontrollato prima delle scritture e del commit. UseAffectedRows=False soltanto sulla connessione save conserva tutte le altre opzioni e consente esito esattamente uno anche per valori invariati; ogni altro risultato fallisce, rollback alla disposizione della transazione incompleta. Parametri Int32/VarChar espliciti. Trigger di log utenti preesistente invariato, anche per no-op; nessuna promessa di zero scritture tecniche in quel caso.

Campi, validazioni/normalizzazione, messaggi, URL, form/ONSUS/sidebar, indirizzi alternativi, password, email transazionali e contesto commerciale invariati. [Manifest, DDL, prove e rollback](KEEPSTORE_MASTERPLAN_OPERATIVO.md#account-profile-tenant-scope-1a--2026-10-24): prove storiche **604 controlli VB/System.Web/MySql provider con SQLite sintetico e precompile safe PASS**, non rieseguite; nessuna certificazione InnoDB/protocollo/MySQL/IIS operativo. **#387 SOURCE INTEGRATED** a `a2e10988fd435884c500424c6a47ea07c447675b`, FF-only/review A e main invariato. Rilascio e KS-C02 complessivo restano separati; consegna server sospesa.

## Contratto auth — LOGIN-POST-ORIGIN-GUARD-1A, 2026-10-24

Guard condiviso in PageMaster, riusato dalla pagina login e dal login legacy prima di lettura credenziali/query. POST obbligatorio per invocare auth; normale GET/HEAD login invariato. Tenant gia risolto da LeggiAzienda, nessuna nuova query o resolver: confronto esatto scheme/IdnHost/porta con Request.Url, mai X-Forwarded. Primario/alias e punto DNS finale non diventano origini intercambiabili. Origin singolo valido richiesto se presente; solo in sua assenza Referer assoluto same-origin. Intestazioni malformate/multiple/contraddittorie rifiutate prima della normalizzazione Uri.

Il rifiuto 403 o 405/Allow POST e conservato in HttpContext.Items; risposta generica/no-store, nessuna pulizia dell'identita valida o effetto auth. Guard in Init pagina e nei chiamanti; controllo successivo di Load/PreRender/Render senza considerare CompleteRequest terminale. Page.Error registrato una sola volta al rifiuto conserva direttamente stato/body anche se LoadViewState salta Render; tratta solo richieste gia rifiutate, senza modificare MAC, ViewStateUserKey o gestore globale degli altri errori. Query tenant-scoped, password legacy, rivalidazione #359, listino/IVA/owner, username autofill e PostLoginReturnUrlPolicy invariati. Nessuna nuova crittografia, token o persistenza.

[Manifest, prove e rollback](KEEPSTORE_MASTERPLAN_OPERATIVO.md#login-post-origin-guard-1a--2026-10-24): 2.353 controlli VB/System.Web, due tenant e baseline, frontiere DB/audit/carrello e trasporto sintetiche, error dispatch reale senza ciclo IIS completo. Hardening source-evidenced, nessun exploit live dimostrato. **#386 SOURCE INTEGRATED** a `390e529ac8021c5cb87b73b7519e9136c9a3c5ee`, FF-only/review A e CI acquisiti senza ripetere i test; compatibilita login IIS chiusa A tecnico PO il 2026-10-25 per Taikun/PROVA, senza certificare gli altri tenant. Hash migration/session regeneration e gate operativi restano separati; consegna server sospesa.

## Contratto PO — CART-RECOMMENDATIONS-COMMERCIAL-1A, 2026-10-24

Suggerimenti del carrello esclusivamente nello step Carrello: recenti, poi correlati, poi catalogo se il pool precedente non rende card utilizzabili; massimo otto articoli distinti, nessuno gia nel carrello, nessun acquisto diretto nuovo. In checkout/confirm si svuotano pannello e literal prima di qualunque lettura. Il doppio guard nel loader impedisce I/O raccomandazioni anche da chiamanti alternativi; non modifica ordine, consensi, totali o sessioni transazionali.

Contesto da StorefrontPriceDisplayContextProvider, mai listino di default su errore; stesso listino parametrizzato per seed/candidati. Articolo abilitato (dal 01/01/2027, CATALOG-EXPORT-FLAG-SITE-1A, decisione del PO: `Export` non conta piu nel sito, vale solo per i feed dei comparatori), TCId -1 o variante positiva appartenente all'articolo, inventario unico per articolo/TCId in magazzino web 1, netto >=1. Base positiva della modalita IVA selezionata: netto oppure BuildEffectiveGrossExpression con override/reverse charge; nessun fallback fra modalita o promo-only. Tutti i predicati prima di ROW_NUMBER e LIMIT; Vetrina resta un vincolo HOME, non di questa funzione.

ThemeManager per placeholder; ProductPromotionEligibilityResolver.CreateBatch per un solo snapshot locale alla selezione, riusato nei fallback; ProductPromotionDisplayHelper.BuildForProduct(batch) per quantita uno. Il prezzo formattato viene predisposto sulle righe; rendering e chiavi duplicati non aprono connessioni. Nessuna nuova autorita fiscale, store o cache condivisa. Layout cart-ui invariato, focus-visible circoscritto nel renderer; nessun JS o mutazione cart introdotti.

Manifest sei file e limiti di collaudo nel Masterplan: VB/controlli WebForms reali con frontiere DB sintetiche, SQLite e Chrome HTTP isolato non certificano IIS/MySQL/checkout completo. Base f3703ed9266843673bf3ef613c0de3299fa1c0aa (#384 SOURCE INTEGRATED); **#385 ora MERGED/CLOSED / SOURCE INTEGRATED a `743e4d4aa47a7b184249224e8c05b4dc444a24c2`**, senza nuova esecuzione dei collaudi storici o pubblicazione; consegna server sospesa.

## Decisione PO prevalente — Coupon in standby, 2026-10-23

Tutte le funzionalita coupon sono sospese fino a nuova autorizzazione esplicita. Nessuna modifica, correzione, ripetizione dei test o riattivazione; le registrazioni storiche della PR #380 e della QA B sono archiviate e non la riaprono. STANDBY non equivale a disabilitazione tecnica delle pagine esistenti e non spegne menu o pagamenti. Una futura attivazione richiede decisione PO, riesame dell'esposizione delle rotte e collaudi dedicati. La registrazione standard resta fuori dal vincolo. Esito e limiti QA nel [Masterplan](KEEPSTORE_MASTERPLAN_OPERATIVO.md#decisione-po-prevalente--coupon-in-standby-2026-10-23).

## Piano di rilascio offline per applicazione — KS-G01, 2026-10-21

PR #366 CHIUSA A / SOURCE INTEGRATED a `c8373b08eff0cf9557798802ea4a2d6bfb8e4822`, FF-only; review/closeout nel Masterplan. KS-F01 deterministico integrato, assistente completo ancora PARZIALE/TARGET. L'integrazione sorgente non attesta file installati, tenant testati o pubblicazione.

`Tools/New-KeepStoreTenantReleasePlan.ps1`: contratto PLAN ONLY, due SHA Git completi espliciti in ancestry, `RepoRoot`, output TEMP nuovo, etichetta opaca opzionale. Legge alberi e blob ammessi, non la working copy/untracked/configurazioni; hash SHA-256 dei byte e verifica object ID. Output schema `KeepStore.TenantReleasePlan.v1`, `plan.json`/`plan.md` deterministici, differenze e classificazione incluse esclusioni/ambiguita. Nessun payload, modalita Apply, rete, collector target, ZIP, backup reale o accesso IIS/DB. [Runbook canonico](KEEPSTORE_TENANT_RELEASE_RUNBOOK.md).

Nuovi App_Code/JS e altre superfici runtime tracciate non vengono persi dal delta. Rinomine esatte metadata-only con origine/destinazione; spostamenti modificati restano DELETE+ADD. Percorsi Windows invalidi/collidenti, symlink/submodule e tipi ignoti richiedono review. Configurazioni, chiavi, SQL/dump, dati, archivi, Tools e documentazione sono esclusi dal trasferimento standard, senza leggere i contenuti esclusi. I controlli diretti di coppie WebForms, asset letterali/CSS e `ThemeManager.Asset` non promettono una chiusura completa del grafo: compilazione globale App_Code/Bin, codice dinamico, tema attivo e compatibilita target restano gate. Nessun asset esistente aggiunto in massa.

Un record per **applicazione/destinazione**, distinto da host e database: ambiente/identita/physical path e commit installato UNKNOWN, commit candidato noto, prerequisiti/backup/compilation/smoke/DB/rollback/pubblicazione non verificati. FROM e soltanto baseline di confronto. DB condiviso o indipendente, branding/configurazioni e date di release diverse non fanno ereditare attestazioni tra applicazioni. Readiness target sempre BLOCKED in questo generatore; PASS dei test offline non autorizza il rilascio.

Backup e rollback sono istruzioni progettuali per ogni operazione, con hash/metadati/assenze e preservazione privata; cancellazioni/rinomine richiedono stato target attestato, backup e autorizzazione futuri. Rollback file distinto da DB, migrazioni e dati operativi. **CONSEGNA SERVER SOSPESA PER DECISIONE PO**: ripresa soltanto preparazione offline KS-G01, nessuna destinazione autorizzata. Materiali C:\Temp storici preservati, dettagli/evidenze nel Masterplan, nessun pannello gestionale nuovo.

## Guida progressiva — candidato source 2026-10-21

`SHOPPING-ASSISTANT-PROGRESSIVE-RESULTS-1A` estende soltanto la HOME e il raccordo `mode=guided` del suggest #365 integrato. Un modulo page-scoped `ks-shopping-guide.js`, un bridge idempotente nel controller HOME, stesso endpoint e stessi resolver; Default.aspx.vb e i quattro binding guida invariati. Nessun nuovo endpoint, servizio, DLL, configurazione, SQL builder, algoritmo di prezzo o archivio. Contratto dettagliato e grammatica nel [Blueprint Search](KEEPSTORE_AI_ASSISTED_SEARCH_BLUEPRINT.md#guida-progressiva--contratto-candidato-2026-10-21).

Guided conserva q e accetta solo criteri espliciti validati; evita l'interpretazione euristica del testo nei soli nuovi invii. Metadata v1 dal contesto gia disponibile: criteri effettivi, label fiscale, limite e conteggio restituito, senza query o identita account/tenant/listino. Prezzi, promo, pubblicabilita, deduplica, ordinamento e stock restano server-owned; il client valida payload e URL id+TCId, non ricalcola ne riprezza. Modi storici e header invariati, regressioni #365 eseguite.

Stato client separato bozza/brief/request/risposta, memoria di massimo otto brief e confronto di 2-3 prodotti correnti; sei card, una domanda facoltativa, recupero dal vuoto su un solo vincolo esplicito. Abort/generazione/timeout 8s, nessuna chiamata iniziale o su digitazione, nessun retry automatico. Invalidazione su modifica/reset/uscita/BFCache/possibile cambio scheda rimuove prezzi e CTA; serve un aggiornamento esplicito. DOM testuale, schema limitato, same-origin e virtual directory; nessun cookie/owner o nuovo storage/telemetria. Fallback catalogo/reparti senza JS o init. La guida deterministica non completa KS-F01 e non installa un LLM.

[Manifest, dipendenze cumulative, Design Gate, prove e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#shopping-assistant-progressive-results-1a--candidato-source-2026-10-21). Source candidato / PR DRAFT, review indipendente pendente; SQL MySQL, IIS, login reali e produzione non certificati. Consegna server SOSPESA PER DECISIONE PO; nessun pacchetto o destinazione implicita.

## Suggest — contesto commerciale per-request, source integrated 2026-10-21

`SEARCH-SUGGEST-COMMERCIAL-CONTEXT-1A`, #365 **CHIUSA A / SOURCE INTEGRATED** a `f39958753a017ee3a7dee6141339e93918010399`: review A [5592875346](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/365#pullrequestreview-5592875346), autorizzazione [6303795610](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/365#issuecomment-6303795610), closeout [6303869293](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/365#issuecomment-6303869293). #364 gia integrata, KS-F01 PARZIALE, consegna server sospesa. Il suggest autonomo legge Session ReadOnly, senza eseguire la master, e richiede nome EntropicConnectionString/provider MySQL/server/database espliciti. Nessuna migrazione KSAES2/configurazione o fallback per posizione.

`SearchSuggestCommercialSupport` riusa resolver host-scoped, validazione scalari tenant, PriceDisplayContext e policy commerciali. Account autenticato riscontrato read-only in vlogin per abilitazioni, azienda, owner, listino e fiscalita; confronto dell'esenzione/aliquota normalizzato come coppia effettiva da `PageMaster.ApplyAuthenticatedPriceDisplayState`, non campi DB indipendenti. ID invalido o override invalido significa ID=-1/override assente; modalita IVA e reverse charge preservati. Incoerenza effettiva rifiutata, nessuna mutazione/idratazione/revoca Session. Owner/listino/IVA client non sono fonte di autorita.

Prezzo qty=1, range e sort condividono il builder del catalogo con Decimal e ROUND(CAST(... AS DECIMAL),2), prima del LIMIT. La sorgente comune impone articolo abilitato (dal 01/01/2027, CATALOG-EXPORT-FLAG-SITE-1A, decisione del PO: `Export` non conta piu nel sito, vale solo per i feed dei comparatori), listino e variante validi prima di verifica candidati/conteggi/ordinamento/LIMIT, anche per recenti. Membership promo separata dal prezzo applicabile qty=1; date e contesto unici per richiesta. Join catalogo preesistenti invariati, estrazione privata meccanica. Dopo tutti i join, immagini incluse, `DISTINCT` su proiezione esplicita dei fatti necessari precede molteplicita id+TCId+listino, ExactMatches e LIMIT: ripetizioni equivalenti ammesse, fatti incompatibili rifiutati; campi promo legacy non autorevoli esclusi, nessuna scelta FIRST/MIN/MAX. Varianti distinte non sono fuse. Righe finali ricontrollate mediante resolver fiscale, un solo batch promo e AvailabilityDisplayHelper. Nessun N+1, cache commerciale nuova o dati commerciali persistiti dal client.

Campagna pid e raccordo dall'URL header reale a ReadFilters/SQL/catalogUrl coerenti col catalogo: `disponibile`, `pmin`/`pmax`, `ordinamento`, con alias supportati; conflitti rifiutati HTTP400. Quick links soltanto da risultati correnti, nessun esempio merceologico fallback. Errore JSON sanitizzato/no-store distinto da vuoto valido, senza vecchi prezzi o redirect auth/PDP su guasto. Prove REV1, 156 asserzioni originarie storiche, 30 controlli browser client immutato riusati, precompile e limiti nel [Masterplan](KEEPSTORE_MASTERPLAN_OPERATIVO.md#search-suggest-commercial-context-1a--candidato-source-2026-10-21): proiezione/predicati/parametri/ordine SQL e controesempi relazionali sintetici non equivalgono a esecuzione MySQL; nessun DB, login reale, IIS, HTTP applicativo live o produzione certificati.

## Contratto configurazione database — Batch A, 2026-10-20

Checkpoint prevalente 2026-10-20: #362 **CHIUSA A / SOURCE INTEGRATED** su stable `76d97a2c004f7661b61e66d6f744f1fb7e8d1231`; review/closeout nel Masterplan. Le prove software Batch A/REV1 restano acquisite; nessuna configurazione operativa cifrata o pubblicazione server implicita. Il contratto software RSA descritto sotto e CURRENT IMPLEMENTED; laboratorio/account/grant/TLS/rollout/revoca restano NON AVVIATI.

### Destinazione comune dei segreti

Contratto unico: [KEEPSTORE_SECRET_PROTECTION_STANDARD](KEEPSTORE_SECRET_PROTECTION_STANDARD.md). DPAPI LocalMachine/KSEMAIL1/dpapi-v1 e-mail e RSA Tools descrivono il CURRENT; KSAES2 e TARGET APPROVATO / DA IMPLEMENTARE. Specifica binaria, derivazione e serializzazione del contesto restano da formalizzare. Nessun deploy KSAES2 attestato. EMAIL_CONNECTION_VERIFIED e un esito SMTP.
Per connectionStrings il target e un ProtectedConfigurationProvider sul nucleo comune, con chiave/scope disponibili prima del DB e dipendenze caricabili al bootstrap; adeguamento del lettore Tools oggi RSA, dei wrapper e delle prove nel medesimo futuro intervento. Preservare API/nome EntropicConnectionString, provider dati e identita server/porta/database. Nessun ciphertext inserito come password MySQL direttamente utilizzabile.
Password login: hashing dedicato. Gestionale: UI e distribuzione chiavi specificate nello standard/manuale Enzo, non implementate qui. AGENTS impone classificazione e consultazione automatiche per le sole superfici coinvolte, senza nuove scansioni o conversioni massive. Esposizioni pregresse: decisione PO preservata, nessun blocco delle funzioni indipendenti.
Consegna server SOSPESA PER DECISIONE PO, artefatti conservati; nessun confronto o deploy ora. Prossimo batch funzionale KS-F01 NON AVVIATO.

### Contratto software RSA gia integrato

- Runtime: resta `ConfigurationManager.ConnectionStrings("EntropicConnectionString")`; SearchSuggest usa esclusivamente tale nome, senza alias `taikun` o prima posizione. Nessuna nuova query, ranking o logica commerciale.
- Strumenti: `Tools/KeepStoreConfigurationReader.vb`, API `ReadConnectionString(applicationRoot, connectionName)` e `ReadConnectionStringFromFile(configPath, connectionName)`, usa `WebConfigurationManager.OpenMappedWebConfiguration`. Origine effettiva, percorso, provider e valore richiesto sono verificati; una voce ereditata da file diverso non supplisce all'assenza nel target. Server e database devono essere espliciti, stringa originale restituita invariata. `XmlReader` controlla soltanto metadati di origine/protezione prima della risoluzione nativa, senza estrarre valori connessione; la chiave esistente e verificata prima del decrypt, evitando creazioni implicite. Configurazione esplicita non protetta compatibile; sezione RSA protetta illeggibile fallisce senza degradazione. Errori sanitizzati, nessun fallback al processo host.
- `Tools/Import-KeepStoreConfigurationReader.ps1` carica il lettore negli strumenti Windows PowerShell 5.1/.NET Framework; wrapper VB compilano lo stesso sorgente. Nessuna stringa di connessione in stdout, argv, stdin, pipeline tra processi o file temporanei non protetti. Le stringhe CLR restano gestite: nessuna promessa di azzeramento completo.
- `web.config` operativo privato, ignorato e rimosso dal solo tracking, preservato localmente; `web.config.example` e selezione strutturale senza segreti, machineKey o dati d'installazione. Precompile dal template sintetico senza leggere configurazione o chiavi operative. Installazione/aggiornamento/altre working copy sono procedure distinte; il delta Git non e una lista di cancellazione sul server.
- `Tools/Set-DatabaseProtectedConfiguration.ps1`: default verifica non mutativa su target obbligatorio. Apply esplicito protegge soltanto `connectionStrings` con provider RSA/container dedicati gia predisposti e backup/recupero cifrati verificati. Nessuna creazione di chiavi/provider/ACL, nessuna rotazione. Nel batch Apply e ammesso solo su fixture sintetiche; chiavi di prova univoche CurrentUser, risorse registrate e cleanup in finally. Custodia/ACL/portabilita operativa richiedono attivita dedicata.
- Server, porta, database e loro identita derivata per scope e-mail/carrello restano invariati. Account distinti seguono applicazioni/consumer reali, non i soli domini; il DB condiviso non sostituisce i controlli azienda/listino/owner. TLS target e privilegi minimi appartengono alle fasi operative separate.

Procedure e contratti di recupero nel [runbook dedicato](KEEPSTORE_DB_CREDENTIALS_HARDENING_RUNBOOK.md). Nessuna destinazione server autorizzata; template/Tools non sono un bundle da pubblicare indiscriminatamente. Le prove #361 immutate si riusano nel loro perimetro senza certificare questa nuova protezione.

## Lettura prevalente 2026-10-15 — autorita e stato corrente

[AGENTS](../AGENTS.md) e l'unica fonte del metodo; [START_HERE](KEEPSTORE_START_HERE.md) contiene bootstrap/stato/indice, [PRODUCT_ROADMAP](KEEPSTORE_PRODUCT_ROADMAP.md) requisiti e priorita, [Masterplan](KEEPSTORE_MASTERPLAN_OPERATIVO.md) task ed evidenze. Gli SHA/task "correnti" dei checkpoint datati sotto sono snapshot, non prevalgono su Git reale. Base della riconciliazione: #352 MERGED, stable b14113767d115e6b5596f0eab3c048c62928c751. Nessuna certificazione globale o deploy e implicito.

Checkpoint governance 2026-10-12: base stabile `frontend-rebuild` / `origin/frontend-rebuild` = `cfdb2caaf3ba8aee4dc3eee7a6ef749081c27bb0`; `main` / `origin/main` = `976e99f17cabc8a5c6a8715463444edfeaadcd91` invariati. PR #342 e #343 MERGED/CLOSED FF-only; la #342 mantiene lo smoke IIS isolato NON CERTIFICATO, la #343 e integrata con deroga esplicita al solo smoke IIS, non eseguito. Il task corrente `ECOMMERCE-UX-PERFORMANCE-GOVERNANCE-1A` e docs-only, contratto in 2.1.3; checkpoint operativo e gate nel Masterplan, Git prevalente. Le chiusure precedenti restano storiche e non sono riaperte; i dettagli VAT/commercial pricing sono nel contratto 2.0.3. Nessuna certificazione globale dell'ecommerce o del rollout carrello persistente: valgono i relativi gate del [runbook](PERSISTENT_ANONYMOUS_CART_DEPLOYMENT_RUNBOOK.md).

## 1. Frontespizio tecnico

| Campo | Valore |
| --- | --- |
| Nome documento | `KEEPSTORE_SYSTEM_BLUEPRINT.md` |
| Progetto | KeepStore 3.0 |
| Repository | `KeepStoreAdmin/KeepStore3.0` |
| Branch stabile di riferimento | `frontend-rebuild` |
| HEAD iniziale | `9ee45ed5fb8f08b79bad29519d42d0c6d0958668` |
| Data creazione | 2026-06-05 |
| Regole operative canoniche | `AGENTS.md` |
| Documento operativo correlato | `docs/KEEPSTORE_MASTERPLAN_OPERATIVO.md` |

Scopo del documento: raccogliere la conoscenza tecnica stabile su architettura, pagine, componenti, flussi, dati, funzionalita ecommerce, debito tecnico e storico evolutivo di KeepStore 3.0.

Relazione con le fonti operative: autorita distinte come nell'avviso prevalente. Questo blueprint e il riferimento architetturale/funzionale, pensato per programmatori, manutentori, IA e responsabili tecnici/gestionali; non mantiene una roadmap di prodotto concorrente.

## 2. Regole di manutenzione del blueprint

- Aggiornare il blueprint quando vengono aggiunte, rimosse o modificate funzionalita rilevanti.
- Distinguere sempre tra architettura stabile, debito tecnico e storico modifiche.
- Non duplicare inutilmente il masterplan: qui vanno conoscenza tecnica stabile e mappe funzionali.
- Non inserire segreti, token, password, hash, cookie, session id, connection string, dati personali o transaction id completi.
- Usare riferimenti tecnici sanificati e, quando necessario, valori mascherati.
- Mantenere sezioni leggibili sia da persone sia da IA.
- Aggiornare l'indice quando si aggiungono sezioni principali.
- Usare date, task-id, PR e commit quando disponibili.
- Se una informazione non e ancora verificata, marcarla come "da completare con audit dedicato".
- A ogni chiusura con esito A, il rapporto conclusivo deve indicare automaticamente il prossimo task consigliato, ricavato dal manuale e dai finding aperti. Deve riportare nome, motivo, prerequisiti e stato NON AVVIATO. Nessun task successivo deve essere avviato o implementato senza autorizzazione del Product Owner.

### 2.0.1 Contratto SEO tecnico multi-tenant

- SEO tecnica, Google discovery e future superfici AI sono capacità standard KeepStore per ogni cliente; sono vietati flag di abilitazione, licenze, entitlement o piani che disattivino le fondamenta SEO.
- `StorefrontSeoTenantContext` risolve l'identita dal record azienda autorevole e `StorefrontCanonicalHostPolicy` normalizza gli URL configurati, ammette soltanto host DNS esatti configurati e costruisce sempre origin HTTPS. Il valore grezzo di `Host` o `X-Forwarded-Host` non entra in canonical, robots o sitemap; un host sconosciuto fallisce chiuso senza open redirect.
- Policy canonical: HOME `/`; catalogo `/articoli.aspx`; PDP `/articolo.aspx?id=...` con eventuale variante `TCid`; tassonomie catalogo soltanto nella combinazione whitelist. Ricerca, promo/campagne, ordinamenti, paginazione, multiselezioni e parametri tecnici restano `noindex,follow` e non contaminano la canonical. Le superfici private/transazionali non emettono canonical né markup pubblico contraddittorio.
- Policy index: HOME, catalogo base, tassonomie ammesse e PDP valida sono `index,follow`. Carrello, autenticazione, registrazione, account, wishlist, documenti, ordine, checkout/pagamento, endpoint tecnici/mutativi e promo legacy sono `noindex,nofollow`. Errori HTTP ricevono anche `X-Robots-Tag` fail-closed.
- `/robots.txt` e `/sitemap.xml` sono instradati da IIS a handler ASP.NET dinamici. Robots e sitemap condividono la stessa identita tenant; non coesistono file statici. La sitemap legge soltanto dati pubblici con query parametrizzate/read-only, usa la connection string applicativa senza dipendere dal nome database, emette XML `application/xml`, supporta GET/HEAD, deduplica e filtra le route ammesse. Una lettura fallita del catalogo non produce e non salva mai una mappa parziale: copia completa precedente entro 24 ore oppure 503 con Retry-After (`SITEMAP-INCOMPLETE-CACHE-1A`).
- Metadati esistenti verificati: HOME con Open Graph e grafo WebSite/OnlineStore; catalogo con `CollectionPage`; PDP con Open Graph. Cart/checkout non espongono `CheckoutPage` pubblico. Il contratto Google `Product/Offer` e ora implementato esclusivamente sulla PDP dal modulo descritto sotto; feed, Merchant Center, sender/reconciler IndexNow, Search Console, LLMS e AI restano fuori perimetro. La sola foundation IndexNow inattiva e descritta sotto.
- Anti-regressione: harness VB compilato insieme alla policy effettiva con due identita sintetiche, alias, host cross-tenant e alterato; route matrix HTTP non mutativa; validazione XML e JSON-LD; precompile .NET Framework 4.8; controllo che resolver promo, card, CSS/JavaScript, ordine e servizi carrello restino byte/diff invariati.
- Roadmap SEO/AI: le fondamenta tecniche, Product structured data e isolamento commerciale restano patrimonio da preservare; la roadmap SEO/AI prevalente e definita in `2.0.1.0` e non dipende piu da una sequenza storica pagina-per-pagina. I task commerciali/account/cart gia pianificati mantengono il proprio ordine indipendente e non autorizzano automaticamente Merchant, semantic search o RAG.


#### 2.0.1.0 Strategia SEO/AI 2026 e Semantic Commerce Layer

Questa decisione architetturale sostituisce l'approccio storico "SEO pagina per pagina" e i riferimenti che trattavano `llms.*` o una generica "Gemini SEO" come obiettivo prioritario. **Non si riscrive la SEO tecnica stabilizzata**: tenant resolver, canonical/host policy, robots, sitemap, matrice index/noindex e Product/Offer deterministico restano infrastruttura `KEEP` e vengono sottoposti solo ad audit 2026. Il lavoro nuovo deve invece far convergere la semantica editoriale e commerciale in un **Semantic Commerce Layer sottile**, riusando componenti e dati esistenti.

Il portfolio reale comprende storefront con merceologie differenti, tra cui Taikun, Webaffare, PittureShabby, I Filandari, Marea Distribuzione, NDA Food, VP Sposa e Italcomed, oltre a tenant futuri. Identificativi infrastrutturali e nomi database non vengono versionati nei manuali.

Taikun/Webaffare definiscono il caso same-catalog: la descrizione tecnica del prodotto puo essere comune, mentre l'`Offer` e storefront-scoped. I due storefront possono avere dominio, `AziendaID`, account/clienti, listino, prezzo, promozioni e offerte differenti pur insistendo sullo stesso catalogo. Le strutture/tabelle offerte/promozioni e i resolver commerciali KeepStore gia esistenti restano la source of truth; SEO, structured data, feed e AI non introducono un secondo calcolo prezzo/promo.

Contratto dati:
- **Store Identity** = riga `aziende` risolta per host, con nome, Business Description, canonical/alias, logo e contatti autorizzati.
- **Catalog Taxonomy** = gerarchia KeepStore reale, senza tassonomia demo ONSUS e senza hardcoding merceologico.
- **Product Facts** = facts durevoli del prodotto: nome, descrizioni, marca, codici, GTIN/MPN, immagini e attributi reali.
- **Commercial Context** = azienda/listino/owner + prezzo/offerta/promo/disponibilita/spedizione risolti live dai contratti commerciali correnti.
- **Editorial Content** = pagine/banner/configurazioni tenant; servizi e claim non vengono dedotti da categorie o keyword.

`aziende.Descrizione` e la Business Description pubblica autorevole dello storefront. E ammessa per UI HOME, meta/OG/Twitter description, grafo OnlineStore/Organization, profilo Merchant e futuro contesto AI; non prova servizi, non classifica prodotti, non abilita capability e non sostituisce tassonomia o Product facts.

Separazione Product/Offer permanente:
- dati semantici Product condivisibili quando il catalogo e realmente condiviso;
- `Offer` sempre risolta nel contesto tenant/listino/owner corrente;
- prezzi/promozioni/disponibilita non entrano come facts statici in embedding/vector index/RAG;
- semantic retrieval restituisce identita prodotto/candidati e il livello commerciale KeepStore completa la risposta live.

Direzione SEO/discovery 2026:
1. P0 multi-tenant storefront correctness;
2. P1 Semantic SEO Foundation;
3. P2 structured data + sitemap/canonical + IndexNow dove applicabile;
4. P3 Merchant Center per storefront, con `product_type` dalla tassonomia KeepStore e mapping `google_product_category` separato/controllato quando necessario;
5. P4 Autonomous SEO Audit Engine;
6. P5 hybrid semantic search;
7. P6 RAG shopping assistant.

AI Overviews/AI Mode e Bing AI/Copilot non giustificano un SEO parallelo o testi generati automaticamente senza source of truth. `llms.txt`, `llms.ashx` e markup AI non standard restano opzionali e subordinati a utilita verificabile. Vector DB, embeddings e RAG sono capability di search/assistenza future, non prerequisiti SEO.

Anti-pattern vietati: nuovo hardcoding cliente/merceologia; claim servizi inferiti dal catalogo; prezzo/promozione calcolati da SEO/AI; feed con logica commerciale duplicata; patch SEO isolate in pagine diverse quando una regola puo essere centralizzata; riscrittura distruttiva di canonical/robots/sitemap/Product-Offer gia certificati.

Sequenza runtime approvabile dopo il merge docs: `HOME-TENANT-IDENTITY-SEO-1A`, `HOME-MULTIMERCH-FALLBACK-DEHARDEN-1A`, quindi `SEO-2026-CENTRALIZATION-1A`. Ogni passaggio resta un micro-task autonomo con test multi-tenant e nessun DDL implicito.

#### 2.0.1.0a Piattaforma modulare: schema progettato, non installato

La decisione Product Owner del 2026-09-25 **sostituisce** il precedente accorpamento di 223 colonne in aziende_seo. KeepStore resta una sola applicazione WebForms/VB.NET/MySQL: Core identity/host, catalogo, tassonomia, Product/Offer, listini, promo, stock, carrello, ordini, sicurezza e SEO tecnica di base sono comuni. Il modulo SEO vendibile aggiunge strumenti avanzati, non la correttezza tecnica minima. Nessuna nuova integrazione viene attivata dalla PR #285.

Il contratto dettagliato e il dizionario **di tutti i 223 campi precedentemente progettati**, con owner unico, destinazione, tipo/default, significato, validazione, sensibilita, fonte ufficiale e stato, sono in [KEEPSTORE_MODULAR_PLATFORM_BLUEPRINT.md](KEEPSTORE_MODULAR_PLATFORM_BLUEPRINT.md). Le fonti provider originali restano patrimonio di ricerca, non prova che consenso, grant o adapter siano disponibili. Sono progettati: aziende_seo 1:1 per SEO avanzata/Bing/IndexNow, aziende_google 1:1 con grant/account 1:N, aziende_social 1:1 con account 1:N, aziende_tiktok_shop 1:N per Seller/Shop e un registro separato moduli/aziende. Amazon/eBay riusano tabelle e dati operativi esistenti dopo audit; PayPal/Banca Sella mantengono i loro domini correnti. TikTok Shop Seller non riusa token Social/Ads/Creator o Merchant legacy. Nessun Shopify o middleware e prerequisito.

La configurazione e distinta da listing per SKU, ordini marketplace, snapshot stock, prezzo inviato, queue/retry, webhook inbox e telemetria. I moduli consumano i resolver Product/Offer autorevoli senza calcoli commerciali paralleli. `aziende.Descrizione` resta la Business Description unica; nome, host, logo, dati fiscali, listini e facts commerciali non sono duplicati. I quattro mapping legacy **solo progettati** sono: `aziende.google_merchant_id -> aziende_google.GoogleMerchantId`, `aziende.facebook_pixel_id -> aziende_social.MetaPixelId`, `aziende.statistiche_visite -> aziende_social.TrackingScriptLegacy`, `aziende.facebookLink -> aziende_social.FacebookUrl`. Nessun valore e copiato, nessun campo eliminato e nessun reader cambiato. I profili social pubblici sono disponibili senza acquistare un'API marketing; `TrackingScriptLegacy` non viene eseguito automaticamente.

Tutte le nuove colonne sono NOT NULL con default vuoti/sentinella; `1000-01-01 00:00:00` non dimostra validita di un token. I nuovi segreti `Enc` appartengono al modulo pertinente e richiedono cifratura autenticata, rotazione e master key esterna prima del provisioning. Nessun grant e condiviso tra tenant per convenienza. La PK legacy di aziende e composta (`id`,`IvaTipo`): il draft non introduce FK su solo `id`. Cardinalita account/shop 1:N e chiavi logiche sono documentate nel blueprint; nessuna generica UNIQUE(AziendeId) le comprime.

I quattro script SEO canonici (preflight, forward, verify, rollback) riguardano soltanto aziende_seo. I quattro SchemaDrafts per Google, Social, TikTok Shop ed entitlements sono separati e contengono DDL espliciti, ma **NON INSTALLATI / NON PRONTI AL ROLLOUT**. Non esistono nuove pagine gestionali o adapter. Preflight/verify sono SELECT; forward e rollback non sono eseguiti in questo task. Un eventuale rollback distruttivo necessita backup e autorizzazione separata, non e disabilitazione di licenza. Prima di qualsiasi deployment occorrono review MySQL/ambiente, cifratura, permessi, test isolamento e allowlist Product Owner. Il futuro progetto schermate Enzo distingue Amministrazione/Moduli, Marketing/SEO e Social, Integrazioni/Google, Marketplace/Amazon-eBay-TikTok Shop e Pagamenti/PayPal-Banca Sella; schermate reali e manuale finale restano rinviati.

La foundation IndexNow gia integrata resta inattiva: reconciler, key endpoint, sender e scheduler sono **RINVIATI**, non il prossimo task. La priorita prevalente e HOME -> catalogo/PDP e funzioni residue -> MyAccount; Google, social, marketplace, licenze e AI non sono prerequisiti per stabilizzare l'ecommerce.

**Foundation IndexNow (inattiva).** Il contratto e `authoritative public state -> fingerprint SHA-256 -> snapshot/outbox tenant-scoped -> futuro sender`. Il collector futuro deve passare URL canoniche con decisione `isIndexable` della policy SEO autorevole e fingerprint del contenuto pubblico gia risolto; la foundation non interroga prezzi, promo, Product o DB. Per ciascun host canonico, il file JSON versionato in `App_Data/IndexNow` memorizza solo URL, hash e metadata tecnici: `baseline` e l'ultimo stato acknowledged; `pending` conserva Added/Updated/Deleted finche un ACK della revisione corrente non applica il target al baseline. Un ACK stale non elimina modifiche piu recenti. Persistenza con lock per host e replace atomico; file corrotto/versione ignota fallisce chiuso, senza reset o invio massivo. La key e configurazione per-host, non entra nel file; non esistono ancora endpoint key, reconciler, scheduler o sender. Lo stato operativo non sostituisce Product/Offer autorevoli e non richiede DDL.

**Contesto commerciale bulk.** Il web continua a creare `ProductPromotionEligibilityContext` dalla request e a riusare lo snapshot promo in `HttpContext.Items`. I processi autonomi creano invece un contesto anonimo esplicito (`DatabaseScopeKey`, `CompanyId`, `Listino`, data), poi un `ProductPromotionEligibilityBatch` che carica una sola volta lo snapshot autorizzato e risolve N articoli con `ResolveFromSnapshot`, senza cache di Session o query promo per prodotto. `ProductPromotionDisplayHelper` usa lo stesso core di display per entrambi gli ingressi; errore tecnico dello snapshot resta `TechnicalError`, mai assenza di offerte. `AvailabilityDisplayHelper.BuildFromDataItemExplicit` riceve `DispoTipo` e `DispoMinima` autorevoli dell'azienda, usa per "Pochi pezzi" solo la soglia dell'azienda (mai `ScortaMinima`, livello di riordino del gestionale; CATALOG-AVAILABILITY-THRESHOLD-1A) e usa lo stesso core del percorso web. Non esiste un secondo motore promo/disponibilita; tenant, listino e database scope restano separati. Il reconciler IndexNow resta non avviato e dovra consumare questo contratto senza DDL.

#### 2.0.1.1 Modulo Product structured data deterministico

`ProductStructuredDataBuilder` e il primo modulo deterministico del futuro SEO Automation Engine. Riceve un DTO gia risolto dalla PDP, non accede al database, non invoca resolver commerciali e serializza un grafo JSON-LD script-safe. `articolo.aspx.vb` gli consegna lo stesso `PriceContext`, `ProductPromotionDisplayModel` e `AvailabilityDisplayModel` gia usato per la presentazione visibile; pertanto il delta query DB del builder e zero.

| Proprieta JSON-LD | Fonte autorevole | Regola di omissione |
| --- | --- | --- |
| `Organization.name/url/logo` | Identita tenant e logo locale validato | Output intero omesso se identita/URL non validi; logo omesso se assente, placeholder, esterno o non locale |
| `WebSite`, `WebPage`, breadcrumb e `@id` | Canonical HTTPS e home del tenant risolto | Output intero omesso su host/authority sconosciuti o contaminazione cross-tenant |
| `Product.name/description` | Riga prodotto della PDP; descrizione convertita in testo semplice | Output intero omesso senza nome; descrizione omessa se vuota |
| `sku` | Codice commerciale reale | Omesso se vuoto; vietato il fallback su `ArticoliId` |
| `brand`, `category` | Marca e tassonomia reali della riga prodotto | Omesse se mancanti |
| `gtin8/12/13/14` | EAN/GTIN reale | Omesso se non numerico, con lunghezza non ammessa o check digit invalido |
| `image` | File immagini prodotto locali risolti dalla PDP | Omesse immagini mancanti, placeholder/demo/data URI, esterne o duplicate |
| `Offer.price` | Prezzo server-side applicabile alla quantita `1` | Output intero omesso se prezzo non positivo o risoluzione commerciale fallisce; tier futuri non lo sostituiscono |
| `priceCurrency` | Valuta storefront autorevole | Output intero omesso senza codice ISO a tre lettere |
| `availability` | Medesimo snapshot disponibilita visibile | Output intero omesso senza stato; mapping limitato a `InStock`/`OutOfStock` |
| `priceValidUntil` | Fine reale della promo applicabile alla quantita `1` | Omessa senza scadenza autorevole |
| `seller` | Riferimento all'`Organization` tenant | Mai account utente o valore hardcoded |

Il grafo contiene esattamente un `Product` e un `Offer`. `AggregateOffer`, `ProductGroup`, varianti, rating/recensioni, MPN, condizione, spedizione e resi non sono dedotti: richiedono fonti e task dedicati. Il JSON-LD non include login, owner, sessione, e-mail, token o ID tecnici. La serializzazione neutralizza terminatori script e caratteri HTML pericolosi; una failure produce output vuoto, mai JSON parziale.

Harness permanente: 18 gruppi fixture e 46 asserzioni coprono prezzo normale, stock zero, promo immediata, tier, prezzo lungo, brand, GTIN, immagini, caratteri speciali, dati mancanti, errore tecnico, due tenant/host ignoto e contesti anonimo/owner-scoped. Il controllo statico garantisce collocazione solo PDP, nessun data access e delta query zero. Lo smoke Product Owner anonimo/PROVA e superato e la PR #263 e integrata. Anche con tutti i gate superati, il markup rende la pagina tecnicamente idonea ma non garantisce un rich result Google.

#### 2.0.1.2 Risoluzione sicura degli asset tenant opzionali

`TenantRuntimeAssetResolver` centralizza la validazione dei filename tenant locali. Il moderno master usa il resolver per il foglio tenant da `aziende.css`: il resolver non legge il database, accetta solo filename locali e verifica estensione, path canonico confinato alla radice autorizzata ed esistenza fisica. Restituisce un URL pubblico soltanto dopo tutti i controlli; qualsiasi errore o valore assente produce stringa vuota.

Il master aggiunge il `<link rel="stylesheet">` soltanto quando il resolver restituisce un CSS valido. Un CSS assente lascia invariati i fogli KeepStore/ONSUS standard. Il percorso storico `sfondi` e il fallback `Default{AziendaID}.png` non vengono piu applicati al `body` del moderno storefront; non vengono creati file, copiati asset legacy o selezionati fallback demo. URL assoluti/protocol-relative, traversal, directory annidate, caratteri di controllo ed estensioni non ammesse falliscono chiusi.

REV3 elimina anche dalla sorgente globale caricata la regola `body` con gradiente celeste, originariamente estratta da `Coupon.master`. Quella regola, introdotta prima del tema moderno, era rimasta nascosta dal `background-image` legacy e diveniva visibile quando la REV0 ometteva correttamente l'immagine mancante. La correzione agisce sulla causa: nessun override `!important`, overlay o colore sostitutivo; le superfici neutre derivano dal tema ONSUS e un CSS tenant validato puo ancora personalizzarle intenzionalmente.

REV1 separa risoluzione host e validazione file senza perdere il legame tra loro. `StorefrontSeoTenantContext` carica la lista dal database configurato, la conserva in una cache di lista identificata da server/porta/database e seleziona per ogni richiesta una sola identita tramite confronto host esatto. Nessun risultato tenant viene memorizzato per il solo database. `Page.master` confronta l'ID di sessione con l'identita request-scoped e, se differente, rilegge esattamente quella riga prima di impostare CSS, logo, contatti e opzioni. Host sconosciuto o duplicato produce nessun tenant.

REV2 certifica la compatibilita con due applicazioni IIS distinte: physical path e configurazioni di deploy possono differire, mentre release, database, catalogo, inventario e numerazione documenti possono essere condivisi. Ogni processo/applicazione costruisce la propria cache di lista, indicizzata dal database configurato; la selezione finale resta nella richiesta e dipende dall'host. La configurazione corrente non contiene un identificatore storefront/azienda esplicito: per identita e asset il contratto `database configurato -> host esatto -> unica riga aziende` e sufficiente. Un identificatore esplicito resta opzionale e appartiene al task commerciale; un suo futuro conflitto con l'host dovra fallire chiuso.

`Page.master` legge `ListinoDefault` e `ListinoUser` dalla stessa riga selezionata. Il primo rappresenta il listino anonimo della vetrina; il secondo e soltanto il listino iniziale assegnato in registrazione, dopo la quale prevale il listino persistito nell'anagrafica. Questa REV non modifica prezzi, login, carrelli o ordini: il relativo isolamento transazionale e demandato a `MULTI-STOREFRONT-COMMERCIAL-ISOLATION-1A`.

`Tools/Test-KeepStoreTenantOnboarding.ps1` mantiene i target espliciti e il comportamento read-only, compila le fixture del resolver e verifica gli asset first-party realmente referenziati dalle pagine richieste. Estrae `src`, `href` e `url(...)` inline dopo avere rimosso i commenti HTML; considera soltanto la stessa origin e le estensioni web ammesse; usa HEAD con fallback GET su 405 e produce URL/status/referrer. Browser extension, URL esterni e contenuto commentato non entrano nell'inventario.

Copertura: CSS/sfondo valido, mancante e assente; URL esterno; traversal; estensione vietata; due tenant isolati. Il test same-database copre due applicazioni IIS sintetiche, identita database e articolo condivisi, canonico/alias A e B, identita/CSS/contatti/listini separati, ripetizione A-B-A, host ignoto e host ambiguo fail-closed. Matrice runtime HOME/catalogo/PDP/carrello/login: HTTP 200 sull'host valido e riferimenti legacy assenti. Il solo gate residuo e la conferma visuale Product Owner della PDP sui tre viewport richiesti.

#### 2.0.1.3 Isolamento prezzi, listini e account

`StorefrontCommercialIsolationPolicy` rende espliciti i passaggi commerciali senza duplicare il resolver prezzo: valida il listino di sessione, assegna `ListinoDefault` all'anonimo, costruisce l'assegnazione iniziale `AziendaID + ListinoUser` della registrazione e accetta il listino persistito di un account soltanto quando la sua azienda coincide con quella della richiesta.

`Page.master` riallinea il tenant prima del rendering. Una sessione autenticata conserva `AuthenticatedAziendaID`; al cambio host/azienda LoginId e dati account vengono rimossi e il listino torna al default anonimo della nuova vetrina. Le sessioni legacy prive del marker sono convalidate una sola volta mediante `vlogin.id + AziendeID`; assenza, mismatch o listino invalido falliscono chiusi. Entrambi i percorsi login interrogano sempre `vlogin` con azienda esplicita e usano il listino persistito, mai `ListinoUser`.

La creazione account continua a usare la stored procedure canonica senza schema change: `parAziendeID` e `parListino` derivano dalla stessa riga tenant; la lookup successiva e parametrizzata e filtrata per azienda. HOME, catalogo e PDP non inventano piu il listino `1` se il tenant context manca. Recenti e structured data riusano rispettivamente lo snapshot card e il prezzo PDP gia autorizzati.

La cache promozionale request-scoped e distinta da una fingerprint SHA-256 di server/porta/database configurati, `AziendaID`, listino, stato autenticato, owner, data e campagna. La fingerprint non espone la connection string. Uno stato `TechnicalError` non entra in cache e non viene assimilato a nessuna offerta. La matrice sintetica usa ID non reali e certifica 17 scenari senza account, carrelli, ordini o scritture DB.

I banner HOME correnti sono filtrati con l'azienda request-scoped tramite parametri SQL. Account, prezzi, carrello e flusso ordine/documenti/e-mail sono stati successivamente resi tenant-aware nei task dedicati. Restano separati il feed HOME legacy non collegato e le pagine listini/coupon legacy.

### 2.0.2 Contratto MULTITENANT-BY-DESIGN e confini di configurazione

KeepStore usa un unico codice condiviso sia quando ogni installazione usa un database separato sia quando piu vetrine/aziende condividono database e catalogo. Il provisioning cambia esclusivamente configurazione di deploy, righe `aziende`, dati e asset autorizzati: non richiede branch cliente, patch, ricompilazione, `USE`, tabelle qualificate o stored procedure personalizzate. L'identita runtime e sempre database configurato + host autorevole + unica riga `aziende`.

Il modello supporta anche applicazioni IIS separate con physical path e `web.config` deployment-specific, pur usando lo stesso commit e lo stesso database. Catalogo, inventario e numerazione documenti possono essere comuni; identita, account, carrelli e regole di prezzo restano invece storefront-scoped. La compatibilita della selezione identita/asset e certificata qui; l'isolamento commerciale end-to-end richiede il task transazionale dedicato.

Mappa tecnica verificata sul codice effettivo:

- `ConfigurationManager.ConnectionStrings("EntropicConnectionString")` e la sorgente unica usata dal runtime per raggiungere il database dell'installazione. La scelta fisica avviene nel deploy, non tramite discovery dell'host e non mediante nomi database nel codice.
- Nel database selezionato, `aziende` e la fonte autorevole dell'identita tenant. `StorefrontSeoTenantContext.LoadConfiguredTenants()` legge `Id`, nome/descrizione, `url1`, `url2`, `LogoWeb` e listino di default; la cache contiene la lista per database configurato, non un tenant scelto. La selezione e request-scoped e richiede una sola corrispondenza host.
- `url1` definisce l'origin canonico HTTPS e `url2` l'eventuale alias. `StorefrontCanonicalHostPolicy` normalizza e confronta host DNS esatti; non accetta URL con credenziali, loopback configurati o authority riflesse dalla richiesta.
- `StorefrontSeoTenantContext.Resolve()` confronta l'host normalizzato con ogni identita e rifiuta zero o piu corrispondenze; non sceglie la prima riga. `Page.master.LeggiAzienda()` rilegge lo stesso record per ID e riallinea la sessione quando l'azienda precedente differisce, popolando identita, contatti, dati legali, logo, CSS, listini, IVA, disponibilita e opzioni storefront. La scorciatoia loopback e ammessa soltanto con una singola identita valida e non costituisce identita commerciale.
- `Global.asax` usa l'identita risolta per il redirect canonico; un alias ammesso viene rediretto, un host sconosciuto fallisce chiuso. Canonical, robots e sitemap derivano dalla medesima identita e non da `Host` o `X-Forwarded-Host` non validati.
- IIS e la configurazione ambientale restano responsabili di binding, certificati TLS, connection string, machine key, impostazioni di cultura/runtime ed endpoint dei servizi esterni. Questi valori non vanno duplicati nei dati tenant o nel codice.
- Logo/favicon e immagini di marche, articoli, settori/categorie e vettori sono asset cliente. Il runtime accetta nomi file locali validati e applica fallback controllati; URL esterni, traversal o copie di asset di un altro tenant non sono configurazione valida.

Regole architetturali permanenti:

1. Nessun nome cliente, dominio, database o tabella qualificata nel codice condiviso; nessuna logica esclusiva per una singola azienda o merceologia.
2. Host validato contro la fonte autorevole e host sconosciuto fail-closed; nessun dato, URL, cache o asset puo attraversare il confine tenant.
3. Una funzione tenant-aware richiede almeno due tenant sintetici nei test e una verifica negativa cross-tenant.
4. Il nucleo prodotto usa soltanto dati reali disponibili: nome, descrizione, marca, codice commerciale, EAN/GTIN/MPN, prezzo/valuta, disponibilita, immagini, spedizione e resi. Taglia, colore, compatibilita, materiale, peso, alimentazione e altri attributi sono pubblicati soltanto se reali e applicabili.
5. Migrazioni e stored procedure sono standard e riutilizzabili, senza nomi database o cliente nel corpo canonico; il target di deployment resta una allowlist esplicita del Product Owner.
6. Connection string, password, token, machine key, credenziali SMTP/gateway, chiavi/certificati privati, cookie/sessioni e dati personali non entrano in repository, PR, manuali, log, output o manifest.

#### 2.0.2.1 ADAPTIVE-MULTI-MERCHANDISE-STOREFRONT

Sottocontratto di `MULTITENANT-BY-DESIGN`: lo stesso sorgente e la stessa release servono tenant con cataloghi anche molto diversi, senza fork, branch o patch per cliente/merceologia. La composizione dello storefront parte dall'identita tenant risolta e da catalogo, tassonomia, contenuti, attributi e capacita realmente disponibili; non deriva da un presunto catalogo elettronico universale.

1. HOME, catalogo, PDP, filtri/facet, ricerca, suggerimenti, raccomandazioni, merchandising, SEO e futura AI usano settori, categorie, tipologie, marche, varianti e attributi solo se presenti e pertinenti. Il codice condiviso non fissa ID o label merceologiche, non applica fallback elettronica come comportamento generale e non presume marca, taglia o scheda tecnica per ogni articolo.
2. La presentazione e capability-driven: funzioni per taglia/colore, caratteristiche tecniche o formati/pesi si mostrano solo quando sostenute da dati autorevoli del catalogo corrente. Dati mancanti, non applicabili o non affidabili si omettono; non si simulano, inferiscono arbitrariamente o inventano informazioni commerciali. Capacita specialistiche non certificate dallo schema richiedono audit e task dedicato prima di essere dichiarate disponibili.
3. `StorefrontCapabilityProfile` e una direzione futura, non una classe, tabella o funzionalita gia implementata: eventuale profilo server-side deterministico derivato da dati/configurazione autorevoli, mai classificazione LLM opaca o esclusivamente per keyword della descrizione. Le estensioni verticali entrano tramite capability/modulo/configurazione riutilizzabile e task dedicato, non tramite fork cliente.
4. Ogni futura funzione adattiva va provata con almeno due tenant e cataloghi sintetici di merceologia differente, verificando stesso codice, assenza di testo/categoria cross-tenant, funzioni irrilevanti e dati inventati. ONSUS definisce UI/UX, non la tassonomia: dati e capacita arrivano da KeepStore e il template non impone contenuti demo.

La checklist operativa e il modello `Manifest installazione cliente` sono canonici nel Masterplan. Il controllo tecnico riutilizzabile e `Tools/Test-KeepStoreTenantOnboarding.ps1`: riceve origin canonico, alias, percorsi HOME/catalogo/PDP, route private, host tenant vietati e target host sconosciuto; usa solo GET/HEAD, non segue redirect implicitamente, non effettua login o query DB e non modifica TLS. HTTPS e obbligatorio; HTTP e ammesso soltanto su loopback con il parametro esplicito di laboratorio. Verifica status/redirect, origin canonico, canonical unica, robots, sitemap, isolamento URL, `noindex` e status degli asset first-party realmente emessi, producendo PASS/FAIL con URL/status/referrer. Tutti i target sono espliciti: nessuna discovery puo estendere il perimetro.

### 2.0.3 Contratto storefront VAT e commercial price display — PR #304–#308

`StorefrontPriceDisplayContextProvider` costruisce e memoizza in `HttpContext.Items` un contesto server-side per richiesta, dopo la validazione host/tenant, azienda e listino. Per l'anonimo la modalita IVA proviene dall'IVA default del tenant salvata nel database quando la relativa opzione e abilitata (`IvaTipo` nel default tenant); non si usa la preferenza di un account. Per l'autenticato prevalgono la modalita e gli eventuali dati fiscali dell'account validati per la stessa azienda. Il browser non decide tenant, listino, aliquota o prezzo.

- Le label UI canoniche sono `Prezzi visualizzati IVA inclusa` e `Prezzi visualizzati IVA esclusa`. Il checkout resta una vista contabile separata (`Imponibile / IVA / Totale`), non una ricostruzione del prezzo della card.
- Non esiste un'aliquota generale hardcoded: la VAT prodotto puo variare; `Iva_Vettori` resta separata. `Iva_Utente = -1` significa nessun override; `0` e un override valido. Prezzo lordo effettivo: reverse charge prodotto quando abilitato e applicabile, poi override account anche allo 0%, poi lordo standard autorevole DB. Il netto usa la fonte autorevole corrispondente. Dati mancanti/invalidi falliscono chiusi senza sostituire la modalita selezionata con l'altra.
- Il medesimo contesto e riusato da PDP, relativo output strutturato pertinente, HOME e catalogo. `StorefrontEffectivePriceResolver` e `StorefrontEffectivePriceSqlBuilder` mantengono coerente la precedenza fiscale in codice e SQL, senza arrotondamento prematuro.
- Per sort/range catalogo `StorefrontPromotionCatalogProvider` fornisce il prezzo commerciale applicabile a quantita 1: promozione autorizzata, variante esatta preferita al fallback articolo, migliore netto promo e tie-break deterministico per `OfferDetailId`. `QntMinima > 0` deve essere soddisfatta da qty=1; altrimenti `Multipli > 0` deve ammettere qty=1. Entrambi positivi e una regola ambigua; entrambi non positivi non sono applicabili. Sono validi prezzo assoluto positivo o sconto 1–99% solo se il promo netto e positivo e inferiore al netto base; il promo lordo usa il rapporto lordo effettivo/netto base. La proiezione si attiva solo per sort prezzo (`P_basso`/`P_alto`) o range `pmin/pmax`, non per il listing ordinario.
- Sort, prezzo della card e range inclusivo condividono `CatalogDisplayPrice`; prezzi assenti/non validi non soddisfano il range e i facet rispettano l'insieme commerciale quando il range e attivo. `pmin/pmax` sono parametri URL validati e sopravvivono a sort, paging, facet e page-size; la Session legacy e solo un bridge one-shot e non deve lasciare stato stale dopo reset/nuova ricerca. SQL usa parametri `Decimal`; la policy SEO corrente mantiene le listing filtrate per prezzo `noindex,follow`.
- JavaScript presenta stato e interazione, ma non calcola IVA, prezzo o promozione e non e fonte di verita commerciale. Nessun fallback fiscale, listino o tenant e hardcoded nel client.

Esito documentato dei gate #304–#308: controlli focalizzati, parity SQL/resolver, EXPLAIN, precompile ASP.NET Framework 4.8, diff/secret scan e smoke HTTP/responsive riportati PASS; review indipendente e smoke server Product Owner del blocco catalogo finale A. La modalita IVA esclusa e stata verificata tecnicamente, ma non aveva una fixture browser anonima disponibile: non dichiararla come smoke visuale. Questi risultati chiudono il sottoblocco VAT implementato, non l'intero storefront, tutti i tenant o la certificazione di produzione.

### 2.1 Metodo operativo Codex Token-Safe / One-Shot

Fonte normativa unica: [AGENTS](../AGENTS.md). Bootstrap/stato in [START_HERE](KEEPSTORE_START_HERE.md), requisiti e priorita in [PRODUCT_ROADMAP](KEEPSTORE_PRODUCT_ROADMAP.md), task/evidenze nel [Masterplan](KEEPSTORE_MASTERPLAN_OPERATIVO.md). Le precedenti copie di ruoli, profili modello e checklist di governance sono consolidate in AGENTS; lo storico versionato resta consultabile nel commit base b1411376. I contratti tecnici delle altre sezioni non cambiano.

#### 2.1.0 LOCAL-FIRST + GITHUB SOURCE OF TRUTH

Applicare il contratto omonimo di AGENTS. Questa sezione non prescrive copie alternative o runtime non approvato nella cartella stabile: durante il task la copia canonica rappresenta il task branch pubblicato, dopo il merge autorizzato lo stable riallineato. Configurazioni/asset autorizzati restano locali e fuori staging.

#### 2.1.1 Policy permanente qualita, efficienza e decision gate

Applicare ONE-SHOT, FEATURE-BATCH, DoD, profili, autorita, test e stop condition di AGENTS. Nessun profilo storico nel Blueprint sostituisce i modelli realmente disponibili o la decisione corrente del PO. Una PR integrata non certifica una pagina intera o il deployment dei tenant.

#### 2.1.2 Contratto WORKING-COPY-CANONICA

Riferimento al contratto LOCAL-FIRST di AGENTS; conformita tecnica verificabile con SHA/blob manifest, staging e hash/inventario dei file protetti. Il mapping IIS resta un fatto separato dalla cartella Git; consultare il manuale IIS insieme agli aggiornamenti elencati in START_HERE. Non assumere che localhost o loopback significhi DB isolato.

#### 2.1.3 Governance EXPERIENCE-FIRST e PERFORMANCE-FIRST

Regole permanenti e Design Gate esclusivamente in AGENTS. Matrice tecnica per scegliere una misura pertinente, non un obbligo di benchmark generale:

| Superficie | Misura pertinente | Limite interpretativo |
| --- | --- | --- |
| Risposta server/dati | TTFB, query/Open/Fill, N+1, binding | Tempo SQL, Page e HTTP non hanno gli stessi confini |
| Caricamento | LCP/CLS, immagini, JS/CSS, payload | Byte HTML non equivalgono a latenza o Core Web Vitals |
| Interazione | INP, DOM, passaggi/attese | Fixture DOM non certifica INP o successo utente |
| Cache/riuso | Hit/miss, cold/warm, letture evitate | Dichiarare scope e invalidazione; nessun errore tecnico promosso a dato commerciale |

Confronti tecnici annotano commit/ambiente/tenant/listino/stato account, dati e cache, campioni e condizioni device/rete pertinenti. Risultati storici con condizioni diverse restano tali, non esperimenti causali controllati. Il residuo HOME #352 non e una priorita runtime corrente: stato e differimento nella roadmap.

### 2.2 Contratto permanente stack, linguaggio e sicurezza

Ogni prompt Codex runtime del progetto KeepStore 3.0 deve dichiarare esplicitamente la sezione "Stack e divieti tecnici".

Stack reale obbligatorio:

- ASP.NET WebForms.
- VB.NET.
- .NET Framework 4.x.
- MySQL.
- WebForms code-behind `.aspx.vb` / `.ascx.vb`.
- `Page.master`, controlli ASCX e `App_Code`.

Divieti permanenti:

- Non proporre o introdurre C#.
- Non proporre o introdurre ASP.NET Core, Razor Pages, MVC/MVC Core, Blazor, minimal API, controller/API rewrite o template ASP.NET Core.
- Non introdurre Entity Framework Core, migrations, dependency injection moderna non gia presente nel progetto o riscritture architetturali non autorizzate.
- Non introdurre TypeScript build pipeline, npm, Vite o Webpack se non gia esistenti e non esplicitamente richiesti.
- Non aggiungere nuove librerie senza audit e approvazione.
- Se Codex ritiene necessaria una tecnologia diversa, deve fermarsi, motivare e non modificare file.

Regola compatibilita: ogni modifica deve restare compatibile con WebForms/VB.NET, con il ciclo di build/precompile ASP.NET gia usato nel progetto e con il runtime .NET Framework 4.x.

Regola "codice fresco ma compatibile": KeepStore deve restare moderno nella UX, nella sicurezza e nella qualita senza rompere lo stack. HTML/CSS/JS moderno e ammesso solo se compatibile con il runtime attuale. Il server WebForms resta fonte di verita per carrello, prezzi, listini, IVA, promo, sessione, login e checkout: nessun calcolo commerciale deve dipendere solo dal browser e la logica carrello non va duplicata lato JS.

Regola sicurezza per task sensibili: ogni task che tocca input utente, URL, querystring, form, carrello, login, checkout, ordine, e-mail, upload, immagini o redirect deve verificare esplicitamente validazione input lato server, query parametrizzate, whitelist per campi dinamici/ordinamenti/redirect/nomi file, output encoding per dati DB o input utente, CSRF/ViewState dove pertinente, assenza di open redirect, segreti hardcoded, log con dati sensibili, path traversal, uso legacy `Public/Images/` e modifiche DB/schema/SP non autorizzate.

Regola account test: PROVA e una fixture permanente di progetto e puo essere eliminato soltanto dal Product Owner alla fine del progetto. Runtime, smoke e cleanup non devono cancellarlo, disabilitarlo, rinominarlo, cambiarne la password o rimuoverne intenzionalmente dati/audit storici. Ogni smoke autenticato deve produrre l'evidenza sanitizzata definita nel Masterplan e puo ripristinare soltanto carrello e fixture allo stato iniziale; nessuna credenziale entra in codice, documentazione, PR, log o output.

Riferimenti metodologici: OWASP Top 10 per i rischi web principali, OWASP ASVS come checklist tecnica dei controlli e documentazione Microsoft ASP.NET WebForms / ASP.NET 4.x security per request validation, WebForms security e protezioni native.

Regola "non hacker-proof": nessun sito va dichiarato "a prova di hacker" in senso assoluto. L'obiettivo operativo e ridurre la superficie d'attacco, rendere ogni modifica verificabile, applicare controlli server-side, eseguire scan e test, proteggere segreti/sessioni/redirect e mantenere regressioni sotto controllo.

### 2.3 Stato reale: micro-task chiuso vs pagina completa

La documentazione tecnica deve distinguere sempre tra chiusura di un micro-task e completamento di una pagina/area. Una PR o un task con smoke A chiude solo il perimetro dichiarato, non tutta la superficie funzionale collegata.

Esempio vincolante: `articoli.aspx` ha micro-task chiusi su card prodotto, selezione multipla, quantita gia nel carrello, delta quantita, visual mobile, CTA `Acquista`, stato/paging deterministico, toolbar con quattro viste e risoluzione immagini prodotto. Search/suggest, zero-results, sidebar/facet e filtri applicati mantengono i perimetri specifici gia documentati. Questo non rende la pagina catalogo completa ne "allineata ONSUS" in senso pieno: i gap P1/P2 dell'audit restano aperti.

Nota anti-false-closure: `articoli.aspx` non e una pagina dichiarata completa. `CATALOG-ONSUS-PARITY-AUDIT-1` e completato e i tre P0 sono chiusi, ma i micro-task chiusi non equivalgono alla parita ONSUS completa. Pager/posizione recent, quattro viste mobile, compact grid e containment recent sono stati chiusi da task successivi; sidebar/facet residui, load-more Marche, tassonomie, active filters legacy/reset, Price/Deals/Condition, Reviews con dati reali, performance, componenti commerciali e responsive complessivo richiedono ancora task dedicati.

Checkpoint Git corrente 2026-09-18: `frontend-rebuild` / `origin/frontend-rebuild` a `37bbfdc102ac1686a96b1b97eadd9cc6b385e0d0`; `main` / `origin/main` a `976e99f17cabc8a5c6a8715463444edfeaadcd91`. `STOREFRONT-SEO-TECHNICAL-AUDIT-1A` e chiuso A con PR #261 integrata fast-forward. `KEEPSTORE-MULTITENANT-ONBOARDING-CONTRACT-1A` e il task documentale/operativo corrente e non modifica runtime o database. I 46 asset immagini locali non tracciati restano preservati nelle directory autorizzate.

### 2.3.1 Login return/access e priorita promo correnti

- `LOGIN-RETURN-CONTEXT-1A` e CHIUSO / A: base `f04fb72b407106cb2017aba8d3b652eb226a4268`, commit `ffbd78ffceaca8db96baf77548732e9b94724b1e`, merge fast-forward only senza merge commit, smoke Germano A. `PostLoginReturnUrlPolicy` centralizza `ReturnUrl` sicuro, contesto TTL, querystring shopping preservata e fallback `/Default.aspx`; blocca open redirect, pagine tecniche, endpoint con effetti collaterali, checkout/gateway/token e redirect annidati. Login fallito non consuma il contesto e il login diretto senza contesto non apre automaticamente `myaccount.aspx`.
- `LOGIN-ACCESS-AUDIT-1A` e CHIUSO / A: base `ffbd78ffceaca8db96baf77548732e9b94724b1e`, commit `2ae053771284f6d3769c7d7bfd18e3a34436bc72`, merge fast-forward only senza merge commit, smoke Germano A con fixture autenticata esterna a Git. `LoginAccessAuditRecorder` copre login corrente e legacy master dopo autentica valida, con IP diretto validato tramite `IPAddress.TryParse`, IPv4/IPv6/IPv4-mapped/loopback, query parametrizzata, una sola riga verificata e `COALESCE` sul contatore. Password errata, refresh, accesso negato e visita login gia autenticata non incrementano; `LoginUltimoAccesso` resta il valore precedente. Audit e sync carrello sono indipendenti e la diagnostica non contiene segreti, token o IP completi.
- Migrazione DB manuale, fuori Git: `login.UltimoIp` e passato da `VARCHAR(15) NULL` a `VARCHAR(45) NULL`, preservando `utf8mb4 / utf8mb4_0900_ai_ci`; `UltimoAccesso DATETIME NULL` e `NumeroAccessi BIGINT NULL DEFAULT 0` sono invariati. Nessun DDL, migration file o dato utente manuale e stato introdotto nel repository.
- `HOTFIX-STOREFRONT-PROMO-DEMO-BADGE-1A` e CHIUSO / A con commit `f28052d821e6d0ee25f707732159030aa016d173` e REV1 `185511889279078e7b4b56c4b53b5fb59e46c1f5`; smoke Germano A. `Demo` hardcoded e rimosso: badge `Promo` + `-NN%`, oppure `Offerta` senza percentuale positiva valida; `6,00 EUR -> 4,00 EUR` rende `-33%`, non promo senza badge. I precedenti finding `Demo` aperti sono storico superato.
- `PROMO-COMMERCIAL-CORRECTNESS-1A` e CHIUSO / A: branch `task/promo-commercial-correctness-1a`, base `185511889279078e7b4b56c4b53b5fb59e46c1f5`, commit `9e4f33ec11afe738ae4a08fac43a73af29e2d1a3`, REV1/stable `e4211b7eb50c384898c78f78ce0b38e2832ce472`, merge fast-forward only senza merge commit, smoke Germano REV1 A. Promo principale solo se attiva, valida, positiva, applicabile a quantita 1 e inferiore al base; `QntMinima` e `Multipli` distinti, tier separato dal prezzo immediato. HOME usa snapshot in-memory per prodotto, catalogo allinea visibile/`data-ks-price`, PDP usa il riepilogo condiviso; carrello source of truth. Bulk/N+1 promo resta aperto.
- Audit dati listino 1: 755 testate attive, 97 scadute, 920 righe `voffertearticoli`, 894 articoli, 745 offerte, 10 testate attive non materializzate, 918 promo in `vsuperarticoli`, 912 inferiori e 6 uguali/superiori al base. Offerte anomale `6534`, `19570`, `19571`, `12565`, `17332`, `17654`: cinque superiori, una uguale; correzione dati manuale fuori Git. Le 10 escluse puntano ad articoli disabilitati. `CreaVistaPromo()` usa delete globale/reinsert non atomico, senza staging/swap/transazione robusta; tabella senza unique key e precisione a tre decimali. `AggiornaOfferte2` non e sostituto equivalente senza audit DB; nessuna scrittura DB eseguita.
- REV1 HOME corrente: CTA superiore circolare icon-only, `44x44px` stabile e senza espansione geometrica in hover/focus/active/busy, disponibile su touch; il precedente rettangolo rosso espandibile e storico superato. Badge promo/Ricondizionato in stack angolare fuori flusso. Articolo `16483` verificato con `Promo -58%`, `1.500,00 €` su listino `3.600,00 €`; slot `66px` emphasized / `52px` compact, sei DealCard equal-height; mobile `360/390/430/768px`, desktop `1365px`.
- Contratto umano `EAN/GTIN` applicato alle superfici autorizzate; DB `Ean`, SQL, variabili, business key `EAN:`, feed/CSV/XML/integrazioni e JSON-LD `gtin*` invariati. EAN e presentato come GTIN-13 senza migrazione macchina. Restano due label `EAN:` nella preview non operativa `Public/ui/controls/ProductDetailView.ascx`, finding nominativo futuro.
- Stato storico al momento dell'audit, superato dalle PR #255 e #256: `STOREFRONT-PROMO-ROUTES-AUDIT-1A` fu COMPLETATO / A, interamente read-only. In quel checkpoint `promozioni.aspx` era una route legacy classificata C con `pid`, filtri, GridView, canonical proprio e assenza dalla sitemap, mentre la moderna usava listing ONSUS, ProductCard, filtri, paging e cart asincrono.
- Differenze provate: 25 prodotti solo moderni e 22 solo legacy; tre offerte personalizzate attive globalmente, nessuna applicabile al listino 1 verificato; contratti `pid`, `UtentiID`, quantita minima/multipli e querystring tassonomiche legacy non ancora riconciliati. Le route non vanno dichiarate equivalenti e il redirect non e ancora autorizzato.
- Causa del 500: `CaricaArticoli()` trasformava righe `vOfferteDettagli` in literal SQL e centinaia di `UNION ALL`; un apostrofo chiudeva il literal e il successivo `@CLIP` diventava un parametro inesistente. Dati audit: 13 descrizioni attive con apostrofo, 2 con `@CLIP`; `pid=6534` riproduceva il difetto, `pid=14556` provava che `@CLIP` isolato non era la causa.
- `STOREFRONT-PROMO-ROUTES-HOTFIX-1A` e CHIUSO / A: branch `task/storefront-promo-routes-hotfix-1a`, base/parent `e8dd8abf35afabd783c28090bca2df58ae7d7d7b`, commit/stable `c088988080e54371a60c27c1f5979adf957358f1`, manifest solo `promozioni.aspx.vb`, diffstat 66 inserimenti/132 eliminazioni, merge fast-forward senza merge commit e smoke Germano A.
- Contratto query: unica set-based query a colonne esplicite tra `vOfferteDettagli` e `varticolilistini`, ordine deterministico, nessuna concatenazione DB/escaping manuale/`UNION ALL`, 11 parametri tipizzati (`NListino`, `UtentiID`, `Data`, `pid`, `pmr`, `pst`, `pct`, `ptp`, `pgr`, `psg`, `part`) e Session numeriche convertite a interi. Risultato vuoto: HTTP 200 e zero righe. Parita 935/935, multiset diff zero; `pid=6534` 1 riga, `pid=14556` 2, `pid=99999999` 0.
- Sicurezza/prestazioni circoscritte: eliminata la second-order SQL injection/rottura query da contenuti DB, inclusi apostrofo e falso parametro `@CLIP`. Campione tecnico: circa 505.646 caratteri/934 rami/933 UNION precedenti contro query fissa di circa 1.487 caratteri; prova read-only 9.696 ms riferimento e 1.689 ms set-based. Non e un benchmark assoluto e non chiude performance generali, N+1, materializzazione, output encoding, filtri legacy, grafica o SEO.
- Roadmap storica superata dal checkpoint 2026-10-01: parity, retirement, UX promo, `HOME-ASYNC-CART-1A`, hardening error-state e bulk performance sono chiusi A; PR #260 certifica una sola query/snapshot promozionale per contesto e nessun N+1, con `TechnicalError` non memorizzabile. SEO tecnica, onboarding, Product structured data, asset, prezzi/account e carrello same-database sono integrati. Il task corrente e `MULTI-STOREFRONT-ORDER-PROVENANCE-EMAIL-1A`; dopo la sua chiusura e merge il candidato immediato e `STOREFRONT-PERSISTENT-ANONYMOUS-CART-1A`, seguito da cart conversion UX, Merchant Center e abandoned-cart recovery dopo privacy/consenso. Tutti restano `NON AVVIATO`; catalogo e PDP non sono dichiarati completi.
- Contratto promo integrato: `StorefrontPromotionCatalogProvider` produce l'insieme autorizzato set-based e `ProductPromotionEligibilityResolver` conserva validazione per azienda, listino, owner, data, articolo/variante e campagna. Il prezzo principale e quello applicabile alla quantita `1`; il tier futuro resta separato come `Da ...`. Parita certificata: anonimo `887/887`, PROVA `840/840`, elementi solo-route e duplicati tutti zero.
- Contratto error-state display promo: `ProductPromotionDisplayModel` espone `ResolvedWithOffers`, `ResolvedWithoutOffers` e `TechnicalError`. Un errore o risultato tecnico malformato conserva solo il prezzo base autorevole e non produce markup promo; HOME non usa fallback commerciali dopo l'errore, catalogo e PDP non lo memorizzano nelle cache di richiesta. Il log canonico registra soltanto fase e tipo sanitizzati, senza messaggio raw, query, credenziali o connection string. Resolver, provider e regole commerciali restano invariati.
- Retirement chiuso: `promozioni.aspx` e uno shim senza UI, query, Session filter o add-to-cart. GET/HEAD validi rispondono `301`, POST `303`; destinazione base `/articoli.aspx?inpromo=1`. Sono ammessi soltanto `pid -> pid`, `pmr -> mr`, `pst -> st`, `pct -> ct`, `ptp -> tp`, `pgr -> gr`, `psg -> sg` con singoli ID positivi; `pid=0` viene omesso. `part`, chiavi non rappresentabili e input invalidi falliscono chiusi. La policy post-login converte il ReturnUrl legacy in un URL moderno locale e non ammette redirect esterni o annidati.
- Copertura corrente: harness retirement `126/126` e commerciale `160/160`, inclusi 301/303, HEAD senza body, input ostili, ReturnUrl, canonical specifico per campagna, sitemap, anonimo/PROVA, campagne `1/2/0`, prezzi tier ZAP80-A4 e regression GET HOME/catalogo/PDP. Nessuna mutazione DB o ecommerce.
- Guardrail: localStorage contiene soltanto cronologia minima, mai prezzi, badge, owner, disponibilita o condizioni commerciali; una card recente server-side non puo essere sovrascritta dal fallback client. La route ritirata resta fuori sitemap, non rende body indicizzabile e non puo riapparire in link interni o canonical. Il listing promo filtrato conserva `noindex,follow`. Ogni modifica CSS/JavaScript globale richiede cache-buster. Catalogo, HOME, PDP e UX promo non sono dichiarati completi.
- Contratto presentazione promo corrente: nelle card il prezzo applicabile alla quantita `1` e unico, il vecchio prezzo compare solo se valido, `Promo` e lo sconto valido non si duplicano e ogni tier futuro resta un blocco separato `Da ...` con la propria condizione. La PDP puo esporre la lista completa delle offerte, ma senza ripetere prezzo base/quantita `1`, senza date fittizie e senza ID tecnici. `ProductPromotionEligibilityResolver`, provider set-based e ogni regola commerciale restano invariati; `STOREFRONT-OFFERS-PROMO-UX-1A` non e A finche non supera anche il gate visuale reale sui quattro viewport.
- Contratto REV2 HOME/PDP: `Occasione Imperdibile` deriva lo stock da `Giacenza`, i venduti dai documenti chiusi dell'anno e la percentuale da `VendutiAnno / (VendutiAnno + Giacenza)`, con valori normalizzati e semantica progressbar completa. Il pool viene risolto una sola volta, filtrato dallo snapshot autorizzato e ordinato sulla scadenza autorizzata effettiva; tutte le sezioni HOME condividono deduplica per business/display key. Nel buy-box PDP la griglia offerte e a colonna singola fluida; Simili, Correlati e Visti di recente riusano `_promotionModelCache` e il riepilogo condiviso, senza N+1 aggiuntive, badge legacy, prezzi principali duplicati o ID tecnici.
- Copertura tecnica REV2: harness promozionale completo `544/544`, cinque stati promozionali reali delle card PDP, retirement `126/126`, parita anonima `887/887` e PROVA `840/840`, precompile .NET 4.8. Il gate visuale manuale resta separato per `1365x900`, `768x1024`, `390x844` e `360x800`; nessun A visuale e implicito.
- Contratto REV3 marca/geometria: la testata PDP usa `Marche_img` gia disponibile nella `DataRow` e non aggiunge query; il logo locale esistente e il nome formano un solo link accessibile verso il catalogo marca, con dimensione riservata `110x36` desktop e `88x30` mobile. Path non locale, file assente o valore vuoto falliscono sul fallback testuale, senza demo o immagini rotte. Le card `Occasione Imperdibile` hanno slide `height:auto`, card al `100%` e slot espliciti per tutti gli stati opzionali; titolo completo nel DOM con clamp a tre righe, prezzo/tier a capo, slot vuoti `aria-hidden` e barra inferiore ancorata alla stessa quota, senza misurazioni JavaScript.
- Guardrail UI permanente: geometria uniforme significa verificare con screenshot o bounding box reali i quattro viewport, con tolleranza massima `2px` per prezzo, disponibilita, barra, fondo e altezza esterna. HTTP 200, harness e precompile restano prove tecniche ma non visuali. Prima di una suite UI costosa va verificata la disponibilita del browser; i fix usano prove focalizzate e la suite completa gira una volta sola al termine. Se il browser non e disponibile o la fascia vuota HOME non e misurata dopo scroll completo, il task non puo ricevere Esito A visuale.
- Evidenza REV3 disponibile: prove focalizzate `121/121`, harness finale `620/620`, route retirement `126/126`, parita anonima `887/887` e PROVA `840/840` senza differenze o duplicati, logo locale servito HTTP 200, fallback testuale e precompile .NET Framework 4.8. Le quattro misure viewport e la diagnosi della fascia vuota restano non eseguite per indisponibilita del browser interattivo; l'esito visuale resta pertanto non A.

### 2.3.2 Contratto owner-scoped promo e mutazioni carrello REV2.7A

- `PROMO-OWNER-ENFORCEMENT-1A REV2.7A` e CHIUSO / A: implementazione A, review conclusiva A, smoke Germano A, stable `30928ee81b9bbdc23b55c5aaa057ef1bf4b5d3ef`. Integrazione fast-forward senza merge commit dalla catena `9ed2802a...` -> `3b207c3a...` -> `1f646b2a...` -> `30928ee8...`.
- Owner cart: anonimo per `Session.SessionID`, autenticato per `LoginId`. La migrazione delle righe anonime al login non autorizza offerte personali. Offerta pubblica: `UtentiId IS NULL OR UtentiId <= 0`; offerta personale: solo identita autenticata corrispondente. Nessun `LoginId`, owner, prezzo, sconto o id offerta inviato dal browser e fonte di verita.

### Cart removal hardening (PR #247)

Remove elimina solo la riga selezionata dell’owner; clear elimina tutte le righe dell’owner. Riga assente e carrello vuoto sono no-op idempotenti. Il servizio canonico usa lock owner-first (`ORDER BY ID FOR UPDATE`) nella stessa connessione/transazione, retry esclusivo via `CartTransactionRetryPolicy` e fail-closed su commit ambiguo. Request ID e fingerprint distinguono comandi e collisioni; replay completed non esegue nuovo DML. Identità anonima = SessionId con predicato account escluso; identità account = LoginId server-side. Mini-cart e carrello delegano al servizio; nessun DELETE autocommit nei percorsi UI. Clear può rimuovere Coupon/Groupon solo come svuotamento esplicito e non certifica il relativo lifecycle.

### Cart mobile UX (PR #249)

Il contratto visuale mobile è chiuso A al checkpoint `4e1c84a7f0d3528e6479b1b5e2fa6604a8649423`: tabella desktop a 1365×900; card/grid a 768×1024, 390×844 e 360×800. L’ordine mobile è immagine, titolo, disponibilità/promozione, prezzo, quantità, totale, rimozione; le etichette restano disponibili anche semanticamente. Rimozione e quantità touch sono 44×44, CTA/riepilogo mobile full-width, MiniCart allineato a ONSUS, immagine senza inline style, nome `Rimuovi articolo`, icona decorativa `aria-hidden` e focus-visible. Nessuna business logic, SQL, JavaScript o transazione è stata modificata; desktop mantiene densità 36×48/30×30.

### Cart runtime recovery (PR #252)

La chiusura A al checkpoint `055cb6e5c5d764222d5610e1b391d1c184f59882` elimina cinque cause di regressione: collisione dei selettori legacy `.remove` / `.remove-cart` di `main.js`, fault hook TEST-ONLY `1213` ancora raggiungibile, gestione bfcache incompleta, codice articolo non risolto owner-scoped e CSS MiniCart non caricato globalmente.

Contratti permanenti: Remove/Clear restano POST-only, owner-scoped, atomici e idempotenti; nessun hook di test puo essere raggiungibile dal runtime pubblicato; i listener JavaScript devono essere scoped e non interferire con i postback WebForms; il feedback usa il codice commerciale e mai l'ID tecnico; MiniCart e un componente globale con `minicart-ui.css`, immagine `64x64`, touch target minimo `44x44`, supporto desktop/tablet/mobile e cache-buster obbligatorio quando cambiano CSS o JavaScript. I componenti globali caricano i propri stili ovunque siano renderizzati e ogni nuova classe UI richiede verifica preventiva dei selettori legacy generici.

Copertura runtime conclusiva: autenticato e anonimo; Remove prima/centrale/ultima; Clear, refresh, Back/Forward; stock zero/insufficiente; MiniCart su HOME/catalogo/PDP/carrello; quattro viewport; CSRF `403`, GET mutativo `405`; nessun HTTP `500`, pageerror, overflow o doppia mutazione. Carrello PROVA ripristinato; documenti, wishlist e `Impegnata` invariati. Il successivo `ORDER-DURABLE-IDEMPOTENCY-1A` e chiuso A e la PR #254 e stata integrata fast-forward nel checkpoint `9fed039d4563fd20ecc02859236d90e7a2f0be5d`.

### Durable checkout idempotency e dispatcher terminale (PR #254)

Il checkout usa `ordini_web_idempotenza` come registro persistente owner-scoped: RequestId protetta, fingerprint del payload e stato durevole impediscono doppio documento, doppia prenotazione e doppi effetti su doppio clic, replay, concorrenza o risposta ambigua. Claim, rivalidazione, prenotazione canonica, `Carrello_Documento`, svuotamento carrello e completamento appartengono alla stessa transazione; e-mail, pixel e gateway restano post-commit. Il replay completato restituisce lo stesso documento tramite una confirmation GET con token opaco, senza ripetere effetti.

Gli esiti checkout sono centralizzati in `CheckoutTerminalOutcomeDispatcher`: il primo esito vince, imposta una sola risposta `303`, assegna una sola `Location`, completa la request e impone `Return`/`Exit Sub` a tutti i chiamanti. La chiave token lowercase `c` viene letta con confronto case-sensitive per non confonderla con il flag legacy uppercase `C=N`, nonostante la semantica case-insensitive della querystring WebForms. Per stock insufficiente il carrello viene rivalutato server-side e owner-scoped prima di entrare nel flusso ordine; tutti i codici commerciali insufficienti sono restituiti in un pannello strutturato, accessibile e responsive, con righe evidenziate. Il solo esito e `carrello.aspx?stockerror=1#ksCartStockError`; documento, completamento idempotenza, e-mail, pixel e gateway non sono raggiungibili.

Regola permanente: **ogni esito terminale del checkout deve avere una sola destinazione, interrompere esplicitamente tutti i chiamanti ed essere coperto da un test end-to-end. `documenti.aspx` non e mai una destinazione di fallback per errori checkout.** Lo spinner blocca soltanto doppi clic mentre il POST e in corso e non decide la navigazione.

La REV2 della PR #267 chiude una violazione concreta di questa regola. `vlogin` produceva duplicati fisici identici della stessa tupla account/listino; `OrderStorefrontContext.VerifyAccount`, introdotto dal commit `7c6c63863275faa5a7ae389a0d719a6448c3fb49`, interpretava la seconda riga come ambiguita e falliva chiuso. Il `Catch` nel submit carrello intercettava poi l'errore senza feedback, trasformando il fallimento in un `HTTP 200` silenzioso. La query usa ora `DISTINCT` sulla tupla logica, ma continua a respingere tuple realmente differenti; ogni eccezione o precondizione non soddisfatta produce un esito accessibile e sanitizzato, ripristina pulsante/busy state e termina il ramo.

Contratto terminale completo del POST finale: successo e replay dimostrabile usano `303` + confirmation GET; login scaduto conserva il carrello e va a `loginrequired`; stock o prezzo cambiato tornano al carrello con spiegazione commerciale; indirizzo, spedizione, pagamento, tipo documento, termini o validator mancanti restano in `HTTP 200` con errore vicino al problema e riepilogo accessibile; CSRF invalido restituisce `403`; RequestId/payload collision e claim non dimostrabili falliscono chiusi; l'errore tecnico mostra solo testo utente sanitizzato e logga fase/tipo senza dati sensibili. Nessun ramo puo rendere la stessa pagina senza ordine e senza messaggio. La matrice anti-regressione obbligatoria comprende 20 casi, inclusi doppio clic, replay, deadlock/timeout, eccezione annidata, errore e-mail post-commit e coerenza pagina/MiniCart/header.

Stato di rilascio: la PR #267 resta OPEN/DRAFT e non merge-safe finche il Product Owner non completa lo smoke conclusivo sul commit REV2 pubblicato. Il contratto e la copertura tecnica non equivalgono a tale approvazione.

Smoke autenticato REV5 del 2026-09-15 su `https://localhost:8443`: fixture `PF/PT10`, `ZAP80-A4`, `3343N`; carrello 3 righe prima/dopo; documenti web 4 prima/dopo; una riga idempotenza `COMPLETED` associata al documento di collaudo 261 prima/dopo; inventario pertinente invariato. Redirect stock, messaggio, evidenziazione, Refresh, Back/Forward, reinvio, GET mutativo `405` e CSRF invalido `403` verificati; nessun ordine, e-mail, pagamento o gateway. Account PROVA ed evidenze storiche preservati.
- Resolver promo condiviso: applicazione coerente su HOME/catalogo/PDP/add/carrello/ordine; chiave esatta `ArticoliId + TCId` con fallback articolo autorizzato; minimo netto valido, tie-break `OfferteDettaglioId`. Stato/date/listino/owner, prezzo positivo e migliorativo sono verificati server-side. `QntMinima + Multipli` ambiguo viene escluso fail-closed. "Nessuna promo" e distinto da errore tecnico: quest'ultimo non degrada silenziosamente al base durante una mutazione sensibile.
- Delta firmato e idempotente: `finale = esistente + delta` (`0+1=1`, `2+0=2`, `2+1=3`, `5-2=3`). La rimozione a zero segue il percorso previsto; finale negativo o input invalido e rifiutato. Quantita, netto, lordo, `OfferteDettaglioId` e free-shipping vengono calcolati con `Decimal` e scritti atomicamente nella stessa transazione, con lock owner-scoped, rollback, login merge/revalidation e controllo finale prima di ordine/`Carrello_Documento`.
- `Prodotto_Gratis` e il flag server-side di spedizione gratuita, non un omaggio. `pg` client e ignorato. Abilitazione, date e listino tokenizzato esatto sono rivalidati (`1` non matcha `11`); input malformato fallisce chiuso. Add, modifica quantita, merge, carrello e ordine condividono il contratto.
- Contratto HTTP: endpoint mutativi cart accettano POST; metodi diversi rispondono `405` con `Allow: POST` e terminano prima di parametri commerciali, idempotenza o transazione. POST senza CSRF resta `403`. CSRF session-bound, Origin/Referer e ReturnUrl locale sono obbligatori. GUID per intenzione/CTA, fingerprint owner/operazione/articolo/TCId/delta e stati pending/processing/completed/indeterminate coprono replay, collisioni, lease e risultato `303`; lunghezza massima 64, TTL 15 minuti.
- Persistenza/DB: gli indici obbligatori sono `IX_carrello_LoginId_ID (LoginId, id)` e `IX_carrello_SessionId_ID (SessionId, id)`; piani owner-scoped verificati senza full scan `ALL`. `Bin/System.Threading.Tasks.Extensions.dll` e dipendenza runtime di MySql.Data 8.0.33: assembly `4.2.0.1`, 25.984 byte, SHA-256 `4F81FFD0DC7204DB75AFC35EA4291769B07C440592F28894260EEA76626A23C6`; nessun binding redirect richiesto nel deployment verificato.
- Rendering promo anonimo: aritmetica `Decimal`, nessun parsing testuale/`SafeDbl`/`Double`; null e non numerici non producono badge, percentuale ammessa `1-99`. Fixture `21906`: q1 `5,00 / -17%`, multiplo 5 `4,00 / -33%`; q1/q5/q6/q10 risolvono rispettivamente `4,09@27003`, `3,28@27004`, `4,09@27003`, `3,28@27004`.
- Stato corrente dei debiti: remove/clear, mobile UX, target touch `44x44`, runtime recovery e `ORDER-DURABLE-IDEMPOTENCY-1A` sono chiusi A; la PR #254 e integrata. Restano audit monetario `DOUBLE`, `HOME-TTFB-PERFORMANCE-1A` e `MYSQL-CONNECTOR-DEPENDENCY-AUDIT-1A`; la persistenza del registro idempotente delle mutazioni carrello e E/differita ed e distinta dal carrello anonimo persistente ora integrato. Coupon/Groupon non e certificato e resta inattivo finche Germano non lo richiede; nessun percorso GET legacy va documentato come operativo.

### 2.3.3 Contratto batch carrello atomico

- `CART-BATCH-ATOMICITY-1A` e CHIUSO / A con PR #242, merge fast-forward a `df5436deae0bdc672dbed1c7965941a031bb3d49`, due commit runtime e zero merge commit. Il contratto copre catalogo, wishlist, bundle PDP, `aggiungi.aspx` e rettifica magazzino nei limiti del task.
- Le API single-item riusano la stessa API batch tipizzata. `CartStandardBatchMutationRequest` contiene `ArticleId As Integer`, `RequestedTCId As Integer` e `QuantityDelta As Decimal`; owner, listino, prezzi, IVA, promozioni, TC effettivi e spedizione gratuita sono risolti server-side e non accettati come autorita dal browser.
- Il motore limita a 96 sia le request raw sia le righe canoniche, normalizza i `Decimal` a massimo 8 decimali e nell'intervallo `-9999999.99999999` / `9999999.99999999`, aggrega con `Decimal.Add` e gestione overflow, deduplica per `ArticleId + RequestedTCId`, elimina i delta netti zero, canonicalizza il payload, converge i TC effettivi e ordina deterministicamente prima di acquisire lock o scrivere.
- Una sola connessione e una sola transazione `Serializable` racchiudono lock deterministici owner-scoped, risoluzione commerciale, pianificazione completa, DML e verifica finale delle righe. La validazione integrale precede il DML; il risultato e un commit unico oppure rollback totale, senza righe parziali.
- L'idempotenza lega intent, owner, operazione e payload canonico; collisioni e replay non possono completare l'intent prima del commit. Rollback e logging sono sicuri e non espongono segreti. Feedback UI, visite e completamento intent avvengono soltanto dopo commit riuscito.
- Limite noto: il registro idempotente delle mutazioni corrente e basato su `Session`/`InProc`; non e certificato attraverso recycle, web farm o piu nodi. La verifica e la possibile persistenza appartengono a `CART-IDEMPOTENCY-PERSISTENCE-AUDIT-1A`, distinto dalla durata delle righe del carrello anonimo. Resta inoltre da allineare in futuro il limite `Decimal` interno con il limite HTTP.
- Al checkpoint del batch il successivo debito era `CART-REMOVE-TRANSACTION-HARDENING-1A`; il task e ora chiuso A e il contratto corrente e descritto nelle sezioni PR #247 e PR #252.
- Smoke reale A: login PROVA; merge carrello anonimo/account; batch catalogo e wishlist validi e invalidi con rollback; wishlist vuota/una/due righe; desktop, `390px`, `360px`; matrice articolo `21906` (`1=4,09@27003`, `5=3,28@27004`, `6=4,09@27003`, `10=3,28@27004`); logout/login, conservazione carrello e accesso checkout senza ordine, email, pagamento o gateway. Fixture ripristinate, nessun HTTP 500, perdita o duplicazione. Non e certificato l'isolamento tra due account autenticati per disponibilita di un solo account test.

### 2.3.4 Contratto retry transazioni carrello

- `CART-DEADLOCK-RETRY-1A` e CHIUSO / A con PR #245: base `ef3bce60af997b35a2779f43a102c2df5c4ae7c7`, commit/stable `d773408588c4fc91472a4b71ef9d3980e1c93072`, merge fast-forward only, un commit integrato e zero merge commit.
- `CartTransactionRetryPolicy` applica al massimo tre tentativi complessivi entro 20 secondi e configura `SET SESSION innodb_lock_wait_timeout = 5`. Ogni tentativo apre una nuova `MySqlConnection` e una nuova transazione e rilegge integralmente owner, quantita, prezzi, IVA, promozioni e spedizione gratuita. Il backoff e limitato e usa jitter crittografico; una boundary retry annidata fallisce immediatamente.
- La whitelist comprende soltanto MySQL `1213` e `1205`. Il `1205` e retryable esclusivamente dopo rollback esplicito riuscito; `0`, `1062`, `2006`, `2013`, validazioni, errori resolver ed errori generici non sono retryable. Un errore non classificato dopo l'inizio del commit produce stato `Indeterminate` e fail-closed, senza presumere che il commit sia fallito.
- I percorsi inclusi sono add/batch standard, set quantita, aggiornamento quantita, merge anonimo/account e rivalidazione standalone. Sono esclusi ordine e `Carrello_Documento`, transazioni ambient, pagamento/gateway, e-mail/pixel, rimozione singola, svuotamento e coupon legacy; non esistono commit intermedi aggiunti dal retry.
- Il registro idempotente `Session`/`InProc` distingue `processing`, `completed` e `indeterminate`: il replay `completed` restituisce l'esito senza DML, il replay `indeterminate` fallisce chiuso e una collisione tra request ID e payload viene respinta. La persistenza oltre recycle, web farm o piu nodi non e certificata e resta nel separato `CART-IDEMPOTENCY-PERSISTENCE-AUDIT-1A`.
- Il merge anonimo/account blocca prima l'owner account e poi la sessione anonima tramite query separate, owner-scoped, `ORDER BY ID FOR UPDATE`, rispettivamente sugli indici `IX_carrello_LoginId_ID` e `IX_carrello_SessionId_ID`. Lock, letture, DML e verifica usano la stessa connessione e transazione.
- Il logging registra correlation, operazione normalizzata, tentativo, codice MySQL, fase, esito rollback, decisione e durata, senza password, token, session ID o altri dati sensibili.
- Evidenze: precompile .NET Framework 4.8; fault harness 45 asserzioni; lock timeout reale con retry e delta committato una sola volta; smoke autenticato 43 controlli con matrice `21906` invariata, concorrenza e checkout senza documento; fixture ripristinate; smoke post-merge 18/18 sulle viewport `1365x900`, `390x844` e `360x800`; nessun HTTP 500; diff check e secret scan puliti.
- Confini aperti al checkpoint retry: remove, persistenza del registro idempotente delle mutazioni cart, audit ordine/inventario e promo ambigua. Lo stato corrente prevalente chiude remove, audit ordine/inventario e `ORDER-DURABLE-IDEMPOTENCY-1A` sul piano tecnico; mantiene `CART-IDEMPOTENCY-PERSISTENCE-AUDIT-1A` E/differito e separato dal carrello anonimo persistente ora integrato, oltre alla promo ambigua. Il recesso digitale resta differito dal Product Owner.

Riconciliazione storica PDP: eventuali record precedenti che riportano `PDP-BUY-CTA-ACQUISTA-1A` tra i backlog descrivono lo stato al momento della chiusura catalogo/HOME e sono superati dalla chiusura PDP a HEAD `3b0b2ac97564c497abd26d224e5e945834a2ec26`; resta fermo che la pagina `articolo.aspx` non e completa.

Riconciliazione storica quantita PDP: eventuali record precedenti che riportano la quantita gia in carrello su `articolo.aspx` come backlog descrivono lo stato di allora e sono superati da `STOREFRONT-CART-STATE-PERSISTENCE-1A`. `ARTICOLO-CART-QTY-IN-PDP-AUDIT-1/1A` non sono piu task futuri autonomi; la pagina PDP resta comunque non completa.

### 2.4 Catalog parity: audit, stato URL/paging e toolbar

- `CATALOG-ONSUS-PARITY-AUDIT-1` e COMPLETATO / READ-ONLY con esito operativo E: audit riuscito e senza modifiche file, ma con P0 che hanno imposto di sospendere la parity solo visuale. P0 individuati: contaminazione Session di `st/ct/q`, paging non deterministico e immagini prodotto 404.
- `CATALOG-ONSUS-PARITY-1A` e CHIUSO / A, branch `task/catalog-onsus-parity-1a`, commit `1acbba90a4e9973da695ec08a80840fd113a90fa` (`fix: stabilize catalog request state and paging`), solo `articoli.aspx.vb`. QueryString e source of truth; Session e mirror della request corrente. `st`, `ct`, `q`, `pg` non ereditano piu valori stale.
- Paging `1A`: `pg` assente/invalido equivale a 1, `pg=N` positivo seleziona N e la pagina non viene recuperata da Session. Il guard `catalogPagerSettingsApplying` impedisce a `PagePropertiesChanging`, generato dal cambio programmatico di `DataPager.PageSize`, di azzerare l'indice. Page-size whitelist `12/24/48/96`, legacy `15 -> 12`, `Drop_Righe` e `DataPager.PageSize` coerenti, cambio size con reset a pagina 1.
- QA `1A`: `q=hp` non eredita `st/ct`; request senza `q` non eredita vecchie ricerche; `st/ct` e `q+st` espliciti validi; `pg=2` resta pagina 2 con prodotti differenti; refresh/back/forward, filtri e sort coerenti. Codex A, smoke Germano A, HTTP 200, build/precompile A, nessun DB/schema/SP.
- `CATALOG-ONSUS-PARITY-1B-TOOLBAR-CONTROLS` e CHIUSO / A, branch `task/catalog-onsus-parity-1b-toolbar-controls`, commit/stable `9903687f89f99073d29cc0598746e17511f7e546` (`fix: align catalog toolbar with Onsus controls`), merge fast-forward. Manifest: `articoli.aspx`, `articoli.aspx.vb`, `catalog-ui.css`, `catalog-product-flow.js`; added/deleted 0; cache-buster `20260829-onsus-toolbar1b`.
- Toolbar derivata dal markup reale `shop-default.html`: `.tf-shop-control`, `.tf-control-view`, `.tf-control-layout`, `.tf-control-sort`, `.tf-sort`. Quattro controlli `icon-menu-dots`, `icon-dot-line`, `icon-list-1`, `icon-list-2` selezionano `tabgrid-1`, `tabgrid-2`, `tablist-1`, `tablist-2`; default `tabgrid-1`.
- Guardrail ONSUS: usare `.ks-view-layout-switch`, non `.tf-view-layout-switch`, per evitare il reset distruttivo delle classi card nel `main.js` originale. Il layout switch KeepStore cambia solo classi presentation e preserva classi server/cart-state. `sessionStorage["KeepStore:CatalogLayout"]` salva soltanto una delle quattro preferenze grafiche, mai dati carrello, quantita, prezzi, filtri business o autenticazione.
- Quantita, `+/-`, multiselect, unica CTA `Acquista`, `icon-cart-2`, `Nel carrello`, `ks-card-in-cart`, quick actions, page-size, sort e pagination restano disponibili in tutte le viste. `tabgrid-2` conserva intenzionalmente i controlli ecommerce KeepStore.
- Mostra resta server-side con `12/24/48/96`; nessun `50` demo. Ordina conserva `Consigliati`, `P_basso`, `P_alto`, `P_offerta`, `P_disponibilita`, `P_recenti`, `P_popolarita`, `P_codice`, `P_descrizione`. Result range usa il conteggio lifecycle esistente, senza query extra, e output-encoda `q` (`1-12 di 539...`, `13-24 di 539...`).
- QA toolbar: desktop `1365x900`, tablet `820x900`, mobile `390x844` A; Filtri responsive, quattro viste, touch/wrap e assenza overflow verificati. Smoke Germano A.
- `CATALOG-ONSUS-PARITY-1C-IMAGE-PATH-404` e CHIUSO / A, branch `task/catalog-onsus-parity-1c-image-path-404`, commit `817966edc417c907a79a20f22f9cf6f84d4a17f6` (`fix: centralize product image resolution`) e polish `9a6e5b1babc836adb33cd43f930a112cd6e77103` (`fix: polish missing product image placeholder`), merge fast-forward `--ff-only`, smoke Germano A. I tre P0 dell'audit sono quindi chiusi: stato request e paging da `1A`, immagini prodotto 404 da `1C`.
- Source of truth product-image: `ThemeManager.ProductImageUrl()`, `ProductThumbnailImageUrl()` e `PlaceholderProductImageUrl()`, con directory canonica `/Public/assets/images/articoli/`. URL HTTP/HTTPS/data sono preservati; valori locali sono ridotti in sicurezza al filename finale, path traversal respinto, verifica `File.Exists` per-file e filename URL-escaped. File assente -> placeholder; thumbnail `_filename` solo se esiste, altrimenti full reale, poi placeholder. Non reintrodurre `Public/foto`, `Public/Foto`, `Public/Images` o `/Public/images/nofoto.gif` per product-image.
- Le superfici runtime rilevanti convergono sul resolver centrale: catalogo, HOME, PDP, suggest, home feed, carrello, MiniCart, wishlist, documenti, vetrina, search legacy, `articolix` ed export/feed. Nel carrello sono rimossi `normalizeCartImage()` e il fallback `img.onerror`: il server deve rendere thumbnail, full o placeholder corretti.
- Placeholder canonico `/Public/assets/images/img/placeholder.svg`: SVG `800x800`, vettoriale/responsive, neutro, icona immagine, accento `#D80027`, testo `Immagine non disponibile`, Arial, accessibile e senza script/riferimenti remoti. Se il file non e disponibile nel deployment, un piccolo `data:image/svg+xml,...` e il last-resort. Directory Settori separata: `/Public/assets/images/settori/`; il resolver prodotto non deve inglobarla. Le directory asset non tracciate non vanno aggiunte automaticamente.
- QA/manifest `1C`: q=hp image 404 pari a 0; HOME/catalogo/catalogo pg=2/PDP/carrello/placeholder HTTP 200; build .NET Framework 4.8, diff check e secret scan A; smoke Germano A. Commit principale: 23 modificati, 0 aggiunti/eliminati; polish su `ThemeManager.vb` + `placeholder.svg`; cumulativo 24 file unici modificati, 0 aggiunti/eliminati. `articolix.aspx` HTTP 500 per binding legacy `TCid` resta finding separato e non e risolto dal task immagini.
- Gap P1/P2 ancora aperti: Marche oltre 7/load-more, tassonomie/Settori/Categorie dove ancora limitati, active filters server/JS legacy, reset mobile `st/ct`, Price, Deals, Condition/Ricondizionato, Reviews solo con sorgente reale, N+1 promo/performance, Compare empty-state e altri componenti commerciali ONSUS. Pager, posizione Recently Viewed, quattro viste mobile, compact grid e containment recent sono chiusi e non vanno riproposti come gap. `articoli.aspx` non e completa.

### 2.5 Storefront mobile/cart/catalog block 2

Consolidamento Git storico del blocco: base `300b97a7a8873d3cd0cb750be2e949523a8ebaa0`, stable finale del blocco `b31f8177e09cffcd5e9193e1e26eb3bbec4f8e6b`, merge fast-forward only con ahead/behind `0 / 7`. Catena runtime lineare:

1. `3cdea2709712d133cfa82adb717ea9df69d0ed88` - `fix: add storefront cart feedback and awareness`.
2. `c747b1ca2baa2a353251e1204b9b6775a44b5c01` - `fix: restore catalog mobile view layouts`.
3. `55709258786405c9f75057f171d65742cf395ffc` - `fix: align catalog cards with cart awareness`.
4. `bcb1cf5e048d5641119f7d829936a423d33ec2c7` - `fix: remove catalog cart state side accent`.
5. `1e5c4070db5da39dfee26b7fa55362909dcae292` - `fix: stabilize storefront product card geometry`.
6. `925244d17a87add4098266b273e8a45b2428c2c4` - `fix: stabilize catalog recent cards on mobile`.
7. `b31f8177e09cffcd5e9193e1e26eb3bbec4f8e6b` - `fix: refine catalog structure and compact view`.

Contratto cart feedback/awareness:

- L'add-to-cart normale non forza sempre il redirect a `carrello.aspx`; il ritorno usa un URL shopping locale validato e puo preservare querystring, filtri e `pg`.
- Il feedback success e one-shot dopo aggiunta reale; il refresh non ripete la toast. Lo stato persistente `Nel carrello attivo: N pz.` e derivato dallo snapshot server-side `CartStateSnapshotProvider`.
- `window.KeepStoreCartState` e uno snapshot client per decorazione UI, non una source of truth; nessun `localStorage` governa il carrello. Quantita e stato vengono dal server.
- Il green state leggero resta; la barra verticale verde laterale e stata rimossa e il badge non deve coprire la fotografia. La semantica delta PDP resta `2 -> 2 = 2`, `2 -> 3 = 3`, `2 -> 5 = 5`.
- Side cart/offcanvas non e implementato da questo blocco e resta modulo separato.

Contratto viste e compact grid:

- Layout supportati anche mobile: `tabgrid-1`, `tabgrid-2`, `tablist-1`, `tablist-2`. `sessionStorage["KeepStore:CatalogLayout"]` memorizza esclusivamente la preferenza presentazionale whitelist.
- Guardrail: usare `.ks-view-layout-switch`, mai `.tf-view-layout-switch`, per non attivare il reset distruttivo del `main.js` ONSUS. Tutte le viste devono conservare disponibilita, cart-awareness, quantita, multiselect e CTA `Acquista`.
- `tabgrid-2` e una compact grid reale: due colonne mobile dove appropriato e cinque colonne a `1365px`. Prezzo, disponibilita, cart-awareness, quantita, multiselect e `Acquista` restano obbligatori; solo metadata secondari possono essere ridotti.
- Fotografia compact, relation e bundle: fondo bianco, `border: 0`, `object-fit: contain`, `object-position: center`, breathing space minimo e nessun gray panel esterno. Restano invariati `ThemeManager`, `/Public/assets/images/articoli/`, `/Public/assets/images/img/placeholder.svg` e `/Public/assets/images/settori/`.

Contratto geometria e contenimento:

- Card equal-height dove necessario con layout flex; purchase row ancorata naturalmente al fondo. Vietato introdurre fixed height per compensare cart-awareness.
- Cart-awareness non deve spostare le righe acquisto. Titoli e metadata restano dentro la card; `product-tag` mobile usa containment/ellipsis.
- Recently Viewed dinamico del catalogo ha contratto flex dedicato e CTA bottom-aligned. Nessun horizontal overflow e stato rilevato nei viewport QA del blocco.
- Card `articoli.aspx` e Recently Viewed catalogo: titolo massimo presentazionale di tre righe. La rimozione di `CompactText(Descrizione1, 72)` lascia il testo completo nel DOM; il limite e CSS. `.product-info-name` PDP principale resta completo e non clampato. Il contratto globale categoria 2 righe/titolo 3 righe delle product card HOME/catalogo/PDP/recenti e stato chiuso dal successivo `HOTFIX-CARD-LAYOUT-1A`.

Contratto pager e struttura pagina:

- Source of truth paging: querystring `pg` + `DataPager`. Il DataPager resta motore server-side, ma la UI visibile e `«`, `Precedente`, `Pagina [N] di [TOT]`, `Prossimo`, `»`.
- `BuildCatalogPageUrl()` preserva lo stato catalogo legittimo. Pager visibile solo con `totalPages > 1`; First/Previous/Next/Last sono accessibili e disabled correttamente. QA: `1/45`, `2/45`, `23/45`, `45/45`.
- Ordine DOM/logico finale di `articoli.aspx`: `gridLayout`, `ksMultiFooter`, `ksPagerWrap`, `ksRecentlyViewedBlock`. I Visti di recente seguono prodotti, acquisto multiplo e pager.

QA e stato roadmap:

- Smoke Germano espliciti A: `STOREFRONT-CART-FEEDBACK-AND-AWARENESS-1A`, `CATALOG-MOBILE-FOUR-VIEWS-1A`, `CATALOG-CART-AWARENESS-CARD-ALIGNMENT-1A`, `CATALOG-MOBILE-RECENT-CARD-TAG-CONTAINMENT-1A`, `CATALOG-STRUCTURE-PAGER-COMPACT-GRID-1A`. I polish intermedi sono incorporati nella stable senza attribuire loro smoke A non ricevuti.
- Browser runtime WebForms reale riusabile: `https://localhost:8443`. Viewport verificati: `360x800`, `390x844`, `430x932`, `768x1024`, `1365x900`, piu sanity `1920x1080`. Per task UI significativi A visuale richiede browser reale; senza browser dichiarare B visuale. Nessuna dipendenza Playwright/browser va aggiunta al repository.
- `STOREFRONT-AVAILABILITY-PRESENTATION-1A` e integrato in `frontend-rebuild` con fast-forward al merge point `b78cbedab9cd21806cd57d7efb0d91e8c0a8d0f3`. L'architettura finale e descritta in `5.2.2`; `CATALOG-ASYNC-CART-1A`, `LOGIN-RETURN-CONTEXT-1A` e `LOGIN-ACCESS-AUDIT-1A` sono poi chiusi. La roadmap corrente e nella sezione `2.3.1`.
- Roadmap successiva separata: `SIDE-CART-OFFCANVAS-ONSUS-AUDIT-1`, mobile responsive account/auth/documenti, catalog parity P1/P2, payments/checkout/e-mail, search/navigation e infine SEO/AI/Gemini.

### 2.6 Contratto card globale, mobile-first e continuita operativa

`HOTFIX-CARD-LAYOUT-1A` e CHIUSO / A. Branch runtime `task/storefront-card-layout-regression-1a`, base `ab86e01220ac219fdb82c41ab240d96994d83550`, commit/stable `982cc83bcbcbb913dd1e320ece456957801f8121`, merge fast-forward only senza merge commit, `SMOKE UTENTE HOTFIX-CARD-LAYOUT-1A: A`. `main` resta `976e99f17cabc8a5c6a8715463444edfeaadcd91`.

Manifest runtime: 10 file modificati, 141 inserimenti, 67 rimozioni, added/deleted 0: `Default.aspx`, `Default.aspx.vb`, `Page.master`, `Public/assets/keepstore/css/theme-overrides.css`, `Public/assets/keepstore/js/keepstore-recently-viewed.js`, `Public/ui/controls/ProductCard.ascx`, `Public/ui/controls/ProductCard.ascx.vb`, `articoli.aspx`, `articoli.aspx.vb`, `articolo.aspx`.

Contratto tecnico product card:

- Classi semantiche condivise `.ks-card-category` e `.ks-card-title`, applicate soltanto alle product card. Dal 2026-11-19 (`UX-COMPACT-SPACING-SITEWIDE-1A`) la categoria occupa **una** riga con puntini e il titolo conserva tre righe riservate; contratti geometrici in `Tools/Test-CardCompactSpacing.ps1`.
- Categoria sopra il titolo, massimo e spazio riservato per 2 righe; titolo massimo e spazio riservato per 3 righe. La geometria usa `2lh` e `3lh`, quindi segue il line-height reale delle varianti HOME/catalogo/PDP.
- Testo completo nel DOM; vietati `CompactText`/`Substring` sui contenuti categoria/titolo card. Categoria assente = area vuota, senza fallback inventato.
- Coperti rendering server, snapshot server-generated e fallback JavaScript, HOME Grid/Deal/Row/Big/Recent, quattro viste catalogo/ProductCard/Recent e PDP frequent/similar/related/recent.
- Causa blank catalogo: sidebar facet `4644.1px` nel flusso flex; ora contenuta su desktop nel viewport a circa `868px`, sticky con scroll interno e facet accessibili. `scrollHeight` `5616 -> 4073px`, gap Recent/footer `1631.4 -> 0px`.
- Causa METEOR: slide/card Recent non estese con altezze `565.8`, `513.8`, `491.8px`; dopo il fix circa `589.1px` uniformi a viewport 1365.
- QA reale desktop/mobile ai viewport `1920`, `1365`, `768`, `430`, `390`, `360px`. La chiusura certifica questo hotfix, non la completezza di catalogo o PDP.

Contratto operativo stabile, con dettaglio canonico nel Masterplan:

- Il root `AGENTS.md` e la fonte canonica del metodo. Prima dei prompt importanti ChatGPT verifica Git/codice reale e legge checkpoint, sezioni, contratti e file pertinenti; la lettura integrale e riservata ad audit ampi e riconciliazioni trasversali. Gerarchia: richiesta approvata da Germano; stato tecnico reale; `AGENTS.md`; checkpoint Masterplan; System Blueprint; AI Blueprint solo per search/AI; handoff e memoria non autoritativi.
- Working copy canonica e sincronizzazione post-merge seguono `2.1.2`; branch runtime/docs pushato su origin prima del report, solo fast-forward, niente reset/rebase/force non autorizzati e nessuna modifica a `main`.
- Mobile-first e parity funzionale touch seguono `2.6.1`; nessun A visuale senza browser mobile pertinente e smoke Germano quando previsto.
- Codex esegue tutti i test e smoke tecnici/browser automatizzabili; Germano solo conferme umane realmente necessarie e non automatizzabili, mai Git/GitHub. Codex apre/aggiorna la PR; dopo A ChatGPT e autorizzazione Germano esegue merge FF-only e verifiche post-merge.
- Un solo task attivo; prompt one-shot con HEAD, manifest, divieti, verifiche e output espliciti. Solo A/B/E secondo le definizioni canoniche di `AGENTS.md`; un blocker individuato prima di una modifica pericolosa e normalmente B.
- Preservare fuori staging `Public/assets/images/articoli/`, `Public/assets/images/marche/`, `Public/assets/images/settori/` e `Public/assets/images/vettori/`, salvo asset nominativamente autorizzati.

### 2.6.1 Contratto MOBILE-EXCELLENCE

Smartphone e tablet sono superfici ecommerce primarie: non sono versioni ridotte del desktop. Progettazione e QA procedono `360px` -> `390px` -> tablet -> desktop, puntando a parita funzionale e qualita UX almeno pari per i compiti pertinenti di consultazione e acquisto. Differenze tra viewport sono ammesse se intenzionali e non nascondono capacita essenziali; responsive non significa soltanto assenza di rotture del layout.

- Navigazione, ricerca, catalogo, filtri, PDP, varianti, wishlist/compare quando pertinenti, carrello, login/account, checkout e funzioni commerciali devono essere utilizzabili con touch. Nessuna funzione ecommerce essenziale dipende da desktop o solo hover.
- Il QA controlla touch target, leggibilita, ordine visuale, densita, layout responsive, offcanvas/menu, scrolling, modali, immagini, CTA, form/input, assenza di overflow orizzontale e di contenuto essenziale nascosto.
- ONSUS guida UI/UX anche sul responsive, non dati, tassonomia o funzioni: un pattern incompatibile con le capacita reali KeepStore va adattato. Un task UI/UX non dichiara certificazione visuale mobile senza browser pertinente; gli esiti non verificati restano espliciti, senza promessa di perfezione assoluta.

### 2.7 Contratto catalog cart asincrono e CTA compatte

`CATALOG-ASYNC-CART-1A` e CHIUSO / A. Branch `task/catalog-async-cart-1a`, base `588bde58a328df8ee7a430652b2397a77bdb726c`, commit iniziale `e92139f4e81e5619b632c14d8808ef76ffe55375`, revisione finale/merge point `b80f8d4683bbb9bb6ec8a7a486a79048bfae094f`; merge fast-forward senza merge commit. Smoke: `SMOKE UTENTE CATALOG-ASYNC-CART-1A REV1: A`.

- Il catalogo usa una POST same-origin scoped a `#ksCatalogPage` verso `catalog_cart_async.aspx`, riusando la business logic reale di `aggiungi.aspx`. Il contratto include CSRF di sessione, validazione parametri, request-id idempotente e JSON senza dettagli sensibili.
- Un add aggiorna quantita, card, header desktop/mobile e MiniCart senza reload, redirect o cambio URL; querystring, filtri, ordinamento, vista e scroll restano invariati. Doppio click = una POST/una aggiunta; anonimo e autenticato verificati; multiselect e fallback senza `fetch` preservati.
- Revisione ReturnUrl in `b80f8d...`: nel MiniCart `Continua lo shopping` chiude l'offcanvas; `Vai al carrello` passa un ReturnUrl relativo e salva lo scroll. Il carrello usa priorita `ReturnUrl -> referrer -> sessione -> /articoli.aspx`; i postback non sovrascrivono la provenienza. `StorefrontReturnUrlPolicy` rifiuta URL esterni, protocol-relative, tecnici, circolari, traversal e schemi pericolosi. Lo scroll si consuma solo sulla destinazione esatta; verificati catalogo con `q`, filtri/pagina/vista, PDP e pagina informativa.

`HOME-ASYNC-CART-1A` estende lo stesso contratto alla sola radice HOME. La CTA risolve il contenitore configurato piu vicino, mai un'abilitazione indiscriminata sul `body`; `#ksCatalogPage` resta invariato. Endpoint, CSRF di sessione, RequestId, idempotenza, mutazione server-side, JSON MiniCart e cart-state sono riusati senza duplicazione. Il form `ksNativeCartForm` resta fallback nativo; lo smoke browser reale anonimo/autenticato sui quattro viewport e stato certificato dal Product Owner e PR #258 e integrata a `b87ad17a5dd346d07f9e53c0697bb562c5cb4a93`.

`STOREFRONT-CARD-BUY-CTA-STABILITY-1A` e CHIUSO / A. Branch `task/storefront-card-buy-cta-stability-1a`, base `b80f8d4683bbb9bb6ec8a7a486a79048bfae094f`, commit/merge point `58f4ee43c363d629b3124fc0fb1a10beaeeef48a`; merge fast-forward senza merge commit. Smoke: `SMOKE UTENTE STOREFRONT-CARD-BUY-CTA-STABILITY-1A: A`.

- Causa corretta: testo inline espandibile e flex wrapping alteravano dimensione e posizione durante hover/focus/click. Il contratto vigente usa `.ks-compact-buy-cta`: box fisso `44x44px` in normal, hover, focus, active, busy e disabled; icona centrata, tooltip desktop fuori flusso, etichetta accessibile, spinner busy interno e nessun layout shift. Nessuna funzione essenziale e hover-only.
- La purchase row usa una container query sulla larghezza reale della card: una riga quando larga; due righe quando stretta con quantita e CTA affiancate; CTA mai isolata sulla terza riga. Copertura sulle quattro viste catalogo e tutti i renderer HOME. PDP, Recent, multiselect e CTA full-width restano invariati perche gia stabili; nessun JavaScript e stato modificato dal hotfix.
- Le sezioni storiche `CATALOG-BUY-CTA-ACQUISTA-*` e `HOME-BUY-CTA-ACQUISTA-*` restano valide come cronologia, ma il precedente testo espandibile su hover/focus e superato: per le CTA compatte il solo contratto corrente e box fisso con tooltip esterno.
- Roadmap storica: `LOGIN-RETURN-CONTEXT-1A` era il successivo audit/implementation del flusso login; e stato chiuso / A, insieme a `LOGIN-ACCESS-AUDIT-1A`. L'ordine vigente e definito in `2.3.1`; il prossimo candidato dopo il retirement promo e `STOREFRONT-OFFERS-PROMO-UX-1A`. Catalogo e PDP non sono dichiarati completi.

## 3. Indice

- [1. Frontespizio tecnico](#1-frontespizio-tecnico)
- [2. Regole di manutenzione del blueprint](#2-regole-di-manutenzione-del-blueprint)
- [3. Indice](#3-indice)
- [4. Executive summary tecnico](#4-executive-summary-tecnico)
- [5. Architettura generale](#5-architettura-generale)
- [6. Struttura cartelle](#6-struttura-cartelle)
- [7. Mappa pagine ASPX](#7-mappa-pagine-aspx)
- [8. Componenti, controlli e moduli](#8-componenti-controlli-e-moduli)
- [9. Flussi logici principali](#9-flussi-logici-principali)
- [10. Database e tabelle](#10-database-e-tabelle)
- [11. Database fisici, backup e ruolo multi-azienda](#11-database-fisici-backup-e-ruolo-multi-azienda)
- [12. Funzionalita ecommerce](#12-funzionalita-ecommerce)
- [13. Area account - stato consolidato](#13-area-account---stato-consolidato)
- [14. Login, registrazione e recupero password - audit LOGIN-REGISTER-1A](#14-login-registrazione-e-recupero-password---audit-login-register-1a)
- [15. Sistema email transazionali](#15-sistema-email-transazionali)
- [16. Registro modifiche tecniche](#16-registro-modifiche-tecniche)
- [17. Debito tecnico e backlog architetturale](#17-debito-tecnico-e-backlog-architetturale)
- [18. Sezione brochure sintetica](#18-sezione-brochure-sintetica)
- [19. Glossario](#19-glossario)
- [20. Regole per aggiornamenti futuri](#20-regole-per-aggiornamenti-futuri)

## 4. Executive summary tecnico

KeepStore 3.0 e una piattaforma ecommerce ASP.NET WebForms / VB.NET con database MySQL, integrata con logiche gestionali KeepStore e con template grafico ONSUS come riferimento per il refactoring UI moderno.

L'obiettivo ecommerce comprende catalogo prodotti, ricerca, schede prodotto, carrello, checkout, documenti/ordini, area cliente, wishlist, coupon, email/notifiche e integrazioni di pagamento. La base tecnologica e legacy ma in progressiva stabilizzazione tramite micro-task controllati su branch `frontend-rebuild`.

Lo stato generale del refactoring e avanzato soprattutto sull'area account:

- dashboard account stabilizzata;
- profilo account stabilizzato;
- indirizzi account portati a vista read-only ONSUS;
- wishlist stabilizzata;
- documenti/ordini stabilizzati con AccountSidebar globale e selector documenti dinamico;
- cambio password consolidato su `password.aspx`;
- `cambiapassword.aspx` ridotto a redirect legacy controllato.

La sicurezza password e stata consolidata nel flow account e LOGIN-REGISTER-SECURITY-1 ha ridotto i rischi immediati su login e registrazione senza schema change. Il reset password tokenizzato fase 1 e operativo in modalita legacy-compatible: email + Codice fiscale oppure Partita IVA, token monouso con `TokenHash`, scadenza 30 minuti, PRG su `remind.aspx`, UX `sent=1` chiara e redirect post-login sanificato. Hash/migrazione password e modernizzazione auth completa restano task separati.

## 5. Architettura generale

### 5.1 Tecnologia backend

- ASP.NET WebForms.
- Code-behind VB.NET.
- Controlli server WebForms, `SqlDataSource`, eventi server e master page.
- Librerie runtime in `Bin`, incluse dipendenze MySQL e componenti legacy.

### 5.2 Frontend/template

- Template ONSUS come riferimento visuale e UX per i refactor.
- Asset KeepStore in `Public/assets`.
- Controlli UI condivisi in `Public/ui/controls`.
- Alcune pagine legacy mantengono markup tabellare e script inline.
- KeepStore UI Typography Standard - ONSUS aligned: la foundation runtime deterministica approvata e `Arial, sans-serif`; ONSUS resta fonte della scala, non della disponibilita del font. Conservare body di riferimento `15/24`, titolo prodotto `22/600/25`, prezzo principale `30/500/36`, `price-text` `20/500/22`, `body-md-2` `14/22`, `body-text-3` `14/20`, caption/metadata `12-14px` e CTA `15/600/24`, con scale dedicate per quantita e HOME responsive. Colori fonte ONSUS: testo `#333e48`, muted `#73787d`, primary `#ff3d3d`, secondary/link `#004ec3`, border/panel `#ebebeb`/`#f5f5f5`.
- `GLOBAL-TYPOGRAPHY-ONSUS-AUDIT-1` e CHIUSO / A, read-only e senza file modificati. Il controllo ha coperto HOME, catalogo, PDP, carrello, `Page.master`, SiteHeader, SiteFooter, MiniCart, Quick View, Compare e Breadcrumb su desktop `1365x900` e mobile `390x844`, misurando computed style e font effettivo. `styles.css` dichiara `"Inter", serif`, ma `font.css` definisce soltanto MADE Outer e UTM Banque; CDP `CSS.getPlatformFontsForNode` ha confermato Times New Roman dove mancava un fallback sans-serif. Il carrello dichiara `"Inter", Arial, sans-serif` e risolve realmente Arial. La regola legacy `font-size: 1rem !important` in `keepstore.css`, proveniente dal blocco Coupon.master, contribuisce al body runtime 16px ed e rimasta invariata.
- `GLOBAL-TYPOGRAPHY-ONSUS-1A` e CHIUSO / A sul branch `task/global-typography-onsus-1a`, commit `d0f5f500f75da70aaf0c4a961762cf35f3db51ac` (`fix: establish Arial typography foundation`). I soli file runtime modificati sono `Page.master` e `Public/assets/keepstore/css/theme-overrides.css`: `:root { --ks-font-ui: Arial, sans-serif; }`, applicazione a body, button, input, select, textarea e `h1`-`h6`, nessun selettore universale, icon font/Icomoon preservati e cache-buster `?v=20260829-typography1a`.
- `1A` non modifica font-size, weight, line-height, letter-spacing, spacing o layout. `carrello.aspx` resta riferimento visuale di leggibilita, non autorizza l'uniformazione a `16px`; la gerarchia ONSUS rimane vincolante. QA Codex: `Default.aspx`, `articoli.aspx?q=hp`, `articolo.aspx?id=12384&TCid=-1` e `carrello.aspx` HTTP 200, precompile/diff/secret scan OK, desktop e mobile verificati; HOME root, PDP root, catalog root e carrello risolvono Arial, mentre la card catalogo resta Times per override esplicito. Smoke Germano A su HOME e PDP tramite screenshot desktop/mobile.
- Foundation definitiva: usare `Arial, sans-serif`, non `"Inter", Arial, sans-serif`. Inter non e incluso nel repository e la preferenza per un Inter installato sul device renderebbe il rendering non deterministico. Un eventuale asset locale Inter richiede task separato con pesi, `font-display`, CSP e approvazione Germano.
- `GLOBAL-TYPOGRAPHY-ONSUS-1B` e CHIUSO / A sul branch `task/global-typography-onsus-1b`, commit `efae083a3d2dece257290d3c3b5d6bde39d6af32` (`fix: normalize storefront typography families`) e `df98e70ced14a6f635d7819fadebe22d09f103ee` (`fix: prevent home product title clipping`), merge fast-forward `--ff-only` e smoke Germano A desktop/mobile.
- Il layer KeepStore finale `theme-overrides.css`, senza riscrivere `styles.css`, normalizza a `var(--ks-font-ui)` le famiglie testuali residue pertinenti: CTA HOME; MegaMenu settore/categoria/tipologia/empty; `.font-main`; `.font-2`; `.box-sale-wrap p`; `.ft-heading`; `.sib-form`; card prodotto, CTA `Acquista` e quantita in-carrello del catalogo. HOME, catalogo, PDP, header/MegaMenu, footer e carrello risultano Arial; nessun Times New Roman o Poppins accidentale sulle superfici storefront visibili testate; Icomoon preservato.
- Nessuna scala ONSUS e stata uniformata: font-size, font-weight, letter-spacing, spacing, breakpoint e struttura/layout restano invariati. Arial Black osservabile come platform font su un titolo `800` non modifica la family CSS `Arial, sans-serif`.
- Polish title clipping HOME: `body.ks-page-home .ks-home-main .name-product` usa `line-height: 20px` e `min-height: 40px`, preservando `14px` desktop, `12px` mobile, weight, uppercase, colore, `-webkit-line-clamp: 2`, overflow e massimo due righe. Verificate 8 card `In Evidenza` e 8 `Best Seller` su desktop `1365x900` e mobile `390x844`, senza clipping o terza linea parziale e senza variazioni a prezzi/CTA/allineamento. `Occasione Imperdibile` non aveva product card reale nella fixture e non e stata modificata.
- `GLOBAL-TYPOGRAPHY-ONSUS-1C` e NON NECESSARIO / NON CREATO dopo esito A di `1B`; il blocco typography storefront e CHIUSO. La chiusura non dichiara complete HOME, catalogo, PDP, header, footer o l'area ecommerce. Catalog audit e runtime `1A/1B/1C`, availability, `CATALOG-ASYNC-CART-1A`, login return e login access sono stati eseguiti; side cart resta successivo e separato. Il vecchio `ARTICOLO-CART-QTY-IN-PDP-AUDIT-1` non e piu successivo: audit e runtime quantita PDP sono assorbiti dal cart-state storefront globale.
- Manifest runtime storico `1B`: modificati `Page.master` e `Public/assets/keepstore/css/theme-overrides.css`, aggiunti 0, eliminati 0. HTTP post-merge 200 su HOME, catalogo `q=hp`, PDP `id=12384&TCid=-1` e carrello; il guardrail deployment generale sui file tracked aggiunti resta valido.

### 5.2.1 Cart-state storefront condiviso

- `STOREFRONT-CART-STATE-PERSISTENCE-REGRESSION-AUDIT-1` e CHIUSO come audit diagnostico B/procedibile: non ha riprodotto una regressione specifica del catalogo anonimo `TCId=-1`, ma ha confermato snapshot e responsabilita frammentati tra catalogo, master, HOME e PDP. Nessuna root cause regressiva catalogo e stata inventata.
- `STOREFRONT-CART-STATE-PERSISTENCE-1A` e CHIUSO / A al commit `68325c1879e2859628b59f297fe2a329b5aadb35` (`fix: unify storefront cart state`), merge fast-forward e smoke Germano A desktop/mobile.
- `App_Code/CartStateSnapshotProvider.vb` espone lo snapshot prodotti server-side condiviso. La cache vive esclusivamente in `HttpContext.Items` per la request corrente: nessun dizionario statico/shared cross-user e nessuna cache quantita in Session o browser. Owner normalizzato in ordine `LoginId`, `LoginID`, `LOGINID`, poi `Session.SessionID` per anonimo.
- La query MySQL e parametrizzata, legge `carrello`, filtra quantita positive e aggrega `ArticoliId`, `COALESCE(TCid,-1)` e `SUM(Qnt)`; `TCId <= 0` e normalizzato a `-1`. `GetQuantity` usa matching esatto articolo/TC, `GetArticleQuantity` somma le varianti solo per superfici generiche. Lo snapshot prodotti viene caricato al massimo una volta per request; master, catalogo e PDP riusano la stessa istanza e non esistono query per card. Il normale aggregato header/totale puo restare separato.
- `Page.master.vb` serializza il provider in `window.KeepStoreCartState.items` con `id`, `tcid`, `qty`. `articoli.aspx` delega al provider mantenendo `ks-card-in-cart`, `ks-cart-qty-present`, `ks-cart-qty-input-present`, `data-ks-existing-cart-qty`, delta, multiselect e CTA. HOME usa lo snapshot pubblicato e mostra `Nel carrello: X` sulle card compatibili.
- `articolo.aspx` usa stato server-side nella buy-box: `txtQty` e il totale desiderato, `existingQty` viene dal provider e `qtyToAdd = desiredQty - existingQty`. I casi verificati sono `2 -> 2 = 2`, `2 -> 3 = 3`, `2 -> 5 = 5`; nessun add/redirect quando il delta non e positivo. Il TC effettivo resta quello risolto dal flusso PDP e `Session("Carrello_Quantita")`/`qty` verso `aggiungi.aspx` ricevono il delta. Bundle, sessioni bundle e handler esistenti restano invariati.
- `keepstore-cart-state.js` e renderer UI server-backed: non usa piu `localStorage`, `STORAGE_KEY`, persistenza click o fallback client come source commerciale. Matching exact per TC positivo, aggregazione articolo solo per card generiche, nessun badge JS duplicato nel catalogo server-side. Bundle e carousel PDP possono mostrare `Nel carrello: X` senza cambiare add-to-cart, wishlist, compare o quickview.
- `ARTICOLO-CART-QTY-IN-PDP-AUDIT-1` e `ARTICOLO-CART-QTY-IN-PDP-1A` sono ASSORBITI / SODDISFATTI dal cart-state globale. `articolo.aspx`, HOME e catalogo non sono per questo dichiarati completi. Il precedente limite storico sul login non certificato da Codex e superato dallo smoke autenticato Germano A di `LOGIN-RETURN-CONTEXT-1A` e `LOGIN-ACCESS-AUDIT-1A`; non modifica le verifiche cart-state specifiche per `TCId > 0`.
- Incidente deploy: durante lo smoke il runtime conteneva codice dipendente aggiornato ma non il nuovo tracked file `App_Code/CartStateSnapshotProvider.vb`, causando `BC30002`. Germano ha ripristinato il file e lo smoke finale e A; nessuna modifica sorgente e stata necessaria. Guardrail permanente: il manifest deploy deve distinguere `added`/`modified`/`deleted`/`renamed`, verificare esplicitamente ogni file `added` e, per nuovi `App_Code/*.vb`, controllare webroot e cold compile/recycle del solo application pool quando possibile. Se Codex non ha privilegi IIS deve dichiarare la sanity runtime non verificabile, senza inventare esiti e senza bloccare da sola un merge Git gia supportato da smoke Germano A.
- KeepStore UI Structural Standard - ONSUS Source First: prima di rifinire una pagina ONSUS-derived va verificata anche la struttura del template, non solo i computed style. Per la scheda prodotto PR #196 REV4 la struttura fonte e `Public/assets/keepstore/product-detail.html`: `.tf-product-info-list` flex/wrap, `.tf-product-info-content` trasparente con sezioni e separatori, `.product-fearture-list` lista verticale label/valore, `.tf-product-info-choose-option` buy box semplice 1px/radius 6/gap 18. Le estensioni KeepStore devono restare scoped e non trasformare questi blocchi in card/grid custom se il template non lo fa.
- Regola definitiva ONSUS -> KeepStore: ogni pagina derivata da ONSUS deve partire dal markup/classe del template reale, innestare i server control WebForms dentro quella struttura e usare classi `ks-*` solo come bridge minimo per dati reali, overflow, immagini e selettori runtime. Non creare design paralleli con griglie/card/shadow custom se il template non li usa. Se manca verifica runtime desktop/tablet/mobile, non dichiarare mai la pagina "identica"; dichiarare solo allineamento statico/precompile e demandare smoke reale.
- Regola visual lock REV6: per pagine UI derivate da ONSUS l'Esito A richiede, prima del codice o nella stessa REV, screenshot o computed/bounding ONSUS e KeepStore sugli stessi viewport. Se il runtime KeepStore non e disponibile, se gli screenshot falliscono o se una parte e misurata solo staticamente, l'esito resta B/non-A. `product-ui.css` deve restare bridge minimo: niente variabili tipografiche locali o override su titolo, prezzo, card, tab e CTA se il template ONSUS li governa gia.
- Regola architetturale storica confermata: ONSUS non e una skin da sovrapporre, ma la sorgente strutturale dei componenti frontend. KeepStore deve preparare dati, URL, stati e permessi gia puliti; il markup ONSUS riceve quei dati tramite server control o helper. Le classi `ks-*` sono ammesse solo come bridge minimo per WebForms, dati reali, fallback asset e selettori runtime, non come design parallelo.

| Elemento scheda prodotto | ONSUS selector/computed | Regola KeepStore scoped |
| --- | --- | --- |
| Titolo prodotto | `h5.product-info-name.fw-semibold`: `Inter`, 22px, 600, 25px, `#333e48` | Usare la classe ONSUS senza override locali salvo runtime misurato |
| Prezzo principale | `.product-info-price` + classi prezzo ONSUS | Il VB deve emettere classi ONSUS; niente bridge `.ks-product-price` se non necessario |
| Body/descrizione | `.body-text-3`: `Inter`, 14px, 400, 20px, `#333e48` | Lasciare ONSUS; bridge ammesso solo per overflow contenuti reali |
| Metadati/feature label | `.body-md-2.fw-semibold`: `Inter`, 14px, 600, 22px, `#333e48` | Lasciare ONSUS, niente card/grid custom |
| Tab | `.tab-link.product-title.fw-semibold`: `Inter`, 18px, 600, 24px, active `#004ec3` | Lasciare ONSUS; mobile diverso solo se misurato e documentato |
| Nome card prodotto | `.name-product.body-md-2.fw-semibold.text-secondary.link`: 14px, 600, 22px, `#004ec3` | Lasciare ONSUS, niente override `.name-product` |
| Prezzo card | `.new-price.price-text.fw-medium`: 20px, 500, 22px, `#333e48` | Lasciare ONSUS, niente override `.new-price`/`.price-text` |
| CTA | `.tf-btn`: 15px, 600, 24px, padding 10px 16px, height 44px | Lasciare ONSUS; bridge ammesso solo per server control width/alignment |

### 5.2.2 Presentazione disponibilita storefront

- `STOREFRONT-AVAILABILITY-PRESENTATION-1A` e integrato in `frontend-rebuild` dal branch `task/storefront-availability-presentation-1a`, base `a5eb1c5823997b83430cd49874c794a9d1bfa18e`, HEAD applicativo `2b4e751d0041aa6ee4ec5be26a1cd138c3b3bc71` e merge point applicativo/documentale `b78cbedab9cd21806cd57d7efb0d91e8c0a8d0f3`. `main` / `origin/main` restano `976e99f17cabc8a5c6a8715463444edfeaadcd91`.
- Manifest cumulativo, 13 file modificati e nessun add/delete: `App_Code/AvailabilityDisplayHelper.vb`, `Default.aspx`, `Default.aspx.vb`, `Page.master`, `Public/assets/keepstore/css/theme-overrides.css`, `Public/assets/keepstore/js/keepstore-recently-viewed.js`, `Public/ui/controls/ProductCard.ascx`, `Public/ui/controls/ProductCard.ascx.vb`, `articoli.aspx`, `articoli.aspx.vb`, `articolo.aspx`, `articolo.aspx.vb`, `carrello.aspx`.
- Source of truth presentazionale: `Page.master.vb` carica `Aziende.DispoTipo` in `Session("DispoTipo")`; `AvailabilityDisplayHelper.GetDisplayMode()` accetta `2` come modalita numerica e ricade su `1` negli altri casi. `DispoMinima` resta in sessione; per "Pochi pezzi" l'helper usa solo `DispoMinima`, poi il fallback centrale `2`; `ScortaMinima` (livello di riordino del gestionale) non conta (CATALOG-AVAILABILITY-THRESHOLD-1A, decisione PO 07/12/2026).
- Dati: `Giacenza`, `Disponibilita`, `Impegnata`, `InOrdine`. `In arrivo` usa esclusivamente `InOrdine`. La quantita disponibile effettiva preserva il fallback legacy centralizzato quando `Disponibilita` e zero. `Nothing`, `DBNull`, parsing non valido e valori mancanti sono normalizzati a `0` e le metriche non vengono eliminate.
- Modalita `1`: solo stato sintetico compatto, senza metriche numeriche. Whitelist semantica: verde `Disponibile`, ambra `Pochi pezzi`, ambra `In arrivo`, rosso `Non disponibile`. Modalita `2`: tre metriche sempre presenti `Disponibili`, `Impegnati`, `In arrivo`, seguite dallo stato sintetico. Il tooltip informativo su `In arrivo` compare soltanto quando il valore e positivo.
- La business logic resta server-side. I Visti di recente conservano nel browser soltanto identificativi e cronologia minima; prezzo, badge, condizioni promo e disponibilita sono reidratati dal server nelle card commerciali. Il fallback JavaScript non calcola ne conserva disponibilita, soglie, colori, prezzi o owner. HOME legge `InOrdine` nella query prodotto gia esistente; nessuna query per card e nessun N+1.
- Copertura: HOME, ProductCard/catalogo, PDP principale, Spesso acquistati insieme, Scopri articoli simili, Prodotti correlati, bundle, Visti di recente, carrello normale e blocco carrello/soglia spedizione gratuita.
- HOME: titolo prodotto massimo tre righe e testo completo nel DOM; clipping disponibilita corretto anche con il titolo METEOR `15440`; in modalita numerica le tre celle restano visibili anche con `In arrivo = 0`. Menu desktop canonico nell'header, offcanvas mobile canonico e pannello hero menu legacy escluso evitano doppio menu e overlap con l'hero. Cache-buster finali letti dal codice: `theme-overrides.css?v=20260901-availability1a-pdpcardtext1` in `Page.master` e `keepstore-recently-viewed.js?v=20260901-availability1a` in HOME/catalogo/PDP.
- Standard card PDP per Spesso acquistati insieme, simili, correlati e recenti: `.ks-pdp-card-category` massimo due righe, altezza/min/max `44px`, line-height ONSUS `22px`; `.ks-pdp-card-title` massimo tre righe, altezza/min/max `54px`, line-height `18px`. Testo completo nel DOM, nessuna troncatura server-side dei nomi: rimossi `CompactText` dai quattro renderer interessati e nessuna `Substring`/abbreviazione per categoria o titolo. Font, size, weight, colori, spacing, checkbox, `+`, bundle, prezzi, disponibilita, CTA, caroselli e responsive restano governati dallo standard ONSUS esistente.
- Accettazione distinta: smoke utente superati su HOME/disponibilita, menu HOME, card PDP e disponibilita catalogo/carrello. Nel task runtime sono inoltre registrati browser reale localhost, desktop/mobile, HTTP senza errori tecnici, build/precompile .NET Framework 4.8, sintassi JavaScript, overflow, diff-check, secret scan e manifest. Il task docs-only non ripete tali prove.
- Limite obbligatorio: “Presentazione offerte e promozioni non validata perché i dati/funzioni erano disattivati durante lo smoke. Non considerare questa parte coperta dall’accettazione STOREAVAIL-1A.”
- Nota storica STOREAVAIL: il flusso precedente `.js-ks-cart-link` usava `preventDefault()` + `window.location.assign()` verso `cart_add.aspx`, con render WebForms completo. Questa diagnosi e superata da `CATALOG-ASYNC-CART-1A`, ora CHIUSO / A a `b80f8d4683bbb9bb6ec8a7a486a79048bfae094f`; il contratto async corrente e definito in `2.7`.
- `PDP-BRAND-LOGO-1A` resta futuro: `/Public/assets/images/marche/` e locale/non tracciata e non appartiene al commit corrente. Prima dell'implementazione servono audit della relazione articolo-marca e dei path reali, risoluzione server-side senza filename dedotti, testo marca SEO/accessibile, fallback non rotto, contenitore stabile, desktop/mobile ONSUS e manifest asset esplicito.
- `STOREFRONT-OFFERS-PROMO-VERIFY-1A` e condizionato all'attivazione dei dati da Germano. Dovra inventariare campi e regole reali senza nomi inventati, confrontare vecchio sito e ONSUS, verificare prezzo normale/precedente/promo, sconto, badge, date, label e precedenze dove realmente presenti, quindi coprire HOME, quattro viste catalogo, PDP, relazioni/bundle/recenti e carrello su desktop/mobile, senza overlap/clipping/salti e con smoke utente obbligatorio.

### HOME adattiva e assistente — confine CURRENT / TARGET

**F01 Catalog-driven Advisor 1C, candidato SOURCE 06/11/2026:** base #418 integrata `21dee2e4`. I nuovi helper request-scoped separano conoscenza Product, mapping/policy, valutazione e domanda; endpoint `mode=guided2` isolato dal v1, stesso contesto Offer e stessi resolver batch. Pool SQL bounded96+sentinella, attributi prima della shortlist6; nessuna query per card, cache cross-tenant, migrazione, nuovo servizio o provider. Provenienza, tri-state dei requisiti e limiti di completezza sono dati del motore, non inferenze del browser. Descrizioni parent non certificano caratteristiche hard delle varianti positive. Contratto dettagliato e policy nel [Blueprint AI](KEEPSTORE_AI_ASSISTED_SEARCH_BLUEPRINT.md#catalog-driven-advisor-1c--contratto-candidato-2026-11-06); [mapping CURRENT e schermata Enzo TARGET](KEEPSTORE_SHOPPING_ATTRIBUTES_ENZO.md) distinti. Nessuna realizzazione del gestionale o installazione server; Task08 NON AVVIATO. **SERVER E LAB SOSPESI.**

#### HOME-ADAPTIVE-EXPERIENCE-COMPLETION-1B (2026-11-06)

**Contratto del candidato SOURCE:** `full` e `hero-only` conservano banner, ordinamento, CTA/Contattaci, ricerca e accesso guida dell'header. `none` riusa HomeIntroSection: catalogo completo sempre disponibile, collegamento alla guida esistente e link interno alle categorie mostrate, altrimenti ai reparti mostrati. `BindHomeIntroNavigation` consuma soltanto il successo della lettura assortimento gia effettuata e la visibilita dei due binding, senza nuove query o resolver. Nessun salto tassonomico se vuoto/non verificato; frammento costruito dal ClientID del controllo reale, destinazione focalizzabile con tabindex=-1, senza cambiare URL st/ct o introdurre una ricerca duplicata.

**Presentazione:** azioni introduttive compatte su due righe mobili, target>=44 e focus; CSS soltanto in HeadContent. Nel range576-991 i contenuti Hero prima assoluti diventano in flusso, rispettando minimi esistenti, immagini cover e script Swiper originali; ogni slide occupa l'altezza comune anche con testi differenti e i laterali non riservano righe vuote. Fuori dal range, layout Hero precedente. Offerte, arrivi informativi, classifica, recenti, discovery #413, SQL/listino/IVA/promo/stock/TCId e servizi commerciali restano invariati. Prove compilate e browser di presentazione non certificano IIS/MySQL, prestazioni operative o device reale; KS-E01 rimane PARZIALE e non introduce una capability engine.

#### Contratto PO — HOME-CATALOG-DISCOVERY-1A (2026-10-23)

**APPROVATO; esecuzione completa SOURCE ONLY autorizzata**, KS-E01 P1, coerente con KS-A01. Miglioramento con evidenza sorgente: nello stable `d509ef15b4abd681739d894f1ac2a9ed4b22e843` il pool neutro esiste ma BindHome non lo richiama. Non e dichiarato un difetto riprodotto su tenant reali. Un task completo, una PR DRAFT, nessun merge/deploy; il contratto specifico approvato non completa tutta KS-E01.

1. **Scoperta condizionale:** dopo le selezioni effettive offerte, novita/arrivi, indice commerciale e recenti, solo quando tutte sono vuote caricare **Dal nostro catalogo**, fino a otto articoli distinti. Un solo pool aggiuntivo quando attivo, zero quando inattivo; mai riempire altre sezioni con prodotti generici. Zero risultati/errore omettono sezione e wrapper, senza dichiarare catalogo esaurito; ricerca, navigazione e accesso al catalogo restano disponibili.
2. **Autorita commerciale e isolamento:** abilitazione, Vetrina=1, listino/prezzo valido e resolver prezzo/IVA/promo/azioni correnti. Prima di ROW_NUMBER/LIMIT verificare `MAX(0,Giacenza-Impegnata)>=1` sulla sola identita inventario del magazzino web **1**, coerente con OrderInventoryAvailabilityService, e sul **TCId esatto**. Giacenze di altre varianti/magazzini e Disponibilita non sostituiscono il netto; identita stock mancante o duplicata fallisce chiusa. Una variante idonea per articolo prima di LIMIT 8 e ordine deterministico DataCreazione DESC, Visite DESC, id DESC, TCId ASC. TCId canonico -1 o positivo; la proiezione NULL -> -1 e il renderer esistenti restano il confine corrente, senza nuove equivalenze per TCId 0. Nessun filtro obbligatorio immagine: ThemeManager fornisce il placeholder esistente. Snapshot promozionale come nelle altre griglie, nessun nuovo motore o cache commerciale.
3. **Percorso mobile completo:** griglia statica e RenderGridCard correnti, titolo neutro, CTA **Esplora tutto il catalogo**, PDP e form nativi utilizzabili senza JavaScript. Includere le card in HomePriceDisplayNote e ApplyHomeComposition. QA Chrome 360/390/430, poi 768/1365, con Tech/Food, immagini/attributi assenti, testi lunghi, target, focus e overflow. Nessuna nuova libreria, slider, CSS o JS.

**Estensione PO prevalente 2026-11-06 — HOME-DISCOVERY-WITH-INCOMING-ONLY-1A:** oltre al caso storico tutto vuoto, `LoadHomeCatalogDiscovery` puo attivarsi con Novita e arrivi non vuota soltanto se ogni riga ha identita articolo valida e flag effettivamente Boolean `HomeInformativeOnly=True`, senza errore promozionale tecnico noto. Offerte, classifica e recenti devono restare vuoti. Flag assenti, NULL, stringhe/numeri non validi e selezioni miste non autorizzano il nuovo fallback; gli arrivi informativi restano integralmente presenti. Riutilizzare una sola lettura di `GetCatalogFallbackPool(8)` e il renderer esistente, con tutte le autorita del punto2 immutate. Escludere duplicati per ArticoliId e business/display key esistenti rispetto agli arrivi e fra le nuove card; massimo8, nessuna rilettura per riempire le esclusioni. Pool vuoto o errore omettono soltanto discovery. Se esiste una selezione acquistabile, zero letture aggiuntive e comportamento precedente conservato. Nessuna nuova query per card, cache, capability engine o componente UI. Prove del delta SOURCE/presentazione distinte da IIS/MySQL e produzione; KS-E01 complessivo PARZIALE.

**Unica DoD:** tutti e tre i criteri implementati e verificati SOURCE ONLY entro il manifest di otto file, preservazione locale e documentazione coerenti, test critici isolati e Chrome completati, precompile safe 4.8 e `keepstore-source-gates` SUCCESS sul reale SHA head pushato (anche run PR verificato). Un solo commit, push del solo branch `task/home-catalog-discovery-1a`, una PR DRAFT verso frontend-rebuild e STOP per review indipendente A/B/E. A non autoassegnato da Codex; SOURCE INTEGRATED solo dopo futuro FF autorizzato, IIS/MySQL/produzione con evidenze proprie.

**CURRENT candidato finale SOURCE ONLY, review indipendente pendente:** 82 controlli sintetici sorgente/SQLite riusati con VB e relativi test invariati; 4 guard verificano isolamento CSS, unicita della classe, markup HOME esistente invariato e ordine dei fogli del master. Default.aspx usa il HeadContent gia disponibile: stile ksHomeCatalogDiscoveryStyles, selettori limitati alla sola classe ks-home-catalog-discovery. Il link interattivo catalogo ha box-sizing border-box e min-width/min-height 44px; il primo li Acquista e sempre visibile e i li della card diventano visibili con focus-within. Focus-visible della CTA esplicito e focus Acquista condiviso preservato; nessun tabindex artificiale, asset/CSS condiviso, renderer o logica commerciale cambiati dal fix. Prima 12/12 controlli falliti, poi matrice finale Chrome 110/110 PASS; 10 percorsi Tab/focus e 4 attivazioni native Enter/Spazio al ricevitore HTTP sintetico PASS, senza carrello/DB reale. Precompile finale safe 4.8 PASS. Fixture HTTP su loopback esplicitamente supportate dallo strumento; nessuna policy/flag modificata, server e copia servita rimossi. Blocchi file:// e QA iniziale 98/110 restano storici nel Masterplan. Commit/PR DRAFT e CI reale head dal metadata GitHub/closeout; niente merge o certificazione IIS/MySQL/tenant reali.


#### Contratto PO — Vetrina Web, campo articoli.Vetrina (2026-10-22)

**Fonte funzionale: indicazione esplicita del Product Owner e tooltip gestionale "Vetrina Web":** attivare il flag su un articolo autorizza la sua presenza nelle card e rotazioni di prodotti della HOME. Il flag non e una promozione, non certifica vendite e non garantisce l'esposizione a ogni caricamento: serve anche l'idoneita commerciale ordinaria e una selezione nel limite delle card. **Vetrina=1 e requisito necessario; Vetrina=0/NULL/non abilitato esclude l'articolo dalle sezioni prodotto della HOME.** La pagina HOME non deve recuperare articoli non abilitati come fallback per riempire sezioni, ne farli ricomparire attraverso cronologia client-side. Con nessun articolo idoneo, il relativo blocco si omette senza card o wrapper vuoti.

**Confine:** Vetrina Web regola esclusivamente l'esposizione prodotti in HOME, **non** l'esistenza/pubblicabilita dell'articolo in navigazione del catalogo, ricerca, settori, categorie e pagina prodotto; tali percorsi applicano autonomamente filtri di abilitazione, listino, disponibilita, prezzo, variante e tenant. Le sezioni editoriali di navigazione per reparto non rappresentano un elenco di articoli e non sono da eliminare a causa del flag. Il codice corrente legge `v.Vetrina` dalla vista `vsuperarticoli`; il Product Owner lo colloca in `articoli`, ma corrispondenza fisica vista/colonna e granularita su DB condiviso sono ancora da attestare senza assumere uno scope per azienda non presente. Non inventare flag per dominio o equivalenze di TCId.

**CURRENT stabile prima del candidato:** il gap source registrato nella #372 (SOURCE INTEGRATED a `b466bc61ea35f81a71d6079572790bdf8de732ce`) resta nel runtime di quella base: solo `GetFeaturedPool` impone il flag, altri pool/fallback e recenti locali possono aggirarlo. Nessun comportamento anomalo su tenant operativi e stato dimostrato.

**CANDIDATO `HOME-VETRINA-WEB-ELIGIBILITY-1A` — implementato, review indipendente pendente:** `TryLoadProducts` aggiunge `AND COALESCE(v.Vetrina,0)=1` al WHERE comune, prima di ORDER BY/LIMIT. Tutte le query prodotto HOME, recenti server inclusi, passano da quel confine; nessun filtro dopo LIMIT o nuovo resolver. Il filtro featured preesistente e conservato. Ranking fra idonei, proiezioni/query restanti e contratti commerciali non cambiano. `HomeRecentlyViewedSection.Visible` dipende dai recenti non vuoti; il marker HOME `data-ks-authoritative-only="1"` consente al JS soltanto card gia server-rendered, senza leggere la history per popolarle. La prima inizializzazione riusa il comportamento recente esistente anche quando il tema ha gia creato uno Swiper; le chiamate successive conservano l'istanza e la posizione. Fuori dal marker, history/add/render e fallback restano identici. Nessuna cancellazione cookie/localStorage, nuovo endpoint/cache o modifica PDP/catalogo/ricerca/guida.

**TARGET operativo residuo:** review e integrazione source, poi collaudi autorizzati distinti su vista/DB e tenant reali. 1760 controlli compilati usano una frontiera SQL catturata e un adapter DataTable sintetico; 100 confronti Chrome offline verificano componenti reali ai cinque viewport e precompile safe 4.8 PASS. Queste prove non attestano schema/vista fisica, TLS, IIS, query MySQL o tenant operativi. `HOME-SALES-METRIC-SCOPE-F01` resta APERTO / MEDIUM; nessuna modifica agli aggregati vendite. KS-E01 complessivo PARZIALE, consegna server sospesa e KS-G01 aperto.

CURRENT: HOME WebForms con composizione di sezioni, dati tassonomici/banner/prodotti e contesto commerciale server-side; #345 riusa il pool bestseller nella request, #352 riusa una connessione nel BindHome sincrono. Non e una capability engine generale. TARGET: composizione capability-driven per merceologie differenti, dati/branding/attributi realmente disponibili, sezioni assenti quando non pertinenti e nessun contenuto demo. `StorefrontCapabilityProfile` e un eventuale concetto progettuale, NON un componente dichiarato implementato. Nessuna cache globale o query nuova e introdotta dalla documentazione.

Contratti da riusare: identita host/azienda autorevole, tassonomia/provider menu, StorefrontPriceDisplayContext e resolver prezzo/promo/disponibilita, identita id+TCId e cart-state server. Una futura scelta di sezioni non decide prezzi, vendibilita o scope account. Mobile e desktop consumano le stesse fonti; la composizione non nasconde funzioni indispensabili al percorso cliente. Assistant visibile e conversazione progressiva sono TARGET nel Blueprint AI, distinti dal widget deterministico corrente e dalla SEO crawler. Accettazione/fasi nei requisiti KS-E01/KS-F01 della roadmap, non nuove autorizzazioni runtime.

### 5.3 Master page

- `Page.master` e master page principale del frontend.
- `Page.master.vb` gestisce tema, dati azienda/sessione, tagging account shell, scadenza password, login legacy master, cart summary e vari helper.
- Il markup `Page.master` non va modificato senza task dedicato.

### 5.4 Controlli utente

- Controlli principali in `Public/ui/controls`.
- `Public/ui/controls/SiteHeader.ascx` e `SiteHeader.ascx.vb` governano l'header frontend. Dopo PR #210 il catalogo desktop reale non deve tornare dentro il `main-nav-menu`: il pattern stabile e ONSUS "All Categories" con blocco separato `ks-header-all-categories`, classi `ks-header-catalog-*`, immagini settore da `/Public/assets/images/settori/` e fallback interno. Il CSS del catalogo header resta scoped in `Public/assets/keepstore/css/theme-overrides.css`, caricato da `Page.master` con cache-busting aggiornato; non aggiungere CSS inline strutturale, JS dedicato o path legacy `Public/Images/` per questo blocco. Search, account e mini cart restano superfici preservate; eventuali tab ONSUS, compare/offcanvas o ricerca AI sono task separati.
- `HEADER-CATALOG-MEGAMENU-READABILITY-1A` chiude il polish desktop del mega menu `Catalogo` con HEAD stabile `3d75d5349df857f1b594760590bbdc22c553f2d8`. Scope: solo mega menu desktop header; file runtime del task `Page.master` e `Public/assets/keepstore/css/theme-overrides.css`. Causa corretta: i selettori precedenti stilavano soprattutto il pannello settore non mostrato subito all'apertura, lasciando la lista settori reale quasi invariata; il cache-buster di `theme-overrides.css` e stato aggiornato in `Page.master`. Regola di stile: colore tema `var(--primary-2, #D80027)` senza arancio e-stayon, titoli categoria uppercase `"Inter", serif` circa `19px / 800` con linea divisoria sottile, sottocategorie scure circa `16px / 24px`, colonne ordinate e nessun overflow desktop rilevato. I link `st`, `st+ct` e `st+ct+tp` verso `articoli.aspx` restano preservati. Il menu mobile non e stato modificato e non va dichiarato visualmente OK da questo task desktop-only. Smoke Germano OK, build/precompile, diff check e secret scan OK. La CTA prodotto `Acquista` su HOME e stata poi chiusa da `HOME-BUY-CTA-ACQUISTA-1A/1B/1C`; restano backlog separati scheda prodotto/PDP, immagini prodotto piu brillanti, bug anonimo/mobile login message se ricompare, side cart/offcanvas ONSUS, quantita su `articolo.aspx`, revisione menu Catalogo mobile e riallineamento `HomeDepartmentsMenu`.
- Foundation header/search/catalog: quando si lavora su header o ricerca, auditare prima `SiteHeader`, `HomeDepartmentsMenu`, `CatalogMenuProvider` e `search_suggest.aspx`. Il principio stabile e provider catalogo unico, dati reali, gerarchia `settore > categoria > tipologia`, immagini settore moderne, top bar alimentata da `aziende`/`vettori` e ranking ricerca coerente tra suggest e pagina risultati. La roadmap AI/search parte da ranking deterministico e dati reali; nessuna API esterna o modello AI deve ricevere dati cliente/prodotto senza task dedicato e autorizzazione.
- Contratto URL tassonomico catalogo: `articoli.aspx?st=<SettoreId>` significa tutti gli articoli validi del settore; `st+ct` significa tutta la categoria; `st+ct+tp` restringe alla tipologia soltanto quando `tp` e esplicito. `CatalogMenuProvider` produce questi tre livelli; `EnsureCatalogQueryDefaults()` normalizza soltanto `ct -> st` mancante o incoerente usando la colonna `categorie.SettoriId` o, dove lo schema legacy la richiede, `categorie.Id_settore`, preservando gli altri parametri della request. Non scegliere automaticamente la prima categoria o tipologia. La semantica route e chiusa dalla PR #286; il finding UI mobile distinto e trattato da `MOBILE-CATALOG-NAVIGATION-UX-A11Y-1A`.
- Contratto menu mobile Catalogo: un solo offcanvas condiviso `#mobileMenu`, voce `Catalogo` evidente e gerarchia reale `settore > categoria > tipologia` da `CatalogMenuProvider`, senza dati o categorie hardcoded per tenant/merceologia. `Vedi tutto il settore` naviga con il solo `st`; `Vedi tutta la categoria` con `st+ct`; la tipologia con `st+ct+tp`. Le azioni di espansione e chiusura sono button, le destinazioni sono link. Bootstrap 5.3.2 e l'unica source of truth per offcanvas/collapse, `.collapsed` e `aria-expanded`: nessun toggle custom che anticipi la transizione. Hamburger, close e righe principali hanno target progettuale almeno `44px`, focus visibile e indicatore `+/-` decorativo derivato dallo stato Bootstrap. ONSUS originale ha ispirato offcanvas/collapse; i tab `Menu/Categories` sono stati valutati ma non introdotti in questo task, senza vietarne un'eventuale valutazione futura. Smoke tecnico locale su HOME/catalogo/PDP e quattro viewport PASS; PR task DRAFT, review/smoke server Product Owner ancora separati.
- `AI-ASSISTED-COMMERCE-SEARCH-BLUEPRINT-1A` registra la direzione architetturale futura in `docs/KEEPSTORE_AI_ASSISTED_SEARCH_BLUEPRINT.md`: assistente acquisto multi-merceologia, adattato al catalogo reale di ogni azienda/sito, con domande guidate derivate da settori/categorie/tipologie/marche/descrizioni/schede tecniche dove disponibili. La blueprint non implementa AI, chatbot, endpoint, DB o UI runtime: separa ricerca deterministica attuale, assistente locale futuro e AI/LLM opzionale successiva. Primo micro-task operativo indicato: `SEARCH-SUGGEST-CATALOGURL-PARAM-1A`.
- Blocco search deterministica PR #222/#223/#224 chiuso su `frontend-rebuild`: `search_suggest.aspx.vb` genera `catalogUrl` con `disponibile`/`ordinamento`, non espone piu `ex.Message` nel JSON pubblico e `articoli.aspx.vb` ha `SearchScore` catalogo riallineato in modo minimo al suggest usando `DescrizioneHTML` solo scoring, marca+descrizione, tassonomie e token multi-parola. Parametri/ranking suggest, filtro principale catalogo, `Export +500`, Codice/EAN, query numeriche, DB/schema/SP, gateway/PayPal/email/auth, carrello/checkout/ordine, CSS/JS e asset restano preservati. Test: `hp` non peggiorato (`18933,20018`), `stampante hp` migliorato (`20810,17698`), `12384` invariato; smoke suggest/articoli/carrello OK.
- PR #226 chiude il primo zero-results assistito del catalogo senza AI attiva: `articoli.aspx` mostra empty-state piu utile, query HTML encoded, CTA `Reset filtri` e `Vai al catalogo`, chip derivati solo dai token query sicuri e nessun prodotto inventato. I fallback statici Taikun/elettronica sono rimossi per compatibilita multi-merceologia; non aggiungere suggerimenti hardcoded per categorie specifiche in questo punto. Nessuna query DB extra, nessun cambio a `search_suggest.aspx.vb`, ranking/SearchScore, DB/schema/SP, gateway/PayPal/email/auth, carrello/checkout/ordine, CSS/JS o asset.
- PR #228/#229/#230 chiudono il primo blocco performance/filtri sidebar catalogo: PR #228 differisce facet e `showFilters()` su zero-results con `lvProdotti.Items.Count`, preservando query prodotti principale, SearchScore ed empty-state; PR #229 stabilizza l'ordine filtri `Marche > Tipologie > Gruppi > Sottogruppi > Disponibilita > Varianti`, rimuove il facet sidebar `Categoria`, preserva `ct` come querystring e corregge le label `Gruppi`/`Sottogruppi`; PR #230 compatta realmente la sidebar con CSS scoped sotto `#ksCatalogPage` usando i selettori reali `.widget-facet.facet-fieldset`, `.facet-title.title-sidebar`, `.box-fieldset-item`, `.ks-filter-list` e `.fieldset-item`. Regola funzionale: `Settori/st` resta nel livello alto/header; `Categoria/ct` resta supportata come filtro URL ma non viene mostrata come blocco laterale in questa fase. La direzione visuale resta ONSUS `shop-default.html`, ma solo per micro-task progressivi su dati reali KeepStore, non come copia massiva.
- PR #232 chiude i filtri applicati catalogo in stile ONSUS-like: `articoli.aspx` usa il blocco `.meta-filter-shop` con `#applied-filters`, chip con `icon-close` e comando `.remove-all-filters`; `articoli.aspx.vb` genera URL GET sicuri per rimozione singola e remove-all, preservando `st/ct`; `Public/assets/keepstore/css/catalog-ui.css` rende `Rimuovi tutto` visibile e leggibile con CSS scoped sotto `#ksCatalogPage`. Sidebar filtri invariata nell'ordine `Marche > Tipologie > Gruppi > Sottogruppi > Disponibilita > Varianti`; zero-results PR #226 preservato; nessun chip tecnico solo ID. Query prodotti principale, SearchScore/ranking, suggest, DB/schema/SP, ProductCard, gateway/PayPal/email/auth, carrello/checkout/ordine e JS restano invariati. Smoke visuale Germano finale OK: chip visibili, `Rimuovi tutto` vicino ai chip, testo leggibile e sidebar invariata.
- PR #234 chiude la navigazione `Settori` ONSUS-like sopra i facet catalogo: la sezione e navigazione catalogo, non facet, usa `CatalogMenuSector` tramite `CatalogMenuProvider`, gerarchia `Settori > Categorie`, URL puliti `st` e `st+ct`, parametri sporchi azzerati, cache `LoadCatalogMenuCached()` con key `KeepStore:CatalogMenuProvider:Menu` per 600s e rendering limitato a 12 settori + 10 categorie del settore attivo. La label iniziale `Categoria/Categorie` e stata corretta in `Settori`; `Categoria` non torna come facet laterale. Sidebar facet, applied filters PR #232, zero-results PR #226, query prodotti principale, SearchScore/ranking, suggest, DB/schema/SP, ProductCard, gateway/PayPal/email/auth, carrello/checkout/ordine e JS restano invariati; CSS scoped sotto `#ksCatalogPage`. Smoke visuale Germano post-merge OK e performance warm-cache documentata intorno a `q=hp` 18-20s, `st` 18s, `st+ct` 15s, zero-results 8s, suggest 0,7s.
- PR #236 chiude il polish della card prodotto runtime catalogo: il target e `article.card-product` servito da `ProductCard.ascx`, mentre `.ks-catalog-card` resta fallback e non target principale. La diff finale e solo `Public/assets/keepstore/css/catalog-ui.css`, scoped sotto `#ksCatalogPage`, con tipografia ONSUS reale da `shop-default.html` / `css/styles.css`: stack `"Inter", serif`, titolo card `14px / 600 / 22px`, prezzo `20px / 500 / 22px`, dettagli codice/disponibilita `12px / 22px`. Il CSS stabilizza immagine, titolo, prezzo, dettagli e spaziature card senza modificare markup runtime finale. Regola immagine: DB-first, usare sempre il riferimento/path immagine se presente; placeholder ONSUS `/Public/assets/images/img/placeholder.svg` solo se `ImageUrl` e assente/null/vuoto; niente fallback browser-side aggressivo via `onerror`. Immagini rotte con path DB presente sono backlog separato asset/path. Nessun asset aggiunto, nessun path legacy `Public/Images/`, `ProductCard.ascx.vb`, `ThemeManager.vb`, `ProductPromotionDisplayHelper.vb`, add-to-cart, quantita/checkbox, wishlist/compare/quickview, query prodotti principale, SearchScore/ranking, suggest, DB/schema/SP, gateway/PayPal/email/auth, carrello/checkout/ordine e Settori/sidebar/filtri/applied filters restano invariati. Smoke visuale Germano OK; tempi registrati: `q=hp` 17,83s, `st` 18,27s, `st+ct` 14,55s, `tp` 17,20s, zero-results 7,57s, suggest 0,80s, carrello 9,76s / 8,07s.
- PR #238 chiude il polish CSS-only della zona quantita/checkbox della card catalogo runtime: il target e `article.card-product`, con regole scoped sotto `#ksCatalogPage` in `Public/assets/keepstore/css/catalog-ui.css`. La UI di quantita, checkbox selezione multipla e area azioni card e piu ordinata senza cambio funzionale: `tbQuantita`, `CheckBox_SelezioneMultipla`, `hfID`, `hfTCId`, `data-ks-*`, `ProductCard.ascx`, `ProductCard.ascx.vb`, `articoli.aspx`, `articoli.aspx.vb`, JS catalogo/card, link `cart_add.aspx`, add-to-cart, wishlist, compare e quickview restano invariati. In PR #238 il bottone globale "aggiungi selezionati" non era ancora stato introdotto; e stato chiuso separatamente con PR #240. Query prodotti principale, SearchScore/ranking, DB/schema/SP, suggest, carrello/checkout/ordine, gateway/PayPal/email/auth, Settori/sidebar/filtri/applied filters e immagini/path asset restano invariati; card typography PR #236 preservata. Smoke visuale Germano OK / "TUTTO OK"; performance pre/post merge in linea: `q=hp` circa 18,6s, `st` 20,3s -> 19,7s, `st+ct` 13,4s -> 13,3s, zero-results 8,1s, suggest 0,7s, carrello 10,7s/11,3s -> 10,0s/8,6s.
- PR #240 chiude la CTA globale `Aggiungi selezionati al carrello` per acquisto multiplo da catalogo, con HEAD stabile `166f5e90fa8a8d84ee0d5dc74c7699f0e96a44cb`. Il flusso resta server-side e progressivo: l'utente spunta `Seleziona` sulla card, imposta `tbQuantita` e invia i prodotti selezionati dal riquadro footer `Acquisto multiplo`. UX finale: label `Seleziona` visibile/cliccabile accanto al checkbox, icona CSS multi-check su card e footer, istruzioni chiare, CTA non confondibile con checkout/pagamento e stato hover/active/focus preservato in rosso senza nero al click; desktop e mobile verificati. Non sono stati modificati `ProductCard.ascx`, `ProductCard.ascx.vb`, JS, `cart_add.aspx`, `aggiungi.aspx`, query prodotti principale, SearchScore/ranking, search/suggest, DB/schema/SP, checkout/ordine, PayPal/gateway/email/auth, Settori/sidebar/filtri/applied filters o asset. Smoke Codex e Germano OK, build/precompile OK, diff check OK e secret scan OK. Restano backlog separati: quantita gia presente nel carrello su `articolo.aspx`, side cart/offcanvas ONSUS post add-to-cart, audit funzioni mancanti `articoli.aspx` vs ONSUS e audit immagini rotte/path DB.
- `CATALOG-BUY-CTA-ACQUISTA-1A/1B` chiude la CTA add-to-cart commerciale sulle card catalogo `articoli.aspx`/`ProductCard`, con HEAD stabile `d5000b18e93e2857d591e3443273cec874b2fe09` e commit runtime `2f0b7c715c1c02666f13961fd64b024d9d63d044` + `d5000b18e93e2857d591e3443273cec874b2fe09`. File runtime: `Public/ui/controls/ProductCard.ascx`, `Public/ui/controls/ProductCard.ascx.vb`, `Public/assets/keepstore/css/catalog-ui.css`. La CTA/tooltip superiore `Carrello` / `Aggiungi al carrello` e stata rimossa dall'area quick actions sopra Wishlist; l'azione reale e ora vicino al box quantita come `Acquista` con icona carrello. Il polish finale rende la CTA meno bombata e piu professionale: forma rettangolare elegante, `border-radius: 6px`, colore tema `var(--primary-2, #D80027)`, nessun arancio e-stayon, desktop con testo espandibile in hover/focus e mobile `390x844` con testo sempre visibile e target touch circa 44px. Contratti preservati: `.js-ks-cart-link`, `href` `cart_add.aspx`, `.ks-qty`, `data-ks-existing-cart-qty`, tutti i `data-ks-*`, delta quantita `2 -> 2`, `2 -> 3`, `2 -> 5`, selezione multipla PR #240, quantita gia nel carrello ed evidenziazione card desktop/mobile. Non modificati HOME in questo task, `articolo.aspx`, MiniCart, carrello, `cart_add`, `aggiungi`, checkout/ordine/login/auth, query/ranking/search, DB/schema/SP, immagini/path asset o side cart/offcanvas. Smoke Codex e Germano OK; build/precompile, diff check e secret scan OK. La CTA HOME e stata poi chiusa da `HOME-BUY-CTA-ACQUISTA-1A/1B/1C`; restano backlog separati: `PDP-BUY-CTA-ACQUISTA-1A`, `PRODUCT-IMAGE-BRIGHTNESS-PREVIEW-1A`, side cart/offcanvas, quantita su `articolo.aspx`, bug login message anonimo/mobile se ricompare, menu Catalogo mobile e `HomeDepartmentsMenu`.
- `HOME-BUY-CTA-ACQUISTA-1A/1B/1C` chiude la CTA `Acquista` sulle card HOME con HEAD stabile `116000c64c2b09192e6aba5dc25916010dad9197`. Branch runtime `task/home-buy-cta-acquista-1a`, poi rebase pulito su docs stack/security e merge fast-forward. Commit runtime originari: `d3ecb36ffab53bb9e063377f2d61597d787b7a94`, `40a83ec0da6e72eb29726ed91e2ec77a79b2652f`, `8adcc942429df53b26992b605bc8f651c6e5b374`; commit post-rebase: `a0d0163efcee60e859a469662679323e1f1697d6`, `6561ed3e47ba318b3dc9086dba13c451a9341e9b`, `116000c64c2b09192e6aba5dc25916010dad9197`. File runtime: `Default.aspx.vb` e `Public/assets/keepstore/css/theme-overrides.css`. La HOME non usa `ProductCard.ascx`: il rendering inline passa da `RenderActionButtons`, consumato da `RenderGridCard`, `RenderDealCard`, `RenderRowCardFromRow`, `RenderBigCard` e `rptDealOfDay` / blocco `Occasione Imperdibile`. La CTA carrello HOME ora usa icona `icon-cart-2`, testo `Acquista`, `aria-label/title` `Acquista: aggiungi al carrello`, colore tema `var(--primary-2, #D80027)`, radius circa `6px`, forma rettangolare/elegante non pill, desktop compatto con espansione hover/focus e mobile `390x844` sempre leggibile/toccabile. Il blocco `Occasione Imperdibile` e allineato agli altri blocchi HOME. Preservati `href` verso `cart_add.aspx`, `.js-ks-cart-link`, `data-ks-*`, id articolo, `TCid`, `qty`, querystring/flusso add-to-cart HOME. ProductCard/catalogo, `articolo.aspx`, carrello, `cart_add`, `aggiungi`, checkout, MiniCart, DB/schema/SP e immagini/path asset non modificati. Verifiche: desktop HOME, mobile `390x844`, add-to-cart HOME reale, catalogo `articoli.aspx?q=hp` invariato con add catalogo OK, HTTP 200 HOME/catalogo/carrello, build/precompile, diff check e secret scan OK; smoke Germano OK su 1A/1B/1C. Dopo questa chiusura HOME non e piu backlog; restano separati PDP `Acquista`, immagini brillanti, side cart/offcanvas, quantita su `articolo.aspx`, bug login anonimo/mobile se ricompare, menu Catalogo mobile, `HomeDepartmentsMenu` e valutazione futura `llms.ashx`/`llms.txt`/JSON-LD dinamico.
- Regola UX CTA equivalenti: quando due pagine o componenti espongono la stessa funzione commerciale, mantenere uno standard unico di icona, linea grafica, testo/aria-label, responsivita e accessibilita. Differenze tra pagine sono ammesse solo se motivate e documentate.
- `PDP-BUY-CTA-ACQUISTA-AUDIT-1` e `PDP-BUY-CTA-ACQUISTA-1A/1B` chiudono esclusivamente lo standard CTA acquisto su `articolo.aspx`, con HEAD stabile `3b0b2ac97564c497abd26d224e5e945834a2ec26`, branch runtime `task/pdp-buy-cta-acquista-1a`, commit `b56277c7777345c70021e21270628b72a51a2f4c` e `3b0b2ac97564c497abd26d224e5e945834a2ec26`, merge fast-forward `--ff-only`. La CTA principale usa `Acquista`, `icon-cart-2`, `aria-label`/title coerenti e conserva `.product-box-btn`, `.tf-btn`, `btnAddToCart_Click`, quantita, TCId, sessioni e redirect `aggiungi.aspx`. Il bundle usa `Acquista selezionati`, stile primario rosso con testo/icona bianchi, `icon-cart-2` e conserva `btnBundleAddToCart_Click`, `ks_product_bundle_cart_items` e `Carrello_SelezioneMultipla`. Simili/Correlati/Recenti normalizzano `icon-cart2` in `icon-cart-2` e semantica `Acquista`, preservando `.js-ks-cart-link`, `AddToCartUrl`, href/id/TCId/qty e card ONSUS. Focus tastiera, `aria-hidden` decorativo e touch target smartphone sono coperti; smoke Germano finale A desktop/mobile. Product detail shell PR #196/#197/#198/#199 resta consolidato e non riaperto. Questa chiusura non dichiara `articolo.aspx` completa: typography globale, quantita PDP, side cart e altri moduli restano separati.
- `CART-QTY-IN-CATALOG-1A` chiude la quantita gia presente nel carrello durante navigazione catalogo, solo su `articoli.aspx`, con HEAD stabile `14e3aa43d64dfad97710f4fd15903490914e79fb`. La card prodotto/TCId gia in carrello mostra la quantita reale nel box `tbQuantita` esistente; la card e evidenziata con stile professionale leggero sotto `#ksCatalogPage`, senza testo/pill/badge esterni `In carrello` o `Nel carrello`, mentre `title`/`aria-label` conservano `Nel carrello: X`. La lettura e read-only dalla tabella `carrello`, non `vcarrello`, con owner `LoginId`/`LOGINID` se loggato o `Session.SessionID` se anonimo, chiave `ArticoliId + TCId` e snapshot/dizionario senza query per card. Il delta evita doppie somme: `CartQty=2` e box `2` non aggiunge nulla, box `3` invia delta `1`, box `5` invia delta `3`; carrello vuoto box `1` resta aggiunta normale. Il delta e nel layer catalogo: server-side per WebForms/multiselect, JS catalogo per link add-to-cart reale, con cache-buster su `keepstore-product.js` per evitare vecchi handler browser. Preservati PR #240/selezione multipla, ProductCard, `cart_add.aspx`, `aggiungi.aspx`, carrello runtime, MiniCart, query prodotti, SearchScore/ranking, search/suggest, DB/schema/SP, checkout/ordine, gateway/PayPal/email/auth, Settori/sidebar/filtri/applied filters e asset. Smoke Germano OK, build/precompile, diff check e secret scan OK. Backlog residuo: stessa informazione su `articolo.aspx`, side cart/offcanvas ONSUS, audit funzioni mancanti `articoli.aspx` vs ONSUS e immagini rotte/path DB.
- `CART-QTY-MOBILE-VISUAL-FIX-1A` chiude il backlog `BUG-CART-QTY-MOBILE-VISUAL` con HEAD stabile `be4cfcb12e9f4aa5323f8a39c84f2ce40eca214e`: su `articoli.aspx` lo stato grafico `prodotto gia nel carrello` non dipende piu solo da CSS `:has()`. La causa era la card runtime `ProductCard` con `article.card-product` fisso: input quantita e dati carrello erano corretti, ma card e wrapper quantita non avevano classi server-side dirette, rendendo fragile l'evidenziazione su mobile. `ProductCard.ascx`/`.vb` ora espongono classi di stato sanificate e `articoli.aspx.vb` assegna `ks-card-in-cart` alla card e `ks-cart-qty-present` al wrapper quando `CartQty > 0`; il CSS in `catalog-ui.css` usa questi selettori stabili sotto `#ksCatalogPage`, lasciando `:has()` come fallback. Comportamento preservato: nessun testo/pill/badge esterno `In carrello` o `Nel carrello`, accessibilita via `title`/`aria-label`, numero verde/grassetto/leggibile, delta quantita `2 -> 2`, `2 -> 3`, `2 -> 5`, selezione multipla PR #240 e HOME/ProductCard condivisa verificati. Non modificati carrello, `cart_add`, `aggiungi`, checkout/ordine/login/auth, MiniCart, JS `keepstore-product.js`, query/ranking/search, DB/schema/SP, Settori/sidebar/filtri/applied filters o asset. Mobile reale verificato con viewport mobile, desktop verificato, smoke Germano OK, build/precompile, diff check e secret scan OK.
- `CART-CONTINUE-SHOPPING-1A` chiude il ritorno all'ultima pagina/contesto da `carrello.aspx`, con HEAD stabile `09bdd4f749522e9a9dd7b0b884620f54dc9d5624`. Runtime modificato: `carrello.aspx.vb` e `aggiungi.aspx.vb`. Problema: `btContinua` leggeva `Session("Pagina_visitata_Articoli")`, ma `articoli.aspx` salvava un URL assoluto; `SafeRedirectLocal` accettava solo URL locali e scartava l'assoluto, usando fallback `default.aspx`. Soluzione: `ResolveContinueShoppingUrl()` risolve in ordine `Session("Carrello_Pagina")`, `Session("Pagina_visitata_Articoli")` normalizzabile, referrer locale shopping e fallback sicuro; `aggiungi.aspx.vb` non azzera piu `Session("Carrello_Pagina")` troppo presto. Sicurezza: URL assoluti same-host convertiti in `PathAndQuery`, URL esterni e scheme/percorso rischiosi respinti (`javascript:`, `data:`, `//host`, backslash), whitelist limitata a `Default.aspx`, `articoli.aspx`, `articolo.aspx`, esclusione di carrello/checkout/ordine/pagamento/login/gateway/logout/reset/remind/token. Comportamento validato: ritorno a `q=hp`, contesto `st/ct/tp`, scheda `articolo.aspx?id=...`, HOME/fallback sicuro e carrello diretto; checkout anonimo/loginrequired preservato. Desktop smoke Germano OK; mobile verificato da Codex almeno su catalogo `st/ct/tp` e smoke Germano OK; side cart/offcanvas non implementato; build/precompile, diff check e secret scan OK.
- Regola QA/ecommerce Germano: per ogni micro-task che tocca UI, catalogo, carrello, checkout, login, sessione o flussi ecommerce, la verifica deve distinguere funzionamento logico, desktop, mobile, anonimo, loggato quando pertinente, percorso reale di click/submit e comportamento ecommerce. Non dichiarare `mobile OK`, `desktop/mobile verificati` o `responsive OK` senza verifica mobile reale; se non verificato, scriverlo. In caso di comportamento incerto prima audit read-only su codice reale, manuali, ONSUS reale e documentazione tecnica, poi fix mirato. Add-to-cart non richiede login: anonimo puo riempire il carrello; login required solo su ordine/checkout/conferma. Backlog aperti: `BUG-ADD-TO-CART-ANON-MOBILE-LOGIN-MESSAGE` (mobile anonimo salva articolo ma `carrello.aspx` mostra `Accedi per inviare l'ordine`, da verificare anche desktop), quantita su `articolo.aspx` e side cart/offcanvas ONSUS. `BUG-CART-QTY-MOBILE-VISUAL` e chiuso da `CART-QTY-MOBILE-VISUAL-FIX-1A`.
- `AccountSidebar.ascx` e `AccountSidebar.ascx.vb` sono la navigazione account condivisa.
- `MiniCart.ascx`, `SiteHeader.ascx`, `SiteFooter.ascx`, controlli home e product card compongono parti UI pubbliche.

### 5.5 Gestione sessione

Session key account note:

- `LoginId`, `LoginID`;
- `LoginEmail`;
- `LoginNomeCognome`;
- `LoginUltimoAccesso`;
- `UtentiId`, `UtentiID`;
- `UtentiTipoId`;
- `DataPassword`;
- `ScadenzaPassword`;
- `Inserimento_User`, `Inserimento_Password`;
- `Login_User`, `Login_Password`.

Nota sicurezza: alcune session key legacy possono contenere dati sensibili o riferimenti a password nei flow registrazione/auto-login; non riportare mai valori reali.

Session timeout web standardizzato a 30 minuti: `web.config` dichiara `sessionState timeout="30"` e `carrello.aspx.vb` non deve abbassare il timeout del carrello sotto questo valore. Il flow carrello intercetta sessione scaduta e redirecta a login con messaggio non tecnico e `ReturnUrl` locale.

Stato verificato per la PR #267: l'autenticazione applicativa dipende da `Session("LoginId")`; il carrello dell'account e persistito nel database e viene recuperato dopo un nuovo login; il cookie annuale conserva soltanto lo username per il prefill e non costituisce autenticazione ne contiene password. Timeout idle e recycle dell'Application Pool non sono ancora certificati e possono ridurre la durata effettiva della sessione InProc. La REV2 non cambia timeout, cookie o configurazione IIS.

### 5.6 Gestione accessi

- Accesso account basato su sessione.
- Pagine account verificano `Session("LoginId")` o varianti legacy.
- `accessonegato.aspx` gestisce accesso negato.
- `logout.aspx` chiude sessione e pulisce dati di carrello collegati.
- Da completare con audit dedicato: session fixation, rigenerazione sessione, CSRF esteso e normalizzazione auth.
- Backlog hardening storico: `AntiCsrfPage` e `KeepStoreSecurity` esistono, ma ogni pagina va verificata prima di dichiararla hardenizzata. Le vecchie patch indicano temi validi da auditare progressivamente: CSRF su postback/state-changing action, output encoding, escaping LIKE, parsing numerico, whitelist, query parametrizzate e messaggi non tecnici. `articoli`, `wishlist` e `rettificaMagazzino` restano superfici da ricontrollare se non consolidate nel ramo attuale.
- Feature flag/kill-switch policy backlog: se in futuro serve un kill-switch deve avere nome semantico, storage controllato, logging/audit, accesso admin-only, protezione CSRF e comportamento server-side. Non usare chiavi `Application` opache, non emettere `Response.Write("<script>")` per controllare feature e non creare tabelle o helper feature flag senza task DB/applicativo esplicito.

### 5.7 Database

- Database MySQL.
- Connection string e credenziali non devono essere riportate.
- Tabelle/view note: `login`, `vlogin`, `utenti`, `utentitipo`, `utentiindirizzi`, `utentirapporto`, `pagamentitipo`, `carrello`.
- Il modello fisico distingue tra database ecommerce cliente/azienda, registry citta/CAP e registry connessioni gestionale.
- Il nome del database cliente/azienda non e fisso: cambia in base al cliente/azienda che utilizza KeepStore.
- Il database ecommerce e condiviso e multi-azienda: `AziendeId=1` = Taikun, `AziendeId=2` = Webaffare. I domini possono usare webroot e `web.config` separati pur puntando allo stesso DB.
- Il contesto azienda dipende da dominio/host e dai dati `Aziende` (`URL1`, `URL2`, dati azienda, logo, listino, `DispoTipo`, configurazioni gateway). Nei test runtime annotare sempre host, azienda risolta e listino quando si verificano pagamenti, promo, logo o dati azienda.
- Nota storica superata da `STOREFRONT-RUNTIME-ASSET-404-1A` REV1: `localhost` non seleziona piu una vetrina quando il database espone piu identita valide. I test multi-storefront devono usare un host mapping coerente con la riga `aziende`; il loopback senza host autorevole fallisce chiuso.

### 5.8 Integrazioni esterne

- PayPal Checkout Orders API v2 REST LIVE-only; credenziali del profilo account e mapping tenant nel DB, senza fallback environment/appSettings o cross-tenant.
- BancaSella legacy.
- Email SMTP configurata da dati azienda/sessione.
- Eventuali integrazioni Amazon/eBay/CheckVat presenti nel codice: da completare con audit dedicato.
- Per PayPal, `pagamentitipo.OnLine=2` identifica il metodo; `paypal_checkout_azienda` e `paypal_checkout_account` autorizzano l'esatta coppia azienda/pagamento. Merchant ID, Client ID, Client Secret e Webhook ID derivano dall'account DB mappato, senza fallback environment/`appSettings`; Client ID o Secret mancanti bloccano il checkout, Webhook ID mancante lascia il webhook non configurato. Il segreto non viene esposto al browser o ai log; la protezione generale a riposo resta separata.
- Taikun e Webaffare possono condividere account, Merchant ID e `CredentialKey`, mantenendo payee/brand separati. Il browser non fornisce nessuno di questi valori.

### 5.8.1 PayPal Checkout Orders API v2 - stato operativo 2026-09-23

- Il runtime PayPal usa esclusivamente REST Orders API v2 LIVE; NVP/SOAP, Express Checkout classico, Sandbox runtime e IPN legacy non fanno parte del percorso attivo.
- paypal_checkout_account contiene il profilo account e i dati DB-driven MerchantId, ClientId, ClientSecret, WebhookId; il runtime non legge credenziali PayPal da environment o appSettings.
- paypal_checkout_azienda lega in modo esatto AziendeId + PagamentiTipoId a un PayPalAccountId, payee email, brand e valuta. Sono supportati sia account condivisi fra aziende sia account distinti.
- Il Client Secret e riservato: persiste nel DB del profilo, non viene inviato al browser, scritto nei log o restituito dalla futura UI gestionale. La cifratura at-rest generale resta un task trasversale separato.
- Il webhook REST della LIVE app e registrato sul listener HTTPS dell'installazione e usa il set esatto: CHECKOUT.ORDER.APPROVED, CHECKOUT.PAYMENT-APPROVAL.REVERSED, PAYMENT.CAPTURE.PENDING, PAYMENT.CAPTURE.COMPLETED, PAYMENT.CAPTURE.DENIED.
- Durante l'attivazione 2026-09-23 l'evento CHECKOUT.PAYMENT-APPROVAL.REVERSED non era esposto nella selezione Dashboard usata dall'operatore ed e stato gestito tramite Webhooks Management API; GET autorevole successivo ha confermato tutti e cinque gli eventi.
- Migration Orders v2 e credenziali DB-driven sono state applicate all'installazione autorizzata; account, mapping e metodi PayPal risultano attivi. OAuth LIVE ha risposto HTTP 200.
- Stato operativo: LIVE CONFIGURED / ENABLED. Il Product Owner ha scelto di non eseguire il pagamento reale di smoke; pertanto non usare LIVE VERIFIED come attestazione di transazione end-to-end.
- Il gestionale desktop resta responsabile dell'handoff ordine interno: alla creazione manuale di un ordine idoneo deve persistire documenti.OrigineOrdine='INTERNO' nella stessa operazione di salvataggio. Nessun backfill storico.

### 5.9 Deployment/staging/live

- Ambiente smoke ricorrente: `https://www.taikun.it/`.
- Pubblicazione server gestita per file puntuali nei task smoke.
- Non modificare runtime, DB o configurazioni senza task esplicito.

### 5.10 Relazione con gestionale KeepStore

KeepStore web condivide dati e contratti con il gestionale. Le modifiche a DB, password, documenti, ordini, pagamento e indirizzi devono considerare compatibilita gestionale e richiedono audit dedicato.

Il gestionale KeepStore usa l'archivio `connessioni` come primo punto di verifica/indirizzamento. Se il controllo e positivo, il gestionale si collega al database cliente/azienda corretto. Sito e gestionale condividono almeno il database cliente/azienda e il registry citta/CAP. Ogni modifica a login, password, utenti, indirizzi, documenti o ordini puo avere impatto anche sul gestionale.

## 6. Struttura cartelle

| Percorso | Scopo | Note | Stato documentazione |
| --- | --- | --- | --- |
| root pagine ASPX | Pagine WebForms pubbliche, ecommerce e account | Include pagine legacy e refactor ONSUS | inizializzata |
| `App_Code` | Helper, moduli, repository e classi VB condivise | Include sicurezza, PayPal, catalogo, SEO | parziale |
| `App_Data` | Dati applicativi ASP.NET | Da audit dedicato | placeholder |
| `App_WebReferences` | Web references legacy | Include CheckVat | placeholder |
| `Bin` | DLL runtime | Dipendenze MySQL, zip, PDF, controlli | inizializzata |
| `Public` | Asset pubblici e UI moderna | Radice template/asset KeepStore | parziale |
| `Public/ui/controls` | User control condivisi | AccountSidebar, header, footer, product card, MiniCart | inizializzata |
| `Public/assets` | CSS/JS/img template KeepStore/ONSUS | Non modificare asset ONSUS originali senza task | parziale |
| `Public/ui/master` | Master UI pubbliche aggiuntive | Da audit dedicato | placeholder |
| `BancaSella` | Flow pagamento BancaSella | Gateway: non toccare senza task | placeholder |
| `Database Taikun` | Materiale DB/dump locale | Non modificare senza task DB | placeholder |
| `Doc` | Documenti legacy/progetto | Da audit dedicato | placeholder |
| `docs` | Documentazione tecnica operativa | Masterplan e blueprint | inizializzata |
| cartelle template/asset ONSUS | Asset e layout di riferimento ONSUS | Presenti sotto `Public`/asset collegati | parziale |

## 7. Mappa pagine ASPX

| Pagina | Code-behind | Scopo | Stato refactoring | Dati principali | Note |
| --- | --- | --- | --- | --- | --- |
| `Default.aspx` | `Default.aspx.vb` | Home pubblica | da completare con audit dedicato | catalogo/home/sessione | Home ecommerce |
| `articoli.aspx` | `articoli.aspx.vb` | Lista/catalogo prodotti | da completare con audit dedicato | articoli, settori, filtri | Catalogo legacy/modernizzato parziale |
| `articolo.aspx` | `articolo.aspx.vb` | Scheda prodotto | stabile funzionalmente dopo PR #196/#197/#198/#199 | prodotto, prezzo, disponibilita, promo/listini | Product detail ONSUS + buy-box unica |
| `carrello.aspx` | `carrello.aspx.vb` | Carrello | stabile UI/indirizzi/Conferma | `carrello`, sessione, login, `utentiindirizzi`, `city_registry` | Gateway/core checkout separati |
| `ordine.aspx` | `ordine.aspx.vb` | Checkout/ordine | da completare con audit dedicato | ordine, pagamento, spedizione | Perimetro sensibile |
| `pagamento.aspx` | `pagamento.aspx.vb` | Pagamento legacy | da completare con audit dedicato | documenti/pagamenti | Perimetro gateway |
| `paypalcheckout.aspx` | `paypalcheckout.aspx.vb` | Orders v2 launcher | READY FOR LIVE CONFIGURATION | create order, documento, tenant | Nessuna chiamata reale senza gate |
| `paypalreturn.aspx` | `paypalreturn.aspx.vb` | Return/capture Orders v2 | READY FOR LIVE CONFIGURATION | get/capture, transaction state | Browser non autorevole |
| `paypalrecheck.aspx` | `paypalrecheck.aspx.vb` | Recheck Orders v2 | READY FOR LIVE CONFIGURATION | Get Order only | Non ripete capture |
| `paypalwebhook.aspx` | `paypalwebhook.aspx.vb` | Webhook REST verificato | READY FOR LIVE CONFIGURATION | firma, EventId, capture state | HTTPS POST only |
| `documentidettaglio.aspx` | `documentidettaglio.aspx.vb` | Dettaglio documento/ordine e conferma post-acquisto | stabile ONSUS + UX conferma | documento, righe, pagamento | Pay Now solo se azione reale; gateway/totali separati |
| `documenti.aspx` | `documenti.aspx.vb` | Lista documenti/ordini | stabile ONSUS account | `sdsTipo`, documenti | Selector dinamico |
| `myaccount.aspx` | `myaccount.aspx.vb` | Dashboard account | stabile ONSUS | profilo, indirizzi, ordini recenti | AccountSidebar |
| `my-account-edit.aspx` | `my-account-edit.aspx.vb` | Profilo account | stabile ONSUS | login/utente/contatti | Salvataggi validati |
| `my-account-address.aspx` | `my-account-address.aspx.vb` | Indirizzi account | stabile ONSUS autonomo | indirizzo fatturazione/destinazioni | Add/edit sedi alternative e predefinito verificati |
| `wishlist.aspx` | `wishlist.aspx.vb` | Wishlist utente | stabile account | wishlist/prodotti | AccountSidebar globale |
| `password.aspx` | `password.aspx.vb` | Cambio password canonico | stabile account | `login.Password`, `DataPassword` | Hash non implementato |
| `cambiapassword.aspx` | `cambiapassword.aspx.vb` | Redirect legacy cambio password | stabile redirect | sessione login | Redirect verso `password.aspx` |
| `datiutente.aspx` | `datiutente.aspx.vb` | Dati utente legacy | legacy | profilo, indirizzi, destinazioni | Errore generico preesistente da audit |
| `login.aspx` | `login.aspx.vb` | Login | mitigato senza hash | `vlogin`, sessione | Messaggio generico, password legacy in chiaro/case-insensitive |
| `registrazione.aspx` | `registrazione.aspx.vb` | Registrazione | mitigata senza hash | `utenti`, `login`, SP legacy | Policy 8-25, no lowercase forzato, no password in email/sessione/URL |
| `registrazioneok.aspx` | `registrazioneok.aspx.vb` | Esito registrazione | mitigato | sessioni post-registrazione | Nessuna password in URL/UI |
| `remind.aspx` | `remind.aspx.vb` | Reset password tokenizzato | fase 1 operativa legacy-compatible | `vlogin`, `login_password_reset_tokens`, email | Email + CF/PIVA, PRG, sent=1 UX, token single-use, hash non implementato |
| `accessonegato.aspx` | `accessonegato.aspx.vb` | Accesso negato/sessione non autorizzata | pagina standard | sessione, `ReturnUrl` locale opzionale | Messaggio non tecnico, CTA login/home, no redirect automatico |
| `logout.aspx` | `logout.aspx.vb` | Logout | legacy semplice | sessione, carrello | Pulisce sessione/carrello |

## 8. Componenti, controlli e moduli

| Componente | Tipo | Scopo | Stato |
| --- | --- | --- | --- |
| `Page.master` | Master page markup | Shell principale frontend | stabile, non modificare senza task |
| `Page.master.vb` | Code-behind master | Theme/sessione/account shell/scadenza password/login legacy/cart | parziale, contiene debiti legacy |
| `AccountSidebar.ascx` | User control | Navigazione account condivisa | validata |
| `AccountSidebar.ascx.vb` | Code-behind controllo | Active/current dinamico, mapping legacy | validata |
| `AntiCsrfPage.vb` | Base page | Token anti-CSRF legato a ViewStateUserKey | esiste, non ereditata dalle auth pages audit |
| `KeepStoreSecurity.vb` | Helper sicurezza | Header/HTTPS helper | da completare con audit dedicato |
| `PayPalCheckoutConfig.vb` | Config PayPal | Mapping DB + segreti deploy risolti fail-closed | READY FOR LIVE CONFIGURATION |
| `PayPalOrdersV2Client.vb` | Client PayPal | OAuth/Create/Get/Capture/Webhook verify REST | test offline |
| `PayPalCheckoutRepository.vb` | Repository PayPal | Config, transazioni e idempotenza tenant-scoped | test offline |
| `PayPalCheckoutSafetyPolicy.vb` | Policy PayPal | HTTPS/host autorevole/no loopback | test offline |
| `PayPalPaymentState.vb` | Stato pagamento | `PP-ORDER` pending / `TXN` completed | test offline |
| `MiniCart.ascx` | User control | Mini carrello/header | da completare con audit dedicato |
| `SiteHeader.ascx` | User control | Header pubblico | da completare con audit dedicato |
| `SiteFooter.ascx` | User control | Footer pubblico: dati dell'azienda solo dall'identita dell'host (nessuna connessione, nessun ripiego sulla sessione); `SiteFooter.ascx.vb` va consegnato insieme; dati societari (ragione sociale, P.IVA, sedi) dal profilo legale dell'identita (`StorefrontCompanyLegalProfile`), mostrati solo se `CompanyId` coincide con l'host; consegna: `StorefrontCanonicalHostPolicy.vb`, `StorefrontSeoTenantContext.vb`, `.ascx`, `.ascx.vb` | verificato in KS-B02A-FOOTER-TRUTH-1A e KS-B02B-FOOTER-LEGAL-1A (2026-11-15) |
| `ProductCard.ascx` | User control | Card prodotto | da completare con audit dedicato |
| `ProductDetailView.ascx` | User control | Vista dettaglio prodotto | da completare con audit dedicato |

## 9. Flussi logici principali

### 9.1 Navigazione pubblica

Da completare con audit dedicato. Include home, header, menu catalogo, ricerca, breadcrumb e footer.

### 9.2 Catalogo prodotti

Da completare con audit dedicato. Pagine principali note: `articoli.aspx`, `articolo.aspx`, controlli product card e menu categorie.

### 9.3 Scheda prodotto

Runtime principale: `articolo.aspx?id=...`, con `TCid` opzionale per varianti taglia/colore. Il code-behind `articolo.aspx.vb` carica il prodotto da `vsuperarticoli`, risolve prezzo/promo in base a listino e `Session("IvaTipo")`, costruisce disponibilita, gallery immagini `Img1`-`Img6`, varianti TC, add-to-cart e moduli commerciali gia esistenti. `Public/ui/controls/ProductDetailView.ascx` resta preview/demo locale e non sostituisce il runtime.

`PRODUCT-DETAIL-SHELL-1A` limita il primo intervento alla shell visuale della scheda prodotto: wrapper scoped `.ks-product-detail-page`, layout desktop a due colonne gallery/info-buy box, gallery contenuta, buy box piu leggibile, descrizione/info ordinate e mobile a colonna. REV1 `PRODUCT-DETAIL-SHELL-1B` allinea font-size, pesi, line-height e spacing della pagina prodotto alla scala ONSUS senza toccare business logic. REV2 `PRODUCT-DETAIL-SHELL-1C` misura i valori reali da `Public/assets/keepstore/product-detail.html` e `Public/assets/keepstore/css/styles.css`, poi li applica come variabili locali scoped in `Public/assets/keepstore/css/product-ui.css`: body pagina 15/24, descrizioni `body-text-3` 14/20, feature/card `body-md-2` 14/22, caption 12/22, titolo prodotto 22/25 peso 600, tab 18/24, prezzo principale 30/36 primary, prezzi card 20/22 testo, nomi card 14/22 secondary/link e CTA 15/24 peso 600. REV3 `PRODUCT-DETAIL-SHELL-1D` completa il confronto computed-style: corregge il prezzo principale KeepStore da peso 700 a 500, riporta le tab mobile a 18px e allinea il margine titolo responsive ai valori ONSUS. REV4 `PRODUCT-DETAIL-SHELL-1E` completa il confronto strutturale: elimina la griglia/card custom sull'area info, ripristina summary trasparente, feature list verticale e buy box ONSUS a larghezza piena nel flow. REV5 `PRODUCT-DETAIL-SHELL-1F` resetta la stratificazione visuale: `articolo.aspx` torna a usare classi ONSUS come struttura primaria, `product-ui.css` viene ridotto a variabili, bridge WebForms minimo e fix runtime sicuri. REV6 `PRODUCT-DETAIL-SHELL-1G` rimuove anche le variabili tipografiche e gli override custom residui su titolo/prezzo/card/tab: `product-ui.css` resta bridge minimo per WebForms, immagini reali, overflow descrizioni, brand testuale e responsive indispensabile. REV7 `PRODUCT-DETAIL-SHELL-1H` nasce dal confronto runtime reale su `https://localhost:8443/articolo.aspx?id=20150`: prima si separa asset failure da CSS failure, poi si proteggono gallery/card da immagini mancanti con placeholder CSS interno e niente alt text lungo, si stabilizzano gallery/thumbs, si applica clamp titolo, prezzo hero, body scoped 15px e contenimento di feature list, tab, card e recently tramite classi sezione dedicate. Il task non cambia logiche di prezzo, promo, disponibilita, TC, quantita, add-to-cart, SEO/JSON-LD, recensioni, carrello, checkout, ordine, recently data source, coupon, gateway, email, auth, DB/schema/SP o asset demo ONSUS.

REV8 `PRODUCT-DETAIL-SHELL-1I` rifinisce solo residui visuali misurati sul runtime reale e aggiorna il cache-bust a `product-ui.css?v=pr196-rev8`: feature list 132px -> 98px, tab desktop 463px -> 311px, tab tablet 752px -> 326px, tab mobile 380px -> 376px, card desktop 404px -> 386px, card tablet 342px -> 324px, card mobile 336px -> 322px. Recently, gallery, thumbs, titolo clamp e prezzo hero restano stabili. Il confronto resta ONSUS statico `http://127.0.0.1:8766/Public/assets/keepstore/product-detail.html` contro KeepStore `https://localhost:8443/articolo.aspx?id=20150`, viewport 1440/791/390. PR #197, `AvailabilityDisplayHelper.vb` e DispoTipo restano separati e non devono entrare nella PR #196.

`PRODUCT-DETAIL-FONT-LOCK-1A` conferma il font reale della scheda prodotto: ONSUS e KeepStore computano `Inter, serif`; `document.fonts.check("15px Inter")` e `document.fonts.check("22px Inter")` sono OK su entrambi i runtime. Il template non contiene `@font-face` locale per Inter: `Public/assets/keepstore/css/styles.css` dichiara lo stack, mentre `Public/assets/keepstore/fonts/font.css` espone solo `MADE Outer` e `UTM Banque`. KeepStore carica gli stessi asset font dichiarati e non deve introdurre Aptos: l'indicazione di Word dopo copia/incolla e considerata fallback dell'applicazione esterna, non prova del font web. Valori desktop di riferimento: area prodotto 15/24, titolo 22/25/600, prezzo hero 30/36/500, body/feature ONSUS 14/20 e KeepStore compatto 13/18 da REV8, tab 18/24/600, card name 14/22 ONSUS e 14/18 KeepStore da REV8, card price 20/22 ONSUS e 18/20 KeepStore da REV8.

Riconciliazione post `GLOBAL-TYPOGRAPHY-ONSUS-AUDIT-1`: il record `PRODUCT-DETAIL-FONT-LOCK-1A` descriveva la famiglia CSS computata e l'esito di `document.fonts.check`, non il font platform realmente disegnato. L'audit CDP successivo ha prevalenza e ha confermato che Inter non e disponibile nel repository e che `"Inter", serif` puo renderizzare Times New Roman. La foundation approvata e quindi Arial; le dimensioni ONSUS riportate nel record storico restano valide e non sono state uniformate.

Regola operativa permanente scheda prodotto: ogni confronto visuale deve usare un URL runtime reale e deve prima distinguere asset/path failure da CSS/layout failure. Non correggere via CSS un problema di file fisico mancante; il CSS deve solo impedire collasso layout e alt text lunghi quando l'asset non carica.

Riconciliazione storica `PDP-TITLE-SHIPPING-INFO-1A`: il finding sul nome prodotto proveniente da `Descrizione1` descriveva il precedente limite CSS di `.product-info-name`; nella stable corrente il titolo PDP resta completo, senza clamp. Il task non e piu il prossimo runtime e la sua chiusura non autorizza una dichiarazione di full PDP parity.

Contratto shipping PDP corrente (`PDP-COMMERCIAL-INFO-SHIPPING-1A`, branch `task/pdp-commercial-info-shipping-1a`): base `f32e3b1e0153cc8931c2fe282f78da489983ceb8`, implementazione `afc4c72c148984ba729c6cb20de38161dc56e2b4`, REV1 IVA/stable `91cbc10b3b343217e18c5a9a6707b72997467b00`, merge fast-forward only senza merge commit e smoke Germano A. `div.shipping-to` mostra esclusivamente informazioni reali KeepStore e non duplica Codice, EAN o Marca. La spedizione gratuita valida per `SpedizioneGratis_Listini`, `SpedizioneGratis_Data_Inizio` e `SpedizioneGratis_Data_Fine` ha priorita; altrimenti `ProductShippingRateResolver` risolve server-side da `vvettoricosti`/`vettoricosti` tutte le tariffe del singolo articolo compatibili con peso e azienda. Restano obbligatori `AziendeId`, `Abilitato=1`, `Web=1`, `Promo=0`, costo positivo, nessuna soglia dipendente dall'ordine, prima fascia `PesoMax` compatibile e ordinamento esistente. Le prime due opzioni sono visibili, le ulteriori in disclosure; ogni voce espone logo valido, descrizione e prezzo. Nessuna tariffa applicabile produce il fallback neutro, mai `0,00 €`, vettori inventati o immagini rotte.

Il record precedente `Spese di spedizione calcolate nel carrello.` e storico autentico ma superato. La PDP ora anticipa le tariffe reali applicabili al singolo articolo e al suo peso; il carrello resta fonte di verita per composizione completa dell'ordine, destinazione, promozioni, metodo selezionato e costo definitivo. Per questo resta visualizzata la frase `Le opzioni e il costo definitivo vengono mostrati nel carrello.` Non inventare tempi 24/48 ore, data consegna, destinazione, soglie o localita.

Contratto IVA tariffe PDP: la prima implementazione leggeva impropriamente `vettori.Iva`; REV1 usa lo stesso contratto del carrello. Con `IvaTipo=1`, `DisplayCost = CostoFisso`; negli altri casi `DisplayCost = CostoFisso * ((Iva_Vettori / 100) + 1)`. `Iva_Vettori` deriva dalla sessione inizializzata dalla master, inclusa IVA utente/esenzione personalizzata. Se manca, e negativo o non e valido il resolver restituisce nessuna tariffa e lascia attivare il fallback neutro, senza assumere IVA zero.

Informazioni commerciali chiuse nello stesso micro-task: `Visite` e dentro `Informazioni prodotto` e incrementa con query parametrizzata solo al primo GET valido dell'articolo nella sessione, escludendo postback, refresh successivi e prefetch; una nuova sessione conta normalmente. Garanzia sintetica da `Mesi`/`Garanzia`, dettagli reali da `NormeGaranzia` in disclosure accessibile, HTML encoding e `—` per dati mancanti. Prezzo di Listino da `ListinoUfficiale` netto, mostrato netto con `IvaTipo=1` o con reverse charge/IVA utente/IVA articolo negli altri casi, senza sostituirlo col prezzo vendita o simulare sconti. `articoli.Peso` e verificato in Kg e mostrato soltanto se positivo e valido.

Sicurezza logo vettore: root `/Public/assets/images/vettori/`, solo basename DB, estensioni whitelist, verifica fisica e rifiuto di traversal, URL esterni e schemi; fallback testuale se il logo non e valido. Asset nominativamente tracciati: `LICCARDI.png`, `sda.jpg`. Altri loghi locali non tracciati sotto la stessa directory vanno preservati e non autorizzano il commit dell'intera cartella. Manifest runtime complessivo: `App_Code/ProductShippingRateResolver.vb`, i due loghi autorizzati, `Public/assets/keepstore/css/product-ui.css`, `articolo.aspx`, `articolo.aspx.vb`.

Verifiche concluse: precompile ASP.NET Framework 4.8, HTTP essenziali, coincidenza dati DB/rendering, visite sessione/refresh/postback/prefetch, spedizione gratuita/fallback, viewport reali `1365`, `768`, `430`, `390`, `360px`, assenza overflow, diff check e secret scan OK. Questo micro-task chiude soltanto informazioni commerciali e shipping PDP: `articolo.aspx` e il catalogo non sono dichiarati completi; side cart/offcanvas resta roadmap separata.

La visualizzazione disponibilita passa dal helper centrale `App_Code/AvailabilityDisplayHelper.vb`, alimentato dai dati articolo gia disponibili e da `Session("DispoTipo")`, che riflette `Aziende.DispoTipo`. Il valore `1` espone lo stato sintetico con pallino; il valore `2` espone sempre `Disponibili`, `Impegnati`, `In arrivo` e lo stato finale. La migrazione trasversale a HOME, catalogo/ProductCard, PDP e carrello e stata accettata in `STOREFRONT-AVAILABILITY-PRESENTATION-1A`; il contratto corrente completo e in `5.2.2`. Questa riga sostituisce il precedente stato storico che indicava la sola PDP come prima applicazione.

Per la scheda prodotto, `Disponibilita` visualizzata non deve dipendere dal campo aggregato quando questo e zero ma `Giacenza` e positiva: il display numerico deve preservare la semantica legacy `Giacenza` come disponibilita esposta, `Impegnata` come impegnati e `InOrdine` come arrivi. La label `In Arrivo` deve avere tooltip accessibile e fallback `title` solo quando `InOrdine > 0`, con testo indicativo sui 7/14 giorni lavorativi e senza promettere date certe. Le offerte articolo di dettaglio possono essere renderizzate tramite helper read-only dedicato da `voffertedettagli`, senza immagini legacy `Public/Images/`, senza modificare il calcolo carrello/add-to-cart e senza introdurre logiche nuove di prezzo ordine.

Le offerte/promo scheda articolo devono essere filtrate per listino: articolo collegato, listino corrente nell'intervallo `DaListino`-`AListino` e finestra `DataInizio <= oggi <= DataFine`. **Aggiornamento 2026-12-08 (`PROMO-OFFER-BY-LISTINO-1A`, decisione PO):** non si filtra piu per `offerte.AziendeId` (azienda che ha creato l'offerta nel gestionale): un'offerta vale su ogni sito dello stesso DB il cui listino rientra nell'intervallo, come il sito vecchio; l'azienda risolta resta obbligatoria (senza contesto azienda nessuna offerta) e il cliente riservato `UtentiId` resta del solo suo account. Il test ufficiale PR #198 e `articolo.aspx?id=12384`: con dati validi al 25/06/2026 mostra `MULTIPLI 10 PZ. 36,00 euro`, `MINIMO 1 PZ. 12,20 euro`, `MULTIPLI 5 PZ. 9,76 euro`, sconto `-76%` e date `25/06/2026-31/07/2026`. Home, catalogo, product card, carrello, `cart_add.aspx` e `ordine.aspx` restano micro-task separati.

REV3 PR #198 aggiunge una guardia di contesto solo per scheda articolo: prima del caricamento prodotto, `articolo.aspx.vb` rilegge da `Aziende` il contesto del dominio corrente e riallinea `AziendaID`, `Listino`, `IvaTipo` e `DispoTipo` senza hardcodare host o prezzi; sugli utenti loggati non forza un listino diverso se la sessione utente ne ha gia uno valido. `ProductPromotionDisplayHelper` continua a preferire `voffertedettagli`; se la vista non restituisce righe, puo usare come fallback le colonne `Offerte*` delle sole righe `vsuperarticoli` dell'articolo/listino corrente, con date valide e senza query generiche su altri articoli/listini. Nei test su DB live il numero `Disponibilita` non e fisso: si accetta il valore corrente del DB, mentre con `DispoTipo=2` le righe `Disponibilita`, `Impegnati`, `In Arrivo` restano obbligatorie.

REV4 PR #198 mantiene la stessa logica numerica/promo e corregge solo la resa UI di `In Arrivo`: il testo lungo di spiegazione non deve essere renderizzato come blocco fisso nella buy-box, ma come tooltip scoped agganciato a un trigger compatto accessibile (`title`, `aria-label`, `data-tooltip`) accanto alla riga `In Arrivo: 2`. Nessun cambio a home, catalogo, product card, carrello, `cart_add.aspx`, ordine, DB/schema/SP, gateway, email o auth.

Chiusura finale scheda articolo: merge commit PR #199 `94c328c16f172b352bc1a5a99915dcc56b766c50` su `frontend-rebuild`; PR #196, PR #197, PR #198 e PR #199 sono chiuse/mergeate. La scheda articolo `articolo.aspx?id=12384` e la variante `articolo.aspx?id=12384&TCid=-1`, con riferimento legacy `https://www.webaffare.it/articolo.aspx?id=12384&TCid=-1`, sono il riferimento per layout ONSUS, `Aziende.DispoTipo`, disponibilita legacy numerica, promo/offerte/listino, deduplica buy-box e tooltip `In Arrivo`. Regola campo: usare sempre `DispoTipo`, mai `DispTipo`; `1` = sintetico/pallini, `2` = numerico. Con `DispoTipo=2` il comportamento validato e `Disponibilita: 9`, `Impegnati: 3`, `In Arrivo: 2`, stato `Disponibile` verde; il valore `9` dipende dal DB live corrente dopo fatturazione. Tooltip `In Arrivo`: icona info reale inline SVG, nessun asset immagine aggiunto, fallback `title`/`aria-label`/`data-tooltip`, desktop/mobile OK e nessuna copertura di prezzo/CTA. Regola visuale PR #199: la zona alta `.infor-center` resta informativa/anagrafica e non ripete prezzo, stock o promo; la buy-box `.tf-product-info-choose-option` e l'unica fonte visuale commerciale per prezzo, disponibilita, promo/offerte, quantita e CTA. Promo Webaffare: listino 10, prezzi IVA inclusa, prezzo listino `40,00`, prezzo standard `40,00`/`36,00`, prezzo finale `9,76`, sconto `76%`, `MULTIPLI 10`, `MINIMO 1`, `MULTIPLI 5`, date `25/06/2026-31/07/2026`, promo scadute escluse. In multi-azienda le offerte devono restare filtrate per `AziendeId`, listino e data: nessuna promo puo attraversare aziende/listini nello stesso DB. Home, catalogo, product card, carrello, `cart_add.aspx`, ordine, DB/schema/SP, gateway, email e auth restano fuori scope PR #198/#199; `Public/assets/images/articoli/` non tracciata resta esclusa.

`CART-PROMO-PRICE-REVALIDATION-1A` centralizza la revalidazione prezzi promo/listino prima della conferma ordine tramite `CartPriceRevalidationHelper`: il prezzo salvato in carrello viene confrontato con `vsuperarticoli` per listino corrente, TC, quantita, promo attiva, date, minimo/multipli, IVA utente/reverse charge ed esenzione. Dal 2026-12-08 (`PROMO-OFFER-BY-LISTINO-1A`) la promo vale per listino su ogni sito dello stesso DB, senza confronto con `AziendeId` dell'offerta; se il contesto azienda manca resta il prezzo base. Se il prezzo cambia o non e piu disponibile, il carrello viene aggiornato e l'utente deve ricontrollare e riconfermare; `ordine.aspx` ripete la guard prima di `Carrello_Documento`, bloccando documento, gateway, email e svuotamento carrello. Add-to-cart, Home/catalogo/scheda prodotto, DB/schema/SP, gateway core, email/template e auth restano fuori scope.

`PROMO-OFFERS-LEGACY-DISPLAY-1A` / PR #204 rende `ProductPromotionDisplayHelper` la fonte visuale condivisa per il display offerte promo su scheda articolo, catalogo/product card e carrello, senza cambiare il calcolo prezzi ordine. La fonte preferita resta `vOfferteDettagli`; il fallback a `vsuperarticoli` e ammesso solo per righe dell'articolo/listino/azienda corrente e date valide. Il display deve mostrare offerte complete e leggibili senza duplicare prefissi (`PROMO PROMO`), senza orario nelle date, senza path legacy `Public/Images/` e senza alterare JSON-LD del prezzo principale. Caso riferimento Webaffare `id=12384`: hero qty 1 `12,20`, miglior prezzo promo `9,76`, sconto `-76%`, offerte `MULTIPLI 10`, `QUANTITA/MINIMO 1`, `MULTIPLI 5`, validita `25/06/2026 - 31/07/2026`.

`CART-SUMMARY-VAT-CONSISTENCY-1A` / PR #205 stabilisce che il riepilogo carrello visibile `Totale articoli` deve derivare da `TotaleMerce`, cioe dalla stessa base visuale delle righe prodotto, e non da `lblImponibile`. Per anonimi/Webaffare e contesti IVA inclusa il subtotale resta lordo/IVA inclusa; per `IvaTipo=1` resta preservata la vista netta/IVA esclusa storica. Il fix e limitato al riepilogo UI e non modifica prezzi unitari, promo, `cart_add.aspx`, `ordine.aspx`, `Carrello_Documento`, DB/schema/SP, gateway, email/template o auth.

Chiusura promo/carrello/IVA: PR #204 merge commit `daae01b0ab0cf2e52afc685c047ddd45779fad89`, PR #205 merge commit `1d87f083f488f06acbdd38b617ee8f7d68f276a0`, smoke conclusivo `FINAL-SMOKE-PROMO-CART-VAT-1A = A`. Quantita test carrello: 1 = `12,20`, 3 = `36,60`, 5 = `48,80`, 10 = `97,60`. Eventuali retest mobile reale, PayPal ON-LINE, casi IVA esclusa con fixture certe e anomalie documento dettaglio restano backlog separati, non regressioni del blocco chiuso.

`CART-TCID-DATABINDING-ERROR-1A` / PR #208 stabilizza il binding carrello su `TCId`: `carrello.aspx` deve usare `Eval("TCId")` nei template e selezionare esplicitamente `vcarrello.TCId` nelle `SqlDataSource` dichiarative che alimentano righe carrello e riepilogo checkout. Il parametro URL storico resta `TCid` per compatibilita (`articolo.aspx?id=...&TCid=...`), ma il nome colonna/binding runtime e `TCId`. Il fix elimina l'errore `DataRowView` senza proprieta `TCid` su refresh/F5 o datasource in condizioni particolari; non modifica `carrello.aspx.vb`, `ordine.aspx`, prezzi, promo, IVA/totali, DB/schema/SP, gateway, email, auth o asset. Test validati: carrello vuoto HTTP 200, articolo `12384&TCid=-1` HTTP 200, refresh senza errore, ordine solo protezione/redirect, PR #204 e PR #205 non regredite; merge commit stabile `3cf52876ecec1033fdde3ab51d13a7c4a25390f9`.

`CART-TAGLIA-DATABINDING-ERROR-1A` / PR #212 estende la stessa regola ai campi `taglia`/`colore` usati dalle righe carrello: se un template contiene `Eval(...)`, ogni `SqlDataSource` dichiarativa che puo alimentarlo deve esporre il campo con lo stesso alias. In `carrello.aspx`, `gvArticoliGratis` e `Repeater1` leggono `Eval("taglia")` e `Eval("colore")`; `sdsArticoli` e `sdsArticoli_Spedizione_Gratis` devono quindi selezionare `taglie.descrizione AS taglia` e `colori.descrizione AS colore` tramite `LEFT OUTER JOIN` su `articoli_tagliecolori`, `taglie`, `colori`. I join devono restare LEFT per non eliminare righe senza varianti, compreso `TCid=-1`. In caso di nuovi errori `DataRowView` del carrello, auditare prima tutti gli `Eval(...)` contro le datasource effettive, senza riaprire PayPal/gateway o intervenire su DB/schema/SP se la causa e solo un campo non esposto dal datasource. PR #212 merge commit `7c6febc951d2476ac0fd5fc121b7387f3f04a8ce`; smoke post-merge su `carrello.aspx`, `loginrequired=1`, refresh/F5, sessione isolata e articolo `12384&TCid=-1` OK; prezzi, promo, IVA/totali, ordine, gateway, email/auth e header PR #210 invariati.

`CART-LOGINREQUIRED-FAST-PATH-1A` / PR #215 stabilisce la regola fast-path per `carrello.aspx?loginrequired=1#ksCartLoginRequired`: quando il parametro `loginrequired=1` arriva con `LoginId <= 0`, la pagina deve mostrare solo `pnlLoginRequired` e saltare configurazione/binding del carrello completo (`ConfigureCartDataSources()`, `FillTableInfo()`, promo, spedizioni, pagamenti, riepiloghi). Questo evita il timeout dopo inattivita/sessione scaduta/F5 senza aumentare il timeout ASP.NET e senza usare `Response.End`. La guard non deve attivarsi per utenti loggati o flussi carrello normali: la prima versione basata solo sul parametro era troppo ampia. Il bug e separato dai DataBinding `TCId`, `taglia` e `colore`: qui il problema era carico inutile su datasource/binding non necessari mentre l'utente era anonimo. PR #215 merge commit `0b925a0935398021f3b653ca2efdf27373507d7a`; smoke post-merge e conferma manuale utente dopo inattivita OK, nessun timeout, nessun errore tecnico, articolo `12384&TCid=-1`, Home/catalogo/scheda articolo OK. Runtime locale lento resta backlog performance separato; compare PR #214, header PR #210, prezzi/promo/IVA/totali, ordine/checkout/gateway, PayPal, email/auth e DB/schema/SP non sono stati modificati.

`CART-STALE-SESSION-F5-TIMEOUT-1A` / PR #220 completa la protezione timeout del carrello per il caso generale `carrello.aspx` normale dopo sessione scaduta/stale e refresh/F5. La differenza da PR #215 e obbligatoria: PR #215 riguarda solo `carrello.aspx?loginrequired=1`, mentre PR #220 intercetta il GET normale prima dei binding pesanti. La regola tecnica e: in `Page_Load`, `IsStaleLoggedCartSessionRequest()` deve scattare solo senza login valido e senza parametro `loginrequired=1`; il fast-path mostra il pannello login-required esistente senza redirect, evita loop, preserva utente loggato e carrello anonimo normale, e ritorna prima di `Aggiorna_Prezzi_Carrello()`, `ConfigureCartDataSources()` e `FillTableInfo()`. I repeater/summary devono avere `DataSourceID` scollegati nel fast-path. PR #220 merge commit `f214063059ae4742e082a41b6f67c452cb0fe32c`; smoke Codex: HTTP 200 su `carrello.aspx`, `carrello.aspx?loginrequired=1`, simulazione stale senza timeout, precompile/diff/secret OK. Smoke reale Germano dopo login, oltre 5 ore di inattivita e F5: OK, pannello "Accedi per inviare l'ordine", nessun `[HttpException: Timeout della richiesta]`. Nessun cambio a DB/schema/SP, web.config, gateway/PayPal, ordine/checkout, prezzi/promo/IVA/totali, search/AI, header/compare, CSS/JS o asset.

`COMPARE-TRIGGER-NORMALIZE-SMOKE-1A` / PR #214 chiude la normalizzazione dei trigger compare non-ProductCard. Il sistema compare esiste gia come componente client-side: offcanvas globale `#compare`, pagina `compare.aspx`, `keepstore-product.js`, `localStorage` con chiave `ks_compare_products`, limite/deduplica prodotti e ProductCard gia allineata. La regola operativa e seguire il pattern ONSUS verificato (`href="#compare"`, `data-bs-toggle="offcanvas"`, offcanvas `#compare`, icona `icon-compare1`) e aggiungere sui trigger custom non-ProductCard anche `data-bs-target="#compare"` e `aria-controls="compare"`, preservando classi, `js-ks-compare` e `data-ks-*` prodotto. PR #214 merge fast-forward `0c4738d33880bf2bbfbfb5d8fd5116e4adc61446`; file modificati solo `Default.aspx.vb`, `Public/ui/controls/SiteHeader.ascx`, `articolo.aspx`. Non modificati ProductCard, JS, storage key, `compare.aspx`, carrello/ordine, fast-path PR #215, header catalog PR #210, DB/schema/SP, gateway/email/auth o PayPal. Validazioni: PR rebased su `frontend-rebuild`, mergeability GitHub true, merge-tree OK, build/precompile OK, `git diff --check` OK, secret scan OK, smoke HTTP 200 su home/catalogo/scheda/compare/carrello/loginrequired, nessun errore `TCid`/`taglia`/`colore` o timeout. Conferma manuale utente OK su home/catalogo compare prodotto, scheda articolo compare, mobile `Confronta prodotti`, `compare.aspx`, carrello normale e carrello `loginrequired`. Futuri miglioramenti grafici/commerciali di `compare.aspx` restano backlog dedicato e devono partire da ONSUS/componenti esistenti, senza riaprire questa normalizzazione.

Backlog successivo non immediato: ulteriori evoluzioni ecommerce, SEO, AI search, cross-sell, upsell, bundle o polish grafico generale vanno trattate come moduli dedicati con dati reali; non riaprire scheda articolo, promo display o riepilogo carrello per micro-rifiniture non bloccanti.

### 9.4 Carrello

**Recupero consenso checkout — SOURCE INTEGRATED #379, 2026-10-23**

PR #379 MERGED/CLOSED a `4458835840a966e86a14f9aeaeeaba4a8c7b0dcd`, review A 5625709899 e [closeout 6360804153](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/379#issuecomment-6360804153), FF-only, main invariato. Le prove seguenti conservano i limiti sintetici, senza nuova certificazione operativa o deploy.

`CHECKOUT-CONSENT-RECOVERY-1A`, base #378 `b1b2b9d8...`, modifica solo `carrello.aspx` nel runtime. Il contenitore stabile `ksTermsConsentFeedback` conserva il Label nativo esistente e permette il feedback anche se quel Label non viene renderizzato (`Visible=false`). Al tentativo senza consenso la funzione esistente aggiorna il testo, aggiunge quel solo riferimento ad aria-describedby preservando le altre descrizioni, imposta aria-invalid e focalizza l'input statico `chkTermsConsent` reale. Selezionare la casella cancella immediatamente il messaggio e gli attributi gestiti, senza submit; deselezionarla non anticipa un nuovo errore. Un solo listener change delegato al document, protetto dalla reinizializzazione, segue i nodi spostati da `checkout-ui.js` e i controlli sostituiti; nessuna nuova registrazione per ogni nodo o endRequest.

La validazione client restituisce ancora false sul consenso mancante e true dopo l'unica chiamata allo spinner sul caso valido. Nessun nuovo trasporto, invio, retry o motore di validazione. `TermsConsentAccepted()`, `cvCheckoutTerms`, codice ordine, servizi, callback e JS/CSS esterni restano invariati; senza JS il server continua a imporre il consenso. Checkbox inizialmente non selezionata e link/testi legali identici. System.Web materializza CheckBox, Label (presente/omesso) e LinkButton; il metodo VB originale del consenso e compilato ed esercitato su null/false/true. Chrome usa script/CSS reali con dispatcher/postback/endRequest e layout sintetici: non certifica lifecycle completo, gruppo validator in una richiesta reale, PRG/sessione, ordini o pagamenti. [Design Gate, evidenze e recupero](KEEPSTORE_MASTERPLAN_OPERATIVO.md#checkout-consent-recovery-1a--2026-10-23). CI NON CONFIGURATA; CONSEGNA SERVER SOSPESA.

**Closeout #378 — SOURCE INTEGRATED:** PR MERGED/CLOSED a `b1b2b9d8e27a2a9b42a44d2f99f9b820cb563cc4`, review 5625210141 e [closeout 6359960602](https://github.com/KeepStoreAdmin/KeepStore3.0/pull/378#issuecomment-6359960602), FF-only e main invariato. Il titolo candidato sotto e storico; nessuna nuova esecuzione delle prove #378 o certificazione operativa.

**Avvisi critici checkout — candidato SOURCE ONLY 2026-10-23**

`CHECKOUT-CRITICAL-NOTICES-VISIBILITY-1A`: `pnlCartPriceRevalidation`, `pnlCheckoutSubmitError` (compresa `vsCheckoutSubmit`) e `pnlOrderInventoryAvailability`, con ancora `ksCartStockError`, sono fratelli di `pnlCartRecovery` nella prima `.container` del carrello. Non dipendono da wrapper di righe, summary o pannelli degli step; il server continua ad autorizzarne il rendering tramite gli stessi Visible. Il riposizionamento mantiene il contenuto, codifica server, identita dei controlli, ValidationGroup e ruoli ARIA originali. I due pannelli gia focusabili conservano ID statico e tabindex; l'avviso condizioni non riceve nuovi contratti di focus. Nessun CSS, JS, servizio o code-behind modificato.

La premessa del mandato va distinta dall'evidenza: alla base `d7596e65...` i tre pannelli erano gia fratelli esterni a `CartItemsWrap`, annidati nella colonna `.ks-cart-stage-products`; il CSS esaminato non nasconde quella colonna. Non e quindi dimostrata una regressione da padre nascosto; il batch rende esplicita la zona comune autorizzata. Test sorgente/render System.Web Panel e Chrome offline sui tre step sono sintetici; non certificano lifecycle WebForms, sessioni/PRG, servizi ordini/pagamenti, MySQL o IIS. Dettagli, Design Gate, limiti e rollback nel [Masterplan](KEEPSTORE_MASTERPLAN_OPERATIVO.md#checkout-critical-notices-visibility-1a--2026-10-23). CONSEGNA SERVER SOSPESA.
**MiniCart quantita e continuita — #377 SOURCE INTEGRATED 2026-10-23**

`MINICART-QUANTITY-CONTINUITY-1A`, base #376 SOURCE INTEGRATED `f744df72e8e49295f07bd6d4f5d475321383173d`, estende il drawer `#ksMiniCartCanvas` esistente, senza un nuovo carrello o endpoint. L'editor con Aggiorna ammette solo quantita intere 1..9999 per una singola riga standard supportata e univoca per articolo/TCId; quantita frazionarie, righe speciali, chiavi duplicate o dati commerciali non supportati restano leggibili e rimandano al carrello completo. `Prodotto_Gratis` esprime la spedizione gratuita, non dimostra da solo che il prodotto sia un omaggio da escludere. Articolo e TCId sono quelli reali della riga; rimozione distinta e minimo 1, senza conversioni commerciali nel browser. Campo a riga singola (textarea/inputmode numerico), senza validazione HTML che blocchi altri submit del form comune e senza invio implicito di un altro articolo/Svuota alla pressione Invio senza JS. Con enhancement Invio aggiorna la riga; il fallback nativo usa Aggiorna esplicito e il cart-set server verifica interezza/range. L'apertura del drawer dipende dal Bootstrap esistente; il test senza JS materializza un drawer gia visibile.

La mutazione riusa `CartMutationIdempotencyService.BuildNativeSetActionValue`, POST `cart_add.aspx` operazione `cart-set` e `CartMutationService.SetStandardProductQuantityForCurrentOwner`, con CSRF/RequestId e redirect nativo 303 senza JS. Il nuovo script e progressive enhancement: valore invariato non invia POST; busy state blocca doppio click; dopo la POST same-origin richiede GET `cart_state_async.aspx`, valida lo snapshot e verifica l'esatta quantita articolo/TCId, quindi usa `KeepStoreCartStateApi.applyAuthoritativeResponse` per MiniCart e contatori. Non riusa `cart_quantity_async.aspx`, non ricalcola prezzi/totali e non ritenta automaticamente POST con esito incerto. HTTP riuscita o valore digitato non provano il successo; errore/timeout/risposta invalida rimangono distinti dall'aggiornamento confermato. Focus sul controllo corrispondente, scroll e shell Bootstrap sono preservati; le nuove label/status non sostituiscono le validazioni server.

L'anteprima conserva massimo dieci righe; il conteggio completo da `CartAuthoritativeReadModel.GetAllItems`, meno le righe mostrate, determina il messaggio di altri articoli nel carrello completo. Contatori e totale rimangono relativi all'intero carrello, senza query per riga o secondo read model. Body scrollabile e footer separato, controlli almeno 44px e reflow mobile-first mantengono accessibili le CTA. Il rendering usa il modello gia cached nella richiesta; budget del singolo aggiornamento una POST + un GET, nessuna mutazione ottimistica o polling.

Cart business logic, ownership, login/sessione, checkout/ordine/pagamenti, prezzo/listino/IVA/promo/stock e DB restano invariati. [Manifest, Design Gate, evidenze e rollback](KEEPSTORE_MASTERPLAN_OPERATIVO.md#minicart-quantity-continuity-1a--2026-10-23): prove sintetiche/browser/precompile nei rispettivi limiti, non attestazione MySQL/IIS/tenant reali. PR #377 SOURCE INTEGRATED a `d7596e65d96d0843f98623fa773b92f525a6524f`, review 5622259243 e closeout 6353925667; CI NON CONFIGURATA, CONSEGNA SERVER SOSPESA. Nessuna nuova risorsa o destinazione autorizzata e nessuna riapertura HOME/F01.

Le mutazioni standard single-item e batch convergono nel motore tipizzato `CartMutationService`. Il batch valida e pianifica integralmente prima del DML, ordina e blocca deterministicamente per owner, risolve il contratto commerciale nella stessa transazione `Serializable` e conclude con commit unico o rollback totale. Le integrazioni correnti includono catalogo, wishlist, bundle PDP, `aggiungi.aspx` e rettifica magazzino nei rispettivi perimetri; owner e listino restano sempre server-side. I percorsi transazionali inclusi applicano il contratto retry chiuso in `2.3.4`; l'idempotenza `Session`/`InProc` protegge i replay nel runtime corrente, ma la persistenza oltre recycle/web farm/piu nodi resta da auditare separatamente.

`carrello.aspx` e modernizzato sul layout ONSUS per UI carrello, scelta indirizzo, add/edit indirizzi alternativi inline e step finale `Conferma`. Gli indirizzi inline restano collegati a `utentiindirizzi`; il lookup CAP/citta/provincia usa `city_registry` con query parametrizzate, citta/provincia bloccate quando il CAP e riconosciuto e gestione multi-citta tramite dropdown. Quando il form add/edit indirizzo e aperto, il checkout entra in stato lock: stepper, procedi ordine, conferma/gateway, righe carrello, quantity stepper `+/-`, input quantita, coupon, cambio indirizzo, spedizione e pagamento sono bloccati lato UI e lato server finche l'utente salva o annulla. Il carrello espone un solo riepilogo visibile `Riepilogo ordine`; le label tecniche legacy restano non visibili e alimentano il riepilogo finale. Lo stepper superiore consente navigazione controllata tra carrello, spedizione/checkout e conferma senza avviare gateway. L'avvio ordine/gateway resta consentito solo dallo step `Conferma`. Gateway core, costi, totali, IVA, spedizione e schema DB non sono stati modificati.

I campi input del checkout devono rispettare le lunghezze reali dei contratti DB/procedure prima di creare documenti o avviare gateway. Per le note ordine web il contratto operativo e `carrello_Documento.pNoteSpedizione VARCHAR(255)`, poi salvato in `documenti.NoteEsterne`: la UI deve impostare limite/hint coerente e il server deve bloccare valori oltre 255 caratteri prima della stored procedure, senza troncamento silenzioso. Gli errori DB come `Data too long` non devono essere esposti all'utente finale; usare messaggi specifici per validazioni note e messaggi generici non tecnici per errori imprevisti.

Il consenso alle condizioni di vendita nel riepilogo finale checkout deve essere esplicito tramite checkbox non preselezionata, con link a `condizioni-vendita.aspx` e blocco sia client-side sia server-side. Senza consenso non devono essere creati ordine/documento, gateway o email e il carrello deve restare preservato. La pagina `condizioni-vendita.aspx` legge il testo da `Aziende.Condizioni_vendita` con query parametrizzata e non modifica DB/schema.

Durante lo step checkout, il wrapper principale del carrello `CartItemsWrap` deve essere nascosto lato UI per evitare doppio rendering con shell checkout e riepilogo laterale; torna visibile nello step carrello. Il fix `CART-LEGACY-DUPLICATE-AUDIT-FIX-1A` / PR #186 e solo di visibilita UI in `carrello.aspx.vb` e non modifica `ordine.aspx.vb`, `Carrello_Documento`, DB/schema/SP, gateway, email/template, prezzi/IVA/totali/righe, note ordine o consenso condizioni.

Il blocco carrello/checkout UI e chiuso con smoke manuali A su PR #185 e PR #186: `addresserror=1` mostra un solo messaggio indirizzo generico non tecnico; in carrello normale resta una sola lista prodotti e in checkout non compaiono due carrelli/listati prodotti. Scelta indirizzo, note ordine, consenso condizioni, pulsanti checkout/conferma, riepilogo, prezzi/IVA/totali/righe, ordine/gateway/email e DB/schema/SP restano invariati; nessun ordine reale, gateway reale o email live sono stati prodotti dagli smoke.

`CART-RECENTLY-VIEWED-1A` introduce un blocco `Visti di recente` / consigliati in carrello e nello step checkout, allineato ai riferimenti ONSUS `shop-cart.html` e `checkout.html`. La sorgente dati resta reale e locale: session/cookie `ks_recent*` gia popolati dalla scheda prodotto/home, query su `vsuperarticoli`, massimo 8 prodotti, esclusione degli articoli gia presenti nel carrello, immagini risolte dagli helper moderni e CTA solo `Vedi prodotto`. Se non ci sono prodotti recenti validi il blocco resta nascosto; non sono ammessi prodotti statici demo, asset ONSUS hardcoded o add-to-cart diretto in questa fase. Lo step `Conferma` resta senza raccomandazioni per non distrarre dalla CTA finale. DB/schema/SP, prezzi/IVA/totali/righe, spedizione/pagamento, ordine/gateway, email/template, auth/sessioni/cookie e PR #191/coupon restano fuori scope.

REV2 `CART-RECENTLY-VIEWED-1B` rende il modulo commercialmente affidabile: se i recenti reali `ks_recent*` non producono righe visibili, `carrello.aspx.vb` usa un fallback read-only su `vsuperarticoli` correlato agli articoli nel carrello per categoria, tipologia, marca e settore. Il fallback mostra `Potrebbe interessarti anche`, resta massimo 8 item, esclude sempre gli articoli gia in carrello e usa gli stessi helper immagine/prezzo/URL della sezione recenti. In assenza di dati reali anche dal fallback, il modulo resta nascosto senza statici ONSUS, immagini demo o add-to-cart diretto.

REV3 `CART-RECENTLY-VIEWED-1C` stabilizza il rendering del modulo: il markup non usa piu le classi prodotto globali ONSUS dentro il carrello, ma solo wrapper/card scoped `ks-cart-recommendations` e `ks-cart-recommendation-*`. La griglia e esterna al Repeater e il `PlaceHolder` resta visibile solo dopo binding con almeno una riga, quindi non devono comparire header/testi senza card. Le immagini sono contenute in box fisso con `object-fit: contain`; desktop 4 colonne, tablet 2 e mobile 1.

REV4 `CART-RECENTLY-VIEWED-1D` elimina il Repeater e rende server-side l'intero modulo consigliati dentro un solo host `RecommendedProductsPanel` + `RecommendedProductsHtml`. Header, microcopy, griglia e card vengono emessi solo se esiste almeno una card valida; in caso contrario il modulo resta completamente nascosto. La pipeline resta recenti reali, fallback correlati al carrello e, solo se entrambi vuoti, fallback catalogo reale leggero da `vsuperarticoli`, sempre con esclusione degli articoli gia in carrello, immagini helper moderne e CTA `Vedi prodotto`. Step 1 e 2 possono mostrare le raccomandazioni, step `Conferma` e carrello vuoto restano senza modulo. Nessun statico ONSUS, add-to-cart o nuovo path legacy `Public/Images/`.

REV5 `CART-RECENTLY-VIEWED-1E` rende il modulo davvero autosufficiente dopo smoke REV4 B: l'host e fuori dalle sezioni `.ks-cart-page`, quindi il CSS scoped REV4 poteva non controllare immagini e card. Il rendering usa ora solo classi uniche `.ks-rv-*`, generate integralmente da code-behind dentro `RecommendedProductsHtml`; non restano header/link statici in ASPX, le immagini sono sempre dentro `.ks-rv-image-box` con attributi `width`/`height` e CSS `max-width/max-height/object-fit`, e il layout non dipende piu da classi ONSUS globali. Pipeline dati e perimetro business restano invariati.

REV6 `CART-RECENTLY-VIEWED-1F` e solo rifinitura visuale/UX del modulo gia visibile: le card `.ks-rv-card` ricevono altezza e spaziature piu coerenti, hover leggero, prezzo e CTA allineati in basso, immagini filtrate quando vuote/non sicure e fallback CSS interno per errori di caricamento, senza usare `placeholder.svg`, asset statici ONSUS o `Public/Images/`. La pipeline recenti/correlati/catalogo reale, l'esclusione degli articoli gia in carrello e il perimetro business restano invariati.

REV7 `CART-RECENTLY-VIEWED-1G` finalizza font, deduplica e card senza immagine: il modulo `.ks-rv-*` eredita il font del carrello, riduce heading/nome/prezzo/CTA a proporzioni coerenti con ONSUS/checkout, deduplica la lista finale per ID, codice, URL e nome+prezzo prima del rendering, e mantiene al massimo 8 card visibili dopo deduplica. Le immagini mancanti/non valide restano filtrate o gestite con placeholder CSS interno; non vengono introdotti asset esterni, statici ONSUS o path legacy.

Il blocco carrello/checkout/recently e chiuso su `frontend-rebuild`: PR #194 mergeata con merge commit `02e7ec16b832bb333e7f0c21871aa724822dd51b`, PR #195 mergeata con merge commit `7ad1d9b7c296b58881f796a9032b0e2eeff7d8e2` e smoke utente finale `SMOKE CART RECENTLY REV7: A`. Lo stato stabile comprende carrello vuoto moderno, carrello pieno step 1, checkout step 2, conferma step 3, coupon applica/elimina, CTA mobile conferma, `ordine.aspx` ricevuta/stampa e modulo `Visti di recente` / `Potrebbe interessarti anche`. Non riaprire questi flussi per micro-rifiniture non bloccanti: future evoluzioni Amazon-like, cross-sell, upsell, bundle, SEO e AI search vanno trattate come moduli separati con dati reali, senza alterare DB/schema/SP, gateway, email/template, auth/sessioni/cookie, prezzi/IVA/totali/righe/spedizione/pagamento.

### 9.5 Checkout

Da completare con audit dedicato. Area sensibile: ordini, documenti, pagamento, spedizione.

### 9.6 Pagamenti

PayPal Checkout Orders v2 è pronto per configurazione LIVE: `PP-ORDER` non equivale mai a pagato, `TXN` è scritto solo dopo capture `COMPLETED`. BancaSella resta separato. Non invocare gateway senza task dedicato.

Regola di test multi-azienda: prima di qualsiasi smoke gateway verificare azienda attiva, host/dominio, `AziendaID`, pagamento selezionato e configurazione gateway senza esporre segreti. Un loopback privo di host mapping non identifica una vetrina in un database multi-azienda e deve fallire chiuso. Prossimi task separati consigliati: `PAYPAL-TAIKUN-SANDBOX-SMOKE-1A` per contesto Taikun e `PAYPAL-WEBAFFARE-EXPRESS-CONFIG-DECISION-1A` per decidere configurazione o disabilitazione PayPal Webaffare; eventuale diagnostica runtime protetta solo con approvazione esplicita.

### 9.7 Area account

Area progressivamente stabilizzata con shell account ONSUS, `body.ks-page-account` e `AccountSidebar` globale su pagine consolidate.

### 9.8 Documenti/ordini

`documenti.aspx` lista documenti/ordini con selector dinamico `sdsTipo`; `documentidettaglio.aspx` dettaglio documento/ordine con stato ordine e stato pagamento separati. `ORDER-CONFIRMATION-UX-1A` aggiunge una UX post-acquisto moderna compatibile con lo storico: hero contestuale, dati ordine principali, stampa/copia numero ordine, card informative e timeline locale, senza modificare gateway core, totali, costi, DB/schema o stato pagamento.

### 9.9 Profilo utente

`my-account-edit.aspx` e pagina profilo ONSUS stabilizzata. Il riquadro fiscale usa `RagioneSociale` per `Ragione Sociale / Cognome` e `CognomeNome` per `Nome`; `datiutente.aspx` resta legacy/compatibilita per parti non migrate.

`ACCOUNT-DATIUTENTE-VALIDATION-1A` / PR #180 mantiene `datiutente.aspx` come superficie legacy/compatibilita ma rafforza il code-behind `datiutente.aspx.vb`: update profilo vincolati a `LoginId`/`UtentiId`, update destinazioni vincolati a `UtenteId`, validazioni server-side minime per email, indirizzo fatturazione, CAP/provincia/contatti e indirizzo alternativo, messaggi errore generici senza dettagli tecnici. Non cambia schema DB, stored procedure, checkout, ordine, email/template o pagine account moderne.

`ACCOUNT-DATIUTENTE-UI-1A` / PR #181 migliora solo la resa della pagina legacy `datiutente.aspx` come ponte di compatibilita: card "Gestione dati account", CTA verso `my-account-edit.aspx`, `my-account-address.aspx` e `myaccount.aspx`, sezione legacy incapsulata in una card moderna e CSS dedicato corretto per evitare wrapper FormView vuoti. Non cambia il code-behind hardenizzato da PR #180, DB/schema/SP, checkout, ordine, email/template o pagine account moderne.

`ACCOUNT-DATIUTENTE-UI-FIX-1A` / PR #182 rimuove il blocco legacy duplicato rimasto fuori layout dopo PR #181: breadcrumb legacy, intestazione "Dati di accesso / account" e tab "Dettagli account" / "Indirizzi" fuori contesto non vengono piu renderizzati. Restano la UI moderna centrale e la sezione legacy incapsulata; `datiutente.aspx.vb` e la logica dati PR #180 non cambiano.

`ACCOUNT-AREA-LEGACY-DUPLICATES-1A` conferma post-merge PR #182 che le pagine account principali (`myaccount.aspx`, `my-account-edit.aspx`, `my-account-address.aspx`, `datiutente.aspx`), `AccountSidebar.ascx` e i CSS account non mostrano duplicati legacy evidenti fuori layout. I selettori CSS storici `wrap-sidebar-account` restano non referenziati dal markup account ispezionato; nessun fix applicativo aggiuntivo e nessun branch/PR separato necessari.

`DOCS-ACCOUNT-AREA-UI-CLOSE-1A` chiude il blocco Area Cliente UI/datiutente dopo smoke manuale A: PR #180 hardening `datiutente.aspx.vb`, PR #181 UI `datiutente.aspx` e PR #182 rimozione duplicato legacy risultano mergeate; accesso anonimo protetto, accesso loggato coerente, link area cliente funzionanti e nessun dato cliente reale modificato. Checkout, carrello, ordine, gateway, email, DB/schema/SP restano non toccati.

`ACCOUNT-ADDRESS-ORDER-GUARD-1A` / PR #183 e chiuso con smoke statico A. In `ordine.aspx.vb`, `SCEGLIINDIRIZZO` assente/null/0 resta compatibile con il flusso storico; valori > 0 richiedono ownership parametrizzata `Id=?Id AND UtenteId=?UtentiId`; indirizzi invalidi, stale o non appartenenti bloccano prima di `Carrello_Documento` con redirect generico `carrello.aspx?addresserror=1`, senza ordine, gateway, email o svuotamento carrello. Smoke runtime solo in ambiente sicuro con account test, carrello test, gateway non reale e SMTP sink. DB/schema/SP, carrello, gateway, email/template, prezzi/IVA/totali/documenti e dati cliente reali non cambiano.

`CART-ADDRESS-ERROR-MESSAGE-1A` / PR #185 completa il ritorno utente della guard: `carrello.aspx` accetta solo il flag statico `addresserror=1` e mostra un alert generico non tecnico tramite il messaggio indirizzo gia presente, senza riflettere valori querystring. Non cambia ordine, `Carrello_Documento`, DB/schema/SP, gateway, email/template, prezzi/IVA/totali/righe o dati cliente.

### 9.10 Indirizzi

`my-account-address.aspx` e pagina ONSUS autonoma per indirizzi account: indirizzo principale, sedi alternative, add/edit sede alternativa e scelta predefinito sono stabilizzati. Delete indirizzi resta da valutare con task dedicato. La selezione manuale indirizzo nel carrello e chiusa nel blocco `CART-ADDRESS-SELECTION`; add/edit inline carrello e lookup CAP da `city_registry` sono chiusi nel blocco `CART-INLINE-ADDRESS-CITYREGISTRY-STEP`.

### 9.11 Wishlist

`wishlist.aspx` e stabilizzata con AccountSidebar globale e binding deterministico. Il problema corretto da `CART-BATCH-ATOMICITY-1A` nasceva dalla decisione di visibilita eseguita prima del completamento del datasource: ora la configurazione precede il binding, conteggio e visibilita vengono determinati dopo il binding e, se il page index non e piu valido, e consentito un solo rebind correttivo. Un batch valido aggiunge atomicamente tutte le righe; una quantita/riga invalida produce feedback WebForms e rollback totale, senza modifica parziale.

### 9.12 Login

Auditato in LOGIN-REGISTER-1A e mitigato in LOGIN-REGISTER-SECURITY-1. Usa ancora `vlogin`, sessione e confronto password case-insensitive; hash non implementato. I messaggi pubblici di errore sono ora generici per ridurre enumeration tra username inesistente, password errata e utente non attivo.

`LOGIN-PASSWORD-TOGGLE-1A` / PR #184 interviene solo sulla resa del campo password in `login.aspx`: mantiene il toggle custom mostra/nascondi gia presente e nasconde il reveal nativo del browser per evitare doppio controllo visivo. Non modifica `login.aspx.vb`, autenticazione server-side, sessione/cookie, registrazione, reset/remind, DB/schema/SP, checkout/carrello/ordine/gateway o email/template.

### 9.13 Registrazione

Auditata in LOGIN-REGISTER-1A e mitigata in LOGIN-REGISTER-SECURITY-1. Crea utente/login con stored procedure legacy, senza schema change e senza hash. La policy visibile e stata allineata a 8-25, il lowercase forzato della password e stato rimosso e i flow post-registrazione basati su password in email/sessione/URL sono stati neutralizzati.

### 9.14 Recupero password

`remind.aspx` e `resetpassword.aspx` gestiscono il reset password tokenizzato fase 1, legacy-compatible e senza hash migration. Il flow richiede email e Codice fiscale oppure Partita IVA, tratta CF/PIVA come alternativi, de-duplica per `LoginId` e genera token solo con un candidato valido. Il token e single-use, scade dopo 30 minuti e nel DB viene salvato solo `TokenHash`. Il reset riuscito aggiorna `login.Password` legacy e `login.DataPassword`; `aziende.ScadenzaPassword` resta invariato. `remind.aspx` usa POST/Redirect/GET, `remind.aspx?sent=1` mostra una card di conferma evidente senza form ambiguo o loader legacy, l'email reset e professionale con riferimenti aziendali e avvertenze anti-phishing, e il redirect post-login esclude `resetpassword.aspx`, `remind.aspx` e URL con token/reset/remind.

`AUTH-LEGACY-DUPLICATE-AUDIT-FIX-1A` / PR #187 conferma che `login.aspx`, `registrazione.aspx`, `remind.aspx` e `resetpassword.aspx` non hanno doppie form runtime. Il solo fix UI applicato e su `resetpassword.aspx`: i reveal nativi browser dei campi `tbPasswordNuova` e `tbPasswordConferma` sono nascosti con CSS mirato, lasciando i toggle custom come unico controllo visivo per ciascun campo. Non cambia code-behind, token flow, login/auth, sessioni/cookie, registrazione, email/template, DB/schema/SP, carrello/ordine/gateway/prezzi/totali.

`RESET-PASSWORD-TOKEN-GUARD-1A` / PR #188 corregge la robustezza server-side di `resetpassword.aspx` per token assente, vuoto o non valido. `CurrentToken()` non chiama piu `.Trim()` su un valore potenzialmente `Nothing` e `LoadResetState()` mostra il pannello invalido controllato senza form reset utilizzabile quando il token manca o e vuoto. Il messaggio utente resta generico e non tecnico; generazione, validazione, durata, storage e consumo token restano invariati, cosi come login/auth, sessioni/cookie, registrazione, remind generation, email/template, DB/schema/SP, carrello/ordine/gateway/prezzi/totali.

Chiusura post-smoke: `SMOKE RESET TOKEN: A` conferma che `resetpassword.aspx` senza token, con `token=` vuoto e con token non valido non mostra piu errori server, stack trace o dettagli tecnici. Il form reset resta nascosto/non utilizzabile senza token valido; PR #187 e PR #188 non modificano `PasswordResetTokenService.vb`, login/auth, sessioni/cookie, registrazione/remind, email/template, DB/schema/SP, carrello/ordine/gateway/prezzi/totali. Il path legacy preesistente `Public/Images/` in `registrazione.aspx` resta backlog separato e non appartiene a questo blocco.

`REGISTRATION-LEGACY-ASSET-PATH-1A` / PR #189 rimuove da `registrazione.aspx` l'unico riferimento legacy `Public/Images/loghi_agevolazione.jpg`. REV1 sostituisce il placeholder generico rifiutato con l'asset reale `/Public/assets/images/coupon/Struttura/sconto_50px.png`, gia versionato nel nuovo schema asset e piu coerente con il blocco listini agevolati. La modifica riguarda solo il path dell'immagine decorativa: form, controlli server, ID, eventi, validatori, code-behind registrazione, login/auth/sessioni/cookie, salvataggi, email/password, reset/remind/token, DB/schema/SP, carrello/ordine/gateway/prezzi/totali restano invariati.

Chiusura post-smoke: `SMOKE REGISTRATION UI: A` conferma che la registrazione apre senza errori, il blocco "LISTINI AGEVOLATI" non mostra placeholder/immagine mancante e l'icona sconto finale e coerente. Nessun utente reale creato e nessuna email live inviata; nessuna modifica a logica registrazione/auth/sessioni/email/DB, reset/remind/token, carrello/ordine/gateway/prezzi/totali o asset legacy `Public/Images/`.

`LEGACY-ASSET-PATH-AUDIT-FIX-1A` / PR #190 mantiene la regola KeepStore 3.0 sui nuovi path asset: non introdurre `Public/Images/`, usare solo asset esistenti sotto `/Public/assets/images/...` e non sostituire immagini informative/funzionali con placeholder generici. Il fix sicuro applicato e limitato a `coupon_esito_acquisto.aspx`: il vecchio `Public/Images/servizio_clienti.jpg` viene sostituito da `/Public/assets/images/headphone-2.svg`; gli altri riferimenti legacy emersi in carrello, documenti, coupon, promo, wishlist, articolix e rettifica magazzino restano backlog dedicato per rischio funzionale o assenza di equivalente moderno certo.

`CART-DISCOUNT-LEGACY-ICONS-1A` / PR #192 applica il primo micro-fix non-coupon sui path asset legacy: in `carrello.aspx` le sole icone feedback buono sconto passano da `Public/Images/Ok.png` e `Public/Images/Remove.png` agli asset gia presenti `/Public/assets/images/ico/modalok.svg` e `/Public/assets/images/ico/modalno.svg`. `interrogativo.png` e `StepCarrello1.png` restano backlog separato; PR #191 e coupon restano fuori scope. Nessuna modifica a logica buono sconto, prezzi/IVA/totali/righe, checkout/ordine/gateway, email/template, DB/schema/SP o auth/sessioni/cookie.

`CART-DISCOUNT-FIELD-UX-1A` / PR #193 rende il pannello codice sconto di `carrello.aspx` leggibile e riconoscibile senza cambiare logica: titolo `Hai un codice sconto?`, testo guida, placeholder `Inserisci codice sconto`, bottone `Applica`, wrapper `ks-cart-discount-panel` e CSS responsive in `cart-ui.css`, allineati ai pattern ONSUS `shop-cart.html` / `checkout.html`. Il fix preserva `TB_BuonoSconto`, `BT_ApplicaBuonoSconto`, feedback `checkOKBuonoSconto` / `checkNOBuonoSconto`, link annullamento e icone moderne `modalok.svg` / `modalno.svg`; nessun ritorno a `Public/Images/Ok.png` o `Public/Images/Remove.png`. PR #191 e file coupon restano esclusi; logica sconto, prezzi/IVA/totali, righe, checkout/ordine/gateway, email/template, DB/schema/SP e auth/sessioni/cookie restano invariati.

`CART-CHECKOUT-UX-SMOKE-FIX-1A` / PR #194 corregge lo smoke reale B post-PR #193 senza toccare logica: `carrello.aspx` carica esplicitamente `cart-ui.css`, il pannello sconto resta nello stesso controllo WebForms ma le regole cart-specific diventano effettive, il bottone `Applica` non eredita piu il posizionamento assoluto di `.ip-discount-code .tf-btn`, i bottoni scuri del carrello hanno contrasto leggibile e lo step spedizione/checkout riceve spacing/card/grid coerenti con ONSUS `shop-cart.html` e `checkout.html`. Restano invariati ID, eventi, validator, code-behind, logica buono sconto, prezzi/IVA/totali/righe, checkout business logic, ordine/gateway/email, DB/schema/SP, auth/sessioni/cookie; PR #191 e file coupon restano sospesi/fuori scope.

REV1 `CART-CHECKOUT-UX-SMOKE-FIX-1C` / PR #194 aggiunge la separazione UI reale dei tre step: titolo dinamico carrello/checkout/conferma, layout carrello `ks-cart-layout` con coupon sotto prodotti e riepilogo stabile, CSS checkout applicato direttamente a `.ks-checkout-shell` (fuori dallo scope `.s-shoping-cart`), stato codice sconto non interattivo in sidebar checkout e conferma finale senza doppia CTA primaria. Rimangono invariati code-behind, logica sconto, checkout business logic, prezzi/IVA/totali/righe, ordine/gateway/email, DB/schema/SP, auth/sessioni/cookie e PR #191/coupon.

REV2 `CART-CHECKOUT-UX-SMOKE-FIX-1D` / PR #194 corregge il punto strutturale rimasto: `CartActionsWrap` era ancora figlio di `CartItemsWrap`, che viene nascosto dal code-behind negli step checkout/conferma. Il pannello sconto viene mantenuto con gli stessi controlli server ma reso fratello del wrapper prodotti, cosi lo step 2 puo mostrare il campo coupon inseribile/validabile senza duplicare ID o logica WebForms; nello step 2 CSS nasconde riepilogo/azioni carrello duplicati, nello step 3 nasconde tutto il support panel e lascia solo la CTA finale. Tutte le regole nuove restano scoped a `.ks-cart-page`; nessun cambio a code-behind, ID/eventi/validatori, logica sconto, prezzi/IVA/totali/righe, spedizione/pagamento, ordine/gateway/email, DB/schema/SP, auth/sessioni/cookie o PR #191/coupon.

REV3 `CART-CHECKOUT-UX-SMOKE-FIX-1E` / PR #194 applica la rifinitura finale di leggibilita e gerarchia dopo smoke REV2 ancora B: font minimi non sotto 14px, heading step 28-32px desktop, titoli card 18-20px, input/bottoni almeno 14px desktop e 16px mobile, card con padding coerente ONSUS e grid responsive. Step 1 mantiene prodotti full width, coupon e riepilogo importi in due colonne, azioni ordinate nel container; step 2 mantiene coupon inseribile/validabile, indirizzo compatto e riepilogo prodotto con miniatura/nome/qta/prezzo; step 3 nasconde le sezioni operative precedenti e concentra la conferma finale su riepilogo + CTA primaria. Nessun cambio a controlli server, code-behind o business logic.

REV4 `CART-CHECKOUT-UX-SMOKE-FIX-1F` / PR #194 e una correzione chirurgica post-smoke REV3 B. Il doppio incremento quantita era causato da due handler JS attivi sullo stesso stepper (`cart-ui.js` globale in capture e `checkout-ui.js` sul controllo); ora `cart-ui.js` ignora gli stepper carrello `.ks-wg-quantity`, lasciando un solo handler. Il coupon step 2 viene reso realmente visibile spostando lato client l'unico `CartActionsWrap` esistente nello slot `CheckoutCouponSlot`, senza duplicare `TB_BuonoSconto`, `BT_ApplicaBuonoSconto` o feedback. La lista indirizzi lunga generata dal vecchio enhancer JS viene disabilitata: resta la card indirizzo selezionato e la select compatta `LstScegliIndirizzo`. Nessun cambio a code-behind, logica sconto/indirizzi, prezzi, totali, ordine, gateway, email, DB/schema/SP o auth.

REV5 `CART-CHECKOUT-UX-SMOKE-FIX-1G` / PR #194 separa la visibilita dell'input buono sconto dalla visibilita del riepilogo conteggi. La causa dello smoke REV4 B era server-side: `Panel_BuoniSconto.Visible` era legato a `TableConteggi.Visible`, quindi lo step 2 poteva non renderizzare affatto `TB_BuonoSconto`, `BT_ApplicaBuonoSconto` e feedback. La nuova regola mostra l'unico pannello sconto quando i buoni sono abilitati, il carrello ha articoli e lo step non e conferma; step 3 resta senza input. Validazione, eventi, sessioni e calcoli sconto restano invariati.

REV6/FINAL `CART-CHECKOUT-UX-FINAL-ALIGN-1A` / PR #194 riallinea la gerarchia finale al modello ONSUS: nello step carrello restano prodotti, quantita, prezzi e totale articoli, senza input coupon e senza costi checkout anticipati; nello step spedizione/checkout compare l'unico pannello coupon reale con gli stessi controlli WebForms; nello step conferma non compaiono coupon o `Procedi con l'ordine`, ma solo la CTA finale di invio ordine. `carrello.aspx.vb` rende inoltre sicuri gli helper SEO locali evitando aggiunte dinamiche a `Header.Controls` dopo postback, cosi il click `Applica` non deve generare l'errore WebForms sui blocchi `<% ... %>` nel `<head>`. Calcoli sconto, prezzi/IVA/totali/righe, checkout business logic, ordine/gateway/email, DB/schema/SP, auth/sessioni/cookie e PR #191/coupon restano invariati.

REV7 `CART-CHECKOUT-ORDER-FINAL-UX-1A` / PR #194 completa l'allineamento checkout dopo smoke finale B: step 1 resta pulito su prodotti, quantita e totale articoli; step 2 posiziona il pannello coupon reale dopo `Pagamento` e prima di `Dati fatturazione`, senza duplicare controlli server; feedback coupon OK/KO e sidebar diventano coerenti e `Dati fatturazione` e piu compatto. `ordine.aspx` diventa ricevuta post-submit stampabile per ordini non-gateway, con numero/data/stato, azioni sicure, righe prodotti, indirizzi, metodo, totali e CSS print. Redirect PayPal/BancaSella/coupon restano nel flusso esistente; non cambiano sconti, prezzi/IVA/totali/righe, spedizione, pagamento, gateway, email/template, DB/schema/SP, auth/sessioni/cookie o PR #191/coupon.

REV8 `CART-CHECKOUT-ORDER-FINAL-UX-1B` / PR #194 aggiunge solo lo scroll top controllato dopo transizione step carrello/checkout. La pagina usa `MaintainScrollPositionOnPostBack=True`, quindi il browser puo restare sulla posizione del bottone cliccato; `checkout-ui.js` registra in `sessionStorage` solo i click sui controlli di cambio step e, dopo DOMContentLoaded/endRequest, scrolla immediatamente all'inizio di `.ks-cart-page`/`.checkout-status` solo se lo step e cambiato. Azioni interne allo stesso step, coupon, quantita e cambio opzioni non vengono forzate. Layout, coupon, ricevuta ordine, business checkout, gateway, email, DB/schema/SP, auth/sessioni/cookie e PR #191/coupon restano invariati.

REV9 `CART-CHECKOUT-ORDER-FINAL-UX-1C` / PR #194 chiude i residui UX rilevati dopo REV8 senza cambiare business logic. Il GridView applicato del buono sconto ora resta dentro `Panel_BuoniSconto`, quindi nello step carrello non compaiono piu testo o link coupon nudi quando la sessione buono e valorizzata; nello step checkout la gestione resta in una sola card dopo `Pagamento` e prima di `Dati fatturazione`. Il box separato `Codice sconto` nella sidebar e rimosso, lasciando solo la riga economica `Sconto`; lo scroll verso conferma ripete il posizionamento per superare il restore WebForms; su mobile la stessa CTA finale viene spostata dopo il riepilogo ordine tramite slot, senza duplicare `btInviaOrdine`. Prezzi, sconti, totali, righe, gateway, email, DB/schema/SP, auth/sessioni/cookie e PR #191/coupon restano invariati.

REV10 `CART-CHECKOUT-ORDER-FINAL-UX-1D` / PR #194 corregge solo il layout mobile dello step `Conferma`: il wrapper checkout viene forzato a flow verticale sotto breakpoint mobile, con riepilogo finale, riepilogo ordine e slot CTA come blocchi statici a larghezza piena. Lo slot mobile della CTA resta dopo il riepilogo ordine, non usa overlay/sticky e contiene lo stesso `btInviaOrdine` spostato dal JS REV9, senza duplicarlo. Desktop, coupon, calcoli, gateway, email, DB/schema/SP e auth restano invariati.

REV11 `ORDER-RECEIPT-POLISH-1A` / PR #194 rifinisce la ricevuta post-submit `ordine.aspx` senza cambiare business logic: i bottoni azione sono brand/coerenti, `Stampa ordine` e CTA primaria rossa, le azioni secondarie sono outline/light, e la stampa include una vera intestazione aziendale con logo e dati letti da `LoadOrderEmailBrandData(conn)` / `Aziende` con fallback sessione. Il logo ricevuta usa lo stesso helper sicuro `KeepStoreEmailLogo` e il path moderno `/Public/assets/images/logo/{LogoWeb}`; il print CSS nasconde chrome sito, newsletter e bottoni, mantenendo riferimento ordine, righe, indirizzi, metodo, importi e assistenza. Non cambiano creazione ordine, prezzi, IVA, totali, righe, spedizione, pagamento, gateway, email/template, DB/schema/SP, auth/sessioni/cookie, carrello/checkout o PR #191/coupon.

REV12 `CART-EMPTY-STATE-CLEANUP-1A` / PR #194 standardizza lo stato carrello vuoto dopo smoke ricevuta REV11 A. La sorgente UI vuota resta una sola: `CartEmptyPanel`, reso come card moderna responsive; il code-behind marca lo stato `numero = 0` con `ks-cart-is-empty`, forza step `cart` e impedisce che `CartItemsWrap`, `CartActionsWrap`, `CartSummaryColumn`, coupon o checkout restino visibili. La modifica e di presentazione/visibilita, non cambia svuotamento carrello, binding righe, calcoli, prezzi, IVA, totali, spedizione, pagamento, gateway, email/template, DB/schema/SP, auth/sessioni/cookie o PR #191/coupon.

REV13 `CART-EMPTY-STATE-CLEANUP-1B` / PR #194 completa lo stato vuoto eliminando l'ultimo residuo fuori card rilevato nello smoke REV12 B: il conteggio `0 articoli nel carrello` e la nota prezzi non devono apparire sopra `CartEmptyPanel`. `ArticoliCarrello(0)` nasconde `lblArticoli`, `lblPresenti` e `lblPrezzi`, mentre a carrello pieno li ripristina; CSS scoped su `.ks-cart-page.ks-cart-is-empty` fa da guard visuale. La modifica non introduce un secondo empty state e non cambia business cart/checkout.

REV14 `CART-EMPTY-STATE-CLEANUP-1C` / PR #194 rimuove l'ultimo residuo visuale dello smoke REV13 B: il titolo esterno `Il tuo carrello` viene generato dalla `.heading-section` statica di `carrello.aspx`; in stato `ks-cart-is-empty` la heading viene nascosta via CSS scoped, senza selettori globali e senza cambiare il titolo quando il carrello contiene articoli. Restano invariati stepper, card empty, carrello pieno, checkout, ordine, gateway, email, DB/schema/SP e auth.

REV15 `CART-COUPON-APPLY-STATE-1A` / PR #194 sincronizza lo stato UI del coupon dopo applicazione/rimozione: `BT_ApplicaBuonoSconto` viene disabilitato quando `Session("BuonoSconto_id") > 0` e riabilitato quando il coupon viene eliminato o non e valido. La routine server-side `SyncCouponUiState()` corregge l'interferenza del lock UI indirizzi senza modificare `TB_BuonoSconto_TextChanged`, verifica coupon, sessioni business, calcoli sconto, prezzi, IVA, totali, gateway, ordine, email, DB/schema/SP o auth. Il CSS disabled resta scoped a `.ks-cart-page`; PR #191 e file coupon dedicati sono esclusi.

### 9.15 Cambio password

`password.aspx` e pagina canonica. Policy server-side 8-25, conferma obbligatoria, nuova diversa dalla vecchia, update centralizzato, `DataPassword` su successo. Hash non implementato.

### 9.16 Logout

`logout.aspx` chiude sessione e gestisce pulizia collegata al carrello. Da completare con audit sessione.

### 9.17 Accesso negato

`accessonegato.aspx` e la pagina standard per accesso negato, sessione non autorizzata o area riservata non disponibile. Usa `Page.master`, mostra un messaggio non tecnico, offre CTA sicure verso login e home e accetta solo un eventuale `ReturnUrl` locale sanificato; non deve mostrare dettagli ASP.NET, stack trace o redirect automatici verso se stessa.

### 9.18 Funzione digitale di recesso B2C

Base e stato: la Direttiva (UE) 2023/2673 e il D.Lgs. 31 dicembre 2025, n. 209 hanno introdotto il nuovo art. 54-bis del Codice del consumo. Le modifiche si applicano dal 19 giugno 2026 ai contratti conclusi successivamente a tale data. KeepStore non ha ancora implementato o certificato questa funzione. Requisiti e piano restano documentati, ma `B2C-WITHDRAWAL-COMPLIANCE-AUDIT-1A` e differito per decisione del Product Owner e non e il task attivo; `B2C-WITHDRAWAL-FUNCTION-1A` resta subordinato ad audit, review, autorizzazione e validazione legale.

Flussi previsti:

1. Il percorso pubblico deve essere raggiungibile senza login da un accesso globale evidente e facilmente accessibile, preferibilmente nel footer condiviso; l'accesso non e per legge limitato al footer. L'utente identifica il contratto con un riferimento pubblico non enumerabile e fornisce o conferma nome e recapito elettronico.
2. Il percorso autenticato parte anche dal dettaglio ordine, applica ownership e `AziendeId` server-side e precompila soltanto dati appartenenti all'utente/azienda correnti, chiedendone conferma.
3. Entrambi mostrano la funzione `Recedere dal contratto qui` o formulazione equivalente inequivocabile, disponibile continuativamente per tutto il periodo applicabile. La motivazione resta facoltativa.
4. Prima dell'invio definitivo viene mostrato un riepilogo immutabile della dichiarazione; il secondo comando e `Conferma recesso` o formulazione equivalente. L'operazione e POST-only, protetta da CSRF e controllo Origin/Referer, idempotenza, anti-replay, rate limiting e anti-enumerazione.
5. Il server registra timestamp UTC, rappresentazione locale, request ID e impronta canonica. La dichiarazione trasmessa prima della scadenza e tempestiva. Senza indebito ritardo viene resa una ricevuta web stampabile e inviata una conferma su supporto durevole con contenuto, data e ora della trasmissione.

Trust boundary e casi incerti:

- Browser, querystring, hidden field e valori precompilati non sono autorita per documento, utente, azienda, stato, date o ammissibilita. Ownership, `AziendeId`, contratto e dati noti sono risolti server-side.
- La funzione non decide automaticamente B2C/B2B con euristiche inaffidabili. Data ordine e data di decorrenza del recesso per i beni non sono sinonimi; fonte della consegna, consegne multiple, consegna non nota ed eccezioni devono essere determinate dall'audit.
- Una richiesta incerta viene acquisita e marcata `Da verificare`, non respinta automaticamente. L'indirizzo IP completo non e requisito dell'art. 54-bis e non va raccolto senza distinta base giuridica e necessita documentata.
- PDF, email e modulo stampabile possono integrare il flusso ma non sostituiscono la funzione digitale. Testi legali, privacy, esclusioni e politica resi richiedono approvazione professionale prima del rilascio.

Modello dati concettuale, senza nomi o DDL definitivi:

- richiesta di recesso con riferimento a documento, utente e azienda;
- eventuali righe e quantita interessate, mantenendo separata la decisione sul recesso parziale;
- snapshot immutabile della dichiarazione, request ID, impronta canonica e timestamp;
- storico append-only degli stati candidati `Ricevuto`, `Da verificare`, `Accettato`, `Respinto con motivazione`, `In attesa del reso`, `Bene ricevuto`, `Rimborsato`, `Chiuso`;
- evento email/outbox con retry affidabile e idempotente e notifica interna.

Il DDL resta differito a `B2C-WITHDRAWAL-COMPLIANCE-AUDIT-1A`, che deve prima verificare eventuali strutture resi/RMA riutilizzabili. La transazione futura deve persistire atomicamente dichiarazione, snapshot, evento iniziale di stato e outbox; la dichiarazione originaria non viene sovrascritta dai successivi cambi di stato. Il primo rilascio non annulla automaticamente ordini, non effettua rimborsi, non chiama gateway, non genera movimenti magazzino e non stabilisce automaticamente l'ammissibilita legale.

Matrice minima futura: pubblico e autenticato; owner corretto e tentativo cross-owner; multi-azienda/multi-dominio; riferimento inesistente/non enumerabile; doppio submit/replay; scadenza al limite; data consegna assente; consegne multiple; B2C/B2B incerto; recesso totale e decisione sul parziale; email/outbox in errore e retry; timestamp/ricevuta; mobile `360px`/`390px`; accessibilita tastiera/screen reader; CSRF, Origin/Referer, metodi non POST, rate limit; nessun ordine, rimborso, gateway o magazzino automatico.

Stop condition: l'audit e read-only e puo soltanto proporre modello dati, DDL, indici, manifest e test. Nessuna implementazione o DDL e autorizzata senza un task successivo; nessun rilascio e certificabile senza review ChatGPT/Germano e validazione legale esterna.

## 10. Database e tabelle

Non riportare valori sensibili. Documentare solo nomi tabelle/campi e relazioni funzionali. Non inserire connection string, password, hash, token, cookie, session id, email reali o dati personali.

Il blueprint distingue tre livelli fisici/logici:

- database ecommerce cliente/azienda: database operativo del sito e dei dati cliente/azienda;
- database registry citta/CAP: archivio di supporto per riconoscimento e normalizzazione di citta e CAP;
- database registry connessioni gestionale: archivio di verifica/indirizzamento usato dal gestionale per raggiungere il database cliente/azienda corretto.

I backup disponibili sono fonti tecniche per audit controllati. Non devono essere estratti, importati o analizzati nei task documentali, e non devono mai essere usati per riportare valori reali nel blueprint.

| Tabella/View | Uso noto | Campi chiave noti | Stato |
| --- | --- | --- | --- |
| `login` | Credenziali/sessione utente | `Password`, `DataPassword`, `Username`, `Email`, `Abilitato` | legacy, hash non implementato |
| `vlogin` | View login/utente | `Password`, `Username`, `Email`, `UtentiId`, `UtentiTipoId`, `UtentiAbilitato`, `AziendeID` | usata da login/remind |
| `utenti` | Anagrafica utente | `UtentiId`, dati profilo/fiscali | legacy |
| `utentitipo` | Tipo utente/listino/permessi | `UtentiTipoId`, listino, abilitazioni | legacy |
| `utentiindirizzi` | Indirizzi/destinazioni | indirizzi fatturazione/destinazioni | legacy |
| `utentirapporto` | Rapporto utente/pagamento | pagamento/listino/relazioni | legacy |
| `pagamentitipo` | Tipi pagamento | predefiniti/azienda | legacy |
| `carrello` | Carrello sessione/login | `SessionId`, `LoginId`, righe carrello | sensibile checkout |

Campi chiave gia noti: `Password`, `DataPassword`, `ScadenzaPassword`, `Username`, `Email`, `Abilitato`, `UtentiAbilitato`, `UtentiId`, `UtentiTipoId`, `AziendeID`.

## 11. Database fisici, backup e ruolo multi-azienda

Germano ha fornito tre backup database come materiale tecnico di riferimento. I backup sono presenti nel progetto e nell'area di lavoro Codex, ma non devono essere aperti, estratti, importati o scanditi senza task DB esplicito.

`DB-BACKUP-AUDIT-1A` ha analizzato i tre backup in sola lettura, tramite estrazione temporanea fuori dal repository. Nessun backup e stato importato in MySQL, nessun database e stato ripristinato, nessun dato sensibile e stato riportato e nessun file del repository e stato modificato durante l'audit. I backup sono fonti tecniche per audit controllati, non materiale da esporre.

### 11.1 Backup database analizzati

| File | Ruolo | Stato analisi | Sensibilita | Note |
| --- | --- | --- | --- | --- |
| `taikun_2026-06-05_02-00-02.zip` | DB cliente/azienda ecommerce | OK | alta | 178 tabelle, 29 viste, dati operativi completi |
| `city_registry_2026-06-05_02-00-02.zip` | registry citta/CAP | OK | bassa | 4 tabelle, 1 vista, 5 procedure |
| `connessioni_2026-06-05_02-00-02.zip` | registry connessioni gestionale | OK | alta | 8 tabelle, 1 vista, 1 procedura |

### 11.2 Database cliente/azienda ecommerce

Il backup `taikun_2026-06-05_02-00-02.zip` rappresenta il database cliente/azienda usato dal sito nel caso Taikun. Il nome database rilevato e `taikun`, ma in architettura generale il nome cambia in base al cliente/azienda che utilizza KeepStore.

Il database contiene dati operativi completi, 178 tabelle e 29 viste. Procedure, funzioni e trigger non sono stati rilevati nel dump. Sono presenti foreign key, ma non in modo esteso; molte relazioni sembrano gestite da codice o da logica applicativa legacy. L'audit ha rilevato 27 tabelle senza primary key. La sensibilita e alta.

Tabelle grandi o critiche rilevate:

- `logoperazioni`
- `logmovimentiarticoli`
- `articoli_listini`
- `documentirighe`
- `movimentimagazzino`
- `documenti`
- `carrello`

Aree funzionali rilevate:

- catalogo/articoli;
- listini/prezzi;
- offerte/promozioni;
- giacenze/disponibilita;
- carrello;
- documenti/ordini;
- utenti/login;
- indirizzi;
- pagamenti;
- configurazioni azienda;
- email/notifiche;
- integrazioni marketplace;
- SEO e URL, da approfondire con audit dedicato.

Il sito KeepStore usa un database aziendale specifico, mentre il gestionale puo collegarsi al database corretto dopo verifica/indirizzamento tramite il registry `connessioni`.

### 11.3 Registry citta/CAP

Il backup `city_registry_2026-06-05_02-00-02.zip` rappresenta il registry citta/CAP/province/nazioni. Il database rilevato e `city_registry`. La sensibilita e bassa salvo verifiche future, perche il contenuto atteso e geografico e non personale.

Tabelle rilevate:

- `cities`
- `countries`
- `postcode_codes`
- `provinces`

Vista rilevata:

- `getalldata`

Procedure rilevate:

- `Delcities`
- `Delprovinces`
- `Modprovinces`
- `Newcities`
- `Newprovinces`

Uso dedotto:

- lookup citta/CAP/province/nazioni;
- supporto alla registrazione sito;
- supporto al gestionale.

Le procedure `New*`, `Mod*` e `Del*` sembrano gestionali o di manutenzione e non devono essere invocate dal sito senza audit dedicato.

### 11.4 Registry connessioni gestionale

Il backup `connessioni_2026-06-05_02-00-02.zip` rappresenta il registry connessioni/indirizzamento gestionale. Il database rilevato e `connessioni`. La sensibilita e alta.

Questo archivio e usato dal gestionale KeepStore all'avvio per verificare e indirizzare il collegamento verso il database cliente/azienda corretto. Non riportare mai valori di connessione, host, credenziali, nomi utente, stringhe operative o codici reali.

Tabelle principali rilevate:

- `aziende`
- `aziende_licenze`
- `utenti_aziende`
- `codiciseriali_utenti`
- `serviziabilitati`
- `versioni`
- `_iva`

Vista rilevata:

- `getallaziende`

Procedura rilevata:

- `GetAziende`

L'audit ha rilevato campi di indirizzamento/connessione e codici utente/azienda, senza riportare valori. Qualsiasi modifica a questo database richiede coordinamento con il gestionale e con Vincenzo.

### 11.5 Database e tabelle principali

| Database | Oggetto | Tipo | Area funzionale | Rischio |
| --- | --- | --- | --- | --- |
| `taikun` | `login` | tabella | utenti/password | alto |
| `taikun` | `articoli`, `articoli_listini`, `articoli_giacenze` | tabelle | catalogo/prezzi/giacenze | medio |
| `taikun` | `carrello` | tabella | carrello/sessione | alto |
| `taikun` | `documenti`, `documentirighe`, `documentidestinazioni` | tabelle | ordini/documenti | alto |
| `taikun` | `pagamentitipo`, `payment_event`, `bancasella_*` | tabelle | pagamenti | alto |
| `taikun` | `aziende`, `mailconfig` | tabelle | configurazione/email | alto |
| `city_registry` | `cities`, `postcode_codes`, `provinces`, `countries` | tabelle | citta/CAP | basso |
| `connessioni` | `aziende`, `utenti_aziende`, `aziende_licenze` | tabelle/view | registry gestionale | alto |

### 11.6 Campi sensibili rilevati, senza valori

| Database | Tabella/view | Campo | Categoria rischio | Valore riportato |
| --- | --- | --- | --- | --- |
| `taikun` | `login` | `Password`, `DataPassword`, `UserName`, `email` | password/account | NO |
| `taikun` | `aziende` | campi SMTP/FTP/PayPal/fiscali/contatto | configurazione/segreti/dati azienda | NO |
| `taikun` | `carrello` | `LoginId`, `SessionId` | sessione/carrello | NO |
| `taikun` | `documenti` | campi fiscali/utente | documenti/dati cliente | NO |
| `taikun` | `ks_amazon_data`, `ks_ebay_data`, `data_amazon` | token/secret | integrazioni | NO |
| `connessioni` | `aziende` | `Connessione` | connection registry | NO |
| `connessioni` | `utenti_aziende`, `codiciseriali_utenti` | `CodiceUtente` | indirizzamento/gestionale | NO |

### 11.7 Dipendenze sito/gestionale

| Area | Database coinvolto | Tabelle/view | Usato da sito | Usato da gestionale | Rischio modifica |
| --- | --- | --- | --- | --- | --- |
| login/password | `taikun` | `login` | si | probabile | alto |
| registrazione/citta | `taikun`, `city_registry` | `login`, geografiche | si | si | alto |
| catalogo/listini/giacenze | `taikun` | `articoli*`, `listini*`, `movimentimagazzino` | si | si | alto |
| carrello/checkout | `taikun` | `carrello`, `documenti*` | si | probabile | alto |
| ordini/documenti | `taikun` | `documenti`, `documentirighe` | si | si | alto |
| pagamenti | `taikun` | `pagamentitipo`, `payment_event`, gateway tables | si | possibile | alto |
| multi-azienda | `connessioni` | `aziende`, `getallaziende`, `GetAziende` | no diretto | si | critico |

### 11.8 Focus login/password/hash migration

`login.Password` e `login.DataPassword` sono campi centrali. Nel dump cliente operativo analizzato non sono stati rilevati campi dedicati a hash, salt o versione algoritmo.

Nel backup operativo `taikun_2026-06-05_02-00-02.zip`, l'audit non ha evidenziato `vlogin` / `Newlogin` come oggetti DDL estratti. Tuttavia il file SQL versionato `Database Taikun/KeepStore.sql` contiene riferimenti DDL a `vlogin` e `Newlogin`, e il codice legacy di autenticazione/registrazione li richiama o li presuppone. Per questo motivo la futura hash migration deve includere un audit mirato di coerenza tra dump operativo, schema versionato, codice applicativo e gestionale prima di modificare `login.Password`.

Rischio specifico hash migration: fonte DB operativa e fonte schema versionata potrebbero non essere perfettamente allineate. Prima di introdurre hash, salt o versione algoritmo serve riconciliazione tra backup, file SQL versionato, codice legacy e gestionale.

Qualsiasi hash migration richiede coordinamento con il gestionale e con Vincenzo. Non riportare mai password, hash reali o valori credenziali.

### 11.9 Focus registrazione/city registry

`city_registry` e adatto a lookup citta/CAP/province/nazioni. La registrazione va auditata considerando sia il database cliente/azienda sia il registry citta/CAP. Le procedure `New*`, `Mod*` e `Del*` sembrano da trattare come manutenzione/gestionale e non devono essere invocate dal sito senza audit.

### 11.10 Focus carrello/documenti/ordini

`carrello`, `documenti`, `documentirighe` e `documentidestinazioni` sono tabelle ad alto impatto. Modifiche a checkout e ordini possono impattare gestionale, documenti fiscali e pagamenti.

L'audit DB non ha invocato gateway, non ha letto dati ordine reali e non ha riportato dati ordine/documento.

### 11.11 Rischi principali DB

- Il DB operativo contiene password legacy e campi segreti/configurativi.
- `connessioni` e altamente sensibile per il modello multi-azienda.
- Nel DB cliente non sono stati rilevati campi hash/salt/versione algoritmo.
- Molte relazioni sembrano legacy/applicative piu che basate su foreign key robuste.
- `city_registry` e una dipendenza reale della registrazione.
- Modifiche a login, password, utenti, indirizzi, documenti o ordini richiedono coordinamento con gestionale e Vincenzo.

## 12. Funzionalita ecommerce

| Funzionalita | Stato iniziale | Note |
| --- | --- | --- |
| Catalogo | da completare | Pagine `articoli.aspx`, `articolo.aspx` |
| Ricerca | da completare | Include suggest/search |
| Settori/categorie | parziale/stabile catalogo | Header PR #210 e sidebar catalogo PR #234 usano dati reali KeepStore; evoluzioni mobile/AI separate |
| Prodotto | da completare | Product detail e product card |
| Promozioni/prezzi | da completare | Promo, listini, coupon |
| Carrello | stabile UI/indirizzi/Conferma | Perimetro sensibile: gateway/core checkout separati |
| Ordini | parziale/stabile UX dettaglio | Lista/dettaglio account stabilizzati; UX conferma ordine moderna su `documentidettaglio.aspx` |
| Documenti | stabile area account | Selector documenti dinamico |
| Pagamenti | PayPal READY FOR LIVE CONFIGURATION | Orders API v2 REST LIVE-only testata offline; BancaSella separato |
| Area cliente | consolidata su pagine principali | Sidebar/account shell |
| Wishlist | stabile | AccountSidebar globale |
| Coupon | da completare | Flow coupon legacy da audit |
| Email/notifiche | da completare | Reminder/registrazione hanno debiti security |
| Integrazione gestionale | da completare | Relazione DB/stored procedure/view |

## 13. Area account - stato consolidato

**Ordini recenti — candidato MYACCOUNT-RECENT-ORDERS-TENANT-SCOPE-1A, 2026-10-23:** da base #381 SOURCE INTEGRATED `4582271a750da47375fa8e0eb995ef7149935eab`, `sdsRecentOrders` applica owner (`UtentiID`) e azienda del documento con SessionParameter Int32 `AziendaId` da `AuthenticatedAziendaID`, prima di ordinamento/LIMIT 5. Nessun default/fallback, query preliminare o resolver aggiunto. `Page.master.vb` resta autorevole: Init risolve l'host e rivalida login/owner/azienda, reidratando il marker nelle sessioni legacy valide; le discordanti terminano prima del binding. SqlDataSource conserva CancelSelectOnNullParameter, ma non e un validatore autonomo di host/marker. Colonne, pagamenti, importi, link, code-behind e layout invariati. [Prove e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#myaccount-recent-orders-tenant-scope-1a--2026-10-23): binding/provider nativi intercettati prima di Open, SQL/account sintetici; non certificazione IIS/MySQL. Sei file, PR DRAFT per review, nessun merge/deploy.

- `myaccount.aspx`: stabile con dashboard e profilo separato tra `RagioneSociale` e `CognomeNome`.
- `my-account-edit.aspx`: stabile con dettagli account, validazioni profilo e campi fiscali read-only allineati.
- `my-account-address.aspx`: stabile ONSUS autonomo per indirizzi account, con add/edit sedi alternative e scelta predefinito.
- `wishlist.aspx`: stabile.
- `documenti.aspx`: stabile con AccountSidebar globale e selector documenti dinamico.
- `documentidettaglio.aspx`: stabile.
- `password.aspx`: stabile come pagina canonica cambio password.
- `cambiapassword.aspx`: legacy redirect controllato.
- AccountSidebar condivisa validata.
- Cleanup sidebar fase 1 chiuso.
- Cleanup documenti fase 2 chiuso.
- Consolidamento password chiuso con hotfix.

Debito residuo account:

- `datiutente.aspx` resta legacy/compatibilita con tab/JS e gestione salvataggi/destinazioni non piu percorso operativo principale per indirizzi account.
- Delete indirizzi resta da valutare solo con task dedicato.
- Carrello indirizzi chiuso: selezione manuale, link gestione indirizzi, add/edit inline, lookup CAP `city_registry` e step `Conferma` sono stabilizzati; gateway/core checkout restano separati.
- Cleanup completo sidebar/nav inline legacy non ancora concluso su `datiutente.aspx`.

## 14. Login, registrazione e recupero password - audit LOGIN-REGISTER-1A

**REGISTRATION-POSTSAVE-REFERRER-GUARD-1A — candidato SOURCE ONLY 2026-10-23.** Il solo registrazione.aspx.vb riusa IsCouponRegistration per selezionare il master in PreInit e il percorso post-save. Stato coupon singolo/case-insensitive come la conferma #358, poi segnale legacy del referrer assoluto; header assente/URI malformato non impedisce la conferma ordinaria. Nel redirect finale la precedenza e **carrello=1 > coupon > ordinario**, indipendentemente dal master selezionato. Nessun referrer determina identita, azienda o URL di destinazione: solo percorsi locali fissi e inoltro del parametro redirect gia esistente. registrazioneok.aspx.vb e PostLoginReturnUrlPolicy restano invariati. La #358 e gia integrata e non viene ripetuta; KS-C02 PARZIALE.

Il Catch e limitato a UriFormatException nell'helper, senza catturare errori di persistenza; account/e-mail/password/sessioni autenticate e logiche commerciali sono identici alla base. Tre prove baseline precedono la patch, 462 controlli finali VB/System.Web e precompile safe 4.8 PASS; HttpRequest e sessione sono reali in memoria, salvataggio/e-mail e terminazione del redirect sono simulati. Password di login classificate secondo lo standard canonico, nessuna migrazione o cifratura aggiunta. [Manifest, precedenze, test e recupero](KEEPSTORE_MASTERPLAN_OPERATIVO.md#registration-postsave-referrer-guard-1a--2026-10-23). Nessuna certificazione IIS/MySQL/account reale; CI NON CONFIGURATA, CONSEGNA SERVER SOSPESA.

Esito audit: A.

| Campo | Valore |
| --- | --- |
| Branch analizzato | `frontend-rebuild` |
| HEAD analizzato | `9ee45ed5fb8f08b79bad29519d42d0c6d0958668` |
| Tipo audit | read-only |
| File modificati | nessuno |
| DB/gateway/carrello/checkout/ordine invocati | no |

### 14.1 Rischi principali

- Password ancora gestite in chiaro nel flusso legacy login/registrazione/recupero.
- Login ancora case-insensitive sulla password.
- Registrazione salva password in lowercase.
- `remind.aspx` non fa reset sicuro: recupera/invia credenziali esistenti.
- Registrazione e reminder possono inviare password via email.
- Coupon post-registrazione puo comporre URL con parametro password.
- Policy non allineate: registrazione 6-12 caratteri word-only, `password.aspx` 8-25.
- `AntiCsrfPage` esiste ma login/registrazione/remind/password non la ereditano.
- Nessuna rigenerazione esplicita sessione post-login rilevata.
- Messaggi login/reminder troppo specifici, rischio enumeration.
- Diagnostica tecnica ancora presente in alcuni rami legacy registrazione.
- Segreti/config presenti in codice/config ma non riportati.

### 14.2 File analizzati

- `login.aspx` / `login.aspx.vb`
- `registrazione.aspx` / `registrazione.aspx.vb`
- `registrazioneok.aspx`
- `remind.aspx` / `remind.aspx.vb`
- `password.aspx` / `password.aspx.vb`
- `cambiapassword.aspx` / `cambiapassword.aspx.vb`
- `logout.aspx` / `logout.aspx.vb`
- `accessonegato.aspx` / `accessonegato.aspx.vb`
- `Page.master` / `Page.master.vb`
- `web.config`
- `App_Code/AntiCsrfPage.vb`

### 14.3 Meccanismo password rilevato

- Hash implementato: no.
- Password legacy in chiaro: si.
- Login: confronto password case-insensitive.
- Registrazione: password salvata lower-case.
- Recupero credenziali legacy con invio di credenziali esistenti, non reset tokenizzato.
- Cambio password canonico: `password.aspx`, case-sensitive, policy 8-25, `DataPassword` aggiornata su successo.
- `cambiapassword.aspx`: redirect controllato verso `password.aspx`.

### 14.4 Session key rilevate

- `LoginId`
- `LoginID`
- `LoginEmail`
- `LoginNomeCognome`
- `LoginUltimoAccesso`
- `UtentiId`
- `UtentiID`
- `UtentiTipoId`
- `DataPassword`
- `ScadenzaPassword`
- `Inserimento_User`
- `Inserimento_Password`
- `Login_User`
- `Login_Password`

### 14.5 Tabella rischi audit

| Area | Rischio | Nota |
| --- | --- | --- |
| `login.aspx` | alto | Form login legacy, messaggi specifici |
| `login.aspx.vb` | critico | Password chiara/case-insensitive |
| `Page.master.vb` | alto | Login legacy parallelo e gestione sessione/scadenza |
| `registrazione.aspx` | alto | Policy vecchia e layout legacy |
| `registrazione.aspx.vb` | critico | Password lowercase, email/session legacy |
| `registrazioneok.aspx` | critico | Possibile password in URL nel flow coupon |
| `remind.aspx` | critico | Reminder credenziali, non reset |
| `remind.aspx.vb` | critico | Invio password via email |
| `password.aspx` | medio | Canonica stabile, ma senza hash |
| `cambiapassword.aspx` | basso | Redirect controllato |
| CSRF/sessione | medio/alto | Helper presente ma non ereditato dalle auth pages |
| `web.config` | alto gestionale | Segreti/config presenti, non riportati |

### 14.6 Piano consigliato audit

Opzione consigliata: fase D preparatoria senza schema change, seguita da migrazione B progressiva on-login dopo audit gestionale e proposta schema.

Sequenza suggerita:

1. `LOGIN-REGISTER-SECURITY-1B` - chiuso con PR #117
2. `PASSWORD-HASH-AUDIT-2A`
3. `REMIND-RESET-1A`
4. `REGISTRATION-POLICY-1A`
5. `GESTIONALE-PASSWORD-AUDIT-1A`
6. `PASSWORD-HASH-SCHEMA-2B`
7. `PASSWORD-HASH-MIGRATION-2C`

### 14.7 Mitigazione LOGIN-REGISTER-SECURITY-1

LOGIN-REGISTER-SECURITY-1 e chiuso lato codice.

| Campo | Valore |
| --- | --- |
| PR | #117 |
| Merge commit | `f51ab9a4df9afb71760a31db97ed0eac547cd9c3` |
| Branch task | `task/login-register-security-1b-no-schema` |
| Smoke post-merge | LOGIN-REGISTER-SECURITY-1H = A |
| Cleanup branch | LOGIN-REGISTER-SECURITY-1I = A |
| Schema DB modificato | no |
| Hash implementato | no |

File modificati:

- `Page.master.vb`
- `login.aspx.vb`
- `registrazione.aspx`
- `registrazione.aspx.vb`
- `registrazioneok.aspx`
- `remind.aspx`
- `remind.aspx.vb`

Effetti funzionali:

- Login enumeration ridotta con messaggio generico unico.
- Reminder trasformato in recupero assistito.
- Reminder non promette azioni non eseguite, non invia password esistente, non invia email reale e non fa enumeration.
- Registrazione non invia password in email.
- Password in URL rimossa/neutralizzata.
- Password in sessione rimossa/neutralizzata.
- Policy registrazione allineata a 8-25.
- Lowercase forzato password rimosso.
- Diagnostica tecnica rimossa.
- `registrazioneok.aspx` senza password in URL/UI.
- `Page.master.vb` neutralizza i flow post-registrazione basati su password in sessione.

Smoke post-merge:

- Ambiente: `https://www.taikun.it/`.
- Login PROVA OK, senza password nei report.
- Login negativo con messaggio generico OK.
- Reminder assistito OK.
- Submit reminder sicuro con dato fittizio.
- Registrazione read-only OK.
- `registrazioneok.aspx` OK, nessun `passw=`.
- `password.aspx` invariata/stabile.
- Nessuna password in URL/email/UI.
- Nessuna diagnostica tecnica.
- Nessun errore ASP.NET/MySQL/Object reference/500.
- Restano due errori JS legacy/preesistenti su `remind.aspx` e `registrazione.aspx`, non bloccanti.
- Nessun gateway/carrello/checkout/ordine invocato.
- Nessuna password modificata.
- Nessun utente creato.
- Nessuna email reale inviata.
- Nessun dato sensibile esposto.

### 14.8 Audit password/hash - PASSWORD-HASH-AUDIT-2A

Esito audit: A.

| Campo | Valore |
| --- | --- |
| Branch analizzato | `frontend-rebuild` |
| HEAD analizzato | `57ea6a2c750f94286afd1d78214f3dbef8f88a7b` |
| Tipo audit | read-only |
| Backup importati | no |
| File repository modificati | nessuno |
| Dati sensibili esposti | no |

Mappa password:

- Fonte principale account: `login.Password`.
- `login.DataPassword` e usato nel ciclo password/scadenza.
- `ScadenzaPassword` risulta su configurazione azienda/sessione e viene usato per redirect scadenza.
- Campi hash/salt/versione gia esistenti: no.
- Reset token/scadenza token rilevati: no.
- Altri campi password/config esistono per SMTP/export/spedizioni e non vanno confusi con password account.

Riconciliazione `vlogin` / `Newlogin`:

| Oggetto | Backup operativo | Schema versionato | Codice legacy | Impatto | Azione |
| --- | --- | --- | --- | --- | --- |
| `vlogin` | non rilevato come DDL estratto nel blueprint/audit backup | si | si, login/reminder/master/registrazione | divergenza fonti | riconciliare prima di hash |
| `Newlogin` | non rilevato come DDL estratto nel blueprint/audit backup | si | si, registrazione | rischio rottura registrazione | audit DB+gestionale |
| `login.Password` | campo legacy centrale | si | si | cleartext legacy | migrazione progressiva |
| `DataPassword` | campo legacy centrale | si | si | scadenza password | aggiornare solo su successo |

Nota: per `vlogin` e `Newlogin` evitare formulazioni assolute. Specificare sempre la fonte: backup operativo, schema versionato o codice legacy.

Flussi auth:

| Flusso | File | DB coinvolto | Meccanismo password | Rischio | Priorita |
| --- | --- | --- | --- | --- | --- |
| Login pagina | `login.aspx.vb` | `vlogin` | confronto legacy case-insensitive | enumeration, no hash | alta |
| Login master | `Page.master.vb` | `vlogin` | confronto legacy case-insensitive | flow parallelo | alta |
| Registrazione | `registrazione.aspx(.vb)` | `utenti`, `login`, `Newlogin`, `vlogin` | password lowercase, email/sessione | critica | alta |
| Reminder | `remind.aspx.vb` | `vlogin` | recupera password esistente | incompatibile con hash | critica |
| Cambio password | `password.aspx.vb` | `login` | update centralizzato legacy | buon punto per hash adapter | alta |
| Logout/protezione | `logout`, `accessonegato`, `Page.master` | sessione/carrello | session clear/abandon | ok, ma carrello collegato | media |

Sintesi tecnica:

- Login legacy usa query parametrizzata su `vlogin`, ma password confrontata in chiaro e case-insensitive.
- I messaggi login pubblici sono stati mitigati in LOGIN-REGISTER-SECURITY-1 con messaggio generico unico.
- Registrazione usa `Newlogin`, controlli duplicati su `vlogin` e policy vecchia 6-12 alfanumerici.
- Registrazione e stata mitigata a policy 8-25, senza lowercase forzato e senza esposizione password in email/sessione/URL.
- I flow post-registrazione basati su password in sessione sono stati neutralizzati in `Page.master.vb`.
- Reminder non recupera/invia piu password esistente: usa reset tokenizzato fase 1 legacy-compatible.
- Token reset/scadenza token sono gestiti dalla tabella `login_password_reset_tokens`.
- `password.aspx.vb` e il punto piu pulito per futuro hash adapter.
- `Page.master` gestisce `DataPassword`/`ScadenzaPassword` e redirect a `password.aspx`.
- Restano da progettare hash migration, coordinamento gestionale e normalizzazione completa auth.

Impatto gestionale/Vincenzo:

- Impatto alto.
- Il gestionale probabilmente legge/scrive `login.Password` o dipende da `vlogin` / `Newlogin`.
- Prima di cambiare schema servono conferme su lettura login, creazione utenti, reset password, scadenza password, sincronizzazione multi-azienda e deploy DB.

Opzioni hash migration:

| Opzione | Descrizione | Pro | Contro | DB | Gestionale | Raccomandazione |
| --- | --- | --- | --- | --- | --- | --- |
| A hard switch | convertire tutto subito | veloce in teoria | altissimo rischio lockout | alto | alto | no |
| B progressiva on-login | aggiungere hash/salt/versione, migrare al login valido | compatibile, controllabile | richiede adapter e periodo transitorio | medio | medio/alto | consigliata dopo fase D |
| C reset forzato | invalidare legacy e reset utenti | sicurezza forte | impatto utenti/assistenza | medio | alto | solo se autorizzato |
| D preparatoria | eliminare email/sessione/URL password e ridurre enumeration senza schema | riduce rischio subito | non risolve hash | basso | basso/medio | parzialmente eseguita con LOGIN-REGISTER-SECURITY-1 |

Conclusione: opzione D preparatoria e stata parzialmente eseguita con LOGIN-REGISTER-SECURITY-1; reset tokenizzato fase 1 e stato completato senza hash. Resta consigliata opzione B progressiva on-login dopo schema/manuale e audit gestionale.

Backlog consigliato post-audit:

- `LOGIN-REGISTER-SECURITY-1B`: chiuso con PR #117.
- `REMIND-RESET-1A`: audit/progettazione reset tokenizzato, completato read-only.
- `REMIND-RESET-BLUEPRINT-1B`: aggiornare Blueprint con progettazione reset.
- `REMIND-RESET-DB-MANUAL-1C`: manuale DB per Vincenzo, tabella token.
- `REMIND-RESET-DB-MANUAL-1D`: verifica manuale con Germano/Vincenzo.
- `REMIND-RESET-IMPLEMENT-1E`: implementazione `remind.aspx` / `resetpassword.aspx` senza hash.
- `REMIND-RESET-SMOKE-1F`: smoke controllato reset tokenizzato.
- `REGISTRATION-POLICY-1A` / `REGISTRATION-UX-1A`: completare modernizzazione registrazione.
- `GESTIONALE-PASSWORD-AUDIT-1A`: verifica con Vincenzo su `login.Password`, `vlogin`, `Newlogin`.
- `PASSWORD-HASH-SCHEMA-2B`: proposta campi DB/manuale per Vincenzo.
- `PASSWORD-HASH-MIGRATION-2C`: adapter legacy/hash e migrazione on-login.
- `AUTH-CSRF-AUDIT-1A`: audit `AntiCsrfPage` sui flussi auth.
- `AUTH-JS-LEGACY-AUDIT-1A`: audit errori JS legacy su `remind.aspx`/`registrazione.aspx`.

### 14.9 Progettazione reset password tokenizzato - REMIND-RESET-1A

Esito audit/progettazione: A.

| Campo | Valore |
| --- | --- |
| Branch analizzato | `frontend-rebuild` |
| HEAD analizzato | `1f61dd721a485080918fcb9ff8ad67e6738d861a` |
| Tipo audit | read-only |
| Backup importati | no |
| DB runtime interrogato | no |
| File repository modificati in audit | nessuno |
| Dati sensibili esposti | no |

Stato attuale reminder:

- `remind.aspx` oggi non invia piu la password esistente.
- Il flow e stato trasformato in reset tokenizzato fase 1 legacy-compatible.
- Il form richiede email e Codice fiscale oppure Partita IVA.
- Il submit non invia password e non fa enumeration.
- `remind.aspx.vb` genera token solo con un candidato valido e mostra sempre risposta generica.
- I metodi email legacy risultano disabilitati con `Exit Sub`.
- I blocchi email storici restano debito legacy da bonificare in task controllato, senza riportare valori sensibili.
- Reset tokenizzato fase 1 implementato e validato live.

Stato invio email:

- Sender reset tokenizzato implementato con email professionale, riferimenti aziendali e avvertenze anti-phishing.
- L'email legacy page-local resta disabilitata.
- L'infrastruttura email non e centralizzata.
- SMTP/config sono presenti nel sistema, ma valori, host, credenziali e destinatari reali non devono essere riportati.
- Ulteriori evoluzioni del sender richiedono audit controllato.

Stato `password.aspx`:

- `password.aspx` e la pagina canonica autenticata per cambio password.
- Policy attuale: minimo 8 caratteri, massimo 25 caratteri.
- Conferma password obbligatoria.
- Nuova password diversa dalla vecchia.
- `DataPassword` aggiornata solo su cambio password valido e riuscito.
- `password.aspx` non va trasformata in pagina reset anonima.
- Il reset futuro deve avere una pagina separata.

Requisiti reset tokenizzato:

- `remind.aspx` resta la pagina di richiesta reset.
- Risposta sempre generica anti-enumeration.
- Se l'account e valido e abilitato, generazione token.
- Invio email con link reset.
- Link verso pagina dedicata `resetpassword.aspx`.
- Utente imposta nuova password nella pagina reset.
- Token monouso, con scadenza breve e invalidazione dopo uso.
- Nessuna password inviata via email.
- Nessuna password in URL.
- Nessuna enumeration.
- Nessun dettaglio tecnico a video.

Pagine fase 1 operative:

| Pagina | Ruolo | Note |
| --- | --- | --- |
| `remind.aspx` | richiesta reset | email + CF/PIVA, risposta generica anti-enumeration, PRG/F5, card `sent=1` |
| `resetpassword.aspx` | pagina reset tokenizzato | token valido, policy password e conferma |
| `resetpassword.aspx.vb` | code-behind reset | verifica token, update legacy password/DataPassword, consumo token |
| pagina esito opzionale | conferma reset | non introdotta nella fase 1 |
| `password.aspx` | cambio password autenticato | resta separata dal reset anonimo |

Proposta DB token:

Nome consigliato tabella: `login_password_reset_tokens`.

Documento tecnico DB preparatorio: `docs/REMIND_RESET_DB_MANUALE_VINCENZO.md`.

Nota: il manuale e nato come proposta per Vincenzo. Dopo gate DB e runtime fase 1, la tabella risulta creata manualmente su `taikun` e il reset tokenizzato e operativo in modalita legacy-compatible. Il rollout su eventuali altri DB cliente/azienda resta separato.

| Campo | Scopo |
| --- | --- |
| `Id` | PK token |
| `LoginId` | riferimento a `login.id` |
| `TokenHash` | hash SHA-256/compatibile del token, unico |
| `CreatedAt` | creazione |
| `ExpiresAt` | scadenza, consigliato 30 minuti |
| `UsedAt` | valorizzato su uso |
| `IsRevoked`, `RevokedAt`, `RevokedReason` | revoca controllata |
| `Attempts` | limite tentativi |
| `RequestIpHash`, `UserAgentHash` | audit sanificato/opzionale |

Note DB:

- Salvare solo hash del token.
- Token in chiaro solo nel link email.
- Scadenza consigliata: 30 minuti.
- Indice univoco su `TokenHash`.
- Indice su `LoginId`.
- Pulizia periodica dei token scaduti.
- Compatibilita MySQL.
- Tabella gia creata manualmente su `taikun`; da creare in ogni altro DB cliente/azienda coinvolto solo con gate dedicato.
- Necessaria approvazione Vincenzo prima di qualunque ulteriore modifica DB.
- Il manuale `docs/REMIND_RESET_DB_MANUALE_VINCENZO.md` dettaglia schema, query indicative, transazione, rollout multi-azienda, rollback e checklist approvazione.
- Revisione Germano preliminare: tabella confermata come proposta per ogni DB cliente/azienda, non per `connessioni` o `city_registry`.
- Revisione Germano preliminare: no FK iniziale consigliata; `LoginId` resta riferimento logico indicizzato verso `login.id`.
- Revisione Germano/fase 1: flow legacy-compatible, quindi reset tokenizzato aggiorna ancora `login.Password` e `login.DataPassword`.
- Revisione Germano preliminare: il gestionale oggi ha dipendenza operativa dalla password in chiaro nella griglia utenti web; questa dipendenza e debito tecnico da chiudere prima della hash migration.
- `aziende.ScadenzaPassword` e policy aziendale in giorni; il reset riuscito aggiorna `login.DataPassword` ma non modifica `aziende.ScadenzaPassword`.
- Logica scadenza da preservare: `login.DataPassword + aziende.ScadenzaPassword`.

Sicurezza token:

- Almeno 256 bit generati da RNG crittografico.
- Storage solo hash token.
- Token monouso.
- Scadenza breve.
- Consumo atomico con `UsedAt IS NULL` e `ExpiresAt >= NOW()`.
- Invalidazione token precedenti opzionale.
- Rate limiting per email/account/IP hash.
- Messaggi generici.
- Logging sicuro senza token/password.
- Nessun token nei log.
- Minimizzare rischio token in referer.
- HTTPS obbligatorio.

Email reset:

- Oggetto generico.
- Link reset.
- Indicazione scadenza token.
- Testo tipo "se non hai richiesto tu il reset, ignora questa email o contatta l'assistenza".
- Nessuna password.
- Nessun dato sensibile.
- Nessun allegato.
- Compatibilita con configurazione SMTP esistente.
- Fallback assistenza se email non configurata.

Anti-enumeration:

- `remind.aspx` deve rispondere sempre con testo generico.
- Nessuna distinzione pubblica tra email inesistente, utente non abilitato o account bloccato.
- Link reset invalido/scaduto con messaggio generico.
- Evitare differenze di tempi eccessive se possibile.
- Nessun dettaglio tecnico a video.

Relazione con hash migration:

- Reset tokenizzato e prerequisito forte per futura hash migration.
- Nella prima fase puo aggiornare ancora `login.Password` legacy.
- In fase hash futura potra scrivere hash/salt/versione tramite adapter.
- Non deve dipendere dal recupero della vecchia password.
- Deve invalidare il token dopo cambio password.
- Deve aggiornare `DataPassword` solo su reset riuscito.

Impatto gestionale/Vincenzo:

- Il gestionale ha funzioni di reset password?
- Il gestionale legge/scrive `login.Password`?
- Il gestionale usa `DataPassword` / `ScadenzaPassword`?
- Il gestionale deve vedere i token?
- Serve una maschera gestionale per revocare token?
- Ci sono procedure o viste coinvolte?
- Deployment DB multi-azienda: come va gestito?
- La tabella token va creata in ogni DB cliente?

Decisioni preliminari Germano:

- Nome tabella confermato: `login_password_reset_tokens`.
- Tabella da creare in ogni DB cliente/azienda che usa il sito.
- Non creare la tabella nel DB `connessioni`.
- Non creare la tabella nel DB `city_registry`.
- No FK iniziale consigliata, salvo futura approvazione esplicita Vincenzo.
- Gestionale oggi con griglia "Accesso Utenti Web" che mostra password in chiaro.
- Fase 1 reset: legacy-compatible, nessun hash.
- Fase 1 reset: aggiornare `login.Password` e `login.DataPassword`.
- `aziende.ScadenzaPassword` governa la scadenza password in giorni.
- Durata token reset indipendente da `aziende.ScadenzaPassword`; consigliati 30 minuti.
- Futura schermata gestionale JANUS token reset utile, ma fuori scope ora.

Opzioni progettuali:

| Opzione | Descrizione | Esito |
| --- | --- | --- |
| A | Reset tokenizzato minimo, legacy password write | valida ma meno pronta per hash |
| B | Reset tokenizzato hash-ready, oggi scrive legacy | consigliata |
| C | Mantenere solo assistenza manuale | sicura ma non risolve UX |
| D | Rinviare reset e fare hash prima | troppo lenta per recupero accesso |

Conclusione: opzione consigliata B. Implementare reset tokenizzato hash-ready, senza hash migration ora, con adapter/struttura compatibile con futura migrazione.

Micro-task futuri:

- `REMIND-RESET-BLUEPRINT-1B`: aggiornare Blueprint con progettazione reset.
- `REMIND-RESET-DB-MANUAL-1C`: manuale DB per Vincenzo, tabella token.
- `REMIND-RESET-DB-MANUAL-1D`: verifica manuale con Germano/Vincenzo.
- `REMIND-RESET-IMPLEMENT-1E`: implementazione `remind.aspx` / `resetpassword.aspx` senza hash.
- `REMIND-RESET-SMOKE-1F`: smoke controllato.
- `PASSWORD-HASH-SCHEMA-2B`: schema hash/salt/versione.
- `PASSWORD-HASH-MIGRATION-2C`: migrazione progressiva.
- `GESTIONALE-RESET-TOKEN-UI-1A`: futura schermata gestionale JANUS per audit/revoca token reset.
- `GESTIONALE-PASSWORD-HASH-UI-1A`: adeguare gestionale per non mostrare o richiedere password in chiaro.

## 15. Sistema email transazionali

Riferimento operativo completo: `docs/KEEPSTORE_EMAIL_STANDARD.md`.

### 15.1 Stato attuale da audit EMAIL-SYSTEM-AUDIT-1A

Il sistema email e misto legacy/moderno:

- conferma ordine/preventivo inviata da `ordine.aspx.vb` tramite `SendEmail`, dopo creazione documento e commit;
- reset password tokenizzato inviato da `App_Code/PasswordResetTokenService.vb`, con HTML + plain text, token monouso e `TokenHash` su DB;
- registrazione e aggiornamento profilo inviano email da `registrazione.aspx.vb` tramite metodo `Email`, con contenuto migrato su `App_Code/KeepStoreEmailTemplate.vb`;
- `documenti.aspx` non invia direttamente documenti/fatture/proforma, ma inserisce richieste in `inviadocumenti`, da completare/verificare con processo esterno o gestionale;
- cambio password area account, reset completato, cambio stato ordine, spedizione/tracking ed email pagamento gateway dedicate non risultano inviate dal runtime web auditato;
- `mailconfig` esiste nello schema, ma non risulta usata direttamente dal runtime web auditato.

`EMAIL-ORDER-CONFIRMATION-1A` migra la conferma ordine/preventivo di `ordine.aspx.vb` al renderer standard `App_Code/KeepStoreEmailTemplate.vb` usando esclusivamente dati gia disponibili nel punto di invio: documento, righe, pagamento, spedizione, indirizzi e importi persistiti. Trigger, destinatario, BCC, SMTP, timing e condizioni di invio restano invariati; gateway, costi, totali, IVA, DB/schema e `web.config` non vengono modificati.

`EMAIL-AUTH-TEMPLATE-1A` migra gli invii registrazione nuovo cliente e aggiornamento profilo legacy di `registrazione.aspx.vb` al renderer standard `App_Code/KeepStoreEmailTemplate.vb`. Restano invariati destinatario, BCC aziendale, mittente e configurazione SMTP esistente; il contenuto passa a HTML/plain text coerente con lo standard email, senza password nel body. Reset/remind password, email ordine, DB/schema, gateway, carrello/checkout, `web.config`, appSettings e connection string restano fuori scope.

`EMAIL-PASSWORD-TEMPLATE-1A` migra il solo rendering dell'email reset/remind password tokenizzato di `App_Code/PasswordResetTokenService.vb` al renderer standard `App_Code/KeepStoreEmailTemplate.vb`. Il link reset continua a essere generato dal flow esistente e viene usato solo nel corpo email; generazione token, `TokenHash`, scadenza 30 minuti, validazione, consumo, revoca, destinatario, mittente, SMTP/config e anti-enumerazione restano invariati. Nessuna password viene inserita nel body; registrazione/profilo, email ordine, DB/schema, gateway, carrello/checkout e `web.config` restano fuori scope.

Il blocco email account/auth/password e chiuso lato static smoke: PR #175 e PR #176 sono mergeate, registrazione/profilo e reset/remind usano `KeepStoreEmailTemplate`, gli smoke statici sono A e non sono stati eseguiti invii live, creazioni utenti live o reset password reali. Il runtime rendering/smoke resta consentito solo in ambiente autorizzato con DB test, account test e SMTP sink; SMTP/config, DB/schema, gateway, carrello/checkout, prezzi/IVA, email ordine e token flow reset restano invariati.

`EMAIL-LEGACY-SENDS-CLEANUP-1A` / PR #177 classifica i residui email dopo la migrazione al template condiviso. `MailMessage` e `SmtpClient` restano trasporto SMTP vivo per ordine, registrazione/profilo e reset/remind; non vanno rimossi finche il trasporto non viene centralizzato in un task dedicato. Il fallback HTML legacy di `ordine.aspx.vb` resta prudenzialmente attivo solo se il renderer ordine fallisce; gli invii `Contattaci.aspx.vb` e `main.aspx.vb` sono fuori scope account/auth/password e l'import non usato in `documenti.aspx.vb` non blocca il runtime. Nessun codice e stato rimosso nel cleanup controllato per evitare cambi funzionali non richiesti.

Il blocco email migrato su `KeepStoreEmailTemplate` e chiuso a livello statico: email ordine, registrazione/profilo PR #175, reset/remind password PR #176, contatto legacy `main.aspx.vb` PR #178 e `Contattaci.aspx.vb` PR #179 usano il renderer condiviso o risultano stabilizzati sullo standard. Gli smoke statici registrazione/profilo, reset/remind, `main.aspx` contatto e `Contattaci.aspx.vb` sono A. Non sono state inviate email live, non sono stati creati utenti live e non sono state resettate password reali; SMTP/config, DB/schema, gateway, carrello/checkout, prezzi/IVA e `main` restano invariati. Eventuali smoke runtime richiedono ambiente autorizzato con DB test, account test e SMTP sink.

### 15.2 Dati DB coinvolti

Fonti dati ordine:

- documento: `documenti`, `vdocumenticompleta`, `vstampadocumento`;
- righe: `documentirighe`, `vdocumentirighe`;
- totali: `documentipie.TotImponibile`, `TotIva`, `TotaleDocumento`, `CostoSpedizione`, `CostoAssicurazione`, `CostoPagamento`, `TotSconto`;
- pagamento: `documenti.PagamentiTipoId`, `documenti.Pagato`, `documenti.StatoPagamentoWeb`, `documenti.IdTransazione`, `pagamentitipo.Descrizione`, `Informazioni`, `Contrassegno`, `OnLine`, `Banca`, `FE_Pagamento`;
- PayPal: `paypal_express_transazioni`;
- Banca Sella: `bancasella_impostazioni_azienda`, `bancasella_ordini_pagati`, `bancasella_log`;
- spedizione/tracking: `documentipie.VettoriId`, `documenti.Tracking`, `documentipie.Tracking`, `vettori.Descrizione`, `vettori.Informazioni`, `vettori.Link_Tracking`;
- azienda/logo: `aziende.RagioneSociale`, `email`, `Telefono`, `Piva`, `URL1`, `URL2`, `Logo`, `LogoWeb`, `Iban`, `SwiftCode`, `NomeBanca`, `Condizioni_vendita`, `Condizioni_privacy`;
- coda documento: `inviadocumenti`, view `vdatiinviadocumenti`.

Le credenziali SMTP restano dati sensibili: documentare solo i nomi campo (`Smtp`, `User_smtp`, `Password_smtp`), mai valori.

### 15.3 Architettura futura proposta

Separare in micro-componenti:

- motore email: helper unico in `App_Code`, invio SMTP, HTML + plain text, sanitizzazione e logging minimo;
- dati ordine: adapter read-only da documento/righe/totali;
- dati pagamento: adapter che traduce `pagamentitipo`, `Pagato`, `StatoPagamentoWeb` e gateway in stato testuale sicuro;
- dati spedizione: adapter vettore/tracking con link sanificati;
- template: layout table-based max 600/640 px, logo da DB, sezioni coerenti, CSS inline;
- preview/test: modalita di anteprima senza inviare email reali;
- log invio: da progettare, se non esiste gia un tracciamento gestionale sufficiente.

### 15.4 Standard funzionale

Ogni email transazionale deve:

- avere oggetto chiaro e specifico;
- distinguere stato ordine, pagamento e spedizione;
- includere solo dati necessari all'evento;
- avere CTA sicure verso ordine, area account, continua acquisti o assistenza;
- avere versione plain text;
- non includere password, token non necessari, dettagli tecnici, stack trace o transaction id completi non autorizzati;
- usare logo azienda da `aziende.LogoWeb` per header desktop/mobile e footer, con path `/Public/assets/images/logo/{LogoWeb}`, nome file sanificato e fallback interno controllato;
- per nuovi invii runtime, usare la fondazione `App_Code/KeepStoreEmailTemplate.vb`: renderer HTML/plain text, subject helper, microcopy pagamento/spedizione e sanitizzazione logo `LogoWeb`;
- negli invii email gli asset devono essere URL assoluti HTTPS; il logo email resta dinamico da `Aziende.LogoWeb`, non hardcoded, e i link a pagine protette devono passare da login con `ReturnUrl` locale sanificato;
- evitare asset esterni non controllati e percorsi legacy immagini del vecchio sito;
- usare solo font email-safe di sistema, senza Google Fonts/CDN o web font esterni;
- per righe prodotto email, usare immagini articolo da asset pubblici moderni con URL assoluto HTTPS, preferendo `_nomefile` compresso se disponibile, poi originale, con fallback robusto da candidati `Img1..Img6` articolo e senza base64 o allegati.
- per compatibilita Aruba/Webmail strette, evitare tabelle prodotto con molte colonne e header compressi; usare product card table-based con foto fissa e dettagli label/value, mantenendo riepiloghi importanti in layout verticale o massimo due colonne robuste.

### 15.5 Roadmap email

Task consigliati:

1. `EMAIL-ENGINE-1A`;
2. `EMAIL-ORDER-CONFIRMATION-1A`;
3. `EMAIL-BANKTRANSFER-1A`;
4. `EMAIL-COD-1A`;
5. `EMAIL-ORDER-STATUS-1A`;
6. `EMAIL-AUTH-TEMPLATE-1A`;
7. `EMAIL-PREVIEW-TEST-1A`;
8. `EMAIL-DELIVERABILITY-1A`.

Non implementare runtime email senza task dedicato e senza conferma delle fonti bonifico/gestionale con Germano/Vincenzo.

## 16. Registro modifiche tecniche

### CI-FOUNDATION-1A — contratto candidato dei gate sorgente

Workflow `.github/workflows/keepstore-ci.yml` e wrapper `Tools/Invoke-KeepStoreCiGates.ps1`: Windows 2022/PowerShell 5.1 x64, job stabile `keepstore-source-gates`, token sola lettura, nessuna configurazione operativa o credenziale persistita. PR controlla il tree dello SHA head esatto; push task produce un check sullo stesso commit per il futuro FF. Basi: PR base SHA, task merge-base origin/frontend-rebuild (delta cumulativo), stable before SHA dell'evento. Git richiede base antenata, linearita e index/tracked identici a HEAD; seguono diff-check, secret guard incrementale, carrello isolato e precompile sintetica 4.8. Ogni fallimento termina il job, senza fallback/skip. Non prova comportamenti IIS/MySQL, accessi reali o deploy.

Il required check e una risorsa GitHub separata: attivazione sulla sola frontend-rebuild dopo verde reale sul commit integrabile, sorgente GitHub Actions, compatibile con push FF diretto. Stato del run e della regola dal GitHub corrente e rapporto PR, non dedotto dal YAML. [Manifest, prove e limiti](KEEPSTORE_MASTERPLAN_OPERATIVO.md#ci-foundation-1a--2026-10-23). Review indipendente e autorizzazione PO restano necessarie; nessun merge CI automatico, consegna server sospesa.

| Data | Task | PR | Commit | File modificati | Sintesi tecnica | Impatto funzionale | Note/debito residuo |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-09-10 | CART-DEADLOCK-RETRY-1A | #245 | `d773408588c4fc91472a4b71ef9d3980e1c93072` | sette servizi `App_Code` del perimetro carrello | Retry transazionale limitato per MySQL 1213/1205, commit ambiguo fail-closed, idempotenza `indeterminate` e lock merge deterministici | Riduce i fallimenti transitori senza doppio replay o perdita di atomicita | Merge fast-forward da `ef3bce60...`, un commit, zero merge commit; remove/clear, persistenza idempotenza, ordine/inventario e promo ambigua restano audit separati |
| 2026-06-17 | CART-CHECKOUT-UX-SMOKE-FIX-1D | #194 | `1734e1ef8d5c2a78d87db6cf71b1bdf32176308d` | `carrello.aspx`, `cart-ui.css`, documentazione | REV2: `CartActionsWrap` fuori da `CartItemsWrap`, coupon visibile anche in checkout, CSS scoped `.ks-cart-page`, support panel nascosto in conferma | Risolve il nuovo smoke B sui tre step senza duplicare controlli server o cambiare logica business | PR aperta aggiornata; smoke manuale desktop/mobile richiesto; PR #191/coupon non toccati; nessun cambio a prezzi/IVA/totali, ordine/gateway, email, DB/schema/SP |
| 2026-06-17 | CART-CHECKOUT-UX-SMOKE-FIX-1E | #194 | `4ef5407b9871a0d18ad29b1bac00d74da5b4c28b` | `carrello.aspx`, `cart-ui.css`, documentazione | REV3: font leggibili ONSUS, step 1 coupon/riepilogo/azioni ordinati, step 2 coupon + indirizzo compatto + prodotti compatti, step 3 gerarchia finale con sola CTA primaria | Rifinitura finale smoke B REV2 senza cambiare logica business o controlli server | PR aperta aggiornata; smoke manuale desktop/mobile richiesto; PR #191/coupon sospesa/non toccata; nessun cambio a prezzi/IVA/totali, ordine/gateway, email, DB/schema/SP |
| 2026-06-18 | CART-CHECKOUT-UX-SMOKE-FIX-1F | #194 | `32308a1eb5caebada8fcf7e5e38475514d13e31b` | `carrello.aspx`, `cart-ui.css`, `cart-ui.js`, `checkout-ui.js`, documentazione | REV4: un solo handler quantita su `.ks-wg-quantity`, coupon step 2 spostato nello slot checkout con gli stessi controlli server, card indirizzi JS disabilitate a favore della select compatta | Corregge smoke REV3 B su +2 quantita, coupon assente in step 2 e lista indirizzi dispersiva | PR aperta aggiornata; smoke manuale richiesto; PR #191/coupon sospesa/non toccata; nessun cambio a logica sconto/indirizzi, prezzi/IVA/totali, ordine/gateway, email, DB/schema/SP |
| 2026-06-18 | CART-CHECKOUT-UX-SMOKE-FIX-1G | #194 | `b2681ee51c008fa078ef55206948d31cf52efa33` | `carrello.aspx.vb`, documentazione | REV5: `Panel_BuoniSconto.Visible` svincolato da `TableConteggi.Visible`; input sconto visibile se buoni abilitati, carrello con articoli e step non conferma | Corregge smoke REV4 B: il pannello sconto non veniva renderizzato nello step 2 | PR aperta aggiornata; smoke manuale richiesto; PR #191/coupon sospesa/non toccata; nessun cambio a validazione/calcoli sconto, prezzi/IVA/totali, ordine/gateway, email, DB/schema/SP |
| 2026-06-18 | CART-CHECKOUT-UX-FINAL-ALIGN-1A | #194 | `bd4ee5ed5e0895ac32560aca1f9caa68cd6ae0a7` | `carrello.aspx`, `carrello.aspx.vb`, `cart-ui.css`, documentazione | REV6/FINAL: step 1 solo prodotti e totale articoli, coupon solo step 2 con gli stessi controlli WebForms, step 3 senza coupon/`Procedi con l'ordine`, helper SEO locali senza aggiunte a `Header.Controls` | Allinea il flusso a ONSUS e corregge l'errore server sul click `Applica` senza cambiare logica business | PR aperta aggiornata; smoke manuale finale richiesto; PR #191/coupon sospesa/non toccata; nessun cambio a sconti, prezzi/IVA/totali, ordine/gateway, email, DB/schema/SP |
| 2026-06-18 | CART-CHECKOUT-ORDER-FINAL-UX-1A | #194 | `97b19096cb88a996b91b65827cf45e9f3cfe22f2` | `carrello.aspx`, `ordine.aspx`, `ordine.aspx.vb`, `checkout-ui.js`, `cart-ui.css`, documentazione | REV7: coupon step 2 dopo pagamento e prima fatturazione, feedback stilato, dati fatturazione compatti, font aumentati, `ordine.aspx` ricevuta stampabile post-submit | Chiude lo smoke finale B senza cambiare business checkout o calcoli | PR aperta aggiornata; smoke manuale finale richiesto; nessun ordine live/gateway/email eseguito; PR #191/coupon sospesa/non toccata; nessun cambio a sconti, prezzi/IVA/totali, email, DB/schema/SP |
| 2026-06-19 | CART-CHECKOUT-ORDER-FINAL-UX-1B | #194 | `31ea74597b58951523bd265e6d4e545dff82f9b6` | `checkout-ui.js`, documentazione | REV8: scroll top dopo transizione step usando stato step e `sessionStorage`; target `.ks-cart-page`/`.checkout-status` | Risolve lo smoke REV7 B residuo: vista successiva non deve restare in basso dopo postback | PR aperta aggiornata; smoke manuale finale richiesto; nessun cambio layout/business, ordine/gateway, email, DB/schema/SP; PR #191/coupon sospesa/non toccata |
| 2026-06-19 | CART-CHECKOUT-ORDER-FINAL-UX-1C | #194 | `1866451e5db60a066cc2441583ff68315be61fe4` | `carrello.aspx`, `cart-ui.css`, `checkout-ui.js`, documentazione | REV9: coupon applicato dentro card, nessun coupon nello step 1, sidebar senza box coupon duplicato, scroll conferma piu robusto, CTA mobile dopo riepilogo ordine | Risolve smoke REV8 B senza duplicare controlli server o cambiare logica business | PR aperta aggiornata; smoke manuale finale richiesto; nessun ordine live/gateway/email eseguito; PR #191/coupon sospesa/non toccata |
| 2026-06-19 | CART-CHECKOUT-ORDER-FINAL-UX-1D | #194 | `e2e028dc171f8508cc0609b45677258fbe3f23d8` | `cart-ui.css`, documentazione | REV10: mobile conferma in flow verticale, slot CTA statico dopo riepilogo ordine, nessuna sovrapposizione | Risolve smoke REV9 B sul bottone finale non cliccabile in mobile | PR aperta aggiornata; smoke manuale mobile richiesto; nessun cambio business, ordine/gateway, email, DB/schema/SP; PR #191/coupon sospesa/non toccata |
| 2026-06-19 | ORDER-RECEIPT-POLISH-1A | #194 | `41994ea64063b33beb533fe030c5572a86816505` | `ordine.aspx`, `ordine.aspx.vb`, documentazione | REV11: ricevuta ordine piu professionale, bottoni brand, intestazione aziendale stampabile da `Aziende`/sessione e logo `Aziende.LogoWeb` | Rifinisce la pagina `ordine.aspx` dopo checkout REV10 funzionante | PR aperta aggiornata; smoke manuale web/stampa richiesto; nessun cambio a business ordine, carrello/checkout, gateway, email, DB/schema/SP; PR #191/coupon sospesa/non toccata |
| 2026-06-19 | CART-EMPTY-STATE-CLEANUP-1A | #194 | `1795dab6603fb2048810a02dd1e7c15f8cd45455` | `carrello.aspx`, `carrello.aspx.vb`, `cart-ui.css`, documentazione | REV12: empty state unico moderno, classe `ks-cart-is-empty`, tabella/riepilogo/coupon/checkout nascosti con carrello vuoto | Rimuove duplicato/residuo legacy visibile nello stato carrello vuoto | PR aperta aggiornata; smoke manuale carrello vuoto desktop/mobile richiesto; nessun cambio business, ordine/gateway, email, DB/schema/SP; PR #191/coupon sospesa/non toccata |
| 2026-06-19 | CART-EMPTY-STATE-CLEANUP-1B | #194 | `417497d5d6a844c5e9abc33c1c20eaae1efca07d` | `carrello.aspx`, `carrello.aspx.vb`, `cart-ui.css`, documentazione | REV13: conteggio `0 articoli nel carrello` e nota prezzi nascosti fuori card quando il carrello e vuoto | Completa lo smoke B REV12 mantenendo una sola comunicazione empty | PR aperta aggiornata; smoke manuale REV13 richiesto; nessun cambio business, ordine/gateway, email, DB/schema/SP; PR #191/coupon sospesa/non toccata |
| 2026-06-19 | CART-EMPTY-STATE-CLEANUP-1C | #194 | `faace786eb4810a49e1d616c0171f1eebac4ffff` | `carrello.aspx`, `cart-ui.css`, documentazione | REV14: titolo esterno `Il tuo carrello` nascosto solo nello stato `ks-cart-is-empty` | Completa lo smoke B REV13: nello stato vuoto resta solo la card moderna oltre allo stepper | PR aperta aggiornata; smoke manuale REV14 richiesto; nessun cambio business, ordine/gateway, email, DB/schema/SP; PR #191/coupon sospesa/non toccata |
| 2026-06-19 | CART-COUPON-APPLY-STATE-1A | #194 | `35e4abacce2e3b248978b7d78257bc50171bd6e3` | `carrello.aspx`, `carrello.aspx.vb`, `cart-ui.css`, documentazione | Disabilita `Applica` quando il coupon e gia applicato e lo riabilita dopo `Elimina codice` | Evita reinvio dello stesso coupon dopo postback mantenendo controlli WebForms esistenti | PR aperta aggiornata; smoke manuale REV15 richiesto; nessun cambio a logica sconto/calcoli/ordine/gateway/email/DB; PR #191/coupon sospesa/non toccata |
| 2026-06-20 | CART-RECENTLY-VIEWED-1A | #195 | `c0e8cbeaf697805426f993ce3fd67028fc391bb6` | `carrello.aspx`, `carrello.aspx.vb`, `cart-ui.css`, documentazione | Blocco `Visti di recente` ONSUS-style in carrello e checkout, dati reali `ks_recent*`, max 8, esclusi articoli gia in carrello, CTA `Vedi prodotto` | Aggiunge una superficie commerciale utile senza alterare checkout core o calcoli | PR aperta; smoke manuale utente richiesto; nessun cambio a ordine/gateway/email, prezzi/IVA/totali/righe, DB/schema/SP, auth/sessioni/cookie; PR #191/coupon sospesa/non toccata |
| 2026-06-20 | CART-RECENTLY-VIEWED-1B | #195 | `fbbb184d4e670c2ba869f7e09eee973c36972d4c` | `carrello.aspx`, `carrello.aspx.vb`, documentazione | REV2: fallback reale `Potrebbe interessarti anche` da prodotti correlati al carrello quando `ks_recent*` non produce item visibili | Corregge smoke B: il modulo deve apparire in step 1/2 se esistono prodotti reali, restando nascosto in conferma | PR #195 aggiornata; smoke manuale utente richiesto; nessun statico ONSUS, nessun add-to-cart, nessun cambio a ordine/gateway/email, prezzi/IVA/totali/righe, DB/schema/SP, auth/sessioni/cookie; PR #191/coupon sospesa/non toccata |
| 2026-06-25 | ARTICLE-AVAILABILITY-PROMO-LEGACY-1B | #198 | `eaf2618a7a243a43fc733f906061f28a52a559cc` | `App_Code/AvailabilityDisplayHelper.vb`, `App_Code/ProductPromotionDisplayHelper.vb`, `articolo.aspx`, `articolo.aspx.vb`, `product-ui.css`, documentazione | Scheda articolo chiusa: layout ONSUS PR #196, `DispoTipo` PR #197, disponibilita legacy 9/3/2, tooltip `In Arrivo` con icona CSS, promo/listino Webaffare 10 IVA inclusa | Completa solo la scheda articolo `id=12384`; disponibilita numerica letta dal DB live, offerte filtrate per `AziendeId`/listino/data, nessuna estensione a home/catalogo/carrello/ordine | PR #198 mergeata; prossimo step `CART-PROMO-PRICE-REVALIDATION-1A`; nessun cambio a DB/schema/SP, gateway, email/auth, carrello, `cart_add.aspx`, `ordine.aspx`, home o catalogo |
| 2026-06-20 | CART-RECENTLY-VIEWED-1C | #195 | `a0695b98411ab138809c231804f8d1c5da8fc698` | `carrello.aspx`, `carrello.aspx.vb`, `cart-ui.css`, documentazione | REV3: markup/card scoped, immagini contenute, griglia desktop/tablet/mobile e header mostrato solo con card bindate | Corregge smoke B layout sformato/solo header senza cambiare pipeline dati REV2 | PR #195 aggiornata; smoke manuale REV3 richiesto; nessun cambio business, coupon, ordine/gateway/email, prezzi/IVA/totali/righe, DB/schema/SP, auth/sessioni/cookie; PR #191/coupon sospesa/non toccata |
| 2026-06-20 | CART-RECENTLY-VIEWED-1D | #195 | `6136ff9a7ae6ec61e44c4a5a9467900026c88af1` | `carrello.aspx`, `carrello.aspx.vb`, `cart-ui.css`, documentazione | REV4: rendering interamente server-side in unico host, nessun header orfano, fallback catalogo reale dopo recenti/correlati | Corregge smoke B REV3 eliminando markup ibrido/Repeater e nascondendo il modulo quando non ci sono card valide | PR #195 aggiornata; smoke manuale REV4 richiesto; nessun cambio business, coupon, ordine/gateway/email, prezzi/IVA/totali/righe, DB/schema/SP, auth/sessioni/cookie; PR #191/coupon sospesa/non toccata |
| 2026-06-20 | CART-RECENTLY-VIEWED-1E | #195 | `e9c8092f4c94b2b92a722e19b333d8f48bc843fa` | `carrello.aspx`, `carrello.aspx.vb`, `cart-ui.css`, documentazione | REV5: modulo autosufficiente `.ks-rv-*`, host fuori `.ks-cart-page` gestito, immagini vincolate da box/CSS/attributi | Corregge smoke B REV4 con rendering indipendente dal wrapper e nessun testo/card fuori sezione | PR #195 aggiornata; smoke manuale REV5 richiesto; nessun cambio business, coupon, ordine/gateway/email, prezzi/IVA/totali/righe, DB/schema/SP, auth/sessioni/cookie; PR #191/coupon sospesa/non toccata |
| 2026-06-20 | CART-RECENTLY-VIEWED-1F | #195 | `c3ff976fbb5d72c5d5931bb1f245b5360e65f765` | `carrello.aspx.vb`, `cart-ui.css`, documentazione | REV6: rifinitura card, immagini vuote/non caricabili gestite, prezzo/CTA allineati, responsive piu ordinato | Completa il polish visuale dopo smoke B REV5 senza rifare la pipeline dati | PR #195 aggiornata; smoke manuale REV6 richiesto; nessun cambio business, coupon, ordine/gateway/email, prezzi/IVA/totali/righe, DB/schema/SP, auth/sessioni/cookie; PR #191/coupon sospesa/non toccata |
| 2026-06-20 | CART-RECENTLY-VIEWED-1G | #195 | `0f88ab9a6cad084cf1fbbde3da921958d975845a` | `carrello.aspx.vb`, `cart-ui.css`, documentazione | REV7: font coerenti col carrello, deduplica finale ID/codice/URL/nome+prezzo, card senza immagine stabile | Chiude i residui visuali/dedup dopo smoke B REV6 senza cambiare business logic | PR #195 aggiornata; smoke manuale REV7 richiesto; nessun cambio business, coupon, ordine/gateway/email, prezzi/IVA/totali/righe, DB/schema/SP, auth/sessioni/cookie; PR #191/coupon sospesa/non toccata |
| 2026-06-17 | CART-CHECKOUT-UX-SMOKE-FIX-1C | #194 | `f19e9ae6f643ca92b5ceaad8c48410e6da304e91` | `carrello.aspx`, `cart-ui.css`, documentazione | REV1: titolo step dinamico, layout carrello/riepilogo piu stabile, CSS checkout applicato a `.ks-checkout-shell`, sidebar riepilogo e CTA finale unica | Risolve il nuovo smoke B su carrello/checkout/conferma senza cambiare business logic | PR aperta aggiornata; smoke manuale desktop/mobile richiesto; PR #191/coupon non toccati; nessun cambio a prezzi/IVA/totali, ordine/gateway, email, DB/schema/SP |
| 2026-06-17 | CART-CHECKOUT-UX-SMOKE-FIX-1A | #194 | `715bcbf6882f51c90200a9d12a451283ab249091` | `carrello.aspx`, `cart-ui.css`, documentazione | Carica `cart-ui.css`, corregge bottone coupon assoluto, contrasto bottoni scuri e spacing checkout | Risolve smoke B su coupon non visibile, pulsanti illeggibili e checkout compresso senza cambiare logica | PR aperta; smoke manuale desktop/mobile richiesto; PR #191/coupon non toccati; nessun cambio a prezzi/IVA/totali, ordine/gateway, email, DB/schema/SP |
| 2026-06-17 | CART-DISCOUNT-FIELD-UX-1A | #193 | `376898aea8c483e2087442cad43aca08dfd7d335` | `carrello.aspx`, `cart-ui.css`, documentazione | Pannello buono sconto reso esplicito con titolo, microcopy, placeholder, bottone `Applica` e layout responsive | Il campo codice sconto diventa visibile e leggibile senza cambiare logica sconto o postback | PR aperta; smoke manuale desktop/mobile richiesto; PR #191/coupon non toccata; nessun cambio a prezzi/IVA/totali, ordine/gateway, email, DB/schema/SP |
| 2026-06-15 | AUTH-LEGACY-DUPLICATE-AUDIT-FIX-1A | #187 | `52d9fd15e1fd1796f45e335542670d84736378ed` | `resetpassword.aspx`, documentazione | Nasconde il reveal nativo browser sui due campi password del reset, preservando i toggle custom | Evita doppio controllo visivo su reset password senza cambiare token flow o auth | PR da review/merge; nessun cambio a code-behind, sessioni/cookie, registrazione, email/template, DB/schema/SP, carrello/ordine/gateway/prezzi/totali |
| 2026-06-15 | CART-LEGACY-DUPLICATE-AUDIT-FIX-1A | #186 | `38cdab5a76c305940d8735cbf21b3ecc96406959` | `carrello.aspx.vb`, documentazione | Nasconde `CartItemsWrap` durante lo step checkout per evitare doppio rendering con shell checkout e riepilogo laterale | Un solo carrello principale visibile nel percorso checkout, preservando controlli server e flussi esistenti | PR mergeata; smoke `SMOKE CART CHECKOUT UI: A`; nessun cambio a ordine, `Carrello_Documento`, DB/schema/SP, gateway, email/template, prezzi/IVA/totali/righe |
| 2026-06-13 | CART-ADDRESS-ERROR-MESSAGE-1A | #185 | `d3b5de9097328b8b28b6729d899d36e1402e6508` | `carrello.aspx.vb`, documentazione | Alert carrello per `addresserror=1` dopo guard indirizzo ordine | L'utente riceve istruzione chiara quando l'indirizzo selezionato non e piu valido | PR mergeata; smoke `SMOKE CART ADDRESS ERROR: A`; nessun valore querystring riflesso, nessun cambio ordine, DB/schema/SP, gateway, email/template, prezzi/IVA/totali/righe |
| 2026-06-13 | LOGIN-PASSWORD-TOGGLE-1A | #184 | `a1851c52dc1fb03af40a94618c068a5168504ff5` | `login.aspx`, documentazione | Nasconde il reveal nativo browser sul campo password login lasciando il toggle custom come unico controllo visibile | Elimina il doppio "Mostra password" senza cambiare login/auth | PR mergeata e smoke manuale A; `login.aspx.vb`, sessione/cookie, registrazione/reset/remind, DB/schema/SP, checkout/gateway/email fuori scope |
| 2026-06-13 | ACCOUNT-ADDRESS-ORDER-GUARD-1A | #183 | `d7ca913aec57a5f5aebb1537ef08de07a71b3124` | `ordine.aspx.vb`, documentazione | Guard ownership su `SCEGLIINDIRIZZO > 0` prima di `Carrello_Documento` | Blocca ordine se l'indirizzo alternativo selezionato non appartiene all'utente o non e valido | PR mergeata; smoke statico A; runtime solo con ambiente sicuro; nessun cambio DB/schema/SP, carrello, gateway, email/template, prezzi/IVA/totali |
| 2026-06-13 | DOCS-ACCOUNT-AREA-UI-CLOSE-1A | n/a | n/a | documentazione | Chiusura Area Cliente UI/datiutente dopo smoke manuale A | PR #180/#181/#182 e audit duplicati confermati chiusi | Nessun codice, DB/schema/SP, checkout/carrello/ordine/gateway/email modificato |
| 2026-06-13 | ACCOUNT-AREA-LEGACY-DUPLICATES-1A | n/a | n/a | documentazione | Audit statico post-merge PR #182 su pagine account, sidebar e CSS | Nessun duplicato legacy evidente residuo fuori layout; nessun fix applicativo aggiuntivo | Smoke manuale UI area account esito A |
| 2026-06-13 | ACCOUNT-DATIUTENTE-UI-FIX-1A | #182 | `a0023fbc7b27e06a2f82aea49c475576b7fcdb38` | `datiutente.aspx`, `Public/assets/keepstore/css/datiutente-ui.css`, documentazione | Rimozione blocco legacy duplicato fuori layout da pagina dati utente | Lascia una sola UI account coerente e mantiene la sezione legacy solo dentro la card moderna | `datiutente.aspx.vb`, DB/schema/SP, checkout/carrello/ordine, email/template, registrazione e pagine account moderne fuori scope; PR mergeata |
| 2026-06-13 | ACCOUNT-DATIUTENTE-UI-1A | #181 | `bd26979e7d9572fe03a864aa6de18ec6f862dbfc` | `datiutente.aspx`, `Public/assets/keepstore/css/datiutente-ui.css`, documentazione | Sistemazione UI pagina legacy dati utente: card ponte account, CTA verso pagine moderne e sezione legacy incapsulata | Rende la pagina compatibile meno vuota/grezza senza cambiare salvataggi o ownership PR #180 | DB/schema/SP, checkout/carrello/ordine, email/template, registrazione e pagine account moderne fuori scope; PR mergeata |
| 2026-06-13 | ACCOUNT-DATIUTENTE-VALIDATION-1A | #180 | `82c85d13d73128824613018f3975b22fe9165569` | `datiutente.aspx.vb`, documentazione | Hardening minimo pagina legacy dati utente: ownership `LoginId`/`UtentiId`, validazioni server-side leggere e messaggi non tecnici | Riduce rischio modifica dati non coerenti o non appartenenti all'utente loggato senza rifare la pagina legacy | DB/schema/SP, checkout/carrello/ordine, email/template, registrazione e pagine account moderne fuori scope; PR mergeata |
| 2026-06-13 | EMAIL-CONTATTI-TEMPLATE-1A | #179 | `fe75c8874fca5d9ae6ecf436f76c3f51a1c085f6` | `Contattaci.aspx.vb`, documentazione | Migrazione body email contatto di `Contattaci.aspx.vb` al renderer standard HTML/plain text | Uniforma il form Contattaci al template email condiviso mantenendo mittente/destinatario/Reply-To e SMTP esistenti | `main.aspx.vb`, ordine, registrazione/profilo, reset/remind, DB/schema, gateway e carrello/checkout fuori scope; invio live non eseguito |
| 2026-06-13 | EMAIL-MAIN-CONTACT-CLEANUP-1A | #178 | `f5132b24413dd91b3c29a74317468559fe856c89` | `main.aspx.vb`, `App_Code/KeepStoreEmailTemplate.vb`, documentazione | Messa in sicurezza invio contatto legacy di `main.aspx.vb`: body su renderer standard, From aziendale, Reply-To utente e messaggio errore non tecnico | Riduce rischio spoofing mittente, HTML raw e leak `ex.Message` senza cambiare SMTP/config | `Contattaci.aspx.vb`, ordine, registrazione/profilo, reset/remind, DB/schema, gateway e carrello/checkout fuori scope; futuro `EMAIL-CONTATTI-TEMPLATE-1A` separato |
| 2026-06-13 | EMAIL-PASSWORD-TEMPLATE-1A | #176 | `49ee7888f10eddcbe65b96ba257b94657bc9d880` | `App_Code/PasswordResetTokenService.vb`, `App_Code/KeepStoreEmailTemplate.vb`, documentazione | Migrazione rendering email reset/remind password tokenizzato al renderer standard HTML/plain text | Email reset piu coerente con lo standard KeepStore senza cambiare il token flow | Smoke statico `EMAIL-PASSWORD-TEMPLATE-1C = A`; generazione/validazione/scadenza/consumo token, SMTP/config, DB/schema, registrazione/profilo, email ordine, gateway e carrello/checkout invariati; smoke runtime solo con SMTP sink/test |
| 2026-06-13 | EMAIL-AUTH-TEMPLATE-1A | #175 | `6f11e652f5b20d78dbdaac46da808edebd774568` | `registrazione.aspx.vb`, `App_Code/KeepStoreEmailTemplate.vb`, documentazione | Migrazione email registrazione/profilo al renderer standard HTML/plain text | Email account/auth piu coerenti e senza body HTML legacy hardcoded | Smoke statico `EMAIL-AUTH-SMOKE-1A = A`; nessun reset/remind, ordine, SMTP/config, DB/schema, gateway, carrello/checkout o `web.config` modificato |
| 2026-06-10 | EMAIL-ORDER-CONFIRMATION-1A | branch PR | pending | `ordine.aspx.vb`, documentazione | Migrazione conferma ordine/preventivo al renderer standard HTML/plain text con microcopy pagamento/spedizione e fallback legacy | Email ordine piu coerente e professionale | Nessun gateway, totale, DB/schema, SMTP o `web.config` modificato; invio live non testato in PR |
| 2026-06-11 | EMAIL-ORDER-CONFIRMATION-PRO-1A | branch PR | pending | `ordine.aspx.vb`, `App_Code/KeepStoreEmailTemplate.vb`, documentazione | Rifinitura conferma ordine: causale bonifico completa, tabella prodotti con foto/codice/EAN/prezzi, footer `Aziende`, vettori deduplicati e caption IVA prodotti | Email ordine piu completa e professionale | Nessun gateway, totale/costo reale, DB/schema, SMTP o `web.config` modificato; smoke live demandato a Germano |
| 2026-06-11 | EMAIL-ORDER-CONFIRMATION-FINAL-POLISH-1A | branch PR | pending | `ordine.aspx.vb`, `App_Code/KeepStoreEmailTemplate.vb`, documentazione | Polish finale email ordine: copy CTA, nota legale documento vendita, font email-safe, riepilogo ordine leggibile e fallback foto articolo `Img1..Img6` | Email conferma ordine piu chiara e robusta | Nessun gateway, totale/costo reale, DB/schema, SMTP, `web.config` o vecchi invii rimossi |
| 2026-06-12 | EMAIL-ORDER-CONFIRMATION-ARUBA-COMPAT-1A | branch PR | pending | `App_Code/KeepStoreEmailTemplate.vb`, documentazione | Compatibilita Aruba Webmail: prodotti in card label/value e riepiloghi verticali invece di tabelle strette multi-colonna | Email conferma ordine piu leggibile in webmail strette senza cambiare dati | Nessun SMTP, MIME, gateway, totale/costo reale, DB/schema, checkout/sessione o `web.config` modificato |
| 2026-06-09 | EMAIL-ENGINE-1A | branch PR | pending | `App_Code/KeepStoreEmailTemplate.vb`, documentazione | Fondazione renderer email HTML/plain text, subject helper, logo `LogoWeb` e microcopy pagamento/spedizione | Base runtime per migrare invii futuri | Nessun invio reale migrato, nessun SMTP/web.config/DB/gateway modificato |
| 2026-06-09 | EMAIL-SYSTEM-AUDIT-1A | branch PR | pending | `docs/KEEPSTORE_EMAIL_STANDARD.md`, masterplan, blueprint | Audit sistema email transazionali e standard Taikun | Base per motore email futuro | Solo docs, nessun runtime/DB/gateway modificato |
| 2026-05-29 | ACCOUNT-PROFILE-1B | #100/#101/#102 | `f0eeccc...`, `7bfd40c...`, `919b342...` | account profile/sidebar | Profilo account ONSUS e sidebar root/active | Profilo stabilizzato | Cleanup inline non completo all'epoca |
| 2026-05-29 | ACCOUNT-ADDRESS-1B | #107 | `a4381b83ec5c617c6dc75022d30580ded5394f62` | `Page.master.vb`, `my-account-address.aspx` | Indirizzi read-only ONSUS | Pagina indirizzi stabile | Add/edit/delete rimandati |
| 2026-05-29 | ACCOUNT-SIDEBAR-INLINE-CLEANUP-2B | #109 | `7fe10f0edfbc7b7d5951116697c6654a100ba60f` | `Page.master.vb`, `documenti.aspx` | AccountSidebar globale su documenti e selector dinamico | Lista documenti stabile | Nessun gateway diretto |
| 2026-05-29 | ACCOUNT-PASSWORD-SECURITY-1B | #111 | `90c13d3bb41ff8d437f3cc9605a736659b04f4ce` | password flow/account link | `password.aspx` canonica e redirect legacy | Cambio password stabilizzato | Hash non implementato |
| 2026-05-29 | ACCOUNT-PASSWORD-SECURITY-1I | #112 | `3d1873f5e3ea071ef187cc906f5d8712a58a09e6` | `password.aspx.vb` | Hotfix validazioni atomiche conferma password | Nessun update su validazioni fallite | Login/register legacy da audit |
| 2026-06-05 | LOGIN-REGISTER-1A | audit | n/a | nessuno | Audit read-only login/registrazione/remind | Rischi legacy mappati | Hash migration da pianificare |
| 2026-06-05 | BLUEPRINT-1A | #114 | `0e030f8...` | `docs/KEEPSTORE_SYSTEM_BLUEPRINT.md` | Creazione blueprint tecnico permanente | Nuova base documentale stabile | Da mantenere in parallelo al masterplan |
| 2026-06-05 | BLUEPRINT-1B | #114 | branch PR | `docs/KEEPSTORE_SYSTEM_BLUEPRINT.md` | Integrazione backup database cliente/azienda, city registry e connessioni gestionale | Conoscenza architetturale e preparazione audit DB futuri | Nessun backup estratto/importato, nessun dato sensibile esposto |
| 2026-06-05 | DB-BACKUP-AUDIT-1A / DB-BACKUP-BLUEPRINT-1B | documentale | branch PR | `docs/KEEPSTORE_SYSTEM_BLUEPRINT.md` | Integrazione mappa sanificata dei tre database KeepStore | Nessun runtime; alta utilita per progettare login/hash/registrazione/gestionale | Nessun backup importato, nessun dato sensibile esposto |
| 2026-06-05 | DB-BACKUP-BLUEPRINT-1C-FIX | documentale | branch PR | `docs/KEEPSTORE_SYSTEM_BLUEPRINT.md` | Correzione nota `vlogin` / `Newlogin` | Distingue backup operativo, schema versionato e codice legacy | Nessun file SQL modificato, nessun dato sensibile esposto |
| 2026-06-05 | PASSWORD-HASH-AUDIT-2A / PASSWORD-HASH-BLUEPRINT-2B | documentale | branch PR | `docs/KEEPSTORE_SYSTEM_BLUEPRINT.md` | Integrazione audit hash/password, flussi auth legacy e opzioni migrazione | Nessun runtime; base tecnica per mitigazione e futura hash migration | Nessun codice/DB modificato, nessun dato sensibile esposto |
| 2026-06-05 | LOGIN-REGISTER-SECURITY-1B/1H/1I | #117 | `f51ab9a4df9afb71760a31db97ed0eac547cd9c3` | `Page.master.vb`, `login.aspx.vb`, `registrazione.aspx`, `registrazione.aspx.vb`, `registrazioneok.aspx`, `remind.aspx`, `remind.aspx.vb` | Mitigazioni immediate login/registrazione/reminder senza schema change | Riduzione esposizione password e enumeration | Nessun hash, nessun DB change, nessun utente/password/email reale modificato/inviato |
| 2026-06-05 | REMIND-RESET-1A / REMIND-RESET-BLUEPRINT-1B | documentale | branch PR | `docs/KEEPSTORE_SYSTEM_BLUEPRINT.md` | Progettazione reset password tokenizzato hash-ready | Nessun runtime; base tecnica per futuro reset sicuro | Nessun codice/DB modificato, nessun dato sensibile esposto |
| 2026-06-05 | REMIND-RESET-DB-MANUAL-1C | documentale | branch PR | `docs/REMIND_RESET_DB_MANUALE_VINCENZO.md`, `docs/KEEPSTORE_SYSTEM_BLUEPRINT.md` | Manuale tecnico DB per Vincenzo sulla tabella reset token | Nessun runtime; base per approvazione DB futura | Nessun codice/DB modificato, nessuna tabella creata, nessun dato sensibile esposto |
| 2026-06-05 | REMIND-RESET-DB-REVIEW-1G | documentale | branch PR | `docs/REMIND_RESET_DB_MANUALE_VINCENZO.md`, `docs/KEEPSTORE_SYSTEM_BLUEPRINT.md` | Integrazione feedback Germano: strategia legacy-compatible, tabella per DB cliente, no FK iniziale, `aziende.ScadenzaPassword`, futura UI JANUS token reset | Nessun runtime; chiarisce impatto gestionale e scadenza password | Nessun codice/DB modificato, nessuna tabella creata, nessun dato sensibile esposto |
| 2026-06-07 | ACCOUNT-PROFILE-ADDRESS-CLOSE-1A | #136-#145 | `6160bd8...` - `1fe259a...` | account profile/address/login docs | Chiusura blocco account profilo/indirizzi: dashboard profilo, dettagli account, indirizzi autonomi e smoke live finale | Area account profilo/indirizzi stabile | Il follow-up carrello indirizzi e stato poi chiuso nel blocco #147-#150; nessun DB/schema modificato |
| 2026-06-09 | CART-INLINE-ADDRESS-CITYREGISTRY-STEP | #147-#150 | `5c4ec079...` - `b41cc367...` | `carrello.aspx`, `carrello.aspx.vb`, `documentidettaglio.aspx`, docs | Carrello ONSUS con selezione indirizzi, add/edit inline, lookup CAP da `city_registry` e step `Conferma` | Carrello stabile post-smoke live | Nessun gateway/core checkout, costi/totali, DB/schema o SQL modificato |
| 2026-06-09 | ORDER-CONFIRMATION-UX-1A | PR da verificare | branch task | `documentidettaglio.aspx`, `documentidettaglio.aspx.vb`, `Public/assets/keepstore/css/order-ui.css`, docs | Hero conferma ordine, card post-acquisto, stampa/copia numero ordine e timeline locale | Migliora touchpoint post-acquisto e dettaglio storico | Nessun gateway core, totali/costi, DB/schema o SQL modificato; smoke live richiesto |

## 17. Debito tecnico e backlog architetturale

- `B2C-WITHDRAWAL-COMPLIANCE-AUDIT-1A`: requisiti documentati, ma audit differito per decisione Germano e non attivo. Se verra riprioritizzato restera read-only e mappera pagine legali/footer/ordini, documenti web, ownership e multi-azienda, B2C/B2B, consegne, resi/RMA, mailer/outbox, identificazione ordine, modello dati, DDL/indici proposti, `EXPLAIN`, manifest e test; nessun DDL o implementazione.
- `B2C-WITHDRAWAL-FUNCTION-1A`: condizionato all'audit, alla review ChatGPT, all'autorizzazione Germano e alla validazione legale; potenziale release blocker. Include percorsi pubblico/autenticato, doppia conferma, immutabilita, persistenza atomica, ricevuta durevole, outbox/retry e controlli di sicurezza.
- `B2C-WITHDRAWAL-REFUND-AUTOMATION-1A`: futuro separato e non autorizzato; nessun rimborso, annullamento ordine, gateway o movimento magazzino implicito nel primo rilascio.
- Stime provvisorie da aggiornare dopo l'audit: audit `8-16h`; schema/servizio `12-20h`; UI e ordini `16-28h`; ricevuta/email/outbox `12-24h`; sicurezza/test/review/PR/merge/smoke `16-28h`; sviluppo totale `64-116h` (`8-14,5` giornate), validazione legale esterna `4-8h`, calendario indicativo `2-5` settimane.
- `CART-BATCH-ATOMICITY-1A`: CHIUSO / A con PR #242; non e piu un task aperto.
- `CART-DEADLOCK-RETRY-1A`: CHIUSO / A con PR #245 e checkpoint `d773408588c4fc91472a4b71ef9d3980e1c93072`; contratto stabile in `2.3.4`.
- `CART-REMOVE-TRANSACTION-HARDENING-1A`, `CART-MOBILE-RESPONSIVE-UX-1A`, touch target mobile `44x44` e `CART-HISTORY-STOCKERROR-MINICART-UX-1A` sono CHIUSI / A e non sono piu backlog.
- `CART-IDEMPOTENCY-PERSISTENCE-AUDIT-1A` e chiuso E e differito: la persistenza oltre `Session`/`InProc` richiede una decisione infrastrutturale e non e il prossimo task.
- `ORDER-DURABLE-IDEMPOTENCY-1A` e chiuso A dopo deployment autorizzato e smoke REV5; la PR #254 e stata integrata fast-forward nel checkpoint `9fed039d4563fd20ecc02859236d90e7a2f0be5d`.
- Audit schema monetario `DOUBLE`, `HOME-TTFB-PERFORMANCE-1A` e `MYSQL-CONNECTOR-DEPENDENCY-AUDIT-1A` restano separati.
- `PROMO-AMBIGUOUS-STATE-REACHABILITY-1A`: task commerciale separato sulla possibile irraggiungibilita di `AmbiguousCommercialRule`; oggi risultano zero offerte ambigue attive e non ha priorita sul carrello.
- Il limite massimo `Decimal` interno e il limite HTTP richiedono futuro allineamento. Lo schema monetario `DOUBLE` resta debito, non corretto dal batch.
- Coupon/Groupon resta differito a `COUPON-CART-LIFECYCLE-1A` per decisione Product Owner; la chiusura batch non lo certifica ne lo attiva.
- `GLOBAL-TYPOGRAPHY-ONSUS-AUDIT-1`, `GLOBAL-TYPOGRAPHY-ONSUS-1A` e `GLOBAL-TYPOGRAPHY-ONSUS-1B`: CHIUSI / A. `GLOBAL-TYPOGRAPHY-ONSUS-1C`: NON NECESSARIO / NON CREATO. Il blocco typography storefront resta chiuso; audit catalog parity e runtime `1A/1B/1C` sono chiusi, senza dichiarare `articoli.aspx` completa.
- `CATALOG-ONSUS-PARITY-1C-IMAGE-PATH-404`: CHIUSO / A; anche pager/posizione recent, quattro viste mobile, compact grid e containment recent sono chiusi dal blocco runtime successivo. I gap P1/P2 catalogo residui restano backlog. Availability, `CATALOG-ASYNC-CART-1A`, login return e login access sono integrati. L'ordine qui originariamente riportato, con hotfix `Demo` e audit promo ancora futuri, e storico superato; vale la roadmap promo route/UX/HOME async del checkpoint corrente. `SIDE-CART-OFFCANVAS-ONSUS-AUDIT-1` resta separato.
- `STOREFRONT-CART-STATE-PERSISTENCE-REGRESSION-AUDIT-1`: CHIUSO / B diagnostico; `STOREFRONT-CART-STATE-PERSISTENCE-1A`: CHIUSO / A. `ARTICOLO-CART-QTY-IN-PDP-AUDIT-1` e `ARTICOLO-CART-QTY-IN-PDP-1A` sono ASSORBITI / SODDISFATTI e non restano backlog autonomi.
- `CART-ADD-QTY-SERVER-MAX-HARDENING-AUDIT-1`: backlog sicurezza separato nato dall'audit PDP CTA; verificare se `cart_add.aspx` debba applicare server-side lo stesso massimo quantita `9999` usato altrove. Nessun fix autorizzato e nessuna classificazione come vulnerabilita critica prima dell'audit; mantenere visibile prima del go-live.
- `CART-SESSIONID-LOG-REDACTION-1A`: backlog hardening separato nato dall'audit cart-state; verificare e redigere i log legacy di `aggiungi.aspx.vb` che possono contenere SessionId completo. Non modificato dal task cart-state e non classificato critico senza audit.
- Hash/migrazione password non implementati.
- Password legacy ancora in chiaro nel DB e nel meccanismo login.
- Assenza campi hash/salt/versione.
- Audit hash/login/registrazione/reset completato in `PASSWORD-HASH-AUDIT-2A`; resta da scegliere la strategia implementativa.
- `vlogin` / `Newlogin` da riconciliare fra backup operativo, schema versionato, codice e gestionale.
- Gestione hash richiede coordinamento con Vincenzo.
- `remind.aspx` sostituito con reset tokenizzato fase 1 legacy-compatible.
- Reminder automatico password disabilitato; reset tokenizzato operativo.
- Tabella token reset creata manualmente su `taikun`; rollout su eventuali altri DB cliente/azienda resta separato.
- Email reset implementata con template professionale e avvertenze anti-phishing.
- Reminder oggi genera token solo con un candidato valido email + CF/PIVA.
- Warning legacy `remind.aspx.vb` da bonificare in task controllato non urgente.
- DB/schema reset tokenizzato approvato ed eseguito manualmente su `taikun`; ulteriori DB richiedono gate dedicato.
- Manuale DB disponibile in `docs/REMIND_RESET_DB_MANUALE_VINCENZO.md` e aggiornato con la chiusura fase 1.
- Gestionale oggi dipendente dalla password web in chiaro; incompatibile con futura hash migration.
- `aziende.ScadenzaPassword` documentato come policy aziendale in giorni; reset tokenizzato non deve modificarlo.
- Relazione scadenza password documentata: `login.DataPassword + aziende.ScadenzaPassword`.
- Futura schermata gestionale JANUS token reset da progettare in `GESTIONALE-RESET-TOKEN-UI-1A`.
- Futura rimozione visualizzazione password in chiaro dal gestionale da progettare in `GESTIONALE-PASSWORD-HASH-UI-1A`.
- Registrazione mitigata, ma da modernizzare lato UX e sicurezza.
- Login mitigato nei messaggi, ma ancora legacy e senza hash.
- Gestione password via email/sessione/URL mitigata in LOGIN-REGISTER-SECURITY-1; mantenere guardrail e completare reset/hash.
- `AntiCsrfPage` da valutare sulle auth pages e sulle pagine con azioni state-changing.
- Rigenerazione sessione post-login da verificare/implementare.
- Errori JS legacy su `remind.aspx`/`registrazione.aspx` da valutare in task separato.
- `datiutente.aspx` legacy/compatibilita con tab/JS e gestione salvataggi/destinazioni.
- Delete indirizzi non migrato; add/edit sedi alternative e predefinito sono ora su `my-account-address.aspx`.
- Carrello indirizzi/CAP/step `Conferma` chiuso con `CART-ADDRESS-SELECTION`, `CART-INLINE-ADDRESS-PAYPAL-RETURN` e `CART-INLINE-ADDRESS-CITYREGISTRY-STEP`; non riaprire salvo bug live verificato. Gateway/core checkout e pagamenti restano task separati.
- Cleanup sidebar/nav inline legacy account verificato da `ACCOUNT-AREA-LEGACY-DUPLICATES-1A`: nessun duplicato evidente residuo fuori layout da correggere.
- `LOGIN-REGISTER-SECURITY-1B`: chiuso con PR #117.
- `REMIND-RESET-1A`: audit/progettazione reset tokenizzato, completato read-only.
- `REMIND-RESET-BLUEPRINT-1B`: aggiornare Blueprint con progettazione reset.
- `REMIND-RESET-DB-MANUAL-1C`: manuale DB per Vincenzo, tabella token.
- `REMIND-RESET-DB-MANUAL-1D`: verifica manuale con Germano/Vincenzo.
- `REMIND-RESET-IMPLEMENT-1E`: implementazione `remind.aspx` / `resetpassword.aspx` senza hash.
- `REMIND-RESET-SMOKE-1F`: smoke controllato.
- `REGISTRATION-POLICY-1A` / `REGISTRATION-UX-1A`: completare modernizzazione registrazione.
- `GESTIONALE-PASSWORD-AUDIT-1A`: verifica con Vincenzo su `login.Password`, `vlogin`, `Newlogin`.
- `GESTIONALE-RESET-TOKEN-UI-1A`: futura griglia JANUS per token reset.
- `GESTIONALE-PASSWORD-HASH-UI-1A`: rimozione dipendenza gestionale da password in chiaro.
- `PASSWORD-HASH-SCHEMA-2B`: proposta campi DB/manuale per Vincenzo.
- `PASSWORD-HASH-MIGRATION-2C`: adapter legacy/hash e migrazione on-login.
- `AUTH-CSRF-AUDIT-1A`: audit `AntiCsrfPage` sui flussi auth.
- `AUTH-JS-LEGACY-AUDIT-1A`: audit errori JS legacy su `remind.aspx`/`registrazione.aspx`.
- Integrazione gestionale da considerare prima di modifiche DB/hash.
- `DB-BACKUP-AUDIT-1A`: audit read-only dei tre backup per mappa tabelle/view/procedure, senza dati sensibili.
- `DB-BACKUP-BLUEPRINT-1B`: aggiornamento blueprint con mappa DB sanificata.
- `DB-MULTITENANT-AUDIT-1A`: audit del modello multi-azienda/multi-database e relazione con `connessioni`.
- `CITY-REGISTRY-AUDIT-1A`: audit citta/CAP usati in registrazione sito e gestionale.
- Task Vincenzo/manuale tecnico: documento operativo per modifiche DB richieste e coordinamento gestionale.

## 18. Sezione brochure sintetica

Questa sezione raccoglie materiale prudente e riusabile per una brochure tecnica o commerciale sintetica. Non contiene promesse non verificate.

### 17.1 Punti di forza ecommerce

- Piattaforma ecommerce collegata a logiche gestionali KeepStore.
- Area cliente con dashboard, profilo, ordini/documenti, wishlist e cambio password.
- Supporto documenti/ordini con stati ordine e pagamento separati.
- Integrazione PayPal Checkout Orders API v2 LIVE-only pronta per configurazione e smoke reale separato.
- Architettura WebForms consolidata e progressivamente modernizzata con template ONSUS.

### 17.2 Funzionalita chiave

- Catalogo prodotti e ricerca.
- Schede prodotto.
- Carrello e checkout.
- Area account.
- Documenti/ordini e dettaglio ordine.
- Wishlist.
- Coupon/promozioni.
- Email/notifiche legacy.
- Integrazione con database gestionale.

### 17.3 Caratteristiche distintive

- Refactoring progressivo senza rompere i contratti gestionali esistenti.
- Separazione tra stato ordine e stato pagamento.
- AccountSidebar condivisa e navigazione account coerente.
- Documentazione operativa e blueprint tecnico mantenuti in parallelo.

### 17.4 Vantaggi operativi

- Continuita su codice legacy.
- Migrazioni graduali e verificabili.
- Smoke test desktop/mobile sui refactor principali.
- Guardrail forti su DB, pagamenti, carrello e dati sensibili.

### 17.5 Automazioni

Da completare con audit dedicato. Sono presenti flussi automatici/legacy collegati a email, carrello, PayPal recheck e gestione sessione.

### 17.6 Integrazione gestionale

La piattaforma web usa dati e contratti collegati al gestionale KeepStore. Ogni modifica a DB, password, documenti, ordini o indirizzi deve valutare compatibilita gestionale.

### 17.7 Area cliente

Area cliente modernizzata nelle pagine principali: dashboard, profilo, indirizzi read-only, documenti, wishlist e cambio password.

### 17.8 Documenti/ordini

Lista documenti con selector dinamico e dettaglio ordine con stato ordine/pagamento separato. Retry pagamento gestito nel dettaglio quando previsto, non nella lista.

### 17.9 Sicurezza e sviluppo evolutivo

Il cambio password account e stabilizzato e i flussi login/registrazione/reminder sono oggetto di progressivo consolidamento e riduzione dei rischi legacy. Il reset password tokenizzato fase 1 e operativo e validato live; hash/migrazione password, CSRF auth e ulteriore modernizzazione registrazione restano backlog prioritari.

## 19. Glossario

| Termine | Definizione |
| --- | --- |
| AccountSidebar | Controllo condiviso per navigazione account. |
| ONSUS | Template/linea UX usata come riferimento per refactor moderni. |
| WebForms | Framework ASP.NET a pagine/eventi server usato da KeepStore. |
| code-behind | File VB.NET associato a pagina/controllo ASPX/ASCX. |
| master page | Layout principale condiviso delle pagine WebForms. |
| DataPassword | Campo/sessione usato per data cambio password. |
| ScadenzaPassword | Valore configurativo/sessione per scadenza password. |
| legacy | Codice o flow storico non ancora modernizzato. |
| smoke test | Verifica funzionale mirata su ambiente reale o locale. |
| PR | Pull request GitHub verso branch base. |
| merge commit | Commit creato dal merge non squash/non rebase. |
| hash migration | Migrazione da password legacy in chiaro a password hashata. |

## 20. Regole per aggiornamenti futuri

Da BLUEPRINT-1A in poi, ogni task con modifica funzionale o audit rilevante deve valutare se aggiornare:

- `docs/KEEPSTORE_MASTERPLAN_OPERATIVO.md`
- `docs/KEEPSTORE_SYSTEM_BLUEPRINT.md`

Regola pratica:

- Masterplan = operativo/stato avanzamento, task, merge, smoke, cleanup, prossimi step.
- Blueprint = architettura, funzionalita, mappe tecniche, flussi, DB noto, componenti, debiti stabili e conoscenza riusabile.

Se un task cambia una pagina, un flow, una tabella, un componente condiviso, una policy di sicurezza o una integrazione, il blueprint deve essere aggiornato o esplicitamente marcato come non impattato nel report del task.

Quando si lavora su login, registrazione, utenti, indirizzi o documenti, verificare se l'impatto riguarda anche il gestionale e i database condivisi. Quando si lavora sulla registrazione, considerare sempre il registry `city_registry`. Quando si lavora su configurazione clienti/aziende, indirizzamento gestionale o multi-tenant, considerare sempre il registry `connessioni`.
## Standard multi-database delle stored procedure

Database-per-cliente con schema canonico condiviso. Nessuna nuova stored procedure, migrazione o modifica schema può essere considerata completata se non comprende sia l’upgrade dei database esistenti sia il provisioning automatico dei nuovi database.

La definizione canonica usa tabelle non qualificate; l’installer qualifica soltanto la routine nel database validato, preservando DEFINER, SQL SECURITY, SQL_MODE, charset/collation e privilegi per ciascun cliente. Il rollout è DryRun di default, richiede `-Apply` e conferma locale, esegue preflight globale, verifica immediata e rollback isolato in caso di errore.

La compatibilità strutturale non costituisce autorizzazione al deployment. L’allowlist dei database destinatari è stabilita esclusivamente dal Product Owner.

## 21. Isolamento carrello multi-storefront

### 21.1 Modello owner

`carrello` conserva il modello storico senza `AziendaId`: `LoginId` per righe autenticate e `SessionId varchar(50)` per righe anonime. L'isolamento non richiede una migration perché il confine azienda viene certificato prima dell'accesso e codificato nell'owner anonimo:

- autenticato: connessione/database configurato + azienda risolta per host + `LoginId`, valido solo se `AuthenticatedAziendaID` coincide;
- anonimo legacy: connessione/database configurato + azienda risolta per host + token `ksc1_` derivato dalla sessione, lungo 48 caratteri; anonimo persistente: stesso scope + `ksc2_` derivato dal secret del cookie (sezione 21.4), lungo 48 caratteri;
- listino: quello della sessione autenticata validata oppure `Aziende.ListinoDefault` per l'anonimo.

`CartStorefrontOwnerContext` risolve il tenant con `StorefrontSeoTenantContext`, ottiene l'identita database sanitizzata dalla connection string e fallisce chiuso su host/azienda/account incoerenti. Per le mutazioni rifiuta anche un alias per cui la policy richiede redirect canonico. Non accetta owner o azienda da form, querystring o hidden field.

### 21.2 Consumatori e query

Il resolver comune alimenta:

- `CartMutationService`: add, batch, quantita, remove e clear transazionali;
- `CartOwnershipService`: merge login delle sole righe anonime dello stesso token azienda;
- `CartPriceRevalidationHelper`: prezzo, listino e promo del contesto corrente;
- `CartStateSnapshotProvider`: stato condiviso HOME/catalogo/PDP;
- `carrello.aspx`, `Page.master` e `MiniCart.ascx`: pagina, header e minicart coerenti;
- `CartMutationIdempotencyService`: fingerprint `database + azienda + owner + operazione + payload`.

Le clausole SQL continuano a usare `LoginId=?ownerLoginId` oppure `COALESCE(LoginId,0)<=0 AND SessionId=?ownerSessionId`, ma i parametri sono prodotti soltanto dal resolver autorevole. Non esiste fallback al primo carrello e non viene effettuato merge di un `SessionID` storico ambiguo.

### 21.3 Sicurezza e compatibilita

POST-only, CSRF, same-origin, ReturnUrl locale, transazioni, retry, idempotenza e revalidation preesistenti restano invariati. Lo stesso catalogo e lo stesso `ArticoliId` possono avere quantita, prezzi e promo diversi nei due storefront. Cambio host invalida account incompatibili; logout non rende visibile il carrello autenticato e un nuovo login nello storefront corretto lo recupera tramite `LoginId` validato.

La prova sintetica same-database copre i 25 casi richiesti, usa rollback completo (`0 -> 0`) e non crea documenti, ordini o righe di idempotenza ordine. Il follow-up `MULTI-STOREFRONT-ORDER-PROVENANCE-EMAIL-1A` e stato implementato successivamente con provenienza persistente, replay e documenti tenant-scoped ed e-mail azienda-scoped.

### 21.4 Persistent anonymous cart — architettura canonica integrata

La precedente roadmap session-bound e storica e superata. Runtime #297 (`6789fc1784bd695e3ec2bd0041d13b43154b08de`), cleanup #298 (`44016ffc2f29cae1cf235e46e6b115d8035ab6d6`) e privacy #299 (`a4238abfc8eae7fefbb985672d4cd5bddabf4118`) sono CHIUSI A e integrati FF-only, zero merge commit. La foundation #296 e separata dal runtime. Questa chiusura non certifica automaticamente il rollout di ciascuna istanza production.

#### Owner resolution e cookie

`CartStorefrontOwnerContext` / `CartStorefrontScopePolicy` conservano l'autorita di database configurato, azienda host-scoped e account verificato. Owner autenticato = `database + AziendaId + LoginId`; anonimo legacy = `database + AziendaId + ksc1`; anonimo persistente = `database + AziendaId + ksc2`. Un cookie di un altro host/database/azienda non attribuisce ownership; host sconosciuti, alias mutativi incompatibili e marker account incoerenti falliscono chiusi.

`PersistentAnonymousCartOwnerService` e un reader: valida `__Host-KeepStoreCart` nel formato `v2.<43 Base64URL>` (32 byte / 256 bit casuali, nessun padding). Deriva `ksc2_` con SHA-256 su serializzazione versionata e non ambigua di dominio tecnico, database, azienda e secret; consulta il registry della stessa azienda e restituisce un owner utilizzabile soltanto per `ACTIVE` non scaduto e metadata coerenti. Non copia il raw secret o valore cookie in DB, Session o log. Il cookie non contiene dati personali, prodotti, prezzi o identificativi account leggibili.

Cookie prima parte host-only: `Secure`, `HttpOnly`, `SameSite=Lax`, `Path=/`, nessun `Domain`. Stato reader: `NO_COOKIE`, `MALFORMED_COOKIE`, `NOT_FOUND`, `EXPIRED`, `CONSUMED`, `REVOKED`, `ACTIVE`, `TECHNICAL_ERROR`; l'errore tecnico non viene trasformato in un nuovo owner utilizzabile ignorando il guasto. Le righe storiche con solo SessionID grezzo non vengono reclamate automaticamente.

#### Registry, activation e lifecycle

`carrello_anonimo_persistenza` ha stati `ACTIVE`, `CONSUMED`, `REVOKED`; tempi UTC e `UTC_TIMESTAMP(6)` del DB sono autorevoli. Unicita azienda/owner e confronti case-sensitive preservano lo scope. La foundation richiede anche l'indice `carrello(SessionId)` e motori transazionali.

`PersistentAnonymousCartMutationActivation` prepara un candidato solo per intent mutativo anonimo autorizzato. Il secret resta request-local; mutazione, INSERT registry e rekey delle sole righe `ksc1 -> ksc2` appartengono alla stessa transazione. Snapshot prima/dopo esclude ownership e timestamp volatili: GET/read/no-op non creano cookie/registry e non allungano la scadenza. Il valore del cookie e preparato prima del commit solo se gli header permettono ancora la risposta, con rollback/riconciliazione dedicati.

`PersistentAnonymousCartLifecycleService` rinnova `LastActivityUtc/ExpiresUtc` soltanto su differenza effettiva del carrello: massimo 30 giorni dall'ultima mutazione, non dalla semplice navigazione. Se l'owner resta senza righe diventa `REVOKED`; cookie scaduto/eliminato. Cookie stale di uno stato terminale viene rimosso best-effort; non riattiva owner consumati o revocati. Nessuna prenotazione inventario viene effettuata dal lifecycle.

#### Idempotenza, quantita tradizionale e failure semantics

`CartMutationIdempotencyService` espone il descriptor dell'intent attivo in `HttpContext.Items` solo durante `processing`, ricontrollando entry, owner e digest. L'autorizzazione della transizione `ksc1 -> ksc2` lega stesso database, azienda, RequestId, operazione e payload; non abilita replay su owner arbitrari. `Complete`, `Abandon` e `Indeterminate` rimuovono la disponibilita del descriptor.

Il percorso tradizionale Aggiorna carrello usa una RequestId in ViewState protetto creata prima del rendering, mai nel click handler; vecchi POST privi di ID valido falliscono chiusi. Un click = un `cart-set-batch`, payload `rows-target-v1` ordinato per CartRowId, senza duplicati e con quantita valida/cultura invariante. La stessa lista alimenta payload e `UpdateStandardQuantities`; SET e assoluto. Replay completato e collisione non ripetono DML; successo completa l'intent, errore certo lo abbandona, commit indeterminate non lo abbandona.

Un commit ambiguo non autorizza a rigenerare un owner o ritentare la mutazione alla cieca: si conserva la relazione intent/owner, si riconciliano evidenze autorevoli e si fallisce chiusi quando l'esito non e dimostrabile. La durabilita del registro mutativo oltre Session/InProc non e certificata: `CART-IDEMPOTENCY-PERSISTENCE-AUDIT-1A` resta CHIUSO E / DIFFERITO, distinto dal registry delle righe anonime.

#### Login merge e terminal states

`PersistentAnonymousCartLoginMergeService`, richiamato da `CartOwnershipService`, blocca il registry e unisce atomicamente `ksc2 + eventuale ksc1` corrente + carrello account dello stesso database/azienda. Deduplicazione e rivalidazione prezzi/promo/listino usano i servizi commerciali server-side esistenti. Completamento = `CONSUMED`, cookie eliminato; secondo login/replay non ripete le righe o quantita. Nessuna prenotazione stock, ordine o e-mail dipende dal merge. Logout non espone il carrello autenticato come anonimo. Stato terminale/expired o errore tecnico non autorizza riadozione del vecchio cookie.

#### Cleanup, privacy e release gate

`PersistentAnonymousCartCleanupService.RunBatch` e manutenzione esplicita per database configurato + CompanyId autorizzato: default 100, massimo 1000 candidati. Preflight InnoDB; registry lock prima delle righe anonime; recheck status/scadenza col clock DB. `ACTIVE` expired: sole righe con `COALESCE(LoginId,0)<=0` e owner esatto + registry eliminati atomicamente. `CONSUMED/REVOKED` expired: registry eliminato solo senza righe anonime residue. Anomalie/cross-company reuse restano conservate fail-closed; account rows mai eliminate. Conteggi solo dopo commit certo. Nessun endpoint pubblico o scheduler nel runtime.

Runner `Tools/Invoke-PersistentCartRegistryCleanup.ps1`: `ConfigPath`, `CompanyId`, `BatchSize`, `-Apply` espliciti. Il wrapper compila il lettore nativo condiviso e passa al processo interno soltanto percorso configurazione, azienda e limite; il processo legge la configurazione in memoria. Nessuna connessione in argv/stdin/log o file copiato; sezione protetta illeggibile e origine non autorizzata falliscono chiuse prima dell'accesso DB. Il runbook documenta loop bounded e scheduling futuro, non li attiva. `privacy.aspx` e footer descrivono il cookie tecnico senza banner/CMP nuovo; non garantiscono la conformita GDPR di tutto il sito.

**INTEGRATED / NOT YET PRODUCTION-CERTIFIED**: deployment, smoke reale, batch cleanup, scheduler e prima esecuzione verificata richiedono [PERSISTENT_ANONYMOUS_CART_DEPLOYMENT_RUNBOOK.md](PERSISTENT_ANONYMOUS_CART_DEPLOYMENT_RUNBOOK.md). La voce storica `STOREFRONT-CART-CONVERSION-UX-1A` e CHIUSA / A / INTEGRATED dalla PR #303; non e un task futuro. Merchant feed e abandoned-cart recovery restano ambiti separati, senza task successivo selezionato da questo checkpoint. Login autofill #295 e gia integrato: semantica standard browser, nessuna password persistita dal sito o autenticazione anonima nascosta.

## 22. Ordini, documenti ed e-mail same-database

### 22.1 Provenienza e numerazione

La struttura autorevole esiste gia: la procedura canonica `Carrello_Documento` risolve `UtentiId` e `AziendeId` da `vlogin` e persiste entrambi in `documenti` nella transazione che crea il documento e prenota l'inventario. `documenti.AziendeId` e quindi lo snapshot storico della provenienza, indipendente da successive variazioni della sessione; non e stata aggiunta una colonna o migration duplicata.

Il numero documento resta globale per il contatore/tipo/anno configurato. Il lock e il `MAX(NDocumento)` canonici non filtrano `AziendeId`, e l'indice univoco storico non partiziona per azienda: due storefront nello stesso database condividono correttamente una sequenza unica. La risoluzione applicativa del documento appena creato aggiunge invece l'azienda attesa, per impedire associazioni ambigue senza alterare il generatore.

### 22.2 Contesto e idempotenza

`OrderStorefrontContext` deriva il contesto dal resolver server-side gia usato dal carrello e lo verifica su `vlogin.id + AziendeID`, inclusi utente e listino persistiti. Il fingerprint checkout versione 3 comprende identita database non reversibile, azienda, login, utente, listino, tipo documento, opzioni e snapshot carrello. I token MachineKey di checkout e conferma includono database, azienda e login; HTTP 303 e confirmation GET restano il contratto PRG.

`OrderDurableIdempotencyService` verifica l'azienda dell'account in claim/retry e quella del documento in completion/replay. Stesso tenant e stesso payload restituiscono lo stesso documento; azienda differente o payload differente falliscono chiusi prima di nuova prenotazione, clear o e-mail. La tabella idempotenza non richiede schema change: il tenant del record pending e certificato dalla relazione persistente con `vlogin` e dal fingerprint; quello completed anche da `documenti.AziendeId`.

### 22.3 Accesso a documenti e ricevute

`ordine.aspx` ricostruisce la ricevuta soltanto con documento, utente e azienda coerenti. `documenti.aspx` e `documentidettaglio.aspx` validano il contesto autenticato e filtrano lista, dettaglio, azioni e customer-review opt-in con `UtentiId + AziendeId`. Un account o token di uno storefront non rende visibile il documento di un altro storefront nello stesso database.

### 22.4 E-mail ordine

Il ramo hardcoded `AziendaId = 2` non rappresentava una regola commerciale autorevole: duplicava soltanto il footer legacy e legava il codice condiviso a un cliente. E stato eliminato. La conferma riusa il renderer canonico e carica dall'azienda persistita nel documento ragione sociale, contatti facoltativi, logo e URL; il destinatario cliente deriva dal documento/account persistito, non dalla sessione volatile. From/envelope, Reply-To, BCC amministrativa e trasporto derivano dal profilo centrale della stessa azienda, non dalla vecchia email azienda.

L'invio avviene esclusivamente dopo il commit del documento e della riga idempotente. Replay, collisione, rollback e stock insufficiente non attraversano il punto di invio. Un rifiuto o errore di trasporto post-commit viene registrato soltanto con esito sanitizzato: il documento resta valido e un replay non lo duplica ne invia automaticamente una seconda e-mail. La prova tecnica usa soltanto `FakeEmailSink` e domini `.invalid`.

### 22.5 Copertura

L'harness sintetico same-database copre i 26 scenari richiesti e una prova concorrente A/B: provenienza, numerazione globale continua, listini/promo, inventario condiviso, cart clear isolato, replay/collisioni, lista/dettaglio/ricevuta, identita e-mail, singolo invio, rollback/stock/deadlock, failure e-mail post-commit e atomicita. Nessuna migration, DDL/DML cliente, ordine, e-mail, pagamento o gateway reale appartiene al test.


### 22.6 Eventi documentali, inventario e metriche HOME — contratto PO 2026-10-22

**Prevalente 2026-10-23 — HOME-COMMERCIAL-SIGNALS-CONSOLIDATION-1A:** #375 SOURCE INTEGRATED a `f98d9c7986b7c3efd66d31f79b27fb9123659bf1`; nuovo candidato soltanto sul task branch/PR DRAFT, sei file, nessun merge. Il PO attesta che le due vetrine condividono attivita/DB/P.IVA, autorizzando l'indice di gruppo dinamico, senza hardcode di aziende o diffusione di sessioni/prezzi/dati cliente. Le righe storiche sul fallback solo azienda e sulle JOIN legacy sono superate dai contratti seguenti.

**Scope fiscale CURRENT nel candidato:** `GetCurrentAziendaId()` risolve ancora il contesto server; `@commercialCompany` resta Int32. Nella medesima query `BuildHomeFiscalCompanyScopeSql` produce l'azienda corrente UNION peer con id positivo e identica P.IVA normalizzata in `aziende` dello stesso database; la PK individua una sola riga corrente e UNION evita il doppio contributo. Normalizzazione conservativa: soli spazi esterni e prefisso ASCII IT opzionale, 11 cifre ASCII non tutte zero, cifra di controllo valida; formato ASCII verificato anche sul peer prima del confronto, indipendentemente dalla collation. Valori vuoti/NULL, non validi, multi-identificatore/ambigui o formati esteri non supportati non espandono lo scope. Piu aziende con la stessa identita valida sono il gruppo richiesto. E un controllo formale italiano, non attestazione fiscale/VIES o supporto universale dei codici esteri. Algoritmo documentato nel [Masterplan](KEEPSTORE_MASTERPLAN_OPERATIVO.md#home-commercial-signals-consolidation-1a--2026-10-23). Non cambia la selezione host/azienda, non compare P.IVA nel risultato prodotto o DOM, nessuna cache o query fiscale per card. Le somme per ArticoliId/TCId raccolgono il gruppo PRIMA del GREATEST; articolo/variante/listino/prezzo/Vetrina/stock correnti sono filtrati dopo. Stati REV1, direzione, segno/impegno, periodo e credito escluso restano invariati.

**Offerte e legacy CURRENT nel candidato:** nessuna JOIN s/sy o SUM documentale con tipo documento 4/stato chiuso nel loader HOME, nemmeno per nuovi/in arrivo/recenti/offerte. QtaVenduta/VendutiAnno sono solo colonne compatibili 0; rimosso GetClosedOrderState senza chiamanti. I due vecchi pool privati citati da fixture storiche delegano all'indice corrente, senza usare alias eliminati; nessun loro chiamante runtime nel BindHome. GetDealOfferPool conserva OfferWhereClause, resolver/snapshot promozionale autorevole e filtro finale; SortAuthorizedDealRows ordina scadenze reali DisplayPromoDeadline crescenti (assenti dopo), visite DESC, ID DESC, TCId ASC a parita articolo. Il termine grezzo OfferteDataFine non decide la priorita; vendite non certificate non partecipano. Nessuna modifica a prezzi/IVA/listini/condizioni/minimi/multipli/disponibilita/renderer/CTA. Nessun nuovo caricamento illimitato: offerte con caricamento candidati preesistente senza LIMIT SQL, snapshot autorizzato poi limite finale; altri pool/numero chiamate invariati.

**Prove e limiti del consolidamento:** 62/62 controlli (41 SQL reali emessi, eseguiti solo su SQLite in memoria; 21 VB/contratti), stesso gruppo e isolamento negativo, prezzi/listini distinti, GREATEST/varianti/Vetrina/stati e offerte/renderer; precompile safe 4.8 PASS sulla sorgente finale. Struttura SQL non commerciale: due aggregati documentali per caricamento prima, zero dopo; non e un benchmark MySQL. Chrome #375 offline 4/4 riusato, non rieseguito; DOM/CSS/JS e renderer invariati. Fonte runtime corrente dai refs Git; nessuna certificazione MySQL/IIS/lookup/dati/tenant reali. F01 resta APERTO per vendite esatte, sola componente legacy HOME rimossa; CI NON CONFIGURATA e CONSEGNA SERVER SOSPESA.
**Storico #375 SOURCE INTEGRATED — indice di merchandising autorizzato dal PO, HOME-COMMERCIAL-MERCHANDISING-1A:** il candidato dalla base #374 `77a9e71ede510fbdf3908ee18a29b3ca56a9dd5a` implementa **I più scelti dai clienti** tramite `GREATEST(QTA_ORDINI,QTA_SCARICHI)`, non sommando le due famiglie. Non richiede il chiamante gestionale di IdRigaEvasa e non certifica vendite esatte. Somme separate per `ArticoliId,TCId`, poi articolo; una sola riga di prodotto/variante pubblicabile prima di LIMIT. Ordinamento score, attivita recente, ID/TCId; nessun fallback di visite o catalogo, punteggio/numero di vendite pubblico o moltiplicatore commerciale. L'eventuale duplicazione nella stessa famiglia non viene risolta dal massimo; ordini e scarichi indipendenti possono essere sottostimati. F01 relativo al calcolo esatto e agli aggregati legacy delle offerte resta APERTO/MEDIUM.

**Fonti/campi reali, non denominazioni dei documenti:** DDL versionato `tipodocumenti.MovimentiTipoId -> movimentitipo.id/Descrizione`, `Segno`, `ImpegnaQnt`, `GestioneStato` (default 0), `documenti.AziendeId/StatiId/DataDocumento`, `documentistati.Abilitato/Descrizione1`, `documentirighe.ArticoliId/TCid/Qnt/TipoRiga` e flag `tipodocumenticontabili.NotaCreditoClienti/NotaCreditoFornitori`. Il lookup della direzione viene normalizzato a **USCITA** (non il nome del documento); `ImpegnaQnt=1` alimenta ordini, `Segno<0` gli scarichi. REV1: LEFT JOIN dello stato; con `COALESCE(GestioneStato,0)=0` lo stato puo mancare (StatiId 0/NULL/non associato), altrimenti deve essere presente. Uno stato presente deve sempre essere abilitato e con descrizione non iniziante per `annull`, anche sui tipi senza gestione stati; note credito escluse per anti-join sui flag contabili, non sottratte. Solo righe articolo/quantita positive e date nei 12 mesi mobili, parametri DATE da oggi meno 12 mesi a domani escluso. Direzioni non riconosciute, stati mancanti sui tipi che li richiedono, stati certamente disabilitati/annullati e date NULL/future non qualificano il ranking; nessuna whitelist di TipoDocumentiId. La corrispondenza dei lookup e degli stati operativi richiede ancora attestazione distinta, non viene dedotta dal DDL. Nessun accesso DB operativo effettuato.

**Scope storico #375 (superato dal consolidamento):** solo azienda corrente autorevole >0; nessun nuovo resolver o condivisione commerciale 1/2 senza attestazione fiscale, per fallback esplicitamente autorizzato dal PO. La subquery aggregata non fa join a righe di listino o varianti di visualizzazione; queste sono selezionate dopo l'indice, mantenendo il contesto prezzo/listino/IVA/promo corrente. `ROW_NUMBER` richiede MySQL 8 e sceglie una variante pubblicabile per articolo prima del limite anche nei pool dei segnali; versione e vista operative restano non attestate. Nessuna cache condivisa nuova.

**Novità e arrivi CURRENT nel candidato:** riuso In Evidenza, due segnali: anagrafica creata negli ultimi 90 giorni, data valida e stock ordinario (`Novità`); `InOrdine>0` (`In arrivo`). La priorita incoming esclude la stessa riga dal pool nuovo; selezione alternata e deduplicata per articolo, business e display, sezioni vuote omesse. Non viene dichiarato `Appena arrivati`: configurazione INGRESSO/CARICO non prova da sola un movimento fisico completato. Vetrina=1 e normali gate prezzo/listino/abilitazione restano necessari, senza effetto sul catalogo/PDP. Solo il pool incoming ammette stock zero; la card non disponibile secondo l'helper corrente viene resa informativa senza azioni o Quick View acquistabile, conservando immagine/prezzo/disponibilita e PDP. Renderer positivo invariato salvo il badge testuale; nessuna modifica alle regole carrello, checkout o disponibilita.

**Verifica source/offline:** 41 prove mirate su metodi VB reali e SQL emesso eseguito su fixture SQLite in memoria, quattro Chrome offline a 390/1365 Tech/Food e precompile safe 4.8 PASS. Queste prove non sono MySQL/IIS/tenant live, misura prestazionale o certificazione fiscale. [Manifest, design, evidenze e rollback](KEEPSTORE_MASTERPLAN_OPERATIVO.md#home-commercial-merchandising-1a--2026-10-22). #375 integrata solo nel sorgente; nessun deploy, CI NON CONFIGURATA e CONSEGNA SERVER SOSPESA. Le regole seguenti conservano il contratto delle **vendite esatte**, distinto dall'indice approvato sopra.

**Decisione funzionale PO, autorevole:** KeepStore configura i tipi documento per impegnare, scaricare/caricare giacenza o indicare merce in arrivo. La semplice esistenza di righe in `documentirighe` NON equivale a una vendita. Un ordine cliente puo prenotare merce; un documento successivo emesso dal gestionale (fattura o altro tipo configurato, anche denominato preventivo) puo provocare la movimentazione effettiva. **Ordine e documento derivato non vanno sommati due volte per la stessa quantita venduta.** Il nome del documento non prova da solo il movimento, la chiusura commerciale o il pagamento.

**CURRENT accertato dai sorgenti versionati, NON dal DB live:** nella migration `Database Taikun/Migrations/20260911_ORDER_INVENTORY_ATOMIC_RESERVATION_1A_forward.sql`, `Carrello_Documento` richiede `tipodocumenti.Web=1` e `ImpegnaQnt=1`, aggrega il carrello per `ArticoliId,TCId` e incrementa `articoli_giacenze.Impegnata` con `MagazziniId=1`, senza con questo dimostrare uno scarico di `Giacenza`. Inserisce il documento con `AziendeId` e `TipoDocumentiId` e righe con `ArticoliId,TCId,Qnt,MagazziniID`, `movimento=0`, `movimentato=0`, `QntEvadibile=Qnt`, `QntEvasa=0` al momento della creazione. `documenti.aspx.vb/CanShowPayNow` controlla `tipodocumenti.ImpegnaQnt` per qualificare un ordine Web; pagamento e stato documentale sono campi distinti. Il codice precedente al consolidamento di `Default.aspx.vb/TryLoadProducts` aggregava `SUM(dr.Qnt)` di `TipoDocumentiId=4` e stato chiuso soltanto per `ArticoliId`, senza scope azienda/TCId/magazzino e senza deduplica fra documenti derivati. Il filtro listino esterno non circoscrive queste somme. **Finding `HOME-SALES-METRIC-SCOPE-F01` APERTO/MEDIUM**: non e una prova che i dati operativi siano gia contaminati.

**Semantiche TARGET DISTINTE, da realizzare soltanto dopo prova delle configurazioni:**
- **Più venduti**: quantita effettivamente venduta con criterio documentale verificato, per azienda autorizzata, `ArticoliId`, variante canonica `TCId`, eventuale magazzino e periodo. Fatture/evasioni parziali, resi, storni e documenti collegati all'ordine originale devono contare la stessa unita di merce al massimo una volta nell'evento commerciale pertinente. Non inferire vendite da sole visite, prenotazioni, fatture nominali o scarichi non commerciali.
- **Più richiesti / ordinati**: domanda degli ordini idonei/impegnati, distinta dalla vendita effettiva e al netto degli annullamenti secondo regole da approvare.
- **Appena arrivati**: carico fisico in magazzino attestato da evento idoneo e data valida, distinto da un semplice nuovo articolo. **In arrivo**: merce ordinata/attesa (es. campo `InOrdine` gia usato per il display disponibilita), non ancora ricevuta; l'equivalenza fra dato aggregato e documento di acquisto resta da verificare.
- **Novita del catalogo**: data d'inserimento prodotto, non movimento fisico. Le card automatiche HOME continuano inoltre a richiedere `Vetrina Web=1` e gli ordinari gate di pubblicabilita/prezzo/listino/IVA/promo/stock.

**Non verificato / blocco 95%-GATE:** denominazione e segno effettivi degli altri flag/configurazioni di `tipodocumenti` o `documenti`; applicazione reale delle migration; chiavi/FK e cardinalita di `vdocumenti`, `vdocumentirighe`, `vsuperarticoli` e delle tabelle; catena ordine→documento derivato e gestione di evasione parziale; interpretazione di `movimento`, `movimentato`, `QntEvasa`, `QntEvadibile`; casi `TCId` NULL/0/-1; aziende con DB condiviso, magazzini, resi/storni, pagamenti e backdating. Non supporre che `TipoDocumentiId=4`, `StatiId=3`, `movimentato=1` o uno scarico qualsiasi dimostrino automaticamente una vendita.

**Gate residuo per vendite esatte e futuri accessi operativi:** attestazione **SCHEMA/METADATA-ONLY**, con specifica autorizzazione PO e operatore idoneo, su identita/versione DB, colonne/tipi/chiavi/indici/viste, flag dei tipi documento e lineage/quantita evasa. Solo risultati sanitizzati senza dati personali, credenziali, stringhe di connessione, righe d'ordine, dump o backup. Il nuovo mandato autorizza il solo SQL dell'indice prudente e dei segnali descritto sopra; non autorizza letture del DB operativo, una deduplica esatta delle vendite o un carico fisico inventato. Quei contratti richiederanno le prove relazionali pertinenti prima della loro implementazione. **CONSEGNA SERVER SOSPESA.**

## 23. Trasporto e-mail tenant-scoped multi-provider

### 23.1 Schema e transizione corrente

`aziende` contiene ancora i campi legacy `Smtp`, `User_smtp`, `Password_smtp` ed `email` per compatibilita fisica: i sender web non leggono piu i campi SMTP, mentre `email` puo restare informazione pubblica/branding facoltativo, mai routing o gate di consegna. Il 20 settembre 2026 la migration autorizzata ha creato e verificato `aziende_email_transport` nel database locale `taikun`; il 21 settembre 2026 i due profili `TRANSACTIONAL` locali sono stati verificati tramite TLS/AUTH/QUIT e attivati con codice sanitizzato `EMAIL_CONNECTION_VERIFIED`. Successivamente il profilo web TRANSACTIONAL di Taikun production e stato provisionato sul server IIS e i flussi dichiarati nel checkpoint del cutover hanno superato lo smoke reale A. La credenziale usa DPAPI `LocalMachine` fuori dal database, webroot e repository; il file DPAPI locale non e trasferibile. Questo stato non certifica altri tenant/database. `Page.master` non copia host, username o password SMTP in Session e nessun sender usa fallback ai campi legacy.

`System.Net.Mail.SmtpClient.EnableSsl` copre STARTTLS ma non SMTPS/TLS implicito e non offre il contratto OAuth2 richiesto. Il runtime corrente non deve dedurre provider o sicurezza dal dominio e-mail o dalla porta e non deve usare `Auto`/`StartTlsWhenAvailable`, downgrade plaintext, callback certificato permissive o fallback cross-tenant.

### 23.2 Contratto runtime implementato

`TenantEmailTransportProfile` appartiene alla tripla `(DatabaseIdentity, AziendeId, Purpose)`. Il resolver legge soltanto la tabella del database configurato e restituisce stati espliciti `SchemaUnavailable`, `NotConfigured`, `Disabled`, `Ambiguous`, `CredentialMissing`, `NotOperational`, `Ready` o `TechnicalError`; duplicati, valori incoerenti, riferimento credenziale non risolto e modalita non supportate falliscono chiusi. Nessuno stato `TechnicalError` viene memorizzato come assenza di configurazione. `TRANSACTIONAL` e `MARKETING` sono separati e nessun provider viene dedotto dal dominio o dalla porta.

`TenantEmailDeliveryService` e l'unico facade dei chiamanti: riceve tenant autorevole, classificazione, correlation ID, destinatari multipli, CC/BCC, Reply-To, oggetto, HTML/plain text e allegati; costruisce MimeKit e delega una sola volta a `IEmailTransport` con `Purpose=TRANSACTIONAL`. Non possiede impostazioni provider, non legge Session SMTP e non implementa retry o fallback. Il trasporto impone From/envelope dal profilo tenant; un Reply-To per messaggio validato e consentito per i contatti, altrimenti vale quello del profilo.

La migration `20260920_MULTIPROVIDER_TENANT_EMAIL_TRANSPORT_1A v2` crea una sola `aziende_email_transport` per database, senza righe, credenziali o DML tenant. Il default e `Enabled=0`; il rollback e vietato se esiste anche un solo profilo. Provider, scopo, sicurezza, autenticazione e stato sono `varchar` case-sensitive governati da whitelist. Il resolver di invio accetta soltanto profili enabled e `VERIFIED` della stessa azienda e dello stesso scopo. Il resolver amministrativo separato puo caricare per la sola verifica un profilo completo `NOT_VERIFIED` o `VERIFIED` anche disabilitato, ma rifiuta riferimenti non `dpapi-v1`, scope incoerenti e stati revocati/scaduti/falliti. Assenza o conflitto non attivano fallback legacy o plaintext.

#### Copia amministrativa centrale - TENANT-EMAIL-ADMINISTRATIVE-COPY-1A

Il facade decide dalla classificazione normalizzata il flag interno `EmailTransportRequest.AdministrativeCopyFromProfileReplyTo`, vero soltanto per `ACCOUNT_REGISTRATION`, `ACCOUNT_PROFILE_UPDATED` e `ORDER_CONFIRMATION`. Dopo l'unica risoluzione del profilo `TRANSACTIONAL`, il trasporto aggiunge `profile.ReplyToAddress` in BCC al medesimo messaggio, solo se valorizzato e non gia presente in To/Cc/Bcc (confronto `OrdinalIgnoreCase`, anche per mailbox nei gruppi). Nessuna query aggiuntiva, nuovo campo DB, secondo messaggio o retry. Reply-To vuoto rimane opzionale e non blocca la mail cliente.

`ReplyToAddress` conserva anche la funzione di Reply-To: un override per messaggio validato resta rispettato, senza cambiare la fonte della BCC amministrativa. Registrazione/profilo non aggiungono piu la BCC dalla Session; ordine rimuove soltanto BCC/Reply-To legacy, usa il profilo dell'azienda persistita e mantiene invio post-commit, template e logica commerciale. BCC esplicite degli altri chiamanti restano valide.

`PASSWORD_RESET`, `CONTACT_REQUEST`, `DOCUMENT_DELIVERY`, `ADMINISTRATIVE_NOTIFICATION` e classificazioni non previste non ricevono auto-BCC. Il chiamante reset ha solo il cliente in TO; Reply-To normale del profilo consentito, token/link solo nel messaggio cliente, motore token/password integralmente invariato. Harness SMTP fake e regressioni provano il contratto e l'isolamento A/B nello stesso database e in database diversi; non certificano consegna SMTP reale o produzione. Separare in futuro indirizzo Reply-To e copia amministrativa richiede un task DB/config dedicato, non implementato qui.

#### Cutover web - TENANT-EMAIL-WEB-RUNTIME-CUTOVER-1A (CHIUSO A - smoke Taikun production)

`aziende_email_transport` governa SMTP/provider, credenziale, From, Envelope-From, Reply-To, BCC amministrativa e casella operativa dei contatti. `aziende.email` / `Session("AziendaEmail")` possono restare solo UI/branding facoltativo, senza bloccare o instradare invii. Ordine/preventivo/coupon conserva identity/account, documento scoped, tenant persistito, cliente e CompanyName obbligatori; SupportEmail non e un gate e, se vuoto, il renderer omette l'informazione e il fallback non genera un `mailto:` vuoto. Diagnostica sanitizzata distingue identity/account, documento mancante, tenant mismatch, recipient, brand, build/template e trasporto; invio post-commit/no replay/no retry invariati.

Reset rimuove soltanto il requisito email azienda: account deterministico, token/hash, scadenza 30 minuti, monouso/revoke, anti-enumeration, TryValidateToken/CompleteReset, password e PRG invariati. Registrazione/profilo gia usano la vecchia email soltanto come branding facoltativo: nessuna modifica ai caller necessaria; TO cliente, Reply-To/BCC profilo. Reset mantiene solo TO cliente, nessuna BCC.

Contatti moderno e legacy passano solo Reply-To cliente, non TO da Session. Il facade permette TO assente soltanto per `CONTACT_REQUEST` e deriva il flag interno `PrimaryRecipientFromProfileReplyTo`; il trasporto usa `profile.ReplyToAddress` dello stesso unico profilo risolto. Deduplica case-insensitive rispetto a Cc/Bcc e Reply-To cliente preservato; nessuna auto-BCC. Se manca la casella del profilo, `PROFILE_REPLY_TO_REQUIRED` precede lettura credenziale e SMTP; TO esplicito invalido non viene sostituito e gli altri messaggi senza TO restano invalidi. Profilo mancante/disabled/non verificato/credenziale mancante falliscono chiusi, senza fallback legacy.

I test tecnici sintetici/fake restano distinti dalla prova operativa. PR #319 e CHIUSA / A / INTEGRATED con fast-forward allo SHA `07ef3d61ca35f7be49b4a21aa7139621cc341861`. Il Product Owner ha verificato sul server production Taikun quattro flussi con `EMAIL_SENT` e consegna reale: `CONTACT_REQUEST`, `PASSWORD_RESET`, `ACCOUNT_REGISTRATION` e `ORDER_CONFIRMATION`; la copia amministrativa/BCC e stata verificata dove prevista. La causa iniziale `CREDENTIAL_FILE_MISSING` (`credential-load`) e stata risolta tramite provisioning DPAPI `LocalMachine` sul server IIS. Evidenza e scope sono limitati a Taikun production e ai flussi web TRANSACTIONAL elencati; non certificano altri tenant. PR #318 e stata chiusa senza merge come superseded; Masterplan aggiornato nel closeout documentale. `documenti.aspx.vb` / `coupon_utente.aspx.vb` restano queue-only su `inviadocumenti`: consumer esterno **NON CERTIFICATO DAL RUNTIME WEB**. `EXTERNAL-DOCUMENT-EMAIL-TRANSPORT-AUDIT-1A`: **NON AVVIATO**.

### 23.3 Trasporto e OAuth2

MailKit `4.18.0` e MimeKit `4.18.0` sono dipendenze runtime fissate. Il repository contiene manifest, SHA-256, licenze, third-party notices e uno script deterministico che scarica esclusivamente pacchetti versionati dal feed ufficiale NuGet, verifica i pacchetti e ripristina le DLL `Bin` richieste senza dipendere da cache personali. Le dipendenze transitive sono fissate e il restore da directory vuota deve precedere la precompile .NET Framework 4.8.

`MailKitEmailTransport` mappa `STARTTLS` esclusivamente a `SecureSocketOptions.StartTls` e TLS implicito a `SslOnConnect`; non usa `Auto`, plaintext o callback certificato permissive. Ogni sessione valida certificato e hostname, applica timeout, effettua al massimo un invio senza retry automatico e tenta `QUIT` nel `Finally`. La verifica configurazione non esegue `MAIL FROM`, `RCPT TO` o `DATA`. Telemetria ed errori sono codici sanitizzati senza host, username, secret reference, destinatari o dati messaggio.

OAuth2 Google e Microsoft e `NON OPERATIVO`: un enum o `SaslMechanismOAuth2` non sostituiscono client registration, consenso, acquisizione/rinnovo token, secret store e revoca. Questi confini appartengono a `SMTP-OAUTH-CONNECTORS-1A`; la rimozione di `Password_smtp` e la rotazione senza downtime appartengono a `SMTP-SECRET-EXTERNALIZATION-ROTATION-1A`.

### 23.4 Secret store e provisioning amministrativo

`EmailCredentialStore` accetta esclusivamente riferimenti `dpapi-v1` legati a identita database, azienda e scopo. I file sono fuori dal webroot in `C:\ProgramData\KeepStore\EmailCredentials`, cifrati DPAPI `LocalMachine` con entropia legata al riferimento, scritti atomicamente e mai restituiti al chiamante. Password e token non entrano in Session, ViewState, HTML, cookie, query string o log.

Il round-trip DPAPI sintetico, lo scope e la logica applicativa sono coperti dai test non privilegiati. Il provisioning canonico e il solo tool amministrativo `Tools/Set-EmailTransportCredential.ps1`: deriva l'identita database dalla connection string applicativa senza stamparla, legge e conferma la credenziale con input mascherato, crea ACL protette limitate a Administrators, SYSTEM e identita effettiva dell'Application Pool, cifra con DPAPI `LocalMachine` e sostituisce il file atomicamente. Restituisce soltanto il riferimento opaco e non scrive il database. Non accetta password o identita database come argomenti, non crea siti, endpoint o listener, non ricicla IIS e non modifica la configurazione IIS. Il vecchio harness UAC con sonda temporanea e escluso. I file credenziale locali operativi restano fuori webroot/repository e non sono trasferibili alla produzione.

Il runner canonico di verifica e `Tools/Verify-EmailTransportConnection.ps1`. Richiede esecuzione amministrativa locale e accetta soltanto `AziendaId`, `Purpose`, `ApplicationRoot`, `ConnectionStringName` e `CredentialRoot`; connection string e database identity sono ricavati dal `web.config`, mentre correlation ID e generato internamente. Il Web Site non espone un assembly applicativo stabile: per evitare copie del runtime, il runner compila in una directory temporanea i sorgenti canonici `TenantEmailTransportContracts.vb`, `TenantEmailTransportProfileResolver.vb`, `EmailCredentialStore.vb` e `MailKitEmailTransport.vb` insieme al solo host console, usando la toolchain .NET Framework 4.8 e le DLL verificate dal manifest. Nessun binario temporaneo viene committato o conservato.

Il runner non accetta password, host, username, riferimento DPAPI o database identity; non espone `.aspx`, `.ashx`, API, route, callback o listener e non modifica DB o IIS. L'output contiene soltanto stato, profile state, failure kind, fase, codice, modalita auth/TLS, timestamp UTC e correlation ID. Codici di uscita: `0` successo; `10` configurazione non valida; `20` profilo non disponibile; `21` credenziale mancante/non valida; `30` TLS/certificato/hostname; `31` autenticazione; `32` timeout; `33` DNS/TCP/trasporto; `40` errore interno sanitizzato.

### 23.5 Mittente, verifica e onboarding

Envelope sender e header From devono essere autorizzati dal provider e sono sempre sovrascritti dal profilo autorevole. Reply-To usa il valore per messaggio validato quando il flusso lo richiede, altrimenti il fallback configurato nel profilo tenant. Il pannello Enzo usa preset soltanto propositivi e conserva unicamente il riferimento opaco restituito dal secret service. `VerifyConnection` usa esclusivamente il resolver amministrativo, copre DNS, TCP, TLS obbligatorio, certificato/hostname e AUTH, quindi invia `QUIT` senza `MAIL FROM`, `RCPT TO` o `DATA`; non abilita il profilo e non aggiorna il database. Il percorso `Deliver` usa esclusivamente il resolver operativo e non puo utilizzare quello amministrativo. Branding e URL derivano dall'azienda proprietaria dell'evento. Log e stato verifica contengono soltanto codici sanitizzati, mai destinatari, dati ordine, username, host sensibili, password o token. Contratto campi, validazioni, transizione e checklist sono in `docs/MULTIPROVIDER_TENANT_EMAIL_CONFIG_ENZO.md`; SPF, DKIM e DMARC restano requisiti di onboarding/deploy.

La procedura operativa resta manuale e separata per profilo: rotazione provider; provisioning DPAPI sulla stessa macchina del runtime; transazione che aggiorna soltanto il riferimento mantenendo il profilo disabilitato e `NOT_VERIFIED`; runner TLS/AUTH/QUIT; registrazione manuale di timestamp/codice; attivazione solo su successo; smoke tenant-scoped. Taikun production ha completato il provisioning server-side e lo smoke dei flussi web TRANSACTIONAL riportati nella sezione cutover; questa prova non si estende ad altri tenant, che richiedono provisioning e verifica separati. Il documento Enzo resta una bozza tecnica e la procedura manuale server-side resta il percorso operativo finche il pannello gestionale non sara implementato. I file DPAPI locali e i riferimenti reali non possono essere copiati tra macchine.

### 23.6 Chiamanti e confine esterno

Sono migrati al facade centrale: conferma ordine/BCC amministrativa, registrazione, aggiornamento profilo, reset password tokenizzato, contatto moderno e contatto legacy. Ordine deriva l'azienda dal documento persistito e invia solo dopo commit; errore e-mail non annulla o duplica l'ordine. Registrazione/profilo non inseriscono password nel messaggio. Reset conserva token monouso, scadenza e risposta anti-enumerazione. I contatti restituiscono conferma soltanto su successo. Non esistono sender web distinti per verifica indirizzo, promemoria username o variazione stato ordine nel repository auditato.

`documenti.aspx.vb` e `coupon_utente.aspx.vb` inseriscono richieste in `INVIADOCUMENTI`; il consumer che genera/invia i documenti e esterno al repository. Le pagine restano queue-only, senza dipendenza SMTP, e il rischio di idempotenza appartiene al consumer esterno. Nessun allegato viene simulato come migrato.

Lo smoke reale dei flussi web TRANSACTIONAL di Taikun production e registrato nella sezione cutover; non implica che tutti i profili o tenant siano provisionati. Nessun fallback usa le colonne legacy. Il documento Enzo resta una bozza tecnica. `INVIADOCUMENTI` resta un confine esterno affidato al consumer non presente nel repository e non e certificato dal runtime web; la consegna tramite quel consumer non e stata verificata. La procedura manuale server-side resta valida finche il pannello gestionale non sara implementato. Provisioning/verifica per altri tenant, rotazione credenziali e pannello gestionale sono attivita distinte; OAuth2 resta non operativo. `DATABASE-DUMP-REPOSITORY-HYGIENE-1A` resta separato `NON AVVIATO`.
