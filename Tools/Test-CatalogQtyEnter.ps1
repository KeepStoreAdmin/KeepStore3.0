[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (1280 px, Invio vero con CDP).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$Page = 'articoli.aspx?st=11&disponibile=1'
)

# CATALOG-QTY-ENTER-1A - catalogo, tasto Invio nella quantita, sulla spunta della scheda e su "Solo disponibili" (06/12/2026).
# Prima (LAB, stable e0f14581): Invio in quei campi faceva l'invio implicito del modulo unico con il primo pulsante, la ricerca
# dell'intestazione (btnSearch); ks-page-flags.js con la ricerca vuota portava alla pagina del solo reparto: filtri, spunte e
# quantita persi, carrello invariato. Ora un solo ascoltatore keydown su #ksCatalogPage consuma Invio su quei campi (anche
# ripetuto e con i modificatori; esce solo durante la composizione); la quantita si normalizza come al blur. Invio non aggiunge
# al carrello: si aggiunge con "Aggiungi selezionati". Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
function Read-Repo([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $repoRoot $relativePath)) -replace "`r`n", "`n") }
$script:failures = 0
function Check([bool]$condition, [string]$code) {
    if ($condition) { Write-Output ('PASS ' + $code) } else { Write-Output ('FAIL ' + $code); $script:failures++ }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    $out = $text.Replace($old, $new)
    if ($out -eq $text) { throw ('MUTATION_NOT_APPLIED=' + $code) }
    return $out
}
function Get-Block([string]$text, [string]$header, [string]$end) {
    $i = $text.IndexOf($header)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i)
}

$version = '20261224-catalog-filters-live-1a'   # CATALOG-FILTERS-LIVE-1A: versione successiva a 20261206-catalog-qty-enter-1a

# ---- Controlli di sorgente ----
function Test-Source([string]$js, [string]$aspx) {
    $errors = New-Object System.Collections.Generic.List[string]
    # S01: selettore delle due strutture di scheda (ProductCard e ripiego in linea) e di "Solo disponibili"; la casella e l'input,
    # non lo span con la classe di asp:CheckBox.
    $sel = Get-Block $js '  var catalogEnterGuardSelector = [' "].join(', ');"
    foreach ($s in @("'.card-product .ks-card-purchase-actions input.ks-qty'", "'.card-product .ks-card-purchase-actions input[type=checkbox]'",
                     "'.card-product .ks-catalog-card-actions input.ks-qty'", "'.card-product .ks-catalog-card-actions input[type=checkbox]'",
                     "'[data-ks-batch-key=`"disponibile`"] input[type=checkbox]'")) {
        if (-not $sel.Contains($s)) { $errors.Add('S01 selettore senza ' + $s) }
    }
    if ($sel.Contains('form-check-input') -or ([regex]::Matches($sel, "'[^']+'")).Count -ne 5) { $errors.Add('S01 selettore diverso') }
    # S02: bersaglio riconosciuto, poi preventDefault per ogni Invio (ripetuto, con modificatori); esce solo la composizione.
    $fn = Get-Block $js '  function initializeCatalogEnterGuard() {' "`n  }`n"
    $p = $fn.IndexOf('      event.preventDefault();')
    if ($p -lt 0) { $errors.Add('S02 niente preventDefault') } else {
        $before = $fn.Substring(0, $p)
        if ($before -match 'repeat|shiftKey|ctrlKey|altKey|metaKey') { $errors.Add('S02 uscita prima del preventDefault') }
        if (-not $before.Contains("if (!target || !target.matches || !target.matches(catalogEnterGuardSelector)) return;")) { $errors.Add('S02 bersaglio non limitato al selettore') }
        if (-not $before.Contains("if (event.isComposing || event.keyCode === 229) return;")) { $errors.Add('S02 composizione non esclusa') }
        if (-not $before.Contains("if (event.key !== 'Enter' && event.keyCode !== 13) return;")) { $errors.Add('S02 tasto non limitato a Invio') }
    }
    if (-not $fn.Contains("var root = document.getElementById('ksCatalogPage');") -or -not $fn.Contains("root.getAttribute('data-ks-enter-guard') === '1'") -or
        -not $fn.Contains("root.addEventListener('keydown', function (event) {")) { $errors.Add('S02 ascoltatore non unico su #ksCatalogPage') }
    if (-not $fn.Contains("if (target.classList.contains('ks-qty')) normalizeQty(target);")) { $errors.Add('S02 quantita non normalizzata') }
    if ($fn.Contains('requestSubmit') -or $fn.Contains('.click(') -or $fn.Contains('__doPostBack') -or $fn.Contains('sessionStorage')) { $errors.Add('S02 Invio con un effetto') }
    # S03: agganciato una volta al caricamento, non a ogni UpdatePanel; versione nuova dello script.
    # CATALOG-FILTERS-LIVE-1A: il caricamento chiama initCatalogProductFlow (richiamata anche dopo l'aggiornamento parziale), che aggancia la guardia.
    $ready = (Get-Block $js '  onReady(function () {' '  });') + (Get-Block $js '  function initCatalogProductFlow() {' '  }')
    $panel = Get-Block $js '  function wireUpdatePanel() {' "`n  }`n"
    if (-not $ready.Contains('    initCatalogProductFlow();') -or -not $ready.Contains('    initializeCatalogEnterGuard();') -or $panel.Contains('initializeCatalogEnterGuard')) { $errors.Add('S03 aggancio') }
    if (-not $aspx.Contains('js/catalog-product-flow.js") %>?v=' + $version + '"')) { $errors.Add('S03 versione dello script') }
    return $errors
}

$js = Read-Repo 'Public/assets/keepstore/js/catalog-product-flow.js'
$aspx = Read-Repo 'articoli.aspx'
$e = @(Test-Source $js $aspx)
foreach ($x in $e) { Write-Output ('  ' + $x) }
Check ($e.Count -eq 0) 'S01-S03 sorgente'

if ($e.Count -eq 0) {
    $mutants = [ordered]@{
        'M01 senza preventDefault' = { param($j, $a) @((Mutate $j "      event.preventDefault();`n" '' 'M01'), $a) }
        'M02 Invio ripetuto esce prima' = { param($j, $a) @((Mutate $j "      if (event.defaultPrevented) return;`n" "      if (event.defaultPrevented) return;`n      if (event.repeat) return;`n" 'M02'), $a) }
        'M03 Maiusc+Invio esce prima' = { param($j, $a) @((Mutate $j "      if (event.defaultPrevented) return;`n" "      if (event.defaultPrevented || event.shiftKey) return;`n" 'M03'), $a) }
        'M04 solo la ProductCard' = { param($j, $a) @((Mutate $j "    '.card-product .ks-catalog-card-actions input.ks-qty',`n    '.card-product .ks-catalog-card-actions input[type=checkbox]',`n" '' 'M04'), $a) }
        'M05 casella con la classe dello span' = { param($j, $a) @((Mutate $j "    '.card-product .ks-card-purchase-actions input[type=checkbox]',`n" "    '.card-product .ks-card-purchase-actions input.form-check-input',`n" 'M05'), $a) }
        'M06 ogni campo della pagina' = { param($j, $a) @((Mutate $j "if (!target || !target.matches || !target.matches(catalogEnterGuardSelector)) return;" "if (!target || target.tagName !== 'INPUT') return;" 'M06'), $a) }
        'M07 versione non cambiata' = { param($j, $a) @($j, (Mutate $a ('js/catalog-product-flow.js") %>?v=' + $version) 'js/catalog-product-flow.js") %>?v=20261205-catalog-unavailable-1a' 'M07')) }
        'M08 aggancio a ogni UpdatePanel' = { param($j, $a) @((Mutate $j "            initializeCatalogSort();`n" "            initializeCatalogSort();`n            initializeCatalogEnterGuard();`n" 'M08'), $a) }
    }
    foreach ($name in $mutants.Keys) {
        $m = & $mutants[$name] $js $aspx
        Check (@(Test-Source $m[0] $m[1]).Count -gt 0) ('mutante respinto: ' + $name)
    }
}

# ---- Prove sul LAB ----
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $url = $BaseUrl + $Page
    # Segno sulla finestra: sparisce con qualunque navigazione o ricaricamento.
    $mark = "(function(){window.__ksMark=1;window.__ksT=Math.round(performance.timeOrigin);window.__ksUrl=location.pathname+location.search;window.__ksCount=((document.querySelector('[data-ks-cart-count]')||{}).textContent||'').trim();return 1})()"
    $same = "(function(){return (window.__ksMark===1&&window.__ksT===Math.round(performance.timeOrigin)&&window.__ksUrl===location.pathname+location.search&&window.__ksCount===((document.querySelector('[data-ks-cart-count]')||{}).textContent||'').trim())?'same':('moved '+location.pathname+location.search)})()"
    $rows = "[].slice.call(document.querySelectorAll('#gridLayout article.card-product input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return !c.disabled}).slice(0,3)"
    $cartJs = "[].slice.call(document.querySelectorAll('#ksMiniCartCanvas [data-ks-mini-quantity]')).map(function(e){return e.getAttribute('data-ks-id')+'x'+e.getAttribute('data-ks-quantity')}).sort().join(',')"
    function Open-Fresh($b, [string]$target) { Open-KsUrl $b $target | Out-Null; Start-Sleep -Milliseconds 1200; $null = Invoke-KsJs $b $mark }
    function Focus-Js($b, [string]$expr) { return [string](Invoke-KsJs $b ("(function(){var el=" + $expr + ";el.scrollIntoView({block:'center'});el.focus();return document.activeElement===el?'ok':'nofocus'})()")) }
    function Row($i) { return "(" + $rows + ")[" + $i + "]" }
    function Qty($i) { return "document.getElementById(" + (Row $i) + ".id.replace('CheckBox_SelezioneMultipla','tbQuantita'))" }
    function Set-Qty($b, [int]$i, [string]$text) {
        $null = Focus-Js $b (Qty $i); $null = Invoke-KsJs $b ("(function(){" + (Qty $i) + ".select();return 1})()")
        $null = Invoke-KsCdp $b 'Input.insertText' @{ text = $text }
    }
    function Tick($b, [int]$i) { $null = Invoke-KsJs $b ("(function(){var c=" + (Row $i) + ";if(!c.checked)c.click();return c.checked})()") }
    function Press-Enter($b, [int]$modifiers = 0, [int]$repeats = 0) {
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'rawKeyDown'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; nativeVirtualKeyCode = 13; modifiers = $modifiers }
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'char'; key = 'Enter'; text = "`r"; unmodifiedText = "`r"; windowsVirtualKeyCode = 13; modifiers = $modifiers }
        for ($r = 0; $r -lt $repeats; $r++) {
            $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'rawKeyDown'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; nativeVirtualKeyCode = 13; modifiers = $modifiers; autoRepeat = $true }
            $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'char'; key = 'Enter'; text = "`r"; unmodifiedText = "`r"; windowsVirtualKeyCode = 13; modifiers = $modifiers; autoRepeat = $true }
        }
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; nativeVirtualKeyCode = 13; modifiers = $modifiers }
        Start-Sleep -Milliseconds 2500
    }
    function State($b) { return [string](Invoke-KsJs $b ("(function(){try{return " + $rows + ".map(function(c){var q=document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','tbQuantita'));return (c.checked?'on':'off')+'/'+q.value}).join(' ')}catch(e){return 'gone'}})()")) }

    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        # L01: Invio nella quantita di una riga spuntata (singolo, poi tenuto premuto, poi con Maiusc).
        foreach ($c in @(@('singolo', 0, 0), @('ripetuto', 0, 4), @('Maiusc', 8, 0))) {
            Open-Fresh $b $url
            Tick $b 0; Set-Qty $b 0 '2'; Set-Qty $b 1 '3'
            Press-Enter $b $c[1] $c[2]
            $s = [string](Invoke-KsJs $b $same); $st = State $b
            Check ($s -eq 'same' -and $st.StartsWith('on/2 off/3')) ("L01 quantita spuntata, Invio " + $c[0] + ": " + $s + " '" + $st + "'")
        }
        # L02: Invio in una riga non spuntata con "abc": resta sulla pagina, quantita normalizzata a 1, l'altra riga invariata.
        Open-Fresh $b $url
        Tick $b 0; Set-Qty $b 0 '2'; Set-Qty $b 2 'abc'; Press-Enter $b
        $s = [string](Invoke-KsJs $b $same); $st = State $b
        Check ($s -eq 'same' -and $st -eq 'on/2 off/1 off/1') ("L02 riga non spuntata con abc: " + $s + " '" + $st + "'")
        # L03: Invio sulla spunta della scheda.
        Open-Fresh $b $url
        Tick $b 0; Set-Qty $b 0 '2'; $f = Focus-Js $b (Row 0); Press-Enter $b
        $s = [string](Invoke-KsJs $b $same); $st = State $b
        Check ($f -eq 'ok' -and $s -eq 'same' -and $st.StartsWith('on/2')) ("L03 spunta della scheda: " + $f + ' ' + $s + " '" + $st + "'")
        # L04: Invio su "Solo disponibili" spuntata (sopra 1200 px): il filtro resta.
        Open-Fresh $b $url
        $f = Focus-Js $b "document.querySelector('[data-ks-batch-key=`"disponibile`"] input[type=checkbox]')"; Press-Enter $b
        $s = [string](Invoke-KsJs $b $same)
        $chk = [string](Invoke-KsJs $b "(function(){var c=document.querySelector('[data-ks-batch-key=`"disponibile`"] input[type=checkbox]');return c?String(c.checked):'none'})()")
        Check ($f -eq 'ok' -and $s -eq 'same' -and $chk -eq 'true') ("L04 Solo disponibili: " + $f + ' ' + $s + ' checked=' + $chk)
        # L05: scheda di ripiego in linea (struttura di articoli.aspx quando la ProductCard e spenta), iniettata nella griglia.
        Open-Fresh $b $url
        $null = Invoke-KsJs $b "(function(){var g=document.getElementById('gridLayout');var d=document.createElement('div');d.className='card-product ks-catalog-card';d.innerHTML='<div class=`"ks-catalog-card-actions`"><span class=`"form-check-input`"><input id=`"ksFbChk`" type=`"checkbox`"></span><input id=`"ksFbQty`" type=`"text`" class=`"form-control form-control-sm ks-qty`" value=`"1`"></div>';g.appendChild(d);return 1})()"
        $null = Focus-Js $b "document.getElementById('ksFbQty')"; $null = Invoke-KsJs $b "(function(){document.getElementById('ksFbQty').select();return 1})()"
        $null = Invoke-KsCdp $b 'Input.insertText' @{ text = '4' }; Press-Enter $b
        $s1 = [string](Invoke-KsJs $b $same)
        Open-Fresh $b $url
        $null = Invoke-KsJs $b "(function(){var g=document.getElementById('gridLayout');var d=document.createElement('div');d.className='card-product ks-catalog-card';d.innerHTML='<div class=`"ks-catalog-card-actions`"><span class=`"form-check-input`"><input id=`"ksFbChk`" type=`"checkbox`"></span><input id=`"ksFbQty`" type=`"text`" class=`"form-control form-control-sm ks-qty`" value=`"1`"></div>';g.appendChild(d);return 1})()"
        $null = Focus-Js $b "document.getElementById('ksFbChk')"; Press-Enter $b
        $s2 = [string](Invoke-KsJs $b $same)
        Check ($s1 -eq 'same' -and $s2 -eq 'same') ("L05 scheda di ripiego, quantita e spunta: " + $s1 + ' / ' + $s2)

        # Controlli che restano come prima.
        # L06: "+" con Invio incrementa senza navigare.
        Open-Fresh $b $url
        $null = Focus-Js $b "document.querySelector('#gridLayout article.card-product .ks-qty-plus:not([disabled])')"; Press-Enter $b
        $q = [string](Invoke-KsJs $b "(function(){var p=document.querySelector('#gridLayout article.card-product .ks-qty-plus:not([disabled])');return p.parentNode.querySelector('input.ks-qty').value})()")
        Check ([string](Invoke-KsJs $b $same) -eq 'same' -and $q -eq '2') ("L06 + con Invio: q=" + $q)
        # L07: Invio nel prezzo minimo applica il filtro (navigazione, reparto conservato).
        Open-Fresh $b $url
        $null = Focus-Js $b "document.getElementById('txtCatalogPriceMin')"; $null = Invoke-KsCdp $b 'Input.insertText' @{ text = '1' }; Press-Enter $b; Wait-KsLoad $b
        $s = [string](Invoke-KsJs $b $same); $u = [string](Invoke-KsJs $b 'location.search')
        Check ($s -ne 'same' -and $u -match 'st=11') ("L07 Invio nel prezzo applica: " + $u)
        # L08: Invio nella ricerca dell'intestazione cerca.
        Open-Fresh $b $url
        $null = Focus-Js $b "document.getElementById('tbCerca')"; $null = Invoke-KsCdp $b 'Input.insertText' @{ text = 'cavo' }; Press-Enter $b; Wait-KsLoad $b
        $u = [string](Invoke-KsJs $b 'location.search')
        Check ($u -match 'q=cavo') ("L08 ricerca dell'intestazione con Invio: " + $u)
        # L09: il clic su "Aggiungi selezionati" aggiunge come prima.
        Open-Fresh $b $url
        $id0 = [string](Invoke-KsJs $b ("document.getElementById(" + (Row 0) + ".id.replace('CheckBox_SelezioneMultipla','hfID')).value"))
        Tick $b 0; Set-Qty $b 0 '2'
        $null = Invoke-KsJs $b "(function(){document.getElementById('MainContent_btnAggiungiSelezionati').click();return 1})()"
        Start-Sleep -Milliseconds 1500; Wait-KsLoad $b; Start-Sleep -Milliseconds 800
        $cart = [string](Invoke-KsJs $b $cartJs)
        Check ($cart -eq ($id0 + 'x2')) ("L09 Aggiungi selezionati con il clic: '" + $cart + "'")
    } finally { Stop-KsBrowser $b }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'ALL PASS'
