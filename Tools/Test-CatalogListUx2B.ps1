[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 320 e 390, tablet 768 e 1199, desktop 1280).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$EvidenceDirectory = ''
)

# CATALOG-LIST-UX-2B - barra sopra i prodotti del catalogo sotto 1200 px su una riga (04/12/2026).
# Riga 1: "Filtri" (icona e numero dei filtri attivi) + "Ordina"; riga 2: numero dei risultati.
# Viste, "Mostra" e Guida passano nel pannello dei filtri (gli stessi nodi, spostati dallo script, rimessi sopra 1200);
# "Mostra" e bloccata mentre nel pannello ci sono scelte non applicate (il suo postback invierebbe solo parte del lotto);
# senza script la Guida resta nella barra (<noscript>).
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser sulla pagina vera.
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
    $out = $text.Replace(($old -replace "`r`n", "`n"), ($new -replace "`r`n", "`n"))
    if ($out -eq $text) { throw ('MUTATION_NOT_APPLIED=' + $code) }
    return $out
}
function Get-Block([string]$text, [string]$start, [string]$end) {
    $a = $text.IndexOf($start); if ($a -lt 0) { return '' }
    $b = $text.IndexOf($end, $a + $start.Length); if ($b -lt 0) { return '' }
    return $text.Substring($a, $b - $a)
}

# S01 markup: icona propria del pulsante Filtri, numero dal server, sezione "Visualizzazione" nel pannello con le regole della barra
# (classe tf-control-view) e il messaggio del blocco; Guida rimostrata senza script.
function Test-Markup([string]$aspx) {
    $slot = '<div class="ks-filter-display tf-control-view d-xl-none" data-ks-display-slot hidden>'
    return ($aspx.Contains('<svg class="ks-filter-icon"') -and $aspx -notmatch 'icon icon-filter' -and
            $aspx.Contains('<span class="body-md-2 fw-medium">Filtri</span><asp:Literal ID="litFilterCount" runat="server" EnableViewState="false" />') -and
            $aspx.Contains($slot) -and $aspx.Contains('id="ksBatchDisplayHint"') -and $aspx.Contains('data-ks-batch-display-hint hidden>') -and
            $aspx -match '<noscript><style>@media \(max-width: 1199\.98px\) \{ html body #ksCatalogPage #ksCatalogResults \.ks-catalog-guide-link \{ display: inline-flex !important;')
}
# S02 numero dei filtri: lista dei chip senza ricerca e ordinamento, testo per i lettori senza doppioni.
function Test-Count([string]$vb) {
    $f = Get-Block $vb 'Private Sub BindActiveFilters()' 'End Sub'
    # CATALOG-SEARCH-SCOPE-1A: anche il chip dell'ambito ("In: ...") non e un filtro del pannello.
    return ($f.Contains('If item.Key <> "q=" AndAlso item.Key <> "ordinamento=" AndAlso item.Key <> CatalogSearchScopeKey Then filterCount += 1') -and
            $f.Contains('litFilterCount.Text = If(filterCount > 0,') -and $f.Contains('class=""visually-hidden"">, ') -and $f.Contains('" filtri attivi"'))
}
# S03 script: stessi nodi spostati nel pannello sotto 1200 e rimessi al loro posto sopra; avvio prima del dialogo e protetto.
function Test-Move([string]$js) {
    $f = Get-Block $js 'function setupCatalogDisplayOptions() {' "`n  }`n"
    $init = Get-Block $js 'function initCatalogUi() {' "`n  }`n"
    return ($f.Contains("window.matchMedia('(max-width: 1199.98px)')") -and
            $f.Contains("[bar.querySelector('.tf-control-layout'), bar.querySelector('.type-sort-quatity'), bar.querySelector('.ks-catalog-guide-link')]") -and
            $f.Contains('if (inPanel) slot.insertBefore(item.node, hint);') -and
            $f.Contains('else item.mark.parentNode.insertBefore(item.node, item.mark.nextSibling);') -and
            $f.Contains('slot.hidden = !inPanel;') -and
            $init.IndexOf('try { setupCatalogDisplayOptions(); } catch (e) { }') -ge 0 -and
            $init.IndexOf('try { setupCatalogDisplayOptions(); } catch (e) { }') -lt $init.IndexOf('setupMobileOffcanvasFilters();'))
}
# S04 lotto: "Mostra" disabilitata con scelte non applicate e ripristinata alla chiusura del lotto.
function Test-Lock([string]$js) {
    return ($js.Contains("batch.rows = panel.querySelector('[data-ks-display-slot] select');") -and
            $js.Contains('batch.rows.disabled = batch.rowsDisabled || dirty();') -and
            $js.Contains("if (dirty()) batch.rows.setAttribute('aria-describedby', 'ksBatchDisplayHint');") -and
            $js.Contains('if (displayHint) displayHint.hidden = !dirty();') -and
            $js.Contains('batch.rows.disabled = batch.rowsDisabled;') -and $js.Contains('if (displayHint) displayHint.hidden = true;'))
}
# S05 stile: una riga (contenitori trasparenti, ordinamento che si stringe), nodi nascosti nella barra, etichetta Ordina tolta sotto 380.
function Test-Style([string]$css) {
    $m = Get-Block $css '/* CATALOG-LIST-UX-2B' '@media (max-width: 379.98px)'
    return ($m -match '(?s)#ksCatalogPage #ksCatalogResults \.ks-shop-control-summary,\s*#ksCatalogPage #ksCatalogResults \.tf-control-view \{ display: contents !important; \}' -and
            $m -match '#ksCatalogPage #ksCatalogResults \.ks-sort-control \{ order: 2; flex: 1 1 0; width: auto; min-width: 0;' -and
            $m -match '(?s)#ksCatalogPage #ksCatalogResults \.tf-control-layout,\s*#ksCatalogPage #ksCatalogResults \.type-sort-quatity,\s*#ksCatalogPage #ksCatalogResults \.ks-catalog-guide-link \{ display: none !important; \}' -and
            $m.Contains('@media (max-width: 1199.98px) {') -and
            $css -match '@media \(max-width: 379\.98px\) \{\s*#ksCatalogPage #ksCatalogResults \.ks-sort-trigger-label \{ display: none; \}')
}
# S06 versioni nuove di foglio e script del catalogo.
function Test-Versions([string]$aspx) {
    return ($aspx -match 'css/catalog-ui\.css"\) %>\?v=(20261204-catalog-list-ux-2[bc]|20261224-catalog-filters-layout-1a)"' -and $aspx -match 'js/catalog-ui\.js"\) %>\?v=(20261204-catalog-list-ux-2b|20261224-catalog-filters-live-1a)"')
}

$vb = Read-Repo 'articoli.aspx.vb'
$aspx = Read-Repo 'articoli.aspx'
$js = Read-Repo 'Public\assets\keepstore\js\catalog-ui.js'
$css = Read-Repo 'Public\assets\keepstore\css\catalog-ui.css'
Check (Test-Markup $aspx) 'S01 filter icon and count, display section in the panel, guide without script'
Check (Test-Count $vb) 'S02 filter count without search and sort'
Check (Test-Move $js) 'S03 same nodes moved into the panel and back'
Check (Test-Lock $js) 'S04 page size locked while the batch has unapplied choices'
Check (Test-Style $css) 'S05 one row, nodes hidden in the bar'
Check (Test-Versions $aspx) 'S06 new asset versions'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Markup (Mutate $aspx 'class="ks-filter-display tf-control-view d-xl-none"' 'class="ks-filter-display d-xl-none"' 'M01')) 'M01 display section without the bar rules (page size loses its layout)'
    Detected (Test-Lock (Mutate $js 'batch.rows.disabled = batch.rowsDisabled || dirty();' 'batch.rows.disabled = batch.rowsDisabled;' 'M02')) 'M02 page size not locked with unapplied choices'
    Detected (Test-Style (Mutate $css '.tf-control-view { display: contents !important; }' '.tf-control-view { display: flex; }' 'M03')) 'M03 containers not transparent (no single row)'
    Detected (Test-Count (Mutate $vb 'If item.Key <> "q=" AndAlso item.Key <> "ordinamento=" AndAlso item.Key <> CatalogSearchScopeKey Then filterCount += 1' 'If item.Key <> "ordinamento=" AndAlso item.Key <> CatalogSearchScopeKey Then filterCount += 1' 'M04')) 'M04 search counted as a filter'
    Detected (Test-Move (Mutate $js 'else item.mark.parentNode.insertBefore(item.node, item.mark.nextSibling);' 'else { }' 'M05')) 'M05 nodes not put back above 1200'
    Detected (Test-Markup (Mutate $aspx '<noscript><style>@media (max-width: 1199.98px)' '<style>@media (max-width: 1px)' 'M06')) 'M06 guide lost without script'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $probe = @'
(function(){
 function box(e){if(!e||!e.getClientRects().length)return null;var b=e.getBoundingClientRect();return {top:Math.round(b.top+scrollY),left:Math.round(b.left),w:Math.round(b.width),h:Math.round(b.height)};}
 var bar=document.getElementById('ksCatalogResults'), p=document.getElementById('ksCatalogFiltersPanel'), slot=p.querySelector('[data-ks-display-slot]');
 var grid=document.getElementById('gridLayout'), first=grid?grid.firstElementChild:null;
 var rows=document.querySelector('select[id*="Drop_Righe"]');
 return JSON.stringify({w:innerWidth, overflowX:document.documentElement.scrollWidth>innerWidth+1,
  bar:box(bar), filter:box(document.getElementById('filterShop')), sort:box(bar.querySelector('.ks-sort-trigger')), count:box(bar.querySelector('.ks-catalog-result-summary')),
  firstTop:first?Math.round(first.getBoundingClientRect().top+scrollY):0,
  inBar:{views:!!bar.querySelector('.tf-control-layout'), rows:!!bar.querySelector('.type-sort-quatity'), guide:!!bar.querySelector('.ks-catalog-guide-link')},
  inSlot:{views:!!slot.querySelector('.tf-control-layout'), rows:!!slot.querySelector('.type-sort-quatity'), guide:!!slot.querySelector('.ks-catalog-guide-link')},
  slotHidden:slot.hidden, rowsDisabled:rows?rows.disabled:null, badge:(document.querySelector('#filterShop .ks-filter-count')||{}).textContent||'',
  name:(document.getElementById('filterShop').textContent||'').replace(/\s+/g,' ').trim(), cards:grid?grid.querySelectorAll('article.card-product').length:0,
  summary:(bar.querySelector('.ks-catalog-result-summary').textContent||'').replace(/\s+/g,' ').trim(),
  shifts:Math.round((window.__ksShiftSum||0)*10000)/10000, shiftList:(window.__ksShifts||[]).join(' ')});
})()
'@
    # Spostamenti del layout con origine nella barra durante il caricamento (osservatore aggiunto prima degli script della pagina).
    $shiftWatch = "window.__ksShifts=[];try{new PerformanceObserver(function(l){l.getEntries().forEach(function(e){(e.sources||[]).forEach(function(s){var n=s.node;if(n&&n.closest&&n.closest('#ksCatalogResults')){window.__ksShifts.push((n.id||n.nodeName)+'@'+Math.round(e.startTime)+'ms:'+e.value.toFixed(4));window.__ksShiftSum=(window.__ksShiftSum||0)+e.value;}});});}).observe({type:'layout-shift',buffered:true});}catch(e){}"
    function Open-Catalog($b, [string]$path) {
        $null = Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = $shiftWatch }
        Open-KsUrl $b ($BaseUrl + $path) | Out-Null
        Start-Sleep -Seconds 2
        return (([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json)
    }

    foreach ($s in @(@(320, 700, $true), @(390, 844, $true), @(768, 1024, $true), @(1199, 900, $false))) {
        $w = $s[0]
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            $m = Open-Catalog $b 'articoli.aspx?st=2&gr=146'
            Check ($null -ne $m.filter -and $null -ne $m.sort -and [math]::Abs($m.filter.top - $m.sort.top) -le 2 -and $m.count.top -gt $m.sort.top) "L01 $w Filtri and Ordina on one row, results count below"
            Check ($m.bar.h -le 100 -and -not $m.overflowX) "L02 $w bar $($m.bar.h) px (before 230-284 on phones, 122 on tablet), no horizontal scroll"
            Check (-not $m.inBar.views -and -not $m.inBar.rows -and -not $m.inBar.guide -and $m.inSlot.views -and $m.inSlot.rows -and $m.inSlot.guide -and -not $m.slotHidden) "L03 $w views, page size and guide moved into the panel"
            Check ($m.badge -eq '1' -and $m.name -match 'Filtri 1 , 1 filtro attivo|Filtri1, 1 filtro attivo|Filtri 1, 1 filtro attivo') "L04 $w filter button shows the count ('$($m.name)')"
            Check ($m.shifts -lt 0.001) "L05 $w no layout shift from the bar while loading ($($m.shifts) $($m.shiftList))"
            if ($w -eq 390) {
                if ($EvidenceDirectory) { Save-KsScreenshot $b (Join-Path $EvidenceDirectory 'catalog2b-390-bar.png') | Out-Null }
                $m = Open-Catalog $b 'articoli.aspx?st=2'
                Check ($m.badge -eq '' -and $m.name -eq 'Filtri') "L06 390 no count without filters ('$($m.name)')"
                $null = Invoke-KsJs $b "document.getElementById('filterShop').click();1"
                Start-Sleep -Milliseconds 800
                $st = [string](Invoke-KsJs $b @'
(function(){
 var rows=document.querySelector('[data-ks-display-slot] select'), hint=document.getElementById('ksBatchDisplayHint');
 var vis=rows.getClientRects().length>0, h=Math.round(rows.closest('.type-sort-quatity').getBoundingClientRect().height);
 document.querySelector('#ksCatalogFiltersPanel [data-ks-facet="mr"] .ks-filter-option').click();
 var during={disabled:rows.disabled, hint:!hint.hidden, desc:rows.getAttribute('aria-describedby')};
 document.querySelector('[data-ks-batch-cancel]').click();
 return JSON.stringify({vis:vis, h:h, during:during, after:{disabled:rows.disabled, hint:!hint.hidden, desc:rows.getAttribute('aria-describedby')}});
})()
'@) | ConvertFrom-Json
                Check ($st.vis -and $st.h -ge 44) "L07 390 page size visible in the panel with its layout ($($st.h) px)"
                Check ($st.during.disabled -and $st.during.hint -and $st.during.desc -eq 'ksBatchDisplayHint') 'L08 390 page size locked with an unapplied choice, message linked'
                Check (-not $st.after.disabled -and -not $st.after.hint -and $null -eq $st.after.desc) 'L09 390 Annulla unlocks page size'
                # Mostra 24 dal pannello: un postback vero, poi min(24, totale) prodotti.
                $null = Invoke-KsJs $b "document.getElementById('filterShop').click();1"
                Start-Sleep -Milliseconds 600
                $null = Invoke-KsJs $b "(function(){var r=document.querySelector('[data-ks-display-slot] select');r.value='24';r.dispatchEvent(new Event('change',{bubbles:true}));return 1;})()"
                Start-Sleep -Seconds 4
                $null = Wait-KsLoad $b
                $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
                $total = 0; if ($m.summary -match 'di (\d+)') { $total = [int]$Matches[1] }
                Check ($total -gt 24 -and $m.cards -eq [math]::Min(24, $total)) "L10 390 'Mostra 24' from the panel shows $($m.cards) of $total products"
                $null = Invoke-KsJs $b "(function(){var r=document.querySelector('select[id*=""Drop_Righe""]');r.value='12';r.dispatchEvent(new Event('change',{bubbles:true}));return 1;})()"
                Start-Sleep -Seconds 4
                $null = Wait-KsLoad $b
                # Da telefono a desktop senza ricaricare: i nodi tornano nella barra.
                $null = Open-Catalog $b 'articoli.aspx?st=2&gr=146'
                # La scheda di prova e in secondo piano (visibilityState hidden): senza fotogrammi l'evento del cambio di larghezza non arriva.
                $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = 1280; height = 900; deviceScaleFactor = 1; mobile = $false }
                for ($i = 0; $i -lt 20; $i++) {
                    Start-Sleep -Milliseconds 500
                    # Una cattura forza il disegno di un fotogramma, che consegna l'evento del media query.
                    $null = Invoke-KsCdp $b 'Page.captureScreenshot' @{ format = 'jpeg'; quality = 10; clip = @{ x = 0; y = 0; width = 10; height = 10; scale = 1 } }
                    $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
                    if ($m.inBar.views) { break }
                }
                Check ($m.inBar.views -and $m.inBar.rows -and $m.inBar.guide -and $m.slotHidden) "L11 390 -> 1280 views, page size and guide back in the bar (w=$($m.w) bar=$($m.inBar | ConvertTo-Json -Compress) hidden=$($m.slotHidden))"
            }
        } finally { Stop-KsBrowser $b }
    }

    # Desktop 1280: barra come prima (una riga di 68 px, ordinamento a destra), nessuna sezione nel pannello.
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        $m = Open-Catalog $b 'articoli.aspx?st=2&gr=146'
        Check ($m.bar.h -eq 68 -and $m.sort.left -eq 1014 -and $m.sort.top -eq 372 -and $null -eq $m.filter) "L12 1280 bar unchanged ($($m.bar.h) px, sort at $($m.sort.left),$($m.sort.top))"
        Check ($m.inBar.views -and $m.inBar.rows -and $m.inBar.guide -and $m.slotHidden) 'L13 1280 views, page size and guide stay in the bar'
        if ($EvidenceDirectory) { Save-KsScreenshot $b (Join-Path $EvidenceDirectory 'catalog2b-1280-bar.png') | Out-Null }
    } finally { Stop-KsBrowser $b }
}

if ($script:failures -gt 0) { throw ('FAILURES=' + $script:failures) }
Write-Output 'ALL PASS'
