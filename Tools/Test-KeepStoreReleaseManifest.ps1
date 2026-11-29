[CmdletBinding()]
param()

# KS-GOV-TEAM-1A - prova di Tools\Get-KeepStoreReleaseManifest.ps1 su due commit reali gia integrati (DPAPI-SECRET-CORE-1A: 1e9bae28 -> 05d20c95, file aggiunti e modificati).
# Casi: manifest legato allo SHA; copia esatta = PASS; byte cambiato, file mancante, file eliminato o vecchio nome ancora presenti = FAIL; manifest di altro SHA, troncato o modificato
# rifiutato; SHA non integrato (main) rifiutato; percorso fuori dal repository rifiutato; elenco esplicito anche separato da virgole. Limite: nessun commit di frontend-rebuild ha percorsi
# con accenti, quindi quel caso e coperto solo da core.quotePath=false, separatore NUL e rifiuto dei percorsi tra virgolette. Lavora solo in cartelle temporanee; nessun segreto; nessuna rete. Solo ASCII.

$ErrorActionPreference = 'Continue'
$repo = Split-Path -Parent $PSScriptRoot
$tool = Join-Path $PSScriptRoot 'Get-KeepStoreReleaseManifest.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsReleaseTest-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$fails = 0
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Output ('PASS ' + $name) } else { Write-Output ('FAIL ' + $name); $script:fails++ } }
function Run-Tool([string[]]$a) { $o = @(& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $tool @a 2>&1 | ForEach-Object { [string]$_ }); return [pscustomobject]@{ Code = $LASTEXITCODE; Out = $o; Text = ($o -join "`n") } }

try {
    $sha = '05d20c952c5a2466e630d21510c9960023350eb7'
    $base = '1e9bae28dba569a714507663768b0a0346b9151f'
    $manifest = Join-Path $tmp 'm.csv'
    $r = Run-Tool @('-Sha', $sha, '-Base', $base, '-OutFile', $manifest)
    Check ($r.Code -eq 0 -and (Test-Path -LiteralPath $manifest)) 'R1 manifest scritto'
    $lines = @([IO.File]::ReadAllLines($manifest))
    Check (($lines -contains ('# sha=' + $sha)) -and (@($lines | Where-Object { $_ -like 'A;App_Code/KeepStoreDpapiSecretDeposit.vb;*' }).Count -eq 1) -and (@($lines | Where-Object { $_ -like 'M;App_Code/EmailCredentialStore.vb;*' }).Count -eq 1)) 'R2 manifest legato allo SHA, con aggiunti e modificati'

    # Copia esatta dello SHA in una cartella (come quella da mandare sul server).
    $copy = Join-Path $tmp 'copy'
    $wt = Join-Path $tmp 'wt'
    & git -C $repo worktree add --detach $wt $sha 2>&1 | Out-Null
    try {
        foreach ($l in ($lines | Where-Object { -not $_.StartsWith('#') } | Select-Object -Skip 1)) {
            $c = $l -split ';'
            if ($c[0] -eq 'D') { continue }
            $src = Join-Path $wt ($c[1].Replace('/', '\'))
            $dst = Join-Path $copy ($c[1].Replace('/', '\'))
            New-Item -ItemType Directory -Path (Split-Path -Parent $dst) -Force | Out-Null
            Copy-Item -LiteralPath $src -Destination $dst
        }
    } finally { & git -C $repo worktree remove --force $wt 2>&1 | Out-Null }
    $r = Run-Tool @('-Sha', $sha, '-Manifest', $manifest, '-VerifyFolder', $copy)
    Check ($r.Code -eq 0 -and $r.Text -match 'RELEASE_VERIFY PASS') 'R3 copia esatta = PASS'

    $target = Join-Path $copy 'App_Code\EmailCredentialStore.vb'
    $bytes = [IO.File]::ReadAllBytes($target); $orig = $bytes[0]; $bytes[0] = [byte](($orig + 1) % 256); [IO.File]::WriteAllBytes($target, $bytes)
    $r = Run-Tool @('-Sha', $sha, '-Manifest', $manifest, '-VerifyFolder', $copy)
    Check ($r.Code -ne 0 -and $r.Text -match 'diverso dal commit revisionato: App_Code/EmailCredentialStore.vb') 'R4 un byte diverso = FAIL'
    $bytes[0] = $orig; [IO.File]::WriteAllBytes($target, $bytes)

    Remove-Item -LiteralPath (Join-Path $copy 'App_Code\KeepStoreDpapiSecretDeposit.vb')
    $r = Run-Tool @('-Sha', $sha, '-Manifest', $manifest, '-VerifyFolder', $copy)
    Check ($r.Code -ne 0 -and $r.Text -match 'mancante: App_Code/KeepStoreDpapiSecretDeposit.vb') 'R5 file mancante = FAIL'

    $r = Run-Tool @('-Sha', $base, '-Manifest', $manifest, '-VerifyFolder', $copy)
    Check ($r.Code -ne 0 -and $r.Text -match 'il manifest non e dello SHA') 'R6 manifest di un altro SHA rifiutato'

    $r = Run-Tool @('-Sha', 'ffffffffffffffffffffffffffffffffffffffff', '-Paths', 'AGENTS.md')
    Check ($r.Code -ne 0) 'R7 SHA inesistente rifiutato'
    $r = Run-Tool @('-Sha', '976e99f17cabc8a5c6a8715463444edfeaadcd91', '-Paths', 'AGENTS.md')
    Check ($r.Code -ne 0 -and $r.Text -match 'non e in origin/frontend-rebuild') 'R7b SHA esistente ma non integrato in frontend-rebuild (main) rifiutato'

    # Manifest troncato (una riga in meno) e manifest modificato (hash cambiato, stesso numero di righe): entrambi FAIL.
    $all = @([IO.File]::ReadAllLines($manifest))
    $cut = Join-Path $tmp 'cut.csv'
    [IO.File]::WriteAllLines($cut, $all[0..($all.Count - 2)])
    $r = Run-Tool @('-Sha', $sha, '-Manifest', $cut, '-VerifyFolder', $copy)
    Check ($r.Code -ne 0 -and $r.Text -match 'MANIFEST_ROW_COUNT_INVALID') 'R12 manifest troncato rifiutato'
    $bad = Join-Path $tmp 'bad.csv'
    $edited = @($all | ForEach-Object { if ($_ -like 'M;App_Code/EmailCredentialStore.vb;*') { $c = $_.Split(';'); $c[3] = ('0' * 64); $c -join ';' } else { $_ } })
    [IO.File]::WriteAllLines($bad, $edited)
    $r = Run-Tool @('-Sha', $sha, '-Manifest', $bad, '-VerifyFolder', $copy)
    Check ($r.Code -ne 0 -and $r.Text -match 'non coincide con quello ricalcolato') 'R13 manifest modificato rifiutato'
    $r = Run-Tool @('-Sha', $sha, '-Paths', '..\..\Windows\win.ini')
    Check ($r.Code -ne 0 -and $r.Text -match 'PATH_REJECTED') 'R14 percorso che esce dal repository rifiutato'
    $r = Run-Tool @('-Sha', $sha, '-Paths', 'AGENTS.md,App_Code\EmailCredentialStore.vb', '-OutFile', (Join-Path $tmp 'two.csv'))
    Check ($r.Code -eq 0 -and (@([IO.File]::ReadAllLines((Join-Path $tmp 'two.csv')) | Where-Object { $_ -like 'F;*' }).Count -eq 2)) 'R15 elenco separato da virgole'

    # Eliminazione: 88201c59 ha tolto un'immagine; se la cartella la contiene ancora la verifica deve fallire, senza deve passare.
    $delSha = '88201c59043a5d979288de96a3c4a91a217ab13d'
    $delManifest = Join-Path $tmp 'd.csv'
    $r = Run-Tool @('-Sha', $delSha, '-Base', ($delSha + '~1'), '-OutFile', $delManifest)
    $deleted = 'docs/images/feed-comparatori/4-dettaglio-scelta-articoli.jpg'
    Check ($r.Code -eq 0 -and (@([IO.File]::ReadAllLines($delManifest)) -contains ('D;' + $deleted + ';;;'))) 'R9 eliminazione registrata nel manifest'
    $delFolder = Join-Path $tmp 'del'
    New-Item -ItemType Directory -Path $delFolder | Out-Null
    foreach ($l in (@([IO.File]::ReadAllLines($delManifest)) | Where-Object { $_ -notlike '#*' } | Select-Object -Skip 1)) {
        $c = $l -split ';'
        if ($c[0] -eq 'D') { continue }
        $dst = Join-Path $delFolder ($c[1].Replace('/', '\'))
        New-Item -ItemType Directory -Path (Split-Path -Parent $dst) -Force | Out-Null
        $wt2 = Join-Path $tmp 'wt2'
        if (-not (Test-Path -LiteralPath $wt2)) { & git -C $repo worktree add --detach $wt2 $delSha 2>&1 | Out-Null }
        Copy-Item -LiteralPath (Join-Path $wt2 ($c[1].Replace('/', '\'))) -Destination $dst
    }
    if (Test-Path -LiteralPath (Join-Path $tmp 'wt2')) { & git -C $repo worktree remove --force (Join-Path $tmp 'wt2') 2>&1 | Out-Null }
    $r = Run-Tool @('-Sha', $delSha, '-Manifest', $delManifest, '-VerifyFolder', $delFolder)
    Check ($r.Code -eq 0 -and $r.Text -match 'RELEASE_VERIFY PASS') 'R10 file eliminato assente = PASS'
    $stale = Join-Path $delFolder ($deleted.Replace('/', '\'))
    New-Item -ItemType Directory -Path (Split-Path -Parent $stale) -Force | Out-Null
    [IO.File]::WriteAllBytes($stale, [byte[]](1, 2, 3))
    $r = Run-Tool @('-Sha', $delSha, '-Manifest', $delManifest, '-VerifyFolder', $delFolder)
    Check ($r.Code -ne 0 -and $r.Text -match 'presente ma eliminato nello SHA') 'R11 file eliminato ancora presente = FAIL'

    # Rinomina: f151aa02 ha spostato refurbished.png; con il vecchio nome ancora presente la verifica deve fallire.
    $renSha = 'f151aa02744c4c8fa760b7143f1e1f9eeb997b1f'
    $renManifest = Join-Path $tmp 'r.csv'
    $r = Run-Tool @('-Sha', $renSha, '-Base', ($renSha + '~1'), '-OutFile', $renManifest)
    Check ($r.Code -eq 0 -and (@([IO.File]::ReadAllLines($renManifest) | Where-Object { $_ -like 'R;Public/assets/images/img/refurbished.png;Public/assets/images/ico/refurbished.png;*' }).Count -eq 1)) 'R16 rinomina registrata con il vecchio nome'
    $renFolder = Join-Path $tmp 'ren'
    $wt3 = Join-Path $tmp 'wt3'
    & git -C $repo worktree add --detach $wt3 $renSha 2>&1 | Out-Null
    try {
        foreach ($l in (@([IO.File]::ReadAllLines($renManifest)) | Where-Object { -not $_.StartsWith('#') } | Select-Object -Skip 1)) {
            $c = $l.Split(';'); if ($c[0] -eq 'D') { continue }
            $dst = Join-Path $renFolder ($c[1].Replace('/', '\')); New-Item -ItemType Directory -Path (Split-Path -Parent $dst) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $wt3 ($c[1].Replace('/', '\'))) -Destination $dst
        }
    } finally { & git -C $repo worktree remove --force $wt3 2>&1 | Out-Null }
    $r = Run-Tool @('-Sha', $renSha, '-Manifest', $renManifest, '-VerifyFolder', $renFolder)
    Check ($r.Code -eq 0 -and $r.Text -match 'RELEASE_VERIFY PASS') 'R17 rinomina copiata bene = PASS'
    $oldName = Join-Path $renFolder 'Public\assets\images\ico\refurbished.png'
    New-Item -ItemType Directory -Path (Split-Path -Parent $oldName) -Force | Out-Null
    [IO.File]::WriteAllBytes($oldName, [byte[]](9, 9))
    $r = Run-Tool @('-Sha', $renSha, '-Manifest', $renManifest, '-VerifyFolder', $renFolder)
    Check ($r.Code -ne 0 -and $r.Text -match 'vecchio nome ancora presente') 'R18 vecchio nome ancora sul server = FAIL'

    $r = Run-Tool @('-Sha', $sha, '-Paths', 'App_Code\EmailCredentialStore.vb', '-OutFile', (Join-Path $tmp 'p.csv'))
    Check ($r.Code -eq 0 -and (@([IO.File]::ReadAllLines((Join-Path $tmp 'p.csv')) | Where-Object { $_ -like 'F;App_Code/EmailCredentialStore.vb;*' }).Count -eq 1)) 'R8 elenco esplicito'
} finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($fails -gt 0) { Write-Output ('RELEASE_MANIFEST_TEST FAIL (' + $fails + ')'); exit 1 }
Write-Output 'RELEASE_MANIFEST_TEST PASS'
