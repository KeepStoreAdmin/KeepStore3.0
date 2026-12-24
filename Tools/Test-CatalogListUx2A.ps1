[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (desktop 1280, telefono emulato 320 e 390).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$EvidenceDirectory = ''
)

# CATALOG-LIST-UX-2A - menu laterale del catalogo (04/12/2026).
# Sezioni in riquadri che si aprono e chiudono (<details> scritte dal server), titolo con il numero delle scelte e, a sezione chiusa,
# i loro nomi; la tipologia del gruppo scelto e il gruppo del sottogruppo scelto in evidenza (percorso della scelta, voluto dal PO);
# nomi ripetuti con il genitore accanto; Gruppi per id (prima uniti per descrizione: il link filtrava solo il primo id);
# elenchi lunghi accorciati a 8 voci con "Mostra tutte (N)" e ricerca nell'elenco.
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

# S01 Gruppi per id: una riga per gruppo, l'id del link e quello del conteggio coincidono (prima GROUP_CONCAT dava "12|34" e il link teneva 12).
function Test-GroupsById([string]$vb) {
    # SITE-CATALOG-FACET-LISTINO-1A: le SQL delle facet stanno in App_Code/CatalogBrandFacetSql.vb; la pagina chiama la funzione della facet.
    $q = Get-Block $vb 'Private Const GruppiHead' 'Private Const SottogruppiFilter'
    return ($q -ne '' -and $q -notmatch 'GROUP_CONCAT' -and $q -match '"select `varticolibase`\.`GruppiId` AS `GruppiId`,' -and
            $q -match 'group by `varticolibase`\.`GruppiId`, `Gruppi`\.`Descrizione`, `Gruppi`\.`Ordinamento`')
}
# S02 nomi ripetuti: genitore e numero di omonimi in Tipologie, Gruppi e Sottogruppi; alias del genitore mai "id" (l'helper cerca prima "id").
function Test-Context([string]$vb) {
    $q = Get-Block $vb 'Private Const TipologieFilter' 'Private ReadOnly AdmittedResidue'
    $ok = ([regex]::Matches($q, 'MIN\(`ks_contesto`\.`Descrizione`\) AS `ContestoDescrizione`,COUNT\(\*\) OVER \(PARTITION BY `[A-Za-z]+`\.`Descrizione`\) AS `OmonimiNumero`')).Count -eq 3
    $joins = $q.Contains('LEFT JOIN `categorie` `ks_contesto` ON `ks_contesto`.`id` = `tipologie`.`CategorieId`') -and
             $q.Contains('LEFT JOIN `tipologie` `ks_contesto` ON `ks_contesto`.`id` = `Gruppi`.`IdPadre`') -and
             $q.Contains('LEFT JOIN `Gruppi` `ks_contesto` ON `ks_contesto`.`id` = `SottoGruppi`.`IdPadre`')
    $f = Get-Block $vb 'Protected Function FacetContextHtml' 'End Function'
    return ($ok -and $joins -and $q -notmatch ' AS `id`' -and $f.Contains('If omonimi < 2 OrElse contesto = "" Then Return String.Empty') -and $f.Contains('HttpUtility.HtmlEncode(contesto)'))
}
# S03 sezioni a elenco come <details> del server con titolo invariato (span.facet-title) e stato accanto; limite del tema tolto.
function Test-Sections([string]$aspx, [string]$vb) {
    $ok = $true
    foreach ($p in @(@('facetMarche', 'mr', 'Marca', 'Mr'), @('facetTipologie', 'tp', 'Tipo di prodotto', 'Tp'), @('facetGruppi', 'gr', 'Caratteristiche', 'Gr'), @('facetSottogruppi', 'sg', 'Altre caratteristiche', 'Sg'))) {  # CATALOG-FILTERS-LAYOUT-1A: nomi per il cliente
        $re = '<details id="' + $p[0] + '" runat="server" class="[^"]*ks-facet-box ks-facet-details ks-facet-list" data-ks-facet="' + $p[1] + '">\n\s*<summary class="ks-facet-summary"><span class="facet-title title-sidebar fw-semibold">' + $p[2] + '</span><asp:Literal ID="litFacetState' + $p[3] + '" runat="server" EnableViewState="false" /></summary>'
        if ($aspx -notmatch $re) { $ok = $false }
    }
    return ($ok -and $aspx -notmatch 'has-loadmore|btnBrandLoadMore' -and $vb -notmatch 'btnBrandLoadMore' -and
            ([regex]::Matches($aspx, 'FacetParentCss\("(?:mr|tp|gr|sg)", Container\.DataItem\)')).Count -eq 4 -and
            ([regex]::Matches($aspx, 'FacetParentNote\("(?:mr|tp|gr|sg)", Container\.DataItem\)')).Count -eq 4 -and
            ([regex]::Matches($aspx, '<details class="ks-facet-details" open>')).Count -eq 2)
}
# S04 apertura dal server: scelta attiva, genitore evidenziato, Marche/Tipologie o elenco corto; titolo attivo e riassunto delle scelte.
function Test-OpenRule([string]$vb) {
    $f = Get-Block $vb 'Private Sub ApplyFacetState(' 'End Sub'
    return ($f.Contains('Dim isOpen As Boolean = chosen.Count > 0 OrElse hasParent OrElse key = "mr" OrElse key = "tp" OrElse itemCount <= FacetShortListLimit') -and
            $f.Contains('section.Attributes("open") = "open"') -and $f.Contains('" ks-facet-active"') -and $f.Contains('"Scelti: "') -and
            $f.Contains("data-ks-facet-count data-ks-server='") -and $f.Contains('HttpUtility.HtmlAttributeEncode(chosenText)'))
}
# S05 genitori: query parametrica (al massimo 50 id interi) su IdPadre, sottogruppo -> gruppo -> tipologia; mai il genitore se e gia scelto.
function Test-Parents([string]$vb) {
    $l = Get-Block $vb 'Private Function LookupCatalogParentIds(' 'End Function'
    $e = Get-Block $vb 'Private Sub EnsureFacetParents()' 'End Sub'
    $i = Get-Block $vb 'Private Function IsFacetParent(' 'End Function'
    return ($l.Contains('"@pid" & i.ToString(CultureInfo.InvariantCulture)') -and $l.Contains('ExecuteQueryGetDataReader("IdPadre", safeTable, "WHERE id IN (') -and
            $l.Contains('Math.Min(ids.Count, FacetParentLookupLimit)') -and $e.Contains('LookupCatalogParentIds("SottoGruppi", FacetIdsFromQuery("sg"))') -and
            $e.Contains('LookupCatalogParentIds("Gruppi", groups)') -and $i.Contains('If ThemeManager.CatalogFilterSelected(key, dataItem) Then Return False'))
}
# S06 script: elenchi corti (scelte e genitori sempre visibili), ricerca senza name con Invio bloccato, stato del lotto ridipinto e ripristinato.
function Test-Script([string]$js) {
    return ($js.Contains("function keep(item) { return !!item.querySelector('.ks-filter-option.active, .ks-filter-option.ks-filter-parent'); }") -and
            $js.Contains("search.addEventListener('keydown', function (ev) { if (ev.key === 'Enter') ev.preventDefault(); });") -and
            $js -notmatch "search\.name|search\.setAttribute\('name'" -and $js.Contains('var FACET_SHORT_LIMIT = 8;') -and
            $js.Contains("if (typeof paintFacetStates === 'function') paintFacetStates(batch.values);") -and
            $js.Contains("if (typeof restoreFacetStates === 'function') restoreFacetStates();") -and
            $js -notmatch 'expandSelectedBrandFacet|addSearchToFilter' -and $js.Contains('    setupFacetLists();'))
}
# S07 stile: voce nascosta davvero (la riga e display:contents), scelte e genitori nel colore d'accento leggibile dell'azienda.
function Test-Style([string]$css) {
    return ($css -match '(?s)#ksCatalogPage \.widget-facet \.fieldset-item\.ks-facet-item-hidden \{\s*display: none !important;' -and
            $css -match '(?s)#ksCatalogPage \.widget-facet \.ks-filter-option\.active,\s*#ksCatalogPage \.widget-facet \.ks-filter-option\.ks-filter-parent \{\s*color: var\(--ks-accent-text, #B8001F\);' -and
            $css -match '(?s)#ksCatalogPage \.ks-facet-details\[open\] > \.ks-facet-summary \.ks-facet-chosen \{\s*display: none;' -and
            $css -match '(?s)\.ks-facet-details > \.ks-facet-summary \{[^}]*min-height: 44px;')
}
# S08 versioni nuove di foglio e script del catalogo.
function Test-Versions([string]$aspx) {
    return ($aspx -match 'css/catalog-ui\.css"\) %>\?v=(20261204-catalog-list-ux-2[abc]|20261224-catalog-filters-layout-1a)"' -and $aspx -match 'js/catalog-ui\.js"\) %>\?v=(20261204-catalog-list-ux-2[ab]|20261224-filters-panel-counts-1a)"')
}

$vb = Read-Repo 'articoli.aspx.vb'
$aspx = Read-Repo 'articoli.aspx'
$js = Read-Repo 'Public\assets\keepstore\js\catalog-ui.js'
$css = Read-Repo 'Public\assets\keepstore\css\catalog-ui.css'
$facetSql = Read-Repo 'App_Code\CatalogBrandFacetSql.vb'
Check (Test-GroupsById $facetSql) 'S01 groups one row per id'
Check ((Test-Context ($facetSql + $vb)) -and $vb -match 'Me\.sdsGruppo\.SelectCommand = CatalogBrandFacetSql\.BuildGruppiCommand\(') 'S02 repeated names carry their parent'
Check (Test-Sections $aspx $vb) 'S03 list sections are server details, theme limit removed'
Check (Test-OpenRule $vb) 'S04 open rule, active title and chosen summary'
Check (Test-Parents $vb) 'S05 parents of the chosen group/subgroup'
Check (Test-Script $js) 'S06 short lists, search, batch state'
Check (Test-Style $css) 'S07 hidden items, accent colour, summary'
Check (Test-Versions $aspx) 'S08 new asset versions'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-GroupsById (Mutate $facetSql '"select `varticolibase`.`GruppiId` AS `GruppiId`,' '"select GROUP_CONCAT(DISTINCT `varticolibase`.`GruppiId` SEPARATOR ''|'') AS `GruppiId`,' 'M01')) 'M01 groups merged again (composite id)'
    Detected (Test-Script (Mutate $js "item.querySelector('.ks-filter-option.active, .ks-filter-option.ks-filter-parent')" "item.querySelector('.ks-filter-option.ks-filter-parent')" 'M02')) 'M02 chosen item hidden beyond the eighth'
    Detected (Test-Script (Mutate $js "      if (typeof restoreFacetStates === 'function') restoreFacetStates();`n" '' 'M03')) 'M03 Annulla does not restore the summary'
    Detected (Test-Context (Mutate ($facetSql + $vb) 'AS `ContestoDescrizione`,COUNT(*) OVER (PARTITION BY `Gruppi`' 'AS `id`,COUNT(*) OVER (PARTITION BY `Gruppi`' 'M04')) 'M04 parent alias named id'
    Detected (Test-Script (Mutate $js "if (ev.key === 'Enter') ev.preventDefault();" "if (ev.key === 'Escape') ev.preventDefault();" 'M05')) 'M05 Enter in the search submits the page'
    Detected (Test-OpenRule (Mutate $vb 'Dim isOpen As Boolean = chosen.Count > 0 OrElse hasParent OrElse' 'Dim isOpen As Boolean = hasParent OrElse' 'M06')) 'M06 section with a choice can start closed'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $probe = @'
(function(){
 var p=document.getElementById('ksCatalogFiltersPanel'), body=p.querySelector('.canvas-body');
 var out={w:innerWidth, overflowX:document.documentElement.scrollWidth>innerWidth+1, panel:Math.round(p.getBoundingClientRect().height), body:body?body.scrollHeight:0, pipes:document.querySelectorAll('[data-ks-batch-value*="|"]').length, sections:[]};
 p.querySelectorAll('.ks-facet-list[data-ks-facet]').forEach(function(s){
   var items=s.querySelectorAll('.ks-filter-list .fieldset-item'), vis=Array.from(items).filter(function(i){return i.getClientRects().length>0;}).length;
   var t=s.querySelector('.facet-title'), more=s.querySelector('.ks-facet-more'), sum=s.querySelector('summary').getBoundingClientRect();
   out.sections.push({k:s.getAttribute('data-ks-facet'), open:s.open, n:items.length, vis:vis, more:more&&!more.hidden?more.textContent:'', search:!!s.querySelector('.ks-facet-search'), color:getComputedStyle(t).color, active:s.classList.contains('ks-facet-active'), sumH:Math.round(sum.height), chosen:(s.querySelector('[data-ks-facet-chosen]')||{}).textContent||'', count:(s.querySelector('[data-ks-facet-count]')||{}).textContent||'',
     parentsHidden:Array.from(s.querySelectorAll('.ks-filter-parent, .ks-filter-option.active')).filter(function(a){return s.open&&a.getClientRects().length===0;}).length});
 });
 return JSON.stringify(out);
})()
'@
    function Get-Section($m, [string]$k) { return @($m.sections | Where-Object { $_.k -eq $k })[0] }

    # Desktop 1280: settore Informatica (prima 8.768 px di pannello).
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?st=2') | Out-Null
        Start-Sleep -Seconds 2
        $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
        Check ($m.panel -le 3200) "L01 1280 panel $($m.panel) px (before 8768)"
        Check ($m.pipes -eq 0) 'L02 1280 no composite filter value'
        $mr = Get-Section $m 'mr'; $gr = Get-Section $m 'gr'
        Check ($mr.open -and $mr.vis -eq 8 -and $mr.more -match '^Mostra tutte \(\d+\)$' -and $mr.search) "L03 1280 brands: 8 of $($mr.n) shown, '$($mr.more)', search box"
        Check (-not $gr.open -and $gr.sumH -ge 44) "L04 1280 groups start closed (no choice, $($gr.n) items), title target $($gr.sumH) px"
        $r = [string](Invoke-KsJs $b @'
(function(){
 var s=document.querySelector('#ksCatalogFiltersPanel [data-ks-facet="mr"]'), q=s.querySelector('.ks-facet-search'), before=location.href;
 q.value='zzzzqq'; q.dispatchEvent(new Event('input',{bubbles:true}));
 var empty=s.querySelector('.ks-facet-empty').textContent, vis0=Array.from(s.querySelectorAll('.fieldset-item')).filter(function(i){return i.getClientRects().length>0;}).length;
 var ev=new KeyboardEvent('keydown',{key:'Enter',bubbles:true,cancelable:true}); q.dispatchEvent(ev);
 q.value=''; q.dispatchEvent(new Event('input',{bubbles:true}));
 s.querySelector('.ks-facet-more').click();
 var all=Array.from(s.querySelectorAll('.fieldset-item')).filter(function(i){return i.getClientRects().length>0;}).length;
 return JSON.stringify({empty:empty, vis0:vis0, prevented:ev.defaultPrevented, all:all, n:s.querySelectorAll('.fieldset-item').length, name:q.hasAttribute('name'), same:location.href===before});
})()
'@) | ConvertFrom-Json
        Check ($r.empty -eq 'Nessuna voce trovata' -and $r.vis0 -eq 0 -and $r.prevented -and -not $r.name -and $r.same) 'L05 1280 search filters, says when nothing matches, Enter does not submit'
        Check ($r.all -eq $r.n) "L06 1280 'Mostra tutte' shows all $($r.n) brands"
        $null = Invoke-KsJs $b "document.querySelector('#ksCatalogFiltersPanel [data-ks-facet=""gr""] > summary').focus();1"
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyDown'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; text = "`r" }
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13 }
        Start-Sleep -Milliseconds 300
        Check ([string](Invoke-KsJs $b "String(document.querySelector('#ksCatalogFiltersPanel [data-ks-facet=""gr""]').open)") -eq 'true') 'L07 1280 Enter on the title opens the section'
        if ($EvidenceDirectory) { Save-KsScreenshot $b (Join-Path $EvidenceDirectory 'catalog2a-1280-st2.png') | Out-Null }

        # Sottogruppo scelto (SVGA Integrata del gruppo Cpu Intel i3): gruppo e tipologia genitori in evidenza, titolo attivo.
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?st=2&sg=33') | Out-Null
        Start-Sleep -Seconds 2
        $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
        $sg = Get-Section $m 'sg'; $gr = Get-Section $m 'gr'; $tp = Get-Section $m 'tp'
        $parents = [string](Invoke-KsJs $b "Array.from(document.querySelectorAll('#ksCatalogFiltersPanel .ks-filter-parent')).map(function(a){return a.getAttribute('data-ks-batch-key')+':'+getComputedStyle(a).color;}).join(',')")
        Check ($parents -match 'gr:' -and $parents -match 'tp:' -and $parents -notmatch 'rgb\(0, 0, 0\)|rgb\(33, 37, 41\)') "L08 1280 parent group and type highlighted ($parents)"
        Check ($sg.active -and $sg.count -eq '(1)' -and $sg.color -ne 'rgb(0, 0, 0)' -and $gr.open -and $tp.open -and $gr.parentsHidden -eq 0 -and $tp.parentsHidden -eq 0) "L09 1280 active title $($sg.count) $($sg.color), parent sections open and visible"
        $null = Invoke-KsJs $b "document.querySelector('#ksCatalogFiltersPanel [data-ks-facet=""sg""] > summary').click();1"
        Start-Sleep -Milliseconds 300
        $chosen = [string](Invoke-KsJs $b "(function(){var c=document.querySelector('#ksCatalogFiltersPanel [data-ks-facet=""sg""] [data-ks-facet-chosen]');return c.getClientRects().length>0?c.textContent:'';})()")
        Check ($chosen -eq 'Scelti: SVGA Integrata') "L10 1280 closed section still shows the choice ($chosen)"
        if ($EvidenceDirectory) { Save-KsScreenshot $b (Join-Path $EvidenceDirectory 'catalog2a-1280-sg33.png') | Out-Null }
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?st=2') | Out-Null
        Start-Sleep -Seconds 2
        $dup = [string](Invoke-KsJs $b "Array.from(document.querySelectorAll('#ksCatalogFiltersPanel [data-ks-facet=""sg""] .ks-filter-option > span')).filter(function(s){return s.firstChild&&s.firstChild.textContent.trim()==='SVGA Integrata';}).map(function(s){var c=s.querySelector('.ks-filter-context');return c?c.textContent:'';}).join('|')")
        $dups = @($dup -split '\|')
        Check ($dups.Count -ge 2 -and @($dups | Where-Object { $_ -eq '' }).Count -eq 0 -and @($dups | Select-Object -Unique).Count -eq $dups.Count) "L11 1280 repeated subgroup names carry distinct parents ($dup)"
    } finally { Stop-KsBrowser $b }

    # Telefono 390 e 320: pannello a lotti, stato del titolo durante la scelta e dopo Annulla.
    foreach ($s in @(@(390, 844), @(320, 700))) {
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile
        try {
            Open-KsUrl $b ($BaseUrl + 'articoli.aspx?st=2') | Out-Null
            Start-Sleep -Seconds 2
            $null = Invoke-KsJs $b "document.getElementById('filterShop').click();1"
            Start-Sleep -Milliseconds 800
            $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
            $w = $s[0]
            Check (-not $m.overflowX) "L12 $w no horizontal scroll with the panel open"
            Check ($m.body -le 4200) "L13 $w panel content $($m.body) px (before 10237)"
            if ($w -eq 390) {
                $st = [string](Invoke-KsJs $b @'
(function(){
 var s=document.querySelector('#ksCatalogFiltersPanel [data-ks-facet="mr"]'), a=s.querySelector('.ks-filter-option');
 a.click();
 var during={count:s.querySelector('[data-ks-facet-count]').textContent, active:s.classList.contains('ks-facet-active'), chosen:s.querySelector('[data-ks-facet-chosen]').textContent};
 document.querySelector('[data-ks-batch-cancel]').click();
 var after={count:s.querySelector('[data-ks-facet-count]').textContent, hidden:s.querySelector('[data-ks-facet-count]').hidden, active:s.classList.contains('ks-facet-active')};
 return JSON.stringify({during:during, after:after});
})()
'@) | ConvertFrom-Json
                Check ($st.during.count -eq '(1)' -and $st.during.active -and $st.during.chosen -match '^Scelti: ') "L14 390 batch choice shows $($st.during.count) and '$($st.during.chosen)'"
                Check ($st.after.count -eq '' -and $st.after.hidden -and -not $st.after.active) 'L15 390 Annulla restores the section title'
                if ($EvidenceDirectory) { Save-KsScreenshot $b (Join-Path $EvidenceDirectory 'catalog2a-390-panel.png') | Out-Null }
            }
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { throw ('FAILURES=' + $script:failures) }
Write-Output 'ALL PASS'
