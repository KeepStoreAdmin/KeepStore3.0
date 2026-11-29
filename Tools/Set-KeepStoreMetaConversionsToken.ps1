[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateRange(1, 2147483647)][int]$AziendaId,
    [Parameter(Mandatory = $true)][string]$PixelId,
    [string[]]$ApplicationPoolName,
    [string]$ApplicationRoot = (Split-Path -Parent $PSScriptRoot),
    [switch]$CheckOnly,
    [switch]$Remove,
    [switch]$ReplacePoolSet
)

# META-CAPI-1C. Deposita, verifica o toglie il token della Conversions API di Meta per UNA azienda e UN pixel, nel formato che legge il sito
# (App_Code\KeepStoreMetaConversions.vb, compilato in memoria con Tools\KeepStoreMetaConversionsTokenBridge.vb: formato, contesto, percorso, radice,
# connessione e regola del token sono quelli del sito). Da amministratore, in Windows PowerShell 5.1, sul server dove gira il sito.
#   Deposito:      .\Set-KeepStoreMetaConversionsToken.ps1 -AziendaId 1 -PixelId 1234567890 -ApplicationPoolName KeepStoreSmoke   (il token si scrive due volte, mascherato)
#   Solo verifica: ... -CheckOnly      Rimozione: ... -Remove      Cambio dei pool: ... -ReplacePoolSet (con l'elenco completo dei pool)
# ACL: file = Amministratori e SYSTEM controllo completo + i pool indicati SOLO in lettura; cartelle = solo Amministratori e SYSTEM (il pool attraversa con il
# privilegio predefinito di attraversamento). Ogni pool deve avere un'identita propria e ospitare un'applicazione con percorso = ApplicationRoot.
# Esito su una riga META_CAPI_RESULT=<codice>; errori come META_CAPI_<codice> sull'errore standard. Il token non compare mai: ne a schermo, ne in argomenti, ne in file in chiaro.
# CONFIGURED = scritto, decifrabile e con ACL conforme; la lettura da parte di IIS si vede nel registro meta-capi del sito (TOKEN_MISSING / SENT_200).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

$script:MetaCapiPoolRights = [Security.AccessControl.FileSystemRights]0x120089
$script:MetaCapiAdminSids = @('S-1-5-32-544', 'S-1-5-18')

function Import-MetaCapiEmailHelpers {
    if (Get-Command Get-ApplicationDatabaseIdentity -ErrorAction SilentlyContinue) { return }
    $emailScript = Join-Path $PSScriptRoot 'Set-EmailTransportCredential.ps1'
    # Lo script e-mail si carica in un modulo a parte: il suo blocco param (azienda, pool, radice) non tocca le variabili di questo script.
    $module = New-Module -Name KeepStoreMetaCapiEmailHelpers -ArgumentList $emailScript -ScriptBlock {
        param([string]$EmailScriptPath)
        . $EmailScriptPath -AziendaId 1 -Purpose 'TRANSACTIONAL'
        Export-ModuleMember -Function Assert-Administrator, Get-ApplicationDatabaseIdentity, Get-ApplicationPoolIdentitySid, Convert-SecureValueToBytes, Test-SecureValuesEqual
    }
    Import-Module $module -Global -Force
}

function Import-MetaCapiBridge([string]$AppRoot) {
    if ('KeepStoreMetaConversionsTokenBridge' -as [type]) { return }
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5) { throw 'META_CAPI_WINDOWS_POWERSHELL_51_REQUIRED' }
    $provider = $null
    try {
        Add-Type -AssemblyName System.Web
        Add-Type -AssemblyName System.Security
        Add-Type -AssemblyName System.Configuration
        $files = @()
        foreach ($name in @('KeepStoreDpapiSecretDeposit', 'KeepStoreContentSecurityPolicy', 'KeepStoreConsent', 'KeepStoreMetaPixel', 'KeepStoreMetaConversions')) {
            $files += (Join-Path $AppRoot ('App_Code\' + $name + '.vb'))
        }
        $files += (Join-Path $PSScriptRoot 'KeepStoreMetaConversionsTokenBridge.vb')
        foreach ($f in $files) { if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw 'META_CAPI_SITE_CODE_MISSING' } }
        $provider = New-Object Microsoft.VisualBasic.VBCodeProvider
        $options = New-Object CodeDom.Compiler.CompilerParameters
        $options.GenerateInMemory = $true
        $options.CompilerOptions = '/optionexplicit+ /optionstrict+ /imports:Microsoft.VisualBasic,System,System.Collections.Generic'
        foreach ($reference in @('System.dll', 'System.Core.dll', 'System.Web.dll', 'System.Configuration.dll', 'System.Security.dll', 'Microsoft.VisualBasic.dll')) {
            [void]$options.ReferencedAssemblies.Add($reference)
        }
        $result = $provider.CompileAssemblyFromFile($options, [string[]]$files)
        if ($result.Errors.HasErrors) { throw 'META_CAPI_BRIDGE_COMPILATION_FAILED' }
        $null = $result.CompiledAssembly
    } catch {
        if ([string]$_.Exception.Message -match '^META_CAPI_[A-Z0-9_]+$') { throw }
        throw 'META_CAPI_BRIDGE_LOAD_FAILED'
    } finally {
        if ($provider) { $provider.Dispose() }
    }
}

function ConvertTo-MetaCapiFolder([string]$Value) {
    return [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Value)).TrimEnd([IO.Path]::DirectorySeparatorChar)
}

# Inventario di TUTTI i pool della macchina: nome, SID dell'identita, percorsi fisici delle applicazioni che ospita.
function Get-MetaCapiPoolInventory {
    $assemblyPath = Join-Path $env:windir 'System32\inetsrv\Microsoft.Web.Administration.dll'
    if (-not (Test-Path -LiteralPath $assemblyPath -PathType Leaf)) { throw 'META_CAPI_IIS_ADMINISTRATION_UNAVAILABLE' }
    [Reflection.Assembly]::LoadFrom($assemblyPath) | Out-Null
    $manager = New-Object Microsoft.Web.Administration.ServerManager
    $paths = @{}
    $names = @()
    try {
        foreach ($site in $manager.Sites) {
            foreach ($app in $site.Applications) {
                $vd = $app.VirtualDirectories['/']
                if ($null -eq $vd) { continue }
                $pool = [string]$app.ApplicationPoolName
                if (-not $paths.ContainsKey($pool)) { $paths[$pool] = New-Object System.Collections.Generic.List[string] }
                $paths[$pool].Add([string]$vd.PhysicalPath)
            }
        }
        $names = @($manager.ApplicationPools | ForEach-Object { [string]$_.Name })
    } finally {
        $manager.Dispose()
    }
    foreach ($name in $names) {
        $sid = $null
        try { $sid = (Get-ApplicationPoolIdentitySid $name).Value } catch { $sid = $null }
        $list = @()
        if ($paths.ContainsKey($name)) { $list = @($paths[$name].ToArray()) }
        [pscustomobject]@{ Name = $name; Sid = $sid; PhysicalPaths = $list }
    }
}

# Pool ammessi: identita propria (account virtuale del pool o utente), non usata da pool non elencati, applicazione con percorso = ApplicationRoot.
function Resolve-MetaCapiPoolSids($Inventory, [string[]]$Requested, [string]$AppRoot) {
    $wanted = @($Requested | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.Trim() } | Sort-Object -Unique)
    if ($wanted.Count -eq 0) { throw 'META_CAPI_POOL_REQUIRED' }
    if (@($Inventory | Where-Object { [string]::IsNullOrEmpty([string]$_.Sid) }).Count -gt 0) { throw 'META_CAPI_POOL_INVENTORY_INCOMPLETE' }
    $appFull = ConvertTo-MetaCapiFolder $AppRoot
    $result = New-Object System.Collections.Generic.List[string]
    foreach ($name in $wanted) {
        $item = @($Inventory | Where-Object { [string]::Equals([string]$_.Name, $name, [StringComparison]::OrdinalIgnoreCase) }) | Select-Object -First 1
        if ($null -eq $item) { throw 'META_CAPI_POOL_NOT_FOUND' }
        if ([string]$item.Sid -notmatch '^S-1-5-(82|21)-') { throw 'META_CAPI_POOL_IDENTITY_NOT_ISOLATED' }
        if (@($Inventory | Where-Object { $_.Sid -eq $item.Sid -and $wanted -notcontains $_.Name }).Count -gt 0) { throw 'META_CAPI_POOL_IDENTITY_SHARED' }
        $paths = @($item.PhysicalPaths | ForEach-Object { ConvertTo-MetaCapiFolder $_ })
        if (-not ($paths -contains $appFull)) { throw 'META_CAPI_POOL_APPLICATION_MISMATCH' }
        if (-not $result.Contains([string]$item.Sid)) { $result.Add([string]$item.Sid) }
    }
    return ,$result.ToArray()
}

function New-MetaCapiFileAcl([string[]]$PoolSids, [string]$OwnerSid = 'S-1-5-32-544') {
    $acl = New-Object Security.AccessControl.FileSecurity
    $acl.SetAccessRuleProtection($true, $false)
    $acl.SetOwner((New-Object Security.Principal.SecurityIdentifier($OwnerSid)))
    foreach ($s in @('S-1-5-32-544', 'S-1-5-18')) {
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier($s)), [Security.AccessControl.FileSystemRights]::FullControl, [Security.AccessControl.AccessControlType]::Allow)))
    }
    foreach ($s in @($PoolSids | Sort-Object -Unique)) {
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier($s)), $script:MetaCapiPoolRights, [Security.AccessControl.AccessControlType]::Allow)))
    }
    return $acl
}

function New-MetaCapiDirectoryAcl([string]$OwnerSid = 'S-1-5-32-544') {
    $dacl = New-Object Security.AccessControl.DirectorySecurity
    $dacl.SetAccessRuleProtection($true, $false)
    $dacl.SetOwner((New-Object Security.Principal.SecurityIdentifier($OwnerSid)))
    $inherit = [Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit
    foreach ($admin in $script:MetaCapiAdminSids) {
        $dacl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier($admin)), [Security.AccessControl.FileSystemRights]::FullControl, $inherit, [Security.AccessControl.PropagationFlags]::None, [Security.AccessControl.AccessControlType]::Allow)))
    }
    return $dacl
}

function Test-MetaCapiFileAcl($Acl, [string[]]$PoolSids, [string]$OwnerSid = 'S-1-5-32-544') {
    if ($null -eq $Acl -or -not $Acl.AreAccessRulesProtected) { return $false }
    $own = $Acl.GetOwner([Security.Principal.SecurityIdentifier])
    if ($null -eq $own -or $own.Value -ne $OwnerSid) { return $false }
    $pools = @($PoolSids | Sort-Object -Unique)
    $rules = @($Acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]))
    if ($rules.Count -ne (2 + $pools.Count)) { return $false }
    $seen = @{}
    foreach ($r in $rules) {
        if ($r.IsInherited -or $r.AccessControlType -ne [Security.AccessControl.AccessControlType]::Allow) { return $false }
        if ($r.InheritanceFlags -ne [Security.AccessControl.InheritanceFlags]::None -or $r.PropagationFlags -ne [Security.AccessControl.PropagationFlags]::None) { return $false }
        $sid = $r.IdentityReference.Value
        if ($script:MetaCapiAdminSids -contains $sid) {
            if (($r.FileSystemRights -band [Security.AccessControl.FileSystemRights]::FullControl) -ne [Security.AccessControl.FileSystemRights]::FullControl) { return $false }
        } elseif ($pools -contains $sid) {
            if ([int]$r.FileSystemRights -ne [int]$script:MetaCapiPoolRights) { return $false }
        } else {
            return $false
        }
        $seen[$sid] = $true
    }
    return ($seen.Count -eq (2 + $pools.Count))
}

function Test-MetaCapiDirectoryAcl($Acl, [string]$OwnerSid = 'S-1-5-32-544') {
    if ($null -eq $Acl -or -not $Acl.AreAccessRulesProtected) { return $false }
    $own = $Acl.GetOwner([Security.Principal.SecurityIdentifier])
    if ($null -eq $own -or $own.Value -ne $OwnerSid) { return $false }
    $rules = @($Acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]))
    if ($rules.Count -ne 2) { return $false }
    foreach ($r in $rules) {
        if ($r.IsInherited -or $r.AccessControlType -ne [Security.AccessControl.AccessControlType]::Allow -or -not ($script:MetaCapiAdminSids -contains $r.IdentityReference.Value)) { return $false }
        if (($r.FileSystemRights -band [Security.AccessControl.FileSystemRights]::FullControl) -ne [Security.AccessControl.FileSystemRights]::FullControl) { return $false }
    }
    return $true
}

function Get-MetaCapiFilePoolSids($Acl) {
    if ($null -eq $Acl) { return @() }
    return @($Acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) | ForEach-Object { $_.IdentityReference.Value } | Where-Object { $script:MetaCapiAdminSids -notcontains $_ } | Sort-Object -Unique)
}

function Test-MetaCapiSameSet([string[]]$First, [string[]]$Second) {
    return ((@($First | Sort-Object -Unique) -join ',') -eq (@($Second | Sort-Object -Unique) -join ','))
}

function Get-MetaCapiPathChain([string]$RootFull, [string]$FilePath) {
    $companyDir = Split-Path -Parent $FilePath
    $identityDir = Split-Path -Parent $companyDir
    return @((Split-Path -Parent $RootFull), $RootFull, $identityDir, $companyDir, $FilePath)
}

# Nessun collegamento (junction, collegamento simbolico) dalla cartella che contiene la radice fino al file: altrimenti scrittura e cancellazione andrebbero altrove.
function Assert-MetaCapiNoReparsePoint([string[]]$Paths) {
    foreach ($p in $Paths) {
        if (Test-Path -LiteralPath $p) {
            $item = Get-Item -LiteralPath $p -Force
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'META_CAPI_REPARSE_POINT' }
        }
    }
}

function Remove-MetaCapiResidue([string]$FilePath) {
    $dir = Split-Path -Parent $FilePath
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { return }
    $leaf = Split-Path -Leaf $FilePath
    Get-ChildItem -LiteralPath $dir -File -Force | Where-Object { $_.Name.StartsWith($leaf + '.', [StringComparison]::OrdinalIgnoreCase) -and ($_.Name.EndsWith('.tmp', [StringComparison]::OrdinalIgnoreCase) -or $_.Name.EndsWith('.bak', [StringComparison]::OrdinalIgnoreCase)) } | ForEach-Object { [IO.File]::Delete($_.FullName) }
}

function Initialize-MetaCapiDirectories([string]$Root, [string]$WebRoot, [string]$Identity, [int]$CompanyId, [string]$PixelId, $AclIo) {
    $rootFull = ConvertTo-MetaCapiFolder $Root
    $webFull = (ConvertTo-MetaCapiFolder $WebRoot) + [IO.Path]::DirectorySeparatorChar
    if (($rootFull + [IO.Path]::DirectorySeparatorChar).StartsWith($webFull, [StringComparison]::OrdinalIgnoreCase)) { throw 'META_CAPI_ROOT_INSIDE_WEBROOT' }
    $path = [KeepStoreMetaConversionsTokenBridge]::BuildPath($rootFull, $Identity, $CompanyId, $PixelId)
    $chain = Get-MetaCapiPathChain $rootFull $path
    Assert-MetaCapiNoReparsePoint $chain
    $created = -not (Test-Path -LiteralPath $rootFull -PathType Container)
    if ($created) { [IO.Directory]::CreateDirectory($rootFull) | Out-Null }
    if (-not (Test-MetaCapiDirectoryAcl (& $AclIo.GetDirectory $rootFull))) {
        $hasChildren = (-not $created) -and ($null -ne (Get-ChildItem -LiteralPath $rootFull -Force | Select-Object -First 1))
        if ($hasChildren) { throw 'META_CAPI_ROOT_ACL_REVIEW_REQUIRED' }
        & $AclIo.SetDirectory $rootFull (New-MetaCapiDirectoryAcl)
    }
    foreach ($dir in @($chain[2], $chain[3])) {
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { [IO.Directory]::CreateDirectory($dir) | Out-Null }
        if (-not (Test-MetaCapiDirectoryAcl (& $AclIo.GetDirectory $dir))) { & $AclIo.SetDirectory $dir (New-MetaCapiDirectoryAcl) }
    }
    Assert-MetaCapiNoReparsePoint $chain
    return $path
}

# Regola del token -> cifratura -> controllo in memoria -> file temporaneo con l'ACL finale -> sostituzione con copia del precedente -> verifica ACL e rilettura
# dal disco con il lettore del sito -> solo allora si cancella la copia; se la verifica fallisce il token precedente torna al suo posto.
function Write-MetaCapiToken([string]$Root, [string]$WebRoot, [string]$Identity, [int]$CompanyId, [string]$PixelId, [byte[]]$TokenBytes, [string[]]$PoolSids, [bool]$ReplacePoolSet, $AclIo) {
    if (-not [KeepStoreMetaConversionsTokenBridge]::IsValidTokenBytes($TokenBytes)) { throw 'META_CAPI_TOKEN_INVALID' }
    if ($null -eq $PoolSids -or $PoolSids.Count -eq 0) { throw 'META_CAPI_POOL_REQUIRED' }
    $path = Initialize-MetaCapiDirectories $Root $WebRoot $Identity $CompanyId $PixelId $AclIo
    $existed = Test-Path -LiteralPath $path -PathType Leaf
    if ($existed) {
        $current = @(Get-MetaCapiFilePoolSids (& $AclIo.GetFile $path))
        if (-not $ReplacePoolSet -and -not (Test-MetaCapiSameSet $current $PoolSids)) { throw 'META_CAPI_POOL_SET_CHANGED' }
    }
    $envelope = $null
    $tmp = $path + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    $bak = $null
    $replaced = $false
    try {
        $envelope = [KeepStoreMetaConversionsTokenBridge]::Protect($TokenBytes, $Identity, $CompanyId, $PixelId)
        if ([KeepStoreMetaConversionsTokenBridge]::CheckEnvelope($envelope, $Identity, $CompanyId, $PixelId) -ne 'FOUND') { throw 'META_CAPI_PROTECT_CHECK_FAILED' }
        [IO.File]::WriteAllBytes($tmp, $envelope)
        & $AclIo.SetFile $tmp (New-MetaCapiFileAcl $PoolSids)
        if ($existed) {
            $bak = $path + '.' + [Guid]::NewGuid().ToString('N') + '.bak'
            [IO.File]::Replace($tmp, $path, $bak)
        } else {
            [IO.File]::Move($tmp, $path)
        }
        $replaced = $true
        & $AclIo.SetFile $path (New-MetaCapiFileAcl $PoolSids)
        $ok = (Test-MetaCapiFileAcl (& $AclIo.GetFile $path) $PoolSids) -and ([KeepStoreMetaConversionsTokenBridge]::ReadState($Root, $WebRoot, $Identity, $CompanyId, $PixelId) -eq 'FOUND')
        if (-not $ok) {
            if ($bak) {
                $restored = $false
                # [NullString]::Value: PowerShell passerebbe $null come stringa vuota e File.Replace la rifiuta.
                try { [IO.File]::Replace($bak, $path, [NullString]::Value); $restored = $true } catch { $restored = $false }
                if (-not $restored) { throw 'META_CAPI_RESTORE_FAILED' }
                $bak = $null
                throw 'META_CAPI_VERIFY_FAILED_RESTORED'
            }
            [IO.File]::Delete($path)
            throw 'META_CAPI_VERIFY_FAILED_REMOVED'
        }
    } finally {
        if ($envelope) { [Array]::Clear($envelope, 0, $envelope.Length) }
        if (Test-Path -LiteralPath $tmp) { [IO.File]::Delete($tmp) }
    }
    if ($bak -and (Test-Path -LiteralPath $bak)) { [IO.File]::Delete($bak) }
    Remove-MetaCapiResidue $path
    return 'CONFIGURED'
}

# Solo lettura: nessun prompt, nessuna cartella creata, nessuna ACL cambiata.
function Get-MetaCapiTokenCheck([string]$Root, [string]$WebRoot, [string]$Identity, [int]$CompanyId, [string]$PixelId, [string[]]$PoolSids, $AclIo) {
    $rootFull = ConvertTo-MetaCapiFolder $Root
    $path = [KeepStoreMetaConversionsTokenBridge]::BuildPath($rootFull, $Identity, $CompanyId, $PixelId)
    Assert-MetaCapiNoReparsePoint (Get-MetaCapiPathChain $rootFull $path)
    $state = [KeepStoreMetaConversionsTokenBridge]::ReadState($rootFull, $WebRoot, $Identity, $CompanyId, $PixelId)
    if ($state -ne 'FOUND') { return $state }
    if (-not (Test-MetaCapiFileAcl (& $AclIo.GetFile $path) $PoolSids)) { return 'ACL_MISMATCH' }
    return 'FOUND'
}

function Remove-MetaCapiToken([string]$Root, [string]$Identity, [int]$CompanyId, [string]$PixelId) {
    $rootFull = ConvertTo-MetaCapiFolder $Root
    $path = [KeepStoreMetaConversionsTokenBridge]::BuildPath($rootFull, $Identity, $CompanyId, $PixelId)
    Assert-MetaCapiNoReparsePoint (Get-MetaCapiPathChain $rootFull $path)
    $had = Test-Path -LiteralPath $path -PathType Leaf
    if ($had) { [IO.File]::Delete($path) }
    Remove-MetaCapiResidue $path
    if ($had) { return 'REMOVED' }
    return 'ABSENT'
}

function New-MetaCapiAclIo {
    return @{
        SetFile = { param($p, $a) Set-Acl -LiteralPath $p -AclObject $a }
        GetFile = { param($p) Get-Acl -LiteralPath $p }
        SetDirectory = { param($p, $a) Set-Acl -LiteralPath $p -AclObject $a }
        GetDirectory = { param($p) Get-Acl -LiteralPath $p }
    }
}

function Invoke-MetaCapiTokenProvisioning {
    $first = $null
    $second = $null
    $tokenBytes = $null
    try {
        if ($CheckOnly -and $Remove) { throw 'META_CAPI_MODE_INVALID' }
        Import-MetaCapiEmailHelpers
        Assert-Administrator
        $appFull = ConvertTo-MetaCapiFolder $ApplicationRoot
        Import-MetaCapiBridge $appFull
        if (-not [KeepStoreMetaConversionsTokenBridge]::IsValidPixelId($PixelId)) { throw 'META_CAPI_PIXEL_INVALID' }
        $identity = Get-ApplicationDatabaseIdentity $appFull ([KeepStoreMetaConversionsTokenBridge]::ConnectionStringName())
        $root = [KeepStoreMetaConversionsTokenBridge]::DefaultRoot()
        [Console]::Out.WriteLine('META_CAPI_COMPANY=' + $AziendaId.ToString([Globalization.CultureInfo]::InvariantCulture))
        [Console]::Out.WriteLine('META_CAPI_PIXEL=' + $PixelId + ' (non verificato sul database: deve essere aziende.facebook_pixel_id di questa azienda)')
        [Console]::Out.WriteLine('META_CAPI_DATABASE_IDENTITY_PREFIX=' + $identity.Substring(0, 12))
        if ($Remove) {
            [Console]::Out.WriteLine('META_CAPI_RESULT=' + (Remove-MetaCapiToken $root $identity $AziendaId $PixelId))
            return 0
        }
        $sids = Resolve-MetaCapiPoolSids @(Get-MetaCapiPoolInventory) $ApplicationPoolName $appFull
        $io = New-MetaCapiAclIo
        if ($CheckOnly) {
            $state = Get-MetaCapiTokenCheck $root $appFull $identity $AziendaId $PixelId $sids $io
            [Console]::Out.WriteLine('META_CAPI_RESULT=' + $state)
            if ($state -eq 'FOUND') { return 0 }
            return 2
        }
        $first = Read-Host 'Token di accesso della Conversions API (non si vede)' -AsSecureString
        $second = Read-Host 'Conferma il token' -AsSecureString
        if ($first.Length -eq 0 -or $second.Length -eq 0) { throw 'META_CAPI_TOKEN_INVALID' }
        if (-not (Test-SecureValuesEqual $first $second)) { throw 'META_CAPI_TOKEN_CONFIRMATION_MISMATCH' }
        $tokenBytes = Convert-SecureValueToBytes $first
        $result = Write-MetaCapiToken $root $appFull $identity $AziendaId $PixelId $tokenBytes $sids ([bool]$ReplacePoolSet) $io
        [Console]::Out.WriteLine('META_CAPI_RESULT=' + $result)
        [Console]::Out.WriteLine('META_CAPI_NOTE=scritto, decifrabile e con ACL conforme; la lettura da parte di IIS si vede nel registro meta-capi del sito')
    } catch {
        $code = [string]$_.Exception.Message
        if ($code -match '^EMAIL_([A-Z0-9_]+)$') { $code = 'META_CAPI_' + $Matches[1] }
        if ($code -notmatch '^META_CAPI_[A-Z0-9_]+$') { $code = 'META_CAPI_PROVISIONING_FAILED' }
        [Console]::Error.WriteLine($code)
        return 1
    } finally {
        if ($tokenBytes) { [Array]::Clear($tokenBytes, 0, $tokenBytes.Length) }
        if ($first) { $first.Dispose() }
        if ($second) { $second.Dispose() }
    }
    return 0
}

# Con dot-source si caricano solo le funzioni (prove); eseguito come script fa il lavoro.
if ($MyInvocation.InvocationName -ne '.') {
    exit (Invoke-MetaCapiTokenProvisioning)
}
