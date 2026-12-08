[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB (ospite) sulla riga 32532 dell'articolo 20063, rimessa identica alla fine.
    [switch]$Lab
)

# AVAILABILITY-FILTER-WHOLE-PIECE-1A - il carrello vende pezzi interi e la scheda dice disponibile solo da 1 pezzo netto
# (AVAILABILITY-FRACTION-TEXT-1A). Il filtro "Solo disponibili" del catalogo (e le sue sfaccettature), gli ordinamenti per
# disponibilita (catalogo e correlati), i suggerimenti della ricerca (filtro, premio, distintivo, motivazione) e la guida
# della HOME contavano disponibile un netto > 0. Ora la stessa soglia: netto >= 1 pezzo; in SQL con ROUND(...,5): nei
# suggerimenti GREATEST(DECIMAL, DOUBLE) perde la scala e 1,001 - 0,001 vale 0,9999999999999999 (misurato sul LAB). Parti: sorgente (controlli aggiuntivi), guida JS reale in Edge
# headless con mutazioni, -Lab: HTTP reale. Solo ASCII.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
}
function Add-Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Count-Of([string]$text, [string]$needle) { return ([regex]::Matches($text, [regex]::Escape($needle))).Count }

# 1. Sorgente (controlli aggiuntivi): ogni regola = file, testo nuovo, testo vecchio che non deve restare.
$rules = @(
    @('S01 catalogo: filtro (vista)', 'articoli.aspx.vb', 'strWhere = strWhere & " AND (ROUND(Giacenza-Impegnata,5)>=1)"', '" AND ((Giacenza-Impegnata)>0)"'),
    @('S02 catalogo: filtro e sfaccettature (vsuperarticoli)', 'articoli.aspx.vb', 'strWhere2 = strWhere2 & " AND (ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1)"', 'COALESCE(vsuperarticoli.Impegnata,0))>0)'),
    @('S03 catalogo: ordinamento per disponibilita', 'articoli.aspx.vb', '" ORDER BY (ROUND(Giacenza-Impegnata,5)>=1) DESC, InOfferta DESC, (Giacenza-Impegnata) DESC,', '" ORDER BY ((Giacenza-Impegnata)>0) DESC'),
    @('S04 catalogo: ricerca, disponibili prima', 'articoli.aspx.vb', 'SearchScore DESC, (ROUND(Giacenza-Impegnata,5)>=1) DESC, InOfferta DESC', 'SearchScore DESC, ((Giacenza-Impegnata)>0) DESC'),
    @('S05 suggerimenti: filtro', 'search_suggest.aspx.vb', 'If filters.SoloDisponibili Then sql.Append(" AND ROUND(" & a & "SuggestAvailable,5) >= 1")', '"SuggestAvailable > 0")'),
    @('S06 suggerimenti: premio di punteggio', 'search_suggest.aspx.vb', 'sb.Append(" + (CASE WHEN ROUND(v.SuggestAvailable,5) >= 1 THEN 600 ELSE 0 END)")', 'CASE WHEN v.SuggestAvailable > 0 THEN 600'),
    @('S07 suggerimenti: distintivo', 'search_suggest.aspx.vb', 'If item.Availability >= 1D Then badges.Add(If(item.LowStock, "Pochi pezzi", "Disponibile"))', 'If item.Availability > 0D Then badges.Add(If(item.LowStock, "Pochi pezzi", "Disponibile"))'),
    @('S08 suggerimenti: motivazione', 'search_suggest.aspx.vb', 'If item.Availability >= 1D Then parts.Add("disponibile")', 'If item.Availability > 0D Then parts.Add("disponibile")'),
    @('S09 guida: domanda sugli esclusi', 'Public/assets/keepstore/js/ks-shopping-guide.js', 'items.some(function (x) { return x.availability >= 1; }) && items.some(function (x) { return x.availability !== null && x.availability < 1; })', 'return x.availability > 0; })'),
    @('S10 guida: risposta filtrata', 'Public/assets/keepstore/js/ks-shopping-guide.js', '(brief.disponibile && !(row.availability >= 1))', '(brief.disponibile && !(row.availability > 0))'),
    @('S11 guida: etichetta', 'Public/assets/keepstore/js/ks-shopping-guide.js', "item.availability >= 1 ? (item.lowStock ? 'Pochi pezzi' : 'Disponibile') : 'Non disponibile'", "item.availability > 0 ? (item.lowStock ? 'Pochi pezzi' : 'Disponibile')"),
    @('S12 guida: collegamento', 'Public/assets/keepstore/js/ks-shopping-guide.js', "link(item.availability >= 1 ? 'Vai alla scheda e acquista'", "link(item.availability > 0 ? 'Vai alla scheda e acquista'"),
    @('S13 harness: filtro del modello', 'Tools/SearchSuggestCommercialContextHarness.vb', 'If sql.Contains(" AND ROUND(v.SuggestAvailable,5) >= 1") Then selected = selected.Where(Function(row) ModelAvailable(row).HasValue AndAlso ModelAvailable(row).Value >= 1D).ToList()', 'ModelAvailable(row).Value > 0D')
)
$texts = @{}
foreach ($r in $rules) {
    if (-not $texts.ContainsKey($r[1])) { $texts[$r[1]] = Read-Repo $r[1] }
    $t = $texts[$r[1]]
    Add-Check ($t.Contains($r[2]) -and -not $t.Contains($r[3])) $r[0]
}
$pdp = Read-Repo 'articolo.aspx.vb'
Add-Check ((Count-Of $pdp 'Impegnata)>0)') -eq 0 -and (Count-Of $pdp 'ORDER BY (ROUND(v.Giacenza-v.Impegnata,5)>=1) DESC, v.InOfferta DESC') -eq 7) 'S14 correlati della scheda: sette ordinamenti con >= 1 pezzo'
$page = Read-Repo 'Default.aspx'
$guideRef = [regex]::Match($page, 'ThemeManager\.Asset\("js/ks-shopping-guide\.js"\) & "\?v=([^"]+)"')
Add-Check ($guideRef.Success -and $guideRef.Groups[1].Value -ne '20261205-guide-catalog2b') 'S15 Default.aspx include ks-shopping-guide.js con una versione nuova'

# 2. Guida JS reale: chooseQuestion eseguita in Edge headless (nessun Node sul PC), sorgente reale e due mutazioni.
. (Join-Path $repoRoot 'Tools\KeepStoreBrowserDriver.ps1')
$guideSrc = [IO.File]::ReadAllText((Join-Path $repoRoot 'Public\assets\keepstore\js\ks-shopping-guide.js'))
function Get-GuideAnswers($browser, [string]$source) {
    $cases = "var b={disponibile:false,pmax:'0',ordinamento:'x'};function it(a){return {availability:a,priceValue:10,price:'10'};}" +
        "function k(list){var q=api.chooseQuestion(list.map(it),b,[]);return q?q.key:'null';}" +
        "return [k([2,0.5]),k([0.5,0]),k([1,null]),k([1,0.99999])].join('|');"
    $expr = '(function(){var module={exports:{}};' + "`n" + $source + "`n" + ';var api=module.exports;' + $cases + '})()'
    return [string](Invoke-KsJs $browser $expr)
}
$expected = 'stock|null|null|stock'
$browser = Start-KsBrowser -LoopbackHosts @('localhost')
try {
    $realAnswers = Get-GuideAnswers $browser $guideSrc
    Add-Check ($realAnswers -eq $expected) ('J01 guida reale: domanda sugli esclusi con {2;0,5}, nessuna con {0,5;0}, null escluso, {1;0,99999} chiede (' + $realAnswers + ')')
    $jsMutants = @(
        @('J02 mutazione: solo il lato disponibili a > 0', 'return x.availability >= 1; }', 'return x.availability > 0; }'),
        @('J03 mutazione: solo il lato esclusi a <= 0', 'x.availability !== null && x.availability < 1; }', 'x.availability !== null && x.availability <= 0; }')
    )
    foreach ($m in $jsMutants) {
        if (-not $guideSrc.Contains($m[1])) { $failures.Add('MUTATION_ANCHOR_MISSING ' + $m[0]); continue }
        $mutAnswers = Get-GuideAnswers $browser ($guideSrc.Replace($m[1], $m[2]))
        Add-Check ($mutAnswers -ne $expected) ($m[0] + ' non rilevata (' + $mutAnswers + ')')
    }
} finally {
    Stop-KsBrowser $browser
}

# 3. LAB: HTTP reale da ospite.
if ($Lab) {
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false)
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    Add-Type -AssemblyName System.Web.Extensions
    $art = 20063
    $labUuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10'
    if ((Get-Scalar "SELECT @@server_uuid AS ksval;") -ne $labUuid) { throw 'LAB_IDENTITY' }
    # Riga canonica 32532 (11 / 7 / 30 in arrivo). Nessun trigger sulla tabella (misurato): l'impronta di tutte le colonne prova il ripristino.
    $rowKey = "id = 32532 AND ArticoliId = $art AND MagazziniId = 1 AND TCId = -1"
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TRIGGERS WHERE EVENT_OBJECT_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = 'articoli_giacenze';") -ne '0') { throw 'LAB_TRIGGERS_PRESENT' }
    $rowPrint = "SELECT CONCAT_WS('|', id, MagazziniId, ArticoliId, Giacenza, InOrdine, Disponibilita, Impegnata, ScortaMinima, TCid) AS ksval FROM articoli_giacenze WHERE $rowKey;"
    $before = Get-Scalar $rowPrint
    if ($before -ne '32532|1|20063|11.00000|30.00000|0.00000|7.00000|0.00000|-1') { throw 'LAB_FIXTURE_CHANGED' }
    $codice = Get-Scalar "SELECT Codice AS ksval FROM articoli WHERE id = $art;"
    $brand = Get-Scalar "SELECT MarcheId AS ksval FROM articoli WHERE id = $art;"
    if ([string]::IsNullOrWhiteSpace($codice) -or [string]::IsNullOrWhiteSpace($brand)) { throw 'LAB_ARTICLE_FACTS_MISSING' }
    $brandName = Get-Scalar "SELECT m.Descrizione AS ksval FROM articoli a JOIN marche m ON m.id = a.MarcheId WHERE a.id = $art;"
    if ([string]::IsNullOrWhiteSpace($brandName)) { throw 'LAB_BRAND_NAME_MISSING' }
    $q = [Uri]::EscapeDataString($codice)
    $jar = Join-Path $tmp 'filter-guest.txt'
    # Catalogo: articolo presente nell'elenco e conteggio della sua marca nelle sfaccettature (0 se la marca non c'e).
    function Get-Catalog([bool]$onlyAvailable) {
        $r = Invoke-Http ('/articoli.aspx?q=' + $q + $(if ($onlyAvailable) { '&disponibile=1' } else { '' })) $jar
        if ($r.Status -ne 200) { return ('HTTP=' + $r.Status) }
        $present = [regex]::IsMatch($r.Body, 'articolo\.aspx\?id=' + $art + '\b')
        $facet = [regex]::Match($r.Body, 'data-ks-batch-key="mr" data-ks-batch-value=''' + $brand + '''>[\s\S]*?<small>(\d*)</small>')
        $count = if ($facet.Success -and $facet.Groups[1].Value) { $facet.Groups[1].Value } else { '0' }
        return ('elenco=' + $present + ' marca=' + $count)
    }
    # Sfaccettatura della marca su un elenco NON vuoto (ricerca del nome della marca con Solo disponibili): con l'elenco vuoto
    # il pannello dei filtri e nascosto e non prova nulla. Conta i soli articoli con almeno 1 pezzo (strWhere2).
    function Get-BrandFacetCount {
        $r = Invoke-Http ('/articoli.aspx?q=' + [Uri]::EscapeDataString($brandName) + '&disponibile=1') $jar
        if ($r.Status -ne 200) { return -1 }
        $facet = [regex]::Match($r.Body, 'data-ks-batch-key="mr" data-ks-batch-value=''' + $brand + '''>[\s\S]*?<small>(\d+)</small>')
        if (-not $facet.Success) { return 0 }
        return [int]$facet.Groups[1].Value
    }
    # Suggerimenti: elemento dell'articolo con i distintivi, oppure ASSENTE.
    function Get-Suggest([bool]$onlyAvailable) {
        $r = Invoke-Http ('/search_suggest.aspx?q=' + $q + $(if ($onlyAvailable) { '&disponibile=1' } else { '' })) $jar
        if ($r.Status -ne 200) { return ('HTTP=' + $r.Status) }
        $data = (New-Object System.Web.Script.Serialization.JavaScriptSerializer).DeserializeObject($r.Body)
        if (-not $data['ok'] -or -not $data.ContainsKey('suggestions')) { return 'NOT_OK' }
        foreach ($it in @($data['suggestions'])) {
            if ([int]$it['id'] -eq $art) { return ('PRESENTE badges=' + ((@($it['badges'])) -join ',')) }
        }
        return 'ASSENTE'
    }
    function Set-Row([string]$assign) { $null = Invoke-Sql ("UPDATE articoli_giacenze SET $assign WHERE $rowKey AND @@server_uuid = '$labUuid';") -Write }
    $hasBadge = '(^|[=,])(Disponibile|Pochi pezzi)(,|$)'
    $restored = $false
    try {
        $null = Get-Catalog $false   # apre la sessione del negozio, richiesta dai suggerimenti
        Set-Row 'Impegnata = 10.5'   # netto 0,5
        $c0 = Get-Catalog $false; $c1 = Get-Catalog $true
        Add-Check ($c0 -like 'elenco=True*' -and $c1 -eq 'elenco=False marca=0') ('L01 catalogo netto 0,5: presente senza filtro (' + $c0 + '), assente con Solo disponibili anche nella marca (' + $c1 + ')')
        $f05 = Get-BrandFacetCount
        $s0 = Get-Suggest $false; $s1 = Get-Suggest $true
        Add-Check ($s0 -like 'PRESENTE*' -and $s0 -notmatch $hasBadge) ('L02 suggerimenti netto 0,5: presente senza distintivo Disponibile (' + $s0 + ')')
        Add-Check ($s1 -eq 'ASSENTE') ('L03 suggerimenti netto 0,5 con Solo disponibili: assente (' + $s1 + ')')
        Set-Row 'Impegnata = 10.00001'   # netto 0,99999
        $c9 = Get-Catalog $true; $s9 = Get-Suggest $true
        Add-Check ($c9 -eq 'elenco=False marca=0' -and $s9 -eq 'ASSENTE') ('L04 netto 0,99999 con Solo disponibili: assente (' + $c9 + ' / ' + $s9 + ')')
        Set-Row 'Impegnata = 10'   # netto 1
        $c2 = Get-Catalog $true; $s2 = Get-Suggest $true; $f1 = Get-BrandFacetCount
        Add-Check ($f05 -gt 0 -and $f1 -eq ($f05 + 1)) ('L09 sfaccettatura marca su elenco non vuoto: netto 0,5 non contato, netto 1 contato (' + $f05 + ' -> ' + $f1 + ')')
        Add-Check ($c2 -eq 'elenco=True marca=1') ('L05 catalogo netto 1 con Solo disponibili: presente, marca 1 (' + $c2 + ')')
        Add-Check ($s2 -like 'PRESENTE*' -and $s2 -match $hasBadge) ('L06 suggerimenti netto 1 con Solo disponibili: presente con distintivo (' + $s2 + ')')
        Set-Row 'Giacenza = 1.001, Impegnata = 0.001'   # 1 pezzo che in DOUBLE fa 0,9999999999999999
        $doubleRaw = Get-Scalar "SELECT CONCAT(GREATEST(CAST(0 AS DECIMAL(38,16)),Giacenza-Impegnata)>=1, ':', ROUND(GREATEST(CAST(0 AS DECIMAL(38,16)),Giacenza-Impegnata),5)>=1) AS ksval FROM articoli_giacenze WHERE $rowKey;"
        $c3 = Get-Catalog $true; $s3 = Get-Suggest $true
        Add-Check ($doubleRaw -eq '0:1' -and $c3 -eq 'elenco=True marca=1' -and $s3 -like 'PRESENTE*' -and $s3 -match $hasBadge) ('L07 DOUBLE 1,001-0,001 = 1 pezzo: presente come la scheda (' + $doubleRaw + ' / ' + $c3 + ' / ' + $s3 + ')')
    } finally {
        Set-Row 'Giacenza = 11, Impegnata = 7'
        $restored = ((Get-Scalar $rowPrint) -eq $before)
        Close-LabSite
    }
    Add-Check $restored 'L08 ripristino: riga 32532 identica a prima in tutte le colonne'
    foreach ($e in $e2e) { $failures.Add($e) }
}

if ($passes -eq 0) { $failures.Add('ZERO_CHECKS nessun controllo eseguito') }
Write-Host ('Test-AvailabilityFilterWholePiece: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
