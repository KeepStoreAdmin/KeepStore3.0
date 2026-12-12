# SITE-PERF-2C5: catalog search. The search WHERE (up to ~50 LIKE in OR, also on DescrizioneLunga) ran twice per request: once in
# the results query and once in the query of the ids used by the side filters (CatalogSearchIdList). The ids are now read once
# and also restrict the results query (AND vsuperarticoli.id IN (...)) while the original WHERE stays: same rows, same order.
# Parts: (1) static checks on articoli.aspx.vb; (2) -Lab -BaselineFile: search pages on the LAB (18843) compared with a snapshot
# of the stable (-SnapshotFile writes it), whole page without per-request tokens, plus the median time of ?q=cavo. The search
# pages do not write to the database. ASCII only (PS 5.1).
param([string]$Root = '', [switch]$Lab, [string]$SnapshotFile = '', [string]$BaselineFile = '', [double]$MinGainSeconds = 0.12)
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path) }
$fail = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }
function Read-Src($rel) { $p = Join-Path $Root $rel; if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllText($p) } else { '' } }

Write-Host 'Static: articoli.aspx.vb'
$src = Read-Src 'articoli.aspx.vb'
$v = $src.Replace("`r`n", "`n")
function Body([string]$s, [string]$start, [string]$end) { $i = $s.IndexOf($start); if ($i -lt 0) { return '' }; $j = $s.IndexOf($end, $i); if ($j -lt 0) { return '' }; return $s.Substring($i, $j - $i) }
Check ($v.Contains('Private Const CatalogSearchIdFilterMarker As String = "/*ks-catalog-search-id-filter*/"') -and $v.Contains('Private Const MaximumCatalogSearchIdFilter As Integer = 5000')) 'S01 marker (comment, distinct name) and the 5000 limit'
$load = Body $v 'If userCerca <> "" Then' 'Me.lblRicerca.Visible = True'
$only = $load.IndexOf('Dim searchOnly As Boolean = (strWhere.Length = 0 AndAlso Not promoActive)')
$app = $load.IndexOf('strWhere &= searchWhereMain')
Check ($only -ge 0 -and $app -gt $only -and $load.Contains('If searchOnly Then strWhere &= CatalogSearchIdFilterMarker')) 'S02 marker only when the search is the only filter (no other predicate, no promo campaign), decided before the search is appended'
Check ($v.Contains('catalogSearchIdsSql = "SELECT DISTINCT vsuperarticoli.id FROM vsuperarticoli WHERE Nlistino=?NListino " & searchWhereMain' + "`n") -and (Body $v 'Private Shared Function BuildCatalogSearchWhere(' 'End Function').IndexOf('CatalogSearchIdFilterMarker') -lt 0 -and $v.Contains('searchWhereFilters = " AND varticolibase.id IN (" & CatalogSearchIdsMarker & ") "' + "`n") -and ([regex]::Matches($v, 'CatalogSearchIdFilterMarker')).Count -eq 4 -and ([regex]::Matches($v, 'strWhere2[^\n]*CatalogSearchIdFilterMarker')).Count -eq 0) 'S03 ids query, search builder and facet filters without the new marker'
$h = Body $v 'Private Sub CatalogDataSource_Selecting(' 'End Sub'
$old = $h.IndexOf('e.Command.CommandText = e.Command.CommandText.Replace(CatalogSearchIdsMarker, ids)')
$new = $h.IndexOf('e.Command.CommandText.Contains(CatalogSearchIdFilterMarker) Then')
$blk = if ($new -ge 0) { $h.Substring($new) } else { '' }
Check ($old -ge 0 -and $new -gt $old) 'S04 new block after the facet block (facet block untouched)'
Check ($blk.Contains('Dim filterIds As String = CatalogSearchIdList(e.Command)') -and $blk.Contains('If filterIds IsNot Nothing AndAlso catalogSearchIdsCount <= MaximumCatalogSearchIdFilter Then') -and $blk.Contains('e.Command.CommandText = e.Command.CommandText.Replace(CatalogSearchIdFilterMarker, " AND vsuperarticoli.id IN (" & filterIds & ") ")')) 'S05 ids of the same request list, limit only on the new filter'
Check ($blk.IndexOf('e.Cancel') -lt 0) 'S06 failed read or too many ids leave the comment (results never cancelled)'
$f = Body $v 'Private Function CatalogSearchIdList(' 'End Function'
$cnt = $f.IndexOf('catalogSearchIdsCount = ids.Count'); $set = $f.IndexOf('catalogSearchIdsCache = If(ids.Count = 0, "NULL", String.Join(",", ids))')
Check ($v.Contains('Private catalogSearchIdsCount As Integer = 0') -and $cnt -ge 0 -and $set -gt $cnt) 'S07 number of ids stored with the list'

if ($Lab -and -not $BaselineFile -and -not $SnapshotFile) { Check $false 'L00 -Lab needs -BaselineFile' }
if ($SnapshotFile -or ($Lab -and $BaselineFile)) {
    Write-Host 'LAB: search pages'
    $base = 'https://www.taikun.it:18843'
    $paths = @(
        '/articoli.aspx?q=cavo', '/articoli.aspx?q=hdmi', '/articoli.aspx?q=a', '/articoli.aspx?q=toner',
        '/articoli.aspx?q=cavo&disponibile=1', '/articoli.aspx?q=cavo&mr=437', '/articoli.aspx?q=cavo&ordinamento=p_basso',
        '/articoli.aspx?q=cavo&pg=2', '/articoli.aspx?q=cavo&gr=1', '/articoli.aspx?q=zzqqxxnessuno', '/articoli.aspx?q=usb&inpromo=1',
        '/articoli.aspx?q=cavo&mr=428', '/articoli.aspx?q=cavo&ordinamento=p_codice', '/articoli.aspx?q=cavo&ordinamento=p_descrizione')
    # Orders without a unique final key (p_offerta, p_codice, p_descrizione): rows at equal rank have no defined order already
    # today, a different plan may swap them; those pages are compared as the set of rows when the text differs.
    $tiePaths = @('/articoli.aspx?q=cavo&ordinamento=p_codice', '/articoli.aspx?q=cavo&ordinamento=p_descrizione')
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-2c5-' + [Guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory -Path $tmp)
    try {
    function Get-Page([string]$path) {
        $out = Join-Path $tmp 'p.html'
        $w = (& curl.exe --noproxy '*' -s --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' -o $out -w '%{http_code}|%{remote_ip}|%{time_starttransfer}' ($base + $path)) -join ''
        $parts = $w.Split('|'); if ($parts[1] -ne '127.0.0.1') { throw ('NOT_LOOPBACK ' + $w) }
        return [pscustomobject]@{ Status = [int]$parts[0]; Seconds = [double]::Parse($parts[2], [Globalization.CultureInfo]::InvariantCulture); Body = [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) }
    }
    function Get-Normalized([string]$html) {
        $h = [regex]::Replace($html, '<script\b[\s\S]*?</script>', ' ')
        $h = [regex]::Replace($h, '(name="__(VIEWSTATE|EVENTVALIDATION|VIEWSTATEGENERATOR|RequestVerificationToken)"[^>]*?)value="[^"]*"', '$1')
        $h = [regex]::Replace($h, '(id="__(VIEWSTATE|EVENTVALIDATION|VIEWSTATEGENERATOR)"[^>]*?)value="[^"]*"', '$1')
        $h = [regex]::Replace($h, '(id="MainContent_hfCartMutationRequestId"[^>]*?)value="[^"]*"', '$1')
        $h = [regex]::Replace($h, '\b(nonce|data-ks-async-cart-token|data-ks-request-id)="[^"]*"', '')
        $h = [regex]::Replace($h, '(name="csrfToken"[^>]*?)value="[^"]*"', '$1')
        $h = [regex]::Replace($h, '\b(requestId|request-id)=[0-9a-f]{32}', '$1=')
        return [regex]::Replace($h, '\s+', ' ')
    }
    function Get-Summary([string]$html) {
        $count = [regex]::Match($html, 'id="[^"]*lblTrovati"[^>]*>([^<]*)').Groups[1].Value.Trim()
        $ids = @([regex]::Matches($html, 'href="/?articolo\.aspx\?id=(\d+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        return ($count + ' | ' + $ids.Count + ' ids')
    }
    function Get-RowSet([string]$page) {
        $rows = @([regex]::Matches($page, 'hfID_\d+" value="(\d+)" /> <input type="hidden" name="[^"]*hfTCId" id="[^"]*" value="(-?\d+)"') | ForEach-Object { $_.Groups[1].Value + ':' + $_.Groups[2].Value })
        return (($rows | Sort-Object) -join ',')
    }
    [void](Get-Page '/articoli.aspx?q=cavo'); [void](Get-Page '/articoli.aspx?q=cavo')
    $snap = [ordered]@{}
    foreach ($p in $paths) {
        $pg = Get-Page $p
        Check ($pg.Status -eq 200) ('L01 status 200 ' + $p)
        $snap[$p] = [ordered]@{ summary = (Get-Summary $pg.Body); page = (Get-Normalized $pg.Body) }
        Write-Host ('       ' + $p + ' -> ' + $snap[$p].summary)
    }
    $times = @(); $okStatus = $true
    for ($n = 0; $n -lt 5; $n++) { $pg = Get-Page '/articoli.aspx?q=cavo'; if ($pg.Status -ne 200 -or $pg.Body.IndexOf('prodotti trovati') -lt 0) { $okStatus = $false }; $times += $pg.Seconds }
    Check $okStatus 'L05 timed pages answered 200 with the results'
    $med = ($times | Sort-Object)[2]
    Write-Host ('  median ?q=cavo: ' + $med.ToString('0.000', [Globalization.CultureInfo]::InvariantCulture) + ' s')
    $snap['median'] = $med
    if ($SnapshotFile) {
        [IO.File]::WriteAllText($SnapshotFile, ($snap | ConvertTo-Json -Depth 4), [Text.Encoding]::UTF8)
        Write-Host ('  snapshot written: ' + $SnapshotFile)
    }
    if ($BaselineFile) {
        $baseSnap = Get-Content -LiteralPath $BaselineFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $withResults = 0
        foreach ($p in $paths) {
            $before = Get-Normalized ([string]$baseSnap.$p.page); $after = Get-Normalized ([string]$snap[$p].page)
            if ([string]$baseSnap.$p.summary -notmatch '(^|\s)0 prodotti|^\s*\|') { $withResults++ }
            $same = ($before -eq $after)
            if (-not $same -and $tiePaths -contains $p) {
                $sb = Get-RowSet $before; $sa = Get-RowSet $after
                $same = ($sb.Length -gt 0 -and $sb -eq $sa -and [string]$baseSnap.$p.summary -eq [string]$snap[$p].summary)
                if ($same) { Write-Host ('       ' + $p + ': order of equal-rank rows changed, same rows (' + $sb.Split(',').Count + ')') }
            }
            if (-not $same -and $before.Length -gt 0) {
                $i = 0; $n = [Math]::Min($before.Length, $after.Length); while ($i -lt $n -and $before[$i] -eq $after[$i]) { $i++ }
                $from = [Math]::Max(0, $i - 80)
                Write-Host ('       first difference at ' + $i + ': stable [' + $before.Substring($from, [Math]::Min(200, $before.Length - $from)) + '] now [' + $after.Substring($from, [Math]::Min(200, $after.Length - $from)) + ']')
            }
            Check ($same -and $before.Length -gt 0) ('L02 page equal to the stable ' + $p + ' (' + [string]$baseSnap.$p.summary + ')')
        }
        Check ($withResults -ge 10) ('L03 baseline has pages with results (' + $withResults + ')')
        $baseMed = [double]$baseSnap.median
        Write-Host ('  median of the stable: ' + $baseMed.ToString('0.000', [Globalization.CultureInfo]::InvariantCulture) + ' s')
        Check ($baseMed -gt 0 -and ($baseMed - $med) -ge $MinGainSeconds) ('L04 ?q=cavo at least ' + $MinGainSeconds + ' s faster than the stable')
    }
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
}

if ($fail.Count -gt 0) { Write-Host ('FAIL ' + $fail.Count); exit 1 } else { Write-Host 'PASS'; exit 0 }
