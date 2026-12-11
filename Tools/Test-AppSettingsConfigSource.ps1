# APPSETTINGS-PER-SITE-1A: test of Tools/Set-KeepStoreAppSettingsFile.ps1 on synthetic site folders
# (synthetic settings with sentinels, never real values).
# Run: powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Test-AppSettingsConfigSource.ps1
[CmdletBinding()]
param([string]$ScriptPath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
if ([string]::IsNullOrWhiteSpace($ScriptPath)) { $ScriptPath = Join-Path $PSScriptRoot 'Set-KeepStoreAppSettingsFile.ps1' }
Add-Type -AssemblyName System.Web, System.Configuration

$script:fail = 0; $script:ok = 0
function Check([string]$Name, [bool]$Condition) { if ($Condition) { $script:ok++; Write-Output ('  ok   ' + $Name) } else { $script:fail++; Write-Output ('  FAIL ' + $Name) } }
$utf8Bom = New-Object Text.UTF8Encoding($true)
$utf8 = New-Object Text.UTF8Encoding($false)
$accent = 'caff' + [char]0x00E8 + ' ' + [char]0x20AC
$entries = '    <clear />' + "`r`n" +
    '    <add key="KeepStore.Theme.Name" value="tema-SENTINELA" />' + "`r`n" +
    '    <!-- commento della sezione -->' + "`r`n" +
    '    <add key="KeepStore.Site.SupportEmail" value="posta-SENTINELB@example.invalid" />' + "`r`n" +
    '    <add key="KeepStore.Sitemap.Audit.Token" value="KS-DBCFG-FIXTURE-SENTINELC" />' + "`r`n" +
    '    <add key="KeepStore.Test.Entity" value="a &amp; b &lt;SENTINELD&gt;" />' + "`r`n" +
    '    <add key="KeepStore.Test.Accent" value="' + $accent + ' SENTINELE" />' + "`r`n" +
    '    <add key="KeepStore.Test.Removed" value="SENTINELF" />' + "`r`n" +
    '    <remove key="KeepStore.Test.Removed" />' + "`r`n"
$section = '  <appSettings>' + "`r`n" + $entries + '  </appSettings>'
$reference = '<appSettings configSource="appSettings.config" />'
$csReference = '  <connectionStrings configSource="connectionStrings.config" />'
function New-WebConfig([string]$Section, [string]$Connections = $csReference) {
    return ('<?xml version="1.0" encoding="utf-8"?>' + "`r`n" + '<configuration>' + "`r`n" + $Connections + "`r`n" + $Section + "`r`n" + '  <system.web>' + "`r`n" + '    <compilation debug="false" />' + "`r`n" + '    <machineKey configSource="machineKey.config" />' + "`r`n" + '  </system.web>' + "`r`n" + '</configuration>' + "`r`n")
}
function Read-Set([string]$Folder) {
    $map = New-Object System.Web.Configuration.WebConfigurationFileMap
    $map.VirtualDirectories.Add('/', (New-Object System.Web.Configuration.VirtualDirectoryMapping($Folder, $true)))
    $s = [System.Web.Configuration.WebConfigurationManager]::OpenMappedWebConfiguration($map, '/').GetSection('appSettings')
    return [pscustomobject]@{ Source = $s.SectionInformation.ConfigSource; Text = ((@($s.Settings.AllKeys | ForEach-Object { $_ + '|' + $s.Settings[$_].Value })) -join "`n"); Count = $s.Settings.Count }
}
function Get-Print([string]$Path) {
    $h = [Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes($Path))
    return ((($h | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 16))
}
$root = Join-Path $env:TEMP ('ks-apps-' + [guid]::NewGuid().ToString('N'))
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
    [IO.File]::WriteAllText((Join-Path $dir 'connectionStrings.config'), ('<connectionStrings><add name="EntropicConnectionString" connectionString="Server=x.invalid;Password=KS-DBCFG-FIXTURE-SENTINELG" /></connectionStrings>'), $utf8)
    [IO.File]::WriteAllText((Join-Path $dir 'machineKey.config'), ('<machineKey validation="HMACSHA256" decryption="AES" />'), $utf8)
    return $dir
}
function Get-Bytes([string]$Path) { return [Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) }
function Get-Sddl([string]$Path) { return (Get-Acl -LiteralPath $Path).GetSecurityDescriptorSddlForm('Access') }
function Get-Temps([string]$Dir) { return @(Get-ChildItem -LiteralPath $Dir -Force | Where-Object { $_.Name -like 'ks-tmp-*' }) }
function Get-AppFile([string]$Dir) { return (Join-Path $Dir 'appSettings.config') }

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
    $file = Get-AppFile $s1
    Check 'file creato' (Test-Path -LiteralPath $file)
    $expected = $utf8Bom.GetPreamble() + $utf8.GetBytes((New-WebConfig ('  ' + $reference)))
    Check 'web.config uguale byte per byte salvo la sezione (BOM e CRLF conservati)' ([Convert]::ToBase64String($expected) -eq (Get-Bytes $wc1))
    $after = Read-Set $s1
    Check '.NET legge lo stesso insieme (ordine, chiave, valore, clear, remove, entita, accenti)' ($after.Text -ceq $before.Text -and $after.Source -eq 'appSettings.config' -and $after.Count -eq 5)
    Check 'file con la sezione cosi com era (commento compreso)' (([IO.File]::ReadAllText($file)) -match 'commento della sezione' -and ([IO.File]::ReadAllText($file)) -match '<remove key=')
    Check 'permessi del file uguali a quelli del web.config' ((Get-Sddl $file) -eq (Get-Sddl $wc1))
    Check 'nessun temporaneo rimasto' (@(Get-Temps $s1).Count -eq 0)
    Check 'numero di voci e impronta del web.config stampati' ($r.Text -match '5 voci' -and $r.Text -match (Get-Print $wc1))

    Write-Output '== 2. seconda esecuzione: GIA FATTO con l impronta, nessun cambiamento =='
    $b1 = Get-Bytes $wc1; $f1 = Get-Bytes $file
    $r = Invoke-Tool @{ SitePath = @($s1); Apply = $true }
    Check 'esito OK' ($r.Code -eq 0)
    Check 'segnalato GIA FATTO con l impronta' ($r.Text -match 'GIA FATTO' -and $r.Text -match (Get-Print $wc1))
    Check 'file invariati' ($b1 -eq (Get-Bytes $wc1) -and $f1 -eq (Get-Bytes $file))

    Write-Output '== 3. forme non ammesse: STOP e nessuna scrittura in nessun sito =='
    $ok3 = New-Site 'site3ok' (New-WebConfig $section) $false
    $ok3Bytes = Get-Bytes (Join-Path $ok3 'web.config')
    $bad = @(
        @{ Name = 'file-attributo'; Section = '  <appSettings file="altro.config">' + "`r`n" + $entries + '  </appSettings>' },
        @{ Name = 'altro-nome'; Section = '  <appSettings configSource="other.config" />' },
        @{ Name = 'attributi-in-piu'; Section = '  <appSettings configSource="appSettings.config" configProtectionProvider="x" />' },
        @{ Name = 'file-mancante'; Section = '  ' + $reference },
        @{ Name = 'cifrata'; Section = '  <appSettings configProtectionProvider="KeepStoreRsa"><EncryptedData Type="http://www.w3.org/2001/04/xmlenc#Element" /></appSettings>' },
        @{ Name = 'location'; Section = '  <location path="."><appSettings>' + "`r`n" + $entries + '  </appSettings></location>' },
        @{ Name = 'commentata-in-piu'; Section = '  <!-- <appSettings></appSettings> -->' + "`r`n" + $section },
        @{ Name = 'senza-sezione'; Section = '' }
    )
    foreach ($b in $bad) {
        $d = New-Site ('site3-' + $b.Name) (New-WebConfig $b.Section) $false
        $db = Get-Bytes (Join-Path $d 'web.config')
        $r = Invoke-Tool @{ SitePath = @($ok3, $d); Apply = $true }
        Check ($b.Name + ': STOP, esito diverso da 0') ($r.Code -ne 0 -and $r.Text -match 'STOP')
        Check ($b.Name + ': sito sbagliato invariato e senza file') ($db -eq (Get-Bytes (Join-Path $d 'web.config')) -and -not (Test-Path -LiteralPath (Get-AppFile $d)))
        Check ($b.Name + ': sito buono non toccato') ($ok3Bytes -eq (Get-Bytes (Join-Path $ok3 'web.config')) -and -not (Test-Path -LiteralPath (Get-AppFile $ok3)))
    }

    Write-Output '== 4. file gia presente e diverso: STOP =='
    $s4 = New-Site 'site4' (New-WebConfig $section) $false
    [IO.File]::WriteAllText((Get-AppFile $s4), ('<?xml version="1.0" encoding="utf-8"?>' + "`r`n" + '<appSettings>' + "`r`n" + '    <add key="KeepStore.Theme.Name" value="altro" />' + "`r`n" + '</appSettings>' + "`r`n"), $utf8)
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
    Check 'guasto: file scritto prima del web.config' (Test-Path -LiteralPath (Get-AppFile $s5))
    Check 'guasto: sito ancora letto in linea con lo stesso insieme' ((Read-Set $s5).Text -ceq $before5.Text -and (Read-Set $s5).Source -eq '')
    $r = Invoke-Tool @{ SitePath = @($s5); Apply = $true }
    Check 'ripresa: RIPRESA e FATTO' ($r.Code -eq 0 -and $r.Text -match 'RIPRESA' -and $r.Text -match 'FATTO')
    Check 'ripresa: stesso insieme dal file' ((Read-Set $s5).Text -ceq $before5.Text -and (Read-Set $s5).Source -eq 'appSettings.config')

    Write-Output '== 6. web.config cambiato fra il piano e la scrittura: ERRORE, nessuna sostituzione =='
    $s6 = New-Site 'site6' (New-WebConfig $section) $false
    $r = Invoke-Tool @{ SitePath = @($s6); Apply = $true; TestTouchBeforeReplace = $s6 }
    Check 'cambiato: esito ERRORE' ($r.Code -eq 3 -and $r.Text -match 'ERRORE')
    $now6 = [IO.File]::ReadAllText((Join-Path $s6 'web.config'))
    Check 'cambiato: modifica dell amministratore conservata, sezione ancora in linea' ($now6 -match 'modifica concorrente' -and $now6 -match 'tema-SENTINELA' -and $now6 -notmatch 'configSource="appSettings.config"')

    Write-Output '== 7. solo i negozi KeepStore: filtro positivo con -AllIisSites e -SitePath =='
    $s7a = New-Site 'site7a' (New-WebConfig $section) $false
    $s7b = New-Site 'site7b' (New-WebConfig $section) $false
    $s7c = New-Site 'site7c' (New-WebConfig $section '  <connectionStrings><add name="Altro" connectionString="Server=x.invalid" /></connectionStrings>') $false
    $b7c = Get-Bytes (Join-Path $s7c 'web.config')
    $ahc = Join-Path $root 'applicationHost.config'
    [IO.File]::WriteAllText($ahc, ('<configuration><system.applicationHost><sites>' +
        '<site name="a" id="1"><application path="/"><virtualDirectory path="/" physicalPath="' + $s7a + '" /></application><application path="/sub"><virtualDirectory path="/" physicalPath="' + (Join-Path $s7a 'sub') + '" /></application></site>' +
        '<site name="b" id="2"><application path="/"><virtualDirectory path="/" physicalPath="' + $s7b + '" /></application></site>' +
        '<site name="c" id="3"><application path="/"><virtualDirectory path="/" physicalPath="' + $s7c + '" /></application></site>' +
        '<site name="d" id="4"><application path="/"><virtualDirectory path="/" physicalPath="' + $s7a + '\" /></application></site>' +
        '</sites></system.applicationHost></configuration>'), $utf8)
    $r = Invoke-Tool @{ AllIisSites = $true; ApplicationHostPath = $ahc }
    Check 'simulazione: esito OK, nessun file' ($r.Code -eq 0 -and $r.Text -match 'SIMULAZIONE' -and -not (Test-Path -LiteralPath (Get-AppFile $s7a)))
    $r = Invoke-Tool @{ AllIisSites = $true; ApplicationHostPath = $ahc; Apply = $true }
    Check 'tutti: esito OK' ($r.Code -eq 0)
    Check 'tutti: i due negozi spostati una sola volta' ((Test-Path -LiteralPath (Get-AppFile $s7a)) -and (Test-Path -LiteralPath (Get-AppFile $s7b)) -and ([regex]::Matches($r.Text, '(?m)^FATTO')).Count -eq 2)
    Check 'tutti: applicazione non KeepStore IGNORATA e intatta' ($r.Text -match 'IGNORATO' -and $b7c -eq (Get-Bytes (Join-Path $s7c 'web.config')) -and -not (Test-Path -LiteralPath (Get-AppFile $s7c)))
    Check 'tutti: web.config dei due negozi identici e riepilogo' ((Get-Print (Join-Path $s7a 'web.config')) -eq (Get-Print (Join-Path $s7b 'web.config')) -and $r.Text -match '1 versioni? divers[ae] su 2')
    $r = Invoke-Tool @{ SitePath = @($s7c); Apply = $true }
    Check 'esplicito non KeepStore: STOP' ($r.Code -ne 0 -and $r.Text -match 'STOP' -and $b7c -eq (Get-Bytes (Join-Path $s7c 'web.config')))

    Write-Output '== 8. sezione con il solo clear: spostata, stesso insieme =='
    $s8 = New-Site 'site8' (New-WebConfig '  <appSettings><clear /></appSettings>') $false
    $r = Invoke-Tool @{ SitePath = @($s8); Apply = $true }
    Check 'solo clear: FATTO' ($r.Code -eq 0 -and $r.Text -match 'FATTO' -and (Read-Set $s8).Count -eq 0 -and (Read-Set $s8).Source -eq 'appSettings.config')

    Write-Output '== 9. -Restore: torna il web.config, sparisce il file; rifiuta web.config o file cambiati =='
    $s9 = New-Site 'site9' (New-WebConfig $section) $false
    $b9 = Get-Bytes (Join-Path $s9 'web.config')
    $bk9 = Join-Path $root 'backup9'
    $r = Invoke-Tool @{ SitePath = @($s9); Apply = $true; BackupRoot = $bk9 }
    $copyDir = @(Get-ChildItem -LiteralPath $bk9 -Directory)[0].FullName
    $r = Invoke-Tool @{ Restore = $copyDir; Apply = $true }
    Check 'ripristino: esito OK' ($r.Code -eq 0 -and $r.Text -match 'RIPRISTINATO')
    Check 'ripristino: web.config originale' ($b9 -eq (Get-Bytes (Join-Path $s9 'web.config')))
    Check 'ripristino: file tolto' (-not (Test-Path -LiteralPath (Get-AppFile $s9)))
    $bk9b = Join-Path $root 'backup9b'
    $r = Invoke-Tool @{ SitePath = @($s9); Apply = $true; BackupRoot = $bk9b }
    $copyDir = @(Get-ChildItem -LiteralPath $bk9b -Directory)[0].FullName
    [IO.File]::AppendAllText((Join-Path $s9 'web.config'), '<!-- modifica successiva -->')
    $changed = Get-Bytes (Join-Path $s9 'web.config')
    $r = Invoke-Tool @{ Restore = $copyDir; Apply = $true }
    Check 'web.config cambiato: STOP' ($r.Code -ne 0 -and $r.Text -match 'STOP')
    Check 'web.config cambiato: web.config e file non toccati' ($changed -eq (Get-Bytes (Join-Path $s9 'web.config')) -and (Test-Path -LiteralPath (Get-AppFile $s9)))
    $s9c = New-Site 'site9c' (New-WebConfig $section) $false
    $bk9c = Join-Path $root 'backup9c'
    $r = Invoke-Tool @{ SitePath = @($s9c); Apply = $true; BackupRoot = $bk9c }
    $copyDir = @(Get-ChildItem -LiteralPath $bk9c -Directory)[0].FullName
    $wc9c = Get-Bytes (Join-Path $s9c 'web.config')
    $txt = [IO.File]::ReadAllText((Get-AppFile $s9c)).Replace('tema-SENTINELA', 'tema-nuovo')
    [IO.File]::WriteAllText((Get-AppFile $s9c), $txt, $utf8)
    $appChanged = Get-Bytes (Get-AppFile $s9c)
    $r = Invoke-Tool @{ Restore = $copyDir; Apply = $true }
    Check 'file cambiato dal PO: STOP' ($r.Code -ne 0 -and $r.Text -match 'STOP')
    Check 'file cambiato dal PO: web.config e file non toccati' ($wc9c -eq (Get-Bytes (Join-Path $s9c 'web.config')) -and $appChanged -eq (Get-Bytes (Get-AppFile $s9c)))

    Write-Output '== 10. nessun valore in uscita =='
    $all = $output -join "`n"
    Check 'nessuna sentinella dei valori in uscita' ($all -notmatch 'SENTINEL')
}
finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output ('Totale: ' + $script:ok + ' ok, ' + $script:fail + ' FAIL')
if ($script:fail -gt 0) { exit 1 }
exit 0
