# SERVER-COMPRESSION-1A - tests of Tools/Set-KeepStoreDynamicCompression.ps1 on a synthetic applicationHost.config in a
# temporary folder (no IIS, no real server file). The Windows feature install is replaced by -TestInstallLog.
# Usage: powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Test-DynamicCompressionScript.ps1 [-Script <path>]
[CmdletBinding()]
param([string]$Script)
$ErrorActionPreference = 'Stop'
if (-not $Script) { $Script = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'Set-KeepStoreDynamicCompression.ps1' }
Set-StrictMode -Version 2.0
$script:fail = 0; $script:count = 0
function Check([string]$Name, [bool]$Ok) { $script:count++; if ($Ok) { Write-Output ('PASS ' + $Name) } else { Write-Output ('FAIL ' + $Name); $script:fail++ } }

$root = Join-Path ([IO.Path]::GetTempPath()) ('ks-comp-' + [guid]::NewGuid().ToString('N'))
function New-Case([string]$UrlLine, [string]$TextTypeEnabled = 'true', [string]$ExtraLocation = '', [string]$ShopWebConfig = '') {
    $dir = Join-Path $root ([guid]::NewGuid().ToString('N'))
    $shop = Join-Path $dir 'shop'; $other = Join-Path $dir 'other'
    New-Item -ItemType Directory -Force -Path $shop, $other, (Join-Path $dir 'backup') | Out-Null
    if (-not $ShopWebConfig) { $ShopWebConfig = "<?xml version=`"1.0`"?>`r`n<configuration>`r`n  <connectionStrings configSource=`"connectionStrings.config`" />`r`n</configuration>" }
    [IO.File]::WriteAllBytes((Join-Path $shop 'web.config'), [byte[]](@(0xEF, 0xBB, 0xBF) + (New-Object Text.UTF8Encoding($false)).GetBytes($ShopWebConfig)))
    [IO.File]::WriteAllText((Join-Path $other 'web.config'), '<configuration><appSettings /></configuration>')
    $xml = @"
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
    <configSections>
        <sectionGroup name="system.webServer">
            <section name="httpCompression" allowDefinition="AppHostOnly" overrideModeDefault="Deny" />
            <section name="urlCompression" overrideModeDefault="Allow" />
        </sectionGroup>
    </configSections>
    <system.applicationHost>
        <sites>
            <site name="www.shop.test" id="1">
                <application path="/"><virtualDirectory path="/" physicalPath="$shop" /></application>
            </site>
            <site name="www.other.test" id="2">
                <application path="/"><virtualDirectory path="/" physicalPath="$other" /></application>
            </site>
        </sites>
    </system.applicationHost>
    <system.webServer>
        <globalModules>
            <add name="StaticCompressionModule" image="%windir%\System32\inetsrv\compstat.dll" />
        </globalModules>
        <httpCompression directory="%SystemDrive%\inetpub\temp\IIS Temporary Compressed Files">
            <scheme name="gzip" dll="%Windir%\system32\inetsrv\gzip.dll" />
            <dynamicTypes>
                <add mimeType="text/*" enabled="$TextTypeEnabled" />
                <add mimeType="*/*" enabled="false" />
            </dynamicTypes>
        </httpCompression>
$UrlLine
    </system.webServer>
$ExtraLocation
</configuration>
"@
    if ($TextTypeEnabled -eq 'none') { $xml = [regex]::Replace($xml, '(?s)\s*<dynamicTypes>.*?</dynamicTypes>', '') }
    $ah = Join-Path $dir 'applicationHost.config'
    [IO.File]::WriteAllBytes($ah, [byte[]](@(0xEF, 0xBB, 0xBF) + (New-Object Text.UTF8Encoding($false)).GetBytes($xml.Replace("`r`n", "`n").Replace("`n", "`r`n"))))
    return [pscustomobject]@{ Dir = $dir; AH = $ah; Backup = (Join-Path $dir 'backup'); Log = (Join-Path $dir 'install.log'); WC = (Join-Path $shop 'web.config'); OtherWC = (Join-Path $other 'web.config') }
}
function Run($Case, [string[]]$Extra) {
    $args2 = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $Script, '-SkipAdminCheck', '-ApplicationHostPath', $Case.AH, '-BackupRoot', $Case.Backup, '-TestInstallLog', $Case.Log) + $Extra
    $ErrorActionPreference = 'Continue'
    $out = & powershell.exe @args2 2>&1 | Out-String
    return [pscustomobject]@{ Out = $out; Code = $LASTEXITCODE }
}
function Hash([string]$Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Doc([string]$Path) { $d = New-Object Xml.XmlDocument; $d.Load($Path); return $d }
function ServerVal($d) { $n = $d.SelectSingleNode('/configuration/system.webServer/urlCompression'); if ($null -eq $n) { return 'NOELEMENT' }; if (-not $n.HasAttribute('doDynamicCompression')) { return 'assente' }; return $n.GetAttribute('doDynamicCompression') }
function WcState([string]$Path) {
    $d = New-Object Xml.XmlDocument; $d.Load($Path)
    $u = @($d.SelectNodes('//urlCompression'))
    if ($u.Count -eq 0) { return 'none' }
    if ($u.Count -eq 1 -and $u[0].ParentNode.ParentNode.Name -eq 'location' -and $u[0].ParentNode.ParentNode.GetAttribute('path') -eq 'catalog-menu.ashx' -and $u[0].GetAttribute('doDynamicCompression') -eq 'true') { return 'block' }
    return 'other'
}
function Loc($d, [string]$p) { return $d.SelectSingleNode("/configuration/location[@path='$p']/system.webServer/urlCompression") }

try {
    $url = '        <urlCompression />'
    # 1 simulation: no write, no backup folder
    $c = New-Case $url; $h = Hash $c.AH; $hw = Hash $c.WC; $ho = Hash $c.OtherWC
    $r = Run $c @()
    Check 'simulazione: web.config invariato e annunciato' ((Hash $c.WC) -eq $hw -and $r.Out -match 'WEB\.CONFIG www\.shop\.test')
    Check 'simulazione esce 0' ($r.Code -eq 0)
    Check 'simulazione: file invariato' ((Hash $c.AH) -eq $h)
    Check 'simulazione: nessuna copia' (@(Get-ChildItem -LiteralPath $c.Backup).Count -eq 0)
    Check 'simulazione: modulo NON installato' ($r.Out -match 'NON installato')
    Check 'simulazione: accende solo il negozio' ($r.Out -match 'ACCENDE www\.shop\.test/catalog-menu\.ashx' -and $r.Out -notmatch 'ACCENDE www\.other')
    Check 'simulazione: nessuna installazione' (-not (Test-Path -LiteralPath $c.Log))

    # 2 apply
    $r = Run $c @('-Apply')
    $d = Doc $c.AH
    Check 'apply esce 0' ($r.Code -eq 0)
    Check 'apply: server false PRIMA dell installazione' ((Get-Content -LiteralPath $c.Log -Raw) -match 'INSTALL server=false')
    Check 'apply: server false' ((ServerVal $d) -eq 'false')
    Check 'apply: location del menu del negozio = true' ($null -ne (Loc $d 'www.shop.test/catalog-menu.ashx') -and (Loc $d 'www.shop.test/catalog-menu.ashx').GetAttribute('doDynamicCompression') -eq 'true')
    Check 'apply: nessuna location per il sito non KeepStore' ($null -eq $d.SelectSingleNode("/configuration/location[starts-with(@path,'www.other')]"))
    Check 'apply: modulo presente' ($null -ne $d.SelectSingleNode("/configuration/system.webServer/globalModules/add[@name='DynamicCompressionModule']"))
    $bk = @(Get-ChildItem -LiteralPath $c.Backup -Directory)
    Check 'apply: una copia con manifest e applicationHost' ($bk.Count -eq 1 -and (Test-Path (Join-Path $bk[0].FullName 'manifest.json')) -and (Hash (Join-Path $bk[0].FullName 'applicationHost.config')) -eq $h)
    Check 'apply: BOM conservato' (([IO.File]::ReadAllBytes($c.AH))[0] -eq 0xEF)
    Check 'apply: regola nel web.config del negozio' ((WcState $c.WC) -eq 'block' -and ([IO.File]::ReadAllBytes($c.WC))[0] -eq 0xEF -and ([IO.File]::ReadAllText($c.WC)).Contains("`r`n  <location path=`"catalog-menu.ashx`">`r`n"))
    Check 'apply: web.config del sito non KeepStore invariato' ((Hash $c.OtherWC) -eq $ho)
    $ex = [IO.File]::ReadAllText((Join-Path (Split-Path -Parent $Script) '..\web.config.example'))
    Check 'blocco uguale a web.config.example' ($ex.Contains(([regex]::Match([IO.File]::ReadAllText($c.WC), '(?s)  <location path="catalog-menu\.ashx">.*?</location>')).Value))

    # 3 second run
    $h2 = Hash $c.AH
    $r = Run $c @('-Apply')
    Check 'seconda esecuzione: GIA FATTO senza scritture' ($r.Code -eq 0 -and $r.Out -match 'GIA FATTO' -and (Hash $c.AH) -eq $h2)

    # 4 restore simulation then apply
    $r = Run $c @('-Restore', $bk[0].FullName)
    Check 'ripristino simulato: file invariato' ($r.Code -eq 0 -and (Hash $c.AH) -eq $h2)
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    $d = Doc $c.AH
    Check 'ripristino esce 0' ($r.Code -eq 0)
    Check 'ripristino: server di nuovo assente, elemento conservato' ((ServerVal $d) -eq 'assente')
    Check 'ripristino: location tolta' ($null -eq (Loc $d 'www.shop.test/catalog-menu.ashx'))
    Check 'ripristino: web.config identico byte per byte' ((Hash $c.WC) -eq $hw)

    # 5 element absent before: created and removed again
    $c = New-Case ''
    $r = Run $c @('-Apply')
    Check 'senza elemento: apply 0 e server false' ($r.Code -eq 0 -and (ServerVal (Doc $c.AH)) -eq 'false')
    $bk = @(Get-ChildItem -LiteralPath $c.Backup -Directory)
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'senza elemento: il ripristino toglie l elemento creato' ($r.Code -eq 0 -and (ServerVal (Doc $c.AH)) -eq 'NOELEMENT')

    # 6 file changed between read and write
    $c = New-Case $url; $h = Hash $c.AH
    $r = Run $c @('-Apply', '-TestTouchBeforeWrite', 'x')
    Check 'file cambiato: errore e nessuna nostra scrittura' ($r.Code -ne 0 -and (ServerVal (Doc $c.AH)) -eq 'assente' -and -not (Test-Path -LiteralPath $c.Log))

    # 7 foreign location with compression on: STOP
    $c = New-Case $url 'true' '    <location path="www.other.test"><system.webServer><urlCompression doDynamicCompression="true" /></system.webServer></location>'
    $h = Hash $c.AH
    $r = Run $c @('-Apply')
    Check 'location estranea accesa: STOP senza scrittura' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h -and $r.Out -match 'www\.other\.test')

    # 8 text/* off: STOP
    $c = New-Case $url 'false'; $h = Hash $c.AH
    $r = Run $c @('-Apply')
    Check 'text/* spento: STOP senza scrittura' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h)

    # 9 restore refuses a location changed after apply
    $c = New-Case $url
    $r = Run $c @('-Apply')
    $bk = @(Get-ChildItem -LiteralPath $c.Backup -Directory)
    $t = [IO.File]::ReadAllText($c.AH).Replace('<urlCompression doDynamicCompression="true" />', '<urlCompression doDynamicCompression="true" doStaticCompression="false" />')
    [IO.File]::WriteAllText($c.AH, $t); $h = Hash $c.AH
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'ripristino di una location cambiata: STOP senza scrittura' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h)

    # 10 module already installed: apply then restore gives back the same bytes
    $c = New-Case $url 'true' '    <location path="altro"><system.webServer><defaultDocument enabled="true" /></system.webServer></location>'
    $t = [IO.File]::ReadAllText($c.AH).Replace('compstat.dll" />', 'compstat.dll" />' + "`r`n" + '            <add name="DynamicCompressionModule" image="%windir%\System32\inetsrv\compdyn.dll" />')
    [IO.File]::WriteAllBytes($c.AH, [byte[]](@(0xEF, 0xBB, 0xBF) + (New-Object Text.UTF8Encoding($false)).GetBytes($t))); $h = Hash $c.AH
    $r = Run $c @('-Apply')
    Check 'modulo gia installato: apply senza installazione' ($r.Code -eq 0 -and -not (Test-Path -LiteralPath $c.Log) -and (Hash $c.AH) -ne $h)
    $bk = @(Get-ChildItem -LiteralPath $c.Backup -Directory)
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'ripristino: file identico byte per byte' ($r.Code -eq 0 -and (Hash $c.AH) -eq $h)

    # 11 dynamicTypes absent (as on the real server, module never installed): created after the install, removed by restore
    $c = New-Case $url 'none'
    $r = Run $c @()
    Check 'senza dynamicTypes: simulazione senza STOP, annuncia la creazione' ($r.Code -eq 0 -and $r.Out -match 'crea dynamicTypes')
    $r = Run $c @('-Apply')
    $d = Doc $c.AH
    $tx = $d.SelectSingleNode("/configuration/system.webServer/httpCompression/dynamicTypes/add[@mimeType='text/*']")
    Check 'senza dynamicTypes: apply crea text/* acceso e il menu' ($r.Code -eq 0 -and $null -ne $tx -and $tx.GetAttribute('enabled') -eq 'true' -and $null -ne (Loc $d 'www.shop.test/catalog-menu.ashx'))
    Check 'senza dynamicTypes: */* resta spento' ($d.SelectSingleNode("/configuration/system.webServer/httpCompression/dynamicTypes/add[@mimeType='*/*']").GetAttribute('enabled') -eq 'false')
    $r2 = Run $c @('-Apply')
    Check 'senza dynamicTypes: seconda esecuzione GIA FATTO' ($r2.Code -eq 0 -and $r2.Out -match 'GIA FATTO')
    $bk = @(Get-ChildItem -LiteralPath $c.Backup -Directory)
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'senza dynamicTypes: il ripristino toglie dynamicTypes creato' ($r.Code -eq 0 -and $null -eq (Doc $c.AH).SelectSingleNode('/configuration/system.webServer/httpCompression/dynamicTypes'))

    # 12 module installed, dynamicTypes absent: apply + restore = same bytes
    $c = New-Case $url 'none'
    $t = [IO.File]::ReadAllText($c.AH).Replace('compstat.dll" />', 'compstat.dll" />' + "`r`n" + '            <add name="DynamicCompressionModule" image="%windir%\System32\inetsrv\compdyn.dll" />')
    [IO.File]::WriteAllBytes($c.AH, [byte[]](@(0xEF, 0xBB, 0xBF) + (New-Object Text.UTF8Encoding($false)).GetBytes($t))); $h = Hash $c.AH
    $r = Run $c @('-Apply')
    $bk = @(Get-ChildItem -LiteralPath $c.Backup -Directory)
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'senza dynamicTypes: ripristino identico byte per byte' ($r.Code -eq 0 -and (Hash $c.AH) -eq $h)

    # 13 applicationHost already done (as on the real server) but web.config without the rule: not GIA FATTO, rule inserted
    $c = New-Case $url
    $hw = Hash $c.WC
    $r = Run $c @('-Apply')
    $bk1 = @(Get-ChildItem -LiteralPath $c.Backup -Directory)
    Copy-Item -LiteralPath (Join-Path $bk1[0].FullName 'web-1.config') -Destination $c.WC -Force
    $r = Run $c @('-Apply')
    Check 'applicationHost fatto, web.config senza regola: inserita' ($r.Code -eq 0 -and $r.Out -notmatch 'GIA FATTO' -and (WcState $c.WC) -eq 'block')
    $r = Run $c @('-Apply')
    Check 'poi GIA FATTO' ($r.Code -eq 0 -and $r.Out -match 'GIA FATTO')

    # 14 new shop copied from a standard web.config (rule already there): nothing to write in web.config
    $std = "<configuration>`r`n  <connectionStrings configSource=`"connectionStrings.config`" />`r`n  <location path=`"catalog-menu.ashx`">`r`n    <system.webServer>`r`n      <urlCompression doDynamicCompression=`"true`" />`r`n    </system.webServer>`r`n  </location>`r`n</configuration>"
    $c = New-Case $url 'true' '' $std
    $hw = Hash $c.WC
    $r = Run $c @('-Apply')
    Check 'web.config standard con la regola: non riscritto' ($r.Code -eq 0 -and (Hash $c.WC) -eq $hw -and $r.Out -cnotmatch '   WEB\.CONFIG ')

    # 15 urlCompression at root of web.config: STOP, nothing written
    $bad = "<configuration>`r`n  <connectionStrings configSource=`"connectionStrings.config`" />`r`n  <system.webServer><urlCompression doDynamicCompression=`"true`" /></system.webServer>`r`n</configuration>"
    $c = New-Case $url 'true' '' $bad
    $h = Hash $c.AH; $hw = Hash $c.WC
    $r = Run $c @('-Apply')
    Check 'urlCompression alla radice del web.config: STOP senza scritture' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h -and (Hash $c.WC) -eq $hw)

    # 16 rule with an extra attribute: STOP
    $bad2 = $std.Replace('doDynamicCompression="true" />', 'doDynamicCompression="true" doStaticCompression="false" />')
    $c = New-Case $url 'true' '' $bad2
    $r = Run $c @()
    Check 'regola con un attributo in piu: STOP' ($r.Code -eq 2)

    # 17 web.config changed after apply: restore refuses it
    $c = New-Case $url
    $r = Run $c @('-Apply')
    $bk = @(Get-ChildItem -LiteralPath $c.Backup -Directory)
    [IO.File]::AppendAllText($c.WC, '<!-- x -->'); $hw = Hash $c.WC; $h = Hash $c.AH
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'ripristino con web.config cambiato: STOP senza scritture' ($r.Code -eq 2 -and (Hash $c.WC) -eq $hw -and (Hash $c.AH) -eq $h)
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output ('{0} controlli, {1} falliti' -f $script:count, $script:fail)
if ($script:fail -gt 0) { exit 1 }
exit 0
