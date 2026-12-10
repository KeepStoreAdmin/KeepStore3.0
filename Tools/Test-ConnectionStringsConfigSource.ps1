# CONNECTIONSTRINGS-CONFIG-SOURCE-1A: test of Tools/Set-KeepStoreConnectionStringsFile.ps1 on synthetic site folders
# (synthetic connection strings with sentinels, never real values).
# Run: powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Test-ConnectionStringsConfigSource.ps1
[CmdletBinding()]
param([string]$ScriptPath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
if ([string]::IsNullOrWhiteSpace($ScriptPath)) { $ScriptPath = Join-Path $PSScriptRoot 'Set-KeepStoreConnectionStringsFile.ps1' }
Add-Type -AssemblyName System.Web, System.Configuration

$script:fail = 0; $script:ok = 0
function Check([string]$Name, [bool]$Condition) { if ($Condition) { $script:ok++; Write-Output ('  ok   ' + $Name) } else { $script:fail++; Write-Output ('  FAIL ' + $Name) } }
$utf8Bom = New-Object Text.UTF8Encoding($true)
$utf8 = New-Object Text.UTF8Encoding($false)
$main = 'Server=srv-SENTINELA.invalid;Port=3317;Database=db-SENTINELB;User Id=usr-SENTINELC;Password=KS-DBCFG-FIXTURE-SENTINELD;Pooling=false'
$second = 'Server=other-SENTINELE.invalid;Database=db2-SENTINELF;User Id=u2;Password=KS-DBCFG-FIXTURE-SENTINELG'
$entries = '    <clear />' + "`r`n" + '    <add name="EntropicConnectionString" providerName="MySql.Data.MySqlClient" connectionString="' + $main + '" />' + "`r`n" + '    <add name="MarketplaceSalesConnectionString" connectionString="' + $second + '" />' + "`r`n"
$section = '  <connectionStrings>' + "`r`n" + $entries + '  </connectionStrings>'
$reference = '<connectionStrings configSource="connectionStrings.config" />'
function New-WebConfig([string]$Section) {
    return ('<?xml version="1.0" encoding="utf-8"?>' + "`r`n" + '<configuration>' + "`r`n" + $Section + "`r`n" + '  <appSettings>' + "`r`n" + '    <add key="KeepStore.Test" value="uno" />' + "`r`n" + '  </appSettings>' + "`r`n" + '  <system.web>' + "`r`n" + '    <compilation debug="false" />' + "`r`n" + '  </system.web>' + "`r`n" + '</configuration>' + "`r`n")
}
function Get-Print([string]$Server, [string]$Port, [string]$Database) {
    $h = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($Server.Trim().ToLowerInvariant() + '|' + $Port.Trim() + '|' + $Database.Trim().ToLowerInvariant()))
    return ((($h | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 16))
}
function Read-Set([string]$Folder) {
    $map = New-Object System.Web.Configuration.WebConfigurationFileMap
    $map.VirtualDirectories.Add('/', (New-Object System.Web.Configuration.VirtualDirectoryMapping($Folder, $true)))
    $s = [System.Web.Configuration.WebConfigurationManager]::OpenMappedWebConfiguration($map, '/').GetSection('connectionStrings')
    return [pscustomobject]@{ Source = $s.SectionInformation.ConfigSource; Text = ((@($s.ConnectionStrings | ForEach-Object { $_.Name + '|' + $_.ProviderName + '|' + $_.ConnectionString })) -join "`n") }
}
$root = Join-Path $env:TEMP ('ks-cscs-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
$output = New-Object System.Collections.Generic.List[string]
function Invoke-Tool([hashtable]$Arguments) {
    $Arguments['SkipAdminCheck'] = $true
    if (-not $Arguments.ContainsKey('BackupRoot')) { $Arguments['BackupRoot'] = (Join-Path $root 'backup') }
    $lines = @()
    $code = 0
    try { $lines = @(& $ScriptPath @Arguments 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE } catch { $lines = @('EXCEPTION ' + $_.Exception.Message); $code = 99 }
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
function Get-Sddl([string]$Path) { return (Get-Acl -LiteralPath $Path).GetSecurityDescriptorSddlForm('Access') }
function Get-Temps([string]$Dir) { return @(Get-ChildItem -LiteralPath $Dir -Force | Where-Object { $_.Name -like 'ks-tmp-*' }) }

try {
    Write-Output '== 1. sezione in linea spostata: insieme identico, web.config uguale salvo la riga, permessi come il web.config =='
    $s1 = New-Site 'site1' (New-WebConfig $section) $true
    $wc1 = Join-Path $s1 'web.config'
    $acl = Get-Acl -LiteralPath $wc1
    $acl.SetAccessRuleProtection($true, $false)
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($me, 'FullControl', 'Allow')))
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')), 'FullControl', 'Allow')))
    Set-Acl -LiteralPath $wc1 -AclObject $acl
    $before = Read-Set $s1
    $r = Invoke-Tool @{ SitePath = @($s1); Apply = $true }
    Check 'esito OK' ($r.Code -eq 0)
    Check 'segnalato SPOSTATA e FATTO' ($r.Text -match 'SPOSTATA' -and $r.Text -match 'FATTO')
    $file = Join-Path $s1 'connectionStrings.config'
    Check 'file creato' (Test-Path -LiteralPath $file)
    $expected = $utf8Bom.GetPreamble() + $utf8.GetBytes((New-WebConfig ('  ' + $reference)))
    Check 'web.config uguale byte per byte salvo la sezione (BOM e CRLF conservati)' ([Convert]::ToBase64String($expected) -eq (Get-Bytes $wc1))
    $after = Read-Set $s1
    Check '.NET legge lo stesso insieme (ordine, nome, provider, valore, clear)' ($after.Text -eq $before.Text -and $after.Source -eq 'connectionStrings.config')
    Check 'file con le stesse voci del web.config originale' (([IO.File]::ReadAllText($file)) -match 'MarketplaceSalesConnectionString' -and ([IO.File]::ReadAllText($file)) -match '<clear />')
    Check 'permessi del file uguali a quelli del web.config' ((Get-Sddl $file) -eq (Get-Sddl $wc1))
    Check 'nessun temporaneo rimasto' (@(Get-Temps $s1).Count -eq 0)
    Check 'impronta del database stampata' ($r.Text -match (Get-Print 'srv-SENTINELA.invalid' '3317' 'db-SENTINELB'))
    Check 'nomi delle voci stampati' ($r.Text -match 'EntropicConnectionString' -and $r.Text -match 'MarketplaceSalesConnectionString')

    Write-Output '== 2. seconda esecuzione: GIA FATTO, nessun cambiamento =='
    $b1 = Get-Bytes $wc1; $f1 = Get-Bytes $file
    $r = Invoke-Tool @{ SitePath = @($s1); Apply = $true }
    Check 'esito OK' ($r.Code -eq 0)
    Check 'segnalato GIA FATTO' ($r.Text -match 'GIA FATTO')
    Check 'file invariati' ($b1 -eq (Get-Bytes $wc1) -and $f1 -eq (Get-Bytes $file))

    Write-Output '== 3. forme non ammesse: STOP e nessuna scrittura in nessun sito =='
    $ok3 = New-Site 'site3ok' (New-WebConfig $section) $false
    $ok3Bytes = Get-Bytes (Join-Path $ok3 'web.config')
    $bad = @(
        @{ Name = 'altro-nome'; Section = '  <connectionStrings configSource="other.config" />' },
        @{ Name = 'attributi-in-piu'; Section = '  <connectionStrings configSource="connectionStrings.config" configProtectionProvider="x" />' },
        @{ Name = 'file-mancante'; Section = '  ' + $reference },
        @{ Name = 'cifrata'; Section = '  <connectionStrings configProtectionProvider="KeepStoreRsa"><EncryptedData Type="http://www.w3.org/2001/04/xmlenc#Element" /></connectionStrings>' },
        @{ Name = 'location'; Section = '  <location path="."><connectionStrings>' + "`r`n" + $entries + '  </connectionStrings></location>' },
        @{ Name = 'commentata-in-piu'; Section = '  <!-- <connectionStrings></connectionStrings> -->' + "`r`n" + $section },
        @{ Name = 'senza-voci'; Section = '  <connectionStrings><clear /></connectionStrings>' }
    )
    foreach ($b in $bad) {
        $d = New-Site ('site3-' + $b.Name) (New-WebConfig $b.Section) $false
        $db = Get-Bytes (Join-Path $d 'web.config')
        $r = Invoke-Tool @{ SitePath = @($ok3, $d); Apply = $true }
        Check ($b.Name + ': STOP, esito diverso da 0') ($r.Code -ne 0 -and $r.Text -match 'STOP')
        Check ($b.Name + ': sito sbagliato invariato e senza file') ($db -eq (Get-Bytes (Join-Path $d 'web.config')) -and -not (Test-Path -LiteralPath (Join-Path $d 'connectionStrings.config')))
        Check ($b.Name + ': sito buono non toccato') ($ok3Bytes -eq (Get-Bytes (Join-Path $ok3 'web.config')) -and -not (Test-Path -LiteralPath (Join-Path $ok3 'connectionStrings.config')))
    }

    Write-Output '== 4. file gia presente: identico = RIPRESA, diverso = STOP =='
    $s4 = New-Site 'site4' (New-WebConfig $section) $false
    [IO.File]::WriteAllText((Join-Path $s4 'connectionStrings.config'), ('<?xml version="1.0" encoding="utf-8"?>' + "`r`n" + '<connectionStrings>' + "`r`n" + '    <add name="EntropicConnectionString" connectionString="Server=x.invalid;Database=y" />' + "`r`n" + '</connectionStrings>' + "`r`n"), $utf8)
    $b4 = Get-Bytes (Join-Path $s4 'web.config')
    $r = Invoke-Tool @{ SitePath = @($s4); Apply = $true }
    Check 'diverso: STOP' ($r.Code -ne 0 -and $r.Text -match 'STOP')
    Check 'diverso: web.config invariato' ($b4 -eq (Get-Bytes (Join-Path $s4 'web.config')))

    Write-Output '== 5. guasto dopo il file: web.config intatto, poi RIPRESA =='
    $s5 = New-Site 'site5' (New-WebConfig $section) $true
    $b5 = Get-Bytes (Join-Path $s5 'web.config')
    $before5 = Read-Set $s5
    $r = Invoke-Tool @{ SitePath = @($s5); Apply = $true; TestFailAfterFile = $s5 }
    Check 'guasto: esito ERRORE' ($r.Code -eq 3 -and $r.Text -match 'ERRORE')
    Check 'guasto: web.config intatto' ($b5 -eq (Get-Bytes (Join-Path $s5 'web.config')))
    Check 'guasto: file scritto prima del web.config' (Test-Path -LiteralPath (Join-Path $s5 'connectionStrings.config'))
    Check 'guasto: sito ancora letto in linea con lo stesso insieme' ((Read-Set $s5).Text -eq $before5.Text -and (Read-Set $s5).Source -eq '')
    $r = Invoke-Tool @{ SitePath = @($s5); Apply = $true }
    Check 'ripresa: RIPRESA e FATTO' ($r.Code -eq 0 -and $r.Text -match 'RIPRESA' -and $r.Text -match 'FATTO')
    Check 'ripresa: stesso insieme dal file' ((Read-Set $s5).Text -eq $before5.Text -and (Read-Set $s5).Source -eq 'connectionStrings.config')

    Write-Output '== 6. -AllIisSites: solo i siti con la sezione; -SitePath senza sezione = STOP =='
    $s6a = New-Site 'site6a' (New-WebConfig $section) $false
    $s6b = New-Site 'site6b' (New-WebConfig '  <appSettings />') $false
    $ahc = Join-Path $root 'applicationHost.config'
    [IO.File]::WriteAllText($ahc, ('<configuration><system.applicationHost><sites>' +
        '<site name="a" id="1"><application path="/"><virtualDirectory path="/" physicalPath="' + $s6a + '" /></application><application path="/sub"><virtualDirectory path="/" physicalPath="' + (Join-Path $s6a 'sub') + '" /></application></site>' +
        '<site name="b" id="2"><application path="/"><virtualDirectory path="/" physicalPath="' + $s6b + '" /></application></site>' +
        '<site name="c" id="3"><application path="/"><virtualDirectory path="/" physicalPath="' + $s6a + '\" /></application></site>' +
        '</sites></system.applicationHost></configuration>'), $utf8)
    $r = Invoke-Tool @{ AllIisSites = $true; ApplicationHostPath = $ahc }
    Check 'simulazione: esito OK, nessun file' ($r.Code -eq 0 -and $r.Text -match 'SIMULAZIONE' -and -not (Test-Path -LiteralPath (Join-Path $s6a 'connectionStrings.config')))
    $r = Invoke-Tool @{ AllIisSites = $true; ApplicationHostPath = $ahc; Apply = $true }
    Check 'tutti: esito OK' ($r.Code -eq 0)
    Check 'tutti: sito con sezione spostato una sola volta' ((Test-Path -LiteralPath (Join-Path $s6a 'connectionStrings.config')) -and ([regex]::Matches($r.Text, 'FATTO')).Count -eq 1)
    Check 'tutti: sito senza sezione IGNORATO' ($r.Text -match 'IGNORATO' -and -not (Test-Path -LiteralPath (Join-Path $s6b 'connectionStrings.config')))
    $r = Invoke-Tool @{ SitePath = @($s6b); Apply = $true }
    Check 'esplicito senza sezione: STOP' ($r.Code -ne 0 -and $r.Text -match 'STOP')

    Write-Output '== 7. -Restore: torna il web.config, sparisce il file; rifiuta un web.config cambiato dopo =='
    $s7 = New-Site 'site7' (New-WebConfig $section) $false
    $b7 = Get-Bytes (Join-Path $s7 'web.config')
    $bk7 = Join-Path $root 'backup7'
    $r = Invoke-Tool @{ SitePath = @($s7); Apply = $true; BackupRoot = $bk7 }
    $copyDir = @(Get-ChildItem -LiteralPath $bk7 -Directory)[0].FullName
    $r = Invoke-Tool @{ Restore = $copyDir; Apply = $true }
    Check 'ripristino: esito OK' ($r.Code -eq 0 -and $r.Text -match 'RIPRISTINATO')
    Check 'ripristino: web.config originale' ($b7 -eq (Get-Bytes (Join-Path $s7 'web.config')))
    Check 'ripristino: file tolto' (-not (Test-Path -LiteralPath (Join-Path $s7 'connectionStrings.config')))
    $bk7b = Join-Path $root 'backup7b'
    $r = Invoke-Tool @{ SitePath = @($s7); Apply = $true; BackupRoot = $bk7b }
    $copyDir = @(Get-ChildItem -LiteralPath $bk7b -Directory)[0].FullName
    [IO.File]::AppendAllText((Join-Path $s7 'web.config'), '<!-- modifica successiva -->')
    $changed = Get-Bytes (Join-Path $s7 'web.config')
    $r = Invoke-Tool @{ Restore = $copyDir; Apply = $true }
    Check 'ripristino dopo modifica: STOP' ($r.Code -ne 0 -and $r.Text -match 'STOP')
    Check 'ripristino dopo modifica: web.config e file non toccati' ($changed -eq (Get-Bytes (Join-Path $s7 'web.config')) -and (Test-Path -LiteralPath (Join-Path $s7 'connectionStrings.config')))

    Write-Output '== 8. nessun valore in uscita =='
    $all = $output -join "`n"
    Check 'nessuna sentinella dei valori in uscita' ($all -notmatch 'SENTINEL')
}
finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output ('Totale: ' + $script:ok + ' ok, ' + $script:fail + ' FAIL')
if ($script:fail -gt 0) { exit 1 }
exit 0
