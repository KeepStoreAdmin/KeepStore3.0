# Decisione HOME-BANNER-TARGET-1A (livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

## Fatti verificati da CODE
- **Normalizzatore:** misura .NET a una riga (8/12).
  - `java&#9;script:alert(1)`: `HtmlDecode` produce `java<TAB>script:`. Non comincia con `javascript:` e non è assoluto per .NET, quindi esce invariato. `HtmlEncode` lascia il tab e il browser lo toglie: si ottiene `javascript:` al clic.
  - `http:outside.example/x`: non assoluto per .NET, esce invariato. Su una pagina https il browser va su `outside.example`.
  - `data:`, `vbscript:` e `//host` hanno host vuoto o estraneo: vanno già al catalogo.
- **Dati del LAB** (UUID attestato): 8+8 banner, tutti `_parent` e tutti col proprio dominio.
- **Gestionale:** `frmBannerV2.vb` righe 137-139.

## Punti
- **BLOCCANTE 1, XSS e redirect già presenti: ACCOLTO.**
  - Controllo finale su ogni risultato di `NormalizeProjectLink` (non sul valore di ripiego). Si usa il ripiego se il link ha un carattere minore di 0x20 o 0x7F, se comincia con `//`, oppure se ha `:` prima del primo `/`, `?` o `#`.
  - Così si chiude anche il caso `https://proprio.host//altro.example`, dove `PathAndQuery` comincia con `//`.
  - Protegge anche i banner laterali, i marchi e la slide promossa: allargamento motivato del manifest, stessa pagina.
  - La regola sta in una classe pura `App_Code/StorefrontBannerLinkPolicy.vb`, provabile con un collaudo VB.
- **BLOCCANTE 2, doppia normalizzazione: ACCOLTO.**
  - Il link si calcola una volta nei produttori; il markup usa `SafeText(Eval("LinkUrl"))` senza `ResolveLink`.
  - Il pulsante legge la colonna `CtaText`, calcolata nel produttore.
- **BLOCCANTE 3, colonne: ACCOLTO.**
  - `LinkMode` e `CtaText` entrano in `HeroSlidesFallback`.
  - `PrepareHeroRows` legge `Target` solo se la colonna esiste.
  - `ConvertSideRowsToHeroRows` imposta il modo `internal`.
- **Modo del link:** `Target` con Trim e confronto senza maiuscole e minuscole.
  - `_self` vale `none`, anche se c'è un link.
  - `_blank` con un link valido vale `external`:
    - verso un dominio esterno: solo `http`/`https` assoluto con `://` esplicito, senza credenziali, con host, senza caratteri di controllo; si usa `AbsoluteUri`;
    - verso il proprio dominio: percorso del sito, in una nuova scheda.
  - `_blank` con link vuoto vale `internal` (opzionale di Opus).
  - Il resto, compresi NULL e `_parent`, vale `internal`, come oggi.
- **rel:** `noopener`. Basta per la sicurezza e conserva la provenienza per le campagne dei partner. Non è una decisione commerciale: il PO può chiedere `noreferrer`.
- **http e https entrambi ammessi:** un link scritto dal personale nel gestionale.
- **Accessibilità (CONSIGLIATO 1): ACCOLTO.**
  - Immagine: `aria-label` = didascalia più «(si apre in una nuova scheda)».
  - Pulsante: `span.visually-hidden` con lo stesso testo.
  - «No Link»: `<div class="ks-home-hero-media">` senza `aria-label` e senza pulsante.
- **Testo del pulsante (CONSIGLIATO 2): ACCOLTO.** Per un esterno assoluto è sempre «Scopri di più»; per gli altri vale `HomeHeroCtaText` del percorso finale.
- **Frammento `#` perso e deduplicazione per immagine: RIMANDATI.** Sono già presenti e marginali; nessun effetto sui dati.
- **Altre pagine con un controllo `javascript:` simile** (`articolo.aspx.vb:2543`, `ProductCard.ascx.vb:435`, `main.aspx.vb:135`): nuova riga LINK-SANITIZE-SITE-1A nel registro.

## Manifest
- Codice: `Default.aspx.vb`, `Default.aspx`, nuovo `App_Code/StorefrontBannerLinkPolicy.vb`.
- Test:
  - nuovi `Tools/Test-HomeBannerTarget.ps1` e `Tools/StorefrontBannerLinkPolicyHarness.vb`;
  - aggiornati `Test-HomeRedesign2A` e `Test-HomeHeroRotation`.
- Documenti.

## Oracolo
- **Collaudo VB sulla classe reale.** `ResolveMode` con le varianti di `Target`. `IsSafeLink` con i casi ostili:
  - tab e controlli, `java\tscript:`, `http:outside`, `//`, `/\t/`, `x:y`;
  - casi buoni: `articoli.aspx?q=a:b`, `/articolo.aspx?id=1`.

  `TryExternal` con https, http, credenziali, `http:x` senza `//`, `ftp:`, `javascript:`, controlli.
- **Sul LAB, banner di prova sull'azienda 1**, controllati nel DOM:
  - `_self` senza `<a>`;
  - `_blank` esterno con `target`, `rel` e «Scopri di più»;
  - `_blank` verso il proprio dominio;
  - `_blank` vuoto trattato come interno;
  - `_parent` invariato;
  - ostili che vanno al catalogo.

  Poi si cancellano i dati di prova.
- **Mutanti** di comportamento sulla classe: tolto il controllo dei caratteri di controllo; tolto il controllo dei due punti; `://` non richiesto; `_self` ignorato; `_blank` con le maiuscole non riconosciuto. Più mutanti di sorgente: `ResolveLink` di nuovo nel markup; il pulsante anche con `none`.

## Successo e limiti
Successo: il banner fa quello che dice il gestionale, e nessun link del banner porta a `javascript:` o fuori dal sito senza la scelta «Link Esterno».
Limiti: la resa grafica dei banner «No Link» è provata sul LAB solo con i dati di prova.

## Esito
- Tutti i casi dell'oracolo verdi, sul collaudo VB e sul LAB.
- Mutante «`://` non richiesto» sostituito da «barra rovesciata accettata»: Uri di .NET 4.x rifiuta già `http:host` e `http:/host` (misura dell'08/12), quindi il primo non è osservabile.
- `mailto:` e `tel:` in un banner vanno ora al catalogo (due punti prima di `/`).
