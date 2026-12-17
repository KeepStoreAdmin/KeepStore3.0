# LAB-TESTS-RESTORE-1A - guardia comune dei test che scrivono nel sito LAB (Test-PriceStates, Test-PdpOfferBox,
# Test-HeadingLevels, Test-TenantAccent). Si carica con il punto e si chiama PRIMA del try il cui finally riscrive il sito:
#   . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
#   if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
# Il test parte solo se (1) nessun altro test o sincronizzazione usa il sito (lucchetto tenuto fino alla fine del processo,
# rilasciato dal sistema anche dopo un Kill) e (2) il sito e uguale alla copia di lavoro, tolti i file che il test stesso scrive.
# Il confronto lo fa il piano di Tools/Sync-KeepStoreLabSite.ps1 (processo figlio: il piano scrive con Write-Host), piu i file
# non tracciati di codice, CSS e JS e i file tracciati cancellati nella copia di lavoro, che il piano non vede.

$script:LabGuardLock = $null
# I soli web.config di cartella versionati che il LAB riceve (SITE-STATIC-ASSETS-CACHE-1A); ogni altro web.config resta escluso.
$script:LabGuardIncludedConfigs = @('public/assets/keepstore/web.config', 'public/assets/images/web.config')
$script:LabGuardExcluded = @('docs/', 'tools/', 'tests/', '.github/', '.claude/', '.vscode/', 'database taikun/', 'app_data/', 'public/export/', 'public/amazon/', '.well-known/', 'aspnet_client/', 'obj/', 'bin/')
$script:LabGuardUntrackedExt = @('.vb', '.aspx', '.ashx', '.asmx', '.ascx', '.master', '.asax', '.svc', '.cs', '.css', '.js')

function ConvertTo-LabGuardRel([string]$p) { return $p.Replace('\', '/').TrimStart('/').ToLowerInvariant() }

function Test-LabGuardIncluded([string]$rel) {
    $low = ConvertTo-LabGuardRel $rel
    foreach ($p in $script:LabGuardExcluded) { if ($low.StartsWith($p)) { return $false } }
    if ($script:LabGuardIncludedConfigs -contains $low) { return $true }
    $leaf = $low.Substring($low.LastIndexOf('/') + 1)
    if ($leaf.StartsWith('web.config') -or $leaf.EndsWith('.md') -or $leaf -eq 'app_offline.htm' -or $leaf.StartsWith('.git')) { return $false }
    return $true
}

function Get-LabGuardFileSha([string]$path) {
    if (-not [IO.File]::Exists($path)) { return '' }
    $s = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($s.ComputeHash([IO.File]::ReadAllBytes($path)))).Replace('-', '') } finally { $s.Dispose() }
}

function Invoke-LabGuardProcess([string]$file, [string]$arguments) {
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $file
    $psi.Arguments = $arguments
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi)
    $out = $p.StandardOutput.ReadToEnd(); $err = $p.StandardError.ReadToEnd(); $p.WaitForExit()
    return [pscustomobject]@{ Exit = $p.ExitCode; Out = $out; Err = $err }
}

# Elenco delle differenze fra sito e copia di lavoro, tolti i file propri del test. Vuoto = allineato.
function Get-LabSiteDrift {
    param([string[]]$OwnFiles = @(), [string]$SiteRoot = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [string]$RepoRoot = '', [switch]$TestSite)
    if ([string]::IsNullOrWhiteSpace($RepoRoot)) { $RepoRoot = Split-Path -Parent $PSScriptRoot }
    $SiteRoot = [IO.Path]::GetFullPath($SiteRoot).TrimEnd('\')
    $RepoRoot = [IO.Path]::GetFullPath($RepoRoot).TrimEnd('\')
    $own = @{}; foreach ($f in $OwnFiles) { $own[(ConvertTo-LabGuardRel $f)] = $true }
    $drift = New-Object Collections.Generic.List[string]

    $sync = Join-Path $PSScriptRoot 'Sync-KeepStoreLabSite.ps1'
    $a = '-NoProfile -ExecutionPolicy RemoteSigned -File "' + $sync + '" -SiteRoot "' + $SiteRoot + '" -RepoRoot "' + $RepoRoot + '"'
    if ($TestSite) { $a += ' -TestSite' }
    $plan = Invoke-LabGuardProcess 'powershell.exe' $a
    $lines = @($plan.Out -split "`r?`n" | Where-Object { $_ -ne '' })
    $hasPlan = @($lines | Where-Object { $_.StartsWith('LAB_SYNC_PLAN ') }).Count -eq 1
    if ($plan.Exit -ne 0 -or -not $hasPlan) {
        $why = @($lines | Where-Object { $_.StartsWith('LAB_SYNC_STOP') }) + @('uscita ' + $plan.Exit)
        $drift.Add('PLAN_FAILED ' + $why[0])
        return $drift.ToArray()
    }
    foreach ($l in $lines) {
        foreach ($k in @('DIFF ', 'MISS ', 'LABONLY ')) {
            if ($l.StartsWith($k)) { $rel = $l.Substring($k.Length); if (-not $own.ContainsKey((ConvertTo-LabGuardRel $rel))) { $drift.Add($l) } }
        }
    }

    $git = Invoke-LabGuardProcess 'git' ('-C "' + $RepoRoot + '" -c core.quotepath=off ls-files --others --exclude-standard -z')
    if ($git.Exit -ne 0) { $drift.Add('GIT_FAILED ls-files --others'); return $drift.ToArray() }
    foreach ($rel in $git.Out.Split([char]0)) {
        if ($rel -eq '' -or -not (Test-LabGuardIncluded $rel)) { continue }
        $low = ConvertTo-LabGuardRel $rel
        if ($own.ContainsKey($low)) { continue }
        $ext = [IO.Path]::GetExtension($low)
        if ($script:LabGuardUntrackedExt -notcontains $ext) { continue }
        $src = Join-Path $RepoRoot $rel.Replace('/', '\'); $dst = Join-Path $SiteRoot $rel.Replace('/', '\')
        if ((Get-LabGuardFileSha $src) -ne (Get-LabGuardFileSha $dst)) { $drift.Add('UNTRACKED ' + $rel) }
    }

    $git = Invoke-LabGuardProcess 'git' ('-C "' + $RepoRoot + '" -c core.quotepath=off ls-files --deleted -z')
    if ($git.Exit -ne 0) { $drift.Add('GIT_FAILED ls-files --deleted'); return $drift.ToArray() }
    foreach ($rel in $git.Out.Split([char]0)) {
        if ($rel -eq '' -or -not (Test-LabGuardIncluded $rel)) { continue }
        if ($own.ContainsKey((ConvertTo-LabGuardRel $rel))) { continue }
        if ([IO.File]::Exists((Join-Path $SiteRoot $rel.Replace('/', '\')))) { $drift.Add('DELETED ' + $rel) }
    }
    return $drift.ToArray()
}

# Lucchetto dei test sul sito LAB: aperto in esclusiva e mai chiuso dal test (lo chiude il sistema alla fine del processo).
function Lock-LabSiteTests {
    param([string]$LockDir = 'C:\Temp')
    if ($null -ne $script:LabGuardLock) { return $true }
    if (-not [IO.Directory]::Exists($LockDir)) { [IO.Directory]::CreateDirectory($LockDir) | Out-Null }
    try { $s = [IO.File]::Open((Join-Path $LockDir 'KeepStoreLabSiteTests.lock'), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
    catch { return $false }
    # Dopo il nostro lucchetto, una sincronizzazione in corso si vede dal suo; Sync fa il controllo inverso.
    if ([IO.File]::Exists((Join-Path $LockDir 'KeepStoreLabSiteSync.lock'))) { $s.Dispose(); return $false }
    $script:LabGuardLock = $s
    return $true
}

function Enter-LabSiteTest {
    param([string[]]$OwnFiles = @(), [string]$SiteRoot = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [string]$RepoRoot = '', [string]$LockDir = 'C:\Temp', [switch]$TestSite)
    if (-not (Lock-LabSiteTests -LockDir $LockDir)) {
        Write-Host ('LAB_BUSY: un altro test o una sincronizzazione sta usando il sito LAB (lucchetti in ' + $LockDir + '); riprova quando ha finito')
        return $false
    }
    $drift = @(Get-LabSiteDrift -OwnFiles $OwnFiles -SiteRoot $SiteRoot -RepoRoot $RepoRoot -TestSite:$TestSite)
    if ($drift.Count -gt 0) {
        Write-Host ('LAB_NOT_ALIGNED: il sito LAB non e uguale alla copia di lavoro (' + $drift.Count + ' differenze); nessun file del sito e stato toccato')
        foreach ($d in ($drift | Select-Object -First 20)) { Write-Host ('  ' + $d) }
        Write-Host '  Rimedio: commit sul ramo del task, poi powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools/Sync-KeepStoreLabSite.ps1 -Apply'
        return $false
    }
    return $true
}
