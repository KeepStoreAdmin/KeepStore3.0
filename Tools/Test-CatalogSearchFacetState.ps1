[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (1280 e 390 px, anonimo, nessuna aggiunta al carrello).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/'
)

# SITE-PERF-2C2 - ricerca nel catalogo: stato dei riquadri dei filtri e "Solo disponibili" (06/12/2026).
# Con la ricerca (q) i filtri laterali si legano tardi (lvProdotti_PreRender -> BindDeferredCatalogSideFilters), quando il
# PreRender ha gia superato il pannello ksFilters invisibile: i DataListN_PreRender non giravano (riquadro scelto chiuso,
# senza "(n) Scelti:", riquadri vuoti visibili) e nemmeno CheckBox.OnPreRender (togliere "Solo disponibili" non aveva effetto).
# Ora ApplyFacetSection e comune ai PreRender e a ApplyDeferredCatalogSideFilterState, chiamato subito dopo il binding differito.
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
function Body([string]$vb, [string]$signature) {
    $i = $vb.IndexOf($signature)
    if ($i -lt 0) { return '' }
    $j = $vb.IndexOf('End Sub', $i)
    return $vb.Substring($i, $j - $i)
}

$Pairs = @(
    @{ Sub = 'Protected Sub DataList1_PreRender('; Call = 'ApplyFacetSection(Me.DataList1, Me.facetGruppi, Me.litFacetStateGr, "gr", "Gruppi")' },
    @{ Sub = 'Protected Sub DataList2_PreRender('; Call = 'ApplyFacetSection(Me.DataList2, Me.facetMarche, Me.litFacetStateMr, "mr", "Marche")' },
    @{ Sub = 'Protected Sub DataList3_PreRender('; Call = 'ApplyFacetSection(Me.DataList3, Me.facetTipologie, Me.litFacetStateTp, "tp", "tipologie")' },
    @{ Sub = 'Protected Sub DataList4_PreRender('; Call = 'ApplyFacetSection(Me.DataList4, Me.facetSottogruppi, Me.litFacetStateSg, "sg", "SottoGruppi")' }
)
# S01 i quattro PreRender e lo stato differito usano le stesse coppie elenco/riquadro/titolo/chiave/tabella.
function Test-Sections([string]$vb) {
    $deferred = Body $vb 'Private Sub ApplyDeferredCatalogSideFilterState()'
    foreach ($p in $Pairs) {
        if (-not (Body $vb $p.Sub).Contains($p.Call)) { return $false }
        if (-not $deferred.Contains($p.Call)) { return $false }
    }
    $section = Body $vb 'Private Sub ApplyFacetSection('
    return ($section.Contains('list.Visible = (count > 0)') -and $section.Contains('section.Visible = (count > 0)') -and
            $section.Contains('ApplyFacetState(section, stateLiteral, key, tableName, count)'))
}
# S02 lo stato differito gira subito DOPO il binding differito e registra "Solo disponibili" per il postback.
function Test-Deferred([string]$vb) {
    $pre = Body $vb 'Protected Sub lvProdotti_PreRender('
    $deferred = Body $vb 'Private Sub ApplyDeferredCatalogSideFilterState()'
    return ($pre.Contains("BindDeferredCatalogSideFilters()`n                ApplyDeferredCatalogSideFilterState()") -and
            $deferred.Contains('Page.RegisterRequiresPostBack(CheckBox_Disponibile)') -and
            $deferred.Contains('CheckBox_Disponibile.Visible AndAlso CheckBox_Disponibile.Enabled'))
}

$vb = Read-Repo 'articoli.aspx.vb'
Check (Test-Sections $vb) 'S01 stesse regole dei riquadri nei PreRender e dopo il binding differito'
Check (Test-Deferred $vb) 'S02 stato applicato dopo il binding differito, Solo disponibili registrata per il postback'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Deferred (Mutate $vb "BindDeferredCatalogSideFilters()`n                ApplyDeferredCatalogSideFilterState()" 'BindDeferredCatalogSideFilters()' 'M01')) 'M01 stato differito non applicato'
    Detected (Test-Deferred (Mutate $vb "BindDeferredCatalogSideFilters()`n                ApplyDeferredCatalogSideFilterState()" "ApplyDeferredCatalogSideFilterState()`n                BindDeferredCatalogSideFilters()" 'M02')) 'M02 stato applicato prima del binding (riquadri tutti nascosti)'
    $m3 = (Mutate $vb 'Me.facetTipologie, Me.litFacetStateTp, "tp"' 'Me.facetTipologie, Me.litFacetStateGr, "tp"' 'M03')
    Detected (Test-Sections $m3) 'M03 titoli di tipologie e gruppi scambiati'
    Detected (Test-Sections ($vb.Replace('Me.litFacetStateTp, "tp", "tipologie")', 'Me.litFacetStateTp, "tp", "Tipologie")'))) 'M04 Tipologie con la maiuscola (Scelti vuoto)'
    Detected (Test-Sections (Mutate $vb 'section.Visible = (count > 0)' 'section.Visible = True' 'M05')) 'M05 riquadri vuoti visibili'
    Detected (Test-Deferred (Mutate $vb 'Page.RegisterRequiresPostBack(CheckBox_Disponibile)' 'CheckBox_Disponibile.Checked = CheckBox_Disponibile.Checked' 'M06')) 'M06 Solo disponibili non registrata (spunta non toglibile)'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    # Regola dello stato di ogni riquadro, dal DOM: chiave scelta nell'URL, voci, genitori evidenziati, titolo.
    $ruleJs = @'
JSON.stringify((function(){
  function n(s){return String(s||'').replace(/\s+/g,' ').trim()}
  var sp=new URLSearchParams(location.search), bad=[], seen=[];
  [].slice.call(document.querySelectorAll('#ksCatalogFiltersPanel details.ks-facet-details[data-ks-facet]')).forEach(function(d){
    var k=d.getAttribute('data-ks-facet'), items=d.querySelectorAll('a.ks-filter-option').length;
    var chosen=(sp.get(k)||'').split(/[|,]/).filter(Boolean).length;
    var parent=!!d.querySelector('a.ks-filter-option.ks-filter-parent');
    var wantOpen=chosen>0||parent||k==='mr'||k==='tp'||items<=8;
    var c=d.querySelector('[data-ks-facet-count]'), ch=d.querySelector('[data-ks-facet-chosen]');
    var ct=c?n(c.getAttribute('data-ks-server')):'', cht=ch?n(ch.getAttribute('data-ks-server')):'';
    seen.push(k+':'+items+':'+d.open+':'+d.getAttribute('data-ks-server-active')+':'+ct+':'+cht);
    if(items===0) bad.push(k+' vuoto');
    if(d.open!==wantOpen) bad.push(k+' open='+d.open);
    if(d.getAttribute('data-ks-server-active')!==(chosen>0?'1':'0')) bad.push(k+' server-active='+d.getAttribute('data-ks-server-active'));
    if(chosen>0&&(ct!=='('+chosen+')'||cht.indexOf('Scelti: ')!==0)) bad.push(k+' titolo='+ct+'/'+cht);
    if(chosen>0&&d.className.indexOf('ks-facet-active')<0) bad.push(k+' senza classe');
  });
  return {bad:bad,seen:seen,results:(document.body.innerText.match(/di (\d+) risultati/)||['',''])[1],panel:!!document.getElementById('ksFilters')||!!document.querySelector('#ksCatalogFiltersPanel details.ks-facet-details'),err:(window.__e||[]).length};
})())
'@
    function Open-Page($b, [string]$u) { Open-KsUrl $b ($BaseUrl + $u) | Out-Null; Start-Sleep -Milliseconds 2500 }
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        $null = Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = "window.__e=[];window.addEventListener('error',function(e){window.__e.push(e.message)});" }
        foreach ($u in @('articoli.aspx?q=cavo', 'articoli.aspx?q=cavo&mr=391', 'articoli.aspx?q=cavo&tp=479', 'articoli.aspx?q=cavo&gr=66', 'articoli.aspx?q=cavo&sg=8',
                         'articoli.aspx?disponibile=1', 'articoli.aspx?st=11', 'articoli.aspx?st=16&ct=86', 'articoli.aspx?mr=391')) {
            Open-Page $b $u
            $r = ([string](Invoke-KsJs $b $ruleJs) | ConvertFrom-Json)
            Check (@($r.bad).Count -eq 0 -and @($r.seen).Count -gt 0) ("LAB $u riquadri secondo la regola " + ((@($r.bad) + @($r.seen)) -join ' '))
            Check ($r.err -eq 0) ("LAB $u nessun errore JavaScript " + $r.err)
        }
        # Ricerca senza risultati: filtri nascosti come prima.
        Open-Page $b 'articoli.aspx?q=zzqxwv'
        $r = ([string](Invoke-KsJs $b $ruleJs) | ConvertFrom-Json)
        Check (@($r.seen).Count -eq 0) ('LAB ricerca senza risultati: nessun riquadro ' + (@($r.seen) -join ' '))
        # Solo disponibili tolta con la ricerca: torna l'URL senza disponibile e piu risultati.
        Open-Page $b 'articoli.aspx?q=cavo&disponibile=1'
        $before = ([string](Invoke-KsJs $b $ruleJs) | ConvertFrom-Json).results
        $null = Invoke-KsJs $b "document.querySelector('input[id*=CheckBox_Disponibile]').click();1"; Start-Sleep -Seconds 1; Wait-KsLoad $b; Start-Sleep -Seconds 2
        $state = [string](Invoke-KsJs $b "location.search+'|'+document.querySelector('input[id*=CheckBox_Disponibile]').checked+'|'+(document.body.innerText.match(/di (\d+) risultati/)||['',''])[1]")
        $parts = $state.Split('|')
        Check ($parts[0] -notmatch 'disponibile' -and $parts[1] -eq 'false' -and [int]$parts[2] -gt [int]$before) ("LAB ricerca: Solo disponibili tolta " + $before + ' -> ' + $state)
        # E rimessa: torna con disponibile=1.
        $null = Invoke-KsJs $b "document.querySelector('input[id*=CheckBox_Disponibile]').click();1"; Start-Sleep -Seconds 1; Wait-KsLoad $b; Start-Sleep -Seconds 2
        $state2 = [string](Invoke-KsJs $b "location.search+'|'+document.querySelector('input[id*=CheckBox_Disponibile]').checked")
        Check ($state2 -match 'disponibile=1' -and $state2.EndsWith('|true')) ("LAB ricerca: Solo disponibili rimessa " + $state2)
    } finally { Stop-KsBrowser $b }

    # Telefono: scelta provvisoria di un'altra marca, poi Annulla: torna lo stato scritto dal server.
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Mobile -Width 390
    try {
        Open-Page $b 'articoli.aspx?q=cavo&mr=391'
        $null = Invoke-KsJs $b "document.getElementById('filterShop').click();1"; Start-Sleep -Milliseconds 900
        $headJs = "(function(){var d=document.getElementById('MainContent_facetMarche');var c=d.querySelector('[data-ks-facet-count]'),h=d.querySelector('[data-ks-facet-chosen]');return (!c||c.hidden?'':c.textContent)+'|'+(!h||h.hidden?'':h.textContent)+'|'+d.classList.contains('ks-facet-active')})()"
        $start = [string](Invoke-KsJs $b $headJs)
        $null = Invoke-KsJs $b "(function(){var a=[].slice.call(document.querySelectorAll('#MainContent_facetMarche a.ks-filter-option')).filter(function(x){return x.getAttribute('data-ks-batch-value')!=='391'})[0];a.click();return 1})()"; Start-Sleep -Milliseconds 500
        $mid = [string](Invoke-KsJs $b $headJs)
        $null = Invoke-KsJs $b "document.querySelector('[data-ks-batch-cancel]').click();1"; Start-Sleep -Milliseconds 700
        $end = [string](Invoke-KsJs $b $headJs)
        # All'apertura lo script ridipinge il titolo con i nomi presenti nell'elenco; Annulla deve tornare allo stato del server.
        Check ($mid -like '(2)|*' -and $end -eq '(1)|Scelti: EZVIZ|true') ("LAB 390 Annulla ripristina lo stato del server " + $start + ' -> ' + $mid + ' -> ' + $end)
    } finally { Stop-KsBrowser $b }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'CATALOG_SEARCH_FACET_STATE_PASS'
