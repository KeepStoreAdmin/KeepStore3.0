# LAB-SITE-SYNC-1A - allinea il sito LAB (IIS 18843) ai file versionati della copia di lavoro, con copia di sicurezza e ripristino.
# Senza opzioni: solo PIANO (nessuna scrittura). -Apply: copia i file diversi o mancanti e mette in quarantena i file di codice
# presenti solo nel LAB (.vb .aspx .ashx .asmx .ascx .master .asax .svc .cs e App_WebReferences), dopo averne salvato una copia
# verificata e il manifest. -Restore <cartella>: riporta ogni file allo stato di prima, file per file.
# Mai toccati: web.config* (a ogni livello), App_Data, Bin solo-LAB, aspnet_client, immagini/JS/CSS solo-LAB, docs, Tools, tests,
# Database Taikun, Public/Export, Public/Amazon, .well-known, *.md, .git*. Durante le scritture c'e App_Offline.htm (nessun riavvio di IIS).
# Destinazione ammessa: il solo sito LAB (percorso esatto + UUID attestato del MySQL LAB in ..\mysql\data\auto.cnf); con -TestSite una
# cartella sotto la temp di sistema che contiene il marcatore .keepstore-lab-sync-test (solo per Tools/Test-LabSiteSync.ps1).
param(
    [string]$SiteRoot = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    [string]$RepoRoot = '',
    [string]$BackupRoot = 'C:\Temp',
    [switch]$Apply,
    [string]$Restore = '',
    [switch]$TestSite,
    [int]$FailAfterWrites = 0
)
$ErrorActionPreference = 'Stop'
$ToolVersion = 'LAB-SITE-SYNC-1A'
$LabRoot = 'C:\Temp\KeepStoreRegOrderLab-20261025\site'
$LabUuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10'
$TestMarker = '.keepstore-lab-sync-test'
# I soli web.config di cartella versionati che il LAB riceve (SITE-STATIC-ASSETS-CACHE-1A: cache del browser); ogni altro web.config resta escluso.
$script:IncludedSiteConfigs = @('public/assets/keepstore/web.config', 'public/assets/images/web.config')
$script:ExcludedPrefixes = @('docs/', 'tools/', 'tests/', '.github/', '.claude/', '.vscode/', 'database taikun/', 'app_data/', 'public/export/', 'public/amazon/', '.well-known/', 'aspnet_client/', 'obj/')
$script:CodeExtensions = @('.vb', '.aspx', '.ashx', '.asmx', '.ascx', '.master', '.asax', '.svc', '.cs')
$OfflineText = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>LAB in aggiornamento</title></head><body><p>LAB in aggiornamento.</p></body></html>'

function Stop-Sync([string]$code, [string]$message) { Write-Host ('LAB_SYNC_STOP ' + $code + ': ' + $message); exit 1 }
if ([string]::IsNullOrWhiteSpace($RepoRoot)) { $RepoRoot = Split-Path -Parent $PSScriptRoot }
$SiteRoot = [IO.Path]::GetFullPath($SiteRoot).TrimEnd('\')
$RepoRoot = [IO.Path]::GetFullPath($RepoRoot).TrimEnd('\')
$BackupRoot = [IO.Path]::GetFullPath($BackupRoot).TrimEnd('\')

function Get-Sha([string]$path) {
    if (-not [IO.File]::Exists($path)) { return '' }
    $s = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($s.ComputeHash([IO.File]::ReadAllBytes($path)))).Replace('-', '') } finally { $s.Dispose() }
}

# Una sola regola di filtro per piano, copia, quarantena e ripristino (percorsi relativi con '/', confronto senza maiuscole).
function Test-Included([string]$rel) {
    $low = $rel.ToLowerInvariant()
    foreach ($p in $script:ExcludedPrefixes) { if ($low.StartsWith($p)) { return $false } }
    if ($script:IncludedSiteConfigs -contains $low) { return $true }
    $leaf = $low.Substring($low.LastIndexOf('/') + 1)
    if ($leaf.StartsWith('web.config')) { return $false }
    if ($leaf.EndsWith('.md') -or $leaf -eq '.gitignore' -or $leaf -eq '.gitattributes' -or $leaf -eq 'app_offline.htm' -or $leaf -eq $TestMarker) { return $false }
    return $true
}
function Test-CodeFile([string]$rel) {
    $low = $rel.ToLowerInvariant()
    if ($low.StartsWith('bin/')) { return $false }
    if ($low.StartsWith('app_webreferences/')) { return $true }
    foreach ($e in $script:CodeExtensions) { if ($low.EndsWith($e)) { return $true } }
    return $false
}
function Test-SafeRelative([string]$root, [string]$rel) {
    if ([string]::IsNullOrWhiteSpace($rel) -or $rel.Contains('..') -or $rel.Contains(':') -or $rel.StartsWith('/') -or $rel.StartsWith('\')) { return $false }
    if (-not (Test-Included $rel)) { return $false }
    $full = [IO.Path]::GetFullPath((Join-Path $root $rel.Replace('/', '\')))
    return $full.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)
}
function Test-SiteAllowed([string]$root, [bool]$testMode) {
    if (-not [IO.Directory]::Exists($root)) { return $false }
    if ($testMode) {
        $tmp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
        return ($root.StartsWith($tmp, [StringComparison]::OrdinalIgnoreCase) -and [IO.File]::Exists((Join-Path $root $TestMarker)))
    }
    if (-not [string]::Equals($root, $LabRoot, [StringComparison]::OrdinalIgnoreCase)) { return $false }
    if (-not [IO.File]::Exists((Join-Path $root 'web.config'))) { return $false }
    $auto = Join-Path ([IO.Path]::GetDirectoryName($root)) 'mysql\data\auto.cnf'
    if (-not [IO.File]::Exists($auto)) { return $false }
    return ([IO.File]::ReadAllText($auto).IndexOf($LabUuid, [StringComparison]::OrdinalIgnoreCase) -ge 0)
}
# Vero se la radice o una cartella (esistente) fra la radice e i file da scrivere e un collegamento.
function Test-ReparseOnPath([string]$root, $dirs) {
    if (([IO.File]::GetAttributes($root) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { return $true }
    $seen = @{}
    foreach ($d in $dirs) {
        $cur = $d
        while ($cur.Length -gt $root.Length -and -not $seen.ContainsKey($cur)) {
            $seen[$cur] = $true
            if ([IO.Directory]::Exists($cur) -and (([IO.File]::GetAttributes($cur) -band [IO.FileAttributes]::ReparsePoint) -ne 0)) { return $true }
            $cur = [IO.Path]::GetDirectoryName($cur)
        }
    }
    return $false
}
function Invoke-GitText([string[]]$gitArgs) {
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = 'git'
    $psi.Arguments = '-C "' + $RepoRoot + '" -c core.quotepath=off ' + ($gitArgs -join ' ')
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi)
    $out = $p.StandardOutput.ReadToEnd(); $null = $p.StandardError.ReadToEnd(); $p.WaitForExit()
    if ($p.ExitCode -ne 0) { Stop-Sync 'GIT' ('git ' + ($gitArgs -join ' ') + ' uscita ' + $p.ExitCode) }
    return $out
}
function Get-LabOnlyCode([string]$root, $tracked) {
    $list = New-Object System.Collections.Generic.List[string]
    foreach ($f in [IO.Directory]::EnumerateFiles($root, '*', [IO.SearchOption]::AllDirectories)) {
        $rel = $f.Substring($root.Length + 1).Replace('\', '/')
        if ((Test-Included $rel) -and (Test-CodeFile $rel) -and -not $tracked.ContainsKey($rel.ToLowerInvariant())) { $list.Add($rel) }
    }
    return $list
}
function Remove-AppOffline([string]$root) { $p = Join-Path $root 'App_Offline.htm'; if ([IO.File]::Exists($p)) { [IO.File]::Delete($p) } }
function Lock-Sync {
    if (-not [IO.Directory]::Exists($BackupRoot)) { [IO.Directory]::CreateDirectory($BackupRoot) | Out-Null }
    try { $s = [IO.File]::Open((Join-Path $BackupRoot 'KeepStoreLabSiteSync.lock'), [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None) }
    catch { Stop-Sync 'LOCKED' ('un''altra sincronizzazione e in corso o e rimasto il lucchetto in ' + $BackupRoot) }
    # LAB-TESTS-RESTORE-1A: un test di Tools che scrive nel sito tiene KeepStoreLabSiteTests.lock aperto in esclusiva (KeepStoreLabSiteGuard.ps1).
    $busy = $false
    $t = Join-Path $BackupRoot 'KeepStoreLabSiteTests.lock'
    if ([IO.File]::Exists($t)) { try { [IO.File]::Open($t, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None).Dispose() } catch { $busy = $true } }
    if ($busy) { Unlock-Sync $s; Stop-Sync 'LOCKED' 'un test sta usando il sito LAB; riprova quando ha finito' }
    return $s
}
function Unlock-Sync($stream) { if ($null -ne $stream) { $stream.Dispose(); $p = Join-Path $BackupRoot 'KeepStoreLabSiteSync.lock'; if ([IO.File]::Exists($p)) { [IO.File]::Delete($p) } } }
function Get-Full([string]$rel) { return (Join-Path $SiteRoot $rel.Replace('/', '\')) }

if (-not (Test-SiteAllowed $SiteRoot $TestSite)) { Stop-Sync 'TARGET_NOT_LAB' ('destinazione non ammessa: ' + $SiteRoot) }
if (-not [IO.Directory]::Exists((Join-Path $RepoRoot '.git')) -and -not [IO.File]::Exists((Join-Path $RepoRoot '.git'))) { Stop-Sync 'GIT' ('repository non trovato: ' + $RepoRoot) }

# ---------- Ripristino ----------
if ($Restore -ne '') {
    $bdir = [IO.Path]::GetFullPath($Restore).TrimEnd('\')
    $mpath = Join-Path $bdir 'manifest.json'
    if (-not [IO.File]::Exists($mpath)) { Stop-Sync 'MANIFEST_BAD' ('manifest non trovato: ' + $mpath) }
    $man = [IO.File]::ReadAllText($mpath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    if (-not [string]::Equals([string]$man.siteRoot, $SiteRoot, [StringComparison]::OrdinalIgnoreCase)) { Stop-Sync 'MANIFEST_BAD' 'il manifest e di un altro sito' }
    $entries = @($man.entries)
    foreach ($e in $entries) {
        if (-not (Test-SafeRelative $SiteRoot $e.path)) { Stop-Sync 'MANIFEST_BAD' ('percorso non ammesso nel manifest: ' + $e.path) }
        if (@('replace', 'create', 'quarantine') -notcontains [string]$e.action) { Stop-Sync 'MANIFEST_BAD' ('azione sconosciuta: ' + $e.action) }
    }
    $dirs = @($entries | ForEach-Object { [IO.Path]::GetDirectoryName((Get-Full $_.path)) })
    if (Test-ReparseOnPath $SiteRoot $dirs) { Stop-Sync 'TARGET_REPARSE' 'una cartella del sito da scrivere e un collegamento' }
    # Ogni file deve essere nello stato 'prima' (si salta) o 'dopo' (si ripristina); altrimenti ci si ferma senza scrivere nulla.
    $todo = New-Object System.Collections.Generic.List[object]
    foreach ($e in $entries) {
        $cur = Get-Full $e.path; $h = Get-Sha $cur
        $isBefore = ($h -eq [string]$e.before)
        $isAfter = ($h -eq [string]$e.after)
        $stateOk = ($isBefore -or $isAfter)
        if (-not $stateOk) { Stop-Sync 'RESTORE_CHANGED' ('file cambiato dopo la sincronizzazione: ' + $e.path) }
        if ($isAfter -and -not $isBefore) {
            if ([string]$e.before -ne '') {
                $bf = Join-Path (Join-Path $bdir 'files') $e.path.Replace('/', '\')
                if ((Get-Sha $bf) -ne [string]$e.before) { Stop-Sync 'BACKUP_MISMATCH' ('copia di sicurezza diversa dal manifest: ' + $e.path) }
            }
            $todo.Add($e)
        }
    }
    $lock = Lock-Sync
    $restored = 0; $removed = 0
    try {
        [IO.File]::WriteAllText((Join-Path $SiteRoot 'App_Offline.htm'), $OfflineText, (New-Object Text.UTF8Encoding($false)))
        foreach ($e in $todo) {
            $cur = Get-Full $e.path
            if ([string]$e.before -eq '') { [IO.File]::Delete($cur)  # RESTORE-DELETE
                $removed++ }
            else {
                $bf = Join-Path (Join-Path $bdir 'files') $e.path.Replace('/', '\')
                [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($cur)) | Out-Null
                [IO.File]::Copy($bf, $cur, $true); $restored++
            }
        }
    } finally {
        Remove-AppOffline $SiteRoot  # FINALLY
        Unlock-Sync $lock
    }
    foreach ($e in $entries) { if ((Get-Sha (Get-Full $e.path)) -ne [string]$e.before) { Stop-Sync 'RESTORE_VERIFY' ('dopo il ripristino il file non e quello di prima: ' + $e.path) } }
    Write-Host ('LAB_SYNC_RESTORED restored=' + $restored + ' removed=' + $removed + ' skipped=' + ($entries.Count - $todo.Count) + ' from=' + $bdir)
    exit 0
}

# ---------- Piano ----------
$tracked = @{}
$diff = New-Object System.Collections.Generic.List[string]
$miss = New-Object System.Collections.Generic.List[string]
foreach ($rel in (Invoke-GitText @('ls-files', '-z')).Split([char]0)) {
    if ($rel -eq '') { continue }
    $tracked[$rel.ToLowerInvariant()] = $true
    if (-not (Test-Included $rel)) { continue }
    $src = Join-Path $RepoRoot $rel.Replace('/', '\')
    if (-not [IO.File]::Exists($src)) { continue }
    $dst = Get-Full $rel
    if (-not [IO.File]::Exists($dst)) { $miss.Add($rel); continue }
    $repoHash = Get-Sha $src; $siteHash = Get-Sha $dst
    if ($repoHash -ne $siteHash) { $diff.Add($rel) }
}
$labOnly = @(Get-LabOnlyCode $SiteRoot $tracked)
Write-Host ('LAB_SYNC_PLAN diff=' + $diff.Count + ' missing=' + $miss.Count + ' labonly=' + $labOnly.Count + ' site=' + $SiteRoot)
foreach ($r in $diff) { Write-Host ('DIFF ' + $r) }
foreach ($r in $miss) { Write-Host ('MISS ' + $r) }
foreach ($r in $labOnly) { Write-Host ('LABONLY ' + $r) }
if (-not $Apply) { exit 0 }
if (($diff.Count + $miss.Count + $labOnly.Count) -eq 0) { Write-Host 'LAB_SYNC_NOTHING'; exit 0 }

# ---------- Applicazione ----------
# I file inclusi della copia di lavoro devono essere uguali a HEAD (le cancellazioni protette stanno in percorsi esclusi).
$dirty = New-Object System.Collections.Generic.List[string]
$skipNext = $false
foreach ($line in (Invoke-GitText @('status', '--porcelain=v1', '-z', '--untracked-files=no')).Split([char]0)) {
    if ($skipNext) { $skipNext = $false; if (Test-Included $line) { $dirty.Add($line) }; continue }
    if ($line.Length -lt 4) { continue }
    if ($line[0] -eq 'R' -or $line[0] -eq 'C') { $skipNext = $true }
    $rel = $line.Substring(3)
    if (Test-Included $rel) { $dirty.Add($rel) }
}
if ($dirty.Count -gt 0) { Stop-Sync 'SOURCE_DIRTY' ('file inclusi diversi da HEAD: ' + ($dirty -join ', ')) }
$headSha = (Invoke-GitText @('rev-parse', 'HEAD')).Trim()
if ([IO.File]::Exists((Join-Path $SiteRoot 'App_Offline.htm'))) { Stop-Sync 'OFFLINE_PRESENT' 'App_Offline.htm gia presente nel sito' }

$entries = New-Object System.Collections.Generic.List[object]
foreach ($r in $diff) { $entries.Add([ordered]@{ path = $r; action = 'replace'; before = (Get-Sha (Get-Full $r)); after = (Get-Sha (Join-Path $RepoRoot $r.Replace('/', '\'))) }) }
foreach ($r in $miss) { $entries.Add([ordered]@{ path = $r; action = 'create'; before = ''; after = (Get-Sha (Join-Path $RepoRoot $r.Replace('/', '\'))) }) }
foreach ($r in $labOnly) { $entries.Add([ordered]@{ path = $r; action = 'quarantine'; before = (Get-Sha (Get-Full $r)); after = '' }) }
foreach ($e in $entries) { if (-not (Test-SafeRelative $SiteRoot $e.path)) { Stop-Sync 'MANIFEST_BAD' ('percorso non ammesso: ' + $e.path) } }
$dirs = @($entries | ForEach-Object { [IO.Path]::GetDirectoryName((Get-Full $_.path)) })
if (Test-ReparseOnPath $SiteRoot $dirs) { Stop-Sync 'TARGET_REPARSE' 'una cartella del sito da scrivere e un collegamento' }

$lock = Lock-Sync
$writes = 0
$applyFailed = $false
$bdir = ''
try {
    $bdir = Join-Path $BackupRoot ('KeepStoreLabSiteBackup-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + $headSha.Substring(0, 7))
    [IO.Directory]::CreateDirectory((Join-Path $bdir 'files')) | Out-Null
    foreach ($e in $entries) {
        if ($e.before -eq '') { continue }
        $cur = Get-Full $e.path
        $bakFile = Join-Path (Join-Path $bdir 'files') $e.path.Replace('/', '\')
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($bakFile)) | Out-Null
        [IO.File]::Copy($cur, $bakFile, $true)
        if ((Get-Sha $bakFile) -ne $e.before) { Stop-Sync 'BACKUP_MISMATCH' ('copia di sicurezza non verificata: ' + $e.path) }
    }
    $man = [ordered]@{ tool = $ToolVersion; sourceSha = $headSha; repoRoot = $RepoRoot; siteRoot = $SiteRoot; createdUtc = (Get-Date).ToUniversalTime().ToString('o'); entries = $entries }
    [IO.File]::WriteAllText((Join-Path $bdir 'manifest.json'), ($man | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))
    try {
        [IO.File]::WriteAllText((Join-Path $SiteRoot 'App_Offline.htm'), $OfflineText, (New-Object Text.UTF8Encoding($false)))
        foreach ($e in $entries) {
            if ($FailAfterWrites -gt 0 -and $writes -ge $FailAfterWrites) { throw ('interruzione di prova dopo ' + $writes + ' scritture') }
            $cur = Get-Full $e.path
            if ($e.action -eq 'quarantine') { [IO.File]::Delete($cur) }
            else {
                [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($cur)) | Out-Null
                [IO.File]::Copy((Join-Path $RepoRoot $e.path.Replace('/', '\')), $cur, $true)
            }
            $writes++
        }
    } finally {
        Remove-AppOffline $SiteRoot  # FINALLY
    }
} catch {
    Write-Host ('LAB_SYNC_STOP APPLY_FAILED: ' + $_.Exception.Message + ' (ripristino: -Restore ' + $bdir + ')')
    $applyFailed = $true
} finally {
    Unlock-Sync $lock
}
if ($applyFailed) { exit 1 }
foreach ($e in $entries) { if ((Get-Sha (Get-Full $e.path)) -ne $e.after) { Stop-Sync 'APPLY_VERIFY' ('file non allineato dopo la copia: ' + $e.path + ' (ripristino: -Restore ' + $bdir + ')') } }
Write-Host ('LAB_SYNC_APPLIED source=' + $headSha + ' copied=' + ($diff.Count + $miss.Count) + ' quarantined=' + $labOnly.Count + ' backup=' + $bdir)
exit 0
