[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB (ospite e utente PROVA) con una riga di prova nel magazzino 2, tolta alla fine.
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    [int]$ArticleId = 18503
)

# COMPARE-HOME-FRACTION-BUY-2A - la HOME decide pulsanti e numeri della disponibilita con la stessa riga che il carrello
# controlla (magazzino 1, TCId esatto: OrderInventoryAvailabilityService). Prima i gruppi della HOME sommavano tutti i
# magazzini e tutte le varianti: con giacenza solo nel magazzino 2 la scheda era acquistabile e il carrello la rifiutava.
# Parte sorgente con mutazioni (sempre); parte -Lab: riga di prova magazzino 2 per 18503, netto 1 nel magazzino 1, riga TCId 0. Solo ASCII (PS 5.1).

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
function Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    if (-not $text.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    return $text.Replace($old, $new)
}
function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i + $end.Length)
}
function Flat([string]$s) { return [regex]::Replace($s, '\s+', ' ') }

$homeSrc = Read-Repo 'Default.aspx.vb'

function Get-SourceFailures([string]$vb) {
    $f = New-Object System.Collections.Generic.List[string]
    $load = Get-Block $vb 'Private Function TryLoadProducts(' 'End Function'
    if ($load -eq '') { $f.Add('S00 TryLoadProducts non trovato'); return $f.ToArray() }
    # S01 nessuna somma di magazzini o varianti: una sola sottoquery, magazzino 1 e TCId esatto, per tutti i gruppi.
    if ($load -match 'SUM\(COALESCE\((Giacenza|Impegnata|Disponibilita)' -or $load.Contains('GROUP BY ArticoliId")')) { $f.Add('S01 la HOME somma ancora le giacenze') }
    # SITE-HOME-COST-1A: la riga canonica si legge per ogni candidato (LATERAL), con la stessa identita esatta e lo stesso fail-closed.
    $join = 'sql.Append(If(catalogDiscovery, "INNER JOIN LATERAL (", "LEFT JOIN LATERAL ("))' + "`n" +
        '        sql.Append("SELECT MAX(COALESCE(g.Giacenza,0)) AS Giacenza, MAX(COALESCE(g.Impegnata,0)) AS Impegnata ")' + "`n" +
        '        sql.Append("FROM articoli_giacenze g WHERE g.MagazziniId=1 AND g.ArticoliId=v.id AND g.TCId=COALESCE(v.TCid,-1) HAVING COUNT(*)=1")' + "`n" +
        '        sql.Append(") stk ON TRUE ")'
    if (-not $load.Contains($join) -or ([regex]::Matches($load, 'articoli_giacenze').Count -ne 1)) { $f.Add('S02 join non canonica (magazzino 1, TCId esatto, una sola sottoquery)') }
    # S03 nessun ripiego sulla vista: riga canonica assente = 0, come la scoperta e il carrello.
    $clauses = (Get-Block $vb 'Private Function StockWhereClause(' 'End Function') + (Get-Block $vb 'Private Function AvailabilityWhereClause(' 'End Function') + (Get-Block $vb 'Private Function ReservedWhereClause(' 'End Function')
    if (-not ($clauses.Contains('Return "COALESCE(stk.Giacenza,0)"') -and $clauses.Contains('Return "COALESCE(stk.Impegnata,0)"') -and
              $clauses.Contains('Return "GREATEST(0,COALESCE(stk.Giacenza,0)-COALESCE(stk.Impegnata,0))"')) -or $clauses -match 'v\.(Giacenza|Impegnata|Disponibilita)') { $f.Add('S03 clausole con ripiego sulla vista') }
    # S04 filtro delle identita che il pulsante invia, per tutti i gruppi (fuori dall'If della scoperta), una volta sola.
    $filter = 'sql.Append("AND (COALESCE(v.TCid,-1)=-1 OR v.TCid>0) ")'
    $fi = $load.IndexOf($filter); $ii = $load.IndexOf('If catalogDiscovery Then' + "`n" + '            sql.Append("AND ").Append(availableSql)')
    if ($fi -lt 0 -or $ii -lt 0 -or $fi -gt $ii -or ([regex]::Matches($load, [regex]::Escape($filter)).Count -ne 1)) { $f.Add('S04 filtro TCid non per tutti i gruppi') }
    return $f.ToArray()
}

$srcFail = @(Get-SourceFailures $homeSrc)
Check ($srcFail.Count -eq 0) ('S01-S04 sorgente: ' + ($srcFail -join '; '))
$joinLeft = 'sql.Append(If(catalogDiscovery, "INNER JOIN LATERAL (", "LEFT JOIN LATERAL ("))'
$mutants = @(
    @('M1 somma di tutti i magazzini e varianti', 'FROM articoli_giacenze g WHERE g.MagazziniId=1 AND g.ArticoliId=v.id AND g.TCId=COALESCE(v.TCid,-1) HAVING COUNT(*)=1', 'FROM articoli_giacenze g WHERE g.ArticoliId=v.id'),
    @('M2 senza magazzino 1', 'WHERE g.MagazziniId=1 AND g.ArticoliId=v.id', 'WHERE 1=1 AND g.ArticoliId=v.id'),
    @('M3 join senza TCId', ' AND g.TCId=COALESCE(v.TCid,-1) HAVING', ' HAVING'),
    @('M7 senza HAVING (duplicati ammessi)', 'COALESCE(v.TCid,-1) HAVING COUNT(*)=1")', 'COALESCE(v.TCid,-1)")'),
    @('M8 TCId senza COALESCE', 'g.TCId=COALESCE(v.TCid,-1)', 'g.TCId=v.TCid'),
    @('M9 INNER anche per i gruppi', '"LEFT JOIN LATERAL ("))', '"INNER JOIN LATERAL ("))'),
    @('M10 GROUP BY al posto di HAVING', 'COALESCE(v.TCid,-1) HAVING COUNT(*)=1")', 'COALESCE(v.TCid,-1) GROUP BY g.ArticoliId")'),
    @('M4 ripiego sulla vista', 'Return "COALESCE(stk.Giacenza,0)"', 'Return "COALESCE(stk.Giacenza, COALESCE(v.Giacenza,0))"'),
    @('M5 filtro TCid solo nella scoperta', ("        sql.Append(""AND (COALESCE(v.TCid,-1)=-1 OR v.TCid>0) "")`n        If catalogDiscovery Then`n            sql.Append(""AND "").Append(availableSql).Append("">=1 "")"), ("        If catalogDiscovery Then`n            sql.Append(""AND "").Append(availableSql).Append("">=1 "")`n            sql.Append(""AND (COALESCE(v.TCid,-1)=-1 OR v.TCid>0) "")")),
    @('M6 somma solo per i gruppi non di scoperta', $joinLeft, 'sql.Append(If(catalogDiscovery, "INNER JOIN (", "LEFT JOIN (SELECT ArticoliId, -1 AS TCId, SUM(COALESCE(Giacenza,0)) AS Giacenza, SUM(COALESCE(Impegnata,0)) AS Impegnata FROM articoli_giacenze GROUP BY ArticoliId) stk0 ON 1=0 LEFT JOIN ("))')
)
# Un'ancora mancante e un fallimento (non un'eccezione): la parte -Lab gira comunque.
foreach ($m in $mutants) {
    try { Check (@(Get-SourceFailures (Mutate $homeSrc $m[1] $m[2] $m[0])).Count -gt 0) ('MUT ' + $m[0] + ': non rilevata') }
    catch { $failures.Add([string]$_.Exception.Message) }
}

if ($Lab) {
    $labText = [IO.File]::ReadAllText((Join-Path $LabSite 'Default.aspx.vb')) -replace "`r`n", "`n"
    if ($labText -ne $homeSrc) { throw 'LAB_NOT_SYNCED Default.aspx.vb' }
    $sourcePasses = $passes
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false)
    # Il file condiviso ridefinisce Check (scrive in $e2e): da qui i controlli LAB vanno in $e2e e si contano alla fine.
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    # LAB-STOCK-FIXTURE-1B: lucchetto dei test LAB, fotografia della riga canonica impostata per intero, righe di prova possedute
    # (diario prima dell'INSERT, sentinella, id oltre il massimo): niente pin dei valori del database, niente ripristino fisso.
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest -OwnFiles @() -SiteRoot $LabSite)) { exit 1 }
    . (Join-Path $repoRoot 'Tools\KeepStoreLabStockFixture.ps1')
    $fx = Start-LabFixture
    if ((Get-SqlCheckedScalar "SELECT CONCAT((SELECT COUNT(*) FROM magazzini WHERE id = 2), '|', (SELECT CONCAT(DispoTipo, ':', DispoMinima) FROM aziende WHERE id = 1)) AS ksval;") -ne '1|2:5') { throw 'LAB_GUARD_FAILED (magazzino 2|DispoTipo:DispoMinima)' }
    if ((Get-SqlCheckedScalar "SELECT CONCAT(id, '|', UtentiId) AS ksval FROM login WHERE id = 2154;") -ne '2154|5630') { throw 'LAB_TEST_USER_MISMATCH' }
    $state = "SELECT CONCAT(COUNT(*), '|', COALESCE(GROUP_CONCAT(CONCAT(id, ':', MagazziniId, ':', COALESCE(TCid, 'N'), ':', QUOTE(Giacenza), ':', QUOTE(Impegnata), ':', QUOTE(InOrdine), ':', QUOTE(Disponibilita), ':', QUOTE(ScortaMinima)) ORDER BY id SEPARATOR ';'), '')) AS ksval FROM articoli_giacenze WHERE ArticoliId = $ArticleId;"
    $orig = Get-SqlCheckedScalar $state
    $stock = Add-StockSnapshot $fx @($ArticleId)
    $canonical = $stock[$ArticleId]
    # InOrdine 900 (sopra ogni altro articolo del LAB): 18503 entra sempre nella finestra del gruppo In arrivo; la scheda deve mostrarlo.
    function Set-Canonical([decimal]$impegnata) { Set-StockRow $canonical ([ordered]@{ Giacenza = 1; Impegnata = $impegnata; InOrdine = 900; Disponibilita = 0 }) }
    # Schede HOME dell'articolo (tutte le occorrenze): pulsante del carrello e testo della disponibilita. Le schede "In arrivo"
    # cambiano a ogni caricamento (finestra mescolata): si ricarica finche l'articolo compare, al massimo 40 volte. Se non compare
    # l'esito e HOME_NON_OSSERVATO, un fallimento (mai un PASS sul vuoto).
    function Get-HomeCards([string]$jar) {
        for ($try = 1; $try -le 40; $try++) {
            $page = Invoke-Http '/' $jar
            $starts = @([regex]::Matches($page.Body, "<div class='card-product[ ']") | ForEach-Object { $_.Index })
            $cards = @()
            for ($k = 0; $k -lt $starts.Count; $k++) {
                $end = if ($k + 1 -lt $starts.Count) { $starts[$k + 1] } else { $page.Body.Length }
                $chunk = $page.Body.Substring($starts[$k], $end - $starts[$k])
                if ($chunk -match "ks-card-title[^>]*>|class='name-product" -and [regex]::IsMatch($chunk, "href='[^']*[?&]id=$ArticleId(&|')[^>]*class='name-product")) {
                    $aria = [Net.WebUtility]::HtmlDecode([regex]::Match($chunk, 'role="status" aria-label="([^"]*)"').Groups[1].Value)
                    $cards += [pscustomobject]@{ Buy = $chunk.Contains('ksCartAction'); Aria = $aria; Tag = [regex]::Match($chunk, "<span class='ks-card-tag'>([^<]*)<").Groups[1].Value }
                }
            }
            if ($page.Status -eq 200 -and $cards.Count -gt 0) { return $cards }
        }
        return @()
    }
    function Show([object[]]$cards) { if ($cards.Count -eq 0) { return 'HOME_NON_OSSERVATO' }; return (($cards | ForEach-Object { $_.Tag + '/' + $_.Buy + '/' + $_.Aria }) -join ' ; ') }
    $guestJar = Join-Path $tmp 'guest.txt'; [IO.File]::WriteAllText($guestJar, '')
    $userJar = Join-Path $tmp 'user.txt'
    $back = ''; $restored = $false
    try {
        Set-Canonical 1
        $ownedId = Add-OwnedStockRow $fx $ArticleId 2 -1 ([ordered]@{ Giacenza = 5; Impegnata = 0; InOrdine = 0; Disponibilita = 5 })
        Check ((Get-SqlCheckedScalar $state).StartsWith('2|')) ('L01 riga di prova nel magazzino 2 inserita (id ' + $ownedId + ')')
        $null = Invoke-Login $userJar $false
        # Caso negativo: 5 pezzi solo nel magazzino 2, netto 0 nel magazzino 1. Nessun pulsante, nessun numero del magazzino 2.
        $g = @(Get-HomeCards $guestJar)
        Check ($g.Count -gt 0 -and @($g | Where-Object { $_.Buy }).Count -eq 0) ('L02 ospite: 18503 senza pulsante del carrello (' + (Show $g) + ')')
        $u = @(Get-HomeCards $userJar)
        Check ($u.Count -gt 0 -and @($u | Where-Object { $_.Buy }).Count -eq 0 -and @($u | Where-Object { $_.Aria -notlike 'Disponibili: 0. Impegnati: 1. In arrivo: 900. *' }).Count -eq 0) ('L03 loggato: senza pulsante e con i numeri del magazzino 1 (' + (Show $u) + ')')
        # Caso positivo: netto 1 nel magazzino 1 (impegnata 0), riga del magazzino 2 ancora presente. Pulsante e numeri del magazzino 1.
        Set-Canonical 0
        $u = @(Get-HomeCards $userJar)
        Check ($u.Count -gt 0 -and @($u | Where-Object { -not $_.Buy }).Count -eq 0 -and @($u | Where-Object { $_.Aria -notlike 'Disponibili: 1. Impegnati: 0. In arrivo: 900. *' }).Count -eq 0) ('L04 loggato, netto 1 nel magazzino 1: pulsante e numeri del magazzino 1 (' + (Show $u) + ')')
        $g = @(Get-HomeCards $guestJar)
        Check ($g.Count -gt 0 -and @($g | Where-Object { -not $_.Buy }).Count -eq 0) ('L05 ospite, netto 1 nel magazzino 1: pulsante (' + (Show $g) + ')')
        # Caso TCId 0: 5 pezzi nel magazzino 1 su TCId 0, netto 0 su -1. Il pulsante invierebbe -1: nessuna scheda acquistabile.
        Set-Canonical 1
        $ownedZeroId = Add-OwnedStockRow $fx $ArticleId 1 0 ([ordered]@{ Giacenza = 5; Impegnata = 0; InOrdine = 0; Disponibilita = 5 })
        $u = @(Get-HomeCards $userJar)
        Check ($u.Count -gt 0 -and @($u | Where-Object { $_.Buy }).Count -eq 0 -and @($u | Where-Object { $_.Aria -notlike 'Disponibili: 0. Impegnati: 1. In arrivo: 900. *' }).Count -eq 0) ('L07 loggato, 5 pezzi su TCId 0 (id ' + $ownedZeroId + '): nessun pulsante, numeri della riga -1 (' + (Show $u) + ')')
    } finally {
        # Riga canonica dalla fotografia, righe di prova cancellate per i loro segni; poi il confronto di tutte le righe di 18503.
        try { $restored = Restore-LabFixture $fx } catch { $restored = $false }
        try { $back = Get-SqlCheckedScalar $state } catch { $back = '' }
        Close-LabSite
    }
    Check ($restored -and $back -eq $orig) ('L06 righe di 18503 di nuovo identiche (' + $orig + ')')
    $passes = $sourcePasses + 7 - $e2e.Count
    foreach ($e in $e2e) { $failures.Add($e) }
}

if ($passes -eq 0) { $failures.Add('ZERO_CHECKS nessun controllo eseguito') }
if ($failures.Count -gt 0) {
    Write-Output ('HOME_CANONICAL_STOCK_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    $failures | ForEach-Object { Write-Output (' - ' + $_) }
    exit 1
}
Write-Output ('HOME_CANONICAL_STOCK_PASS checks=' + $passes)
exit 0
