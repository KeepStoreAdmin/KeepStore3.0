[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (1280 px, carrello anonimo di prova).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    # Tetto del ViewState del catalogo con 12 schede (base64): prima 193-224 KB (pagina 2 208 KB), dopo 74-123 KB;
    # il resto sono gli elenchi dei filtri, fuori da questo task. Il testo delle schede ne aggiungerebbe ~85 KB.
    [int]$MaxViewState = 150000
)

# SITE-PERF-2A - catalogo piu leggero (04/12/2026).
# Il ViewState del catalogo conteneva l'HTML gia disegnato delle schede inline (nascoste, sostituite da ProductCard):
# 9-15 KB per scheda scaricati e rispediti a ogni postback. ViewState spento sul segnaposto della scheda inline,
# acceso solo su hfID/hfTCId (identita lette dal postback di Aggiungi selezionati); spento sui menu categorie e sui
# Visti di recente, rigenerati a ogni richiesta. Parte sorgente con mutazioni (sempre); parte -Lab con il browser.
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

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
function Count-Of([string]$text, [string]$needle) { return ([regex]::Matches($text, [regex]::Escape($needle))).Count }

$Placeholder = '<asp:PlaceHolder ID="phInlineProductCard" runat="server" ViewStateMode="Disabled">'
$HfId = '<asp:HiddenField ID="hfID" runat="server" ViewStateMode="Enabled" Value=''<%# Eval("id") %>'' />'
$HfTcId = '<asp:HiddenField ID="hfTCId" runat="server" ViewStateMode="Enabled" Value=''<%# Eval("TCId") %>'' />'
$Outputs = @(
    '<asp:Literal ID="litCatalogCategoryNav" runat="server" EnableViewState="false" />',
    '<asp:Literal ID="litCatalogCategoryNavMobile" runat="server" EnableViewState="false" />',
    '<asp:Repeater ID="rptCatalogRecentlyViewed" runat="server" EnableViewState="false">'
)
# S01 scheda inline senza ViewState, identita con ViewState; nessun altro spegnimento su lista, segnaposto o campi.
function Test-Card([string]$aspx) {
    $list = [regex]::Match($aspx, '<asp:ListView ID="lvProdotti"[^>]*>').Value
    return ($aspx.Contains($Placeholder) -and $aspx.Contains($HfId) -and $aspx.Contains($HfTcId) -and
            (Count-Of $aspx 'ViewStateMode="Disabled"') -eq 1 -and (Count-Of $aspx 'ViewStateMode="Enabled"') -eq 2 -and
            $list -ne '' -and -not $list.Contains('ViewState') -and
            -not ($aspx -match 'ID="(phInlineProductCard|phReplacementProductCard|hfID|hfTCId|CheckBox_SelezioneMultipla|tbQuantita)"[^>]*EnableViewState'))
}
# S02 uscite rigenerate a ogni richiesta senza ViewState.
function Test-Outputs([string]$aspx) {
    foreach ($o in $Outputs) { if (-not $aspx.Contains($o)) { return $false } }
    return $true
}

$aspx = Read-Repo 'articoli.aspx'
Check (Test-Card $aspx) 'S01 scheda inline senza ViewState, hfID e hfTCId con ViewState'
Check (Test-Outputs $aspx) 'S02 menu categorie e Visti di recente senza ViewState'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Card (Mutate $aspx ' ViewStateMode="Disabled">' '>' 'M01')) 'M01 scheda inline di nuovo nel ViewState'
    Detected (Test-Card (Mutate $aspx 'ID="hfID" runat="server" ViewStateMode="Enabled"' 'ID="hfID" runat="server"' 'M02')) 'M02 hfID senza ViewState (aggiunta multipla senza articolo)'
    Detected (Test-Card (Mutate $aspx 'ID="phInlineProductCard" runat="server" ViewStateMode="Disabled"' 'ID="phInlineProductCard" runat="server" EnableViewState="false"' 'M03')) 'M03 EnableViewState=false sul segnaposto (si eredita, hfID perso)'
    Detected (Test-Outputs (Mutate $aspx 'ID="litCatalogCategoryNav" runat="server" EnableViewState="false"' 'ID="litCatalogCategoryNav" runat="server"' 'M04')) 'M04 menu categorie di nuovo nel ViewState'
    Detected (Test-Card (Mutate $aspx 'OnDataBound="lvProdotti_DataBound">' 'OnDataBound="lvProdotti_DataBound" ViewStateMode="Disabled">' 'M05')) 'M05 lista senza ViewState (elementi non ricreati nel postback)'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $stateJs = "JSON.stringify((function(){var v=(document.getElementById('__VIEWSTATE')||{value:''}).value,d='';try{d=atob(v)}catch(e){d='?'}var cs=[].slice.call(document.querySelectorAll('#gridLayout .card-product'));return {u:location.pathname+location.search,vs:v.length,card:d.indexOf('data-ks-id')>=0,cards:cs.length,full:cs.filter(function(c){var t=c.querySelector('.ks-card-title,.name-product');var p=c.querySelector('.price-wrap');var b=c.querySelector('.js-ks-cart-link');return t&&t.textContent.trim().length>0&&p&&p.textContent.trim().length>0&&b}).length,fb:((document.getElementById('MainContent_lblMultiSelectFeedback')||{}).textContent||'').trim(),err:(window.__e||[]).length}})())"
    $cartJs = "[].slice.call(document.querySelectorAll('#ksMiniCartCanvas [data-ks-mini-quantity]')).map(function(e){return e.getAttribute('data-ks-id')+'x'+e.getAttribute('data-ks-quantity')}).sort().join(',')"
    # Spunta le righe (indici) con le quantita date; restituisce "id x qta" letti dalla stessa scheda.
    function Select-Rows($b, [int[]]$rows, [string[]]$qty) {
        $js = "(function(){var c=[].slice.call(document.querySelectorAll('input[id*=CheckBox_SelezioneMultipla]'));var r=" + (ConvertTo-Json @($rows) -Compress) + ",q=" + (ConvertTo-Json @($qty) -Compress) + ",o=[];r.forEach(function(i,k){var cb=c[i];cb.checked=true;var t=document.getElementById(cb.id.replace('CheckBox_SelezioneMultipla','tbQuantita'));t.value=q[k];var h=document.getElementById(cb.id.replace('CheckBox_SelezioneMultipla','hfID'));o.push(h.value+'x'+q[k])});return o.sort().join(',')})()"
        return [string](Invoke-KsJs $b $js)
    }
    function Click-Add($b) { $null = Invoke-KsJs $b "document.getElementById('MainContent_btnAggiungiSelezionati').click();1"; Start-Sleep -Seconds 1; Wait-KsLoad $b; Start-Sleep -Seconds 2 }
    function State($b) { return ([string](Invoke-KsJs $b $stateJs) | ConvertFrom-Json) }
    function Checked($b) { return [string](Invoke-KsJs $b "[].slice.call(document.querySelectorAll('input[id*=CheckBox_SelezioneMultipla]')).map(function(c,i){var t=document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','tbQuantita'));var h=document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','hfID'));return c.checked?(h.value+'x'+t.value):''}).filter(String).sort().join(',')") }
    function Light($s) { return ($s.vs -le $MaxViewState -and -not $s.card) }

    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        $null = Invoke-KsCdp $b 'Page.bringToFront' @{}
        $null = Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = "window.__e=[];window.addEventListener('error',function(e){window.__e.push(e.message)});" }
        # 1. GET: 12 schede complete, ViewState senza testo delle schede.
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?disponibile=1') | Out-Null; Start-Sleep -Seconds 2
        $s = State $b; $n = $s.cards
        Check ($n -eq 12 -and $s.full -eq $n) ("LAB GET 12 schede complete " + $s.full + '/' + $n)
        Check (Light $s) ("LAB ViewState del catalogo senza schede e <= $MaxViewState " + $s.vs + ' schede=' + $s.card)
        # 2. Pagina 2 e ricerca, a carrello vuoto (con articoli nel carrello il ViewState contiene anche il carrello
        #    laterale dell'intestazione, fuori da questo task): schede complete, ViewState leggero, nessun errore JavaScript.
        foreach ($u in @('articoli.aspx?pg=2', 'articoli.aspx?q=cavo')) {
            Open-KsUrl $b ($BaseUrl + $u) | Out-Null; Start-Sleep -Seconds 2
            $s = State $b
            Check ($s.cards -ge 6 -and $s.full -eq $s.cards -and (Light $s)) ("LAB $u " + ($s | ConvertTo-Json -Compress))
            Check ($s.err -eq 0) ("LAB $u nessun errore JavaScript " + $s.err)
        }
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?disponibile=1') | Out-Null; Start-Sleep -Seconds 2
        # 3. Errore senza spunte: messaggio, stesse schede (non duplicate), complete.
        Click-Add $b
        $s = State $b
        Check ($s.fb -like 'Seleziona almeno*' -and $s.cards -eq $n -and $s.full -eq $n -and (Light $s)) ("LAB errore senza spunte: messaggio e schede complete " + ($s | ConvertTo-Json -Compress))
        # 4. Errore del server (quantita oltre 9999 messa da script, senza blur): messaggio; dal task
        #    CATALOG-MULTISELECT-KEEP-1A spunte e quantita restano sugli stessi prodotti (99999 normalizzata a 9999).
        $want = Select-Rows $b @(0, 2) @('2', '99999')
        Click-Add $b
        $s = State $b; $kept = Checked $b
        Check ($s.fb -like '*dati non validi*' -and $s.cards -eq $n -and $s.full -eq $n) ("LAB errore con quantita non valida: messaggio e schede complete " + ($s | ConvertTo-Json -Compress))
        Check ($kept -eq $want.Replace('x99999', 'x9999')) ("LAB spunte e quantita conservate sugli stessi prodotti dopo l'errore '" + $kept + "' atteso " + $want.Replace('x99999', 'x9999'))
        # 5. Secondo invio dalla pagina d'errore, valido: articoli e quantita esatti nel carrello.
        $null = Invoke-KsJs $b "[].slice.call(document.querySelectorAll('input[id*=CheckBox_SelezioneMultipla]')).forEach(function(c){c.checked=false});1"
        $want = Select-Rows $b @(1, 3) @('2', '3')
        Click-Add $b
        $cart = [string](Invoke-KsJs $b $cartJs)
        Check ($cart -eq $want) ("LAB aggiunta multipla dalla pagina d'errore: articoli e quantita esatti " + $cart + ' atteso ' + $want)
        # 6. Indietro: nessuna doppia aggiunta.
        $null = Invoke-KsJs $b "history.back();1"; Start-Sleep -Seconds 1; Wait-KsLoad $b; Start-Sleep -Seconds 2
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null; Start-Sleep -Seconds 2
        $cart2 = [string](Invoke-KsJs $b $cartJs)
        Check ($cart2 -eq $want) ("LAB nessuna doppia aggiunta tornando indietro " + $cart2)
    } finally { Stop-KsBrowser $b }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'SITE_PERF_2A_PASS'
