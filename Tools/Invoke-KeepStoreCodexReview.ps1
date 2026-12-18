[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Folder,
    [string]$Reply,
    [ValidatePattern('^[a-z0-9][a-z0-9.-]{1,40}$')][string]$Model = 'gpt-6.3-astra',
    [ValidatePattern('^[a-z0-9][a-z0-9.-]{1,40}$')][string]$FallbackModel = 'gpt-6.2-sol',
    [ValidateSet('medium', 'high', 'xhigh', 'max')][string]$Effort = 'xhigh',
    [int]$TimeoutMinutes = 20,
    [string]$Questions = ''
)

# Lancia la revisione ChatGPT (Codex CLI con login ChatGPT, SOLA LETTURA, nessuna API a consumo) su una cartella di scambio (.ai-review/<task>/) che contiene
# proposta.md e le prove numerate. Sostituisce gli script usa-e-getta: risolve il pacchetto per NOME ('OpenAI.Codex', non il glob, che trova anche i runtime),
# usa un prompt standard e uccide il processo oltre il timeout. Esce con 0 se la risposta e stata scritta, 1 altrimenti. Mai segreti, token o dati personali nella cartella.
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.
# Modello: GPT-6.3 Astra (slug gpt-6.3-astra, decisione PO 2026-12-18), passato a Codex con -m; l'effort lo sceglie CODE per livello (AGENTS.md, Livelli).
# Ripiego (decisione PO 2026-12-18): se Astra non risponde (modello non disponibile o errore, non per timeout) lo script rilancia UNA volta con GPT-6.2 Sol
# (gpt-6.2-sol; effort max ridotto a xhigh) e la riga di esito dice quale modello ha risposto (model=... fallback=yes).
# Uso:  powershell -NoProfile -File Tools\Invoke-KeepStoreCodexReview.ps1 -Folder .ai-review\<task> [-Effort high|xhigh|max]   (in background, ~6-10 minuti)

$ErrorActionPreference = 'Stop'
$dir = (Resolve-Path -LiteralPath $Folder).Path
if (-not (Test-Path -LiteralPath (Join-Path $dir 'proposta.md'))) { throw 'PROPOSTA_MD_MISSING_IN_FOLDER' }
if (-not $Reply) { $Reply = Join-Path $dir 'risposta-chatgpt.txt' }
$pkg = @(Get-AppxPackage -Name 'OpenAI.Codex')
if ($pkg.Count -eq 0) { Write-Output 'CODEX_NON_DISPONIBILE'; exit 1 }
$exe = Join-Path $pkg[0].InstallLocation 'app\resources\codex.exe'
if (-not (Test-Path -LiteralPath $exe)) { Write-Output 'CODEX_EXE_NOT_FOUND'; exit 1 }

$prompt = 'Sei un revisore tecnico indipendente e avversariale (esperto del dominio del task: WebForms/VB.NET, CSS, accessibilita, ecommerce mobile-first, sicurezza), in modalita approfondita. ' +
    'Leggi proposta.md e i file della cartella corrente (sola lettura, non modificare nulla, non usare la rete; non aprire ne cercare i dump del database, per esempio la cartella Database Taikun: contengono dati personali). Rispondi in italiano, in modo verificabile, in quest ordine: ' +
    '1) diagnosi indipendente delle domande della proposta PRIMA di giudicare la soluzione (cita file e riga); ' +
    '2) verdetto su ogni affermazione e su ogni punto della soluzione: CONFERMATO / SMENTITO / NON VERIFICABILE, con la prova; controlla specificita, ordine, chiamanti e casi limite riga per riga; ' +
    '3) che cosa nessuno ha visto: classi di casi, stati, regressioni, falsi positivi o negativi dell oracolo di test, mutazioni mancanti; ' +
    '4) difetti classificati BLOCCANTE / CONSIGLIATO / OPZIONALE, ciascuno con il caso concreto che lo fa fallire e la correzione minima. ' +
    'Non ripetere la proposta: il tuo valore e contraddire con prove e cercare cio che manca. Se un fatto non e verificabile dai file, dillo e indica la misura che lo risolverebbe. Sii conciso (sotto 1200 parole).'
if ($Questions) { $prompt += ' Domande specifiche del task: ' + $Questions }

# Esito di un giro: 'OK', 'TIMEOUT' oppure 'FAIL'.
function Invoke-CodexRun([string]$RunModel, [string]$RunEffort) {
    if (Test-Path -LiteralPath $Reply) { Remove-Item -LiteralPath $Reply -Force }
    $stderr = [IO.Path]::GetTempFileName()
    $stdout = [IO.Path]::GetTempFileName()
    $argString = 'exec --sandbox read-only --ephemeral --skip-git-repo-check -C "' + $dir + '" -m ' + $RunModel + ' -c model_reasoning_effort=' + $RunEffort + ' -o "' + $Reply + '" "' + $prompt.Replace('"', "'") + '"'
    $p = Start-Process -FilePath $exe -ArgumentList $argString -NoNewWindow -PassThru -RedirectStandardError $stderr -RedirectStandardOutput $stdout
    if (-not $p.WaitForExit($TimeoutMinutes * 60 * 1000)) {
        try { $p.Kill() } catch { }
        return 'TIMEOUT'
    }
    Remove-Item -LiteralPath $stderr, $stdout -Force -ErrorAction SilentlyContinue
    if ((Test-Path -LiteralPath $Reply) -and ((Get-Item -LiteralPath $Reply).Length -gt 200)) { return 'OK' }
    return 'FAIL'
}

$used = $Model
$usedEffort = $Effort
$fallback = 'no'
$result = Invoke-CodexRun $Model $Effort
if ($result -eq 'FAIL' -and $FallbackModel -and $FallbackModel -ne $Model) {
    $used = $FallbackModel
    if ($Effort -eq 'max') { $usedEffort = 'xhigh' }
    $fallback = 'yes'
    $result = Invoke-CodexRun $FallbackModel $usedEffort
}
if ($result -eq 'TIMEOUT') { Write-Output ('CODEX_TIMEOUT_' + $TimeoutMinutes + 'MIN model=' + $used); exit 1 }
if ($result -eq 'OK') {
    Write-Output ('CODEX_REVIEW_OK model=' + $used + ' effort=' + $usedEffort + ' fallback=' + $fallback + ' reply=' + $Reply + ' bytes=' + (Get-Item -LiteralPath $Reply).Length)
    exit 0
}
Write-Output ('CODEX_REVIEW_EMPTY_REPLY model=' + $used + ' fallback=' + $fallback)
exit 1
