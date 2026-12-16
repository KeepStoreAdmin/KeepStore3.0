# SITE-PERF-2C4: product page, "Spesso acquistati insieme". The "code" and "description" passes no longer run up to 100 LIKE
# expressions over the whole price list: a light text index (enabled articles with their warehouse-1 variant, a SUPERSET of the
# view rows of every price list, SITE-PDP-COMPANION-INDEX-CACHE-1A) read at most once per request (no cache between requests) finds the candidate ids in memory (always a SUPERSET of the SQL
# LIKE: any row with a non-ASCII character in a searched field is a candidate), then the SAME query of before runs only on
# those ids; a failed load or too many candidates = the query of before. The "code" pass searches code AND descriptions.
# Parts: (1) unit test of App_Code/PdpCompanionTextIndex.vb compiled alone; (2) static checks on articolo.aspx.vb;
# (3) -Lab -BaselineFile: product pages on the LAB (18843) compared with a snapshot of the stable (-SnapshotFile writes it)
# plus the median time; the Visite counters of the visited products are saved before and restored after (ORDER BY uses them). ASCII only (PS 5.1).
param([string]$Root = '', [switch]$Lab, [string]$SnapshotFile = '', [string]$BaselineFile = '', [double]$MaxMedianSeconds = 0.40)
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path) }
$fail = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }
function Read-Src($rel) { $p = Join-Path $Root $rel; if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllText($p) } else { '' } }

if (-not $SnapshotFile) {
    # ---------- (1) unit test ----------
    Write-Host 'Unit: PdpCompanionTextIndex'
    $src = Read-Src 'App_Code/PdpCompanionTextIndex.vb'
    Check ($src.Length -gt 0) 'U00 App_Code/PdpCompanionTextIndex.vb exists'
    if ($src.Length -gt 0) {
        $runner = @'
Imports System
Imports Microsoft.VisualBasic
Imports System.Collections.Generic
Imports System.Data
Public Class IndexRunner
    Private Shared Function Row(t As DataTable, id As Integer, tc As Integer, cod As Object, d1 As Object, d2 As Object, col As Object, tg As Object, bc As Object) As DataRow
        Dim r As DataRow = t.NewRow()
        r("id") = id : r("TCid") = tc : r("Codice") = cod : r("Descrizione1") = d1 : r("Descrizione2") = d2
        r("ColoreDescrizione") = col : r("TagliaDescrizione") = tg : r("Barcode") = bc
        t.Rows.Add(r) : Return r
    End Function
    Public Shared Function Build() As PdpCompanionTextIndex
        Dim t As New DataTable()
        t.Columns.Add("id", GetType(Integer)) : t.Columns.Add("TCid", GetType(Integer))
        For Each c As String In New String() {"Codice", "Descrizione1", "Descrizione2", "ColoreDescrizione", "TagliaDescrizione", "Barcode"}
            t.Columns.Add(c, GetType(String))
        Next
        Row(t, 1, -1, "mn-1500", "Pila stilo", Nothing, Nothing, Nothing, Nothing)
        Row(t, 2, -1, "X1", "Toner tn 2420 nero", "", Nothing, Nothing, Nothing)
        Row(t, 3, -1, "X2", DBNull.Value, "Kit AA 150 pz", Nothing, Nothing, Nothing)
        Row(t, 4, -1, "X3", "Cavo", "per stampante", Nothing, Nothing, Nothing)
        Row(t, 5, 51, "X4", "Maglia", "", "Rosso", "XL", "ab-9911")
        Row(t, 6, -1, "X5", "Caff" & ChrW(233) & " 100", "", Nothing, Nothing, Nothing)
        Row(t, 7, -1, "X6", "ZZZ", "", "N" & ChrW(201) & "RO", Nothing, "k" & ChrW(223))
        Row(t, 8, -1, "MN150", "dup", "", Nothing, Nothing, Nothing)
        Row(t, 8, 81, "MN150", "dup", "", Nothing, Nothing, Nothing)
        Row(t, 9, -1, "AB", "C123", "", Nothing, Nothing, Nothing)
        Row(t, 10, -1, "Z9", "Sigla K" & ChrW(9) & "Q-77 <b>x</b>", "", Nothing, Nothing, Nothing)
        Row(t, 11, -1, "Z9", "ok", "f" & ChrW(305) & "le", Nothing, Nothing, Nothing)
        Row(t, 12, -1, "Z12", "EUR" & ChrW(8364) & ChrW(65297) & ChrW(65298) & ChrW(176), "", Nothing, Nothing, Nothing)
        Return New PdpCompanionTextIndex(t)
    End Function
    Public Shared Function Find(ix As PdpCompanionTextIndex, toks As String, code As Boolean, descr As Boolean, var As Boolean) As String
        Dim l As New List(Of String)(toks.Split(New Char() {","c}, StringSplitOptions.RemoveEmptyEntries))
        Dim ids As List(Of Integer) = ix.FindCandidateIds(l, code, descr, var)
        Dim s As New List(Of String)()
        For Each i As Integer In ids : s.Add(i.ToString()) : Next
        Return String.Join(",", s.ToArray())
    End Function
End Class
'@
        $p = New-Object CodeDom.Compiler.CompilerParameters
        $p.GenerateInMemory = $true
        @('System.dll', 'System.Core.dll', 'System.Data.dll', 'System.Xml.dll', 'Microsoft.VisualBasic.dll') | ForEach-Object { [void]$p.ReferencedAssemblies.Add($_) }
        $r = (New-Object Microsoft.VisualBasic.VBCodeProvider).CompileAssemblyFromSource($p, [string[]]@($src, $runner))
        if ($r.Errors.HasErrors) { foreach ($e in $r.Errors) { Write-Host ('  ' + $e.ToString()) } ; Check $false 'U01 compiles' }
        else {
            Check $true 'U01 compiles'
            $t = $r.CompiledAssembly.GetType('IndexRunner')
            $ix = $t.GetMethod('Build').Invoke($null, @())
            function F([string]$tok, [bool]$c, [bool]$d, [bool]$v) { [string]$t.GetMethod('Find').Invoke($null, @($ix, $tok, $c, $d, $v)) }
            Check ((F 'MN1500' $true $false $false) -eq '1') 'U02 code compact form (mn-1500 = MN1500)'
            Check ((F 'MN150' $true $false $false) -eq '1,8') 'U03 code prefix + duplicate id listed once, ascending'
            Check ((F 'TN2420' $true $true $false) -match '^2(,|$)') 'U04 code pass also searches descriptions (compact tn 2420)'
            Check ((F 'TN2420' $true $false $false) -notmatch '(^|,)2(,|$)') 'U05 includeDescription=false really skips descriptions'
            Check ((F 'AA150' $false $true $false) -match '(^|,)3(,|$)') 'U06 Descrizione2 searched, NULL Descrizione1 ok'
            Check ((F 'AB9911' $true $true $true) -match '(^|,)5(,|$)') 'U07 barcode compact in the description pass (variants)'
            Check ((F 'AB9911' $true $true $false) -notmatch '(^|,)5(,|$)') 'U08 variant fields not searched in the code pass'
            Check ((F 'ROSSO' $true $true $true) -match '(^|,)5(,|$)') 'U08b colour searched in the description pass'
            Check ((F 'XLMAGLIA' $true $true $true) -notmatch '(^|,)5(,|$)') 'U08c no match across size and description'
            Check ((F 'CAFFE100' $true $true $false) -eq '6,11') 'U09 accented letter folded to ASCII (Caffe 100)'
            Check ((F 'NERO' $true $true $true) -eq '2,7,11') 'U10 accented variant colour folded (NERO) in the description pass'
            Check ((F 'QQQ999' $true $true $true) -match '(^|,)7(,|$)') 'U11 sharp s (no ASCII form) in the barcode = candidate in the description pass'
            Check ((F 'QQQ999' $true $true $false) -notmatch '(^|,)(6|7)(,|$)') 'U11b accents fold, variant sharp s ignored in the code pass'
            Check ((F 'QQQ999' $true $false $false) -eq '') 'U12 code only, no match, ASCII code: empty'
            Check ((F 'ABC123' $true $true $false) -notmatch '(^|,)9(,|$)') 'U13 no match across two fields (separator)'
            Check ((F 'C123' $true $true $false) -match '(^|,)9(,|$)') 'U14 match inside one field'
            Check ((F '' $true $true $true) -eq '') 'U15 no tokens: no candidates'
            Check ((F 'KQ77' $true $true $false) -match '(^|,)10(,|$)') 'U16 tab, dash and HTML inside a field never hide a match'
            Check ((F 'EUR12' $true $true $false) -match '(^|,)12(,|$)') 'U18 symbols and fullwidth digits: euro sign dropped, fullwidth 12 folded'
            Check ((F 'QQQ999' $true $true $false) -notmatch '(^|,)12(,|$)') 'U19 symbols alone never make a row a candidate'
            Check ((F 'QQQ999' $true $true $false) -match '(^|,)11(,|$)') 'U17 dotless i (upper = ASCII I) checked on the original text'
            Check ((F 'ROSSO' $false $true $true) -match '(^|,)5(,|$)') 'U20 colour pass: colour only in the variant field is a candidate'
            Check ((F 'ROSSO' $false $true $false) -notmatch '(^|,)5(,|$)') 'U21 the variant flag is what finds the variant colour'
            Check ((F 'NERO' $false $true $true) -eq '2,7,11') 'U22 colour pass: description, folded variant colour, non-ASCII row'
        }
    }

    # ---------- (2) static ----------
    Write-Host 'Static: articolo.aspx.vb'
    $pdp = Read-Src 'articolo.aspx.vb'
    $k = $pdp.IndexOf('Private Sub AddCompanionCandidates'); $body = if ($k -ge 0) { $pdp.Substring($k, $pdp.IndexOf('End Sub', $k) - $k) } else { '' }
    Check ($body -match 'PdpCompanionTextIndex|GetCompanionTextIndex') 'S01 the code/description passes use the text index'
    Check ($body -match 'candidateFilter = "AND v\.id IN \("' -and $body -match 'NOT \(v\.id=\?id AND v\.TCid=\?currentTcid\) " & candidateFilter & "AND \(') 'S02 the final query is restricted to the candidate ids'
    Check ($body -match 'FindCandidateIds\(usedTokens, True, True, String\.Equals\(mode, "description"') 'S09 both passes search code and descriptions, variants only in description'
    Check ($body -match 'BuildCompanionWhere\(cmd, profile, mode' -and $body -match 'AND \(" & whereClause & "\)') 'S03 the original WHERE (LIKE) is still in the executed query'
    Check ($body -match 'ORDER BY \(ROUND\(v\.Giacenza-v\.Impegnata,5\)>=1\) DESC, v\.InOfferta DESC, v\.visite DESC, v\.id DESC') 'S04 same ORDER BY'
    Check ($pdp -notmatch 'GetOrLoad\(Of PdpCompanionTextIndex\)' -and $pdp -notmatch 'HttpRuntime\.Cache[^\r\n]*Companion') 'S05 no cache between requests'
    Check ($pdp -match '_companionTextIndexLoaded') 'S06 the index is read at most once per request'
    Check ($body -match 'MaximumCompanionCandidates' -and $pdp -match 'MaximumCompanionCandidates As Integer = 1000') 'S07 too many candidates = query of before'
    $q = $pdp.IndexOf('Private Function GetCompanionTextIndex'); $qs = if ($q -ge 0) { $pdp.Substring($q, $pdp.IndexOf('End Function', $q) - $q) } else { '' }
    Check ($body -match 'If index IsNot Nothing Then' -and $qs -match 'Catch ex As Exception\s+_companionTextIndex = Nothing') 'S08 failed load (local catch) = query of before'
    # SITE-PDP-COMPANION-COST-1A: colour pass through the index only when it is already read; size pass never; one score per candidate.
    Check ($body -match 'String\.Equals\(mode, "colore", StringComparison\.OrdinalIgnoreCase\) AndAlso\s+_companionTextIndexLoaded AndAlso _companionTextIndex IsNot Nothing' -and $body -match 'NormalizeAffinityText\(profile\.Colore\)\.Replace\(" ", ""\)' -and $body -match 'FindCandidateIds\(New List\(Of String\) From \{colorToken\}, False, True, True\)') 'S10 colour pass uses the already-read index (description + variant, no spaces)'
    Check ((([regex]::Matches($body, 'FindCandidateIds\(')).Count -eq 2) -and $body -notmatch '"taglia"') 'S11 size pass never uses the index'
    $lc = $pdp.IndexOf('Private Function LoadCompanionProducts'); $lcb = if ($lc -ge 0) { $pdp.Substring($lc, $pdp.IndexOf("`r`n    End Function`r`n", $lc) - $lc) } else { '' }
    Check ((([regex]::Matches($lcb, 'ScoreCompanion\(')).Count -eq 1) -and $lcb -match 'For Each candidate As RelatedItem In results\s+scores\(candidate\) = ScoreCompanion\(profile, candidate\)\s+Next' -and $lcb -match 'scores\(a\)' -and $lcb -match 'If scores\(item\) <= 0 Then Continue For') 'S12 one ScoreCompanion per candidate, sort and filter read the dictionary'
    # SITE-PDP-COMPANION-INDEX-CACHE-1A: the index reads enabled articles + warehouse-1 variant (superset of the view), rows added one by one.
    Check ($qs -match [regex]::Escape('"FROM articoli a " &') -and $qs -match [regex]::Escape('"LEFT JOIN articoli_giacenze g ON g.ArticoliId=a.id AND g.MagazziniId=1 " &') -and
           $qs -match [regex]::Escape('"LEFT JOIN articoli_tagliecolori atc ON atc.id=g.TCid " &') -and $qs -match [regex]::Escape('"WHERE a.Abilitato=1", conn)') -and
           $qs -notmatch 'vsuperarticoli|NListino|marche|INNER JOIN|JOIN articoli_giacenze g ON g\.ArticoliId=a\.id "' -and
           $qs -match [regex]::Escape('"SELECT a.id, a.Codice, a.Descrizione1, a.Descrizione2, cl.Descrizione AS ColoreDescrizione, " &')) 'S13 the index text comes from enabled articles with their warehouse-1 variant (LEFT JOIN, no price list or other filter)'
    Check ($qs -notmatch '\.Load\(' -and $qs -match 'table\.Columns\.Add\(columnName, GetType\(Object\)\)' -and $qs -match 'While reader\.Read\(\)\s+table\.Rows\.Add\(reader\("id"\)') 'S14 rows added one by one, no key inferred (variants of the same article are kept)'
}

# ---------- (3) LAB ----------
if ($Lab -and -not $BaselineFile -and -not $SnapshotFile) { Check $false 'L00 -Lab needs -BaselineFile' }
if ($SnapshotFile -or ($Lab -and $BaselineFile)) {
    Write-Host 'LAB: product pages'
    $base = 'https://www.taikun.it:18843'
    $ids = @(21733, 19895, 9801, 12629, 14062, 15584, 16299, 17108, 17561, 17866, 18307, 18770, 19299, 19694, 20057, 20418, 20747, 21047, 21335, 21606, 21894, 18703, 20150, 17378, 17642, 17925, 17927, 15802, 16148, 16197, 20464, 17919, 19269)
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-2c4-' + [Guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory -Path $tmp)
    $labSql = Join-Path $Root 'Tools\Invoke-KeepStoreLabSql.ps1'
    function Invoke-LabSql([string]$sql, [switch]$Write) {
        $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql'); [IO.File]::WriteAllText($f, $sql, (New-Object Text.UTF8Encoding($false)))
        if ($Write) { $o = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f -Write } else { $o = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f }
        if ($LASTEXITCODE -ne 0) { throw ('LAB_SQL ' + ($o -join ' ')) }
        return @($o)
    }
    $idList = ($ids -join ',')
    $o = Invoke-LabSql ("SELECT CONCAT('ksv=', GROUP_CONCAT(CONCAT(id, ':', COALESCE(Visite, -1)) ORDER BY id)) AS v FROM articoli WHERE id IN (" + $idList + ");")
    $saved = (($o | Where-Object { $_ -like 'ksv=*' }) -join '').Substring(4)
    if ($saved.Split(',').Count -ne $ids.Count) { throw 'VISITE_NOT_SAVED' }
    try {
    function Get-Page([string]$path) {
        $out = Join-Path $tmp 'p.html'
        $w = (& curl.exe --noproxy '*' -s --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' -o $out -w '%{http_code}|%{remote_ip}|%{time_starttransfer}' ($base + $path)) -join ''
        $parts = $w.Split('|'); if ($parts[1] -ne '127.0.0.1') { throw ('NOT_LOOPBACK ' + $w) }
        return [pscustomobject]@{ Status = [int]$parts[0]; Seconds = [double]::Parse($parts[2], [Globalization.CultureInfo]::InvariantCulture); Body = [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) }
    }
    function Get-Sections([string]$html) {
        $res = [ordered]@{}
        foreach ($sid in @('prd-usually', 'prd-similar', 'prd-related')) {
            $i = $html.IndexOf('id="' + $sid + '"')
            if ($i -lt 0) { $res[$sid] = ''; continue }
            $seg = $html.Substring($i); $e = $seg.IndexOf('id="prd-', 10); if ($e -gt 0) { $seg = $seg.Substring(0, $e) }
            $seg = [regex]::Replace($seg, '<script\b[\s\S]*?</script>', ' ')
            $seg = [regex]::Replace($seg, '\bvalue="[^"]*"', '')
            $hrefs = @([regex]::Matches($seg, 'articolo\.aspx\?id=\d+(?:&(?:amp;)?TCid=-?\d+)?') | ForEach-Object { $_.Value.Replace('&amp;', '&') })
            $text = [regex]::Replace([regex]::Replace($seg, '<[^>]+>', ' '), '\s+', ' ').Trim()
            $res[$sid] = (($hrefs -join ' ') + ' || ' + $text)
        }
        return $res
    }
    if ($BaselineFile) {
        # L07 (SITE-PDP-COMPANION-INDEX-CACHE-1A): the FROM/WHERE of GetCompanionTextIndex, taken from the source, must have for
        # every view row of every price list a row with the same id, variant and text (superset), otherwise a companion is lost.
        $pdpL = Read-Src 'articolo.aspx.vb'; $qL = $pdpL.IndexOf('Private Function GetCompanionTextIndex')
        $qsL = if ($qL -ge 0) { $pdpL.Substring($qL, $pdpL.IndexOf('End Function', $qL) - $qL) } else { '' }
        $sqlL = (@([regex]::Matches($qsL, '"((?:FROM|LEFT|INNER|JOIN|WHERE|AND|OR)\b[^"]*)"') | ForEach-Object { $_.Groups[1].Value }) -join '')
        Check ($sqlL -match '^FROM articoli a ' -and $sqlL -match 'WHERE ') 'L07a index FROM/WHERE read from the source'
        if ($sqlL -match '^FROM articoli a ') {
            $o = Invoke-LabSql ("SELECT CONCAT('ksm=', GROUP_CONCAT(CONCAT(IFNULL(x.NListino,'N'), ':', x.r, ':', x.m) ORDER BY x.NListino)) FROM (SELECT v.NListino, COUNT(*) r, SUM(NOT EXISTS (SELECT 1 " + $sqlL +
                " AND a.id=v.id AND g.TCid <=> v.TCid AND a.Codice <=> v.Codice AND a.Descrizione1 <=> v.Descrizione1 AND a.Descrizione2 <=> v.Descrizione2)) m FROM vsuperarticoli v GROUP BY v.NListino) x;")
            $m = (($o | Where-Object { $_ -like 'ksm=*' }) -join '').Substring(4)
            Write-Host ('  view rows without an index row, per price list (listino:rows:missing): ' + $m)
            $parts = @($m.Split(','))
            Check ($parts.Count -ge 2 -and @($parts | Where-Object { $_.Split(':')[2] -ne '0' }).Count -eq 0) 'L07 index rows are a superset of the view rows of every price list (id, variant, text)'
        }
    }
    [void](Get-Page '/articolo.aspx?id=21733'); [void](Get-Page '/articolo.aspx?id=21733')
    $snap = [ordered]@{}
    foreach ($id in $ids) {
        $pg = Get-Page ('/articolo.aspx?id=' + $id)
        Check ($pg.Status -eq 200) ('L01 status 200 id=' + $id)
        $snap[[string]$id] = Get-Sections $pg.Body
    }
    if ($SnapshotFile) {
        [IO.File]::WriteAllText($SnapshotFile, ($snap | ConvertTo-Json -Depth 4), [Text.Encoding]::UTF8)
        Write-Host ('  snapshot written: ' + $SnapshotFile)
    }
    if ($BaselineFile) {
        $baseSnap = Get-Content -LiteralPath $BaselineFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $nonEmpty = 0
        foreach ($id in $ids) {
            foreach ($sid in @('prd-usually', 'prd-similar', 'prd-related')) {
                $before = [string]$baseSnap.([string]$id).$sid; $after = [string]$snap[[string]$id][$sid]
                if ($before.Length -gt 0) { $nonEmpty++ }
                Check ($before -eq $after) ('L02 ' + $sid + ' equal to the stable id=' + $id)
            }
        }
        Check ($nonEmpty -ge 20) ('L03 baseline has sections to compare (' + $nonEmpty + ')')
    }
    foreach ($id in @(21733, 19895, 18703, 20150)) {
        $times = @(); $okStatus = $true
        for ($n = 0; $n -lt 5; $n++) { $pg = Get-Page ('/articolo.aspx?id=' + $id); if ($pg.Status -ne 200 -or $pg.Body.IndexOf('id="prd-') -lt 0) { $okStatus = $false }; $times += $pg.Seconds }
        Check $okStatus ('L05 timed pages answered 200 with the sections id=' + $id)
        $med = ($times | Sort-Object)[2]
        Write-Host ('  median id=' + $id + ': ' + $med.ToString('0.000', [Globalization.CultureInfo]::InvariantCulture) + ' s')
        if (-not $SnapshotFile) { Check ($med -le $MaxMedianSeconds) ('L04 median <= ' + $MaxMedianSeconds + ' s id=' + $id) }
    }
    } finally {
        $cases = ($saved.Split(',') | ForEach-Object { $kv = $_.Split(':'); $val = if ($kv[1] -eq '-1') { 'NULL' } else { $kv[1] }; 'WHEN ' + $kv[0] + ' THEN ' + $val }) -join ' '
        [void](Invoke-LabSql ("UPDATE articoli SET Visite = CASE id " + $cases + " END WHERE id IN (" + $idList + ");") -Write)
        $o = Invoke-LabSql ("SELECT CONCAT('ksv=', GROUP_CONCAT(CONCAT(id, ':', COALESCE(Visite, -1)) ORDER BY id)) AS v FROM articoli WHERE id IN (" + $idList + ");")
        $after = (($o | Where-Object { $_ -like 'ksv=*' }) -join '').Substring(4)
        Check ($after -eq $saved) 'L06 Visite counters restored'
        Remove-Item -LiteralPath $tmp -Recurse -Force
    }
}

if ($fail.Count -gt 0) { Write-Host ('FAIL ' + $fail.Count); exit 1 } else { Write-Host 'PASS'; exit 0 }
