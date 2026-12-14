[CmdletBinding()]
param()
# SITE-HOME-COST-1A - la giacenza dei gruppi della HOME si legge con una join diretta sull'indice UNIQUE idxTC
# invece di ricostruire a ogni query la giacenza di tutto il magazzino 1. Il test confronta sul database LAB, ramo per ramo,
# la SQL con la sottoquery di prima e con quella scritta in Default.aspx.vb (letta dal file): righe complete, ordine e LIMIT.
# Rami: normale (LEFT, netto>=1), in arrivo (LEFT, netto>=1 OR InOrdine>0), offerte (senza LIMIT), scoperta (INNER, disponibile>=1),
# una variante per articolo (ROW_NUMBER), recenti (IN), tutte le righe senza filtro di giacenza; listini 1 e 2; prezzo netto e lordo.
# Dati di prova (ripristinati): Impegnata frazionaria, impegnata oltre la giacenza, riga magazzino 1 TCId 5 (la vista ne fa una variante), riga magazzino 2.
# Solo database LAB (Tools/Invoke-KeepStoreLabSql.ps1, identita verificata). Solo ASCII (PS 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$fail = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }

$oldJoinLeft = 'LEFT JOIN (SELECT ArticoliId, TCId, MAX(COALESCE(Giacenza,0)) AS Giacenza, MAX(COALESCE(Impegnata,0)) AS Impegnata FROM articoli_giacenze WHERE MagazziniId=1 GROUP BY ArticoliId, TCId HAVING COUNT(*)=1) stk ON stk.ArticoliId=v.id AND stk.TCId=COALESCE(v.TCid,-1) '
$oldJoinInner = 'INNER' + $oldJoinLeft.Substring(4)

# La join della giacenza come la scrive TryLoadProducts: righe da sql.Append(If(catalogDiscovery, ...)) fino a "stk ON".
function Get-CodeJoins([string]$vb) {
    $vb = $vb -replace "`r`n", "`n"
    $i = $vb.IndexOf('Private Function TryLoadProducts(')
    if ($i -lt 0) { throw 'TryLoadProducts non trovato' }
    $s = $vb.IndexOf('sql.Append(If(catalogDiscovery, "INNER JOIN', $i)
    $e = $vb.IndexOf(' stk ON', $s)
    if ($s -lt 0 -or $e -lt 0) { throw 'join della giacenza non trovata' }
    $e = $vb.IndexOf("`n", $e)
    $lines = $vb.Substring($s, $e - $s).Split("`n") | Where-Object { $_.Trim().StartsWith('sql.Append(') }
    $first = [regex]::Matches($lines[0], '"([^"]*)"')
    if ($first.Count -ne 2) { throw 'prima riga della join inattesa' }
    $rest = ''
    foreach ($l in ($lines | Select-Object -Skip 1)) {
        $m = [regex]::Matches($l, '"([^"]*)"')
        if ($m.Count -ne 1) { throw ('riga della join inattesa: ' + $l.Trim()) }
        $rest += $m[0].Groups[1].Value
    }
    return @(($first[1].Groups[1].Value + $rest), ($first[0].Groups[1].Value + $rest))
}

$code = [IO.File]::ReadAllText((Join-Path $root 'Default.aspx.vb'))
$joins = Get-CodeJoins $code
$newLeft = $joins[0]; $newInner = $joins[1]
Write-Host '(A) sorgente'
Note ($newLeft -ceq 'LEFT JOIN articoli_giacenze stk ON stk.MagazziniId=1 AND stk.ArticoliId=v.id AND stk.TCid=COALESCE(v.TCid,-1) ') 'A01 la HOME legge la riga di giacenza del candidato con la join diretta sull''indice unico (nessun GROUP BY del magazzino)'
Note ($newLeft.StartsWith('LEFT JOIN') -and $newInner.StartsWith('INNER JOIN')) 'A02 LEFT per i gruppi, INNER solo per la scoperta'

Write-Host '(B) LAB: stessa risposta della sottoquery di prima'
. (Join-Path $root 'Tools\KeepStoreLabSiteHttp.ps1')
. (Join-Path $root 'Tools\KeepStoreLabSiteGuard.ps1')
if (-not (Lock-LabSiteTests)) { Write-Host 'LAB_BUSY: un altro test usa il LAB'; exit 1 }
. (Join-Path $root 'Tools\KeepStoreLabStockFixture.ps1')

$cols = "v.id, COALESCE(v.TCid,-1) AS tc, COALESCE(stk.Giacenza,0) AS g, COALESCE(stk.Impegnata,0) AS i, COALESCE(v.Prezzo,0) AS p, COALESCE(v.InOrdine,0) AS io, v.DataCreazione AS dc, COALESCE(v.Visite,0) AS vi"
$net = '(COALESCE(stk.Giacenza,0)-COALESCE(stk.Impegnata,0))'
function Get-BranchSql([string]$join, [string]$listino, [string]$price, [string]$where, [string]$order, [int]$limit, [switch]$OnePerArticle) {
    $inner = "SELECT $cols" + $(if ($OnePerArticle) { ', ROW_NUMBER() OVER (PARTITION BY v.id ORDER BY COALESCE(v.TCid,-1) ASC) AS o' } else { '' }) +
        " FROM vsuperarticoli v INNER JOIN articoli aBase ON aBase.id = v.id $join" +
        "WHERE v.NListino=$listino AND COALESCE(v.id,0)>0 AND COALESCE(aBase.Abilitato,1)=1 AND COALESCE(v.Vetrina,0)=1 AND (COALESCE(v.TCid,-1)=-1 OR v.TCid>0) AND $price AND $where"
    if ($OnePerArticle) { $inner = "SELECT * FROM ($inner) c WHERE o=1" }
    $q = "SELECT x.*, ROW_NUMBER() OVER () AS rn FROM ($inner ORDER BY $order" + $(if ($limit -gt 0) { " LIMIT $limit" } else { '' }) + ') x'
    return "SELECT COUNT(*) AS n, MD5(COALESCE(GROUP_CONCAT(CONCAT_WS(':', id, tc, COALESCE(g,'N'), COALESCE(i,'N'), p, io) ORDER BY rn SEPARATOR ','),'')) AS ho, MD5(COALESCE(GROUP_CONCAT(CONCAT_WS(':', id, tc, COALESCE(g,'N'), COALESCE(i,'N'), p, io) ORDER BY CONCAT_WS(':', id, tc, COALESCE(g,'N'), COALESCE(i,'N'), p, io) SEPARATOR ','),'')) AS hs, COUNT(DISTINCT id, tc) AS nd FROM ($q) y"
}

$fx = Start-LabFixture
$restored = $false
try {
    # La join diretta e equivalente solo con l'indice UNIQUE (MagazziniId, ArticoliId, TCid): se manca, la HOME potrebbe raddoppiare righe.
    $idx = Get-SqlCheckedScalar "SELECT CONCAT(MIN(NON_UNIQUE), '|', GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX)) AS ksval FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND INDEX_NAME = 'idxTC';"
    Note ($idx -eq '0|MagazziniId,ArticoliId,TCid') ('B03 indice unico idxTC (MagazziniId, ArticoliId, TCid) presente (' + $idx + ')')
    # Articoli della vetrina del listino 1 con la riga canonica (magazzino 1, TCId -1) e netto >= 1.
    $ids = @((Get-SqlCheckedScalar "SELECT GROUP_CONCAT(id ORDER BY id) AS ksval FROM (SELECT DISTINCT v.id FROM vsuperarticoli v INNER JOIN articoli_giacenze g ON g.ArticoliId=v.id AND g.MagazziniId=1 AND g.TCid=-1 WHERE v.NListino=1 AND COALESCE(v.Vetrina,0)=1 AND COALESCE(v.TCid,-1)=-1 AND COALESCE(v.Prezzo,0)>0 AND COALESCE(g.Giacenza,0)-COALESCE(g.Impegnata,0)>=2 ORDER BY v.id LIMIT 4) a;").Split(',') | ForEach-Object { [int]$_ })
    if ($ids.Count -ne 4) { throw 'LAB: servono 4 articoli di prova' }
    $snap = Add-StockSnapshot $fx @($ids[0], $ids[1])
    Set-StockRow $snap[$ids[0]] ([ordered]@{ Giacenza = 1; Impegnata = 0.5 })
    Set-StockRow $snap[$ids[1]] ([ordered]@{ Giacenza = 1; Impegnata = 3 })
    $null = Add-OwnedStockRow $fx $ids[2] 1 5 ([ordered]@{ Giacenza = 99 })
    $null = Add-OwnedStockRow $fx $ids[3] 2 -1 ([ordered]@{ Giacenza = 50 })
    $idList = ($ids + @(1, 2, 3)) -join ','

    $branches = @(
        @{ k = 'normale';  where = "$net>=1"; order = 'dc DESC, id DESC, tc ASC'; limit = 60 },
        @{ k = 'arrivo';   where = "($net>=1 OR COALESCE(v.InOrdine,0)>0) AND COALESCE(v.InOrdine,0)>0"; order = 'io DESC, id DESC, tc ASC'; limit = 60 },
        @{ k = 'offerte';  where = "$net>=1 AND COALESCE(v.InOfferta,0)=1"; order = 'vi DESC, id DESC, tc ASC'; limit = 0 },
        @{ k = 'scoperta'; where = 'GREATEST(0,COALESCE(stk.Giacenza,0)-COALESCE(stk.Impegnata,0))>=1'; order = 'dc DESC, vi DESC, id DESC, tc ASC'; limit = 8; inner = $true },
        @{ k = 'variante'; where = "$net>=1"; order = 'dc DESC, id DESC, tc ASC'; limit = 60; one = $true },
        @{ k = 'recenti';  where = "$net>=1 AND v.id IN ($idList)"; order = 'id ASC, tc ASC'; limit = 0 },
        @{ k = 'tutte';    where = '1=1'; order = 'id ASC, tc ASC'; limit = 0 },
        @{ k = 'tuttescop'; where = '1=1'; order = 'id ASC, tc ASC'; limit = 0; inner = $true }
    )
    $sql = "SET SESSION group_concat_max_len = 50000000;`n"
    $keys = New-Object Collections.Generic.List[string]
    foreach ($listino in @('1', '2')) {
        foreach ($price in @('COALESCE(v.Prezzo,0)>0', 'COALESCE(v.PrezzoIvato,0)>0')) {
            foreach ($b in $branches) {
                $isInner = $b.ContainsKey('inner'); $isOne = $b.ContainsKey('one')
                $key = $b.k + '-L' + $listino + '-' + $(if ($price.Contains('Ivato')) { 'lordo' } else { 'netto' })
                $keys.Add($key)
                foreach ($variant in @(@('old', $(if ($isInner) { $oldJoinInner } else { $oldJoinLeft })), @('new', $(if ($isInner) { $newInner } else { $newLeft })))) {
                    $q = Get-BranchSql $variant[1] $listino $price $b.where $b.order $b.limit -OnePerArticle:$isOne
                    $sql += "SELECT '" + $key + '|' + $variant[0] + "' AS k, z.* FROM ($q) z;`n"
                }
            }
        }
    }
    $out = @(Invoke-SqlChecked $sql)
    $res = @{}
    foreach ($line in $out) { $c = ([string]$line).Split("`t"); if ($c.Count -eq 5 -and $c[0].Contains('|')) { $res[$c[0]] = $c } }
    $rowsSeen = 0
    foreach ($key in $keys) {
        $o = $res[$key + '|old']; $n = $res[$key + '|new']
        if ($null -eq $o -or $null -eq $n) { Note $false ('B ' + $key + ' risposta mancante'); continue }
        $rowsSeen += [int]$o[1]
        # Contenuto: sempre identico. Ordine: identico salvo pari dell'ORDER BY (stesso id e TCId in piu righe della vista, una per offerta),
        # che MySQL puo restituire in ordine diverso con piani diversi: dichiarato, non un fallimento.
        $sameContent = ($o[1] -eq $n[1] -and $o[3] -eq $n[3])
        $ties = ([int]$o[4] -lt [int]$o[1])
        Note ($sameContent -and ($o[2] -eq $n[2] -or $ties)) ('B ' + $key + ' righe=' + $o[1] + ' contenuto identico' + $(if ($o[2] -eq $n[2]) { ', ordine identico' } else { ', ordine diverso solo fra pari (' + ([int]$o[1] - [int]$o[4]) + ' righe ripetute)' }))
    }
    Note ($rowsSeen -gt 1000) ('B00 confronto non vuoto (' + $rowsSeen + ' righe)')
    # I dati di prova sono davvero nei confronti: frazionario fuori dal netto>=1 ma presente; la riga TCId 5 crea una variante nella vista che legge SOLO la sua giacenza (la riga -1 no); magazzino 2 ignorato.
    $probe = Get-SqlCheckedScalar ("SELECT CONCAT_WS('|', SUM(v.id=" + $ids[0] + " AND $net>=1), SUM(v.id=" + $ids[0] + "), SUM(v.id=" + $ids[1] + " AND $net>=1), SUM(v.id=" + $ids[2] + " AND v.TCid=5 AND stk.Giacenza=99), SUM(v.id=" + $ids[2] + " AND COALESCE(v.TCid,-1)=-1 AND stk.Giacenza=99), SUM(v.id=" + $ids[3] + " AND stk.Giacenza=50)) AS ksval FROM vsuperarticoli v INNER JOIN articoli aBase ON aBase.id = v.id " + $newLeft + "WHERE v.NListino=1 AND v.id IN ($idList);")
    Note ($probe -match '^0\|[1-9][0-9]*\|0\|1\|0\|0$') ('B01 dati di prova visti come previsto (' + $probe + ')')
} finally {
    $restored = Restore-LabFixture $fx
}
Note $restored 'B02 dati di prova ripristinati'
if ($fail.Count -gt 0) { Write-Host ('HOME_STOCK_JOIN FAIL ' + $fail.Count); exit 1 }
Write-Host 'HOME_STOCK_JOIN PASS'
exit 0
