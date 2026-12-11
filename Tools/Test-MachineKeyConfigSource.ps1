# MACHINEKEY-CONFIG-SOURCE-1A: test of Tools/Set-KeepStoreMachineKeyFile.ps1 on synthetic site folders (keys generated at run time, never printed).
# MACHINEKEY-NEW-SITE-1A: section 11, new shop with the standard web.config (reference present, file missing).
# Run: powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Test-MachineKeyConfigSource.ps1
[CmdletBinding()]
param([string]$ScriptPath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
if ([string]::IsNullOrWhiteSpace($ScriptPath)) { $ScriptPath = Join-Path $PSScriptRoot 'Set-KeepStoreMachineKeyFile.ps1' }
Add-Type -AssemblyName System.Web, System.Configuration

$script:fail = 0; $script:ok = 0
function Check([string]$Name, [bool]$Condition) { if ($Condition) { $script:ok++; Write-Output ('  ok   ' + $Name) } else { $script:fail++; Write-Output ('  FAIL ' + $Name) } }
function New-Hex([int]$Bytes) { $b = New-Object byte[] $Bytes; $r = [Security.Cryptography.RandomNumberGenerator]::Create(); $r.GetBytes($b); $r.Dispose(); return (($b | ForEach-Object { $_.ToString('X2') }) -join '') }
function Get-Print([string]$Value) { $h = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($Value.Trim().ToUpperInvariant())); return ((($h | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 16)) }
$utf8Bom = New-Object Text.UTF8Encoding($true)
$utf8 = New-Object Text.UTF8Encoding($false)
$allValues = New-Object System.Collections.Generic.List[string]
function New-Keys { $k = @{ V = (New-Hex 64); D = (New-Hex 32) }; $allValues.Add($k.V); $allValues.Add($k.D); return $k }
function Get-MkElement($k, [string]$Extra) { return ('<machine' + 'Key validation' + 'Key="' + $k.V + '" decryption' + 'Key="' + $k.D + '" validation="HMACSHA256" decryption="AES"' + $Extra + ' />') }
function New-WebConfig([string]$Inner) {
    return ('<?xml version="1.0" encoding="utf-8"?>' + "`r`n" + '<configuration>' + "`r`n" + "  <appSettings>`r`n    <add key='KeepStore.Test' value='uno' />`r`n  </appSettings>`r`n" + '  <system.web>' + "`r`n" + '    <compilation debug="false" />' + "`r`n" + $Inner + '  </system.web>' + "`r`n" + '</configuration>' + "`r`n")
}
function Read-NetSection([string]$Folder) {
    $map = New-Object System.Web.Configuration.WebConfigurationFileMap
    $map.VirtualDirectories.Add('/', (New-Object System.Web.Configuration.VirtualDirectoryMapping($Folder, $true)))
    $cfg = [System.Web.Configuration.WebConfigurationManager]::OpenMappedWebConfiguration($map, '/')
    return $cfg.GetSection('system.web/machineKey')
}
$root = Join-Path $env:TEMP ('ks-mkcs-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
$burned = New-Keys
$burnedPrints = @((Get-Print $burned.V), (Get-Print $burned.D))
$output = New-Object System.Collections.Generic.List[string]
function Invoke-Tool([hashtable]$Arguments) {
    $Arguments['SkipAdminCheck'] = $true
    $Arguments['BurnedPrints'] = $burnedPrints
    if (-not $Arguments.ContainsKey('BackupRoot')) { $Arguments['BackupRoot'] = (Join-Path $root 'backup') }
    $lines = @()
    $code = 0
    try { $lines = @(& $ScriptPath @Arguments 2>&1 | ForEach-Object { [string]$_ }) ; $code = $LASTEXITCODE } catch { $lines = @('EXCEPTION ' + $_.Exception.Message); $code = 99 }
    foreach ($l in $lines) { $output.Add($l) }
    return [pscustomobject]@{ Lines = $lines; Text = ($lines -join "`n"); Code = $code }
}
function New-Site([string]$Name, [string]$Content, [bool]$Bom) {
    $dir = Join-Path $root $Name
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $enc = if ($Bom) { $utf8Bom } else { $utf8 }
    [IO.File]::WriteAllText((Join-Path $dir 'web.config'), $Content, $enc)
    return $dir
}
function Get-Bytes([string]$Path) { return [Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) }

try {
    Write-Output '== 1. chiave in linea spostata nel file, stessi valori, web.config uguale salvo la riga =='
    $k1 = New-Keys
    $element = Get-MkElement $k1 ' compatibilityMode="Framework45" applicationName="app1"'
    $s1 = New-Site 'site1' (New-WebConfig ('    ' + $element + "`r`n")) $true
    $before = [IO.File]::ReadAllBytes((Join-Path $s1 'web.config'))
    $r = Invoke-Tool @{ SitePath = @($s1); Apply = $true }
    Check 'esito OK' ($r.Code -eq 0)
    Check 'file creato' (Test-Path -LiteralPath (Join-Path $s1 'machineKey.config'))
    $expected = $utf8Bom.GetPreamble() + $utf8.GetBytes((New-WebConfig ('    <machine' + 'Key configSource="machineKey.config" />' + "`r`n")))
    Check 'web.config uguale byte per byte salvo la riga (BOM e CRLF conservati)' ([Convert]::ToBase64String($expected) -eq (Get-Bytes (Join-Path $s1 'web.config')))
    $sec = Read-NetSection $s1
    Check '.NET legge le stesse chiavi dal file' ($sec.ValidationKey -eq $k1.V -and $sec.DecryptionKey -eq $k1.D)
    Check 'attributi conservati' ($sec.ApplicationName -eq 'app1' -and [string]$sec.CompatibilityMode -eq 'Framework45' -and [string]$sec.Validation -eq 'HMACSHA256')
    Check 'impronte stampate' ($r.Text -match (Get-Print $k1.V))

    Write-Output '== 2. seconda esecuzione: nessun cambiamento =='
    $wc1 = Get-Bytes (Join-Path $s1 'web.config'); $mk1 = Get-Bytes (Join-Path $s1 'machineKey.config')
    $r = Invoke-Tool @{ SitePath = @($s1); Apply = $true }
    Check 'esito OK' ($r.Code -eq 0)
    Check 'web.config invariato' ($wc1 -eq (Get-Bytes (Join-Path $s1 'web.config')))
    Check 'machineKey.config invariato' ($mk1 -eq (Get-Bytes (Join-Path $s1 'machineKey.config')))
    Check 'segnalato GIA FATTO' ($r.Text -match 'GIA FATTO')

    Write-Output '== 3. chiave bruciata in linea: chiave nuova =='
    $s3 = New-Site 'site3' (New-WebConfig ('    ' + (Get-MkElement $burned '') + "`n")) $false
    $r = Invoke-Tool @{ SitePath = @($s3); Apply = $true }
    $sec = Read-NetSection $s3
    Check 'esito OK' ($r.Code -eq 0)
    Check 'chiavi nuove, non bruciate' ($sec.ValidationKey -ne $burned.V -and $sec.DecryptionKey -ne $burned.D -and $sec.ValidationKey.Length -eq 128 -and $sec.DecryptionKey.Length -eq 64)
    $allValues.Add($sec.ValidationKey); $allValues.Add($sec.DecryptionKey)
    Check 'segnalata NUOVA' ($r.Text -match 'NUOVA')
    Check 'senza BOM resta senza BOM' ([IO.File]::ReadAllBytes((Join-Path $s3 'web.config'))[0] -eq 60)

    Write-Output '== 4. nessuna machineKey: aggiunta solo con -SitePath =='
    $s4 = New-Site 'site4' (New-WebConfig '') $false
    $r = Invoke-Tool @{ SitePath = @($s4); Apply = $true }
    $sec = Read-NetSection $s4
    Check 'aggiunta con chiave nuova' ($r.Code -eq 0 -and $sec.ValidationKey.Length -eq 128 -and (Test-Path -LiteralPath (Join-Path $s4 'machineKey.config')))
    $allValues.Add($sec.ValidationKey); $allValues.Add($sec.DecryptionKey)

    Write-Output '== 5. selezione da applicationHost: radici delle applicazioni, nessuna sottocartella, nessun doppione, solo chi ha gia la chiave =='
    $k5 = New-Keys
    $s5 = New-Site 'site5' (New-WebConfig ('    ' + (Get-MkElement $k5 '') + "`r`n")) $false
    $sub = Join-Path $s5 'Public'; New-Item -ItemType Directory -Path $sub | Out-Null
    $kSub = New-Keys
    [IO.File]::WriteAllText((Join-Path $sub 'web.config'), (New-WebConfig ('    ' + (Get-MkElement $kSub '') + "`r`n")), $utf8)
    $subBefore = Get-Bytes (Join-Path $sub 'web.config')
    $s5b = New-Site 'site5b' (New-WebConfig '') $false
    $ahc = Join-Path $root 'applicationHost.config'
    $apps = '<site name="a" id="1"><application path="/"><virtualDirectory path="/" physicalPath="' + $s5 + '" /></application></site>' +
        '<site name="b" id="2"><application path="/"><virtualDirectory path="/" physicalPath="' + $s5.ToUpperInvariant() + '\" /></application></site>' +
        '<site name="c" id="3"><application path="/"><virtualDirectory path="/" physicalPath="' + $s5b + '" /></application></site>'
    [IO.File]::WriteAllText($ahc, ('<configuration><system.applicationHost><sites>' + $apps + '</sites></system.applicationHost></configuration>'), $utf8)
    $r = Invoke-Tool @{ AllIisSites = $true; ApplicationHostPath = $ahc; Apply = $true }
    Check 'esito OK' ($r.Code -eq 0)
    Check 'radice trattata una volta' ((Test-Path -LiteralPath (Join-Path $s5 'machineKey.config')) -and @($r.Lines | Where-Object { $_ -match 'SPOSTATA' }).Count -eq 1)
    Check 'sottocartella non toccata' ($subBefore -eq (Get-Bytes (Join-Path $sub 'web.config')) -and -not (Test-Path -LiteralPath (Join-Path $sub 'machineKey.config')))
    Check 'sito senza chiave ignorato con -AllIisSites' (-not (Test-Path -LiteralPath (Join-Path $s5b 'machineKey.config')))

    Write-Output '== 6. preflight: un sito da fermare blocca TUTTI, nessuna scrittura =='
    $k6 = New-Keys; $k6b = New-Keys
    $s6 = New-Site 'site6' (New-WebConfig ('    ' + (Get-MkElement $k6 '') + "`r`n")) $false
    [IO.File]::WriteAllText((Join-Path $s6 'machineKey.config'), (Get-MkElement $k6b ''), $utf8)
    $k6c = New-Keys
    $s6ok = New-Site 'site6ok' (New-WebConfig ('    ' + (Get-MkElement $k6c '') + "`r`n")) $false
    $okBefore = Get-Bytes (Join-Path $s6ok 'web.config')
    $r = Invoke-Tool @{ SitePath = @($s6ok, $s6); Apply = $true }
    Check 'file diverso gia presente: STOP' ($r.Code -ne 0 -and $r.Text -match 'STOP')
    Check 'nessuna scrittura sull altro sito' ($okBefore -eq (Get-Bytes (Join-Path $s6ok 'web.config')) -and -not (Test-Path -LiteralPath (Join-Path $s6ok 'machineKey.config')))
    $k7 = New-Keys
    $s7 = New-Site 'site7' ('<?xml version="1.0"?><configuration><location path="x"><system.web>' + (Get-MkElement $k7 '') + '</system.web></location></configuration>') $false
    $r = Invoke-Tool @{ SitePath = @($s7); Apply = $true }
    Check 'machineKey dentro location: STOP' ($r.Code -ne 0 -and -not (Test-Path -LiteralPath (Join-Path $s7 'machineKey.config')))
    $k8 = New-Keys
    $s8 = New-Site 'site8' (New-WebConfig ('    <!-- <machine' + 'Key /> -->' + "`r`n    " + (Get-MkElement $k8 '') + "`r`n")) $false
    $r = Invoke-Tool @{ SitePath = @($s8); Apply = $true }
    Check 'due occorrenze nel testo: STOP' ($r.Code -ne 0 -and -not (Test-Path -LiteralPath (Join-Path $s8 'machineKey.config')))

    Write-Output '== 7. simulazione senza -Apply: nessuna scrittura =='
    $k9 = New-Keys
    $s9 = New-Site 'site9' (New-WebConfig ('    ' + (Get-MkElement $k9 '') + "`r`n")) $false
    $b9 = Get-Bytes (Join-Path $s9 'web.config')
    $r = Invoke-Tool @{ SitePath = @($s9) }
    Check 'simulazione OK' ($r.Code -eq 0 -and $r.Text -match 'SIMULAZIONE')
    Check 'nulla scritto' ($b9 -eq (Get-Bytes (Join-Path $s9 'web.config')) -and -not (Test-Path -LiteralPath (Join-Path $s9 'machineKey.config')))

    Write-Output '== 8. interruzione dopo il file: sito ancora valido, poi ripresa =='
    $r = Invoke-Tool @{ SitePath = @($s9); Apply = $true; TestFailAfterFile = $s9 }
    Check 'interrotto' ($r.Code -ne 0)
    $sec = $null; try { $sec = Read-NetSection $s9 } catch { $sec = $null }
    Check 'web.config ancora con la chiave in linea e valido' ($b9 -eq (Get-Bytes (Join-Path $s9 'web.config')) -and $null -ne $sec -and $sec.ValidationKey -eq $k9.V)
    $r = Invoke-Tool @{ SitePath = @($s9); Apply = $true }
    $sec = Read-NetSection $s9
    Check 'ripresa: file con le stesse chiavi accettato, web.config aggiornato' ($r.Code -eq 0 -and $sec.ValidationKey -eq $k9.V -and $sec.SectionInformation.ConfigSource -eq 'machineKey.config')

    Write-Output '== 9. ripristino =='
    $manifest = @(Get-ChildItem -LiteralPath (Join-Path $root 'backup') -Recurse -Filter 'manifest.json' | Sort-Object LastWriteTime)
    $first = $manifest[0].DirectoryName
    $r = Invoke-Tool @{ Restore = $first; Apply = $true }
    Check 'ripristino OK' ($r.Code -eq 0)
    Check 'web.config originale' ([Convert]::ToBase64String($before) -eq (Get-Bytes (Join-Path $s1 'web.config')))
    Check 'machineKey.config tolto' (-not (Test-Path -LiteralPath (Join-Path $s1 'machineKey.config')))
    $burnedBackup = @($manifest | Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match 'site3' })[0].DirectoryName
    $w3 = Get-Bytes (Join-Path $s3 'web.config')
    $r = Invoke-Tool @{ Restore = $burnedBackup; Apply = $true }
    Check 'ripristino di una chiave bruciata rifiutato' ($r.Code -ne 0 -and $w3 -eq (Get-Bytes (Join-Path $s3 'web.config')))

    Write-Output '== 11. negozio nuovo: web.config standard con il riferimento e senza file =='
    $std = (New-WebConfig ('    <machine' + 'Key configSource="machineKey.config" />' + "`r`n")).Replace('<configuration>', '<configuration>' + "`r`n" + '  <connectionStrings configSource="connectionStrings.config" />')
    $n1 = New-Site 'new1' $std $true
    # ACE presente sul solo web.config (non sulla cartella): il file creato deve avere gli stessi permessi.
    $acl = Get-Acl -LiteralPath (Join-Path $n1 'web.config')
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier('S-1-5-32-545')), 'Read', 'Allow')))
    Set-Acl -LiteralPath (Join-Path $n1 'web.config') -AclObject $acl
    $n1wc = Get-Bytes (Join-Path $n1 'web.config')
    $r = Invoke-Tool @{ SitePath = @($n1) }
    Check 'simulazione: CREATA senza scritture' ($r.Code -eq 0 -and $r.Text -match '(?m)^CREATA ' -and -not (Test-Path -LiteralPath (Join-Path $n1 'machineKey.config')) -and $n1wc -eq (Get-Bytes (Join-Path $n1 'web.config')))
    $r = Invoke-Tool @{ SitePath = @($n1); Apply = $true }
    $sec = $null; try { $sec = Read-NetSection $n1 } catch { $sec = $null }
    Check 'chiave nuova creata e letta da .NET dal file' ($r.Code -eq 0 -and $r.Text -match '(?m)^FATTO ' -and $null -ne $sec -and $sec.ValidationKey.Length -eq 128 -and $sec.DecryptionKey.Length -eq 64 -and $sec.SectionInformation.ConfigSource -eq 'machineKey.config' -and [string]$sec.Validation -eq 'HMACSHA256')
    if ($null -ne $sec) { $allValues.Add($sec.ValidationKey); $allValues.Add($sec.DecryptionKey) }
    Check 'web.config byte per byte invariato (BOM compreso)' ($n1wc -eq (Get-Bytes (Join-Path $n1 'web.config')))
    $sddlOf = { param($f) [IO.File]::GetAccessControl($f, [Security.AccessControl.AccessControlSections]::Access).GetSecurityDescriptorSddlForm([Security.AccessControl.AccessControlSections]::Access) }
    Check 'permessi del file uguali a quelli del web.config' ((Test-Path -LiteralPath (Join-Path $n1 'machineKey.config')) -and (& $sddlOf (Join-Path $n1 'machineKey.config')) -ceq (& $sddlOf (Join-Path $n1 'web.config')))
    Check 'nessun temporaneo lasciato' (@(Get-ChildItem -LiteralPath $n1 -Filter 'ks-tmp-*').Count -eq 0)
    $r = Invoke-Tool @{ SitePath = @($n1); Apply = $true }
    Check 'seconda esecuzione: GIA FATTO' ($r.Code -eq 0 -and $r.Text -match 'GIA FATTO')
    $n2 = New-Site 'new2' $std $false
    $r = Invoke-Tool @{ SitePath = @($n2); Apply = $true }
    $sec2 = $null; try { $sec2 = Read-NetSection $n2 } catch { $sec2 = $null }
    if ($null -ne $sec2) { $allValues.Add($sec2.ValidationKey); $allValues.Add($sec2.DecryptionKey) }
    Check 'due negozi nuovi: chiavi diverse' ($r.Code -eq 0 -and $null -ne $sec -and $null -ne $sec2 -and $sec2.ValidationKey -ne $sec.ValidationKey -and $sec2.DecryptionKey -ne $sec.DecryptionKey)
    $n3 = New-Site 'new3' $std $false
    $ahc11 = Join-Path $root 'applicationHost11.config'
    [IO.File]::WriteAllText($ahc11, ('<configuration><system.applicationHost><sites><site name="n" id="9"><application path="/"><virtualDirectory path="/" physicalPath="' + $n3 + '" /></application></site></sites></system.applicationHost></configuration>'), $utf8)
    $r = Invoke-Tool @{ AllIisSites = $true; ApplicationHostPath = $ahc11; Apply = $true }
    Check 'con -AllIisSites: STOP e nessun file' ($r.Code -ne 0 -and $r.Text -match 'STOP' -and -not (Test-Path -LiteralPath (Join-Path $n3 'machineKey.config')))
    $n4 = New-Site 'new4' $std $false
    $r = Invoke-Tool @{ SitePath = @($n4); AllIisSites = $true; ApplicationHostPath = $ahc11; Apply = $true }
    Check 'con -SitePath e -AllIisSites insieme: STOP per il sito solo da IIS, nessuna scrittura' ($r.Code -ne 0 -and $r.Text -match '(?m)^CREATA ' -and -not (Test-Path -LiteralPath (Join-Path $n4 'machineKey.config')))
    $r = Invoke-Tool @{ SitePath = @($n4, $n3); AllIisSites = $true; ApplicationHostPath = $ahc11; Apply = $true }
    $sec4 = $null; try { $sec4 = Read-NetSection $n4 } catch { $sec4 = $null }
    if ($null -ne $sec4) { $allValues.Add($sec4.ValidationKey); $allValues.Add($sec4.DecryptionKey) }
    Check 'il sito anche esplicito vale come esplicito: creati entrambi' ($r.Code -eq 0 -and $null -ne $sec4 -and (Test-Path -LiteralPath (Join-Path $n3 'machineKey.config')))
    $s3n = $null; try { $s3n = Read-NetSection $n3 } catch { $s3n = $null }
    if ($null -ne $s3n) { $allValues.Add($s3n.ValidationKey); $allValues.Add($s3n.DecryptionKey) }
    $nb2 = @(Get-ChildItem -LiteralPath (Join-Path $root 'backup') -Recurse -Filter 'manifest.json' | Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match 'new2' })
    $k2 = New-Keys
    [IO.File]::WriteAllText((Join-Path $n2 'machineKey.config'), ('<?xml version="1.0" encoding="utf-8"?>' + (Get-MkElement $k2 '')), $utf8)
    $refused = $false
    if ($nb2.Count -eq 1) { $r = Invoke-Tool @{ Restore = $nb2[0].DirectoryName; Apply = $true }; $refused = ($r.Code -ne 0 -and $r.Text -match 'STOP') }
    Check 'ripristino rifiutato se il file e stato cambiato' ($refused -and (Test-Path -LiteralPath (Join-Path $n2 'machineKey.config')))
    $nb = @(Get-ChildItem -LiteralPath (Join-Path $root 'backup') -Recurse -Filter 'manifest.json' | Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match 'new1' })
    $restored = $false
    if ($nb.Count -eq 1) { $r = Invoke-Tool @{ Restore = $nb[0].DirectoryName; Apply = $true }; $restored = ($r.Code -eq 0) }
    Check 'ripristino: file tolto, web.config invariato' ($restored -and -not (Test-Path -LiteralPath (Join-Path $n1 'machineKey.config')) -and $n1wc -eq (Get-Bytes (Join-Path $n1 'web.config')))

    Write-Output '== 10. nessun valore di chiave nell output =='
    $all = $output -join "`n"
    $leak = @($allValues | Where-Object { $all.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
    Check 'nessun valore stampato' ($leak.Count -eq 0)
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output ('MACHINEKEY_CONFIG_SOURCE ok=' + $script:ok + ' fail=' + $script:fail)
if ($script:fail -gt 0) { exit 1 }
