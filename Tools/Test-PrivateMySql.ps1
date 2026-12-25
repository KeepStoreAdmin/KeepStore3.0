[CmdletBinding()]
param([switch]$SourceOnly)

# NEWSLETTER-DB-TESTS-PRIVATE-1A. Due prove:
# 1) sorgente (gate della CI, un secondo): un test che carica gli script della newsletter lavora sul MySQL privato e non nomina il LAB condiviso; l'aiuto usa solo la pipe.
#    Unici ammessi sul LAB: i due test del sito, che lasciano gli oggetti come li trovano (KeepStoreLabNewsletterState.ps1);
# 2) server vero (circa 40 s): rete spenta, account limitato, spegnimento e cartella tolta, test ucciso a meta, server morto prima della fine; mutazione senza Job.
# Solo ASCII (Windows PowerShell 5.1).
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$failures = New-Object System.Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $failures.Add($name) } }

$onLab = @('Test-NewsletterConfirmation.ps1', 'Test-NewsletterRegistration.ps1')
# '' = a posto
function Test-Source([string]$name, [string]$text) {
    if ($name -eq 'KeepStorePrivateMySql.ps1') {
        if ($text -notmatch '--skip-networking' -or $text -notmatch '--protocol=PIPE' -or $text -match '--port|--host|protocol=TCP|1[38][38]\d\d|clixml') { return 'l''aiuto deve usare solo la pipe, con la rete spenta' }
        return ''
    }
    if ($onLab -contains $name -or $text -notmatch 'KeepStoreConfirmDropNewsletter|NEWSLETTER_\w*DB_SCRIPTS') { return '' }
    if ($text -notmatch "(?m)^\. \(Join-Path \`$PSScriptRoot 'KeepStorePrivateMySql\.ps1'\)" -or $text -notmatch '(?m)^\s*Start-PrivateMySql ') { return 'script della newsletter senza MySQL privato' }
    if ($text -match 'Invoke-KeepStoreLabSql|\$labSql|clixml|13317|mysqld?\.exe|powershell\.exe') { return 'il test puo raggiungere il LAB condiviso' }
    return ''
}

Write-Host '(1) sorgenti'
$files = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.ps1' | Where-Object { $_.Name -like 'Test-*' -or $_.Name -eq 'KeepStorePrivateMySql.ps1' } | Where-Object { $_.Name -ne 'Test-PrivateMySql.ps1' })
$seen = 0; $src = @{}
foreach ($f in $files) {
    $t = [IO.File]::ReadAllText($f.FullName); $src[$f.Name] = $t
    if ($t -match 'KeepStorePrivateMySql\.ps1') { $seen++ }
    $r = Test-Source $f.Name $t
    if ($r -ne '') { Check $false ($f.Name + ': ' + $r) }
}
Check ($seen -ge 7) ('file sul MySQL privato riconosciuti: ' + $seen)
$db = $src['Test-NewsletterDb.ps1']; $own = $src['KeepStorePrivateMySql.ps1']
$bad = @(
    (Test-Source 'Test-NewsletterDb.ps1' ($db + "`n`$x = 'Tools\Invoke-KeepStoreLabSql.ps1'")),
    (Test-Source 'Test-NewsletterDb.ps1' ($db -replace 'Start-PrivateMySql ', 'Start-Altro ')),
    (Test-Source 'Test-NuovoRollback.ps1' "`$q = 'SET @KeepStoreConfirmDropNewsletter = 1;'"),
    (Test-Source 'KeepStorePrivateMySql.ps1' ($own -replace '--protocol=PIPE', '--protocol=TCP')),
    (Test-Source 'KeepStorePrivateMySql.ps1' ($own -replace '--skip-networking', '')))
Check (@($bad | Where-Object { $_ -eq '' }).Count -eq 0) ('mutazioni del sorgente viste ' + @($bad | Where-Object { $_ -ne '' }).Count + ' su 5')

if (-not $SourceOnly -and $failures.Count -eq 0) {
    . (Join-Path $PSScriptRoot 'KeepStorePrivateMySql.ps1')
    if (-not (Test-Path -LiteralPath (Join-Path $script:PmEngine 'bin\mysqld.exe'))) { Write-Host 'PRIVATE_MYSQL NON ESEGUITO: programmi MySQL del LAB assenti'; exit 2 }
    $work = Join-Path ([IO.Path]::GetTempPath()) ('ks-testprivate-' + [Guid]::NewGuid().ToString('N')); $null = New-Item -ItemType Directory -Path $work
    # Avvia un altro test con il testo indicato dell'aiuto, lo uccide a meta; restituisce id del suo mysqld e cartella.
    function Invoke-Interrupted([string]$helper) {
        $h = Join-Path $work ([Guid]::NewGuid().ToString('N') + '.ps1'); $note = $h + '.txt'
        [IO.File]::WriteAllText($h, $helper + "`r`nStart-PrivateMySql 'ks_prova_interrotta'`r`n[IO.File]::WriteAllText('" + $note + "', [string]`$script:PmProc.Id + '|' + `$script:PmDir)`r`nStart-Sleep -Seconds 120`r`n")
        $p = Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -ExecutionPolicy RemoteSigned -File "' + $h + '"') -PassThru -WindowStyle Hidden
        $limit = (Get-Date).AddSeconds(90)
        while (-not (Test-Path -LiteralPath $note) -and -not $p.HasExited -and (Get-Date) -lt $limit) { Start-Sleep -Milliseconds 300 }
        Start-Sleep -Milliseconds 300
        $ok = Test-Path -LiteralPath $note
        if (-not $p.HasExited) { $p.Kill(); $null = $p.WaitForExit(10000) }
        if (-not $ok) { throw 'il test da interrompere non e partito' }
        $v = [IO.File]::ReadAllText($note).Split('|')
        Start-Sleep -Seconds 2
        return [pscustomobject]@{ Id = [int]$v[0]; Dir = $v[1]; Server = (Get-Process -Id ([int]$v[0]) -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -eq 'mysqld' }) }
    }
    try {
        Write-Host '(2) server vero'
        $a = Invoke-Interrupted $own
        Check ($null -eq $a.Server -and (Test-Path -LiteralPath $a.Dir)) 'test ucciso a meta: il suo server si chiude da solo'
        Start-PrivateMySql 'ks_prova_aiuto'
        Check (-not (Test-Path -LiteralPath $a.Dir)) 'la cartella rimasta e tolta dall''avvio successivo'
        $o = Invoke-PrivateSql "SELECT CONCAT_WS('/', @@skip_networking, @@port, SUBSTRING_INDEX(CURRENT_USER(), '@', 1), DATABASE());"
        Check ($o -match '(?m)^1/0/ks_prova/ks_prova_aiuto$') 'rete spenta, nessuna porta, account limitato'
        Check ((Invoke-PrivateSql 'CREATE TABLE t (Id int);') -match 'ERROR 1792') 'senza -Write la sessione e in sola lettura'
        Check ((Invoke-PrivateSql 'CREATE DATABASE ks_altro;' -Write) -match 'ERROR 1044') 'fuori dal proprio schema non scrive'
        $id = $script:PmProc.Id; $dir = $script:PmDir
        Check ((Stop-PrivateMySql) -eq '' -and $null -eq (Get-Process -Id $id -ErrorAction SilentlyContinue) -and -not (Test-Path -LiteralPath $dir)) 'spento e cartella tolta'
        $refused = $false; try { $null = Invoke-PrivateSql 'SELECT 1;' } catch { $refused = $true }
        Check $refused 'dopo lo spegnimento nessuna istruzione parte'
        Start-PrivateMySql 'ks_prova_aiuto'; $script:PmProc.Kill(); $null = $script:PmProc.WaitForExit(10000)
        Check ((Stop-PrivateMySql) -match 'spento prima della fine') 'server morto prima della fine: segnalato'
        $add = '    [KsPrivateJob]::Add($script:PmJob, $p.Handle)'
        $m = Invoke-Interrupted ($own.Replace($add, ''))
        Check ($own.Contains($add) -and $null -ne $m.Server) 'mutazione senza Job vista: il server resta acceso'
        if ($null -ne $m.Server) { $m.Server.Kill(); $null = $m.Server.WaitForExit(10000) }
        Remove-PrivateMySqlLeftovers
        Check (-not (Test-Path -LiteralPath $m.Dir)) 'niente resta di questa prova'
    } catch { Check $false ('eccezione: ' + $_.Exception.Message) }
    finally { $null = Stop-PrivateMySql; Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($failures.Count -gt 0) { Write-Host ('PRIVATE_MYSQL FAIL: ' + $failures.Count); exit 1 }
Write-Host 'PRIVATE_MYSQL PASS'
