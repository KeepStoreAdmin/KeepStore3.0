[CmdletBinding()]
param([switch]$SkipMutants)

# REPO-CLEANUP-THUMBS-DB-1A. Il repository e pubblico: i file di sistema di Windows Thumbs.db (miniature delle immagini della cartella, anche
# di immagini gia tolte) non devono essere versionati.
# T1: nessun percorso dell'indice (git ls-files -z) si chiama Thumbs.db, senza distinzione di maiuscole.
# T2: il .gitignore del repository esclude davvero ogni variante di maiuscole in ogni cartella: git check-ignore --no-index -v con
#     core.ignorecase=false (come un clone Linux) e senza file di esclusione globale; la regola che decide deve venire da .gitignore e non
#     essere una negazione (!).
# Mutanti: indice in memoria (MT1) e repository di prova temporanei con il .gitignore alterato (MT2-MT4), con un controllo MT0 sul testo vero.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$rule = '[Tt][Hh][Uu][Mm][Bb][Ss].[Dd][Bb]'
$probes = @('Thumbs.db', 'thumbs.db', 'THUMBS.DB', 'Images/Thumbs.db', 'Images/sub/thumbs.DB', 'Public/Banner/Thumbs.db', 'ico/Thumbs.db')

function Find-TrackedProblems([string[]]$Tracked) {
    $problems = New-Object 'System.Collections.Generic.List[string]'
    foreach ($path in $Tracked) { if ($path -match '(?i)(^|/)thumbs\.db$') { $problems.Add('T1 Thumbs.db ancora versionato: ' + $path) } }
    return , $problems
}

function Find-IgnoreProblems([string]$RepoDir) {
    $problems = New-Object 'System.Collections.Generic.List[string]'
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        foreach ($probe in $probes) {
            $out = @(& git -C $RepoDir -c core.ignorecase=false -c core.excludesFile= check-ignore --no-index -v -- $probe 2>$null)
            $code = $LASTEXITCODE
            if ($code -eq 1) { $problems.Add('T2 non escluso: ' + $probe); continue }
            if ($code -ne 0 -or $out.Count -ne 1) { $problems.Add('T2 check-ignore fallito (' + $code + '): ' + $probe); continue }
            if ($out[0] -notmatch '^\.gitignore:[0-9]+:([^\t]*)\t') { $problems.Add('T2 regola non da .gitignore: ' + $probe); continue }
            if ($Matches[1].StartsWith('!')) { $problems.Add('T2 negato da ' + $Matches[1] + ': ' + $probe) }
        }
    } finally { $ErrorActionPreference = $old }
    return , $problems
}

function Find-IgnoreProblemsForText([string[]]$Lines) {
    $dir = Join-Path ([IO.Path]::GetTempPath()) ('ks-thumbs-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $dir)
    try {
        $old = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & git -C $dir init -q 2>$null
        $code = $LASTEXITCODE
        $ErrorActionPreference = $old
        if ($code -ne 0) { throw 'THUMBS_DB git init fallito' }
        [IO.File]::WriteAllText((Join-Path $dir '.gitignore'), (($Lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))
        return , (Find-IgnoreProblems $dir)
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force }
}

$old = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$raw = & git -C $root -c core.quotePath=false ls-files -z 2>$null
$code = $LASTEXITCODE
$ErrorActionPreference = $old
if ($code -ne 0) { Write-Host 'THUMBS_DB FAIL (git ls-files)'; exit 1 }
$tracked = @(([string]($raw -join "`n")).Split([char]0) | Where-Object { $_ -ne '' })
$fails = New-Object 'System.Collections.Generic.List[string]'
foreach ($p in (Find-TrackedProblems $tracked)) { $fails.Add($p) }
foreach ($p in (Find-IgnoreProblems $root)) { $fails.Add($p) }
foreach ($f in $fails) { Write-Host ('  FAIL ' + $f) }
if ($fails.Count -eq 0) { Write-Host ('  ok   T1 nessun Thumbs.db fra ' + $tracked.Count + ' file versionati; T2 ' + $probes.Count + ' varianti escluse da .gitignore') }

if (-not $SkipMutants) {
    $ignore = @([IO.File]::ReadAllLines((Join-Path $root '.gitignore')))
    $isRule = { param($l) $l -ceq $rule -or $l -ceq 'Thumbs.db' }
    $control = Find-IgnoreProblemsForText $ignore
    if ($control.Count -ne 0) { Write-Host ('  FAIL MT0 controllo: il .gitignore vero non passa nel repository di prova'); $fails.Add('MT0') }
    else { Write-Host '  ok   MT0 controllo: il .gitignore vero passa anche nel repository di prova' }
    $mutants = @(
        @{ Id = 'MT1_THUMBS_RIMESSO'; Run = { (Find-TrackedProblems @($tracked + 'Images/sub/thumbs.DB')).Count } },
        @{ Id = 'MT2_REGOLA_TOLTA'; Run = { (Find-IgnoreProblemsForText @($ignore | Where-Object { -not (& $isRule $_) })).Count } },
        @{ Id = 'MT3_REGOLA_SOLO_THUMBS_DB'; Run = { (Find-IgnoreProblemsForText @($ignore | ForEach-Object { if (& $isRule $_) { 'Thumbs.db' } else { $_ } })).Count } },
        @{ Id = 'MT4_NEGAZIONE_AGGIUNTA'; Run = { (Find-IgnoreProblemsForText @($ignore + '!Images/Thumbs.db')).Count } }
    )
    foreach ($m in $mutants) {
        if ((& $m.Run) -gt 0) { Write-Host ('  ok   ' + $m.Id + ' scoperta') } else { Write-Host ('  FAIL ' + $m.Id + ' non scoperta'); $fails.Add($m.Id + ' non scoperta') }
    }
}
if ($fails.Count -gt 0) { Write-Host ('THUMBS_DB FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'THUMBS_DB PASS'
