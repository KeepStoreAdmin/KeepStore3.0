[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB (ospite): riga 32532 dell'articolo 20063 portata a netto 0,5 e rimessa identica alla fine.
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
$premium = 'scoreBuilder.Append(" + (CASE WHEN ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1 THEN 600 ELSE 0 END)")'
$sort = 'sortSql &= " ORDER BY (ROUND(Giacenza-Impegnata,5)>=1) DESC, InOfferta DESC, (Giacenza-Impegnata) DESC, id DESC"'
Add-Check ((Count-Of $vb $premium) -eq 1) 'S01 premio di 600 sul netto da 1 pezzo'
Add-Check (-not $vb.Contains('COALESCE(Disponibilita,0)>0')) 'S02 premio senza la colonna memorizzata'
Add-Check ((Count-Of $vb $sort) -eq 1) 'S03 ordinamento Disponibilita: disponibili, offerte, piu pezzi, id'
Add-Check (-not $vb.Contains('Disponibilita DESC')) 'S04 nessuna chiave sulla colonna memorizzata'
$i = $vb.IndexOf($premium); $j = $vb.IndexOf('searchScoreSql = scoreBuilder.ToString() & " AS SearchScore"')
Add-Check ($i -gt 0 -and $j -gt $i -and ($j - $i) -lt 800) 'S05 premio dentro SearchScore (dopo i contributi per parola, mai fra le chiavi di testa)'

# 2. LAB: HTTP reale da ospite.
if ($Lab) {
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false); $e2e = New-Object System.Collections.Generic.List[string]
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    $labUuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10'
    if ((Get-Scalar "SELECT @@server_uuid AS ksval;") -ne $labUuid) { throw 'LAB_IDENTITY' }
    # Coppia della ricerca "cavo rete": A = 20063 (riga 32532, netto 4), B = 21070 (netto 4); a netto pari A precede B.
    # Coppia dell'ordinamento nella marca di A: X = 21393 (netto 7), Y = 21665 (netto 6), stesse offerte (0), Y ha l'id maggiore.
    $rowKey = "id = 32532 AND ArticoliId = 20063 AND MagazziniId = 1 AND TCId = -1"
    $rowPrint = "SELECT CONCAT_WS('|', id, MagazziniId, ArticoliId, Giacenza, InOrdine, Disponibilita, Impegnata, ScortaMinima, TCid) AS ksval FROM articoli_giacenze WHERE $rowKey;"
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TRIGGERS WHERE EVENT_OBJECT_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = 'articoli_giacenze';") -ne '0') { throw 'LAB_TRIGGERS_PRESENT' }
    $before = Get-Scalar $rowPrint
    if ($before -ne '32532|1|20063|11.00000|30.00000|0.00000|7.00000|0.00000|-1') { throw 'LAB_FIXTURE_CHANGED' }
    $facts = Get-Scalar ("SELECT GROUP_CONCAT(CONCAT(v.id, ':', ROUND(v.Giacenza-v.Impegnata,5), ':', v.InOfferta, ':', a.MarcheId) ORDER BY v.id SEPARATOR ' ') AS ksval " +
        "FROM vsuperarticoli v JOIN articoli a ON a.id = v.id WHERE v.NListino = 1 AND v.id IN (21070, 21393, 21665);")
    if ($facts -ne '21070:4:0:297 21393:7:0:297 21665:6:0:297') { throw ('LAB_PAIR_FACTS_CHANGED ' + $facts) }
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
    function Set-Row([string]$assign) { $null = Invoke-Sql ("UPDATE articoli_giacenze SET $assign WHERE $rowKey AND @@server_uuid = '$labUuid';") -Write }
    $search = '/articoli.aspx?q=' + [Uri]::EscapeDataString('cavo rete')
    try {
        $o = Get-Order $search
        Add-Check (Before $o '20063' '21070') 'L01 controllo: a netto pari (4 e 4) A precede B'
        Set-Row 'Giacenza = 7.5, Impegnata = 7'
        $o = Get-Order $search
        Add-Check (Before $o '21070' '20063') 'L02 A a netto 0,5 perde il premio: B disponibile passa davanti'
        Set-Row 'Giacenza = 8, Impegnata = 7'
        $o = Get-Order $search
        Add-Check (Before $o '20063' '21070') 'L03 A a netto 1 riprende il premio: torna davanti'
        $o = Get-Order '/articoli.aspx?mr=297&ordinamento=P_disponibilita'
        Add-Check (Before $o '21393' '21665') 'L04 ordinamento Disponibilita: a pari offerta prima chi ha piu pezzi (7 prima di 6, id minore)'
    } finally {
        Set-Row 'Giacenza = 11, Impegnata = 7'
        $restored = ((Get-Scalar $rowPrint) -eq $before)
        Close-LabSite
    }
    Add-Check $restored 'L05 ripristino: riga 32532 identica a prima in tutte le colonne'
    foreach ($x in $e2e) { $failures.Add($x) }
}

if ($passes -eq 0) { $failures.Add('ZERO_CHECKS nessun controllo eseguito') }
Write-Host ('Test-CatalogSearchAvailabilityScore: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
