[CmdletBinding()]
param([switch]$SkipLab)
# SITE-HOME-BESTSELLERS-RANK-1A - "I piu scelti" della HOME: il punteggio commerciale dei 12 mesi (StorefrontSoldUnits) resta 10 minuti in
# StorefrontTenantScopedCache (chiave database + azienda + giorno; ritardo accettato dal PO il 16/12/2026); prezzo, giacenza, vetrina,
# listino e IVA restano letti dal vivo: prima gli id idonei, poi le righe complete delle prime `limit`.
# (A) sorgente: chiave, percorso di prima conservato, stessa SQL del punteggio, stessa data per chiave e parametri.
# (U) classe App_Code/StorefrontBestSellerRanking.vb compilata dal sorgente reale: punteggio Double (0,5 non sparisce; 1 e
#     1,0000000000000002 restano distinti), pareggi per data e id DESC, limite, soglia 4000/4001, colonne tipizzate.
# (B) LAB, sola lettura: per i listini 1-11, prezzo netto e lordo, le 120 righe (id:TCid) della SQL di prima (join del punteggio, ORDER BY,
#     LIMIT) sono identiche a OrderTop della classe sugli id idonei, con la variante scelta dalla stessa ROW_NUMBER. Solo ASCII (PS 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$fail = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }
function Flat([string]$s) { return [regex]::Replace($s, '\s+', ' ') }
function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start, [StringComparison]::Ordinal); if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length, [StringComparison]::Ordinal); if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i + $end.Length)
}

Write-Host '(A) sorgente'
$vb = [IO.File]::ReadAllText((Join-Path $root 'Default.aspx.vb'))
$pool = Flat (Get-Block $vb 'Private Function GetBestSellerPool(' 'End Function')
Note ($pool.Contains('Dim today As Date = Date.Today') -and $pool.Contains('StorefrontTenantScopedCache.GetOrLoad(Of StorefrontBestSellerRanking)( "HomeBestSellerRanking", StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), companyId, StorefrontBestSellerRanking.ExtraKey(today), HomeBestSellerRankingSeconds, Function() ReadHomeBestSellerRanking(companyId, today))')) 'A01 chiave della cache: database configurato, azienda, giorno (la stessa data dei parametri)'
Note ($pool.Contains('Dim companyId As Integer = GetCurrentAziendaId()') -and $pool.Contains('If companyId > 0 Then')) 'A02 azienda della richiesta, nessuna cache senza azienda'
Note ($vb.Contains('Private Const HomeBestSellerRankingSeconds As Integer = 600')) 'A03 durata 10 minuti'
Note ($pool.Contains('If ranking Is Nothing Then Return GetBestSellerPoolLive(limit)') -and $pool.Contains('If rankedIds.Length = 0 Then Return GetBestSellerPoolLive(limit)') -and
      $pool.Contains('If eligible Is Nothing Then Return GetBestSellerPoolLive(limit)')) 'A04 errore o lista troppo lunga: percorso di prima, mai un gruppo vuoto per errore'
$live = Flat (Get-Block $vb 'Private Function GetBestSellerPoolLive(' 'End Function')
Note ($live.Contains('Return QueryProducts("COALESCE(ca.CommercialScore,0)>0", "CommercialScore DESC, LastCommercialActivity DESC, id DESC, TCid ASC", limit, False, False, True)')) 'A05 percorso di prima invariato'
$read = Flat (Get-Block $vb 'Private Function ReadHomeBestSellerRanking(' 'End Function')
Note ($read.Contains('New MySqlCommand(BuildHomeCommercialActivitySql(), conn)') -and $read.Contains('"@commercialStart", MySqlDbType.Date).Value = today.AddMonths(-12)') -and
      $read.Contains('"@commercialEnd", MySqlDbType.Date).Value = today.AddDays(1)') -and $read.Contains('reader.GetDouble(1)') -and $read.Contains('Return Nothing')) 'A06 stessa SQL e stessi parametri del punteggio, Double senza conversioni, errore = Nothing'
Note ($pool.Contains('TryLoadProducts("v.id IN (" & rankedIds & ") AND aBase.id IN (" & rankedIds & ")", "id", 0, idsOnly:=True)') -and
      $pool.Contains('QueryProducts("v.id IN (" & topSql & ") AND aBase.id IN (" & topSql & ")", "id DESC, TCid ASC", 0, False, False, False, True)') -and
      $pool.Contains('Return ranking.ApplyRanking(rows, topIds)')) 'A07 id idonei dal vivo, poi righe complete delle prime limit (una variante per articolo)'
Note ((Flat $vb).Contains('If idsOnly Then '' SITE-HOME-BESTSELLERS-RANK-1A: only the ids of the eligible rows (same filters and parameters), without moving full rows. Dim eligibleIdsSql As String = sql.ToString() sql.Clear() sql.Append("SELECT DISTINCT homeIds.id FROM (").Append(eligibleIdsSql).Append(") homeIds ") ElseIf commercialRanking OrElse onePerArticle Then')) 'A08 la lettura degli id usa gli stessi filtri di TryLoadProducts'

Write-Host '(U) classe compilata'
$rankSrc = [IO.File]::ReadAllText((Join-Path $root 'App_Code\StorefrontBestSellerRanking.vb'))
$soldSrc = [IO.File]::ReadAllText((Join-Path $root 'App_Code\StorefrontSoldUnits.vb'))
$ns = 'KsBest' + [Guid]::NewGuid().ToString('N')
function Wrap([string]$src) {
    $lines = $src -split "`r?`n"
    $imports = @($lines | Where-Object { $_ -match '^(Imports|Option) ' })
    $body = @($lines | Where-Object { $_ -notmatch '^(Imports|Option) ' })
    return @{ head = ($imports -join "`r`n"); body = ($body -join "`r`n") }
}
$a = Wrap $rankSrc; $b = Wrap $soldSrc
$heads = @(($a.head + "`r`n" + $b.head) -split "`r`n" | Where-Object { $_ -match '^Imports ' } | Select-Object -Unique)
$code = ($heads -join "`r`n") + "`r`nNamespace $ns`r`n" + $a.body + "`r`n" + $b.body + "`r`nEnd Namespace`r`n"
$types = $null
try { $types = Add-Type -TypeDefinition $code -Language VisualBasic -ReferencedAssemblies 'System.Data', 'System.Xml', 'System.Web' -PassThru -ErrorAction Stop }
catch { Note $false ('U00 compilazione: ' + $_.Exception.Message) }
if ($null -ne $types) {
    $RankType = @($types | Where-Object { $_.Name -eq 'StorefrontBestSellerRanking' })[0]
    $S = @($types | Where-Object { $_.Name -eq 'StorefrontSoldUnits' })[0]
    $T = [Tuple``3[int, double, datetime]]
    function New-Ranking($rows) {
        $list = [Collections.Generic.List[Tuple[int,double,datetime]]]::new()
        foreach ($e in $rows) { $list.Add((New-Object 'Tuple[int,double,datetime]' ([int]$e[0]), ([double]$e[1]), ([datetime]$e[2]))) }
        $argv = New-Object object[] 1; $argv[0] = $list.PSObject.BaseObject; return $RankType.GetConstructors()[0].Invoke($argv)
    }
    $d1 = [datetime]'2026-12-01'; $d2 = [datetime]'2026-12-10'
    $rk = New-Ranking @(@(10, 0.5, $d1), @(11, 1.0000000000000002, $d1), @(12, 1.0, $d1), @(13, 3.0, $d1), @(14, 3.0, $d2), @(15, 3.0, $d2), @(16, 0.0, $d2), @(17, -2.0, $d2), @(0, 9.0, $d2))
    $ids = New-Object 'Collections.Generic.List[int]'; foreach ($i in @(10, 11, 12, 13, 14, 15, 16, 17, 99, 14)) { $ids.Add($i) }
    $top = $rk.OrderTop($ids, 0)
    Note ((@($top) -join ',') -eq '15,14,13,11,12,10') ('U01 ordine: punteggio DESC (Double), data DESC, id DESC; 0,5 resta; punteggi <=0, id fuori classifica e doppioni esclusi (' + (@($top) -join ',') + ')')
    Note ($rk.Count -eq 6) 'U02 la classifica tiene solo id >0 con punteggio >0'
    Note ((@($rk.OrderTop($ids, 2)) -join ',') -eq '15,14') 'U03 limite'
    Note ((@($rk.OrderTop((New-Object 'Collections.Generic.List[int]'), 5)).Count -eq 0)) 'U04 nessun id idoneo: lista vuota'
    $big = @(); for ($i = 1; $i -le 4001; $i++) { $big += , @($i, 1.0, $d1) }
    $r4001 = New-Ranking $big
    $r4000 = New-Ranking ($big[0..3999])
    Note ($r4001.IdListSql(4000) -eq '' -and $r4000.IdListSql(4000).Split(',').Count -eq 4000 -and $r4000.IdListSql(4000).StartsWith('1,2,3,')) 'U05 soglia: 4000 id in lista, 4001 = percorso di prima (mai troncata)'
    Note ($RankType::ExtraKey([datetime]'2026-12-16 23:59:59') -eq '20261216' -and $RankType::ExtraKey([datetime]'2026-12-17') -eq '20261217') 'U06 chiave del giorno'
    $dt = New-Object Data.DataTable
    $null = $dt.Columns.Add('id', [int]); $null = $dt.Columns.Add('TCid', [long]); $null = $dt.Columns.Add('CommercialScore', [long]); $null = $dt.Columns.Add('LastCommercialActivity', [string]); $null = $dt.Columns.Add('Prezzo', [decimal])
    foreach ($e in @(@(10, -1, 7.5), @(11, 3, 9.9), @(14, -1, 1.25))) { $null = $dt.Rows.Add($e[0], [long]$e[1], [long]0, $null, [decimal]$e[2]) }
    $order = New-Object 'Collections.Generic.List[int]'; foreach ($i in @(14, 11, 13, 10)) { $order.Add($i) }
    $out = $rk.ApplyRanking($dt, $order)
    $seq = (@($out.Rows | ForEach-Object { [string]$_['id'] + ':' + [string]$_['TCid'] + ':' + ([decimal]$_['Prezzo']).ToString([Globalization.CultureInfo]::InvariantCulture) }) -join ',')
    Note ($seq -eq '14:-1:1.25,11:3:9.9,10:-1:7.5') ('U07 righe nell''ordine della classifica, id senza riga saltato, colonne copiate (' + $seq + ')')
    Note ($out.Columns['CommercialScore'].DataType -eq [double] -and $out.Columns['LastCommercialActivity'].DataType -eq [datetime] -and
          [double]$out.Rows[2]['CommercialScore'] -eq 0.5 -and [double]$out.Rows[1]['CommercialScore'] -eq 1.0000000000000002 -and [datetime]$out.Rows[0]['LastCommercialActivity'] -eq $d2) 'U08 punteggio Double e data dalla classifica (0,5 e 1,0000000000000002 intatti)'
}

if ($SkipLab) { if ($fail.Count -gt 0) { Write-Host ('HOME_BESTSELLER_RANKING FAIL ' + $fail.Count); exit 1 }; Write-Host 'HOME_BESTSELLER_RANKING PASS (senza LAB)'; exit 0 }
if ($null -eq $types) { Write-Host ('HOME_BESTSELLER_RANKING FAIL ' + $fail.Count); exit 1 }

Write-Host '(B) LAB: stesse 120 righe della SQL di prima'
. (Join-Path $root 'Tools\KeepStoreLabSiteHttp.ps1')
. (Join-Path $root 'Tools\KeepStoreLabStockFixture.ps1')
$set = "SET @commercialCompany=1, @commercialStart=CURDATE() - INTERVAL 12 MONTH, @commercialEnd=CURDATE() + INTERVAL 1 DAY; SET SESSION group_concat_max_len = 50000000;`n"
$ca = $S::BuildCommercialActivitySql('')
$caRows = [Collections.Generic.List[Tuple[int,double,datetime]]]::new()
foreach ($line in @(Invoke-SqlChecked ($set + "SELECT ArticoliId, CAST(CommercialScore AS CHAR) AS s, LastCommercialActivity FROM ($ca) z;"))) {
    $c = ([string]$line).Split("`t")
    if ($c.Count -eq 3 -and $c[0] -match '^[0-9]+$') { $caRows.Add((New-Object 'Tuple[int,double,datetime]' ([int]$c[0]), ([double]::Parse($c[1], [Globalization.CultureInfo]::InvariantCulture)), ([datetime]::Parse($c[2], [Globalization.CultureInfo]::InvariantCulture)))) }
}
$argv = New-Object object[] 1; $argv[0] = $caRows.PSObject.BaseObject; $ranking = $RankType.GetConstructors()[0].Invoke($argv)
Note ($ranking.Count -gt 300) ('B00 classifica del LAB non vuota (' + $ranking.Count + ' articoli)')
$idList = $ranking.IdListSql(4000)
$net = '(COALESCE(stk.Giacenza,0)-COALESCE(stk.Impegnata,0))'
$from = "FROM vsuperarticoli v INNER JOIN articoli aBase ON aBase.id = v.id LEFT JOIN articoli_giacenze stk ON stk.MagazziniId=1 AND stk.ArticoliId=v.id AND stk.TCid=COALESCE(v.TCid,-1) "
$checked = 0
foreach ($listino in 1..11) {
    foreach ($price in @('COALESCE(v.Prezzo,0)', 'COALESCE(v.PrezzoIvato,0)')) {
        $key = 'L' + $listino + '-' + $(if ($price.Contains('Ivato')) { 'lordo' } else { 'netto' })
        $where = "WHERE v.NListino=$listino AND COALESCE(v.id,0)>0 AND COALESCE(aBase.Abilitato,1)=1 AND COALESCE(v.Vetrina,0)=1 AND (COALESCE(v.TCid,-1)=-1 OR v.TCid>0) AND $net>=1 AND $price>0 "
        $old = "SELECT GROUP_CONCAT(CONCAT(id,':',tc) ORDER BY s DESC, l DESC, id DESC, tc ASC SEPARATOR ',') AS ksval FROM (SELECT * FROM (SELECT v.id, COALESCE(v.TCid,-1) AS tc, ca.CommercialScore AS s, ca.LastCommercialActivity AS l, " +
               "ROW_NUMBER() OVER (PARTITION BY v.id ORDER BY COALESCE(v.TCid,-1) ASC) AS rn $from INNER JOIN ($ca) ca ON ca.ArticoliId=v.id $where AND COALESCE(ca.CommercialScore,0)>0) x " +
               "WHERE rn=1 ORDER BY s DESC, l DESC, id DESC, tc ASC LIMIT 120) y;"
        $new = "SELECT GROUP_CONCAT(CONCAT(id,':',tc) ORDER BY id SEPARATOR ',') AS ksval FROM (SELECT v.id, COALESCE(v.TCid,-1) AS tc, ROW_NUMBER() OVER (PARTITION BY v.id ORDER BY COALESCE(v.TCid,-1) ASC) AS rn " +
               "$from $where AND v.id IN ($idList) AND aBase.id IN ($idList)) x WHERE rn=1;"
        $oldList = Get-SqlCheckedScalar ($set + $old)
        $pairs = Get-SqlCheckedScalar ($set + $new)
        $tc = @{}; $elig = New-Object 'Collections.Generic.List[int]'
        foreach ($p in $pairs.Split(',')) { $q = $p.Split(':'); if ($q.Count -eq 2) { $tc[[int]$q[0]] = $q[1]; $elig.Add([int]$q[0]) } }
        $newList = (@($ranking.OrderTop($elig, 120) | ForEach-Object { [string]$_ + ':' + $tc[[int]$_] }) -join ',')
        $n = @($oldList.Split(',')).Count
        $checked += $n
        Note ($oldList -eq $newList -and $n -gt 0) ('B ' + $key + ' ' + $n + ' righe id:TCid identiche e nello stesso ordine')
    }
}
Note ($checked -ge 2000) ('B01 confronti non vuoti (' + $checked + ' righe)')
if ($fail.Count -gt 0) { Write-Host ('HOME_BESTSELLER_RANKING FAIL ' + $fail.Count); exit 1 }
Write-Host 'HOME_BESTSELLER_RANKING PASS'
exit 0
