[CmdletBinding()]
param([string]$RepositoryRoot = '', [switch]$SkipMutants)

# SITE-SNIPPET-REMOVE-1A. Il repository e pubblico e la radice del sito viene copiata sui server: nessun file versionato puo contenere una
# chiave o un token veri. Il gate SECRETS guarda solo le righe nuove del diff; questo guarda TUTTI i file dell'indice.
# Stampa percorso e tipo, MAI il valore trovato.
# T1: nessuna machineKey esadecimale, nessun eBayAuthToken con un valore, nessun token eBay (AgAAAA...), nessuna chiave privata PEM.
# T2: i due file tolti (web.config.snippet.txt, output.xml) non tornano fra i versionati.
# Mutanti: testi sintetici composti a pezzi, cosi questo file non contiene cio che cerca. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $RepositoryRoot) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = [IO.Path]::GetFullPath($RepositoryRoot).TrimEnd('\')
$opt = [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'
$rules = @(
    @{ N = 'MACHINE_KEY'; R = (New-Object Text.RegularExpressions.Regex('(?:validation|decryption)Key\s*=\s*(?:"{1,2}|''|&quot;)\s*[0-9a-f]{32,}', $opt)) },
    @{ N = 'EBAY_AUTH_TOKEN'; R = (New-Object Text.RegularExpressions.Regex('eBayAuthToken(?:\s[^<>]*)?>\s*(?:<!\[CDATA\[)?\s*[^<>\s]{40,}', $opt)) },
    @{ N = 'EBAY_TOKEN'; R = (New-Object Text.RegularExpressions.Regex('(?:AgAAAA[A-Za-z0-9*+/=]{60,}|v\^1\.1#[A-Za-z0-9*+/=#^._-]{60,})', [Text.RegularExpressions.RegexOptions]::CultureInvariant)) },
    @{ N = 'PRIVATE_KEY'; R = (New-Object Text.RegularExpressions.Regex('-----BEGIN (?:[A-Z]+ )*PRIVATE KEY-----\s+(?:[A-Za-z-]+: [^\r\n]*\s+)*[A-Za-z0-9+/=]{40,}', [Text.RegularExpressions.RegexOptions]::CultureInvariant)) }
)
$removed = @('web.config.snippet.txt', 'output.xml')
$binary = '\.(?:png|jpe?g|gif|webp|avif|ico|bmp|swf|mp3|mp4|woff2?|ttf|otf|eot|dll|pdb|exe|zip|pdf|psd|refresh)$'

function Read-RepoText([string]$path) {
    # Il BOM decide la codifica (UTF-8, UTF-16); senza BOM Latin-1, che non perde nessun byte: i valori cercati sono ASCII.
    $reader = New-Object IO.StreamReader($path, [Text.Encoding]::GetEncoding(28591), $true)
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}

function Find-SecretKinds([string]$text) {
    $kinds = New-Object 'System.Collections.Generic.List[string]'
    foreach ($rule in $rules) { if ($rule.R.IsMatch($text)) { $kinds.Add($rule.N) } }
    return , $kinds
}

function Invoke-GitList([string[]]$Arguments, [int[]]$Allowed) {
    $previous = $ErrorActionPreference
    $encoding = [Console]::OutputEncoding
    $ErrorActionPreference = 'Continue'
    try {
        # Nomi accentati: Windows PowerShell 5.1 decodifica l'uscita dei programmi con la codifica della console.
        [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
        $raw = & git -C $root -c core.quotePath=false @Arguments 2>$null
        $code = $LASTEXITCODE
    } finally { [Console]::OutputEncoding = $encoding; $ErrorActionPreference = $previous }
    if ($Allowed -notcontains $code) { throw ('REPO_SECRET_FILES git ' + $Arguments[0] + ' exit=' + $code) }
    return , @(([string]($raw -join "`n")).Split([char]0) | Where-Object { $_ -ne '' })
}

function Test-Utf16Bom([string]$path) {
    $stream = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try { $a = $stream.ReadByte(); $b = $stream.ReadByte() } finally { $stream.Dispose() }
    return (($a -eq 255 -and $b -eq 254) -or ($a -eq 254 -and $b -eq 255))
}

$tracked = Invoke-GitList @('ls-files', '-z') @(0)
if ($tracked.Count -lt 100) { Write-Host 'REPO_SECRET_FILES FAIL (elenco dei file troppo corto)'; exit 1 }

# git grep sceglie in fretta i file che contengono almeno una delle parole; le espressioni precise girano solo su quelli. git grep non vede il
# testo UTF-16 (un byte nullo fra le lettere): quei file si riconoscono dal BOM e si leggono tutti.
$words = @('-a', '-l', '-z', '-i', '-F', '-e', 'validationKey', '-e', 'decryptionKey', '-e', 'eBayAuthToken', '-e', 'AgAAAA', '-e', 'PRIVATE KEY', '-e', 'v^1.1#')
$candidates = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($rel in (Invoke-GitList (@('grep') + $words) @(0, 1))) { [void]$candidates.Add($rel) }

# Cio che si committa e l'indice: per i file che sul disco mancano o sono diversi si controlla anche il testo nell'indice.
$dirty = Invoke-GitList @('diff', '--name-only', '-z') @(0)

$fails = New-Object 'System.Collections.Generic.List[string]'
$read = 0
foreach ($rel in $tracked) {
    if ($removed -contains $rel) { $fails.Add('T2 file tolto di nuovo versionato: ' + $rel) }
    if ($rel -match $binary) { continue }
    $full = $root + '\' + $rel.Replace('/', '\')
    if (-not [IO.File]::Exists($full)) { if ($dirty -notcontains $rel) { $fails.Add('T1 file versionato non leggibile: ' + $rel) }; continue }
    $read++
    if (-not $candidates.Contains($rel) -and -not (Test-Utf16Bom $full)) { continue }
    foreach ($kind in (Find-SecretKinds (Read-RepoText $full))) { $fails.Add('T1 ' + $kind + ': ' + $rel) }
}
if ($dirty.Count -gt 0) {
    $previous = $ErrorActionPreference
    $indexed = Invoke-GitList (@('grep', '--cached') + $words) @(0, 1)
    foreach ($rel in @($indexed | Where-Object { $dirty -contains $_ -and $_ -notmatch $binary })) {
        $ErrorActionPreference = 'Continue'
        $blob = (& git -C $root show (':' + $rel) 2>$null) -join "`n"
        $code = $LASTEXITCODE
        $ErrorActionPreference = $previous
        if ($code -ne 0) { throw ('REPO_SECRET_FILES git show exit=' + $code) }
        foreach ($kind in (Find-SecretKinds $blob)) { $fails.Add('T1 ' + $kind + ' (indice): ' + $rel) }
    }
}
foreach ($f in $fails) { Write-Host ('  FAIL ' + $f) }
if ($fails.Count -eq 0) { Write-Host ('  ok   nessuna chiave o token in ' + $read + ' file di testo versionati') }

if (-not $SkipMutants) {
    $hex = 'AB12' * 16; $tok = 'AgAA' + 'AA**' + ('x9Yz' * 20); $q = [string][char]34; $pem = '-----BEGIN RSA PRIV' + 'ATE KEY-----'
    $cases = @(
        @{ N = 'machineKey con apici doppi'; T = ('<machineKey validation' + 'Key=' + $q + $hex + $q + ' />'); E = 'MACHINE_KEY' },
        @{ N = 'machineKey con apici singoli'; T = ('decryption' + "Key = '" + $hex + "'"); E = 'MACHINE_KEY' },
        @{ N = 'machineKey dentro HTML'; T = ('validation' + 'Key=&quot;' + $hex.ToLowerInvariant() + '&quot;'); E = 'MACHINE_KEY' },
        @{ N = 'token eBay in XML con prefisso'; T = ('<e:eBayAuth' + 'Token xmlns:e="u">' + ('v1.1x' * 12) + '</e:eBayAuthToken>'); E = 'EBAY_AUTH_TOKEN' },
        @{ N = 'token eBay in una costante VB'; T = ('Const T As String = ' + $q + $tok + $q); E = 'EBAY_TOKEN' },
        @{ N = 'chiave privata PEM'; T = ($pem + "`n" + ('MIIE' * 16)); E = 'PRIVATE_KEY' },
        @{ N = 'machineKey in una stringa VB'; T = ('validation' + 'Key=' + $q + $q + $hex + $q + $q); E = 'MACHINE_KEY' },
        @{ N = 'token eBay OAuth'; T = ('v^1.' + '1#i^1#' + ('x9Yz' * 20)); E = 'EBAY_TOKEN' },
        @{ N = 'chiave privata PEM cifrata'; T = ($pem + "`nProc-Type: 4,ENCRYPTED`nDEK-Info: AES-128-CBC,00`n`n" + ('MIIE' * 16)); E = 'PRIVATE_KEY' },
        @{ N = 'machineKey in un file a parte'; T = '<machineKey configSource="machineKey.config" />'; E = '' },
        @{ N = 'machineKey automatica'; T = ('<machineKey validation' + 'Key=' + $q + 'AutoGenerate,IsolateApps' + $q + ' />'); E = '' },
        @{ N = 'nome del nodo citato nel codice'; T = 'root.getElementsByTagName("eBayAuthToken").Item(0).innerText'; E = '' },
        @{ N = 'token eBay vuoto'; T = '<eBayAuthToken></eBayAuthToken>'; E = '' }
    )
    foreach ($case in $cases) {
        $got = (Find-SecretKinds $case.T) -join ','
        if ($got -ceq $case.E) { Write-Host ('  ok   caso: ' + $case.N) } else { $fails.Add('caso ' + $case.N); Write-Host ('  FAIL caso ' + $case.N + ': atteso [' + $case.E + '], trovato [' + $got + ']') }
    }
    # UTF-16 con BOM: letto per davvero da disco.
    $tmp = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($tmp, $cases[0].T, [Text.Encoding]::Unicode)
        if (((Find-SecretKinds (Read-RepoText $tmp)) -join ',') -ceq 'MACHINE_KEY') { Write-Host '  ok   caso: file UTF-16' } else { $fails.Add('caso file UTF-16'); Write-Host '  FAIL caso file UTF-16' }
    } finally { [IO.File]::Delete($tmp) }
}

if ($fails.Count -gt 0) { Write-Host ('REPO_SECRET_FILES FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'REPO_SECRET_FILES PASS'
exit 0
