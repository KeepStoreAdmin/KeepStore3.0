[CmdletBinding()]
param([switch]$SkipLab)
# SITE-PDP-SIMILAR-QUERY-1A - scheda prodotto: "Scopri articoli simili" e i ripieghi automatici di compatibili e collegati leggono
# lo stesso gruppo (categoria, tipologia, marca) partendo dagli id di articoli (tabella derivata con DISTINCT, che MySQL non fonde)
# invece di filtrare la vista: MySQL non legge piu tutti gli articoli dalla tabella marche.
# Parti: (S) controlli sul sorgente di articolo.aspx.vb; (L) LAB: per un campione di articoli (gruppi grandi e piccoli, piu listini)
# la query di prima e quella nuova danno le stesse righe nello stesso ordine; la nuova e piu veloce sul gruppo piu grande.
# Sola lettura sul LAB. ASCII only (PS 5.1).
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$fail = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }
function Get-Body([string]$text, [string]$signature, [string]$endMarker) {
    $k = $text.IndexOf($signature)
    if ($k -lt 0) { return '' }
    return $text.Substring($k, $text.IndexOf($endMarker, $k) - $k)
}

$orderTail = 'ORDER BY (ROUND(v.Giacenza-v.Impegnata,5)>=1) DESC, v.InOfferta DESC, v.visite DESC, v.id DESC'

Write-Host 'Static: articolo.aspx.vb'
$pdp = [IO.File]::ReadAllText((Join-Path $Root 'articolo.aspx.vb'))
$helper = Get-Body $pdp 'Private Function SimilarGroupSql(' "`r`n    End Function`r`n"
$similar = Get-Body $pdp 'Private Function LoadSimilarProducts(' "`r`n    End Function`r`n"
$fallback = Get-Body $pdp 'Private Function LoadSmartRelationFallback(' "`r`n    End Function`r`n"
Check ($helper.Length -gt 0 -and $similar.Length -gt 0 -and $fallback.Length -gt 0) 'S00 SimilarGroupSql, LoadSimilarProducts and LoadSmartRelationFallback exist'
Check ($helper -match [regex]::Escape('"(SELECT DISTINCT id FROM articoli WHERE " & column & "=?grp AND id<>?id) c JOIN vsuperarticoli v ON v.id=c.id"') -and
       $helper -match [regex]::Escape('"WHERE v.NListino=?n ' + $orderTail + ' LIMIT " & SafeLimit(maxItems)') -and
       $helper -match 'RelatedSelectSql\(') 'S01 the group is read from articoli ids (DISTINCT derived table), same view, listino filter, order and limit'
Check ($helper -match 'Select Case groupColumn' -and $helper -match 'Case "CategorieId", "TipologieId", "MarcheId"' -and $helper -match 'Case Else\s+Throw New ArgumentOutOfRangeException') 'S02 the group column comes from a closed list'
$bodies = $similar + $fallback
Check ($bodies -notmatch 'v\.(CategorieId|TipologieId|MarcheId)=\?') 'S03 no group filter on the view left in the similar and fallback queries'
Check (([regex]::Matches($similar, 'SimilarGroupSql\("(CategorieId|TipologieId|MarcheId)", maxItems\)')).Count -eq 3 -and
       ([regex]::Matches($fallback, 'SimilarGroupSql\("(CategorieId|TipologieId|MarcheId)", maxItems\)')).Count -eq 3) 'S04 the six queries use the helper (3 similar, 3 fallback)'
$bound = 0; foreach ($pair in @(@('CategorieId', 'catId'), @('TipologieId', 'tipologiaId'), @('MarcheId', 'marcaId'))) { $bound += ([regex]::Matches($bodies, 'SimilarGroupSql\("' + $pair[0] + '", maxItems\)\s+\w+\.Parameters\.AddWithValue\("\?n", _listino\)\s+\w+\.Parameters\.AddWithValue\("\?id", _id\)\s+\w+\.Parameters\.AddWithValue\("\?grp", ' + $pair[1] + '\)')).Count }
Check (([regex]::Matches($bodies, 'Parameters\.AddWithValue\("\?grp", ')).Count -eq 6 -and $bound -eq 6 -and ([regex]::Matches($bodies, 'Parameters\.AddWithValue\("\?id", _id\)')).Count -eq 6 -and
       ([regex]::Matches($bodies, 'Parameters\.AddWithValue\("\?n", _listino\)')).Count -eq 6) 'S05 every query binds listino, current article and the value of its own group'
Check ($similar.IndexOf('"CategorieId"') -lt $similar.IndexOf('"TipologieId"') -and $similar.IndexOf('"TipologieId"') -lt $similar.IndexOf('"MarcheId"')) 'S06 similar order unchanged: category, type, brand'

if (-not $SkipLab) {
    Write-Host 'LAB: old and new query give the same rows'
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-sim-' + [Guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory -Path $tmp)
    $labSql = Join-Path $Root 'Tools\Invoke-KeepStoreLabSql.ps1'
    function Invoke-LabSql([string]$sql) {
        $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql'); [IO.File]::WriteAllText($f, $sql, (New-Object Text.UTF8Encoding($false)))
        $o = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f -MaxChars 2000000
        if ($LASTEXITCODE -ne 0) { throw ('LAB_SQL ' + ($o -join ' ')) }
        return @($o)
    }
    try {
        # Sample: one article from the 4 biggest and 2 small categories, the 3 biggest types and brands, 17378, 20150; the 2 most used listini.
        $pick = @"
SELECT CONCAT('ksa=', a.id, ':', a.CategorieId, ':', a.TipologieId, ':', a.MarcheId) FROM articoli a JOIN (
 (SELECT MIN(id) id FROM articoli WHERE CategorieId>0 GROUP BY CategorieId ORDER BY COUNT(*) DESC LIMIT 4)
 UNION (SELECT MIN(id) FROM articoli WHERE CategorieId>0 GROUP BY CategorieId HAVING COUNT(*) BETWEEN 2 AND 15 ORDER BY CategorieId LIMIT 2)
 UNION (SELECT MAX(id) FROM articoli WHERE TipologieId>0 GROUP BY TipologieId ORDER BY COUNT(*) DESC LIMIT 3)
 UNION (SELECT MAX(id) FROM articoli WHERE MarcheId>0 GROUP BY MarcheId ORDER BY COUNT(*) DESC LIMIT 3)
 UNION (SELECT 17378) UNION (SELECT 20150)) s ON s.id=a.id;
SELECT CONCAT('ksl=', NListino) FROM articoli_listini GROUP BY NListino ORDER BY COUNT(*) DESC, NListino LIMIT 2;
"@
        $o = Invoke-LabSql $pick
        $arts = @($o | Where-Object { $_ -like 'ksa=*' } | ForEach-Object { $p = $_.Substring(4).Split(':'); [pscustomobject]@{ Id = [int]$p[0]; Cat = [int]$p[1]; Tip = [int]$p[2]; Mar = [int]$p[3] } })
        $lists = @($o | Where-Object { $_ -like 'ksl=*' } | ForEach-Object { [int]$_.Substring(4) })
        Check ($arts.Count -ge 10 -and $lists.Count -ge 1) ('L00 sample of ' + $arts.Count + ' articles and ' + $lists.Count + ' listini')
        # Fields AppendRelated reads (in order) + the row's own promo prices after '#': two rows of the same article (two overlapping
        # offers) differ only there and tie on every ORDER BY key, so their order was never fixed; the page resolves the price with
        # the promotion model and keeps the first row of each article. Sequence compared on the read fields, set compared on all.
        $cols = 'v.id, v.TCid, v.Codice, v.Ean, v.Descrizione1, v.Img1, v.Img2, extraImages.Img5, v.Prezzo, v.PrezzoIvato, v.IdIvaRC, v.ValoreIvaRC, v.InOfferta, v.CategorieId, v.TipologieId, v.MarcheId, v.MarcheDescrizione, v.TipologieDescrizione, v.Giacenza, v.Impegnata, v.Disponibilita, v.InOrdine, tg.Descrizione, cl.Descrizione, ''~#PROMO#~'', v.PrezzoPromo, v.PrezzoPromoIvato'
        $joins = 'LEFT JOIN (SELECT id AS ImageArticleId, Img5, Img6 FROM articoli) extraImages ON extraImages.ImageArticleId=v.id LEFT JOIN articoli_tagliecolori atc ON atc.id=v.TCid LEFT JOIN taglie tg ON tg.id=atc.TagliaId LEFT JOIN colori cl ON cl.id=atc.ColoreId'
        $sb = New-Object Text.StringBuilder
        $cases = New-Object Collections.Generic.List[string]
        foreach ($a in $arts) {
            foreach ($l in $lists) {
                foreach ($g in @(@('CategorieId', $a.Cat), @('TipologieId', $a.Tip), @('MarcheId', $a.Mar))) {
                    if ($g[1] -le 0) { continue }
                    $tag = [string]$a.Id + '/' + $l + '/' + $g[0]
                    $cases.Add($tag)
                    $sel = "SELECT CONCAT_WS('|', '" + $tag + "', " + $cols + ") AS r FROM "
                    [void]$sb.AppendLine("SELECT 'kso=' AS m; " + $sel + "vsuperarticoli v " + $joins + " WHERE v.NListino=" + $l + " AND v.id<>" + $a.Id + " AND v." + $g[0] + "=" + $g[1] + " " + $orderTail + " LIMIT 10;")
                    [void]$sb.AppendLine("SELECT 'ksn=' AS m; " + $sel + "(SELECT DISTINCT id FROM articoli WHERE " + $g[0] + "=" + $g[1] + " AND id<>" + $a.Id + ") c JOIN vsuperarticoli v ON v.id=c.id " + $joins + " WHERE v.NListino=" + $l + " " + $orderTail + " LIMIT 10;")
                }
            }
        }
        $out = Invoke-LabSql $sb.ToString()
        $old = @{}; $new = @{}; $mode = ''
        foreach ($line in $out) {
            if ($line -eq 'kso=') { $mode = 'o'; continue }
            if ($line -eq 'ksn=') { $mode = 'n'; continue }
            $i = $line.IndexOf('|'); if ($i -le 0 -or $mode -eq '') { continue }
            $tag = $line.Substring(0, $i); if (-not $cases.Contains($tag)) { continue }
            $target = if ($mode -eq 'o') { $old } else { $new }
            if (-not $target.ContainsKey($tag)) { $target[$tag] = New-Object Collections.Generic.List[string] }
            $target[$tag].Add($line)
        }
        $same = 0; $rows = 0; $diff = @()
        foreach ($tag in $cases) {
            $a1 = if ($old.ContainsKey($tag)) { $old[$tag] -join "`n" } else { '' }
            $b1 = if ($new.ContainsKey($tag)) { $new[$tag] -join "`n" } else { '' }
            $seqA = ($a1 -split "`n" | ForEach-Object { ($_ -split '~#PROMO#~')[0] }) -join "`n"; $seqB = ($b1 -split "`n" | ForEach-Object { ($_ -split '~#PROMO#~')[0] }) -join "`n"
            $setA = (($a1 -split "`n") | Sort-Object) -join "`n"; $setB = (($b1 -split "`n") | Sort-Object) -join "`n"
            if (($seqA -ceq $seqB) -and ($setA -ceq $setB)) { $same++; if ($old.ContainsKey($tag)) { $rows += $old[$tag].Count } } else { $diff += $tag }
        }
        Check ($diff.Count -eq 0) ('L01 same rows in the same order for ' + $same + ' of ' + $cases.Count + ' queries (' + $rows + ' rows)' + $(if ($diff.Count) { ' differ: ' + (($diff | Select-Object -First 5) -join ', ') } else { '' }))
        Check ($rows -ge 200) 'L02 the comparison covered enough rows'
        $selfShown = @($new.Values | ForEach-Object { $_ } | Where-Object { $p = $_.Split('|'); $p[0].Split('/')[0] -eq $p[1] })
        Check ($selfShown.Count -eq 0) 'L03 the current article is never among its own similar products'

        # Time: 5 runs of each form on the biggest category (old form reads every article through the brand table).
        $bigCat = [int](((Invoke-LabSql "SELECT CONCAT('ksc=', CategorieId, ':', MIN(id)) FROM articoli WHERE CategorieId>0 GROUP BY CategorieId ORDER BY COUNT(*) DESC, CategorieId LIMIT 1;") | Where-Object { $_ -like 'ksc=*' } | Select-Object -First 1).Substring(4).Split(':')[0])
        $bigId = [int](((Invoke-LabSql ("SELECT CONCAT('ksi=', MIN(id)) FROM articoli WHERE CategorieId=" + $bigCat + ";")) | Where-Object { $_ -like 'ksi=*' } | Select-Object -First 1).Substring(4))
        $big = [pscustomobject]@{ Id = $bigId; Cat = $bigCat }; $l = $lists[0]
        $full = 'SELECT v.id, v.TCid, v.Codice, v.Ean, v.Descrizione1, v.Descrizione2, v.Img1, v.Img2, v.Img3, v.Img4, extraImages.Img5, extraImages.Img6, v.InOfferta, v.CategorieId, v.TipologieId, v.MarcheId, v.SettoriDescrizione, v.CategorieDescrizione, v.TipologieDescrizione, v.MarcheDescrizione, v.Prezzo, v.PrezzoIvato, v.IdIvaRC, v.ValoreIvaRC, v.PrezzoPromo, v.PrezzoPromoIvato, v.Giacenza, v.Impegnata, v.Disponibilita, v.InOrdine, tg.Descrizione AS TCTaglia, cl.Descrizione AS TCColore FROM '
        $q1 = $full + "vsuperarticoli v " + $joins + " WHERE v.NListino=" + $l + " AND v.id<>" + $big.Id + " AND v.CategorieId=" + $big.Cat + " " + $orderTail + " LIMIT 10"
        $q2 = $full + "(SELECT DISTINCT id FROM articoli WHERE CategorieId=" + $big.Cat + " AND id<>" + $big.Id + ") c JOIN vsuperarticoli v ON v.id=c.id " + $joins + " WHERE v.NListino=" + $l + " " + $orderTail + " LIMIT 10"
        # The queries run as the page sends them (rows returned and discarded), 5 times each, alternated after one warm-up each.
        $t = $q1 + '; ' + $q2 + '; SET @t0=NOW(6); ' + (($q1 + '; ') * 5) + 'SET @t1=NOW(6); ' + (($q2 + '; ') * 5) + "SET @t2=NOW(6); SELECT CONCAT('kst=', TIMESTAMPDIFF(MICROSECOND,@t0,@t1), ':', TIMESTAMPDIFF(MICROSECOND,@t1,@t2));"
        $tt = ((Invoke-LabSql $t) | Where-Object { $_ -like 'kst=*' } | Select-Object -First 1).Substring(4).Split(':')
        $msOld = [double]$tt[0] / 5000.0; $msNew = [double]$tt[1] / 5000.0
        Write-Host ('  category ' + $big.Cat + ': before ' + $msOld.ToString('0.0', [Globalization.CultureInfo]::InvariantCulture) + ' ms, now ' + $msNew.ToString('0.0', [Globalization.CultureInfo]::InvariantCulture) + ' ms per query')
        Check ($msNew -lt $msOld * 0.9) 'L04 the new form is at least 10% faster on the biggest category (full page SQL)'
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force
    }
}

if ($fail.Count -gt 0) { Write-Host ('FAIL ' + $fail.Count); exit 1 }
Write-Host 'PASS'
exit 0
