# LAB-TESTS-RESTORE-1A - prova di Tools/KeepStoreLabSiteGuard.ps1 e del suo uso.
# Parte 1 (sempre): repository e sito FINTI sotto la temp di sistema: deriva vuota solo se differisce un file proprio del test;
# deriva per file diverso, mancante, codice solo-LAB, nuovo non tracciato, tracciato cancellato, piano fallito; lucchetto
# (secondo processo LAB_BUSY, Sync -Apply LOCKED, lucchetto libero dopo l'uscita). Poi i controlli di sorgente sui quattro
# test, sul runner e su Sync; poi i mutanti (guardia, Sync, posizione della guardia), ognuno deve far fallire un controllo.
# Parte 2 (-Lab): sito LAB vero, senza scriverci: con un file non tracciato nella copia di lavoro Test-PdpOfferBox deve fermarsi
# con LAB_NOT_ALIGNED e i file del sito restano byte per byte com'erano. Da lanciare con il LAB allineato.
# Parte 3 (-Lab, LAB-WRITERS-LOCK-1A): col lucchetto preso vetrina e feed escono con LAB_BUSY senza cambiare nulla; cartella dei feed
# gia presente: il feed la lascia (e un mutante col controllo dentro il try la perde). Solo ASCII.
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
# LAB-WRITERS-LOCK-1A: vetrina e feed scrivono sul LAB solo dopo il lucchetto comune (il feed anche dopo il mutex storico),
# fotografano solo dopo averlo preso, rifiutano prima del try che ripristina e rimettono soltanto cio che hanno creato.
function Get-CodeOnly([string]$text) { return (@($text -split "`r?`n" | Where-Object { -not $_.TrimStart().StartsWith('#') }) -join "`n") }
function Test-VetrinaWriter([string]$text) {
    $c = Get-CodeOnly $text
    $load = $c.IndexOf(". (Join-Path `$PSScriptRoot 'KeepStoreLabSiteGuard.ps1')")
    $call = $c.IndexOf('if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { Close-LabSite; exit 1 }')
    $snap = $c.IndexOf('$original = @{}')
    $try = [regex]::Match($c, '(?m)^try \{')
    $sql = $c.IndexOf('Invoke-Sql ')
    if ($load -lt 0 -or $call -lt 0 -or $snap -lt 0 -or -not $try.Success -or $sql -lt 0) { return 'guardia, fotografia o try non trovati' }
    if (-not ($load -lt $call -and $call -lt $snap -and $call -lt $try.Index -and $call -lt $sql)) { return 'guardia dopo una fotografia o una scrittura' }
    return ''
}
function Test-FeedWriter([string]$text) {
    $c = Get-CodeOnly $text
    $unit = $c.IndexOf('if ($OnlyUnit -or $SkipSite) {')
    $load = $c.IndexOf(". (Join-Path `$PSScriptRoot 'KeepStoreLabSiteGuard.ps1')")
    $mutex = $c.IndexOf('$siteHeld = $siteMutex.WaitOne(')
    $lock = $c.IndexOf('if (-not (Lock-LabSiteTests)) {')
    $enter = $c.IndexOf('elseif (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) {')
    $uuid = $c.IndexOf("NOT_THE_LAB")
    $snap = $c.IndexOf('foreach ($rel in $siteFiles) { $p = Join-Path $SitePath $rel; $orig[$rel] =')
    $clean = if ($enter -ge 0) { $c.IndexOf('if ($Cleanup) {', $enter) } else { -1 }
    $write = [regex]::Match($c, '(?m)Invoke-Sql [^\n]*-Write')
    foreach ($v in @($unit, $load, $mutex, $lock, $enter, $uuid, $snap, $clean)) { if ($v -lt 0) { return 'un punto della sequenza non trovato' } }
    if (-not ($unit -lt $load -and $load -lt $mutex -and $mutex -lt $lock -and $lock -lt $enter -and $enter -lt $uuid -and $uuid -lt $snap -and $snap -lt $clean)) { return 'ordine mutex, lucchetto, guardia, identita, fotografia' }
    if (-not $write.Success -or $write.Index -lt $snap) { return 'una scrittura SQL prima della fotografia' }
    $try = [regex]::Match($c, '(?m)^try \{\s*$')
    $folder = $c.IndexOf("if (Test-Path -LiteralPath `$folder) { Stop-Feed 'FEED_FOLDER_ALREADY_ON_SITE' }")
    $dirty = $c.IndexOf("Stop-Feed 'LAB_NOT_CLEAN")
    if (-not $try.Success -or $folder -lt 0 -or $dirty -lt 0 -or $folder -gt $try.Index -or $dirty -gt $try.Index -or $folder -lt $snap) { return 'rifiuti non tutti prima del try' }
    $candLine = [regex]::Match($c, '(?m)^\s*\$cand = @\(Get-Rows [^\n]*').Value
    if ($candLine.Contains('COALESCE(a.NoPromo') -or -not $candLine.Contains('AND a.NoPromo=0 AND')) { return 'candidati non limitati a NoPromo=0' }
    if ($c.Contains('9990114')) { return 'articolo NoPromo letto da un id di offerta' }
    $nps = $c.IndexOf('CREATE TABLE ks_feedengine_nopromo AS SELECT id, NoPromo FROM articoli')
    $npu = $c.IndexOf('UPDATE articoli SET NoPromo=1')
    if ($nps -lt 0 -or $npu -lt 0 -or $nps -gt $npu) { return 'NoPromo cambiato senza fotografia' }
    if (-not $c.Contains('UPDATE articoli a JOIN ks_feedengine_nopromo s ON s.id=a.id SET a.NoPromo=s.NoPromo')) { return 'NoPromo non rimesso dalla fotografia' }
    if ($c.Contains('DROP TABLE IF EXISTS ks_feedengine_trick')) { return 'fotografia dei testi cancellata prima di usarla' }
    $fx = $c.IndexOf('$fixtures = $true'); $batch = $c.IndexOf('$r = Invoke-Sql $offSql.ToString() -Write')
    if ($fx -lt 0 -or $batch -lt 0 -or $fx -gt $batch) { return 'fixtures segnate solo dopo il lotto' }
    $mk = $c.IndexOf('CREATE TABLE ks_feedengine_mig'); $fw = $c.IndexOf("(`$prefixMig + 'forward.sql')", $snap)
    if ($mk -lt 0 -or $fw -lt 0 -or $mk -gt $fw) { return 'marcatore della migrazione non creato prima del forward' }
    if (-not $c.Contains('EXPORT_FEED_ENGINE CLEANUP FAIL')) { return 'recupero che esce 0 anche se fallisce' }
    return ''
}
$vt = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Test-VetrinaInternaScreen.ps1'))
$ft = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Test-ExportFeedEngine.ps1'))
$vr = Test-VetrinaWriter $vt; Check ($vr -eq '') ('Test-VetrinaInternaScreen: lucchetto e allineamento prima di fotografie e scritture ' + $vr)
$fr = Test-FeedWriter $ft; Check ($fr -eq '') ('Test-ExportFeedEngine: mutex, lucchetto, rifiuti e ripristini di proprieta ' + $fr)
# LAB-WRITERS-REST-1A e LAB-PROVA-READERS-1A: i test che usano l'account di prova PROVA (lo cambiano, cambiano le tabelle di accesso
# o entrano come PROVA, anche dal browser) prendono il lucchetto comune prima di ogni chiamata al LAB, di ogni uso del browser e di ogni
# lettura o scrittura dei file del sito. La guardia sta al primo livello dello script o del ramo LAB (-not $SkipLab, $Lab, ramo else del
# controllo di disponibilita del LAB), mai in funzioni, cicli, try o altre condizioni. Controllo sull'albero del codice (i commenti non
# contano). Args = argomenti della parte 4 (-Lab); Own = variabile attesa di -OwnFiles ('' = nessuna).
$accountWriters = [ordered]@{
    'Test-AuthAttemptLimit.ps1' = @{ Args = @(); Own = '' }
    'Test-AuthAttemptLimitPages.ps1' = @{ Args = @(); Own = '' }
    'Test-AuthEmailUnique.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
    'Test-CartMethodNames.ps1' = @{ Args = @('-Lab'); Own = '' }
    'Test-CartShippingNumericRead.ps1' = @{ Args = @('-SkipMutants'); Own = 'labOwnFiles' }
    'Test-CatalogDealProgress.ps1' = @{ Args = @('-SkipMutants', '-SkipBrowser'); Own = '' }
    'Test-CatalogDownloadFileName.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-CatalogDownloadPdf.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-CatalogDownloadXls.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-CookieValidationSite.ps1' = @{ Args = @(); Own = 'files' }
    'Test-CredentialsOldPassword.ps1' = @{ Args = @('-SkipMutants'); Own = '' }
    'Test-EmailChangePassword.ps1' = @{ Args = @('-SkipMutants'); Own = '' }
    'Test-EmailChangeRevokesResetCodes.ps1' = @{ Args = @('-SkipMutants'); Own = '' }
    'Test-HomeDealProgress.ps1' = @{ Args = @('-SkipMutants', '-SkipBrowser'); Own = '' }
    'Test-LoginSessionRenew.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-LogoutPostOnly.ps1' = @{ Args = @(); Own = 'files' }
    'Test-NewsletterRegistration.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
    'Test-PasswordChangeRevokesResetCodes.ps1' = @{ Args = @('-SkipMutants'); Own = 'labOwnFiles' }
    'Test-PrivatePagesNoStore.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-ResetIssueLock.ps1' = @{ Args = @(); Own = '' }
    'Test-SessionTimeoutPages.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-StaySignedIn.ps1' = @{ Args = @(); Own = '' }
    'Test-StaySignedInPages.ps1' = @{ Args = @('-SkipMutants'); Own = '' }
    'Test-WishlistFormState.ps1' = @{ Args = @('-Lab'); Own = '' }
    'Test-WishlistGroupBy.ps1' = @{ Args = @('-SkipMutants'); Own = 'labOwnFiles' }
    'Test-WishlistMobileCards.ps1' = @{ Args = @('-Lab'); Own = '' }
    'Test-WishlistMultiAddButton.ps1' = @{ Args = @('-Lab'); Own = '' }
    'Test-WishlistPriceDisplay.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-WishlistQtyEnter.ps1' = @{ Args = @('-Lab'); Own = '' }
}
# LAB-SITE-WRITERS-1A: i test che riscrivono file del sito LAB (pagine, CSS, web.config) senza usare l'account di prova seguono lo stesso
# contratto (lucchetto comune prima di ogni accesso al LAB, file propri dichiarati, -SiteRoot $SitePath). I test dei feed tengono il mutex
# Global\KeepStoreLabSite18843 (si aspettano fra loro) e lo prendono prima della guardia. Test-ExportFeedExamples.Site.ps1 non e un test
# autonomo (lo include Test-ExportFeedExamples dopo la guardia): controllo testuale a parte.
$siteWriters = [ordered]@{
    'Test-BancaSellaPayNowSite.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
    'Test-MissingParamPages.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
    'Test-CartQuantityComma.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
    'Test-CartRecentLayout.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-CartRecentPrice.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-CartShippingEstimate.ps1' = @{ Args = @(); Own = 'files' }
    'Test-CartShippingEstimateBar.ps1' = @{ Args = @(); Own = 'files' }
    'Test-ExportAmazonClosed.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-ExportFeedExamples.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
    'Test-ExportFeedRepair.ps1' = @{ Args = @('-SkipMutants'); Own = 'pages' }
    'Test-ExportSqlParams.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-MobileHeader.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-MobileMenu.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-AccessInviteSite.ps1' = @{ Args = @(); Own = 'siteFiles' }
    'Test-NewsletterConfirmation.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
    'Test-PaymentLogos.ps1' = @{ Args = @('-SkipMutants'); Own = 'labOwn' }
    'Test-PdpCollapsible.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-PdpNoPlaceholderClaims.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-PriceStatesSurfaces.ps1' = @{ Args = @('-SkipMutants'); Own = 'files' }
    'Test-ReviewModeration.ps1' = @{ Args = @('-Lab'); Own = 'siteFiles' }
    'Test-SalesMode.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
    'Test-StorefrontHeaderAnon.ps1' = @{ Args = @(); Own = 'files' }
    'Test-StorefrontPhoneMenu.ps1' = @{ Args = @(); Own = 'files' }
    'Test-TikTokPixel.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
    'Test-VetrinaInterna.ps1' = @{ Args = @('-SkipMutants'); Own = 'siteFiles' }
}
foreach ($k in $siteWriters.Keys) { $accountWriters[$k] = $siteWriters[$k] }
# Funzioni che toccano il LAB: SQL e HTTP dell'helper, tutto il driver del browser, la chiusura dei browser, lo strumento SQL.
$tkd = $null; $erd = $null
$driverAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1'), [ref]$tkd, [ref]$erd)
$labBase = @('Invoke-Sql', 'Invoke-Http', 'Invoke-Login', 'Get-Scalar', 'Send-AccountEdit', 'Invoke-Lab', 'curl', 'curl.exe', 'Invoke-WebRequest',
    'Invoke-RestMethod', 'Stop-Process', 'Get-CimInstance',
    'Enter-NewsletterLab', 'Exit-NewsletterLab', 'Get-NlObjects', 'Get-NlPrint', 'Get-NlTableBirth', 'Invoke-NlWrite', 'Remove-NlSynthetic', 'Restore-NlSnapshot', 'Test-NlTable') + @($driverAst.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$siteIo = '\[IO\.File\]::(ReadAllBytes|ReadAllText|WriteAllBytes|WriteAllText|Copy|Delete|Move)\b|\b(Copy-Item|Remove-Item|Move-Item|Set-Content|Get-Content)\b'
function Test-InFunctionOrTry($node, [bool]$alsoTry) {
    for ($p = $node.Parent; $null -ne $p; $p = $p.Parent) {
        if ($p -is [Management.Automation.Language.FunctionDefinitionAst]) { return $true }
        if ($alsoTry -and $p -is [Management.Automation.Language.TryStatementAst]) { return $true }
    }
    return $false
}
function Find-AccountGuard($ast) {
    return @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.IfStatementAst] -and
        $n.Clauses[0].Item1.Extent.Text -match '^-not \((Enter-LabSiteTest\b[^()]*|Lock-LabSiteTests)\)$' -and $n.Clauses[0].Item2.Extent.Text -match '\bexit 1\b' }, $true))
}
# Antenati ammessi della guardia: blocchi e if del ramo LAB; qualunque altra cosa (funzione, ciclo, try, if diverso) e un errore.
function Get-GuardPlaceFault($g) {
    $child = $g
    for ($p = $g.Parent; $null -ne $p; $p = $p.Parent) {
        if ($p -is [Management.Automation.Language.IfStatementAst]) {
            $ok = $false
            foreach ($cl in $p.Clauses) { if ([object]::ReferenceEquals($cl.Item2, $child)) { $ok = ($cl.Item1.Extent.Text -match '^(-not \$SkipLab|\$Lab)$') } }
            if ([object]::ReferenceEquals($p.ElseClause, $child)) { $ok = $p.Clauses[0].Item1.Extent.Text.Contains('lab-13317-claude.clixml') }
            if (-not $ok) { return 'guardia dentro una condizione non ammessa' }
        } elseif (-not ($p -is [Management.Automation.Language.StatementBlockAst] -or $p -is [Management.Automation.Language.NamedBlockAst] -or $p -is [Management.Automation.Language.ScriptBlockAst])) {
            return ('guardia dentro ' + $p.GetType().Name)
        }
        $child = $p
    }
    return ''
}
function Get-AccountGuardFault([string]$text, [string]$own) {
    $tk = $null; $er = $null
    $ast = [Management.Automation.Language.Parser]::ParseInput($text, [ref]$tk, [ref]$er)
    if ($er.Count -gt 0) { return 'sintassi' }
    $guards = Find-AccountGuard $ast
    if ($guards.Count -ne 1) { return ('guardia trovata ' + $guards.Count + ' volte') }
    $g = $guards[0]; $at = $g.Extent.StartOffset
    $place = Get-GuardPlaceFault $g
    if ($place -ne '') { return $place }
    $loads = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.InvocationOperator -eq 'Dot' -and $n.Extent.Text.Contains('KeepStoreLabSiteGuard.ps1') }, $true))
    if (@($loads | Where-Object { $_.Extent.EndOffset -lt $at -and -not (Test-InFunctionOrTry $_ $false) }).Count -eq 0) { return 'guardia non caricata prima' }
    # File propri: la variabile attesa, assegnata al primo livello prima della guardia; nessuna se il test non riscrive il sito.
    $ownArg = [regex]::Match($g.Clauses[0].Item1.Extent.Text, '-OwnFiles \$(\w+)')
    if ($own -eq '') { if ($ownArg.Success) { return 'file propri inattesi' } }
    else {
        if (-not $ownArg.Success -or $ownArg.Groups[1].Value -ne $own) { return ('file propri: serve -OwnFiles $' + $own) }
        $asg = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] }, $true) | Where-Object { $_.Left.Extent.Text -eq ('$' + $own) -and $_.Extent.EndOffset -lt $at -and -not (Test-InFunctionOrTry $_ $false) })
        if ($asg.Count -eq 0) { return ('file propri: $' + $own + ' non assegnata prima') }
        # LAB-SITE-WRITERS-1A: il sito confrontato e quello che il test riscrive.
        if ($g.Clauses[0].Item1.Extent.Text -notmatch '-SiteRoot \$SitePath\)?$') { return 'sito della guardia: serve -SiteRoot $SitePath' }
    }
    # Comandi che toccano il LAB, piu ogni funzione del file che li chiama o che legge o scrive file del sito.
    $lab = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($n in $script:labBase) { [void]$lab.Add($n) }
    $funcs = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] }, $true))
    do {
        $added = $false
        foreach ($f in $funcs) {
            if ($lab.Contains($f.Name)) { continue }
            $body = $f.Body.Extent.Text
            if ($body -match '(?i)\$site' -and $body -match $script:siteIo) { [void]$lab.Add($f.Name); $added = $true; continue }
            foreach ($c in @($f.Body.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true))) {
                if (Test-LabCommand $c $lab) { [void]$lab.Add($f.Name); $added = $true; break }
            }
        }
    } while ($added)
    # LAB-SITE-WRITERS-1A: variabili assegnate da un'espressione con $SitePath prima della guardia (per esempio $dst = Join-Path $SitePath ...)
    # contano come percorsi del sito. $siteHeld e $siteMutex (mutex dei feed) non sono percorsi.
    $alias = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] }, $true) | Where-Object {
        $_.Extent.EndOffset -lt $at -and -not (Test-InFunctionOrTry $_ $false) -and $_.Left -is [Management.Automation.Language.VariableExpressionAst] -and
        $_.Right.Extent.Text -match '(?i)\$SitePath\b' } | ForEach-Object { [regex]::Escape($_.Left.VariablePath.UserPath) })
    $sitePattern = '(?i)\$(site(?!Held\b|Mutex\b)\w*' + (@($alias | ForEach-Object { '|' + $_ + '\b' }) -join '') + ')'
    $io = @('ReadAllBytes', 'ReadAllText', 'WriteAllBytes', 'WriteAllText', 'Copy', 'Delete', 'Move')
    $ioCmd = @('Copy-Item', 'Remove-Item', 'Move-Item', 'Set-Content', 'Get-Content')
    foreach ($n in @($ast.FindAll({ param($x) ($x -is [Management.Automation.Language.CommandAst] -or $x -is [Management.Automation.Language.InvokeMemberExpressionAst]) }, $true))) {
        if ($n.Extent.StartOffset -ge $at -or (Test-InFunctionOrTry $n $false)) { continue }
        if ($n -is [Management.Automation.Language.CommandAst]) {
            if (Test-LabCommand $n $lab) { return ('chiamata al LAB prima della guardia: ' + $n.Extent.Text.Split("`n")[0].Trim()) }
            $isIo = ($ioCmd -contains $n.GetCommandName())
        } else { $isIo = ($io -contains $n.Member.Extent.Text) }
        if (-not $isIo) { continue }
        $top = $n
        while ($null -ne $top.Parent -and $top.Parent.Extent.EndOffset -le $at -and -not ($top.Parent -is [Management.Automation.Language.NamedBlockAst]) -and -not ($top.Parent -is [Management.Automation.Language.ScriptBlockAst])) { $top = $top.Parent }
        if ($top.Extent.Text -match $sitePattern) { return ('file del sito letto o scritto prima della guardia: ' + $top.Extent.Text.Split("`n")[0].Trim()) }
    }
    return ''
}
function Test-LabCommand($c, $lab) {
    $name = $c.GetCommandName()
    if ($name -and $lab.Contains($name)) { return $true }
    $first = $c.CommandElements[0]
    return ($c.InvocationOperator -ne 'Unknown' -and $first -is [Management.Automation.Language.VariableExpressionAst] -and $first.VariablePath.UserPath -eq 'labSql')
}
$writerText = @{}
foreach ($t in $accountWriters.Keys) {
    $writerText[$t] = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $t))
    $why = Get-AccountGuardFault $writerText[$t] $accountWriters[$t].Own
    Check ($why -eq '') ($t + ': lucchetto comune prima di ogni accesso al LAB ' + $why)
}
function Test-ExamplesHelper([string]$parent, [string]$helper) {
    $c = Get-CodeOnly $parent; $h = Get-CodeOnly $helper
    $g = $c.IndexOf('if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath))')
    $inc = $c.IndexOf("Tools\Test-ExportFeedExamples.Site.ps1')")
    if ($g -lt 0 -or $inc -lt 0 -or $inc -lt $g) { return 'Test-ExportFeedExamples.Site.ps1 incluso prima della guardia' }
    $pl = [regex]::Match($c, '(?m)^\$siteFiles = (@\([^\n]*\))'); $hl = [regex]::Match($h, '(?m)^\$siteFiles = (@\([^\n]*\))')
    if (-not $pl.Success -or -not $hl.Success -or $pl.Groups[1].Value.Trim() -ne $hl.Groups[1].Value.Trim()) { return 'file propri del padre diversi da quelli di Test-ExportFeedExamples.Site.ps1' }
    return ''
}
$exHelper = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Test-ExportFeedExamples.Site.ps1'))
$exWhy = Test-ExamplesHelper $writerText['Test-ExportFeedExamples.ps1'] $exHelper
Check ($exWhy -eq '') ('Test-ExportFeedExamples: .Site.ps1 incluso dopo la guardia, con gli stessi file propri ' + $exWhy)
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
    # LAB-WRITERS-LOCK-1A: mutanti sul testo dei due test che scrivono articoli.
    $vcall = 'if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { Close-LabSite; exit 1 }'
    if ($vt.Contains($vcall)) {
        Check ((Test-VetrinaWriter $vt.Replace($vcall, ('# ' + $vcall))) -ne '') 'W1 vetrina: guardia scritta solo in un commento respinta'
        $vin = [regex]::Replace($vt.Replace($vcall, ''), '(?m)^try \{', ('try {' + "`r`n    " + $vcall), 1)
        Check ((Test-VetrinaWriter $vin) -ne '') 'W2 vetrina: guardia dentro il try respinta'
    } else { Check $false 'W1/W2 vetrina: chiamata della guardia non trovata' }
    $fm = [ordered]@{
        'W3 feed: guardia tolta' = @('elseif (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) {', 'elseif ($false) {')
        'W4 feed: -Cleanup senza lucchetto' = @('if (-not (Lock-LabSiteTests)) {', 'if ($false) {')
        'W5 feed: candidati con COALESCE' = @('AND a.NoPromo=0 AND', 'AND COALESCE(a.NoPromo,0)=0 AND')
        'W6 feed: NoPromo dall''offerta 9990114' = @('UPDATE articoli a JOIN ks_feedengine_nopromo s ON s.id=a.id SET a.NoPromo=s.NoPromo', "UPDATE articoli SET NoPromo=0 WHERE id=(SELECT ArticoliId FROM offertedettaglio WHERE id=9990114)")
        'W7 feed: fixtures segnate dopo il lotto' = @('$fixtures = $true', '$fixturesLater = $true')
        'W8 feed: cartella controllata dentro il try' = @("if (Test-Path -LiteralPath `$folder) { Stop-Feed 'FEED_FOLDER_ALREADY_ON_SITE' }", '')
        'W9 feed: recupero che esce 0' = @('EXPORT_FEED_ENGINE CLEANUP FAIL', 'EXPORT_FEED_ENGINE CLEANUP DONE')
        'W10 feed: marcatore dopo il forward' = @('CREATE TABLE ks_feedengine_mig', 'CREATE TABLE ks_feedengine_dopo')
    }
    $exParent = $writerText['Test-ExportFeedExamples.ps1']
    $exCall = 'if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath))'
    if ($exParent.Contains($exCall) -and $exParent.Contains("`$siteFiles = @('feed.aspx', ")) {
        Check ((Test-ExamplesHelper $exParent.Replace($exCall, (". (Join-Path `$root 'Tools\Test-ExportFeedExamples.Site.ps1')`r`n" + $exCall)) $exHelper) -ne '') 'E1 feed d''esempio: .Site.ps1 incluso prima della guardia respinto'
        Check ((Test-ExamplesHelper $exParent.Replace("`$siteFiles = @('feed.aspx', ", "`$siteFiles = @(") $exHelper) -ne '') 'E2 feed d''esempio: file propri diversi da .Site.ps1 respinti'
    } else { Check $false 'E1/E2 feed d''esempio: guardia o file propri non trovati' }
    foreach ($k in $fm.Keys) {
        if (-not $ft.Contains($fm[$k][0])) { Check $false ($k + ': testo non trovato'); continue }
        Check ((Test-FeedWriter $ft.Replace($fm[$k][0], $fm[$k][1])) -ne '') ($k + ' respinto')
    }
    # LAB-WRITERS-REST-1A: per ogni scrittore dell'account la guardia tolta, in commento, in fondo, dentro il primo try che segue
    # o dopo la fotografia dei file del sito e respinta (i tre test solo database non hanno un try fuori dalle funzioni).
    $afterSnapshot = @{ 'Test-AuthEmailUnique.ps1' = 'foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] ='
        'Test-NewsletterRegistration.ps1' = 'foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] ='
        'Test-PasswordChangeRevokesResetCodes.ps1' = '$origBytes = [IO.File]::ReadAllBytes($sitePage)' }
    # LAB-PROVA-READERS-1A: in piu guardia dentro if ($false), browser, chiusura dei browser o funzione che riscrive il sito prima
    # della guardia, variabile dei file propri sbagliata o inattesa.
    $noTopTry = @('Test-AuthAttemptLimit.ps1', 'Test-ResetIssueLock.ps1', 'Test-StaySignedIn.ps1')
    $siteFuncCall = @{ 'Test-LoginSessionRenew.ps1' = 'Sync-Site'; 'Test-CartShippingNumericRead.ps1' = 'Sync-Site' }
    foreach ($t in $accountWriters.Keys) {
        $tx = $writerText[$t]; $tk = $null; $er = $null; $own = $accountWriters[$t].Own
        $g = @(Find-AccountGuard ([Management.Automation.Language.Parser]::ParseInput($tx, [ref]$tk, [ref]$er)))
        if ($g.Count -ne 1) { Check $false ($t + ': guardia non trovata per i mutanti'); continue }
        $gt = $g[0].Extent.Text; $at = $g[0].Extent.StartOffset
        $rest = $tx.Remove($at, $gt.Length)
        $m = [ordered]@{ 'tolta' = $rest; 'in commento' = $tx.Insert($at, '# '); 'in fondo' = ($rest + "`r`n" + $gt + "`r`n") }
        $restAst = [Management.Automation.Language.Parser]::ParseInput($rest, [ref]$tk, [ref]$er)
        $try = @($restAst.FindAll({ param($n) $n -is [Management.Automation.Language.TryStatementAst] }, $true) | Where-Object { $_.Extent.StartOffset -ge $at -and -not (Test-InFunctionOrTry $_ $false) } | Sort-Object { $_.Extent.StartOffset })
        if ($try.Count -gt 0) { $m['dentro il try'] = $rest.Insert($try[0].Body.Extent.StartOffset + 1, "`r`n" + $gt) } elseif ($noTopTry -notcontains $t) { Check $false ($t + ': nessun try dopo la guardia per il mutante') }
        if ($afterSnapshot.Contains($t)) {
            $s = $rest.IndexOf($afterSnapshot[$t], [StringComparison]::Ordinal)
            if ($s -lt 0) { Check $false ($t + ': fotografia non trovata per il mutante') }
            else { $e = $rest.IndexOf("`n", $s) + 1; $m['dopo la fotografia del sito'] = $rest.Insert($e, $gt + "`r`n") }
        }
        $m['dentro if ($false)'] = $rest.Insert($at, ('if ($false) {' + "`r`n" + $gt + "`r`n" + '}'))
        $m['dopo un browser'] = $tx.Insert($at, ('$ksb = Start-KsBrowser -LoopbackHosts @(''www.taikun.it'')' + "`r`n"))
        $m['dopo la chiusura dei browser'] = $tx.Insert($at, ('Get-CimInstance Win32_Process -Filter "Name=''msedge.exe''" | Out-Null' + "`r`n"))
        if ($siteFuncCall.Contains($t)) { $m['dopo ' + $siteFuncCall[$t]] = $tx.Insert($at, ($siteFuncCall[$t] + "`r`n")) }
        if ($own -ne '') { $m['con file propri sbagliati'] = $tx.Remove($at, $gt.Length).Insert($at, $gt.Replace('-OwnFiles $' + $own, '-OwnFiles $repoBytes')) }
        elseif ($gt.Contains('Enter-LabSiteTest')) { $m['con file propri inattesi'] = $tx.Remove($at, $gt.Length).Insert($at, $gt.Replace('Enter-LabSiteTest', 'Enter-LabSiteTest -OwnFiles $files')) }
        if ($siteWriters.Contains($t)) {
            $m['con un altro sito'] = $tx.Remove($at, $gt.Length).Insert($at, $gt.Replace('-SiteRoot $SitePath', '-SiteRoot $root'))
            $m['dopo una scrittura per alias'] = $tx.Insert($at, ('$ksAlias = Join-Path $SitePath ''ks-alias.css''' + "`r`n" + '[IO.File]::WriteAllBytes($ksAlias, [byte[]]@())' + "`r`n"))
        }
        foreach ($k in $m.Keys) { Check ((Get-AccountGuardFault $m[$k] $own) -ne '') ($t + ': guardia ' + $k + ' respinta') }
    }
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
    # LAB-WRITERS-LOCK-1A, parte 3: col lucchetto dei test tenuto da questo processo, vetrina, feed e feed -Cleanup escono 1 con LAB_BUSY
    # e non cambiano nulla: file del sito, cartella dei feed, tabelle di prova, offerte sintetiche, impronta di articoli e vetrina.
    Write-Host 'Parte 3: vetrina e feed col lucchetto preso'
    $labSql = Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1'
    $printSql = Join-Path ([IO.Path]::GetTempPath()) ('ks-labwriters-' + [Guid]::NewGuid().ToString('N').Substring(0, 8) + '.sql')
    Write-File $printSql ("SELECT COUNT(*) AS tabelle FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND (TABLE_NAME LIKE 'ks\_%' OR TABLE_NAME = 'export_opzioni');`n" +
        "SELECT COUNT(*) AS offerte FROM offerte WHERE id BETWEEN 9990101 AND 9990140;`n" +
        "SELECT COUNT(*) AS n, SUM(id) AS s, SUM(NoPromo IS NULL) AS nulli FROM articoli WHERE NOT (NoPromo <=> 0);`n" +
        "SELECT SUM(CRC32(CONCAT_WS('|', id, Descrizione1, Descrizione2, Codice, Ean, NoPromo, SpedizioneGratis_Listini))) AS impronta FROM articoli;`n" +
        "SELECT COUNT(*) AS righe, SUM(CRC32(CONCAT_WS('|', idArticolo, frequenza, id_bollino))) AS vetrina FROM vetrinainterna;`n")
    $siteSet = @('vetrina_interna.aspx', 'vetrina_interna.aspx.vb', 'App_Code\KeepStoreVetrinaInterna.vb', 'Public\assets\keepstore\css\vetrina-interna.css',
        'Public\assets\keepstore\js\vetrina-interna.js', 'Public\assets\keepstore\css\tenant-accent.css', 'feed.aspx', 'feed.aspx.vb', 'App_Code\KeepStoreFeedEngine.vb',
        'App_Code\KeepStoreFeedService.vb', 'export.aspx.vb', 'Public\assets\images\bollini\novita.png', 'Public\assets\images\bollini\sottocosto.jpg')
    $exportDir = Join-Path $site 'Public\assets\images\export'
    function Get-LabPrint {
        $r = Invoke-Ps @('-File', $labSql, '-SqlFile', $printSql)
        $files = @($siteSet | ForEach-Object { $_ + '=' + (Get-Sha (Join-Path $site $_)) }) -join ';'
        return ($r.Code.ToString() + '|' + ($r.Text -replace '\s+', ' ') + '|' + $files + '|export=' + (Test-Path -LiteralPath $exportDir))
    }
    try {
        $before = Get-LabPrint
        Check ($before.StartsWith('0|') -and $before -match 'impronta') 'LAB: impronta letta'
        $held = [IO.File]::Open('C:\Temp\KeepStoreLabSiteTests.lock', [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        try {
            $r = Invoke-Ps @('-File', (Join-Path $PSScriptRoot 'Test-VetrinaInternaScreen.ps1'), '-SkipMutants')
            Check ($r.Code -eq 1 -and $r.Text -match 'LAB_BUSY' -and $r.Text -notmatch 'FAIL eccezione') 'LAB: vetrina col lucchetto preso esce con LAB_BUSY'
            $r = Invoke-Ps @('-File', (Join-Path $PSScriptRoot 'Test-ExportFeedEngine.ps1'), '-SkipMutants')
            Check ($r.Code -eq 1 -and $r.Text -match 'LAB_BUSY' -and $r.Text -notmatch '\(C\)[\s\S]*ok   C0') 'LAB: feed col lucchetto preso esce con LAB_BUSY'
            $r = Invoke-Ps @('-File', (Join-Path $PSScriptRoot 'Test-ExportFeedEngine.ps1'), '-SkipMutants', '-Cleanup')
            Check ($r.Code -eq 1 -and $r.Text -match 'LAB_BUSY' -and $r.Text -notmatch 'CLEANUP DONE') 'LAB: feed -Cleanup col lucchetto preso esce con LAB_BUSY'
        } finally { $held.Dispose() }
        Check ((Get-LabPrint) -eq $before) 'LAB: nulla e cambiato (file, cartella dei feed, tabelle, offerte, articoli, vetrina)'
        # Cartella dei feed gia presente: il feed rifiuta prima del try e la cartella resta. Poi lo stesso con il controllo spostato nel try (mutante).
        if (Test-Path -LiteralPath $exportDir) { Check $false 'LAB: cartella dei feed gia presente nel sito, prova della sentinella non eseguibile' }
        else {
            $sentinel = Join-Path $exportDir 'ks-sentinella.txt'
            $mutPath = Join-Path $PSScriptRoot 'Test-ExportFeedEngine.ks-mutante.ps1'
            try {
                Write-File $sentinel 'sentinella'
                $r = Invoke-Ps @('-File', (Join-Path $PSScriptRoot 'Test-ExportFeedEngine.ps1'), '-SkipMutants')
                Check ($r.Code -eq 1 -and $r.Text -match 'FEED_FOLDER_ALREADY_ON_SITE' -and (Test-Path -LiteralPath $sentinel)) 'LAB: feed con la cartella gia presente rifiuta e la lascia'
                $line = "if (Test-Path -LiteralPath `$folder) { Stop-Feed 'FEED_FOLDER_ALREADY_ON_SITE' }"
                if (-not $ft.Contains($line)) { Check $false 'W11 controllo della cartella non trovato' }
                else {
                    $mt = [regex]::Replace($ft.Replace($line, ''), '(?m)^try \{\s*$', ('try {' + "`r`n    " + $line), 1)
                    Write-File $mutPath $mt
                    $r = Invoke-Ps @('-File', $mutPath, '-SkipMutants')
                    Check (-not (Test-Path -LiteralPath $sentinel)) 'W11 mutante con il controllo della cartella dentro il try: la sentinella sparisce (mutante ucciso)'
                }
            } finally {
                Remove-Item -LiteralPath $mutPath -Force -ErrorAction SilentlyContinue
                if (Test-Path -LiteralPath $exportDir) { Remove-Item -LiteralPath $exportDir -Recurse -Force }
            }
            Check ((Get-LabPrint) -eq $before) 'LAB: dopo la sentinella nulla e cambiato'
        }
    } finally { Remove-Item -LiteralPath $printSql -Force -ErrorAction SilentlyContinue }
    # LAB-WRITERS-REST-1A e LAB-PROVA-READERS-1A, parte 4: col lucchetto tenuto da questo processo ogni test che usa l'account di prova
    # esce 1 con LAB_BUSY e non cambia nulla: tabelle di accesso, clienti, preferiti, carrello, vettori e pagamenti (CHECKSUM TABLE),
    # trigger, tabelle di prova ks_, file del sito che quei test riscrivono, pagine di prova nella radice, browser di prova aperti.
    # Si lancia solo il test con la guardia verde sul codice: una guardia mancante lascerebbe il test libero di riscrivere il sito.
    Write-Host 'Parte 4: test che usano l''account di prova, col lucchetto preso'
    $accSql = Join-Path ([IO.Path]::GetTempPath()) ('ks-labaccount-' + [Guid]::NewGuid().ToString('N').Substring(0, 8) + '.sql')
    Write-File $accSql ("CHECKSUM TABLE login, login_attempt_limits, login_remembered_devices, login_password_reset_tokens, utenti, wishlist, carrello, vettori, pagamentitipo;`n" +
        "SELECT COUNT(*) AS trigger_accesso FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE IN ('login', 'utenti');`n" +
        "SELECT COUNT(*) AS tabelle_ks FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'ks\_%';`n" +
        "CHECKSUM TABLE `export`, export_filtri, exportcampi, export_amazon, offerte, aziende;`n" +
        "SELECT (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'exportcampi') AS colonne_exportcampi, " +
        "(SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('aziende_tiktok_pixel', 'vetrina_interna_chiavi')) AS tabelle_prova;`n")
    $accFiles = @('password.aspx.vb', 'my-account-edit.aspx.vb', 'registrazione.aspx', 'registrazione.aspx.vb', 'Page.master', 'App_Code\KeepStoreEmailUniqueness.vb',
        'App_Code\KeepStoreClientIpFit.vb', 'App_Code\KeepStoreCookieCatalog.vb', 'App_Code\NewsletterConfirmationService.vb', 'App_Code\KeepStoreEmailTemplate.vb',
        'App_Code\TenantEmailTransportContracts.vb', 'listino-catalogo.aspx', 'listino-catalogo.aspx.vb', 'App_Code\KeepStoreCatalogExportSnapshot.vb',
        'App_Code\KeepStoreCatalogExportFileName.vb', 'login.aspx.vb', 'App_Code\KeepStoreSignInSessionRenew.vb', 'App_Code\StorefrontCanonicalHostPolicy.vb',
        'Page.master.vb', 'Global.asax', 'wishlist.aspx', 'wishlist.aspx.vb', 'App_Code\KeepStoreWishlistPriceDisplay.vb', 'carrello.aspx', 'carrello.aspx.vb',
        'ordine.aspx', 'App_Code\CheckoutDraftService.vb', 'App_Code\CheckoutFailureRecoveryService.vb')
    # LAB-SITE-WRITERS-1A: i test del sito riscrivono pagine, CSS, immagini e web.config: tutto il sito tracciato (come lo confronta la guardia)
    # piu web.config, che la guardia esclude.
    $accFiles = @($accFiles) + @(@(git -C (Split-Path -Parent $PSScriptRoot) -c core.quotepath=off ls-files) | Where-Object { $_ -notmatch '(?i)^(docs|tools|tests|\.github|\.claude|\.vscode|database taikun|app_data|public/export|public/amazon|\.well-known|aspnet_client|obj|bin)/' } | ForEach-Object { $_.Replace('/', '\') }) + @('web.config')
    $accFiles = @($accFiles | Select-Object -Unique)
    function Get-AccountPrint {
        $r = Invoke-Ps @('-File', $labSql, '-SqlFile', $accSql)
        $probes = @(Get-ChildItem -LiteralPath $site -Filter 'ks-*' -File -ErrorAction SilentlyContinue).Count
        $edges = @(Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine -match 'ks-edge-' }).Count
        return ($r.Code.ToString() + '|' + ($r.Text -replace '\s+', ' ') + '|' + (@($accFiles | ForEach-Object { $_ + '=' + (Get-Sha (Join-Path $site $_)) }) -join ';') + '|sonde=' + $probes + '|browser=' + $edges)
    }
    try {
        $before = Get-AccountPrint
        Check ($before.StartsWith('0|') -and $before -match 'Checksum' -and $before -match 'tabelle_ks') 'LAB: impronta dell''account letta'
        $held = [IO.File]::Open('C:\Temp\KeepStoreLabSiteTests.lock', [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        try {
            foreach ($t in $accountWriters.Keys) {
                if ((Get-AccountGuardFault $writerText[$t] $accountWriters[$t].Own) -ne '') { Check $false ('LAB: ' + $t + ' non lanciato, guardia rossa sul codice'); continue }
                $r = Invoke-Ps (@('-File', (Join-Path $PSScriptRoot $t)) + @($accountWriters[$t].Args))
                # Test-AuthAttemptLimit si ferma prima del LAB per il fallimento noto B8 della stable (known-baseline-failures.txt).
                if ($t -eq 'Test-AuthAttemptLimit.ps1' -and $r.Code -eq 1 -and $r.Text -match 'FAIL B8 ' -and $r.Text -notmatch 'AUTH_ATTEMPT_LIMIT_LAB') { Write-Host ('  nota ' + $t + ': fermo prima del LAB per il fallimento noto B8'); continue }
                # Test-StaySignedIn si ferma al controllo B1 sul sorgente, prima del LAB (known-baseline-failures.txt, dal 01/12/2026).
                if ($t -eq 'Test-StaySignedIn.ps1' -and $r.Code -eq 1 -and $r.Text -match 'FAIL B1 chiamanti non previsti' -and $r.Text -notmatch 'LAB_BUSY') { Write-Host ('  nota ' + $t + ': fermo prima del LAB per il fallimento noto B1'); continue }
                Check ($r.Code -eq 1 -and $r.Text -match 'LAB_BUSY') ('LAB: ' + $t + ' col lucchetto preso esce con LAB_BUSY')
            }
        } finally { $held.Dispose() }
        Check ((Get-AccountPrint) -eq $before) 'LAB: account, preferiti, carrello, vettori, pagamenti, trigger, tabelle ks_, file del sito, sonde e browser invariati'
    } finally { Remove-Item -LiteralPath $accSql -Force -ErrorAction SilentlyContinue }
}

if ($script:failures.Count -gt 0) { Write-Host ('LAB_SITE_GUARD_TEST FAIL (' + $script:failures.Count + ' controlli)'); exit 1 }
Write-Host 'LAB_SITE_GUARD_TEST PASS'
exit 0
