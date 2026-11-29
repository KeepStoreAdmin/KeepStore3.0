[CmdletBinding()]
param([switch]$SkipMutants)

# DPAPI-SECRET-CORE-1A - nucleo comune del deposito protetto dei segreti (App_Code\KeepStoreDpapiSecretDeposit.vb) e deposito e-mail che gli delega
# (App_Code\EmailCredentialStore.vb). (A) prova unitaria: nucleo + deposito + contratti + Tools\KeepStoreDpapiSecretDepositHarness.vb compilati con /optionstrict+.
# (B) prova incrociata con lo script di provisioning INVARIATO (Tools\Set-EmailTransportCredential.ps1, caricato con dot-source): entropia uguale ai vettori,
# envelope scritto da PowerShell letto dal VB, envelope scritto dal VB letto da PowerShell. (C) controlli sul sorgente. (D) mutanti: ognuno deve far fallire il collaudo.
# Solo valori sintetici in cartelle temporanee; DPAPI LocalMachine vero. Nessuna rete, nessun database. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path -Parent $PSScriptRoot
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $repo $rel), $utf8)).Replace("`r`n", "`n") }

$coreSrc = Read-Repo 'App_Code\KeepStoreDpapiSecretDeposit.vb'
$storeSrc = Read-Repo 'App_Code\EmailCredentialStore.vb'
$contractsPath = Join-Path $repo 'App_Code\TenantEmailTransportContracts.vb'
$harnessPath = Join-Path $PSScriptRoot 'KeepStoreDpapiSecretDepositHarness.vb'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsDpapiCoreTest-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }

function Build-Harness([string]$core, [string]$store) {
    $dir = Join-Path $tmp ([Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir | Out-Null
    $a = Join-Path $dir 'KeepStoreDpapiSecretDeposit.vb'; $b = Join-Path $dir 'EmailCredentialStore.vb'
    [IO.File]::WriteAllText($a, $core, $utf8); [IO.File]::WriteAllText($b, $store, $utf8)
    $exe = Join-Path $dir 'h.exe'
    $out = & $vbc /nologo /target:exe /optionstrict+ /main:KeepStoreDpapiSecretDepositHarness ('/out:' + $exe) /reference:System.dll /reference:System.Core.dll /reference:System.Security.dll /reference:System.Web.dll ('/reference:' + (Join-Path $repo 'Bin\MimeKit.dll')) $a $b $contractsPath $harnessPath 2>&1
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Compiled = $false; Exe = $null; Text = (@($out | Where-Object { [string]$_ -match 'error BC' }) -join "`n") } }
    return [pscustomobject]@{ Compiled = $true; Exe = $exe; Text = '' }
}

function Run-Unit([string]$exe) {
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $lines = @(& $exe 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    return [pscustomobject]@{ Fails = @($lines | Where-Object { $_ -like 'FAIL *' }); Code = $code; Lines = $lines }
}

function Get-SourceFailures([string]$core, [string]$store, [hashtable]$lists) {
    $f = New-Object System.Collections.Generic.List[string]
    if (-not $core.Contains('DataProtectionScope.LocalMachine') -or $core.Contains('CurrentUser')) { $f.Add('C1 il nucleo usa DPAPI LocalMachine e mai CurrentUser') }
    if ($core -match '(?m)^\s*Catch\s*$' -or $core -match 'Catch ex As Exception' -or ([regex]::Matches($core, 'Catch ex As CryptographicException')).Count -ne 1) { $f.Add('C2 il nucleo cattura solo CryptographicException, una volta') }
    if (-not $core.Contains('Return Create("KSEMAIL1", "KeepStore.EmailCredential.v1")')) { $f.Add('C3 il dominio e-mail ha header ed etichetta storici') }
    if ($store -match 'ProtectedData\.' -or $store -match 'KeepStore\.EmailCredential\.v1' -or $store -match 'KSEMAIL1') { $f.Add('C4 il deposito e-mail non contiene piu crittografia propria: delega al nucleo') }
    foreach ($g in @('KeepStoreDpapiSecretDomain.ForEmailCredential()', 'KeepStoreDpapiSecretDeposit.Unprotect(EmailDomain, envelope, Convert.ToString(credentialReference), clearBytes)',
                     'Return KeepStoreDpapiSecretDeposit.Protect(EmailDomain, secretBytes, credentialReference)', '"^dpapi-v1:', 'CREDENTIAL_FORMAT_INVALID', 'CREDENTIAL_DPAPI_INVALID', 'CREDENTIAL_PAYLOAD_INVALID',
                     'Catch ex As UnauthorizedAccessException', 'Catch ex As IOException')) {
        if (-not $store.Contains($g)) { $f.Add('C5 il deposito e-mail deve contenere: ' + $g) }
    }
    foreach ($k in $lists.Keys) { if (-not $lists[$k].Contains('App_Code\KeepStoreDpapiSecretDeposit.vb')) { $f.Add('C6 il nucleo manca nell elenco dei sorgenti di ' + $k) } }
    if (($core + $store) -match '(?i)taikun|webaffare|onsus') { $f.Add('C7 nessun cliente nel codice condiviso') }
    if ($core -match '[^\x00-\x7F]') { $f.Add('C8 nucleo solo ASCII') }
    return $f
}

function ConvertTo-HexText([byte[]]$bytes) { return (($bytes | ForEach-Object { $_.ToString('x2') }) -join '') }

$lists = @{}
foreach ($rel in @('Tools\Verify-EmailTransportConnection.ps1', 'Tools\Test-MultiProviderTenantEmailRuntimeCore.ps1', 'Tools\Test-EmailTransportConnectionVerifier.ps1', 'Tools\Test-KeepStoreTestIsolation.ps1')) { $lists[$rel] = Read-Repo $rel }

try {
    Write-Host '(A) prova unitaria'
    $h = Build-Harness $coreSrc $storeSrc
    if (-not $h.Compiled) { Add-Failure ('A0 il codice compila con il collaudo: ' + $h.Text) }
    else {
        $r = Run-Unit $h.Exe
        if ($r.Fails.Count -gt 0 -or $r.Code -ne 0) { foreach ($x in $r.Fails) { Add-Failure ('A1 ' + $x) }; if ($r.Fails.Count -eq 0) { Add-Failure ('A1 uscita ' + $r.Code + ' ' + ($r.Lines -join ' | ')) } }
        else { Write-Host ('  ok   A1 casi unitari: ' + (@($r.Lines | Where-Object { $_ -like 'ok *' }).Count)) }

        Write-Host '(B) prova incrociata con lo script di provisioning'
        $identity = 'ab' * 32
        $token = 'cd' * 16
        $reference = 'dpapi-v1:' + $identity + ':1:TRANSACTIONAL:' + $token
        $appRoot = Join-Path $tmp 'app'
        New-Item -ItemType Directory -Path $appRoot | Out-Null
        . (Join-Path $PSScriptRoot 'Set-EmailTransportCredential.ps1') -AziendaId 1 -Purpose 'TRANSACTIONAL' -ApplicationRoot $appRoot
        $ErrorActionPreference = 'Stop'
        if ((ConvertTo-HexText (Get-Entropy $reference)) -ne '686af790c7741026fcf7425fac67d61656d343e96f2c179073a43b8f8c4e303b') { Add-Failure 'B1 l entropia dello script coincide con il vettore storico' } else { Write-Host '  ok   B1 entropia dello script = vettore storico' }
        $root = Join-Path $tmp 'root'
        $web = Join-Path $tmp 'web'
        $credentialDir = Join-Path $root ($identity + '\1\TRANSACTIONAL')
        New-Item -ItemType Directory -Path $credentialDir -Force | Out-Null
        New-Item -ItemType Directory -Path $web -Force | Out-Null
        $secure = New-Object Security.SecureString
        foreach ($c in 'synthetic-ps-value'.ToCharArray()) { $secure.AppendChar($c) }
        $secure.MakeReadOnly()
        try { [IO.File]::WriteAllBytes((Join-Path $credentialDir ($token + '.bin')), (Protect-CredentialValue $secure $reference)) } finally { $secure.Dispose() }
        $expectedHex = ConvertTo-HexText ([Text.Encoding]::UTF8.GetBytes('synthetic-ps-value'))
        $line = @(& $h.Exe 'readfile' $root $web $reference $identity '1' 'TRANSACTIONAL' $expectedHex) -join ' '
        if ($line -ne 'STATE=Found/CREDENTIAL_FOUND MATCH=True') { Add-Failure ('B2 envelope scritto da PowerShell letto dal VB: ' + $line) } else { Write-Host '  ok   B2 PowerShell -> VB' }
        $vbFile = Join-Path $tmp 'vb.bin'
        $line = @(& $h.Exe 'protect' $reference (ConvertTo-HexText ([Text.Encoding]::UTF8.GetBytes('synthetic-vb-value'))) $vbFile) -join ' '
        $envelope = [IO.File]::ReadAllBytes($vbFile)
        $blob = New-Object byte[] ($envelope.Length - 8)
        [Buffer]::BlockCopy($envelope, 8, $blob, 0, $blob.Length)
        $clear = [Security.Cryptography.ProtectedData]::Unprotect($blob, (Get-Entropy $reference), [Security.Cryptography.DataProtectionScope]::LocalMachine)
        if ($line -ne 'PROTECTED' -or [Text.Encoding]::ASCII.GetString($envelope, 0, 8) -cne 'KSEMAIL1' -or [Text.Encoding]::UTF8.GetString($clear) -cne 'synthetic-vb-value') { Add-Failure 'B3 envelope scritto dal VB letto da PowerShell' } else { Write-Host '  ok   B3 VB -> PowerShell' }
        [Array]::Clear($clear, 0, $clear.Length)
    }

    Write-Host '(C) sorgente'
    $sf = @(Get-SourceFailures $coreSrc $storeSrc $lists)
    foreach ($x in $sf) { Add-Failure $x }
    if ($sf.Count -eq 0) { Write-Host '  ok   C controlli sul sorgente' }

    $mutants = @(
        @('entropia-senza-contesto', 'core', 'Encoding.UTF8.GetBytes(domain.Label & "|" & Convert.ToString(context))', 'Encoding.UTF8.GetBytes(domain.Label & "|")'),
        @('entropia-senza-etichetta', 'core', 'Encoding.UTF8.GetBytes(domain.Label & "|" & Convert.ToString(context))', 'Encoding.UTF8.GetBytes("KeepStore.EmailCredential.v1|" & Convert.ToString(context))'),
        @('separatore-cambiato', 'core', 'domain.Label & "|" & Convert.ToString(context)', 'domain.Label & ":" & Convert.ToString(context)'),
        @('contesto-normalizzato', 'core', '"|" & Convert.ToString(context))', '"|" & Convert.ToString(context).Trim())'),
        @('envelope-lungo-quanto-l-header', 'core', 'envelope.Length <= header.Length', 'envelope.Length < header.Length'),
        @('header-non-controllato', 'core', ' OrElse Not StartsWithHeader(envelope, header) Then', ' Then'),
        @('byte-zero-ammesso', 'core', ' OrElse Array.IndexOf(clear, CByte(0)) >= 0 Then', ' Then'),
        @('payload-vuoto-ammesso', 'core', 'If clear Is Nothing OrElse clear.Length = 0 OrElse', 'If clear Is Nothing OrElse'),
        @('cattura-tutto', 'core', 'Catch ex As CryptographicException', 'Catch'),
        @('dpapi-utente-corrente', 'core', 'DataProtectionScope.LocalMachine', 'DataProtectionScope.CurrentUser'),
        @('etichetta-email-cambiata', 'core', 'Return Create("KSEMAIL1", "KeepStore.EmailCredential.v1")', 'Return Create("KSEMAIL1", "KeepStore.EmailCredential.v2")'),
        @('header-email-cambiato', 'core', 'Return Create("KSEMAIL1", "KeepStore.EmailCredential.v1")', 'Return Create("KSEMAIL2", "KeepStore.EmailCredential.v1")'),
        @('etichetta-con-separatore', 'core', '"^KeepStore(\.[A-Za-z0-9]+)+\.v[0-9]+\z"', '"^KeepStore(\.[A-Za-z0-9|]+)+\.v[0-9]+\z"'),
        @('etichetta-senza-versione', 'core', '"^KeepStore(\.[A-Za-z0-9]+)+\.v[0-9]+\z"', '"^KeepStore(\.[A-Za-z0-9]+)+\z"'),
        @('header-di-qualunque-lunghezza', 'core', 'If header Is Nothing OrElse header.Length <> 8 Then', 'If header Is Nothing Then'),
        @('header-esposto-senza-copia', 'core', 'Return DirectCast(_header.Clone(), Byte())', 'Return _header'),
        @('buffer-condiviso', 'core', 'clearBytes = DirectCast(clear.Clone(), Byte())', 'clearBytes = clear'),
        @('segreto-vuoto-protetto', 'core', 'If secretBytes Is Nothing OrElse secretBytes.Length = 0 Then Throw New ArgumentException("DPAPI_SECRET_REQUIRED", "secretBytes")', ''),
        @('deposito-riferimento-normalizzato', 'store', 'KeepStoreDpapiSecretDeposit.Unprotect(EmailDomain, envelope, Convert.ToString(credentialReference), clearBytes)', 'KeepStoreDpapiSecretDeposit.Unprotect(EmailDomain, envelope, Convert.ToString(credentialReference).Trim(), clearBytes)'),
        @('deposito-codice-del-payload-sbagliato', 'store', 'result.Code = "CREDENTIAL_PAYLOAD_INVALID"', 'result.Code = "CREDENTIAL_FORMAT_INVALID"'),
        @('deposito-dpapi-come-formato', 'store', 'result.Code = "CREDENTIAL_DPAPI_INVALID"', 'result.Code = "CREDENTIAL_FORMAT_INVALID"'),
        @('deposito-senza-controllo-webroot', 'store', '        If Not IsRootOutsideWebApplication(_rootPath, _webRootPath) Then', '        If False Then')
    )
    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(D) mutanti'
        $killed = 0
        foreach ($m in $mutants) {
            $name = $m[0]; $file = $m[1]; $find = $m[2]; $rep = $m[3]
            $src = @{ core = $coreSrc; store = $storeSrc }
            if (-not $src[$file].Contains($find)) { Add-Failure ('mutante ' + $name + ': testo da mutare non trovato'); continue }
            $src[$file] = $src[$file].Replace($find, $rep)
            $dead = $false
            if (@(Get-SourceFailures $src['core'] $src['store'] $lists).Count -gt 0) { $dead = $true }
            if (-not $dead) {
                $mh = Build-Harness $src['core'] $src['store']
                if (-not $mh.Compiled) { Add-Failure ('mutante ' + $name + ' non compila (uccisione falsa): ' + $mh.Text); continue }
                $mr = Run-Unit $mh.Exe
                if ($mr.Fails.Count -gt 0 -or $mr.Code -ne 0) { $dead = $true }
            }
            if ($dead) { $killed++; Write-Host ('  ok   mutante ' + $name + ' ucciso') } else { Add-Failure ('mutante ' + $name + ' SOPRAVVISSUTO') }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $mutants.Count)
    }
}
finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($failures.Count -gt 0) { Write-Host ('DPAPI_SECRET_CORE FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'DPAPI_SECRET_CORE PASS'
