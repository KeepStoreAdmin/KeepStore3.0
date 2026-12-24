[CmdletBinding()]
param([switch]$Mutants, [switch]$SourceOnly, [string]$MutantFilter = '', [string]$Query = 'mouse', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CATALOG-FILTERS-LIVE-1A. Filtri del catalogo senza ricarica: link dei filtri, chip, paginatore, ordinamento, "Solo disponibili"
# e prezzo valido aggiornano la sola sezione del catalogo (stesso documento, scorrimento fermo, URL nella cronologia, Indietro);
# dopo lo scambio campi di ASP.NET, ReturnUrl del carrello nativo e script sono quelli della risposta nuova.
# Telefono: pannello aperto dall'inizio, "Mostra N risultati" con N del server, applicazione senza ricarica.
# Prova sul sito LAB (https, 127.0.0.1, porta 18843): l'unica scrittura e un articolo nel carrello di una sessione anonima nuova.
# Mutazioni (-Mutants, circa 15 minuti) sulla copia LAB, file rimessi alla fine. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$liveJs = 'Public\assets\keepstore\js\catalog-live.js'
$uiJs = 'Public\assets\keepstore\js\catalog-ui.js'
$flowJs = 'Public\assets\keepstore\js\catalog-product-flow.js'
$files = @('articoli.aspx', 'articoli.aspx.vb', $uiJs, $flowJs, $liveJs)
$fail = 0; $checks = 0
function Check([string]$id, [bool]$ok, [string]$text) { $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }
function Read-Repo([string]$rel) { $p = Join-Path $root $rel; if (-not (Test-Path -LiteralPath $p)) { return '' }; return [IO.File]::ReadAllText($p) }

# ---------------- sorgente ----------------
$vb = Read-Repo 'articoli.aspx.vb'; $aspx = Read-Repo 'articoli.aspx'; $live = Read-Repo $liveJs; $ui = Read-Repo $uiJs; $flow = Read-Repo $flowJs
Check 'S01' ($vb -match 'data-ks-result-total' -and $vb -match 'SetCatalogCountText\(0, False\)') 'il totale numerico si scrive solo con conteggio affidabile'
Check 'S02' ($aspx -match 'js/catalog-live\.js') 'catalog-live.js incluso nella pagina'
Check 'S03' ($live -match "getElementById\('ksCatalogPage'\)" -and $live -match 'location\.pathname' -and $live -match 'location\.assign') 'solo dentro #ksCatalogPage, stesso percorso, ripiego con navigazione normale'
Check 'S04' ($live -match '__VIEWSTATEGENERATOR' -and $live -match 'ksNativeCartForm' -and $live -match 'hfCartMutationRequestId') 'campi di ASP.NET, ReturnUrl e id di richiesta dalla risposta'
Check 'S05' ($ui -match 'window\.KeepStoreCatalogUi\s*=' -and $flow -match 'window\.KeepStoreCatalogProductFlow\s*=') 'init richiamabili dei due script'
Check 'S06' ($live -notmatch 'method:\s*.POST' -and $live -notmatch 'new FormData') 'nessun POST simulato'
if ($SourceOnly) { Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail); if ($fail) { Write-Host 'CATALOG_FILTERS_LIVE_FAIL'; exit 1 }; Write-Host 'CATALOG_FILTERS_LIVE_PASS'; exit 0 }

# ---------------- sito LAB ----------------
foreach ($f in $files) { if (-not (Test-Path -LiteralPath (Join-Path $root $f))) { Write-Host ('NOTE file mancante nella copia: ' + $f) } }
$repoBytes = @{}; foreach ($f in $files) { $p = Join-Path $root $f; $repoBytes[$f] = $(if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null }) }
$siteBytes = @{}; foreach ($f in $files) { $p = Join-Path $SitePath $f; $siteBytes[$f] = $(if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null }) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$base = 'https://www.taikun.it:18843'
$start = '/articoli.aspx?q=' + [Uri]::EscapeDataString($Query)
function Write-Site([string]$rel, [byte[]]$bytes) {
    $p = Join-Path $SitePath $rel
    if ($null -eq $bytes) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p }; return }
    if (-not (Test-Path -LiteralPath $p) -or [Convert]::ToBase64String([IO.File]::ReadAllBytes($p)) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) }
}
function Sync-Site { foreach ($f in $files) { Write-Site $f $repoBytes[$f] } }
function Write-SiteText([string]$rel, [string]$text) { [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text, $utf8) }

$helpers = @'
(function(){
window.__ksT={
 ids:function(doc){doc=doc||document;var s=doc.getElementById('ksCatalogPage');if(!s)return[];return Array.prototype.map.call(s.querySelectorAll('article.card-product[aria-labelledby^="MainContent_lvProdotti"] a.ks-card-title'),function(a){return a.getAttribute('href');});},
 params:function(u){var p=new URL(u,location.href).searchParams,o={};p.forEach(function(v,k){if(['page','pg','p'].indexOf(k)<0||k==='pg')o[k]=v;});return Object.keys(o).sort().map(function(k){return k+'='+o[k];}).join('&');},
 direct:function(u){window.__ksDirect=null;fetch(u,{credentials:'same-origin'}).then(function(r){return r.text();}).then(function(t){var d=new DOMParser().parseFromString(t,'text/html');var n=d.querySelector('[data-ks-result-total]');window.__ksDirect={ids:window.__ksT.ids(d),total:n?n.getAttribute('data-ks-result-total'):''};});return 1;}
};
return 1;})()
'@
function Wait-Js($b, [string]$expr, [int]$sec = 40) { for ($i = 0; $i -lt ($sec * 5); $i++) { try { if ([string](Invoke-KsJs $b $expr) -eq 'true') { return $true } } catch { }; Start-Sleep -Milliseconds 200 }; return $false }
function Open-Catalog($b, [string]$path) { Open-KsUrl $b ($base + $path) | Out-Null; $null = Wait-Js $b "document.readyState==='complete'" 60; $null = Invoke-KsJs $b $helpers; $null = Invoke-KsJs $b "window.__ksMarker=1;1" }
function Marker($b) { return ([string](Invoke-KsJs $b "String(window.__ksMarker||0)")) -eq '1' }
function Idle($b) { return "(document.readyState==='complete'&&(!window.KeepStoreCatalogLive||!window.KeepStoreCatalogLive.busy))" }
function Same-AsDirect($b) {
    $null = Invoke-KsJs $b $helpers
    $null = Invoke-KsJs $b "window.__ksT.direct(location.href)"
    if (-not (Wait-Js $b 'window.__ksDirect!==null&&window.__ksDirect!==undefined' 60)) { return $false }
    return ([string](Invoke-KsJs $b "JSON.stringify(window.__ksT.ids())===JSON.stringify(window.__ksDirect.ids)&&window.__ksDirect.ids.length>0")) -eq 'true'
}

function Run-Scenario([string]$tag) {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = 1280; height = 900; deviceScaleFactor = 1; mobile = $false }
        Open-Catalog $b $start
        $null = Invoke-KsJs $b "document.head.appendChild(Object.assign(document.createElement('style'),{textContent:'*{transition:none!important;animation:none!important;scroll-behavior:auto!important}'}));1"
        $firstIds = [string](Invoke-KsJs $b "JSON.stringify(window.__ksT.ids())")
        # D01 filtro marca dopo 850 px di scorrimento
        $null = Invoke-KsJs $b "window.scrollTo(0,850);1"; Start-Sleep -Milliseconds 300
        $y0 = [int](Invoke-KsJs $b "Math.round(scrollY)")
        $brand = [string](Invoke-KsJs $b "(function(){var a=Array.prototype.filter.call(document.querySelectorAll('#ksCatalogFiltersPanel a.ks-filter-option[data-ks-batch-key=mr]'),function(x){return !x.classList.contains('active');});var pick=a[1]||a[0];if(!pick)return '';var v=pick.getAttribute('data-ks-batch-value');pick.click();return v;})()")
        $ok = $brand -ne '' -and (Wait-Js $b ("location.search.indexOf('mr=" + $brand + "')>=0&&" + (Idle $b)))
        Start-Sleep -Milliseconds 300
        $y1 = [int](Invoke-KsJs $b "Math.round(scrollY)"); $maxY = [int](Invoke-KsJs $b "Math.round(Math.max(0,document.documentElement.scrollHeight-innerHeight))")
        Check ($tag + 'D01') ($ok -and (Marker $b) -and [Math]::Abs($y1 - [Math]::Min($y0, $maxY)) -le 5) ('filtro marca senza ricarica, scorrimento ' + $y0 + ' -> ' + $y1 + ', mr=' + $brand)
        Check ($tag + 'D02') (Same-AsDirect $b) 'griglia uguale al GET diretto dello stesso URL'
        $ret = [string](Invoke-KsJs $b "(function(){var f=document.querySelector('#ksNativeCartForm input[name=ReturnUrl]');return f?f.value:'';})()")
        $here = [string](Invoke-KsJs $b "location.pathname+location.search")
        Check ($tag + 'D03') ($ret -ne '' -and ([string](Invoke-KsJs $b ("window.__ksT.params('" + $ret.Replace("'", "\'") + "')===window.__ksT.params(location.href)"))) -eq 'true') ('ReturnUrl del carrello nativo = URL corrente (' + $ret + ' / ' + $here + ')')
        $act = [string](Invoke-KsJs $b "(function(){var f=document.getElementById('form1');return f?f.getAttribute('action'):'';})()")
        Check ($tag + 'D04') (([string](Invoke-KsJs $b ("window.__ksT.params('" + $act.Replace("'", "\'") + "')===window.__ksT.params(location.href)"))) -eq 'true') ('action del form = URL corrente (' + $act + ')')
        $plus = [string](Invoke-KsJs $b "(function(){var b=document.querySelector('#ksCatalogPage article.card-product .ks-qty-plus:not([disabled])');if(!b)return 'assente';var i=b.parentNode.querySelector('input.ks-qty');var v=parseInt(i.value||'1',10);b.click();return String(parseInt(i.value,10)===v+1);})()")
        Check ($tag + 'D05') ($plus -eq 'true') ('script delle schede riavviati: + della quantita funziona (' + $plus + ')')
        # D06 chip: togli la marca
        $ok = [string](Invoke-KsJs $b "(function(){var c=Array.prototype.filter.call(document.querySelectorAll('#ksCatalogPage a.ks-applied-filter'),function(x){return x.getAttribute('href').indexOf('mr=')<0;})[0];if(!c)return 'no';c.click();return 'ok';})()")
        $ok2 = ($ok -eq 'ok') -and (Wait-Js $b ("location.search.indexOf('mr=')<0&&" + (Idle $b)))
        Check ($tag + 'D06') ($ok2 -and (Marker $b) -and ([string](Invoke-KsJs $b "JSON.stringify(window.__ksT.ids())")) -eq $firstIds) 'chip della marca toglie il filtro senza ricarica'
        # D07 Indietro torna alla marca
        $null = Invoke-KsJs $b "history.back();1"
        $ok = Wait-Js $b ("location.search.indexOf('mr=" + $brand + "')>=0&&" + (Idle $b))
        Start-Sleep -Milliseconds 500
        Check ($tag + 'D07') ($ok -and (Marker $b) -and (Same-AsDirect $b)) 'Indietro riporta filtro e griglia senza ricarica'
        $null = Invoke-KsJs $b "history.forward();1"; $null = Wait-Js $b ("location.search.indexOf('mr=')<0&&" + (Idle $b)); Start-Sleep -Milliseconds 500
        # D08 ordinamento
        $sortOk = [string](Invoke-KsJs $b "(function(){var s=document.getElementById('MainContent_Drop_Ordinamento');if(!s||s.options.length<2)return 'no';s.selectedIndex=(s.selectedIndex+1)%s.options.length;s.dispatchEvent(new Event('change',{bubbles:true}));return 'ok';})()")
        $ok = ($sortOk -eq 'ok') -and (Wait-Js $b ("location.search.indexOf('ordinamento=')>=0&&" + (Idle $b)))
        Check ($tag + 'D08') ($ok -and (Marker $b) -and (Same-AsDirect $b)) 'ordinamento senza ricarica, griglia del server'
        # D09 solo disponibili
        $ok = [string](Invoke-KsJs $b "(function(){var c=document.getElementById('MainContent_CheckBox_Disponibile');if(!c)return 'no';c.click();return 'ok';})()")
        $ok2 = ($ok -eq 'ok') -and (Wait-Js $b ("location.search.indexOf('disponibile=1')>=0&&" + (Idle $b)))
        Check ($tag + 'D09') ($ok2 -and (Marker $b) -and (Same-AsDirect $b)) 'Solo disponibili senza ricarica'
        # D10 paginatore
        $ok = [string](Invoke-KsJs $b "(function(){var a=document.querySelector('#ksCatalogPage a.ks-catalog-pager__next');if(!a)return 'no';a.click();return 'ok';})()")
        $ok2 = ($ok -eq 'ok') -and (Wait-Js $b ("location.search.indexOf('pg=2')>=0&&" + (Idle $b)))
        Check ($tag + 'D10') ($ok2 -and (Marker $b) -and (Same-AsDirect $b)) 'pagina successiva senza ricarica'
        # D11 prezzo valido live, non valido col messaggio del server
        $null = Invoke-KsJs $b "(function(){document.getElementById('txtCatalogPriceMin').value='1';document.getElementById('txtCatalogPriceMax').value='500';document.querySelector('.ks-catalog-price-apply').click();return 1;})()"
        $ok = Wait-Js $b ("location.search.indexOf('pmin=1')>=0&&location.search.indexOf('pmax=500')>=0&&" + (Idle $b))
        Check ($tag + 'D11') ($ok -and (Marker $b)) 'prezzo valido senza ricarica'
        $null = Invoke-KsJs $b "(function(){document.getElementById('txtCatalogPriceMin').value='abc';document.querySelector('.ks-catalog-price-apply').click();return 1;})()"
        $ok = Wait-Js $b "document.readyState==='complete'&&!window.__ksMarker&&!!document.getElementById('ksCatalogPriceError')" 60
        Check ($tag + 'D12') $ok 'prezzo non valido: postback normale con il messaggio del server'
        # D13 Aggiungi selezionati dopo uno scambio: arriva nel carrello l'articolo spuntato
        Open-Catalog $b $start
        $null = Invoke-KsJs $b "(function(){var a=document.querySelectorAll('#ksCatalogFiltersPanel a.ks-filter-option[data-ks-batch-key=mr]');var pick=a[1]||a[0];if(pick)pick.click();return 1;})()"
        $ok = Wait-Js $b ("location.search.indexOf('mr=')>=0&&" + (Idle $b))
        $pick = [string](Invoke-KsJs $b "(function(){var cards=document.querySelectorAll('#ksCatalogPage article.card-product[aria-labelledby^=MainContent_lvProdotti]');for(var i=0;i<cards.length;i++){var c=cards[i].querySelector('input[type=checkbox][name$=CheckBox_SelezioneMultipla]:not([disabled])');var q=cards[i].querySelector('input.ks-qty:not([disabled])');if(c&&q){c.checked=true;var h=cards[i].querySelector('a.ks-card-title').getAttribute('href');return h;}}return '';})()")
        $other = [string](Invoke-KsJs $b ("(function(){var f=" + $firstIds + ";return f.length?f[0]:'';})()"))
        if ($ok -and $pick -ne '') {
            $null = Invoke-KsJs $b "document.getElementById('MainContent_btnAggiungiSelezionati').click();1"
            $null = Wait-Js $b "document.readyState==='complete'&&!window.__ksMarker" 60; Start-Sleep -Milliseconds 800
            $null = Invoke-KsJs $b "window.__ksCart=null;fetch('/carrello.aspx',{credentials:'same-origin'}).then(function(r){return r.text();}).then(function(t){window.__ksCart=t;});1"
            $null = Wait-Js $b 'typeof window.__ksCart==="string"' 60
            $id = ($pick -replace '.*[?&]id=([0-9]+).*', '$1')
            $has = [string](Invoke-KsJs $b ("String(window.__ksCart.indexOf('articolo.aspx?id=" + $id + "')>=0||window.__ksCart.indexOf('id=" + $id + "&')>=0)"))
            Check ($tag + 'D13') ($has -eq 'true') ('Aggiungi selezionati dopo un filtro live mette nel carrello l articolo spuntato (' + $pick + ', prima pagina iniziava con ' + $other + ')')
        } else { Check ($tag + 'D13') $false ('preparazione di Aggiungi selezionati non riuscita (filtro ' + $ok + ', scheda ' + $pick + ')') }
    } finally { Stop-KsBrowser $b }

    $m = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        Open-Catalog $m $start
        $null = Invoke-KsJs $m "document.head.appendChild(Object.assign(document.createElement('style'),{textContent:'*{transition:none!important;animation:none!important;scroll-behavior:auto!important}'}));1"
        $null = Invoke-KsJs $m "document.getElementById('filterShop').click();1"; Start-Sleep -Milliseconds 500
        $null = Invoke-KsJs $m "(function(){var b=document.querySelector('#ksCatalogFiltersPanel .canvas-body');b.scrollTop=900;return 1;})()"
        $null = Invoke-KsJs $m "document.querySelector('#ksCatalogFiltersPanel [data-ks-batch-cancel]').click();1"; Start-Sleep -Milliseconds 400
        $null = Invoke-KsJs $m "document.getElementById('filterShop').click();1"; Start-Sleep -Milliseconds 500
        $st = [int](Invoke-KsJs $m "Math.round(document.querySelector('#ksCatalogFiltersPanel .canvas-body').scrollTop)")
        Check ($tag + 'M01') ($st -eq 0) ('il pannello si riapre dall inizio (scrollTop ' + $st + ')')
        $val = [string](Invoke-KsJs $m "(function(){var a=document.querySelectorAll('#ksCatalogFiltersPanel a.ks-filter-option[data-ks-batch-key=mr]');var pick=a[1]||a[0];if(!pick)return '';pick.click();return pick.getAttribute('data-ks-batch-value');})()")
        $ok = Wait-Js $m "/^Mostra [0-9.]+ risultat/.test(document.querySelector('#ksCatalogFiltersPanel [data-ks-batch-apply]').textContent.trim())" 40
        $label = [string](Invoke-KsJs $m "document.querySelector('#ksCatalogFiltersPanel [data-ks-batch-apply]').textContent.trim()")
        $u = [string](Invoke-KsJs $m ("(function(){var u=new URL(location.href);u.searchParams.set('mr','" + $val + "');u.hash='';return u.pathname+u.search;})()"))
        $null = Invoke-KsJs $m ("window.__ksT.direct('" + $u + "')"); $null = Wait-Js $m 'window.__ksDirect!==null&&window.__ksDirect!==undefined' 60
        $tot = [string](Invoke-KsJs $m "window.__ksDirect.total")
        $shown = ($label -replace '[^0-9]', '')
        Check ($tag + 'M02') ($ok -and $tot -ne '' -and $shown -eq $tot) ('pulsante "' + $label + '" con il totale del server (' + $tot + ')')
        $null = Invoke-KsJs $m "document.querySelector('#ksCatalogFiltersPanel [data-ks-batch-apply]').click();1"
        $ok = Wait-Js $m ("location.search.indexOf('mr=" + $val + "')>=0&&" + (Idle $m))
        Start-Sleep -Milliseconds 400
        $closed = [string](Invoke-KsJs $m "String(!document.getElementById('ksCatalogFiltersPanel').classList.contains('show'))")
        Check ($tag + 'M03') ($ok -and (Marker $m) -and $closed -eq 'true' -and (Same-AsDirect $m)) 'Mostra applica senza ricarica e chiude il pannello'
    } finally { Stop-KsBrowser $m }
}

try {
    Sync-Site
    Write-Host ('NOTE prima richiesta al LAB (compilazione)')
    try { $null = Invoke-WebRequest -Uri ($base + $start) -UseBasicParsing -TimeoutSec 180 } catch { }
    Run-Scenario ''
    if ($Mutants -and $repoBytes[$liveJs]) {
        $mutants = @(
            @{ id = 'MU1'; file = $liveJs; from = 'history.pushState('; to = 'void('; expect = 'D03' },
            @{ id = 'MU2'; file = $liveJs; from = 'copyFormFields(doc);'; to = ';'; expect = 'D13' },
            @{ id = 'MU3'; file = $liveJs; from = 'copyNativeCartForm(doc);'; to = ';'; expect = 'D03' },
            @{ id = 'MU4'; file = $liveJs; from = 'reinitialize();'; to = ';'; expect = 'D05' },
            @{ id = 'MU5'; file = $uiJs; from = 'resetPanelScroll();'; to = ';'; expect = 'M01' }
        )
        foreach ($mu in $mutants) {
            if ($MutantFilter -and $mu.id -ne $MutantFilter) { continue }
            $text = $utf8.GetString($repoBytes[$mu.file])
            if ($text.IndexOf($mu.from) -lt 0) { Check $mu.id $false ('mutazione non applicabile: ' + $mu.from); continue }
            Sync-Site; Write-SiteText $mu.file ($text.Replace($mu.from, $mu.to))
            $before = $script:fail; $beforeChecks = $script:checks
            $out = & { Run-Scenario ($mu.id + '-') } 6>&1 | Out-String
            $killed = $out -match ('FAIL ' + $mu.id + '-' + $mu.expect)
            $script:fail = $before; $script:checks = $beforeChecks
            Check $mu.id $killed ('mutazione presa da ' + $mu.expect)
        }
    }
} finally {
    foreach ($f in $files) { Write-Site $f $siteBytes[$f] }
    if (Get-Command Exit-LabSiteTest -ErrorAction SilentlyContinue) { Exit-LabSiteTest }
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'CATALOG_FILTERS_LIVE_FAIL'; exit 1 }
Write-Host 'CATALOG_FILTERS_LIVE_PASS'
