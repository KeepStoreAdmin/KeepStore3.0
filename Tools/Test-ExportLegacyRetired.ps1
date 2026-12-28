[CmdletBinding()]
param([string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')
# EXPORT-LEGACY-RETIRE-1A. I vecchi link dei feed (export.aspx = txt, export_csv.aspx = csv) sono ritirati: rispondono 410 col ponte KeepStoreRetiredPage.
# Prova HTTP sul sito LAB (https, 127.0.0.1 forzato, porta 18843, database LAB) con un feed sintetico valido (ID 9331, cancellato alla fine):
#  V  con i quattro file di prima (dalla storia di Git) i due link danno 200 con l'articolo: la fixture e valida, il ritorno indietro funziona
#     e i controlli di R, eseguiti sulle pagine vecchie, falliscono (la prova sa diventare rossa);
#  R  con i file del repository: GET con dati validi, GET senza dati, HEAD e POST con __VIEWSTATE danno 410, testo fisso, no-store, nessun rinvio.
# Il sito torna con i byte di partenza. Mai password reali in output. Solo ASCII (Windows PowerShell 5.1).
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($SitePath -notmatch '^C:\\Temp\\KeepStoreRegOrderLab-[0-9]+\\site$') { Write-Host 'EXPORT_LEGACY_RETIRED FAIL: il sito di prova deve essere quello del LAB'; exit 1 }
$OldSha = '1b238605'   # ultima versione con le pagine vecchie
$siteFiles = @('export.aspx', 'export.aspx.vb', 'export_csv.aspx', 'export_csv.aspx.vb')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
$siteMutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLabSite18843'); $siteHeld = $false
try { $siteHeld = $siteMutex.WaitOne(1800000) } catch [System.Threading.AbandonedMutexException] { $siteHeld = $true }
if (-not $siteHeld) { Write-Host 'EXPORT_LEGACY_RETIRED FAIL: sito LAB occupato'; exit 1 }
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { Write-Host 'EXPORT_LEGACY_RETIRED FAIL: sito LAB non disponibile o non allineato'; $siteMutex.ReleaseMutex(); exit 1 }

$feedId = 9331; $fp = 'KsRetired-1'; $pk = 'p' + 'wd'
$gone = 'Pagina non piu disponibile'
$orig = @{}; foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $orig[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
function Set-Site($bytes) { foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $bytes[$f]) { [IO.File]::WriteAllBytes($p, $bytes[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }; Start-Sleep -Seconds 3 }
function Get-Probe([string]$method, [string]$pathQuery) {
    $hdr = Join-Path $tmp 'ph.txt'; $out = Join-Path $tmp 'pb.txt'; Remove-Item -LiteralPath $hdr, $out -Force -ErrorAction SilentlyContinue
    $a = @('--noproxy', '*', '-s', '--max-time', '120', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-D', $hdr, '-o', $out, '-w', '%{http_code}|%{remote_ip}')
    if ($method -eq 'HEAD') { $a += '--head' } elseif ($method -eq 'POST') { $a += @('--data', '__VIEWSTATE=abc&__EVENTTARGET=x') }
    $w = ((& curl.exe @a ($base + $pathQuery)) -join '').Split('|')
    if ($w.Count -lt 2 -or $w[1] -ne '127.0.0.1') { throw 'NOT_LOOPBACK' }
    $h = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
    $b = if ($method -ne 'HEAD' -and (Test-Path -LiteralPath $out)) { [IO.File]::ReadAllText($out, $utf8) } else { '' }
    return [pscustomobject]@{ Status = [int]$w[0]; Headers = $h; Body = $b }
}
$data = '?id=' + $feedId + '&' + $pk + '=' + $fp
$cases = @(foreach ($pg in 'export.aspx', 'export_csv.aspx') { @{ m = 'GET'; u = '/' + $pg + $data }; @{ m = 'GET'; u = '/' + $pg }; @{ m = 'HEAD'; u = '/' + $pg + $data }; @{ m = 'POST'; u = '/' + $pg + $data } })
function Test-Gone($c) {
    $r = Get-Probe $c.m $c.u
    $bodyOk = if ($c.m -eq 'HEAD') { $true } else { $r.Body -ceq $gone }
    return ($r.Status -eq 410 -and $bodyOk -and $r.Headers -match '(?im)^Cache-Control:.*no-store' -and $r.Headers -notmatch '(?im)^Location:')
}
$mine = $false
try {
    if ((Get-Scalar 'SELECT @@server_uuid AS ksval;') -ne '1167ebae-d0c0-11f1-b348-9c7bef540c10') { throw 'non e il LAB' }
    if ((Get-Scalar ('SELECT COUNT(*) AS ksval FROM `export` WHERE ID = ' + $feedId + ';')) -ne '0') { throw 'feed di prova gia presente' }
    $art = Get-Scalar 'SELECT MIN(v.id) AS ksval FROM vsuperarticoli v JOIN articoli a ON a.id = v.id WHERE v.export = 1 AND v.nlistino = 1 AND a.Abilitato = 1 AND v.Prezzo > 0;'
    if ($art -notmatch '^[0-9]+$') { throw 'nessun articolo di prova' }
    $mine = $true
    $null = Invoke-Sql ('INSERT INTO `export` (ID, Descrizione, `Password`, FormatString, NListino, IvaTipo, Giacenza, SpeseSpedizione, GiorniSpedizione, Azienda, Tipo, IdVettore, NListino2, Tutto_in_minuscolo, Google, Amazon, NoVettoreSuGratis, Abilitato) VALUES (' + $feedId + ", 'KSRETIRED', '" + $fp + "', '#id#|#Prezzo#', 1, 2, -1, 5, 2, 'www.taikun.it', 'txt', 0, 0, 0, 0, 0, 0, 1);" +
        ' INSERT INTO export_filtri (ExportId, MarcheId, SettoriId, CategorieId, TipologieId, GruppiId, SottogruppiId, ArticoliId) VALUES (' + $feedId + ', -1, -1, -1, -1, -1, -1, ' + $art + ');') -Write

    Write-Host 'V. pagine di prima'
    $old = @{}
    foreach ($f in $siteFiles) { $t = Join-Path $tmp 'old.bin'; & cmd.exe /c ('git -C "' + $root + '" show ' + $OldSha + ':' + $f + ' > "' + $t + '"'); if ($LASTEXITCODE -ne 0) { throw 'GIT_SHOW' }; $old[$f] = [IO.File]::ReadAllBytes($t) }
    Set-Site $old
    foreach ($pg in 'export.aspx', 'export_csv.aspx') { $r = Get-Probe 'GET' ('/' + $pg + $data); Check ($r.Status -eq 200 -and $r.Body -match ('(?m)^"?' + $art + '\b')) ('V1 ' + $pg + ' di prima: 200 con l''articolo di prova (' + $r.Status + ')') }
    Check (@($cases | Where-Object { Test-Gone $_ }).Count -eq 0) 'V2 sulle pagine di prima ogni controllo di R fallisce'

    Write-Host 'R. pagine del repository'
    $new = @{}; foreach ($f in $siteFiles) { $p = Join-Path $root $f; $new[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
    Check ($null -eq $new['export.aspx.vb'] -and $null -eq $new['export_csv.aspx.vb']) 'R0 nel repository non ci sono piu i due .aspx.vb'
    Set-Site $new
    foreach ($c in $cases) { Check (Test-Gone $c) ('R1 ' + $c.m + ' ' + ($c.u -replace '\?.*', $(if ($c.u.Contains('?')) { ' con dati validi' } else { '' })) + ': 410, no-store') }
} catch {
    Write-Host ('  FAIL ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    try { Set-Site $orig } catch { Write-Host '  FAIL ripristino del sito'; $e2e.Add('ripristino') }
    if ($mine) {
        $null = Invoke-Sql ('DELETE FROM export_filtri WHERE ExportId = ' + $feedId + '; DELETE FROM `export` WHERE ID = ' + $feedId + " AND Descrizione = 'KSRETIRED';") -Write
        if ((Get-Scalar ('SELECT (SELECT COUNT(*) FROM `export` WHERE ID = ' + $feedId + ') + (SELECT COUNT(*) FROM export_filtri WHERE ExportId = ' + $feedId + ') AS ksval;')) -ne '0') { Write-Host '  FAIL fixture rimaste'; $e2e.Add('fixture') }
    }
    try { $siteMutex.ReleaseMutex() } catch { }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($e2e.Count -gt 0) { Write-Host ('EXPORT_LEGACY_RETIRED FAIL (' + $e2e.Count + ')'); exit 1 }
Write-Host 'EXPORT_LEGACY_RETIRED PASS'
