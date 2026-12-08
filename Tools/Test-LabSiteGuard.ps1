# LAB-TESTS-RESTORE-1A - prova di Tools/KeepStoreLabSiteGuard.ps1 e del suo uso.
# Parte 1 (sempre): repository e sito FINTI sotto la temp di sistema: deriva vuota solo se differisce un file proprio del test;
# deriva per file diverso, mancante, codice solo-LAB, nuovo non tracciato, tracciato cancellato, piano fallito; lucchetto
# (secondo processo LAB_BUSY, Sync -Apply LOCKED, lucchetto libero dopo l'uscita). Poi i controlli di sorgente sui quattro
# test, sul runner e su Sync; poi i mutanti (guardia, Sync, posizione della guardia), ognuno deve far fallire un controllo.
# Parte 2 (-Lab): sito LAB vero, senza scriverci: con un file non tracciato nella copia di lavoro Test-PdpOfferBox deve fermarsi
# con LAB_NOT_ALIGNED e i file del sito restano byte per byte com'erano. Da lanciare con il LAB allineato.
# Solo ASCII.
param([switch]$Lab, [switch]$SkipMutants)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$guardPath = Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1'
$syncPath = Join-Path $PSScriptRoot 'Sync-KeepStoreLabSite.ps1'
$failures = New-Object System.Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $script:failures.Add($name) } }
if (-not (Test-Path -LiteralPath $guardPath)) { Write-Host 'LAB_SITE_GUARD_TEST FAIL: Tools/KeepStoreLabSiteGuard.ps1 non esiste'; exit 1 }

function Write-File([string]$path, [string]$text) {
    $dir = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($false)))
}
function Invoke-Git([string]$dir, [string[]]$gitArgs) { & git -C $dir @gitArgs 2>&1 | Out-Null; if ($LASTEXITCODE -ne 0) { throw ('git ' + ($gitArgs -join ' ')) } }
function Invoke-Ps([string[]]$psArgs) {
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy RemoteSigned @psArgs 2>&1 | ForEach-Object { [string]$_ }
    return [pscustomobject]@{ Code = $LASTEXITCODE; Text = ($out -join "`n") }
}
function Get-Sha([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    $s = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($s.ComputeHash([IO.File]::ReadAllBytes($path)))).Replace('-', '') } finally { $s.Dispose() }
}

# Script di appoggio: carica la guardia indicata e stampa la deriva oppure entra (e tiene il lucchetto per HoldMs).
$helperText = @'
param([string]$Guard, [string]$Site, [string]$Repo, [string]$LockDir, [string]$Own = '', [string]$Mode = 'drift', [int]$HoldMs = 0, [string]$Flag = '')
. $Guard
$own = @($Own.Split(',') | Where-Object { $_ -ne '' })
if ($Mode -eq 'drift') {
    $d = @(Get-LabSiteDrift -OwnFiles $own -SiteRoot $Site -RepoRoot $Repo -TestSite)
    Write-Host ('DRIFT=' + $d.Count); foreach ($x in $d) { Write-Host ('D ' + $x) }; exit 0
}
if (-not (Enter-LabSiteTest -OwnFiles $own -SiteRoot $Site -RepoRoot $Repo -LockDir $LockDir -TestSite)) { exit 1 }
Write-Host 'ENTERED'
if ($Flag -ne '') { [IO.File]::WriteAllText($Flag, 'in') }
if ($HoldMs -gt 0) { Start-Sleep -Milliseconds $HoldMs }
exit 0
'@

# Parte 1 su una cartella di strumenti (originali o con un mutante); restituisce il numero di controlli falliti.
function Invoke-Suite([string]$toolDir, [bool]$verbose) {
    $saved = $script:failures; $script:failures = New-Object System.Collections.Generic.List[string]
    if (-not $verbose) { function Check([bool]$ok, [string]$name) { if (-not $ok) { $script:failures.Add($name) } } }
    $root = Join-Path ([IO.Path]::GetTempPath()) ('ks-labguard-test-' + [Guid]::NewGuid().ToString('N').Substring(0, 12))
    $repo = Join-Path $root 'repo'; $site = Join-Path $root 'site'; $lockDir = Join-Path $root 'locks'
    $guard = Join-Path $toolDir 'KeepStoreLabSiteGuard.ps1'; $sync = Join-Path $toolDir 'Sync-KeepStoreLabSite.ps1'
    $helper = Join-Path $root 'helper.ps1'
    try {
        New-Item -ItemType Directory -Path $repo, $site, $lockDir -Force | Out-Null
        Write-File $helper $helperText
        foreach ($f in @('Default.aspx', 'App_Code\A.vb', 'App_Code\B.vb', 'Public\css\s.css', 'own.aspx')) { Write-File (Join-Path $repo $f) ('repo ' + $f) }
        Invoke-Git $repo @('init', '-q'); Invoke-Git $repo @('config', 'user.email', 'test@example.invalid'); Invoke-Git $repo @('config', 'user.name', 'test')
        Invoke-Git $repo @('config', 'core.autocrlf', 'false'); Invoke-Git $repo @('add', '-A'); Invoke-Git $repo @('commit', '-q', '-m', 'base')
        Write-File "$site\.keepstore-lab-sync-test" 'marker'
        foreach ($f in @('Default.aspx', 'App_Code\A.vb', 'App_Code\B.vb', 'Public\css\s.css', 'own.aspx')) { Write-File (Join-Path $site $f) ('repo ' + $f) }
        $common = @('-File', $helper, '-Guard', $guard, '-Site', $site, '-Repo', $repo, '-LockDir', $lockDir)
        function Get-Drift([string]$own) { $x = $common + @('-Mode', 'drift'); if ($own -ne '') { $x += @('-Own', $own) }; return (Invoke-Ps $x).Text }

        $t = Get-Drift ''
        Check ($t -match 'DRIFT=0') 'sito allineato: deriva vuota'
        Write-File "$site\own.aspx" 'test mutation'
        $t = Get-Drift 'own.aspx'
        Check ($t -match 'DRIFT=0') 'differisce solo il file proprio: deriva vuota'
        $t = Get-Drift ''
        Check ($t -match 'DIFF own.aspx') 'senza file propri lo stesso file e deriva'
        Write-File "$site\own.aspx" 'repo own.aspx'
        Write-File "$site\App_Code\B.vb" 'changed in lab'
        $t = Get-Drift 'App_Code\A.vb'
        Check ($t -match 'D DIFF App_Code/B.vb') 'altro file diverso nella stessa cartella di un file proprio: deriva'
        Write-File "$site\App_Code\B.vb" 'repo App_Code\B.vb'
        Remove-Item -LiteralPath "$site\Public\css\s.css"
        $t = Get-Drift ''
        Check ($t -match 'D MISS Public/css/s.css') 'file mancante nel sito: deriva'
        Write-File "$site\Public\css\s.css" 'repo Public\css\s.css'
        Write-File "$site\App_Code\LabOnly.vb" 'lab only'
        $t = Get-Drift ''
        Check ($t -match 'D LABONLY App_Code/LabOnly.vb') 'codice solo nel sito: deriva'
        Remove-Item -LiteralPath "$site\App_Code\LabOnly.vb"
        Write-File "$repo\App_Code\Nuovo.vb" 'untracked class'
        $t = Get-Drift ''
        Check ($t -match 'D UNTRACKED App_Code/Nuovo.vb') 'nuova classe non tracciata assente nel sito: deriva'
        Write-File "$repo\Public\img\x.png" 'untracked image'
        Write-File "$repo\docs\n.vb" 'untracked doc code'
        $t = Get-Drift 'App_Code\Nuovo.vb'
        Check (($t -match 'DRIFT=0')) 'immagini, docs e file propri non tracciati non sono deriva'
        Remove-Item -LiteralPath "$repo\App_Code\Nuovo.vb", "$repo\Public\img\x.png", "$repo\docs\n.vb"
        Remove-Item -LiteralPath "$repo\App_Code\B.vb"
        $t = Get-Drift ''
        Check ($t -match 'D DELETED App_Code/B.vb') 'tracciato cancellato nella copia di lavoro ma presente nel sito: deriva'
        Invoke-Git $repo @('checkout', '-q', '--', 'App_Code/B.vb')
        Remove-Item -LiteralPath "$site\.keepstore-lab-sync-test"
        $t = Get-Drift ''
        Check ($t -match 'D PLAN_FAILED') 'piano che fallisce: deriva'
        Write-File "$site\.keepstore-lab-sync-test" 'marker'

        # Lucchetto: A entra e lo tiene; B riceve LAB_BUSY; Sync -Apply riceve LOCKED; dopo l'uscita di A, C entra.
        $flag = Join-Path $root 'a.flag'
        $aOut = Join-Path $root 'a.out'
        $aArgs = '-NoProfile -ExecutionPolicy RemoteSigned -File "' + $helper + '" -Guard "' + $guard + '" -Site "' + $site + '" -Repo "' + $repo + '" -LockDir "' + $lockDir + '" -Mode enter -HoldMs 15000 -Flag "' + $flag + '"'
        $a = Start-Process -FilePath 'powershell.exe' -ArgumentList $aArgs -NoNewWindow -PassThru -RedirectStandardOutput $aOut -RedirectStandardError ($aOut + '.err')
        $null = $a.Handle
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while (-not (Test-Path -LiteralPath $flag) -and -not $a.HasExited -and $sw.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 200 }
        Check (Test-Path -LiteralPath $flag) 'primo test entra con il sito allineato'
        $r = Invoke-Ps ($common + @('-Mode', 'enter'))
        Check ($r.Code -eq 1 -and $r.Text -match 'LAB_BUSY') 'secondo test mentre il primo gira: LAB_BUSY'
        Write-File "$site\Default.aspx" 'drift while locked'
        $before = Get-Sha "$site\Default.aspx"
        $r = Invoke-Ps @('-File', $sync, '-SiteRoot', $site, '-RepoRoot', $repo, '-BackupRoot', $lockDir, '-TestSite', '-Apply')
        Check ($r.Code -eq 1 -and $r.Text -match 'LAB_SYNC_STOP LOCKED') 'Sync -Apply mentre un test gira: LOCKED'
        Check ((Get-Sha "$site\Default.aspx") -eq $before -and -not (Test-Path -LiteralPath "$lockDir\KeepStoreLabSiteSync.lock")) 'Sync rifiutato non scrive e non lascia il suo lucchetto'
        try { $a.Kill() } catch { }
        $a.WaitForExit()
        Write-File "$site\Default.aspx" 'repo Default.aspx'
        $r = Invoke-Ps ($common + @('-Mode', 'enter'))
        Check ($r.Code -eq 0 -and $r.Text -match 'ENTERED') 'dopo un Kill del primo il lucchetto e libero'
        Write-File "$site\Default.aspx" 'drift'
        $r = Invoke-Ps ($common + @('-Mode', 'enter'))
        Check ($r.Code -eq 1 -and $r.Text -match 'LAB_NOT_ALIGNED' -and $r.Text -match 'Sync-KeepStoreLabSite.ps1 -Apply') 'sito non allineato: LAB_NOT_ALIGNED con il rimedio'
        Write-File "$lockDir\KeepStoreLabSiteSync.lock" ''
        Write-File "$site\Default.aspx" 'repo Default.aspx'
        $r = Invoke-Ps ($common + @('-Mode', 'enter'))
        Check ($r.Code -eq 1 -and $r.Text -match 'LAB_BUSY') 'sincronizzazione in corso: LAB_BUSY'
    } finally {
        Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    }
    $n = $script:failures.Count
    if ($verbose) { $saved.AddRange($script:failures) }
    $script:failures = $saved
    return $n
}

# Posizione della guardia nel testo di un test: caricata, chiamata con i file propri, prima del primo try a inizio riga,
# prima della chiusura di Edge e del primo Sync-Site.
function Test-GuardPosition([string]$text) {
    $load = $text.IndexOf(". (Join-Path `$PSScriptRoot 'KeepStoreLabSiteGuard.ps1')")
    $call = $text.IndexOf('if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }')
    if ($load -lt 0 -or $call -lt 0 -or $load -gt $call) { return $false }
    $try = [regex]::Match($text, '(?m)^try \{').Index
    $edge = $text.IndexOf("'ks-edge-'")
    $sync = [regex]::Match($text, '(?m)^\s+Sync-Site\s*$').Index
    if ($call -gt $try -or $call -gt $sync) { return $false }
    if ($edge -ge 0 -and $call -gt $edge) { return $false }
    return $true
}

Write-Host 'Parte 1: sito finto'
$n = Invoke-Suite $PSScriptRoot $true
Write-Host 'Sorgente'
foreach ($t in @('Test-PriceStates.ps1', 'Test-PdpOfferBox.ps1', 'Test-HeadingLevels.ps1', 'Test-TenantAccent.ps1', 'Test-TypeScale.ps1')) {
    Check (Test-GuardPosition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot $t)))) ($t + ': guardia prima di ogni scrittura')
}
$ta = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Test-TenantAccent.ps1'))
Check (-not $ta.Contains("catch { Write-Host '  ATTENZIONE: file del sito LAB non ripristinati' }")) 'Test-TenantAccent: nessun ripristino fallito in silenzio'
Check ($ta.Contains('$mutantFail.Count -gt 0 -or $siteRestoreFailed) { exit 1 }')) 'Test-TenantAccent: ripristino nella condizione di uscita'
$ps = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Test-PriceStates.ps1'))
Check ($ps.IndexOf('if ($SkipSite)') -lt $ps.IndexOf('Enter-LabSiteTest')) 'Test-PriceStates: -SkipSite non chiede il LAB'
$rn = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Run-KeepStoreRelatedTests.ps1'))
Check ($rn.Contains("IndexOf('KeepStoreLabSiteGuard.ps1'") -and $rn.Contains('$running.Count -gt 0 -and ($next.Exclusive -or $runningExclusive)')) 'runner: i test sul sito LAB girano da soli'
Check ($rn.Contains('LAB_CHECK')) 'runner: dopo un Kill chiede di ricontrollare il sito LAB'
$failed = $script:failures.Count

if (-not $SkipMutants -and $failed -eq 0) {
    Write-Host 'Mutanti'
    $gsrc = [IO.File]::ReadAllText($guardPath); $ssrc = [IO.File]::ReadAllText($syncPath)
    $mutants = [ordered]@{
        'G1 file propri tolti per prefisso' = @('G', 'if (-not $own.ContainsKey((ConvertTo-LabGuardRel $rel))) { $drift.Add($l) }', 'if (@($own.Keys | Where-Object { (ConvertTo-LabGuardRel $rel).StartsWith($_.Substring(0, 4)) }).Count -eq 0) { $drift.Add($l) }')
        'G2 uscita del piano ignorata' = @('G', 'if ($plan.Exit -ne 0 -or -not $hasPlan)', 'if ($false)')
        'G3 non tracciati ignorati' = @('G', "{ `$drift.Add('UNTRACKED ' + `$rel) }", '{ $null = $rel }')
        'G4 tracciati cancellati ignorati' = @('G', "{ `$drift.Add('DELETED ' + `$rel) }", '{ $null = $rel }')
        'G5 lucchetto non tenuto' = @('G', '$script:LabGuardLock = $s', '$s.Dispose()')
        'G6 sincronizzazione in corso ignorata' = @('G', "if ([IO.File]::Exists((Join-Path `$LockDir 'KeepStoreLabSiteSync.lock')))", 'if ($false)')
        'S1 Sync ignora il lucchetto dei test' = @('S', "Stop-Sync 'LOCKED' 'un test sta usando il sito", "Write-Host 'LOCKED' 'un test sta usando il sito")
    }
    $mdir = Join-Path ([IO.Path]::GetTempPath()) ('ks-labguard-mut-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $mdir | Out-Null
    try {
        foreach ($k in $mutants.Keys) {
            $m = $mutants[$k]
            $isGuard = ($m[0] -eq 'G')
            $src = if ($isGuard) { $gsrc } else { $ssrc }
            if (-not $src.Contains($m[1])) { Check $false ($k + ': ancora non trovata'); continue }
            $g = if ($isGuard) { $gsrc.Replace($m[1], $m[2]) } else { $gsrc }
            $s = if ($isGuard) { $ssrc } else { $ssrc.Replace($m[1], $m[2]) }
            [IO.File]::WriteAllText((Join-Path $mdir 'KeepStoreLabSiteGuard.ps1'), $g, (New-Object Text.UTF8Encoding($false)))
            [IO.File]::WriteAllText((Join-Path $mdir 'Sync-KeepStoreLabSite.ps1'), $s, (New-Object Text.UTF8Encoding($false)))
            $r = Invoke-Suite $mdir $false
            Check ($r -gt 0) ($k + ' respinto (' + $r + ' controlli rossi)')
        }
    } finally { Remove-Item -LiteralPath $mdir -Recurse -Force -ErrorAction SilentlyContinue }
    $pdp = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Test-PdpOfferBox.ps1'))
    $call = 'if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }'
    $inside = [regex]::Replace($pdp.Replace($call, ''), '(?m)^try \{', ('try {' + "`r`n    " + $call), 1)
    Check (-not (Test-GuardPosition $inside)) 'G7 guardia dentro il try respinta'
}

if ($Lab) {
    Write-Host 'Parte 2: sito LAB vero (nessuna scrittura nel sito)'
    $site = 'C:\Temp\KeepStoreRegOrderLab-20261025\site'
    $own = @('articolo.aspx', 'articolo.aspx.vb', 'App_Code\ProductPromotionDisplayHelper.vb', 'Public\assets\keepstore\css\ks-pdp-offer-box.css')
    $probe = Join-Path $repoRoot 'Public\assets\keepstore\css\ks-lab-guard-probe.css'
    $before = @{}; foreach ($f in $own) { $before[$f] = Get-Sha (Join-Path $site $f) }
    try {
        Write-File $probe '/* sonda di Test-LabSiteGuard: file non tracciato assente nel LAB */'
        $r = Invoke-Ps @('-File', (Join-Path $PSScriptRoot 'Test-PdpOfferBox.ps1'), '-SkipMutants')
        Check ($r.Code -eq 1 -and $r.Text -match 'LAB_NOT_ALIGNED' -and $r.Text -match 'UNTRACKED Public/assets/keepstore/css/ks-lab-guard-probe.css') 'LAB: Test-PdpOfferBox si ferma con un file non tracciato'
    } finally { Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue }
    $same = $true; foreach ($f in $own) { if ((Get-Sha (Join-Path $site $f)) -ne $before[$f]) { $same = $false } }
    Check $same 'LAB: i file del sito restano com''erano'
    $r = Invoke-Ps @('-File', $syncPath)
    Check ($r.Code -eq 0 -and $r.Text -match 'LAB_SYNC_PLAN diff=0 missing=0 labonly=0') 'LAB: piano a zero'
}

if ($script:failures.Count -gt 0) { Write-Host ('LAB_SITE_GUARD_TEST FAIL (' + $script:failures.Count + ' controlli)'); exit 1 }
Write-Host 'LAB_SITE_GUARD_TEST PASS'
exit 0
