[CmdletBinding()]
param()

# KS-GOV-TEAM-1A - controllo in SOLA LETTURA della postazione di lavoro (PC attuale o PC nuovo dopo la ripresa da GitHub, docs\KEEPSTORE_RIPRESA_DA_GITHUB.md).
# Dice cosa c'e e cosa manca; non installa nulla, non legge segreti (solo esistenza di percorsi), non usa la rete salvo `gh auth status`.
# Esito: righe OK / MANCA / AVVISO e una riga finale WORKSTATION OK|INCOMPLETA. Solo ASCII (Windows PowerShell 5.1).
# Uso:  powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Get-KeepStoreWorkstationStatus.ps1

$ErrorActionPreference = 'Continue'
$repo = Split-Path -Parent $PSScriptRoot
$missing = 0
function Report([string]$state, [string]$what) { Write-Output ($state.PadRight(7) + ' ' + $what); if ($state -eq 'MANCA') { $script:missing++ } }
function Has-Command([string]$name) { return $null -ne (Get-Command $name -ErrorAction SilentlyContinue) }

# Percorso: AGENTS.md, script e memoria di Claude presuppongono questa cartella.
if ($repo -ieq 'C:\KeepStoreWeb\KeepStore3.0') { Report 'OK' ('percorso canonico ' + $repo) } else { Report 'AVVISO' ('percorso ' + $repo + ' diverso da C:\KeepStoreWeb\KeepStore3.0 (documenti, memoria e alcuni test lo presuppongono)') }

# Strumenti
if ($PSVersionTable.PSVersion.Major -eq 5) { Report 'OK' ('Windows PowerShell ' + $PSVersionTable.PSVersion) } else { Report 'AVVISO' ('questo controllo gira in PowerShell ' + $PSVersionTable.PSVersion + ': i test del progetto vanno lanciati con powershell.exe 5.1') }
if (Has-Command 'git') { Report 'OK' ((git --version) -join ' ') } else { Report 'MANCA' 'Git for Windows' }
if (Has-Command 'gh') { Report 'OK' (((gh --version) | Select-Object -First 1) -join ' ') } else { Report 'MANCA' 'GitHub CLI (gh)' }
if (Has-Command 'gh') { $null = & gh auth status 2>&1; if ($LASTEXITCODE -eq 0) { Report 'OK' 'gh autenticato' } else { Report 'MANCA' 'gh auth login (account del progetto)' } }
if (Has-Command 'py') { $v = (& py -3 --version 2>&1) -join ' '; if ($LASTEXITCODE -eq 0) { Report 'OK' $v } else { Report 'MANCA' 'Python 3 (py -3)' } } else { Report 'MANCA' 'Python 3 (py -3)' }
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
if (Test-Path -LiteralPath $vbc) { Report 'OK' 'compilatore VB .NET Framework 4.x (vbc)' } else { Report 'MANCA' '.NET Framework 4.8 (vbc)' }
$codex = @(Get-AppxPackage -Name 'OpenAI.Codex' -ErrorAction SilentlyContinue)
if ($codex.Count -gt 0) { Report 'OK' ('Codex (revisione ChatGPT) ' + $codex[0].Version) } else { Report 'MANCA' 'app Codex di OpenAI (pacchetto OpenAI.Codex, login ChatGPT): serve a Tools\Invoke-KeepStoreCodexReview.ps1' }
$edge = @('C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe', 'C:\Program Files\Microsoft\Edge\Application\msedge.exe') | Where-Object { Test-Path -LiteralPath $_ }
if (@($edge).Count -gt 0) { Report 'OK' 'Microsoft Edge (test nel browser, PDF del manuale)' } else { Report 'MANCA' 'Microsoft Edge' }
if (Has-Command 'claude') { Report 'OK' 'Claude Code (riga di comando)' } else { Report 'AVVISO' 'Claude Code non nel PATH (va bene se si usa l app desktop)' }
$docsOk = $false
if (Has-Command 'py') { $null = & py -3 -c "import docx, markdown" 2>&1; $docsOk = ($LASTEXITCODE -eq 0) }
if ($docsOk) { Report 'OK' 'python-docx e markdown (manuale Word/PDF)' } else { Report 'AVVISO' 'py -3 -m pip install --user python-docx markdown (solo per rigenerare il manuale)' }

# Repository
Push-Location $repo
try {
    $branch = (git rev-parse --abbrev-ref HEAD 2>$null) -join ''
    Report 'OK' ('ramo attuale ' + $branch)
    $main = (git rev-parse origin/main 2>$null) -join ''
    if ($main -eq '976e99f17cabc8a5c6a8715463444edfeaadcd91') { Report 'OK' 'origin/main congelato a 976e99f1' } else { Report 'AVVISO' ('origin/main = ' + $main + ' (atteso 976e99f1, fare git fetch)') }
    $staged = @(git diff --cached --name-only 2>$null)
    if ($staged.Count -eq 0) { Report 'OK' 'staging vuoto' } else { Report 'AVVISO' ('staging con ' + $staged.Count + ' file') }
} finally { Pop-Location }
$setup = @(& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File (Join-Path $PSScriptRoot 'Install-KeepStoreGitSetup.ps1') -CheckOnly 2>&1)
if ($LASTEXITCODE -eq 0) { Report 'OK' 'guardia pre-push e exclude locali' } else { foreach ($l in $setup) { Report 'MANCA' ([string]$l + ' (lanciare Tools\Install-KeepStoreGitSetup.ps1)') } }

# Configurazione locale (solo esistenza, mai i valori)
if (Test-Path -LiteralPath (Join-Path $repo 'web.config')) { Report 'OK' 'web.config locale presente (non versionato)' } else { Report 'MANCA' 'web.config locale: partire da web.config.example, valori dal PO (mai in chat)' }
$memory = Join-Path $env:USERPROFILE '.claude\projects\C--KeepStoreWeb-KeepStore3-0\memory\MEMORY.md'
if (Test-Path -LiteralPath $memory) { $kb = [math]::Round((Get-Item -LiteralPath $memory).Length / 1024, 1); if ($kb -le 24) { Report 'OK' ('memoria di Claude presente, indice ' + $kb + ' KB') } else { Report 'AVVISO' ('indice della memoria di Claude ' + $kb + ' KB: oltre 24 KB le ultime righe non si caricano') } } else { Report 'AVVISO' 'memoria di Claude assente: ripartire da docs\KEEPSTORE_RIPRESA_DA_GITHUB.md (la conoscenza necessaria e nei documenti)' }
foreach ($p in @(@('C:\KeepStoreWeb\Templatre_Onsus', 'template ONSUS (riferimento grafico)'), @('C:\Temp\KeepStoreRegOrderLab-20261025\mysql', 'LAB MySQL locale (facoltativo)'), @((Join-Path $env:APPDATA 'KeepStore'), 'deposito locale delle credenziali di test (DPAPI, si ricrea sul PC nuovo)'))) {
    if (Test-Path -LiteralPath $p[0]) { Report 'OK' $p[1] } else { Report 'AVVISO' ($p[1] + ' assente') }
}

if ($missing -eq 0) { Write-Output 'WORKSTATION OK'; exit 0 }
Write-Output ('WORKSTATION INCOMPLETA (' + $missing + ' elementi mancanti)')
exit 1
