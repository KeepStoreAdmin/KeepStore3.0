[CmdletBinding()]
param([switch]$SkipMutants, [switch]$UnitOnly)

# META-CAPI-1C - script che deposita il token della Conversions API di Meta (Tools\Set-KeepStoreMetaConversionsToken.ps1) e ponte Tools\KeepStoreMetaConversionsTokenBridge.vb.
# (A) prova unitaria in questa cartella (DPAPI vero in una cartella temporanea, ACL simulate in memoria perche la prova gira senza diritti di amministratore, inventario dei pool finto).
# (B) controlli sul sorgente. (C) mutanti: copia dei file in una cartella temporanea, mutazione, (A) rieseguita in un processo nuovo con -UnitOnly.
# Nessuna rete, nessun database, nessun IIS. Solo valori sintetici. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding($false)
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok ' + $name) } else { Add-Failure $name } }
function Get-Code([scriptblock]$action) {
    try { & $action | Out-Null; return 'NO_ERROR' } catch { return [string]$_.Exception.Message }
}

function Invoke-Unit {
    $script:tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsMetaCapiProv-' + [Guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($script:tmp) | Out-Null
    try {
        # --- caricamento: lo script si carica con dot-source senza eseguire nulla; i mattoni dell'e-mail in un modulo isolato ---
        . (Join-Path $PSScriptRoot 'Set-KeepStoreMetaConversionsToken.ps1') -AziendaId 1 -PixelId '1234567890'
        $ErrorActionPreference = 'Stop'
        $AziendaId = 73; $ApplicationPoolName = @('PoolDiProva'); $ApplicationRoot = 'C:\non-toccare'
        Import-MetaCapiEmailHelpers
        Check ($AziendaId -eq 73 -and $ApplicationPoolName[0] -eq 'PoolDiProva' -and $ApplicationRoot -eq 'C:\non-toccare') 'caricamento dei mattoni e-mail isolato: parametri del chiamante invariati'
        Check ($null -ne (Get-Command Get-ApplicationDatabaseIdentity -ErrorAction SilentlyContinue) -and $null -eq (Get-Command Write-CredentialEnvelopeAtomic -ErrorAction SilentlyContinue) -and $null -eq (Get-Command New-ProtectedFileAcl -ErrorAction SilentlyContinue)) 'solo identita, pool, amministratore e prompt esportati (ACL e scrittura dell''e-mail no)'
        Import-MetaCapiBridge $root
        Check ([KeepStoreMetaConversionsTokenBridge]::DefaultRoot() -eq 'C:\ProgramData\KeepStore\MetaConversions' -and [KeepStoreMetaConversionsTokenBridge]::ConnectionStringName() -eq 'EntropicConnectionString') 'radice e connessione prese dal lettore del sito'

        # --- parita dell'identita del database: script (lettore di web.config) contro la classe del sito ---
        $resolver = [IO.File]::ReadAllText((Join-Path $root 'App_Code\TenantEmailTransportProfileResolver.vb'), $utf8)
        $start = $resolver.IndexOf('Public NotInheritable Class EmailDatabaseIdentityProvider')
        $end = $resolver.IndexOf('End Class', $start) + 'End Class'.Length
        $cls = $resolver.Substring($start, $end - $start).Replace('Public NotInheritable Class EmailDatabaseIdentityProvider', 'Public NotInheritable Class ProbeSiteDatabaseIdentity').Replace("    Implements IEmailDatabaseIdentityProvider`r`n", '').Replace("    Implements IEmailDatabaseIdentityProvider`n", '').Replace(' Implements IEmailDatabaseIdentityProvider.GetIdentity', '')
        if (-not ('ProbeSiteDatabaseIdentity' -as [type])) {
            Add-Type -Language VisualBasic -ReferencedAssemblies @((Join-Path $root 'bin\MySql.Data.dll'), 'System.Data.dll') -TypeDefinition ("Imports System`r`nImports System.Globalization`r`nImports System.Security.Cryptography`r`nImports System.Text`r`nImports MySql.Data.MySqlClient`r`n" + $cls)
        }
        $site = New-Object ProbeSiteDatabaseIdentity
        $app = Join-Path $script:tmp 'app'
        [IO.Directory]::CreateDirectory($app) | Out-Null
        $parity = $true
        foreach ($cs in @('Server=fixture-a.invalid;Port=3306;Database=store_a;', 'Server=fixture-a.invalid;Database=store_a;', 'Database= Store_A ;Server=FIXTURE-A.INVALID;Port=3307;')) {
            $cfg = '<configuration><connectionStrings><clear/><add name="EntropicConnectionString" connectionString="' + $cs + '" providerName="MySql.Data.MySqlClient"/></connectionStrings></configuration>'
            [IO.File]::WriteAllText((Join-Path $app 'web.config'), $cfg)
            $ps = Get-ApplicationDatabaseIdentity $app ([KeepStoreMetaConversionsTokenBridge]::ConnectionStringName())
            if ($ps -cne $site.GetIdentity($cs) -or $ps -notmatch '^[0-9a-f]{64}$') { $parity = $false }
        }
        Check $parity 'identita del database uguale fra script e sito (porta presente e assente, maiuscole e spazi)'
        $identity = $site.GetIdentity('Server=fixture-a.invalid;Port=3306;Database=store_a;')

        # --- regola del token (UNA sola, quella del lettore, tramite il ponte) ---
        $ascii = [Text.Encoding]::ASCII
        $okRule = [KeepStoreMetaConversionsTokenBridge]::IsValidTokenBytes($ascii.GetBytes(('a' * 20))) -and [KeepStoreMetaConversionsTokenBridge]::IsValidTokenBytes($ascii.GetBytes(('a' * 1024)))
        $badRule = $false
        foreach ($b in @($ascii.GetBytes(('a' * 19)), $ascii.GetBytes(('a' * 1025)), $ascii.GetBytes(('a' * 20) + ' x'), $ascii.GetBytes(('a' * 20) + "`n"), [byte[]](@(97) * 20 + @(0)), $utf8.GetBytes(('a' * 20) + [char]0xE8), [byte[]](@(97) * 20 + @(255)), [byte[]]@())) {
            if ([KeepStoreMetaConversionsTokenBridge]::IsValidTokenBytes($b)) { $badRule = $true }
        }
        Check ($okRule -and -not $badRule) 'regola del token: 20 e 1024 caratteri ammessi; 19, 1025, spazio, a capo, NUL, accenti, byte non UTF-8 e vuoto rifiutati'
        Check (-not [KeepStoreMetaConversionsTokenBridge]::IsValidPixelId('0123456789') -and [KeepStoreMetaConversionsTokenBridge]::IsValidPixelId('1234567890')) 'pixel con la regola del sito'

        # --- modello delle ACL ---
        $me = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $fa = New-MetaCapiFileAcl @($me)
        $poolRule = @($fa.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) | Where-Object { $_.IdentityReference.Value -eq $me })
        Check ((Test-MetaCapiFileAcl $fa @($me)) -and $poolRule.Count -eq 1 -and [int]$poolRule[0].FileSystemRights -eq 0x120089 -and $fa.AreAccessRulesProtected -and $fa.GetOwner([Security.Principal.SecurityIdentifier]).Value -eq 'S-1-5-32-544') 'file: Amministratori e SYSTEM controllo completo, pool solo lettura (0x120089), protetta, proprietario Amministratori'
        $wide = New-MetaCapiFileAcl @($me)
        $wide.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier($me)), [Security.AccessControl.FileSystemRights]::FullControl, [Security.AccessControl.AccessControlType]::Allow)))
        $open = New-MetaCapiFileAcl @($me); $open.SetAccessRuleProtection($false, $true)
        $owner = New-MetaCapiFileAcl @($me); $owner.SetOwner((New-Object Security.Principal.SecurityIdentifier($me)))
        Check (-not (Test-MetaCapiFileAcl $wide @($me)) -and -not (Test-MetaCapiFileAcl $open @($me)) -and -not (Test-MetaCapiFileAcl $owner @($me)) -and -not (Test-MetaCapiFileAcl $fa @('S-1-5-21-1-2-3-1001'))) 'file: pool con piu diritti, ereditarieta, proprietario diverso o pool diverso = ACL non conforme'
        $da = New-MetaCapiDirectoryAcl
        $daPool = New-MetaCapiDirectoryAcl
        $daPool.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier($me)), [Security.AccessControl.FileSystemRights]::ReadAndExecute, [Security.AccessControl.AccessControlType]::Allow)))
        Check ((Test-MetaCapiDirectoryAcl $da) -and -not (Test-MetaCapiDirectoryAcl $daPool) -and @($da.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])).Count -eq 2) 'cartelle: solo Amministratori e SYSTEM, nessuna voce per i pool'

        # --- scelta dei pool (inventario finto) ---
        $appRoot = 'C:\inetpub\shop'
        $inv = @(
            [pscustomobject]@{ Name = 'ShopA'; Sid = 'S-1-5-82-1-2-3-4-5'; PhysicalPaths = @('C:\inetpub\shop\') },
            [pscustomobject]@{ Name = 'ShopB'; Sid = 'S-1-5-82-9-9-9-9-9'; PhysicalPaths = @('C:\inetpub\other') },
            [pscustomobject]@{ Name = 'Sys'; Sid = 'S-1-5-18'; PhysicalPaths = @('C:\inetpub\shop') },
            [pscustomobject]@{ Name = 'UserA'; Sid = 'S-1-5-21-1-2-3-1001'; PhysicalPaths = @('C:\inetpub\shop') },
            [pscustomobject]@{ Name = 'UserA2'; Sid = 'S-1-5-21-1-2-3-1001'; PhysicalPaths = @('C:\inetpub\other') })
        $sel = @(Resolve-MetaCapiPoolSids $inv @('ShopA') $appRoot)
        Check ($sel.Count -eq 1 -and $sel[0] -eq 'S-1-5-82-1-2-3-4-5') 'pool: identita propria, applicazione con lo stesso percorso = ammesso'
        Check ((Get-Code { Resolve-MetaCapiPoolSids $inv @('ShopB') $appRoot }) -eq 'META_CAPI_POOL_APPLICATION_MISMATCH') 'pool di un''altra applicazione rifiutato'
        Check ((Get-Code { Resolve-MetaCapiPoolSids $inv @('Sys') $appRoot }) -eq 'META_CAPI_POOL_IDENTITY_NOT_ISOLATED') 'pool LocalSystem rifiutato'
        Check ((Get-Code { Resolve-MetaCapiPoolSids $inv @('UserA') $appRoot }) -eq 'META_CAPI_POOL_IDENTITY_SHARED') 'stesso account usato da un pool non elencato rifiutato'
        Check ((Get-Code { Resolve-MetaCapiPoolSids $inv @('Nessuno') $appRoot }) -eq 'META_CAPI_POOL_NOT_FOUND' -and (Get-Code { Resolve-MetaCapiPoolSids $inv @() $appRoot }) -eq 'META_CAPI_POOL_REQUIRED') 'pool assente o elenco vuoto rifiutati'
        $inv2 = @($inv) + @([pscustomobject]@{ Name = 'Strano'; Sid = $null; PhysicalPaths = @() })
        Check ((Get-Code { Resolve-MetaCapiPoolSids $inv2 @('ShopA') $appRoot }) -eq 'META_CAPI_POOL_INVENTORY_INCOMPLETE') 'inventario con un pool non risolto = rifiuto'

        # --- scrittura con DPAPI vero, ACL in memoria ---
        $store = @{}
        $io = @{
            SetFile = { param($p, $a) $store[$p] = $a }.GetNewClosure()
            GetFile = { param($p) $store[$p] }.GetNewClosure()
            SetDirectory = { param($p, $a) $store[$p] = $a }.GetNewClosure()
            GetDirectory = { param($p) $store[$p] }.GetNewClosure()
        }
        $base = Join-Path $script:tmp 'pd'
        $depRoot = Join-Path $base 'MetaConversions'
        $web = Join-Path $script:tmp 'web'
        [IO.Directory]::CreateDirectory($base) | Out-Null
        [IO.Directory]::CreateDirectory($web) | Out-Null
        $pools = @($me)
        $tokenA = $ascii.GetBytes('EAAB-synthetic-token-AAAAAAAA')
        $tokenB = $ascii.GetBytes('EAAB-synthetic-token-BBBBBBBB')
        $file = [KeepStoreMetaConversionsTokenBridge]::BuildPath($depRoot, $identity, 1, '1234567890')
        function Get-StoredToken([string]$path) {
            Add-Type -AssemblyName System.Security
            $env = [IO.File]::ReadAllBytes($path)
            if ($ascii.GetString($env, 0, 8) -ne 'KSMCAPI1') { return '<header>' }
            $sha = [Security.Cryptography.SHA256]::Create()
            $ent = $sha.ComputeHash($utf8.GetBytes('KeepStore.MetaConversionsToken.v1|' + $identity + '|1|1234567890'))
            $body = New-Object byte[] ($env.Length - 8); [Buffer]::BlockCopy($env, 8, $body, 0, $body.Length)
            return $ascii.GetString([Security.Cryptography.ProtectedData]::Unprotect($body, $ent, [Security.Cryptography.DataProtectionScope]::LocalMachine))
        }
        Check ((Get-Code { Write-MetaCapiToken $depRoot $web $identity 1 '1234567890' $tokenA $pools $false $io }) -eq 'NO_ERROR') 'prima scrittura riuscita'
        Check ((Get-StoredToken $file) -eq 'EAAB-synthetic-token-AAAAAAAA' -and [KeepStoreMetaConversionsTokenBridge]::ReadState($depRoot, $web, $identity, 1, '1234567890') -eq 'FOUND') 'file nel formato del sito: header KSMCAPI1, entropia etichetta|contesto, letto dal lettore del sito (FOUND)'
        Check ((Test-MetaCapiFileAcl $store[$file] $pools) -and (Test-MetaCapiDirectoryAcl $store[$depRoot]) -and (Test-MetaCapiDirectoryAcl $store[(Split-Path -Parent $file)])) 'ACL applicate: file solo lettura al pool, cartelle senza pool'
        Check ([KeepStoreMetaConversionsTokenBridge]::ReadState($depRoot, $web, $identity, 2, '1234567890') -eq 'MISSING' -and [KeepStoreMetaConversionsTokenBridge]::ReadState($depRoot, $web, $identity, 1, '1234567891') -eq 'MISSING') 'altra azienda o altro pixel: nessun token'
        Check ((Get-Code { Write-MetaCapiToken $depRoot $web $identity 1 '1234567890' $ascii.GetBytes('corto') $pools $false $io }) -eq 'META_CAPI_TOKEN_INVALID' -and (Get-StoredToken $file) -eq 'EAAB-synthetic-token-AAAAAAAA') 'token non valido: rifiutato prima di scrivere, token precedente intatto'
        Check ((Get-Code { Write-MetaCapiToken $depRoot $web $identity 1 '1234567890' $tokenB @($me, 'S-1-5-82-1-2-3-4-5') $false $io }) -eq 'META_CAPI_POOL_SET_CHANGED' -and (Get-StoredToken $file) -eq 'EAAB-synthetic-token-AAAAAAAA') 'insieme dei pool diverso senza -ReplacePoolSet: rifiutato'
        # verifica dopo la scrittura che fallisce: il vecchio token torna al suo posto
        $cnt = @{ n = 0 }
        $badIo = $io.Clone()
        $badIo.GetFile = { param($p) $cnt.n++; if ($cnt.n -eq 1 -and $store.ContainsKey($p)) { return $store[$p] }; New-Object Security.AccessControl.FileSecurity }.GetNewClosure()
        $alwaysBadIo = $io.Clone()
        $alwaysBadIo.GetFile = { param($p) New-Object Security.AccessControl.FileSecurity }
        Check ((Get-Code { Write-MetaCapiToken $depRoot $web $identity 1 '1234567890' $tokenB $pools $false $badIo }) -eq 'META_CAPI_VERIFY_FAILED_RESTORED' -and (Get-StoredToken $file) -eq 'EAAB-synthetic-token-AAAAAAAA') 'verifica fallita: token precedente ripristinato'
        $leftovers = @(Get-ChildItem -LiteralPath (Split-Path -Parent $file) -File | Where-Object { $_.Name -ne '1234567890.bin' })
        Check ($leftovers.Count -eq 0) 'nessun residuo .tmp o .bak dopo il ripristino'
        [IO.File]::WriteAllBytes($file + '.vecchio.tmp', [byte[]](1, 2, 3)); [IO.File]::WriteAllBytes($file + '.vecchio.bak', [byte[]](1, 2, 3))
        Check ((Get-Code { Write-MetaCapiToken $depRoot $web $identity 1 '1234567890' $tokenB $pools $false $io }) -eq 'NO_ERROR' -and (Get-StoredToken $file) -eq 'EAAB-synthetic-token-BBBBBBBB') 'sostituzione riuscita'
        $leftovers = @(Get-ChildItem -LiteralPath (Split-Path -Parent $file) -File | Where-Object { $_.Name -ne '1234567890.bin' })
        Check ($leftovers.Count -eq 0) 'residui di esecuzioni precedenti cancellati dopo il successo'
        Check ((Get-Code { Write-MetaCapiToken $depRoot $web $identity 1 '1234567890' $tokenA @($me, 'S-1-5-82-1-2-3-4-5') $true $io }) -eq 'NO_ERROR' -and (Test-MetaCapiFileAcl $store[$file] @($me, 'S-1-5-82-1-2-3-4-5'))) 'insieme dei pool cambiato con -ReplacePoolSet'
        $newFile = [KeepStoreMetaConversionsTokenBridge]::BuildPath($depRoot, $identity, 1, '1234567899')
        Check ((Get-Code { Write-MetaCapiToken $depRoot $web $identity 1 '1234567899' $tokenA $pools $false $alwaysBadIo }) -eq 'META_CAPI_VERIFY_FAILED_REMOVED' -and -not (Test-Path -LiteralPath $newFile)) 'verifica fallita su un file nuovo: file tolto'
        Check ((Get-Code { Write-MetaCapiToken (Join-Path $web 'MetaConversions') $web $identity 1 '1234567890' $tokenA $pools $false $io }) -eq 'META_CAPI_ROOT_INSIDE_WEBROOT') 'radice dentro la webroot rifiutata'
        # radice esistente, con figli e con un'ACL non conforme: revisione richiesta
        $other = Join-Path $script:tmp 'pd2'
        $otherRoot = Join-Path $other 'MetaConversions'
        [IO.Directory]::CreateDirectory($otherRoot) | Out-Null
        [IO.File]::WriteAllText((Join-Path $otherRoot 'altro.txt'), 'x')
        Check ((Get-Code { Write-MetaCapiToken $otherRoot $web $identity 1 '1234567890' $tokenA $pools $false $io }) -eq 'META_CAPI_ROOT_ACL_REVIEW_REQUIRED') 'radice gia popolata con ACL diversa: revisione richiesta'
        # collegamento (junction) nel percorso: rifiutato, nulla scritto nella destinazione
        $jBase = Join-Path $script:tmp 'pd3'
        $jRoot = Join-Path $jBase 'MetaConversions'
        $target = Join-Path $script:tmp 'altrove'
        [IO.Directory]::CreateDirectory($jRoot) | Out-Null
        [IO.Directory]::CreateDirectory($target) | Out-Null
        $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        & cmd.exe /c mklink /J (Join-Path $jRoot $identity) $target 2>&1 | Out-Null
        $ErrorActionPreference = $prev
        $io[ 'SetDirectory' ].Invoke($jRoot, (New-MetaCapiDirectoryAcl)) | Out-Null
        Check ((Get-Code { Write-MetaCapiToken $jRoot $web $identity 1 '1234567890' $tokenA $pools $false $io }) -eq 'META_CAPI_REPARSE_POINT' -and @(Get-ChildItem -LiteralPath $target -Recurse -Force).Count -eq 0) 'collegamento nel percorso: rifiutato, nessuna scrittura altrove'

        # --- solo verifica e rimozione ---
        $fresh = Join-Path (Join-Path $script:tmp 'pd4') 'MetaConversions'
        Check ((Get-MetaCapiTokenCheck $fresh $web $identity 1 '1234567890' $pools $io) -eq 'MISSING' -and -not (Test-Path -LiteralPath $fresh)) 'solo verifica: mancante, nessuna cartella creata'
        Check ((Get-MetaCapiTokenCheck $depRoot $web $identity 1 '1234567890' @($me, 'S-1-5-82-1-2-3-4-5') $io) -eq 'FOUND') 'solo verifica: trovato con ACL conforme'
        Check ((Get-MetaCapiTokenCheck $depRoot $web $identity 1 '1234567890' $pools $io) -eq 'ACL_MISMATCH') 'solo verifica: pool diversi = ACL non conforme'
        $saved = [IO.File]::ReadAllBytes($file)
        [IO.File]::WriteAllBytes($file, [byte[]](75, 83, 77, 67, 65, 80, 73, 49, 1, 2, 3))
        Check ((Get-MetaCapiTokenCheck $depRoot $web $identity 1 '1234567890' @($me, 'S-1-5-82-1-2-3-4-5') $io) -eq 'INVALID') 'solo verifica: file rovinato = non valido'
        [IO.File]::WriteAllBytes($file, $saved)
        [IO.File]::WriteAllBytes($file + '.x.bak', [byte[]](1))
        Check ((Remove-MetaCapiToken $depRoot $identity 1 '1234567890') -eq 'REMOVED' -and -not (Test-Path -LiteralPath $file) -and -not (Test-Path -LiteralPath ($file + '.x.bak'))) 'rimozione: file e residui tolti'
        Check ((Remove-MetaCapiToken $depRoot $identity 1 '1234567890') -eq 'ABSENT') 'rimozione ripetuta: assente'
        Check ((Get-Code { Remove-MetaCapiToken $jRoot $identity 1 '1234567890' }) -eq 'META_CAPI_REPARSE_POINT') 'rimozione attraverso un collegamento rifiutata'
    } finally {
        if ($script:tmp -and (Test-Path -LiteralPath $script:tmp)) {
            $j = Join-Path (Join-Path (Join-Path $script:tmp 'pd3') 'MetaConversions') '*'
            Get-ChildItem -Path $j -Force -ErrorAction SilentlyContinue | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint } | ForEach-Object { [IO.Directory]::Delete($_.FullName) }
            Remove-Item -LiteralPath $script:tmp -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-SourceFailures([string]$scriptText, [string]$senderText, [string]$readerText) {
    $f = New-Object System.Collections.Generic.List[string]
    $paramBlock = $scriptText.Substring(0, $scriptText.IndexOf(')' + "`n" + "`n"))
    foreach ($bad in @('CredentialRoot', 'ConnectionStringName', 'Token', 'Secret', 'Password')) { if ($paramBlock -match ('\$' + $bad)) { $f.Add('parametro vietato: ' + $bad) } }
    if (([regex]::Matches($scriptText, 'Read-Host [^\n]*-AsSecureString')).Count -ne 2) { $f.Add('servono due prompt mascherati') }
    if ($scriptText -match 'Read-Host (?![^\n]*-AsSecureString)') { $f.Add('prompt non mascherato') }
    if ($scriptText -notmatch '\[KeepStoreMetaConversionsTokenBridge\]::DefaultRoot\(\)' -or $scriptText -notmatch '\[KeepStoreMetaConversionsTokenBridge\]::ConnectionStringName\(\)') { $f.Add('radice o connessione non prese dal lettore') }
    if ($scriptText -match '(?i)(Write-Host|Write-Output|WriteLine)[^\n]*(\$tokenBytes|\$first|\$second|\$envelope)') { $f.Add('il token puo finire nell''output') }
    if ($scriptText -match 'ProtectedData') { $f.Add('DPAPI fuori dal nucleo') }
    if ($senderText -notmatch 'ConfigurationManager\.ConnectionStrings\(KeepStoreMetaConversionsCredential\.ConnectionStringName\)') { $f.Add('il sito non usa la costante della connessione') }
    if ($readerText -notmatch 'Return CheckEnvelope\(envelope, databaseIdentity, companyId, pixelId, token\)') { $f.Add('il lettore non usa CheckEnvelope') }
    if (([regex]::Matches($readerText, 'TokenRegex\.IsMatch')).Count -ne 1) { $f.Add('regola del token applicata in piu punti') }
    return $f
}

$isChild = $UnitOnly.IsPresent
if ($isChild) {
    Invoke-Unit
    if ($failures.Count -gt 0) { exit 1 } else { exit 0 }
}

Write-Host '(A) prova unitaria'
$prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
$out = @(& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File (Join-Path $PSScriptRoot 'Test-MetaConversionsTokenProvisioning.ps1') -UnitOnly 2>&1 | ForEach-Object { [string]$_ })
$code = $LASTEXITCODE
$ErrorActionPreference = $prev
foreach ($l in $out) { Write-Host $l }
if ($code -ne 0) { Add-Failure ('prova unitaria: uscita ' + $code) }

Write-Host '(B) sorgente'
function Read-Text([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $root $rel), $utf8)).Replace("`r`n", "`n") }
$src = @{ script = (Read-Text 'Tools\Set-KeepStoreMetaConversionsToken.ps1'); bridge = (Read-Text 'Tools\KeepStoreMetaConversionsTokenBridge.vb'); reader = (Read-Text 'App_Code\KeepStoreMetaConversions.vb'); sender = (Read-Text 'App_Code\KeepStoreMetaConversionsSender.vb') }
foreach ($x in @(Get-SourceFailures $src.script $src.sender $src.reader)) { Add-Failure $x }
if ($failures.Count -eq 0) { Write-Host '  ok   sorgente' }

$mutants = @(
    @('pool-controllo-completo', 'script', '[Security.AccessControl.FileSystemRights]0x120089', '[Security.AccessControl.FileSystemRights]::FullControl'),
    @('file-ereditato', 'script', "    `$acl.SetAccessRuleProtection(`$true, `$false)`n    `$acl.SetOwner((New-Object Security.Principal.SecurityIdentifier(`$OwnerSid)))`n    foreach (`$s in @('S-1-5-32-544', 'S-1-5-18'))", "    `$acl.SetAccessRuleProtection(`$false, `$true)`n    `$acl.SetOwner((New-Object Security.Principal.SecurityIdentifier(`$OwnerSid)))`n    foreach (`$s in @('S-1-5-32-544', 'S-1-5-18'))"),
    @('ripristino-tolto', 'script', '[IO.File]::Replace($bak, $path, [NullString]::Value)', '[IO.File]::Delete($bak)'),
    @('backup-cancellato-prima-della-verifica', 'script', "        `$replaced = `$true`n", "        `$replaced = `$true`n        if (`$bak -and (Test-Path -LiteralPath `$bak)) { [IO.File]::Delete(`$bak); `$bak = `$null }`n"),
    @('regola-non-controllata', 'script', "    if (-not [KeepStoreMetaConversionsTokenBridge]::IsValidTokenBytes(`$TokenBytes)) { throw 'META_CAPI_TOKEN_INVALID' }`n", ''),
    @('pool-condiviso-ammesso', 'script', "        if (@(`$Inventory | Where-Object { `$_.Sid -eq `$item.Sid -and `$wanted -notcontains `$_.Name }).Count -gt 0) { throw 'META_CAPI_POOL_IDENTITY_SHARED' }`n", ''),
    @('localsystem-ammesso', 'script', "'^S-1-5-(82|21)-'", "'^S-1-5-'"),
    @('applicazione-non-controllata', 'script', "        if (-not (`$paths -contains `$appFull)) { throw 'META_CAPI_POOL_APPLICATION_MISMATCH' }`n", ''),
    @('insieme-pool-ignorato', 'script', "if (-not `$ReplacePoolSet -and -not (Test-MetaCapiSameSet", "if (`$false -and -not (Test-MetaCapiSameSet"),
    @('collegamenti-ammessi', 'script', "            if (`$item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'META_CAPI_REPARSE_POINT' }`n", ''),
    @('checkonly-crea', 'script', "function Get-MetaCapiTokenCheck([string]`$Root, [string]`$WebRoot, [string]`$Identity, [int]`$CompanyId, [string]`$PixelId, [string[]]`$PoolSids, `$AclIo) {`n", "function Get-MetaCapiTokenCheck([string]`$Root, [string]`$WebRoot, [string]`$Identity, [int]`$CompanyId, [string]`$PixelId, [string[]]`$PoolSids, `$AclIo) {`n    [IO.Directory]::CreateDirectory(`$Root) | Out-Null`n"),
    @('revisione-radice-saltata', 'script', "        if (`$hasChildren) { throw 'META_CAPI_ROOT_ACL_REVIEW_REQUIRED' }`n", ''),
    @('residui-lasciati', 'script', "    Remove-MetaCapiResidue `$path`n    return 'CONFIGURED'", "    return 'CONFIGURED'"),
    @('radice-da-parametro', 'script', "    [string]`$ApplicationRoot = (Split-Path -Parent `$PSScriptRoot),", "    [string]`$ApplicationRoot = (Split-Path -Parent `$PSScriptRoot),`n    [string]`$CredentialRoot = 'C:\ProgramData\KeepStore\MetaConversions',"),
    @('regola-duplicata-nel-ponte', 'bridge', 'Return KeepStoreMetaConversionsCredential.IsValidTokenText(text)', 'Return text.Length >= 1'),
    @('lettore-senza-regola', 'reader', "        Return text IsNot Nothing AndAlso TokenRegex.IsMatch(text)", "        Return text IsNot Nothing"),
    @('sito-connessione-letterale', 'sender', 'ConfigurationManager.ConnectionStrings(KeepStoreMetaConversionsCredential.ConnectionStringName)', 'ConfigurationManager.ConnectionStrings("EntropicConnectionString")')
)
$files = @{ script = 'Tools\Set-KeepStoreMetaConversionsToken.ps1'; bridge = 'Tools\KeepStoreMetaConversionsTokenBridge.vb'; reader = 'App_Code\KeepStoreMetaConversions.vb'; sender = 'App_Code\KeepStoreMetaConversionsSender.vb' }
$copyList = @('Tools\Set-KeepStoreMetaConversionsToken.ps1', 'Tools\KeepStoreMetaConversionsTokenBridge.vb', 'Tools\Test-MetaConversionsTokenProvisioning.ps1', 'Tools\Set-EmailTransportCredential.ps1', 'Tools\Import-KeepStoreConfigurationReader.ps1', 'Tools\KeepStoreConfigurationReader.vb',
    'App_Code\KeepStoreDpapiSecretDeposit.vb', 'App_Code\KeepStoreContentSecurityPolicy.vb', 'App_Code\KeepStoreConsent.vb', 'App_Code\KeepStoreMetaPixel.vb', 'App_Code\KeepStoreMetaConversions.vb', 'App_Code\KeepStoreMetaConversionsSender.vb', 'App_Code\TenantEmailTransportProfileResolver.vb', 'bin\MySql.Data.dll')
if (-not $SkipMutants -and $failures.Count -eq 0) {
    Write-Host '(C) mutanti'
    $killed = 0
    # controllo: la copia SENZA mutazione deve passare, altrimenti ogni uccisione sarebbe falsa
    $mutants = @(, @('controllo-senza-mutazione', 'script', '$ErrorActionPreference = ''Stop''', '$ErrorActionPreference = ''Stop''')) + $mutants
    foreach ($m in $mutants) {
        $name = $m[0]; $key = $m[1]; $find = $m[2]; $rep = $m[3]
        if (-not $src[$key].Contains($find)) { Add-Failure ('mutante ' + $name + ': testo da mutare non trovato'); continue }
        $mut = $src[$key].Replace($find, $rep)
        $dead = $false
        $sf = @(Get-SourceFailures $(if ($key -eq 'script') { $mut } else { $src.script }) $(if ($key -eq 'sender') { $mut } else { $src.sender }) $(if ($key -eq 'reader') { $mut } else { $src.reader }))
        if ($sf.Count -gt 0) { $dead = $true }
        if (-not $dead -and $key -ne 'sender') {
            $mroot = Join-Path ([IO.Path]::GetTempPath()) ('KsMetaCapiMut-' + [Guid]::NewGuid().ToString('N'))
            try {
                foreach ($rel in $copyList) {
                    $dst = Join-Path $mroot $rel
                    [IO.Directory]::CreateDirectory((Split-Path -Parent $dst)) | Out-Null
                    Copy-Item -LiteralPath (Join-Path $root $rel) -Destination $dst
                }
                [IO.File]::WriteAllText((Join-Path $mroot $files[$key]), $mut.Replace("`n", "`r`n"), $utf8)
                $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
                $null = @(& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File (Join-Path $mroot 'Tools\Test-MetaConversionsTokenProvisioning.ps1') -UnitOnly 2>&1)
                $mcode = $LASTEXITCODE
                $ErrorActionPreference = $prev
                if ($mcode -ne 0) { $dead = $true }
            } finally { Remove-Item -LiteralPath $mroot -Recurse -Force -ErrorAction SilentlyContinue }
        }
        if ($name -eq 'controllo-senza-mutazione') {
            if ($dead) { Add-Failure 'la copia senza mutazione fallisce: uccisioni non attendibili'; break }
            Write-Host '  ok   copia senza mutazione verde'
            continue
        }
        if ($dead) { $killed++; Write-Host ('  ok   mutante ' + $name + ' ucciso') } else { Add-Failure ('mutante ' + $name + ' SOPRAVVISSUTO') }
    }
    Write-Host ('  mutanti uccisi ' + $killed + '/' + ($mutants.Count - 1))
}

if ($failures.Count -gt 0) { Write-Host ('META_CAPI_PROVISIONING FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'META_CAPI_PROVISIONING PASS'
