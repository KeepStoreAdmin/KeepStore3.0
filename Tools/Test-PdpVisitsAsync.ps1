[CmdletBinding()]
param([switch]$SkipLab, [int]$ArticleId = 20150, [double]$MaxMedianSeconds = 0)
# SITE-PDP-VISITS-ASYNC-1A - scheda prodotto: alla prima visita dell'articolo nella sessione la pagina mostra le visite lette + 1 e
# l'UPDATE del contatore (identico a prima) parte dopo la risposta in HostingBackgroundQueue: il cliente non aspetta il commit.
# Parti: (S) controlli sul sorgente di articolo.aspx.vb; (L) LAB 18843: sessione nuova = mostrato N+1 e database N+1 entro pochi secondi;
# stessa sessione = nessun altro incremento; prefetch = nessun incremento; mediana della pagina. Le Visite dell'articolo sono salvate
# prima e ripristinate dopo. ASCII only (PS 5.1).
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$fail = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }

Write-Host 'Static: articolo.aspx.vb'
$pdp = [IO.File]::ReadAllText((Join-Path $Root 'articolo.aspx.vb'))
$k = $pdp.IndexOf('Private Sub IncrementVisitsForSession')
$body = if ($k -ge 0) { $pdp.Substring($k, $pdp.IndexOf("`r`n    End Sub`r`n", $k) - $k) } else { '' }
Check ($body.Length -gt 0) 'S00 IncrementVisitsForSession exists'
$r = $pdp.IndexOf('Private Shared Sub RunVisitUpdate(articleId As Integer, connectionString As String)')
$run = if ($r -ge 0) { $pdp.Substring($r, $pdp.IndexOf("`r`n    End Sub`r`n", $r) - $r) } else { '' }
Check ($run -match 'UPDATE articoli SET Visite = COALESCE\(Visite, 0\) \+ 1 WHERE id = @id' -and $run -match 'CommandTimeout = 5' -and $run -match 'Value = articleId') 'S01 the same UPDATE (timeout 5 s) runs in a Shared method that only gets id and connection string'
Check ($body -notmatch 'UPDATE articoli' -and $body -match 'queue\.Enqueue\(Sub\(\) RunVisitUpdate\(articleId, connectionString\)\)' -and $body -match 'Dim queue As New HostingBackgroundQueue\(\)') 'S02 the request only queues the work (no UPDATE in the request)'
Check ($pdp -notmatch 'SELECT COALESCE\(Visite') 'S03 no SELECT of the counter in the request'
Check ($body -match 'readVisits As Integer = GetRowInt\(row, "Visite", 0\)' -and $body -match 'shownVisits As Integer = If\(readVisits < Integer\.MaxValue, readVisits \+ 1, readVisits\)' -and $body -match 'row\("Visite"\) = shownVisits') 'S04 the page shows the value read with the product row + 1'
$enq = $body.IndexOf('queue.Enqueue('); $mark = $body.IndexOf('Session(sessionKey) = visited')
Check ($enq -ge 0 -and $mark -gt $enq -and $body.IndexOf('queued = True') -gt $enq -and $body.IndexOf('queued = True') -lt $mark) 'S05 session marker and shown value only after a successful queueing'
Check ($body -match 'Dim articleId As Integer = _id' -and $body -match 'Dim connectionString As String = GetConnectionString\(\)' -and $run -notmatch 'HttpContext\.Current|Request|Session|_id\b|GetConnectionString') 'S06 the queued work captures only local values (Shared method, no page or request objects)'
Check ($run -match 'Catch ex As Exception\s+Try\s+KeepStoreLog\.Error\("articolo\.aspx", "Errore incremento visite PDP \(id=" & articleId\.ToString\(CultureInfo\.InvariantCulture\) & "\)\. Error type: " & ex\.GetType\(\)\.Name & "\.", Nothing, Nothing\)') 'S07 an error in the queued work is logged with type and id only'
Check ($pdp -match 'Private Const MaximumPendingVisitUpdates As Integer = 16' -and $body -match 'If System\.Threading\.Interlocked\.Increment\(_pendingVisitUpdates\) > MaximumPendingVisitUpdates Then\s+System\.Threading\.Interlocked\.Decrement\(_pendingVisitUpdates\)\s+LogVisitUpdateDropped\(\)\s+Return') 'S09 at most 16 pending updates, beyond that the increment is dropped'
Check ($run -match 'Finally\s+System\.Threading\.Interlocked\.Decrement\(_pendingVisitUpdates\)' -and $body -match 'If reserved AndAlso Not queued Then System\.Threading\.Interlocked\.Decrement\(_pendingVisitUpdates\)') 'S10 the pending counter is released by the work and when queueing fails'
Check ($body -match 'Request\.Headers\("Purpose"\)' -and $body -match 'IsPostBack' -and $body -match 'Request\.HttpMethod, "GET"') 'S08 postback, non-GET and prefetch still excluded'

if (-not $SkipLab) {
    Write-Host 'LAB: visits counter'
    $base = 'https://www.taikun.it:18843'
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-visits-' + [Guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory -Path $tmp)
    $labSql = Join-Path $Root 'Tools\Invoke-KeepStoreLabSql.ps1'
    function Invoke-LabSql([string]$sql, [switch]$Write) {
        $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql'); [IO.File]::WriteAllText($f, $sql, (New-Object Text.UTF8Encoding($false)))
        if ($Write) { $o = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f -Write } else { $o = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f }
        if ($LASTEXITCODE -ne 0) { throw ('LAB_SQL ' + ($o -join ' ')) }
        return @($o)
    }
    function Get-DbVisits { $o = Invoke-LabSql ("SELECT CONCAT('ksv=', COALESCE(Visite, -1)) FROM articoli WHERE id = " + $ArticleId + ";"); [int](((($o | Where-Object { $_ -like 'ksv=*' }) -join '')).Substring(4)) }
    function Get-Page([string]$jar, [string[]]$extra) {
        $out = Join-Path $tmp 'p.html'
        $args2 = @('--noproxy', '*', '-s', '--max-time', '120', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-c', $jar, '-b', $jar, '-o', $out, '-w', '%{http_code}|%{remote_ip}|%{time_starttransfer}') + $extra + @($base + '/articolo.aspx?id=' + $ArticleId)
        $w = (& curl.exe @args2) -join ''
        $parts = $w.Split('|'); if ($parts[1] -ne '127.0.0.1') { throw ('NOT_LOOPBACK ' + $w) }
        $html = [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8)
        $m = [regex]::Match($html, 'Visite</p>\s*<p class="property">([0-9.]+)</p>')
        $shown = if ($m.Success) { [int]($m.Groups[1].Value.Replace('.', '')) } else { -999 }
        return [pscustomobject]@{ Status = [int]$parts[0]; Seconds = [double]::Parse($parts[2], [Globalization.CultureInfo]::InvariantCulture); Shown = $shown }
    }
    function Wait-DbVisits([int]$expected) { for ($i = 0; $i -lt 20; $i++) { $v = Get-DbVisits; if ($v -eq $expected) { return $v }; Start-Sleep -Milliseconds 500 }; return (Get-DbVisits) }
    $saved = Get-DbVisits
    if ($saved -lt 0) { throw 'VISITE_NULL_OR_MISSING' }
    try {
        $jarWarm = Join-Path $tmp 'warm.txt'; [void](Get-Page $jarWarm @()); [void](Get-Page $jarWarm @())
        $n = Wait-DbVisits ($saved + 1)
        $jar = Join-Path $tmp 'a.txt'
        $p1 = Get-Page $jar @()
        Check ($p1.Status -eq 200) 'L01 first visit answered 200'
        Check ($p1.Shown -eq $n + 1) ('L02 first visit shows read + 1 (shown ' + $p1.Shown + ', before ' + $n + ')')
        Check ((Wait-DbVisits ($n + 1)) -eq $n + 1) 'L03 the database reaches N+1 after the response'
        $p2 = Get-Page $jar @()
        Start-Sleep -Seconds 2
        Check ($p2.Shown -eq $n + 1 -and (Get-DbVisits) -eq $n + 1) 'L04 same session: no second increment'
        $jar3 = Join-Path $tmp 'c.txt'
        [void](Get-Page $jar3 @('-H', 'Sec-Purpose: prefetch'))
        Start-Sleep -Seconds 2
        Check ((Get-DbVisits) -eq $n + 1) 'L05 prefetch: no increment'
        $times = @()
        for ($i = 0; $i -lt 5; $i++) { $pg = Get-Page (Join-Path $tmp ('t' + $i + '.txt')) @(); $times += $pg.Seconds }
        $med = ($times | Sort-Object)[2]
        Write-Host ('  median first visit id=' + $ArticleId + ': ' + $med.ToString('0.000', [Globalization.CultureInfo]::InvariantCulture) + ' s')
        if ($MaxMedianSeconds -gt 0) { Check ($med -le $MaxMedianSeconds) ('L06 median <= ' + $MaxMedianSeconds + ' s') }
        Check ((Wait-DbVisits ($n + 6)) -eq $n + 6) 'L07 five new sessions = five increments'
        # L09: another LAB session holds the row lock for 6 s (timestamps from MySQL); the request must start after the lock is taken and
        # end before it is released (before: it waited for the lock).
        $lockSql = Join-Path $tmp 'lock.sql'
        [IO.File]::WriteAllText($lockSql, ('START TRANSACTION; SELECT id FROM articoli WHERE id = ' + $ArticleId + ' FOR UPDATE; SELECT CONCAT(''kslockA='', DATE_FORMAT(UTC_TIMESTAMP(6), ''%Y-%m-%d %H:%i:%s.%f'')) AS a; DO SLEEP(6); SELECT CONCAT(''kslockB='', DATE_FORMAT(UTC_TIMESTAMP(6), ''%Y-%m-%d %H:%i:%s.%f'')) AS b; COMMIT;'), (New-Object Text.UTF8Encoding($false)))
        $job = Start-Job -ScriptBlock { param($tool, $file) & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $tool -SqlFile $file -Write } -ArgumentList $labSql, $lockSql
        # The window is checked afterwards with the MySQL timestamps: a late start of the lock (LAB mutex) gives FAIL, never a false green.
        Start-Sleep -Seconds 3
        $reqStart = [DateTime]::UtcNow
        $p9 = Get-Page (Join-Path $tmp 'lock.txt') @()
        $reqEnd = [DateTime]::UtcNow
        [void](Wait-Job $job -Timeout 60); $out9 = @(Receive-Job $job) -join ' '; Remove-Job $job -Force
        $inv = [Globalization.CultureInfo]::InvariantCulture
        $mA = [regex]::Match($out9, 'kslockA=(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{6})'); $mB = [regex]::Match($out9, 'kslockB=(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{6})')
        $okLock = $false
        if ($p9 -ne $null -and $mA.Success -and $mB.Success) {
            $lockA = [DateTime]::ParseExact($mA.Groups[1].Value, 'yyyy-MM-dd HH:mm:ss.ffffff', $inv); $lockB = [DateTime]::ParseExact($mB.Groups[1].Value, 'yyyy-MM-dd HH:mm:ss.ffffff', $inv)
            $okLock = ($reqStart -gt $lockA -and $reqEnd -lt $lockB -and $p9.Status -eq 200 -and $p9.Shown -eq $n + 7)
            Write-Host ('  lock ' + $lockA.ToString('HH:mm:ss.fff') + '-' + $lockB.ToString('HH:mm:ss.fff') + ', request ' + $reqStart.ToString('HH:mm:ss.fff') + '-' + $reqEnd.ToString('HH:mm:ss.fff'))
        }
        Check $okLock 'L09 row locked by another session: the page answers inside the lock window, shows N+1'
        Check ((Wait-DbVisits ($n + 7)) -eq $n + 7) 'L10 after the lock is released the database reaches the increment'
    } finally {
        Start-Sleep -Seconds 2
        [void](Invoke-LabSql ("UPDATE articoli SET Visite = " + $saved + " WHERE id = " + $ArticleId + ";") -Write)
        Check ((Get-DbVisits) -eq $saved) 'L08 Visite restored'
        Remove-Item -LiteralPath $tmp -Recurse -Force
    }
}

if ($fail.Count -gt 0) { Write-Host ('FAIL ' + $fail.Count); exit 1 } else { Write-Host 'PASS'; exit 0 }
