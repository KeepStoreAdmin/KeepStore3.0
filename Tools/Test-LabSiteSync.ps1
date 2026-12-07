# LAB-SITE-SYNC-1A - prova di Tools/Sync-KeepStoreLabSite.ps1.
# Parte 1 (sempre): repository e sito FINTI in una cartella sotto la temp di sistema; piano, -Apply, quarantena, esclusioni,
# manifest, -Restore byte per byte, -Apply interrotto, rifiuti (destinazione, collegamento, copia di lavoro sporca, file cambiato,
# manifest con percorso fuori sito, lucchetto); poi i mutanti dello strumento, ognuno deve far fallire la parte 1.
# Parte 2 (-Lab): sito LAB vero, solo lettura: piano a zero e pagine attese (da lanciare dopo Sync -Apply).
param([switch]$Lab, [switch]$SkipMutants)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$toolPath = Join-Path $PSScriptRoot 'Sync-KeepStoreLabSite.ps1'
$failures = New-Object System.Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $script:failures.Add($name) } }
if (-not (Test-Path -LiteralPath $toolPath)) { Write-Host 'LAB_SITE_SYNC_TEST FAIL: Tools/Sync-KeepStoreLabSite.ps1 non esiste'; exit 1 }

function Get-Sha([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    $s = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($s.ComputeHash([IO.File]::ReadAllBytes($path)))).Replace('-', '') } finally { $s.Dispose() }
}
function Get-TreeSnapshot([string]$root) {
    $map = @{}
    Get-ChildItem -LiteralPath $root -Recurse -Force -File | ForEach-Object {
        $rel = $_.FullName.Substring($root.Length).TrimStart('\').Replace('\', '/')
        $map[$rel.ToLowerInvariant()] = (Get-Sha $_.FullName)
    }
    return $map
}
function Test-SameTree($a, $b) {
    if ($a.Count -ne $b.Count) { return $false }
    foreach ($k in $a.Keys) { if (-not $b.ContainsKey($k) -or $b[$k] -ne $a[$k]) { return $false } }
    return $true
}
function Write-File([string]$path, [string]$text) {
    $dir = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($false)))
}
function Invoke-Tool([string]$tool, [string[]]$toolArgs) {
    $out = & powershell -NoProfile -ExecutionPolicy RemoteSigned -File $tool @toolArgs 2>&1 | ForEach-Object { [string]$_ }
    return [pscustomobject]@{ Code = $LASTEXITCODE; Text = ($out -join "`n") }
}
function Invoke-Git([string]$dir, [string[]]$gitArgs) { & git -C $dir @gitArgs 2>&1 | Out-Null; if ($LASTEXITCODE -ne 0) { throw ('git ' + ($gitArgs -join ' ')) } }

# Parte 1 su una copia dello strumento (originale o mutante); restituisce il numero di controlli falliti.
function Invoke-Suite([string]$tool, [bool]$verbose) {
    $saved = $script:failures; $script:failures = New-Object System.Collections.Generic.List[string]
    if (-not $verbose) { function Check([bool]$ok, [string]$name) { if (-not $ok) { $script:failures.Add($name) } } }
    $root = Join-Path ([IO.Path]::GetTempPath()) ('ks-labsync-test-' + [Guid]::NewGuid().ToString('N').Substring(0, 12))
    $repo = Join-Path $root 'repo'; $site = Join-Path $root 'site'; $bak = Join-Path $root 'bak'; $outside = Join-Path $root 'outside'
    try {
        New-Item -ItemType Directory -Path $repo, $site, $bak, $outside -Force | Out-Null
        # Repository finto
        Write-File "$repo\Default.aspx" 'page v2'
        Write-File "$repo\App_Code\A.vb" 'class A v2'
        Write-File "$repo\App_Code\New.vb" 'class New'
        Write-File "$repo\Public\jl\f.aspx" 'page in jl'
        Write-File "$repo\sub\web.config" 'repo sub config'
        Write-File "$repo\web.config.example" 'example'
        Write-File "$repo\App_Data\log.txt" 'repo log'
        Write-File "$repo\docs\x.md" 'doc'
        Write-File "$repo\Tools\t.ps1" 'tool'
        Write-File "$repo\Public\Export\feed.csv" 'old feed'
        Write-File "$repo\README.md" 'readme'
        Write-File "$repo\Bin\same.dll" 'dll'
        Invoke-Git $repo @('init', '-q'); Invoke-Git $repo @('config', 'user.email', 'test@example.invalid'); Invoke-Git $repo @('config', 'user.name', 'test')
        Invoke-Git $repo @('config', 'core.autocrlf', 'false'); Invoke-Git $repo @('add', '-A'); Invoke-Git $repo @('commit', '-q', '-m', 'base')
        # Sito finto
        Write-File "$site\.keepstore-lab-sync-test" 'marker'
        Write-File "$site\Default.aspx" 'page v1'
        Write-File "$site\App_Code\A.vb" 'class A v1'
        Write-File "$site\App_Code\Old.vb" 'class Old'
        Write-File "$site\old.ashx" 'handler'
        Write-File "$site\Public\img\p.png" 'image'
        Write-File "$site\Public\keepstore\old.js" 'old js'
        Write-File "$site\Bin\same.dll" 'dll'
        Write-File "$site\Bin\labonly.dll" 'lab dll'
        Write-File "$site\App_Data\data.txt" 'lab data'
        Write-File "$site\web.config" 'lab config'
        Write-File "$site\sub\web.config" 'lab sub config'
        $base = @('-SiteRoot', $site, '-RepoRoot', $repo, '-BackupRoot', $bak, '-TestSite')
        $initial = Get-TreeSnapshot $site

        # 1. piano: elenca e non scrive
        $r = Invoke-Tool $tool $base
        Check ($r.Code -eq 0) 'piano: uscita 0'
        Check ($r.Text -match 'LAB_SYNC_PLAN diff=2 missing=2 labonly=2') 'piano: conti 2/2/2'
        Check ($r.Text -match '(?m)^DIFF Default\.aspx$' -and $r.Text -match '(?m)^DIFF App_Code/A\.vb$') 'piano: diversi'
        Check ($r.Text -match '(?m)^MISS App_Code/New\.vb$' -and $r.Text -match '(?m)^MISS Public/jl/f\.aspx$') 'piano: mancanti'
        Check ($r.Text -match '(?m)^LABONLY App_Code/Old\.vb$' -and $r.Text -match '(?m)^LABONLY old\.ashx$') 'piano: solo-LAB di codice'
        Check (-not ($r.Text -match '(?i)web\.config|App_Data|docs/|Tools/|README|Export|p\.png|old\.js|labonly\.dll')) 'piano: esclusi mai elencati'
        Check (Test-SameTree $initial (Get-TreeSnapshot $site)) 'piano: sito invariato'

        # 2. destinazione non ammessa
        $r = Invoke-Tool $tool @('-SiteRoot', $outside, '-RepoRoot', $repo, '-BackupRoot', $bak, '-TestSite', '-Apply')
        Check ($r.Code -ne 0 -and $r.Text -match 'LAB_SYNC_STOP TARGET_NOT_LAB') 'rifiuto: sito di prova senza marcatore'
        $r = Invoke-Tool $tool @('-SiteRoot', $site, '-RepoRoot', $repo, '-BackupRoot', $bak, '-Apply')
        Check ($r.Code -ne 0 -and $r.Text -match 'LAB_SYNC_STOP TARGET_NOT_LAB') 'rifiuto: percorso diverso dal LAB senza -TestSite'
        Check (Test-SameTree $initial (Get-TreeSnapshot $site)) 'rifiuto destinazione: sito invariato'

        # 3. copia di lavoro sporca
        Write-File "$repo\Default.aspx" 'page dirty'
        $r = Invoke-Tool $tool ($base + '-Apply')
        Check ($r.Code -ne 0 -and $r.Text -match 'LAB_SYNC_STOP SOURCE_DIRTY') 'rifiuto: copia di lavoro diversa da HEAD'
        Write-File "$repo\Default.aspx" 'page v2'
        Check (Test-SameTree $initial (Get-TreeSnapshot $site)) 'rifiuto sorgente: sito invariato'

        # 4. lucchetto
        Write-File "$bak\KeepStoreLabSiteSync.lock" 'busy'
        $r = Invoke-Tool $tool ($base + '-Apply')
        Check ($r.Code -ne 0 -and $r.Text -match 'LAB_SYNC_STOP LOCKED') 'rifiuto: lucchetto presente'
        Remove-Item -LiteralPath "$bak\KeepStoreLabSiteSync.lock" -Force
        Check (Test-SameTree $initial (Get-TreeSnapshot $site)) 'rifiuto lucchetto: sito invariato'

        # 5. collegamento nel percorso da scrivere
        & cmd.exe /c mklink /J ("$site\Public\jl") $outside | Out-Null
        $r = Invoke-Tool $tool ($base + '-Apply')
        Check ($r.Code -ne 0 -and $r.Text -match 'LAB_SYNC_STOP TARGET_REPARSE') 'rifiuto: cartella collegata'
        Check (@(Get-ChildItem -LiteralPath $outside -Force).Count -eq 0) 'rifiuto collegamento: niente scritto fuori'
        [IO.Directory]::Delete("$site\Public\jl")
        Check (Test-SameTree $initial (Get-TreeSnapshot $site)) 'rifiuto collegamento: sito invariato'

        # 6. -Apply interrotto dopo una scrittura, poi -Restore
        $r = Invoke-Tool $tool ($base + @('-Apply', '-FailAfterWrites', '1'))
        Check ($r.Code -ne 0) 'interrotto: uscita diversa da 0'
        Check (-not (Test-Path -LiteralPath "$site\App_Offline.htm")) 'interrotto: App_Offline.htm tolto'
        Check (-not (Test-Path -LiteralPath "$bak\KeepStoreLabSiteSync.lock")) 'interrotto: lucchetto tolto'
        $b1 = @(Get-ChildItem -LiteralPath $bak -Directory | Where-Object { $_.Name -like 'KeepStoreLabSiteBackup-*' })
        Check ($b1.Count -eq 1 -and (Test-Path -LiteralPath (Join-Path $b1[0].FullName 'manifest.json'))) 'interrotto: manifest scritto prima'
        if ($b1.Count -eq 1) {
            $r = Invoke-Tool $tool ($base + @('-Restore', $b1[0].FullName))
            Check ($r.Code -eq 0 -and $r.Text -match 'LAB_SYNC_RESTORED') 'interrotto: ripristino riuscito'
            Check (Test-SameTree $initial (Get-TreeSnapshot $site)) 'interrotto: sito identico all inizio'
            Remove-Item -LiteralPath $b1[0].FullName -Recurse -Force
        }

        # 7. -Apply completo
        $r = Invoke-Tool $tool ($base + '-Apply')
        Check ($r.Code -eq 0 -and $r.Text -match 'LAB_SYNC_APPLIED') 'apply: uscita 0'
        Check ((Get-Sha "$site\Default.aspx") -eq (Get-Sha "$repo\Default.aspx") -and (Get-Sha "$site\App_Code\A.vb") -eq (Get-Sha "$repo\App_Code\A.vb")) 'apply: diversi copiati'
        Check ((Get-Sha "$site\App_Code\New.vb") -eq (Get-Sha "$repo\App_Code\New.vb") -and (Get-Sha "$site\Public\jl\f.aspx") -eq (Get-Sha "$repo\Public\jl\f.aspx")) 'apply: mancanti creati'
        Check (-not (Test-Path -LiteralPath "$site\App_Code\Old.vb") -and -not (Test-Path -LiteralPath "$site\old.ashx")) 'apply: solo-LAB di codice in quarantena'
        $keep = @('web.config', 'sub/web.config', 'app_data/data.txt', 'bin/labonly.dll', 'public/img/p.png', 'public/keepstore/old.js', '.keepstore-lab-sync-test')
        $now = Get-TreeSnapshot $site
        Check (@($keep | Where-Object { $now[$_] -ne $initial[$_] }).Count -eq 0) 'apply: web.config, App_Data, Bin solo-LAB, immagini, JS intatti'
        Check (-not $now.ContainsKey('app_data/log.txt') -and -not $now.ContainsKey('docs/x.md') -and -not $now.ContainsKey('tools/t.ps1') -and -not $now.ContainsKey('readme.md') -and -not $now.ContainsKey('public/export/feed.csv') -and -not $now.ContainsKey('web.config.example')) 'apply: esclusi non copiati'
        Check (-not (Test-Path -LiteralPath "$site\App_Offline.htm") -and -not (Test-Path -LiteralPath "$bak\KeepStoreLabSiteSync.lock")) 'apply: App_Offline.htm e lucchetto tolti'
        $b2 = @(Get-ChildItem -LiteralPath $bak -Directory | Where-Object { $_.Name -like 'KeepStoreLabSiteBackup-*' })
        $manifest = $null
        if ($b2.Count -eq 1) { $manifest = Get-Content -LiteralPath (Join-Path $b2[0].FullName 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json }
        $head = (& git -C $repo rev-parse HEAD).Trim()
        Check ($null -ne $manifest -and $manifest.sourceSha -eq $head -and @($manifest.entries).Count -eq 6) 'apply: manifest con SHA completo e 6 voci'
        Check ($null -ne $manifest -and (Test-Path -LiteralPath (Join-Path $b2[0].FullName 'files\App_Code\Old.vb'))) 'apply: copia di sicurezza del file in quarantena'
        $r = Invoke-Tool $tool $base
        Check ($r.Text -match 'LAB_SYNC_PLAN diff=0 missing=0 labonly=0') 'apply: piano a zero dopo'

        # 8. ripristino rifiutato se un file e cambiato dopo
        if ($b2.Count -eq 1) {
            Write-File "$site\Default.aspx" 'changed later'
            $before = Get-TreeSnapshot $site
            $r = Invoke-Tool $tool ($base + @('-Restore', $b2[0].FullName))
            Check ($r.Code -ne 0 -and $r.Text -match 'LAB_SYNC_STOP RESTORE_CHANGED') 'restore: rifiuto con file cambiato'
            Check (Test-SameTree $before (Get-TreeSnapshot $site)) 'restore rifiutato: niente toccato'
            Copy-Item -LiteralPath "$repo\Default.aspx" -Destination "$site\Default.aspx" -Force
            # 9. manifest con percorso fuori dal sito
            $evil = Join-Path $root 'evil'
            Copy-Item -LiteralPath $b2[0].FullName -Destination $evil -Recurse
            $mj = Get-Content -LiteralPath (Join-Path $evil 'manifest.json') -Raw -Encoding UTF8
            $mj = $mj.Replace('"App_Code/New.vb"', '"../outside/New.vb"')
            [IO.File]::WriteAllText((Join-Path $evil 'manifest.json'), $mj, (New-Object Text.UTF8Encoding($false)))
            $r = Invoke-Tool $tool ($base + @('-Restore', $evil))
            Check ($r.Code -ne 0 -and $r.Text -match 'LAB_SYNC_STOP MANIFEST_BAD') 'restore: rifiuto percorso fuori sito'
            # 10. ripristino completo
            $r = Invoke-Tool $tool ($base + @('-Restore', $b2[0].FullName))
            Check ($r.Code -eq 0 -and $r.Text -match 'LAB_SYNC_RESTORED') 'restore: uscita 0'
            Check (Test-SameTree $initial (Get-TreeSnapshot $site)) 'restore: sito identico all inizio, byte per byte'
            Check (-not (Test-Path -LiteralPath "$site\App_Offline.htm")) 'restore: App_Offline.htm tolto'
        }
    } catch {
        $script:failures.Add('eccezione: ' + $_.Exception.Message)
    } finally {
        if (Test-Path -LiteralPath "$site\Public\jl") { $it = Get-Item -LiteralPath "$site\Public\jl" -Force; if ($it.Attributes -band [IO.FileAttributes]::ReparsePoint) { [IO.Directory]::Delete($it.FullName) } }
        Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    }
    $n = $script:failures.Count
    if (-not $verbose) { $script:failures = $saved } else { $saved.AddRange($script:failures); $script:failures = $saved }
    return $n
}

Write-Host 'Parte 1: sito finto'
$n = Invoke-Suite $toolPath $true
if ($n -gt 0) { Write-Host ('LAB_SITE_SYNC_TEST FAIL (' + $n + ' controlli)'); exit 1 }

if (-not $SkipMutants) {
    Write-Host 'Mutanti'
    $src = [IO.File]::ReadAllText($toolPath)
    $mutants = [ordered]@{
        'M01 guardia della destinazione tolta' = @('if (-not (Test-SiteAllowed $SiteRoot $TestSite))', 'if ($false)')
        'M02 esclusione di web.config tolta' = @("if (`$leaf.StartsWith('web.config')) { return `$false }", "if (`$false) { return `$false }")
        'M03 App_Data incluso' = @("'app_data/', ", '')
        'M04 copia di sicurezza saltata' = @('[IO.File]::Copy($cur, $bakFile, $true)', '$null = $bakFile')
        'M05 ripristino senza cancellare i creati' = @('[IO.File]::Delete($cur)  # RESTORE-DELETE', '$null = $cur')
        'M06 quarantena tolta' = @('$labOnly = @(Get-LabOnlyCode $SiteRoot $tracked)', '$labOnly = @()')
        'M07 piano senza diversi' = @('if ($repoHash -ne $siteHash) { $diff.Add($rel) }', 'if ($false) { $diff.Add($rel) }')
        'M08 controllo dello stato nel ripristino tolto' = @("if (-not `$stateOk) { Stop-Sync 'RESTORE_CHANGED'", "if (`$false) { Stop-Sync 'RESTORE_CHANGED'")
        'M09 controllo dei collegamenti tolto' = @('if (Test-ReparseOnPath $SiteRoot $dirs)', 'if ($false)')
        'M10 App_Offline non tolto' = @('Remove-AppOffline $SiteRoot  # FINALLY', '$null = 0')
        'M11 percorso del manifest non validato' = @("if (-not (Test-SafeRelative `$SiteRoot `$e.path)) { Stop-Sync 'MANIFEST_BAD'", "if (`$false) { Stop-Sync 'MANIFEST_BAD'")
        'M12 copia di lavoro non controllata' = @("if (`$dirty.Count -gt 0) { Stop-Sync 'SOURCE_DIRTY'", "if (`$false) { Stop-Sync 'SOURCE_DIRTY'")
    }
    $mdir = Join-Path ([IO.Path]::GetTempPath()) ('ks-labsync-mut-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $mdir | Out-Null
    try {
        foreach ($k in $mutants.Keys) {
            $pair = $mutants[$k]
            if (-not $src.Contains($pair[0])) { Check $false ($k + ': ancora non trovata nello strumento'); continue }
            $mp = Join-Path $mdir 'Sync-KeepStoreLabSite.ps1'
            [IO.File]::WriteAllText($mp, $src.Replace($pair[0], $pair[1]), (New-Object Text.UTF8Encoding($false)))
            $m = Invoke-Suite $mp $false
            Check ($m -gt 0) ($k + ' respinto (' + $m + ' controlli rossi)')
        }
    } finally { Remove-Item -LiteralPath $mdir -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($Lab) {
    Write-Host 'Parte 2: sito LAB vero (sola lettura)'
    $r = Invoke-Tool $toolPath @()
    Check ($r.Code -eq 0 -and $r.Text -match 'LAB_SYNC_PLAN diff=0 missing=0 labonly=0') 'LAB: piano a zero'
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-labsync-http-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    function Get-Page([string]$path, [int]$wait) {
        $hdr = Join-Path $tmp 'h.txt'; $body = Join-Path $tmp 'b.html'
        $code = (& curl.exe --noproxy '*' -s -k --max-time $wait --resolve 'www.taikun.it:18843:127.0.0.1' -D $hdr -o $body -w '%{http_code}' ('https://www.taikun.it:18843/' + $path)) -join ''
        $h = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
        $b = if (Test-Path -LiteralPath $body) { [IO.File]::ReadAllText($body) } else { '' }
        $loc = ''; $m = [regex]::Match($h, '(?im)^Location:\s*(\S+)'); if ($m.Success) { $loc = $m.Groups[1].Value }
        $csp = [regex]::Match($h, '(?im)^Content-Security-Policy:\s*(.+)$').Groups[1].Value
        $err = ($b -match 'Compilation Error|Server Error in|Errore di compilazione|Errore server') -or ($loc -match 'InternalError')
        return [pscustomobject]@{ Code = $code; Location = $loc; Error = $err; Csp = $csp }
    }
    try {
        $warm = Get-Page '' 600
        Check ($warm.Code -eq '200' -and -not $warm.Error) 'LAB: HOME 200 (riscaldamento)'
        Check ($warm.Csp -match 'default-src') 'LAB: CSP presente'
        foreach ($p in @('articoli.aspx?st=11', 'articolo.aspx?id=20799', 'carrello.aspx', 'login.aspx', 'registrazione.aspx')) {
            $g = Get-Page $p 300
            Check ($g.Code -eq '200' -and -not $g.Error -and $g.Location -eq '') ('LAB: ' + $p + ' 200 senza errore (' + $g.Code + ' ' + $g.Location + ')')
        }
        $g = Get-Page 'consent.aspx' 300
        Check (($g.Code -eq '200' -or $g.Code -eq '404') -and -not $g.Error -and $g.Location -notmatch 'FileNotFound') ('LAB: consent.aspx 200 o 404 (' + $g.Code + ' ' + $g.Location + ')')
        foreach ($p in @('rettificaMagazzino.aspx', 'search-suggest.ashx', 'test.aspx')) {
            $g = Get-Page $p 300
            Check (($g.Code -eq '404') -or ($g.Code -eq '302' -and $g.Location -match 'FileNotFound')) ('LAB: ' + $p + ' non piu servita (' + $g.Code + ' ' + $g.Location + ')')
        }
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($failures.Count -gt 0) { Write-Host ('LAB_SITE_SYNC_TEST FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'LAB_SITE_SYNC_TEST ALL PASS'
exit 0
