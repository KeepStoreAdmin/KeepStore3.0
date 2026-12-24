# SITE-TENANT-ACCENT-PER-SITE-1A — il colore del negozio sta sul server, non nei file che si pubblicano

Il colore di accento si scrive in `appSettings.config` (vive solo sul server, accanto al `web.config`), nella voce `KeepStore.Theme.AccentColor`: `#` e sei cifre. Voce assente, vuota o sbagliata: valgono i colori di `tenant-accent.css` (azienda 1 rosso, azienda 2 arancio), come prima. Per un sito con piu aziende la voce `KeepStore.Theme.AccentColor.<numero azienda>` vale solo per quella e prevale. `tenant-accent.css` non si modifica piu a mano.

## Pubblicazione, in quest'ordine

1. **Solo sui negozi con un colore proprio**: pittureshabby `#6B3A5E`, NDA Food `#8C6A2E`. Sul server, in PowerShell come Amministratore, cambiando cartella e colore nelle prime due righe e incollando tutto il blocco insieme. Fa prima una copia dei due file sul Desktop e si ferma da solo al primo errore: si va avanti solo se scrive `FATTO`.

```powershell
& {
    $cartella = 'C:\percorso\del\negozio'
    $colore = '#6B3A5E'
    $ErrorActionPreference = 'Stop'
    $file = Join-Path $cartella 'appSettings.config'
    $foglio = Join-Path $cartella 'Public\assets\keepstore\css\tenant-accent.css'
    $copie = Join-Path $env:USERPROFILE ('Desktop\copia-colore-' + (Split-Path $cartella -Leaf) + '-' + (Get-Date -Format yyyyMMdd-HHmmss))
    if ($colore -notmatch '\A#[0-9A-Fa-f]{6}\z') { throw 'Colore non valido: serve # e sei cifre' }
    New-Item -ItemType Directory -Path $copie -ErrorAction Stop | Out-Null
    Copy-Item -LiteralPath $file, $foglio -Destination $copie -ErrorAction Stop
    $xml = New-Object Xml.XmlDocument
    $xml.PreserveWhitespace = $true
    $xml.Load($file)
    $voce = $xml.SelectSingleNode("/appSettings/add[@key='KeepStore.Theme.AccentColor']")
    if (-not $voce) { $voce = $xml.CreateElement('add'); $voce.SetAttribute('key', 'KeepStore.Theme.AccentColor'); [void]$xml.DocumentElement.AppendChild($voce) }
    $voce.SetAttribute('value', $colore)
    $xml.Save($file)
    $prova = New-Object Xml.XmlDocument
    $prova.Load($file)
    'FATTO: ' + $prova.SelectSingleNode("/appSettings/add[@key='KeepStore.Theme.AccentColor']").GetAttribute('value') + ' in ' + $file
    'Copie in: ' + $copie
}
```

2. **Su ogni negozio** si copiano i file: prima `App_Code/KeepStoreTenantAccent.vb`, poi `Page.master` e `vetrina_interna.aspx`, per ultimo `Public/assets/keepstore/css/tenant-accent.css`. Se `Page.master` arriva prima della classe, il sito da errore finche la classe non c'e.
3. Riciclo del pool del sito e controllo del colore dei pulsanti in HOME.

Tornare indietro: i due file della copia e le pagine precedenti. taikun e webaffare non hanno bisogno della voce.

## Decisione

- Scelto `appSettings.config`: c'e gia su tutti i negozi e contiene gia il tema. Scartati: colonna nel database (`aziende.css` esiste ma e condivisa col gestionale, si carica prima del foglio e manca nella vetrina interna) e un secondo foglio solo sul server.
- Nella pagina arriva solo un valore controllato; azienda ignota o errore = colori del foglio.
- Limiti: provato con la classe vera e i fogli veri in un browser, non su IIS ne sul sito LAB (occupato). Un colore medio (per esempio `#888888`) e accettato, ma il testo bianco sopra si legge meno.
