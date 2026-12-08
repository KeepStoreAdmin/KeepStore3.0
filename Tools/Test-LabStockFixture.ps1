[CmdletBinding()]
param(
    # Prova dell'aiuto sul database LAB (riga di magazzino di 20063, visite di 21070, wishlist di PROVA), tutto rimesso alla fine.
    [switch]$Lab
)

# LAB-STOCK-FIXTURE-1A - prova di Tools/KeepStoreLabStockFixture.ps1, l'aiuto con cui le prove LAB della disponibilita impostano
# i propri dati e li rimettono dai valori letti (prima pinnavano la riga 32532 e la rimettevano con valori fissi).
# Parte 1 (sempre): i cinque test usano l'aiuto nell'ordine giusto (lucchetto -> fotografia -> scritture -> ripristino nel finally).
# Parte 2 (-Lab): l'aiuto vero sul LAB e cinque mutazioni che la prova deve vedere. Solo ASCII.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Add-Check([bool]$condition, [string]$code) { if ($condition) { $script:passes++ } else { $script:failures.Add($code) } }

# 1. Sorgente.
$users = @('Test-AvailabilityFilterWholePiece.ps1', 'Test-AvailabilityFraction.ps1', 'Test-AvailabilityThreshold.ps1',
    'Test-CatalogSearchAvailabilityScore.ps1', 'Test-WishlistStockDisplay.ps1')
function Test-FixtureOrder([string]$text) {
    $lab = $text.IndexOf('if ($Lab) {')
    if ($lab -lt 0) { return $false }
    $body = $text.Substring($lab)
    $enter = $body.IndexOf('if (-not (Enter-LabSiteTest -OwnFiles @())) { exit 1 }')
    $start = $body.IndexOf('$fx = Start-LabFixture')
    $snap = $body.IndexOf('= Add-StockSnapshot $fx')
    if ($enter -lt 0 -or $start -lt $enter -or $snap -lt $start) { return $false }
    foreach ($w in @('Set-StockRow $', 'Set-Visits $', ' -Write', 'Get-WishlistInsertSql')) {
        $i = $body.IndexOf($w)
        if ($i -ge 0 -and $i -lt $snap) { return $false }
    }
    $fin = $body.IndexOf('} finally {', $snap)
    $restore = $body.IndexOf('Restore-LabFixture $fx', [Math]::Max($fin, 0))
    if ($fin -lt 0 -or $restore -lt 0) { return $false }
    # Nessuna lettura o scrittura SQL senza controllo dell'uscita, nessun valore della fixture pinnato.
    foreach ($bad in @('Get-Scalar ', 'Invoke-Sql (', 'LAB_FIXTURE_CHANGED', 'id = 32532')) { if ($body.Contains($bad)) { return $false } }
    return $true
}
foreach ($u in $users) {
    $t = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $u))
    Add-Check (Test-FixtureOrder $t) ('S01 ' + $u + ': lucchetto, fotografia, scritture e ripristino nel finally, SQL controllato')
}
$thr = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Test-AvailabilityThreshold.ps1'))
$enterLine = "    if (-not (Enter-LabSiteTest -OwnFiles @())) { exit 1 }`r`n"
$snapLine = "    `$stock = Add-StockSnapshot `$fx @(`$art)`r`n"
if ($thr.Contains($enterLine) -and $thr.Contains($snapLine)) {
    $moved = $thr.Replace($enterLine, '').Replace($snapLine, $snapLine + $enterLine)
    Add-Check (-not (Test-FixtureOrder $moved)) 'M6 lucchetto dopo la fotografia: respinto'
} else { $failures.Add('MUTATION_ANCHOR_MISSING M6') }
$helperPath = Join-Path $PSScriptRoot 'KeepStoreLabStockFixture.ps1'
$helper = [IO.File]::ReadAllText($helperPath)
Add-Check (-not [regex]::IsMatch($helper, '[^\x00-\x7F]')) 'S02 aiuto solo ASCII'
Add-Check ($helper.Contains(") x WHERE @@server_uuid = '`$(`$script:FixtureLabUuid)';")) 'S03 INSERT della wishlist con una sola guardia UUID sulla tabella derivata'

# 2. LAB.
if ($Lab) {
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false)
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest -OwnFiles @())) { exit 1 }
    . ([scriptblock]::Create($helper))
    $art = 20063; $uid = 5630
    $journal = 'C:\Temp\KeepStoreLabStockFixture.pending.txt'
    $labSqlReal = $labSql
    $null = Start-LabFixture
    $printSql = "SELECT CONCAT_WS('|', id, QUOTE(Giacenza), QUOTE(InOrdine), QUOTE(Disponibilita), QUOTE(Impegnata), QUOTE(ScortaMinima), TCid) AS ksval FROM articoli_giacenze WHERE ArticoliId = $art AND MagazziniId = 1 AND TCId = -1;"
    $visitSql = 'SELECT QUOTE(visite) AS ksval FROM articoli WHERE id = 21070;'
    $wlSql = "SELECT COUNT(*) AS ksval FROM wishlist WHERE id_utente = $uid;"
    $print0 = Get-SqlCheckedScalar $printSql; $visit0 = Get-SqlCheckedScalar $visitSql; $wl0 = Get-SqlCheckedScalar $wlSql
    $fake = Join-Path $tmp 'fake-client.ps1'
    [IO.File]::WriteAllText($fake, "param([string]`$SqlFile, [switch]`$Write)`r`nWrite-Output 'ksval'`r`nWrite-Output '1'`r`nexit 3`r`n", $utf8)

    # Scenari: vero = comportamento giusto dell'aiuto. Girano nell'ambito dello script (dot), con le funzioni caricate in quel momento.
    $scenarios = [ordered]@{
        'S1' = {
            $fx = Start-LabFixture; $g = Add-StockSnapshot $fx @($art); $v = Add-VisitsSnapshot $fx @(21070)
            Set-StockRow $g[$art] ([ordered]@{ Giacenza = 11; Impegnata = 10.5; InOrdine = 1; ScortaMinima = 0 }); Set-Visits $v[21070] 7
            $ok = Restore-LabFixture $fx
            $ok -and (Get-SqlCheckedScalar $printSql) -eq $print0 -and (Get-SqlCheckedScalar $visitSql) -eq $visit0 -and -not [IO.File]::Exists($journal)
        }
        'S2' = {
            $labSql = $fake
            try { $null = Invoke-SqlChecked 'SELECT 1 AS ksval;'; $false } catch { [string]$_ -match 'LAB_SQL_FAILED exit=3' } finally { $labSql = $labSqlReal }
        }
        'S3' = {
            $max = [int](Get-SqlCheckedScalar 'SELECT COALESCE(MAX(id_wishlist), 0) AS ksval FROM wishlist;')
            try {
                $null = Invoke-SqlChecked ((Get-WishlistInsertSql $uid @($art)).Replace('1167ebae-d0c0-11f1-b348-9c7bef540c10', '00000000-0000-0000-0000-000000000000')) -Write
                (Get-SqlCheckedScalar "SELECT COUNT(*) AS ksval FROM wishlist WHERE id_wishlist > $max AND id_utente = $uid;") -eq '0'
            } finally { $null = Remove-WishlistTestRows $uid $max @($art) }
        }
        'S4' = {
            $fx = Start-LabFixture; $g = Add-StockSnapshot $fx @($art)
            try { Set-StockRow $g[$art] ([ordered]@{ Giacenza = 1.000001 }); $false } catch { [string]$_ -match 'LAB_SET_FAILED' } finally { $null = Restore-LabFixture $fx }
        }
        'S5' = {
            $fx = Start-LabFixture; $g = Add-StockSnapshot $fx @($art)
            Set-StockRow $g[$art] ([ordered]@{ Impegnata = 9 })
            # Processo interrotto prima del ripristino: il prossimo avvio rimette la riga dal diario.
            $null = Start-LabFixture
            (Get-SqlCheckedScalar $printSql) -eq $print0 -and -not [IO.File]::Exists($journal)
        }
    }
    $mutants = [ordered]@{
        'M1' = @('S1', 'Invoke-SqlChecked ("UPDATE $($e.Table) SET $($e.Assign) WHERE', 'Invoke-SqlChecked ("UPDATE $($e.Table) SET Giacenza = 11, Impegnata = 7 WHERE', 'ripristino a valori fissi')
        'M2' = @('S2', 'if ($code -ne 0) { throw', 'if ($false) { throw', 'uscita del client ignorata')
        'M3' = @('S3', ") x WHERE @@server_uuid = '`$(`$script:FixtureLabUuid)';", ') x;', 'INSERT senza guardia UUID')
        'M4' = @('S4', "-ne '1') { throw ('LAB_SET_FAILED '", "-eq 'mai') { throw ('LAB_SET_FAILED '", 'impostazione senza rilettura')
        'M5' = @('S5', 'if ([IO.File]::Exists($script:FixtureJournal)) {', 'if ($false) {', 'diario ignorato')
    }
    try {
        foreach ($k in $scenarios.Keys) {
            $r = $false; try { $r = [bool](. $scenarios[$k]) } catch { Write-Host ('  ' + $k + ': ' + $_) }
            Add-Check $r ('L' + $k + ' aiuto vero: scenario ' + $k)
        }
        foreach ($k in $mutants.Keys) {
            $m = $mutants[$k]
            if (-not $helper.Contains($m[1])) { $failures.Add('MUTATION_ANCHOR_MISSING ' + $k); continue }
            . ([scriptblock]::Create($helper.Replace($m[1], $m[2])))
            $r = $true; try { $r = [bool](. $scenarios[$m[0]]) } catch { $r = $false }
            Add-Check (-not $r) ('MUTATION_DETECTED ' + $k + ' ' + $m[3])
            . ([scriptblock]::Create($helper))
            $null = Start-LabFixture
        }
    } finally {
        $labSql = $labSqlReal
        . ([scriptblock]::Create($helper))
        $final = $false
        try {
            $null = Start-LabFixture
            $final = ((Get-SqlCheckedScalar $printSql) -eq $print0 -and (Get-SqlCheckedScalar $visitSql) -eq $visit0 -and
                (Get-SqlCheckedScalar $wlSql) -eq $wl0 -and -not [IO.File]::Exists($journal))
        } catch { $final = $false }
        Close-LabSite
    }
    Add-Check $final 'L06 alla fine: riga di 20063, visite di 21070 e wishlist di PROVA come all''inizio, nessun diario'
}

if ($passes -eq 0) { $failures.Add('ZERO_CHECKS nessun controllo eseguito') }
Write-Host ('Test-LabStockFixture: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
