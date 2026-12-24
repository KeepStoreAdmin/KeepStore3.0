[CmdletBinding()]
param([switch]$Mutants, [switch]$SourceOnly, [string]$MutantFilter = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CATALOG-FILTERS-LAYOUT-1A. Colonna dei filtri a sezioni chiare: Reparti/Categorie, Prezzo, "Disponibilita e offerte", Marca,
# Tipo di prodotto, Caratteristiche, Altre caratteristiche, Varianti; valori ordinati per numero (il Tipo di prodotto per l'ordine
# manuale del gestionale, CATALOG-FACET-TYPE-ORDER-1A); una sezione a una sola voce
# che vale tutti i risultati non si mostra (anche sulle pagine di reparto); nomi per il cliente; separatori come ONSUS.
# Prova sul sito LAB (https, 127.0.0.1, porta 18843), sola lettura. Mutazioni (-Mutants) sulla copia LAB, file rimessi alla fine.
# Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$sqlVb = 'App_Code\CatalogBrandFacetSql.vb'
# CATALOG-FACET-TYPE-ORDER-1A (PO, 24/12/2026: "confermo ordine manuale"): il Tipo di prodotto segue l'Ordinamento del gestionale
# (0 o NULL = nessun ordine: in fondo, per numero); a parita di Ordinamento (tipi di categorie diverse) prima i piu frequenti.
# NULL, 0 e negativi valgono "senza ordine" (NULL>0 e NULL, quindi ELSE).
$manualTail = 'order by CASE WHEN `tipologie`.`Ordinamento`>0 THEN 0 ELSE 1 END, CASE WHEN `tipologie`.`Ordinamento`>0 THEN `tipologie`.`Ordinamento` ELSE 0 END, `Numero` DESC, `tipologie`.`Descrizione`, `varticolibase`.`TipologieId`'
$tmp = [IO.Path]::GetTempPath()
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
function Invoke-Sql([string]$sql, [switch]$Write) {
    $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
    try {
        if ($Write) { return @(& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f -Write) }
        return @(& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f)
    } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}
# Fixture temporanea sul LAB (due tipi, provati nella pagina di ricerca, che non va in cache): messa una volta per giro e tolta alla fine
# (il client SQL del LAB ha un solo lucchetto per tutte le sessioni: poche chiamate). Valori originali salvati qui, NULL distinto da 0;
# rimessi alla fine o all'avvio successivo se un giro si e interrotto. Il file si cancella solo dopo averli riletti dal database.
$fixtureFile = Join-Path $tmp 'ks-facet-type-order-fixture.txt'
$script:typeOrd = @{}; $script:fxBig = ''; $script:fxSmall = ''
function Read-TypeRows([object[]]$lines) { $h = @{}; foreach ($line in $lines) { if ([string]$line -match '^([0-9]+)\s+(NULL|-?[0-9]+)$') { $h[$matches[1]] = $matches[2] } }; return $h }
$typeSelect = 'SELECT id, COALESCE(CAST(Ordinamento AS CHAR),''NULL'') AS o FROM tipologie'
function Restore-TypeFixture {
    if (-not (Test-Path -LiteralPath $fixtureFile)) { return $true }
    $want = @{}
    foreach ($line in [IO.File]::ReadAllLines($fixtureFile)) { if ($line -match '^([0-9]+)=(NULL|-?[0-9]+)$') { $want[$matches[1]] = $matches[2] } }
    $sql = (@($want.Keys | ForEach-Object { 'UPDATE tipologie SET Ordinamento=' + $want[$_] + ' WHERE id=' + $_ + ';' }) -join "`n") + "`n" + $typeSelect + ' WHERE id IN (' + (@($want.Keys) -join ',') + ');'
    $got = Read-TypeRows (Invoke-Sql $sql -Write)
    foreach ($k in $want.Keys) { if (-not $got.ContainsKey($k) -or $got[$k] -ne $want[$k]) { return $false } }
    Remove-Item -LiteralPath $fixtureFile -Force
    return $true
}
function Set-TypeFixture([string]$bigId, [string]$smallId) {
    if ($script:fxBig) { return $true }
    if (-not ($script:typeOrd.ContainsKey($bigId) -and $script:typeOrd.ContainsKey($smallId))) { return $false }
    [IO.File]::WriteAllLines($fixtureFile, [string[]]@(($bigId + '=' + $script:typeOrd[$bigId]), ($smallId + '=' + $script:typeOrd[$smallId])))
    $got = Read-TypeRows (Invoke-Sql ('UPDATE tipologie SET Ordinamento=0 WHERE id=' + $bigId + '; UPDATE tipologie SET Ordinamento=NULL WHERE id=' + $smallId + '; ' + $typeSelect + ' WHERE id IN (' + $bigId + ',' + $smallId + ');') -Write)
    if ($got[$bigId] -ne '0' -or $got[$smallId] -ne 'NULL') { return $false }
    $script:typeOrd[$bigId] = '0'; $script:typeOrd[$smallId] = 'NULL'; $script:fxBig = $bigId; $script:fxSmall = $smallId
    return $true
}
$css = 'Public\assets\keepstore\css\catalog-ui.css'
$files = @('articoli.aspx', 'articoli.aspx.vb', $sqlVb, $css)
$fail = 0; $checks = 0
function Check([string]$id, [bool]$ok, [string]$text) { $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }
function Read-Repo([string]$rel) { $p = Join-Path $root $rel; if (-not (Test-Path -LiteralPath $p)) { return '' }; return [IO.File]::ReadAllText($p) }

# ---------------- sorgente ----------------
$vb = Read-Repo 'articoli.aspx.vb'; $aspx = Read-Repo 'articoli.aspx'; $sql = Read-Repo $sqlVb; $cssText = Read-Repo $css
Check 'S01' (([regex]::Matches($sql, ' order by `Numero` DESC')).Count -eq 3 -and $sql.Contains($manualTail)) 'Marca, Caratteristiche e Altre caratteristiche per numero; Tipo di prodotto per ordine manuale (CATALOG-FACET-TYPE-ORDER-1A)'
Check 'S02' ($vb -match 'HideUselessSingleValueFacets\(Me\.dpProdotti\.TotalRowCount\)' -and $vb -match 'Handles DataList1\.ItemDataBound') 'regola della voce unica dopo il totale'
$iPrice = $aspx.IndexOf('ID="pnlCatalogPriceFilter"'); $iAvail = $aspx.IndexOf('ks-facet-availability'); $iFilters = $aspx.IndexOf('ID="ksFilters"')
Check 'S03' ($iPrice -gt 0 -and $iAvail -gt $iPrice -and $iFilters -gt $iAvail) 'Prezzo e Disponibilita prima di ksFilters nel DOM'
Check 'S04' ($aspx -match '>Tipo di prodotto<' -and $aspx -match '>Caratteristiche<' -and $aspx -match '>Altre caratteristiche<' -and $aspx -notmatch '>Sottogruppi<') 'nomi per il cliente'
if ($SourceOnly) { Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail); if ($fail) { Write-Host 'CATALOG_FILTERS_LAYOUT_FAIL'; exit 1 }; Write-Host 'CATALOG_FILTERS_LAYOUT_PASS'; exit 0 }

# ---------------- sito LAB ----------------
$repoBytes = @{}; foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
$siteBytes = @{}; foreach ($f in $files) { $siteBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
if (-not (Restore-TypeFixture)) { Write-Host ('FIXTURE_NON_RIPRISTINATA: valori originali in ' + $fixtureFile); exit 1 }
$script:typeOrd = Read-TypeRows (Invoke-Sql ($typeSelect + ';'))
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$base = 'https://www.taikun.it:18843'
function Write-Site([string]$rel, [byte[]]$bytes) {
    $p = Join-Path $SitePath $rel
    if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($p)) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) }
}
function Sync-Site { foreach ($f in $files) { Write-Site $f $repoBytes[$f] } }

$helpers = @'
(function(){
window.__ksL={
 secs:function(){var c=document.querySelector('#ksCatalogFiltersPanel .canvas-body');if(!c)return[];return Array.prototype.filter.call(c.querySelectorAll('.widget-facet'),function(s){return s.offsetParent!==null&&s.querySelector('.facet-title');}).filter(function(s){return !s.parentElement.closest('.widget-facet');});},
 title:function(s){var t=s.querySelector('.facet-title');return t?t.textContent.trim().replace(/\s+/g,' '):'';},
 titles:function(){return this.secs().map(this.title).join('|');},
 total:function(){var n=document.querySelector('#ksCatalogPage [data-ks-result-total]');return n?parseInt(n.getAttribute('data-ks-result-total'),10):-1;},
 tpItems:function(){return Array.prototype.map.call(document.querySelectorAll('#ksCatalogFiltersPanel [data-ks-facet=tp] .ks-filter-option'),function(a){var m=/[?&]tp=([0-9]+)/.exec(a.getAttribute('href')||'');var n=a.querySelector('small');return (m?m[1]:'?')+':'+(n?(parseInt(n.textContent,10)||0):0);}).join(',');},
 lists:function(){return Array.prototype.map.call(document.querySelectorAll('#ksCatalogFiltersPanel [data-ks-facet]'),function(s){var nums=Array.prototype.map.call(s.querySelectorAll('.ks-filter-option small'),function(m){return parseInt(m.textContent,10)||0;});return {key:s.getAttribute('data-ks-facet'),nums:nums,active:s.querySelectorAll('.ks-filter-option.active').length,parent:s.querySelectorAll('.ks-filter-parent').length};});},
 sorted:function(){return this.lists().filter(function(l){return l.key!=='tp';}).every(function(l){for(var i=1;i<l.nums.length;i++){if(l.nums[i]>l.nums[i-1])return false;}return true;});},
 useless:function(){var t=this.total();return this.lists().filter(function(l){return l.nums.length===1&&l.nums[0]>=t&&l.active===0&&l.parent===0;}).map(function(l){return l.key;}).join(',');},
 nav:function(){var d=document.querySelector('#ksCatalogFiltersPanel .ks-facet-nav');if(!d)return 'none';return this.title(d)+':'+(d.hasAttribute('open')?'open':'closed')+':'+(/Altri reparti/.test(d.textContent)?'altri':'')+':'+(d.querySelector('.ks-taxonomy-disclosure-sectors[open]')?'altriopen':'');}
};
return 1;})()
'@
function Wait-Js($b, [string]$expr, [int]$sec = 40) { for ($i = 0; $i -lt ($sec * 5); $i++) { try { if ([string](Invoke-KsJs $b $expr) -eq 'true') { return $true } } catch { }; Start-Sleep -Milliseconds 200 }; return $false }
function Open-Catalog($b, [string]$path) { Open-KsUrl $b ($base + $path) | Out-Null; $null = Wait-Js $b "document.readyState==='complete'" 90; $null = Invoke-KsJs $b $helpers }
function Js($b, [string]$expr) { return [string](Invoke-KsJs $b $expr) }
$order = @('Reparti', 'Categorie', 'Prezzo', 'Disponibilit', 'Marca', 'Tipo di prodotto', 'Caratteristiche', 'Altre caratteristiche', 'Varianti')
# Sul telefono la sezione Reparti/Categorie non e nel pannello (catalog-filters-ui.css: c'e "Esplora i reparti" sopra i risultati).
function Test-Order([string]$titles, [switch]$Phone) {
    $parts = @($titles -split '\|' | Where-Object { $_ })
    if ($Phone) { $parts = @('Reparti') + $parts }
    if ($parts.Count -lt 3) { return $false }
    if ($parts[0] -ne 'Reparti' -and $parts[0] -ne 'Categorie') { return $false }
    if ($parts[1] -ne 'Prezzo' -or -not $parts[2].StartsWith('Disponibilit')) { return $false }
    $last = -1
    foreach ($p in $parts) {
        $idx = -1; for ($i = 0; $i -lt $order.Count; $i++) { if ($p.StartsWith($order[$i])) { $idx = $i } }
        if ($idx -lt 0 -or $idx -lt $last) { return $false }
        $last = $idx
    }
    return $true
}

# Tipo di prodotto: ogni voce non precede la successiva secondo (ordine manuale presente, Ordinamento, -numero). Ordinamento letto
# dal database LAB (sola lettura). Servono almeno 4 voci e almeno due Ordinamento diversi, altrimenti la prova non dice nulla.
function Test-TypeOrder([string]$id, [string]$items, [string]$where) {
    $list = @($items -split ',' | Where-Object { $_ -match '^[0-9]+:[0-9]+$' })
    if ($list.Count -lt 4) { Check $id $false ('Tipo di prodotto con almeno 4 voci (' + $where + '): ' + $items); return }
    $ord = @{}
    foreach ($it in $list) { $k = $it.Split(':')[0]; if ($script:typeOrd.ContainsKey($k)) { $v = $script:typeOrd[$k]; $ord[$k] = $(if ($v -eq 'NULL') { 0 } else { [int]$v }) } }
    $keys = @($list | ForEach-Object { $p = $_.Split(':'); $o = if ($ord.ContainsKey($p[0])) { $ord[$p[0]] } else { -999 }; ,@($(if ($o -gt 0) { 0 } else { 1 }), $(if ($o -gt 0) { $o } else { 0 }), - [int]$p[1], $o) })
    $bad = @(); $distinct = @{}
    for ($i = 0; $i -lt $keys.Count; $i++) {
        $distinct[[string]$keys[$i][3]] = 1
        if ($keys[$i][3] -eq -999) { $bad += ('id ' + $list[$i] + ' senza Ordinamento letto') }
        if ($i -gt 0) {
            $a = $keys[$i - 1]; $c = $keys[$i]
            $le = ($a[0] -lt $c[0]) -or ($a[0] -eq $c[0] -and ($a[1] -lt $c[1] -or ($a[1] -eq $c[1] -and $a[2] -le $c[2])))
            if (-not $le) { $bad += ($list[$i - 1] + '(o' + $a[3] + ') prima di ' + $list[$i] + '(o' + $c[3] + ')') }
        }
    }
    Check $id ($bad.Count -eq 0 -and $distinct.Count -ge 2) ('Tipo di prodotto nell ordine manuale (' + $where + ', ' + $list.Count + ' voci, ' + $distinct.Count + ' valori di Ordinamento): ' + (($bad | Select-Object -First 3) -join '; '))
}

# -Only: per una mutazione basta arrivare al controllo che la prende (stesse pagine e stessi controlli fino a li).
function Invoke-Scenario([string]$Only = '') {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        Open-Catalog $b '/articoli.aspx?q=mouse'
        $t = Js $b 'window.__ksL.titles()'
        Check 'D01' (Test-Order $t) ('ordine delle sezioni con q=mouse: ' + $t)
        Check 'D02' ((Js $b "(function(){var s=window.__ksL.secs().filter(function(x){return window.__ksL.title(x)==='Prezzo'})[0];return !!s&&s.querySelector('.facet-title').getBoundingClientRect().top<900;})()") -eq 'true') 'Prezzo nella prima schermata (q=mouse)'
        Check 'D03' ((Js $b 'window.__ksL.sorted()') -eq 'true') 'valori di Marca, Caratteristiche e Altre caratteristiche ordinati per numero (q=mouse)'
        # D17: il tipo piu numeroso a 0 e uno con pochi articoli a NULL: devono andare in fondo, prima quello con piu articoli.
        $items = @((Js $b 'window.__ksL.tpItems()') -split ',' | Where-Object { $_ -match '^[0-9]+:[0-9]+$' })
        $byCount = @($items | Sort-Object { [int]$_.Split(':')[1] } -Descending)
        if ($byCount.Count -ge 4) {
            $bigId = $(if ($script:fxBig) { $script:fxBig } else { $byCount[0].Split(':')[0] }); $smallId = $(if ($script:fxSmall) { $script:fxSmall } else { $byCount[$byCount.Count - 1].Split(':')[0] })
            Check 'D17a' (Set-TypeFixture $bigId $smallId) ('fixture sul LAB: tipo ' + $bigId + ' a 0, tipo ' + $smallId + ' a NULL')
            Open-Catalog $b '/articoli.aspx?q=mouse'
            $after = Js $b 'window.__ksL.tpItems()'
            $list = @($after -split ',' | Where-Object { $_ })
            $tail = ($list | Select-Object -Last 2 | ForEach-Object { $_.Split(':')[0] }) -join ','
            Check 'D17b' ($tail -eq ($bigId + ',' + $smallId)) ('tipi senza ordine in fondo, prima il piu numeroso: ' + $tail + ' atteso ' + $bigId + ',' + $smallId)
            Test-TypeOrder 'D17' $after 'q=mouse con fixture'
        } else { Check 'D17' $false ('q=mouse: Tipo di prodotto con almeno 4 voci: ' + ($items -join ',')) }
        Check 'D04' ((Js $b 'window.__ksL.nav()').StartsWith('Reparti:closed:')) ('Reparti chiusi in una ricerca: ' + (Js $b 'window.__ksL.nav()'))
        Check 'D05' ((Js $b "(function(){var t=document.querySelector('#ksCatalogFiltersPanel [data-ks-facet] .facet-title');var cs=getComputedStyle(t);var s=t.closest('.widget-facet');var ss=getComputedStyle(s);return cs.fontSize==='16px'&&cs.fontWeight==='600'&&ss.borderLeftWidth==='0px'&&ss.borderTopWidth==='1px';})()") -eq 'true') 'titolo 16 px/600, nessun riquadro, linea di separazione'
        if ($Only -in @('D03', 'D04', 'D05', 'D17')) { return }
        Check 'D06' ((Js $b 'window.__ksL.useless()') -eq '') 'nessuna sezione a voce unica che vale tutto (q=mouse)'
        $tp = Js $b "(function(){var a=document.querySelector('#ksCatalogFiltersPanel [data-ks-facet=tp] .ks-filter-option');return a?a.getAttribute('href'):''})()"
        Open-Catalog $b '/articoli.aspx?q=pen+drive'
        Check 'D07' ((Test-Order (Js $b 'window.__ksL.titles()')) -and (Js $b 'window.__ksL.sorted()') -eq 'true') 'ordine e valori con q=pen drive'
        Open-Catalog $b '/articoli.aspx?q=mouse&mr=19'
        Check 'D08' ((Js $b 'window.__ksL.total()') -eq '1' -and (Js $b 'window.__ksL.useless()') -eq '' -and (Js $b "!!document.querySelector('#ksCatalogFiltersPanel [data-ks-facet=mr] .ks-filter-option.active')") -eq 'true') 'ricerca con un risultato: voce unica nascosta, marca scelta visibile'
        # Voce scelta mai nascosta: il tipo dell'unico articolo (dalle briciole della sua scheda), scelto, resta visibile.
        $null = Invoke-KsJs $b "(function(){window.__ksTp='';var a=Array.prototype.filter.call(document.querySelectorAll('#ksCatalogPage article.card-product a'),function(x){return x.href.indexOf('articolo')>=0})[0];if(!a)return 0;fetch(a.href,{credentials:'same-origin'}).then(function(r){return r.text()}).then(function(h){var m=/[?&;]tp=([0-9]+)/.exec(h);window.__ksTp=m?m[1]:'none';});return 1})()"
        $null = Wait-Js $b "window.__ksTp!==''" 30
        $tpId = Js $b 'window.__ksTp'
        Check 'D16' ($tpId -match '^[0-9]+$') ('tipo dell unico articolo letto dalla scheda: ' + $tpId)
        if ($tpId -match '^[0-9]+$') {
            Open-Catalog $b ('/articoli.aspx?q=mouse&mr=19&tp=' + $tpId)
            Check 'D15' ((Js $b 'window.__ksL.total()') -eq '1' -and (Js $b "!!document.querySelector('#ksCatalogFiltersPanel [data-ks-facet=tp] .ks-filter-option.active')") -eq 'true') 'tipo scelto visibile anche se e l unica voce'
        }
        if ($Only -eq 'D15') { return }
        Open-Catalog $b '/articoli.aspx?st=1'
        $nav = Js $b 'window.__ksL.nav()'
        Check 'D09' ((Test-Order (Js $b 'window.__ksL.titles()')) -and $nav -eq 'Categorie:open:altri:') ('reparto: Categorie aperte, Altri reparti chiusi: ' + $nav)
        Check 'D10' ((Js $b 'window.__ksL.sorted()') -eq 'true' -and (Js $b 'window.__ksL.useless()') -eq '') 'reparto: valori per numero, nessuna voce unica inutile'
        # I due tipi della fixture esclusi: questa pagina puo rispondere dalla cache (120 s) con i valori di prima.
        $real = @((Js $b 'window.__ksL.tpItems()') -split ',' | Where-Object { $_ -and $_.Split(':')[0] -notin @($script:fxBig, $script:fxSmall) }) -join ','
        Test-TypeOrder 'D18' $real 'st=1'
        $cts = @((Js $b "Array.prototype.map.call(document.querySelectorAll('#ksCatalogFiltersPanel .ks-facet-nav .ks-category-nav-sublink'),function(a){return a.getAttribute('href')}).join(' ')") -split ' ' | Where-Object { $_ })
        Check 'D11' ($cts.Count -gt 0 -and $cts[0] -match 'ct=') ('link alle categorie nella sezione: ' + $cts.Count)
        # Pagina del reparto: le marche da un solo articolo portano a pagine con un risultato, dove le sezioni a voce unica
        # che valgono tutto ci sono (sul LAB del 23/12 st=1&mr=31 ha Tipo di prodotto con una voce sola). Se ne provano fino a 6.
        Open-Catalog $b '/articoli.aspx?st=1'
        $ones = @((Js $b "Array.prototype.filter.call(document.querySelectorAll('#ksCatalogFiltersPanel [data-ks-facet=mr] .ks-filter-option'),function(x){var m=x.querySelector('small');return m&&m.textContent.trim()==='1';}).slice(0,6).map(function(a){return a.getAttribute('href')}).join(' ')") -split ' ' | Where-Object { $_ })
        Check 'D12' ($ones.Count -gt 0) ('reparto: marche da un solo articolo: ' + $ones.Count)
        $bad = @()
        foreach ($one in $ones) {
            Open-Catalog $b ('/' + ($one -replace '#.*$', '').TrimStart('/'))
            $u = Js $b 'window.__ksL.useless()'
            if ((Js $b 'window.__ksL.total()') -ne '1' -or $u -ne '') { $bad += ($one + ' ' + $u) }
        }
        if ($ones.Count -gt 0) { Check 'D13' ($bad.Count -eq 0) ('reparto con un risultato: voci uniche nascoste ' + ($bad -join '; ')) }
        if ($Only -eq 'D13') { return }
        # Chip con il nome per il cliente.
        if ($tp) {
            Open-Catalog $b ('/' + ($tp -replace '#.*$', '').TrimStart('/'))
            Check 'D14' ((Js $b "Array.prototype.some.call(document.querySelectorAll('#ksCatalogPage .ks-applied-filter'),function(a){return /Tipo di prodotto/.test(a.textContent)})") -eq 'true') 'chip del filtro attivo: Tipo di prodotto'
        }
    } finally { Stop-KsBrowser $b }

    $m = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844
    try {
        Open-Catalog $m '/articoli.aspx?q=mouse'
        $null = Invoke-KsJs $m "(function(){var b=document.getElementById('filterShop');if(b)b.click();return 1})()"
        $null = Wait-Js $m "document.body.classList.contains('ks-catalog-filters-open')" 10
        Check 'M01' (Test-Order (Js $m 'window.__ksL.titles()') -Phone) ('telefono: stesso ordine nel pannello: ' + (Js $m 'window.__ksL.titles()'))
        Check 'M02' ((Js $m 'document.documentElement.scrollWidth<=window.innerWidth') -eq 'true') 'telefono 390: nessuno scorrimento orizzontale'
    } finally { Stop-KsBrowser $m }
    $n = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 320 -Height 700
    try {
        Open-Catalog $n '/articoli.aspx?st=1'
        Check 'M03' ((Js $n 'document.documentElement.scrollWidth<=window.innerWidth') -eq 'true') 'telefono 320: nessuno scorrimento orizzontale'
    } finally { Stop-KsBrowser $n }
}

$mutantTable = [ordered]@{
    'MU1' = @{ File = $sqlVb; Old = 'order by `Numero` DESC, `Marche`.`Descrizione`'; New = 'order by `Marche`.`Ordinamento`, `Marche`.`Descrizione`'; Expect = 'D03' }
    'MU6' = @{ File = $sqlVb; Old = $manualTail; New = 'order by `Numero` DESC, `tipologie`.`Descrizione`, `varticolibase`.`TipologieId`'; Expect = 'D17' }
    'MU7' = @{ File = $sqlVb; Old = $manualTail; New = 'order by CASE WHEN `tipologie`.`Ordinamento`>0 THEN `tipologie`.`Ordinamento` ELSE 0 END, `Numero` DESC, `tipologie`.`Descrizione`, `varticolibase`.`TipologieId`'; Expect = 'D17' }
    'MU8' = @{ File = $sqlVb; Old = $manualTail; New = 'order by CASE WHEN `tipologie`.`Ordinamento`>0 THEN 0 ELSE 1 END, `tipologie`.`Ordinamento`, `Numero` DESC, `tipologie`.`Descrizione`, `varticolibase`.`TipologieId`'; Expect = 'D17' }
    'MU2' = @{ File = 'articoli.aspx.vb'; Old = 'HideUselessSingleValueFacets(Me.dpProdotti.TotalRowCount)'; New = 'Dim ksNoHide As Integer = Me.dpProdotti.TotalRowCount'; Expect = 'D13' }
    'MU3' = @{ File = 'articoli.aspx.vb'; Old = 'If FacetIdsFromQuery(key).Count > 0 Then Exit Sub'; New = 'If False Then Exit Sub'; Expect = 'D15' }
    'MU4' = @{ File = 'articoli.aspx.vb'; Old = 'Dim navOpen As Boolean = String.IsNullOrWhiteSpace(Convert.ToString(Request.QueryString("q")))'; New = 'Dim navOpen As Boolean = True'; Expect = 'D04' }
    'MU5' = @{ File = $css; Old = 'font-size: 16px; /* LAYOUT-1A titolo */'; New = 'font-size: 15px; /* LAYOUT-1A titolo */'; Expect = 'D05' }
}

try {
    Sync-Site
    Write-Host 'NOTE prima richiesta al LAB (compilazione)'
    try { Invoke-Scenario } catch { Check 'X00' $false ('errore dello scenario: ' + $_.Exception.Message) }
    if ($Mutants) {
        $before = $script:fail
        foreach ($k in $mutantTable.Keys) {
            if ($MutantFilter -and $k -notlike $MutantFilter) { continue }
            $mu = $mutantTable[$k]
            $text = $utf8.GetString($repoBytes[$mu.File])
            $count = ([regex]::Matches($text, [regex]::Escape($mu.Old))).Count
            if ($count -ne 1) { Check $k $false ('mutazione non applicabile (' + $count + ')'); continue }
            Sync-Site
            Write-Site $mu.File ($utf8.GetBytes($text.Replace($mu.Old, $mu.New)))
            $saveFail = $script:fail; $saveChecks = $script:checks
            $out = & { Invoke-Scenario -Only $mu.Expect } 6>&1 | Out-String
            $killed = $out -match ('FAIL ' + $mu.Expect + ' ')
            $script:fail = $saveFail; $script:checks = $saveChecks
            Check $k $killed ('mutazione presa da ' + $mu.Expect)
        }
    }
} finally {
    foreach ($f in $files) { Write-Site $f $siteBytes[$f] }
    Check 'X01' (Restore-TypeFixture) 'fixture tolta: Ordinamento riletto uguale all originale'
    if (Get-Command Exit-LabSiteTest -ErrorAction SilentlyContinue) { Exit-LabSiteTest }
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'CATALOG_FILTERS_LAYOUT_FAIL'; exit 1 }
Write-Host 'CATALOG_FILTERS_LAYOUT_PASS'
