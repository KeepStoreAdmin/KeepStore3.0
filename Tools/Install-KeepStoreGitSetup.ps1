[CmdletBinding()]
param([switch]$CheckOnly)

# KS-GOV-TEAM-1A - configurazione locale di Git che NON viaggia col repository, da rifare su ogni PC (anche nuovo) dopo il clone:
#   1. installa la guardia pre-push (Tools\hooks\pre-push -> .git\hooks\pre-push, fine riga LF): niente push su main, niente force/cancellazione di frontend-rebuild;
#   2. aggiunge a .git\info\exclude le cartelle locali mai versionate (/.ai-review/ e .claude/worktrees/).
# Idempotente. -CheckOnly non scrive nulla e dice cosa manca. Nessun segreto, nessuna rete. Solo ASCII (Windows PowerShell 5.1).
# Uso:  powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Install-KeepStoreGitSetup.ps1 [-CheckOnly]

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$gitDir = Join-Path $repo '.git'
if (-not (Test-Path -LiteralPath $gitDir -PathType Container)) { Write-Output 'GIT_SETUP FAIL: .git non trovato (lanciare dalla copia clonata)'; exit 1 }

$source = Join-Path $PSScriptRoot 'hooks\pre-push'
$target = Join-Path $gitDir 'hooks\pre-push'
$exclude = Join-Path $gitDir 'info\exclude'
$wantedLines = @('/.ai-review/', '.claude/worktrees/')
$problems = New-Object System.Collections.Generic.List[string]

$hookBytes = [IO.File]::ReadAllBytes($source)
if (@($hookBytes | Where-Object { $_ -gt 127 }).Count -gt 0) { Write-Output 'GIT_SETUP FAIL: Tools\hooks\pre-push contiene caratteri non ASCII'; exit 1 }
$hookText = [Text.Encoding]::ASCII.GetString($hookBytes).Replace("`r`n", "`n")
# Se core.hooksPath e impostato Git non legge .git\hooks: la guardia sarebbe inattiva.
$hooksPath = @(& git -C $repo config --get core.hooksPath 2>$null)
if ($hooksPath.Count -gt 0 -and [string]$hooksPath[0]) { $problems.Add('core.hooksPath impostato (' + [string]$hooksPath[0] + '): la guardia in .git\hooks non verrebbe usata; togliere l impostazione') }
$hookLf = [Text.Encoding]::ASCII.GetBytes($hookText)
$installed = (Test-Path -LiteralPath $target) -and ([Convert]::ToBase64String([IO.File]::ReadAllBytes($target)) -eq [Convert]::ToBase64String($hookLf))
if (-not $installed) { $problems.Add('HOOK_PRE_PUSH mancante o diverso da Tools\hooks\pre-push') }

$current = @()
if (Test-Path -LiteralPath $exclude) { $current = @(Get-Content -LiteralPath $exclude) }
$missing = @($wantedLines | Where-Object { $current -notcontains $_ })
foreach ($m in $missing) { $problems.Add('EXCLUDE manca la riga ' + $m) }

if ($CheckOnly) {
    if ($problems.Count -eq 0) { Write-Output 'GIT_SETUP OK'; exit 0 }
    foreach ($p in $problems) { Write-Output ('GIT_SETUP MANCA ' + $p) }
    exit 1
}

if ($problems | Where-Object { $_ -like 'core.hooksPath*' }) { Write-Output ('GIT_SETUP FAIL ' + (@($problems | Where-Object { $_ -like 'core.hooksPath*' }) -join ' ')); exit 1 }
if (-not $installed) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    if (Test-Path -LiteralPath $target) { Copy-Item -LiteralPath $target -Destination ($target + '.bak') -Force; Write-Output 'GIT_SETUP hook precedente salvato in .git\hooks\pre-push.bak' }
    [IO.File]::WriteAllBytes($target, $hookLf)
    Write-Output 'GIT_SETUP hook pre-push installato'
}
if ($missing.Count -gt 0) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $exclude) -Force | Out-Null
    $add = ($missing -join "`n") + "`n"
    $prefix = ''
    if ((Test-Path -LiteralPath $exclude) -and ((Get-Item -LiteralPath $exclude).Length -gt 0)) {
        $last = [IO.File]::ReadAllBytes($exclude)
        if ($last[$last.Length - 1] -ne 10) { $prefix = "`n" }
    }
    [IO.File]::AppendAllText($exclude, $prefix + $add, (New-Object Text.UTF8Encoding($false)))
    Write-Output ('GIT_SETUP exclude aggiornato: ' + ($missing -join ', '))
}
Write-Output 'GIT_SETUP OK'
exit 0
