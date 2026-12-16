[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB (ospite): riga dell'articolo 20063 portata a netto 0,5, visite fissate, tutto rimesso dalla fotografia.
    [switch]$Lab
)

# CATALOG-SEARCH-AVAILABILITY-SCORE-1A - la ricerca del catalogo premia chi e disponibile davvero (07/12/2026).
# Il premio di 600 del punteggio (articoli.aspx.vb) e la seconda chiave dell'ordinamento "Disponibilita" leggevano la colonna
# memorizzata Disponibilita, che il gestionale scrive sempre a 0 (LAB: 0 in tutte le righe): il premio non scattava mai e la
# chiave non ordinava nulla. Ora premio sul netto da 1 pezzo (come card, sfaccettature e suggerimenti) e, nell'ordinamento,
# disponibili, offerte, poi piu pezzi. Parti: sorgente, -Lab: coppie di articoli reali del LAB. Solo ASCII.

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

# 1. Sorgente.
$vb = Read-Repo 'articoli.aspx.vb'
# SITE-SEARCH-LEARNING-1A: il premio sta nella parte variabile del punteggio (searchLiveScoreSql), aggiunta a scoreBuilder prima di SearchScore.
$premium = '" + (CASE WHEN ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1 THEN 600 ELSE 0 END)"'
$sort = 'sortSql &= " ORDER BY (ROUND(Giacenza-Impegnata,5)>=1) DESC, InOfferta DESC, (Giacenza-Impegnata) DESC, id DESC"'
Add-Check ((Count-Of $vb $premium) -eq 1) 'S01 premio di 600 sul netto da 1 pezzo'
Add-Check (-not $vb.Contains('COALESCE(Disponibilita,0)>0')) 'S02 premio senza la colonna memorizzata'
Add-Check ((Count-Of $vb $sort) -eq 1) 'S03 ordinamento Disponibilita: disponibili, offerte, piu pezzi, id'
Add-Check (-not $vb.Contains('Disponibilita DESC')) 'S04 nessuna chiave sulla colonna memorizzata'
$i = $vb.IndexOf($premium); $j = $vb.IndexOf('searchScoreSql = scoreBuilder.ToString() & " AS SearchScore"')
Add-Check ($i -gt 0 -and $j -gt $i -and ($j - $i) -lt 800 -and $vb.Contains('scoreBuilder.Append(searchLiveScoreSql).Append(")")')) 'S05 premio dentro SearchScore (dopo i contributi per parola, mai fra le chiavi di testa)'

# 2. LAB: HTTP reale da ospite.
if ($Lab) {
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false); $e2e = New-Object System.Collections.Generic.List[string]
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    # LAB-STOCK-FIXTURE-1A: lucchetto dei test LAB prima di ogni lettura della fixture; poi fotografia, impostazione completa e ripristino.
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest -OwnFiles @())) { exit 1 }
    . (Join-Path $repoRoot 'Tools\KeepStoreLabStockFixture.ps1')
    $fx = Start-LabFixture
    # Coppia della ricerca "cavo rete": A = 20063 (giacenza impostata dal test), B = 21070 (letto: netto >= 1, nessuna offerta).
    # Coppia dell'ordinamento nella marca 297: X = 21393, Y = 21665 (letti: netto X > netto Y >= 1, nessuna offerta, Y ha l'id maggiore).
    # Relazioni, non numeri: una nuova copia del database non ferma il test finche le relazioni valgono.
    $facts = Get-SqlCheckedScalar ("SELECT GROUP_CONCAT(CONCAT(v.id, ':', ROUND(v.Giacenza-v.Impegnata,5), ':', v.InOfferta, ':', a.MarcheId) ORDER BY v.id SEPARATOR ' ') AS ksval " +
        "FROM vsuperarticoli v JOIN articoli a ON a.id = v.id WHERE v.NListino = 1 AND v.id IN (21070, 21393, 21665);")
    $fact = @{}
    foreach ($f in $facts.Split(' ')) { $p = $f.Split(':'); if ($p.Count -eq 4) { $fact[$p[0]] = @{ Net = [decimal]$p[1]; Off = $p[2]; Brand = $p[3] } } }
    $pairOk = ($fact.Count -eq 3 -and $fact['21070'].Net -ge 1 -and $fact['21070'].Off -eq '0' -and
        $fact['21393'].Net -gt $fact['21665'].Net -and $fact['21665'].Net -ge 1 -and $fact['21393'].Off -eq '0' -and $fact['21665'].Off -eq '0' -and
        $fact['21393'].Brand -eq '297' -and $fact['21665'].Brand -eq '297')
    if (-not $pairOk) { throw ('LAB_PAIR_FACTS_CHANGED ' + $facts) }
    $jar = Join-Path $tmp 'score-guest.txt'
    function Get-Order([string]$path) {
        $all = New-Object System.Collections.Generic.List[string]
        for ($pg = 1; $pg -le 6; $pg++) {
            $r = Invoke-Http ($path + '&pg=' + $pg) $jar
            if ($r.Status -ne 200) { throw ('HTTP ' + $r.Status + ' ' + $path) }
            $ids = @([regex]::Matches($r.Body, 'data-ks-id="(\d+)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
            if ($ids.Count -eq 0) { break }
            foreach ($x in $ids) { if (-not $all.Contains($x)) { $all.Add($x) } }
        }
        return ,$all
    }
    function Before($list, [string]$first, [string]$second) {
        $a = $list.IndexOf($first); $b = $list.IndexOf($second)
        return ($a -ge 0 -and $b -ge 0 -and $a -lt $b)
    }
    $stock = Add-StockSnapshot $fx @(20063)
    $visits = Add-VisitsSnapshot $fx @(20063, 21070)
    function Set-Row([decimal]$g) { Set-StockRow $stock[20063] ([ordered]@{ Giacenza = $g; Impegnata = 7 }) }
    $search = '/articoli.aspx?q=' + [Uri]::EscapeDataString('cavo rete')
    # Le visite entrano nel punteggio (LEAST(visite,999)) e sono una chiave di spareggio: il test le fissa (200/200, poi 300/200) e le
    # rimette dalla fotografia. L00 (visite pari: B davanti) e L01 (A con 100 visite in piu: davanti) insieme provano che il vantaggio
    # di A sta fra 0 e 100 punti, sotto il premio di 600: senza il premio A resterebbe davanti, quindi L02 prova proprio il premio.
    $restored = $false
    try {
        Set-Row 11
        Set-Visits $visits[20063] 200; Set-Visits $visits[21070] 200
        $o = Get-Order $search
        Add-Check (Before $o '21070' '20063') 'L00 controllo: netti >= 1 e visite pari, B davanti (A non ha vantaggio di base)'
        Set-Visits $visits[20063] 300
        $o = Get-Order $search
        Add-Check (Before $o '20063' '21070') 'L01 controllo: A con 100 visite in piu precede B (vantaggio fra 0 e 100, sotto il premio)'
        Set-Row 7.5
        $o = Get-Order $search
        Add-Check (Before $o '21070' '20063') 'L02 A a netto 0,5 perde il premio: B disponibile passa davanti'
        Set-Row 8
        $o = Get-Order $search
        Add-Check (Before $o '20063' '21070') 'L03 A a netto 1 riprende il premio: torna davanti'
        $o = Get-Order '/articoli.aspx?mr=297&ordinamento=P_disponibilita'
        Add-Check (Before $o '21393' '21665') 'L04 ordinamento Disponibilita: a pari offerta prima chi ha piu pezzi (X prima di Y, id minore)'
    } finally {
        $restored = Restore-LabFixture $fx
        Close-LabSite
    }
    Add-Check $restored 'L05 ripristino: riga di 20063 e visite di 20063 e 21070 identiche alla fotografia (confronto esatto)'
    foreach ($x in $e2e) { $failures.Add($x) }
}

if ($passes -eq 0) { $failures.Add('ZERO_CHECKS nessun controllo eseguito') }
Write-Host ('Test-CatalogSearchAvailabilityScore: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
