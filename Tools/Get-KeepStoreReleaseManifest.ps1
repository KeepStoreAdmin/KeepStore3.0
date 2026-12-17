[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Sha,
    [string]$Base,
    [string[]]$Paths,
    [string]$OutFile,
    [string]$Manifest,
    [string]$VerifyFolder
)

# KS-GOV-TEAM-1A - lega la PUBBLICAZIONE al COMMIT REVISIONATO. Due usi:
#  1. manifest: elenco dei file da pubblicare con lo SHA-256 dei byte ESATTI della copia di lavoro di quello SHA (checkout in una copia separata, worktree temporaneo,
#     con le regole di fine riga di questo PC, scritte nel manifest). -Base <sha gia pubblicato> = tutti i file cambiati (aggiunti, modificati, rinominati, ELIMINATI) fra i due SHA;
#     -Paths = elenco esplicito (per esempio quello della voce del Masterplan). Lo SHA deve essere gia in origin/frontend-rebuild (integrato dopo revisione, CI e merge FF).
#  2. verifica: -VerifyFolder <cartella> (copia pronta per il server o il server montato). Con -Manifest il manifest si controlla (intestazione, numero di righe, campi) e si
#     RICALCOLA dallo SHA e dalla base dell'intestazione: se non coincide e FAIL. Ogni file: stesso SHA-256 = OK; diverso o mancante = FAIL; eliminato o vecchio nome di un
#     rinominato ancora presente = FAIL. Esito RELEASE_VERIFY PASS|FAIL (uscita 0|1).
# Percorsi: git con core.quotePath=false e separatore NUL; rifiutati percorsi assoluti, con "..", ":", ";", TAB, a capo o tra virgolette, e qualunque percorso che esca dalla cartella.
# Nessun segreto (il web.config del sito e le configurazioni locali non sono versionati e non entrano; entrano solo i due web.config
# di cartella con la cache del browser, Public/assets/keepstore e Public/assets/images, controllati da Test-DatabaseSecretsGuard). Nessuna rete. Solo ASCII (Windows PowerShell 5.1).
# Esempi:
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Get-KeepStoreReleaseManifest.ps1 -Sha 05d20c95 -Base 1e9bae28 -OutFile C:\Temp\rilascio.csv
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Get-KeepStoreReleaseManifest.ps1 -Sha 05d20c95 -Manifest C:\Temp\rilascio.csv -VerifyFolder D:\copia-per-il-server

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::OutputEncoding = $utf8
$HeaderLine = 'Stato;Percorso;Precedente;Sha256;Byte'

function Invoke-Git([string[]]$GitArgs) {
    # In Windows PowerShell 5.1 i messaggi di git su stderr (es. "Preparing worktree") diventano errori con Stop: si usa Continue e si guarda il codice di uscita.
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = @(& git -C $repo -c core.quotePath=false @GitArgs 2>&1); $code = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    if ($code -ne 0) { throw ('GIT_FAILED ' + ($GitArgs -join ' ') + ': ' + (($out | Select-Object -First 3) -join ' ')) }
    return @($out | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { [string]$_ })
}

function Test-GitOk([string[]]$GitArgs) {
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { & git -C $repo -c core.quotePath=false @GitArgs 2>&1 | Out-Null; return ($LASTEXITCODE -eq 0) } finally { $ErrorActionPreference = $prev }
}

function Assert-SafePath([string]$p) {
    if ([string]::IsNullOrEmpty($p) -or $p.StartsWith('/') -or $p.StartsWith('"') -or $p.Contains(':') -or $p.Contains(';') -or $p -match "[`t`r`n]" -or (('/' + $p + '/') -match '/\.\.?/')) {
        throw ('PATH_REJECTED ' + $p)
    }
}

function Get-FileSha256([string]$path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $stream = [IO.File]::OpenRead($path)
        try { return (($sha.ComputeHash($stream) | ForEach-Object { $_.ToString('x2') }) -join '') } finally { $stream.Dispose() }
    } finally { $sha.Dispose() }
}

function Get-ContainedPath([string]$root, [string]$rel) {
    $rootFull = [IO.Path]::GetFullPath($root).TrimEnd('\') + '\'
    $full = [IO.Path]::GetFullPath((Join-Path $rootFull ($rel.Replace('/', '\'))))
    if (-not $full.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)) { throw ('PATH_ESCAPE ' + $rel) }
    return $full
}

function Get-Autocrlf { $v = @(& git -C $repo config --get core.autocrlf 2>$null); if ($v.Count -gt 0) { return [string]$v[0] } else { return 'unset' } }

function New-ManifestRows([string]$fullSha, [string]$baseFull, [string[]]$explicit) {
    $rows = New-Object System.Collections.Generic.List[object]
    if ($baseFull) {
        $raw = (Invoke-Git @('diff', '--name-status', '-z', '-M', $baseFull, $fullSha)) -join "`n"
        $tok = @($raw.Split([char]0) | ForEach-Object { $_.Trim("`n") } | Where-Object { $_.Length -gt 0 })
        $i = 0
        while ($i -lt $tok.Count) {
            $code = $tok[$i].Substring(0, 1)
            if ($code -eq 'R' -or $code -eq 'C') {
                Assert-SafePath $tok[$i + 1]; Assert-SafePath $tok[$i + 2]
                $rows.Add([pscustomobject]@{ Stato = $(if ($code -eq 'R') { 'R' } else { 'A' }); Percorso = $tok[$i + 2]; Precedente = $(if ($code -eq 'R') { $tok[$i + 1] } else { '' }) })
                $i += 3
            } else {
                Assert-SafePath $tok[$i + 1]
                $stato = $(if ($code -eq 'D') { 'D' } elseif ($code -eq 'A') { 'A' } else { 'M' })
                $rows.Add([pscustomobject]@{ Stato = $stato; Percorso = $tok[$i + 1]; Precedente = '' })
                $i += 2
            }
        }
    } else {
        foreach ($p in $explicit) {
            $rel = $p.Replace('\', '/').Trim()
            Assert-SafePath $rel
            if (-not (Test-GitOk @('cat-file', '-e', ($fullSha + ':' + $rel)))) { throw ('FILE_NOT_IN_SHA ' + $rel) }
            $rows.Add([pscustomobject]@{ Stato = 'F'; Percorso = $rel; Precedente = '' })
        }
    }
    if ($rows.Count -eq 0) { throw 'MANIFEST_EMPTY' }

    # Copia separata: checkout dello SHA in un worktree temporaneo, fuori dalla copia canonica; sempre rimosso, anche dopo un errore.
    $wt = Join-Path ([IO.Path]::GetTempPath()) ('KsRelease-' + $fullSha.Substring(0, 8) + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    try {
        Invoke-Git @('worktree', 'add', '--detach', $wt, $fullSha) | Out-Null
        foreach ($r in $rows) {
            $r | Add-Member -NotePropertyName Sha256 -NotePropertyValue ''
            $r | Add-Member -NotePropertyName Byte -NotePropertyValue ''
            if ($r.Stato -eq 'D') { continue }
            $file = Get-ContainedPath $wt $r.Percorso
            if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw ('FILE_NOT_IN_SHA ' + $r.Percorso) }
            $r.Sha256 = Get-FileSha256 $file
            $r.Byte = [string](Get-Item -LiteralPath $file).Length
        }
    } finally {
        if (-not (Test-GitOk @('worktree', 'remove', '--force', $wt))) { if (Test-Path -LiteralPath $wt) { Remove-Item -LiteralPath $wt -Recurse -Force -ErrorAction SilentlyContinue }; Test-GitOk @('worktree', 'prune') | Out-Null }
    }
    return , $rows.ToArray()
}

function Read-Manifest([string]$path) {
    $lines = @([IO.File]::ReadAllLines($path, $utf8))
    $meta = @{}
    foreach ($l in $lines) { if ($l -match '^# ([a-z]+)=(.*)$') { $meta[$Matches[1]] = $Matches[2] } }
    $data = @($lines | Where-Object { -not $_.StartsWith('#') -and $_.Length -gt 0 })
    if ($data.Count -lt 2 -or $data[0] -ne $HeaderLine) { throw 'MANIFEST_HEADER_INVALID' }
    $expected = 0
    if (-not $meta.ContainsKey('righe') -or -not [int]::TryParse($meta['righe'], [ref]$expected) -or $expected -le 0 -or $expected -ne ($data.Count - 1)) { throw 'MANIFEST_ROW_COUNT_INVALID' }
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($l in ($data | Select-Object -Skip 1)) {
        $c = $l.Split(';')
        if ($c.Count -ne 5 -or 'A', 'M', 'R', 'D', 'F' -notcontains $c[0]) { throw ('MANIFEST_ROW_INVALID ' + $l) }
        if ($c[0] -ne 'D' -and ($c[3] -notmatch '^[0-9a-f]{64}$' -or $c[4] -notmatch '^[0-9]+$')) { throw ('MANIFEST_ROW_INVALID ' + $l) }
        Assert-SafePath $c[1]; if ($c[2]) { Assert-SafePath $c[2] }
        $rows.Add([pscustomobject]@{ Stato = $c[0]; Percorso = $c[1]; Precedente = $c[2]; Sha256 = $c[3]; Byte = $c[4] })
    }
    return [pscustomobject]@{ Meta = $meta; Rows = $rows.ToArray() }
}

function Format-Rows($rows) { return (@($rows | ForEach-Object { ($_.Stato, $_.Percorso, $_.Precedente, $_.Sha256, $_.Byte) -join ';' }) -join "`n") }

try {
    $fullSha = @(Invoke-Git @('rev-parse', '--verify', ($Sha + '^{commit}')))[0]
    if (-not (Test-GitOk @('merge-base', '--is-ancestor', $fullSha, 'origin/frontend-rebuild'))) {
        Write-Output ('RELEASE FAIL: ' + $fullSha + ' non e in origin/frontend-rebuild (si pubblica solo un commit integrato dopo revisione e CI; fare git fetch)'); exit 1
    }
    $autocrlf = Get-Autocrlf

    if ($Manifest) {
        $m = Read-Manifest $Manifest
        if ($m.Meta['sha'] -ne $fullSha) { Write-Output ('RELEASE FAIL: il manifest non e dello SHA ' + $fullSha); exit 1 }
        if ($m.Meta['autocrlf'] -ne $autocrlf) { Write-Output ('RELEASE FAIL: il manifest e stato fatto con core.autocrlf=' + $m.Meta['autocrlf'] + ', questo PC ha ' + $autocrlf + ' (i byte dei file di testo sarebbero diversi)'); exit 1 }
        $baseFromManifest = $m.Meta['base']
        $explicit = @($m.Rows | Where-Object { $_.Stato -eq 'F' } | ForEach-Object { $_.Percorso })
        $again = New-ManifestRows $fullSha $baseFromManifest $explicit
        if ((Format-Rows $again) -ne (Format-Rows $m.Rows)) { Write-Output 'RELEASE FAIL: il manifest non coincide con quello ricalcolato dallo SHA (file mancanti, aggiunti o modificati nel manifest)'; exit 1 }
        $rows = $m.Rows
        $baseFull = $baseFromManifest
    } else {
        if (-not $Base -and (-not $Paths -or $Paths.Count -eq 0)) { Write-Output 'RELEASE FAIL: serve -Base <sha pubblicato> oppure -Paths <file>'; exit 1 }
        $baseFull = ''
        if ($Base) { $baseFull = @(Invoke-Git @('rev-parse', '--verify', ($Base + '^{commit}')))[0] }
        $explicit = @()
        if ($Paths) { $explicit = @($Paths | ForEach-Object { $_.Split(',') } | ForEach-Object { $_.Trim() } | Where-Object { $_.Length -gt 0 }) }
        $rows = New-ManifestRows $fullSha $baseFull $explicit
    }

    if ($OutFile) {
        $gitVersion = (@(& git --version 2>$null) -join ' ')
        $text = New-Object System.Text.StringBuilder
        [void]$text.AppendLine('# KeepStore manifest di pubblicazione (Tools\Get-KeepStoreReleaseManifest.ps1)')
        [void]$text.AppendLine('# sha=' + $fullSha)
        [void]$text.AppendLine('# base=' + $baseFull)
        [void]$text.AppendLine('# autocrlf=' + $autocrlf)
        [void]$text.AppendLine('# git=' + $gitVersion)
        [void]$text.AppendLine('# creato=' + (Get-Date).ToString('yyyy-MM-dd HH:mm'))
        [void]$text.AppendLine('# righe=' + @($rows).Count)
        [void]$text.AppendLine('# Stato: A aggiunto, M modificato, R rinominato (Precedente va tolto dal server), D eliminato (va tolto dal server), F elenco esplicito')
        [void]$text.AppendLine($HeaderLine)
        [void]$text.AppendLine((Format-Rows $rows))
        [IO.File]::WriteAllText($OutFile, $text.ToString(), $utf8)
        Write-Output ('RELEASE manifest scritto: ' + $OutFile + ' (' + @($rows).Count + ' righe, sha ' + $fullSha.Substring(0, 8) + ')')
    }

    if ($VerifyFolder) {
        if (-not (Test-Path -LiteralPath $VerifyFolder -PathType Container)) { Write-Output ('RELEASE_VERIFY FAIL: cartella inesistente ' + $VerifyFolder); exit 1 }
        $fail = 0
        foreach ($r in $rows) {
            $target = Get-ContainedPath $VerifyFolder $r.Percorso
            if ($r.Stato -eq 'D') {
                if (Test-Path -LiteralPath $target) { Write-Output ('FAIL presente ma eliminato nello SHA: ' + $r.Percorso); $fail++ } else { Write-Output ('OK   assente come previsto: ' + $r.Percorso) }
                continue
            }
            if ($r.Stato -eq 'R' -and $r.Precedente) {
                if (Test-Path -LiteralPath (Get-ContainedPath $VerifyFolder $r.Precedente)) { Write-Output ('FAIL vecchio nome ancora presente: ' + $r.Precedente); $fail++ }
            }
            if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { Write-Output ('FAIL mancante: ' + $r.Percorso); $fail++; continue }
            if ((Get-FileSha256 $target) -ne $r.Sha256) { Write-Output ('FAIL diverso dal commit revisionato: ' + $r.Percorso); $fail++ } else { Write-Output ('OK   ' + $r.Percorso) }
        }
        if ($fail -gt 0) { Write-Output ('RELEASE_VERIFY FAIL (' + $fail + ' file)'); exit 1 }
        Write-Output ('RELEASE_VERIFY PASS (' + @($rows).Count + ' file, sha ' + $fullSha.Substring(0, 8) + ')')
        exit 0
    }

    if (-not $OutFile) { foreach ($r in $rows) { Write-Output (($r.Stato, $r.Percorso, $r.Sha256) -join ' ') } }
    exit 0
} catch {
    Write-Output ('RELEASE FAIL: ' + $_.Exception.Message)
    exit 1
}
