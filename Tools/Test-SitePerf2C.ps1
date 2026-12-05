[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (1280 e 390 px, anonimo, nessuna aggiunta al carrello).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    # Fotografia della stable (da prendere PRIMA di copiare i file del task sul LAB) e confronto.
    [string]$CaptureBaseline = '',
    [string]$BaselineFile = '',
    # Tetti misurati su articoli.aspx?disponibile=1 (stable: HTML 854.687 B, ViewState 106.524 caratteri).
    [int]$MaxHtmlBytes = 700000,
    [int]$MaxViewState = 80000
)

# SITE-PERF-2C1 - pannello Filtri del catalogo piu leggero (05/12/2026).
# I quattro DataList dei filtri (marche, tipologie, gruppi, sottogruppi) avevano 48-56 spazi di rientro su ogni riga
# del modello (circa 200 KB su 550 voci, il server online non comprime) e tenevano le parti dinamiche di ogni voce
# nel ViewState (URL, descrizioni). Ora: modello senza rientro (a capo conservato, tag <a> su una riga, nessuno spazio
# dopo <span>: catalog-ui.js legge span.firstChild e cerca in textContent) e EnableViewState="false" sui soli quattro
# DataList (si rilegano a ogni richiesta, anche sul postback; ksFilters con le tendine resta con il ViewState).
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

$Lists = @(@{ Id = 'DataList2'; Ds = 'sdsMarche'; Key = 'mr' }, @{ Id = 'DataList3'; Ds = 'sdsTipologie'; Key = 'tp' },
           @{ Id = 'DataList1'; Ds = 'sdsGruppo'; Key = 'gr' }, @{ Id = 'DataList4'; Ds = 'sdsSottogruppo'; Key = 'sg' })
function Get-Template([string]$aspx, [string]$id) {
    $m = [regex]::Match($aspx, '<asp:DataList ID="' + $id + '"[^>]*>\s*<ItemTemplate>(?<t>[\s\S]*?)</ItemTemplate>')
    if (-not $m.Success) { return $null }
    return $m.Groups['t'].Value
}
# Le righe del modello, senza spazi ai bordi: devono restare quelle di oggi (stessi tag e attributi, stesso ordine).
function Expected-Lines([string]$k) {
    return @(
        '<fieldset class="fieldset-item">',
        ('<a class=''ks-filter-option link<%# If(ThemeManager.CatalogFilterSelected("' + $k + '", Container.DataItem), " active", FacetParentCss("' + $k + '", Container.DataItem)) %>''<%# If(ThemeManager.CatalogFilterSelected("' + $k + '", Container.DataItem), " aria-current=""true""", "") %> href=''<%# ThemeManager.CatalogFilterUrl("' + $k + '", Container.DataItem) %>'' data-ks-batch-key="' + $k + '" data-ks-batch-value=''<%# ThemeManager.CatalogFilterId("' + $k + '", Container.DataItem) %>''>'),
        ('<span><%# Server.HtmlEncode(Convert.ToString(Eval("descrizione"))) %><%# FacetContextHtml(Container.DataItem) %></span><%# FacetParentNote("' + $k + '", Container.DataItem) %>'),
        '<small><%# If(UiData.HasColumn(Container.DataItem, "Numero"), Eval("Numero"), "") %></small>',
        '</a>',
        '</fieldset>')
}
# S01 ViewState spento sui quattro DataList con EnableViewState (non ViewStateMode, che Test-SitePerf2A conta),
#     mai sul pannello ksFilters (tendine e casella lette sul postback).
function Test-ViewState([string]$aspx) {
    foreach ($l in $Lists) {
        $tag = [regex]::Match($aspx, '<asp:DataList ID="' + $l.Id + '"[^>]*>').Value
        if ($tag -ne ('<asp:DataList ID="' + $l.Id + '" runat="server" DataSourceID="' + $l.Ds + '" RepeatLayout="Flow" CssClass="ks-filter-list" EnableViewState="false">')) { return $false }
    }
    $panel = [regex]::Match($aspx, '<asp:Panel ID="ksFilters"[^>]*>').Value
    return ($panel -eq '<asp:Panel ID="ksFilters" runat="server">' -and -not $aspx.Contains('<asp:DataList ID="DataList1" runat="server" DataSourceID="sdsGruppo" RepeatLayout="Flow" CssClass="ks-filter-list" ViewStateMode'))
}
# S02 modelli senza rientro: ogni riga inizia senza spazi, righe uguali a quelle di oggi, a capo fra le righe.
function Test-Templates([string]$aspx) {
    foreach ($l in $Lists) {
        $t = Get-Template $aspx $l.Id
        if ($null -eq $t) { return $false }
        $lines = @($t.Split("`n") | Where-Object { $_.Trim() -ne '' })
        $exp = Expected-Lines $l.Key
        if ($lines.Count -ne $exp.Count) { return $false }
        for ($i = 0; $i -lt $exp.Count; $i++) { if ($lines[$i] -cne $exp[$i]) { return $false } }
        if ($t -match '[ \t]{2,}' -or $t -match '\n[ \t]') { return $false }
    }
    return $true
}

$aspx = Read-Repo 'articoli.aspx'
Check (Test-ViewState $aspx) 'S01 ViewState spento sui quattro DataList dei filtri, ksFilters invariato'
Check (Test-Templates $aspx) 'S02 modelli dei filtri senza rientro, righe e tag invariati'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-ViewState (Mutate $aspx 'DataSourceID="sdsTipologie" RepeatLayout="Flow" CssClass="ks-filter-list" EnableViewState="false">' 'DataSourceID="sdsTipologie" RepeatLayout="Flow" CssClass="ks-filter-list">' 'M01')) 'M01 tipologie di nuovo nel ViewState'
    Detected (Test-Templates (Mutate $aspx "`n<fieldset class=""fieldset-item"">`n<a class='ks-filter-option link<%# If(ThemeManager.CatalogFilterSelected(""mr""" "`n        <fieldset class=""fieldset-item"">`n<a class='ks-filter-option link<%# If(ThemeManager.CatalogFilterSelected(""mr""" 'M02')) 'M02 rientro rimesso nel modello delle marche'
    Detected (Test-Templates (Mutate $aspx '<span><%# Server.HtmlEncode(Convert.ToString(Eval("descrizione"))) %><%# FacetContextHtml(Container.DataItem) %></span><%# FacetParentNote("gr"' '<span> <%# Server.HtmlEncode(Convert.ToString(Eval("descrizione"))) %><%# FacetContextHtml(Container.DataItem) %></span><%# FacetParentNote("gr"' 'M03')) 'M03 spazio dopo <span> (span.firstChild vuoto, Scelti senza nomi)'
    Detected (Test-ViewState (Mutate $aspx 'DataSourceID="sdsSottogruppo" RepeatLayout="Flow" CssClass="ks-filter-list" EnableViewState="false">' 'DataSourceID="sdsSottogruppo" RepeatLayout="Flow" CssClass="ks-filter-list" ViewStateMode="Disabled">' 'M04')) 'M04 ViewStateMode al posto di EnableViewState'
    Detected (Test-Templates (Mutate $aspx 'href=''<%# ThemeManager.CatalogFilterUrl("sg", Container.DataItem) %>''' 'href=''<%# ThemeManager.CatalogFilterUrl("tp", Container.DataItem) %>''' 'M05')) 'M05 href dei sottogruppi alterato'
    Detected (Test-ViewState (Mutate $aspx '<asp:Panel ID="ksFilters" runat="server">' '<asp:Panel ID="ksFilters" runat="server" EnableViewState="false">' 'M06')) 'M06 ViewState spento su tutto il pannello (tendine perse sul postback)'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    # Firma del pannello: voci (chiave, valore, href, classe, aria-current, testo normalizzato), riquadri (aperto,
    # stato del server, riepilogo), numero di figli degli elenchi, ViewState, errore del prezzo, messaggio dell'aggiunta.
    $sigJs = @'
JSON.stringify((function(){
  function n(s){return String(s||'').replace(/\s+/g,' ').trim()}
  var p=document.getElementById('ksCatalogFiltersPanel'); if(!p) return {none:true};
  return {
    items:[].slice.call(p.querySelectorAll('a.ks-filter-option[data-ks-batch-key]')).filter(function(a){return /^(mr|tp|gr|sg)$/.test(a.getAttribute('data-ks-batch-key'))}).map(function(a){return [a.getAttribute('data-ks-batch-key'),a.getAttribute('data-ks-batch-value'),a.getAttribute('href'),a.className,a.getAttribute('aria-current')||'',n(a.textContent)].join('|')}),
    facets:[].slice.call(p.querySelectorAll('details.ks-facet-details')).map(function(d){var s=d.querySelector('summary');return [d.id,d.hasAttribute('open'),d.getAttribute('data-ks-server-active')||'',n(s&&s.textContent),d.querySelectorAll('a.ks-filter-option').length].join('|')}),
    lists:[].slice.call(p.querySelectorAll('.ks-filter-list')).map(function(l){return l.id+':'+l.querySelectorAll('a').length}),
    vs:(document.getElementById('__VIEWSTATE')||{value:''}).value.length,
    priceErr:!!document.getElementById('ksCatalogPriceError'),
    fb:n((document.getElementById('MainContent_lblMultiSelectFeedback')||{}).textContent),
    err:(window.__e||[]).length
  };
})())
'@
    # Geometria delle prime voci di ogni elenco (a 390 dopo aver aperto il pannello).
    $geoJs = "JSON.stringify([].slice.call(document.querySelectorAll('#ksCatalogFiltersPanel .ks-filter-list')).map(function(l){var a=[].slice.call(l.querySelectorAll('a.ks-filter-option')).slice(0,3);return l.id+':'+a.map(function(x){var r=x.getBoundingClientRect();return Math.round(r.width)+'x'+Math.round(r.height)}).join(',')}))"
    # Ricerca nei filtri (catalog-ui.js, campo di ricerca dei riquadri con piu di 8 voci): voci visibili per alcune parole.
    $searchJs = @'
JSON.stringify((function(){
  var out=[];
  [].slice.call(document.querySelectorAll('#ksCatalogFiltersPanel details.ks-facet-details')).forEach(function(d){
    var s=d.querySelector('input[type=search]'); if(!s) return;
    ['a','ce','1','zz'].forEach(function(q){
      s.value=q; s.dispatchEvent(new Event('input',{bubbles:true}));
      out.push(d.id+':'+q+':'+d.querySelectorAll('.ks-facet-item-hidden').length);
    });
    s.value=''; s.dispatchEvent(new Event('input',{bubbles:true}));
  });
  return out;
})())
'@
    $pages = @('articoli.aspx?disponibile=1', 'articoli.aspx?st=11', 'articoli.aspx?q=cavo', 'articoli.aspx?st=16&ct=86', 'articoli.aspx?st=11&mr=391')
    $postPages = @('articoli.aspx?disponibile=1', 'articoli.aspx?q=cavo', 'articoli.aspx?st=16&ct=86')
    function Sig($b) { return ([string](Invoke-KsJs $b $sigJs) | ConvertFrom-Json) }
    function Open-Page($b, [string]$u) { Open-KsUrl $b ($BaseUrl + $u) | Out-Null; Start-Sleep -Milliseconds 2500 }
    function Post-Wait($b, [string]$js) { $null = Invoke-KsJs $b $js; Start-Sleep -Seconds 1; Wait-KsLoad $b; Start-Sleep -Seconds 2 }
    $priceJs = "(function(){document.getElementById('txtCatalogPriceMin').value='500';document.getElementById('txtCatalogPriceMax').value='10';document.getElementById('MainContent_btnCatalogPriceApply').click();return 1})()"
    $addJs = "(function(){document.getElementById('MainContent_btnAggiungiSelezionati').click();return 1})()"
    $openPanelJs = "(function(){var t=document.getElementById('filterShop');if(t)t.click();return 1})()"
    function Norm($s) { return ($s | Select-Object items, facets, lists | ConvertTo-Json -Compress -Depth 4) }

    $shot = [ordered]@{}
    foreach ($w in @(1280, 390)) {
        if ($w -eq 390) { $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Mobile -Width 390 } else { $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900 }
        try {
            $null = Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = "window.__e=[];window.addEventListener('error',function(e){window.__e.push(e.message)});" }
            foreach ($p in $pages) {
                Open-Page $b $p
                $s = Sig $b
                $shot["$w|GET|$p"] = (Norm $s)
                if ($w -eq 390) { $null = Invoke-KsJs $b $openPanelJs; Start-Sleep -Milliseconds 800 }
                $shot["$w|GEO|$p"] = [string](Invoke-KsJs $b $geoJs)
                $shot["$w|SEARCH|$p"] = [string](Invoke-KsJs $b $searchJs)
                if (-not $CaptureBaseline) { Check ($s.err -eq 0) ("LAB $w $p nessun errore JavaScript " + $s.err) }
            }
            if ($w -eq 1280) {
                foreach ($p in $postPages) {
                    # POST senza redirect: prezzo minimo oltre il massimo (errore del prezzo) e aggiunta multipla senza spunte.
                    Open-Page $b $p; Post-Wait $b $priceJs
                    $s = Sig $b; $shot["POST-PRICE|$p"] = (Norm $s); $shot["POST-PRICE-OK|$p"] = [string]$s.priceErr
                    Open-Page $b $p; Post-Wait $b $addJs
                    $s = Sig $b; $shot["POST-ADD|$p"] = (Norm $s); $shot["POST-ADD-OK|$p"] = [string]($s.fb -like 'Seleziona almeno*')
                }
            }
        } finally { Stop-KsBrowser $b }
    }
    if ($CaptureBaseline) {
        $shot | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 $CaptureBaseline
        Write-Output ('BASELINE_WRITTEN ' + $shot.Count)
        exit 0
    }

    # Byte e ViewState (curl, come un telefono senza compressione).
    $tmp = [IO.Path]::GetTempFileName()
    try {
        $hostPort = ([Uri]$BaseUrl).Authority
        $code = & curl.exe -s -k --noproxy '*' --resolve ($hostPort + ':127.0.0.1') -o $tmp -w '%{http_code}' ($BaseUrl + 'articoli.aspx?disponibile=1')
        $html = [IO.File]::ReadAllText($tmp)
        $bytes = (Get-Item $tmp).Length
        $vs = [regex]::Match($html, 'id="__VIEWSTATE" value="([^"]*)"').Groups[1].Value.Length
        Check ($code -eq '200' -and $bytes -le $MaxHtmlBytes) ("LAB HTML di ?disponibile=1 <= ${MaxHtmlBytes} B: " + $bytes + ' (stable 854.687)')
        Check ($vs -gt 0 -and $vs -le $MaxViewState) ("LAB ViewState di ?disponibile=1 <= ${MaxViewState}: " + $vs + ' (stable 106.524)')
    } finally { Remove-Item $tmp -ErrorAction SilentlyContinue }

    $base = $null
    if ($BaselineFile) { $base = Get-Content -Raw -Encoding UTF8 $BaselineFile | ConvertFrom-Json }
    foreach ($k in $shot.Keys) {
        if ($k -like 'POST-*-OK|*') { Check ($shot[$k] -eq 'True') ("LAB $k esito del POST mostrato"); continue }
        if ($null -eq $base) { continue }
        $want = [string]$base.$k
        if ($k -like 'POST-*|articoli.aspx?st=16&ct=86') {
            # Sulla stable il POST su una pagina con elenchi vuoti puo lasciare un riquadro vuoto (Visible dal ViewState):
            # il confronto giusto e con il GET della stessa pagina.
            $want = [string]$base.('1280|GET|articoli.aspx?st=16&ct=86')
        }
        Check ($shot[$k] -eq $want) ("LAB $k uguale alla stable" + $(if ($shot[$k] -ne $want) { ': ' + $shot[$k].Substring(0, [Math]::Min(300, $shot[$k].Length)) } else { '' }))
    }
    # I POST mostrano le stesse voci del GET della stessa pagina.
    foreach ($p in $postPages) {
        foreach ($kind in @('POST-PRICE', 'POST-ADD')) {
            $g = ($shot["1280|GET|$p"] | ConvertFrom-Json); $q = ($shot["$kind|$p"] | ConvertFrom-Json)
            Check ((ConvertTo-Json @($g.items) -Compress) -eq (ConvertTo-Json @($q.items) -Compress) -and @($q.items).Count -gt 0) ("LAB $kind $p voci uguali al GET (" + @($q.items).Count + ')')
            Check ((ConvertTo-Json @($g.lists) -Compress) -eq (ConvertTo-Json @($q.lists) -Compress)) ("LAB $kind $p elenchi uguali al GET")
        }
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'SITE_PERF_2C_PASS'
