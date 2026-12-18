# SITE-STATIC-COMPRESSION-1B - tests of Tools/Set-KeepStoreStaticCompression.ps1 on a synthetic applicationHost.config and
# IIS schema in a temporary folder (no IIS, no real server file). appcmd is replaced by a fake .cmd (-AppCmdPath).
# Usage: powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Test-StaticCompressionScript.ps1 [-Script <path>]
[CmdletBinding()]
param([string]$Script)
$ErrorActionPreference = 'Stop'
if (-not $Script) { $Script = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'Set-KeepStoreStaticCompression.ps1' }
Set-StrictMode -Version 2.0
$script:fail = 0; $script:count = 0
function Check([string]$Name, [bool]$Ok) { $script:count++; if ($Ok) { Write-Output ('PASS ' + $Name) } else { Write-Output ('FAIL ' + $Name); $script:fail++ } }
$utf8 = New-Object Text.UTF8Encoding($false)
$Attr = ' staticCompressionIgnoreHitFrequency="true"'
$root = Join-Path ([IO.Path]::GetTempPath()) ('ks-scomp-' + [guid]::NewGuid().ToString('N'))

# Deliberately not what XmlDocument would write: single quotes, lower-case encoding, tabs, BOM, CRLF.
$BaseXml = @"
<?xml version='1.0' encoding='utf-8'?>
<configuration>
    <!-- KS_COMMENT -->
    <system.applicationHost>
        <sites>
            <site name='www.shop.test' id='1'><application path='/'><virtualDirectory path='/' physicalPath='C:\shop' /></application></site>
            <site name='www.other.test' id='2'><application path='/'><virtualDirectory path='/' physicalPath='C:\other' /></application></site>
        </sites>
    </system.applicationHost>
    <system.webServer>
		<httpCompression directory='%SystemDrive%\inetpub\temp\IIS Temporary Compressed Files' maxDiskSpaceUsage='100'>
            <scheme name='gzip' dll='%Windir%\system32\inetsrv\gzip.dll' />
            <staticTypes><add mimeType='text/*' enabled='true' /></staticTypes>
        </httpCompression>
        <urlCompression />
    </system.webServer>
KS_EXTRA
</configuration>
"@
$SchemaOk = "<configSchema>`r`n  <sectionSchema name=`"system.webServer/httpCompression`">`r`n    <attribute name=`"directory`" type=`"string`" />`r`n    <attribute name=`"staticCompressionIgnoreHitFrequency`" type=`"bool`" defaultValue=`"false`" />`r`n  </sectionSchema>`r`n  <sectionSchema name=`"system.webServer/serverRuntime`">`r`n    <attribute name=`"staticCompressionIgnoreHitFrequency`" type=`"bool`" />`r`n  </sectionSchema>`r`n</configSchema>"
$SchemaNo = $SchemaOk.Replace("    <attribute name=`"staticCompressionIgnoreHitFrequency`" type=`"bool`" defaultValue=`"false`" />`r`n", '')

function New-Case([string]$Comment = 'commento', [string]$Extra = '', [string]$Schema = $SchemaOk, [string]$TagAttrs = '') {
    $dir = Join-Path $root ([guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $dir, (Join-Path $dir 'backup') | Out-Null
    $xml = $BaseXml.Replace('KS_COMMENT', $Comment).Replace('KS_EXTRA', $Extra)
    if ($TagAttrs) { $xml = $xml.Replace("<httpCompression directory=", "<httpCompression$TagAttrs directory=") }
    $xml = $xml.Replace("`r`n", "`n").Replace("`n", "`r`n")
    $ah = Join-Path $dir 'applicationHost.config'
    [IO.File]::WriteAllBytes($ah, [byte[]](@(0xEF, 0xBB, 0xBF) + $utf8.GetBytes($xml)))
    $schemaPath = Join-Path $dir 'IIS_schema.xml'
    [IO.File]::WriteAllText($schemaPath, $Schema)
    $ok = Join-Path $dir 'appcmd-ok.cmd'; [IO.File]::WriteAllText($ok, "@type `"%KS_FAKE_AH%`"`r`n@exit /b 0`r`n")
    $bad = Join-Path $dir 'appcmd-bad.cmd'; [IO.File]::WriteAllText($bad, "@echo ERROR ( message:Configuration error )`r`n@exit /b 13`r`n")
    return [pscustomobject]@{ Dir = $dir; AH = $ah; Schema = $schemaPath; Backup = (Join-Path $dir 'backup'); AppOk = $ok; AppBad = $bad }
}
function Run($Case, [string[]]$Extra, [switch]$BadAppCmd) {
    $app = if ($BadAppCmd) { $Case.AppBad } else { $Case.AppOk }
    $env:KS_FAKE_AH = $Case.AH
    $a = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $Script, '-SkipAdminCheck', '-ApplicationHostPath', $Case.AH, '-SchemaPath', $Case.Schema, '-AppCmdPath', $app, '-BackupRoot', $Case.Backup) + $Extra
    $ErrorActionPreference = 'Continue'
    $out = & powershell.exe @a 2>&1 | Out-String
    return [pscustomobject]@{ Out = $out; Code = $LASTEXITCODE }
}
function Hash([string]$Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Bytes([string]$Path) { return [IO.File]::ReadAllBytes($Path) }
function Text([string]$Path) { $b = Bytes $Path; return $utf8.GetString($b, 3, $b.Length - 3) }
function Backups($Case) { return , @(Get-ChildItem -LiteralPath $Case.Backup -Directory) }

try {
    # 1 simulation
    $c = New-Case; $h = Hash $c.AH
    $r = Run $c @()
    Check 'simulazione esce 0 senza scritture ne copie' ($r.Code -eq 0 -and (Hash $c.AH) -eq $h -and (Backups $c).Count -eq 0)
    Check 'simulazione: annuncia il piano e i siti' ($r.Out -match 'SIMULAZIONE' -and $r.Out -match 'www\.shop\.test' -and $r.Out -match 'www\.other\.test')
    Check 'simulazione: avviso sul riciclo e misura' ($r.Out -match 'poco traffico')

    # 2 apply: original bytes with only the attribute inserted after <httpCompression
    $before = Text $c.AH
    $r = Run $c @('-Apply')
    $after = Text $c.AH
    Check 'apply esce 0' ($r.Code -eq 0)
    Check 'apply: solo l attributo inserito, il resto identico' ($after -ceq $before.Replace('<httpCompression directory=', '<httpCompression' + $Attr + ' directory='))
    Check 'apply: BOM conservato' ((Bytes $c.AH)[0] -eq 0xEF)
    $bk = Backups $c
    Check 'apply: una copia identica e il manifest' ($bk.Count -eq 1 -and (Hash (Join-Path $bk[0].FullName 'applicationHost.config')) -eq $h -and (Test-Path (Join-Path $bk[0].FullName 'manifest.json')))
    Check 'apply: nessun file temporaneo accanto' (@(Get-ChildItem -LiteralPath $c.Dir -Filter 'ks-*').Count -eq 0)

    # 3 second run
    $h2 = Hash $c.AH
    $r = Run $c @('-Apply')
    Check 'seconda esecuzione: GIA FATTO senza scritture' ($r.Code -eq 0 -and $r.Out -match 'GIA FATTO' -and (Hash $c.AH) -eq $h2 -and (Backups $c).Count -eq 1)

    # 4 restore: simulation, then byte-identical
    $r = Run $c @('-Restore', $bk[0].FullName)
    Check 'ripristino simulato: nessuna scrittura' ($r.Code -eq 0 -and (Hash $c.AH) -eq $h2)
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'ripristino: byte identici all originale' ($r.Code -eq 0 -and (Hash $c.AH) -eq $h)
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'secondo ripristino: gia ripristinato, nessuna scrittura' ($r.Code -eq 0 -and (Hash $c.AH) -eq $h)

    # 5 restore after a foreign change: only the attribute removed, the foreign change kept
    $c = New-Case; $before = Text $c.AH
    $r = Run $c @('-Apply'); $bk = Backups $c
    $t = (Text $c.AH).Replace('<urlCompression />', '<urlCompression doStaticCompression="true" />')
    [IO.File]::WriteAllBytes($c.AH, [byte[]](@(0xEF, 0xBB, 0xBF) + $utf8.GetBytes($t)))
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'ripristino selettivo: modifica estranea conservata, attributo tolto' ($r.Code -eq 0 -and (Text $c.AH) -ceq $before.Replace('<urlCompression />', '<urlCompression doStaticCompression="true" />'))

    # 6 schema without the attribute: STOP
    $c = New-Case -Schema $SchemaNo; $h = Hash $c.AH
    $r = Run $c @('-Apply')
    Check 'schema senza attributo: STOP senza scritture' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h -and (Backups $c).Count -eq 0)

    # 7 two httpCompression: STOP
    $c = New-Case -Extra "    <location path='www.other.test'><system.webServer><httpCompression /></system.webServer></location>"; $h = Hash $c.AH
    $r = Run $c @('-Apply')
    Check 'due httpCompression: STOP senza scritture' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h)

    # 8 the sequence inside a comment: STOP
    $c = New-Case -Comment 'vecchio <httpCompression> spento'; $h = Hash $c.AH
    $r = Run $c @('-Apply')
    Check 'sequenza in un commento: STOP senza scritture' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h)

    # 9 value false already there: STOP
    $c = New-Case -TagAttrs ' staticCompressionIgnoreHitFrequency="false"'; $h = Hash $c.AH
    $r = Run $c @('-Apply')
    Check 'valore false gia presente: STOP senza scritture' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h)

    # 10 a foreign write inside the window: the foreign change wins, our attribute is not there
    $c = New-Case
    $r = Run $c @('-Apply', '-TestTouchBeforeWrite')
    $t = Text $c.AH
    Check 'scrittura concorrente: errore, modifica altrui conservata, nessun attributo' ($r.Code -ne 0 -and $t.EndsWith('<!-- altro -->') -and -not $t.Contains('staticCompressionIgnoreHitFrequency'))
    Check 'scrittura concorrente: nessun file temporaneo accanto' (@(Get-ChildItem -LiteralPath $c.Dir -Filter 'ks-*').Count -eq 0)

    # 11 appcmd refuses the new file: original bytes put back automatically
    $c = New-Case; $h = Hash $c.AH
    $r = Run $c @('-Apply') -BadAppCmd
    Check 'appcmd rifiuta: byte originali rimessi e STOP' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h -and $r.Out -match 'appcmd')

    # 12 attribute changed after apply: restore refuses
    $c = New-Case
    $r = Run $c @('-Apply'); $bk = Backups $c
    $t = (Text $c.AH).Replace($Attr, ' staticCompressionIgnoreHitFrequency="false"')
    [IO.File]::WriteAllBytes($c.AH, [byte[]](@(0xEF, 0xBB, 0xBF) + $utf8.GetBytes($t))); $h = Hash $c.AH
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'ripristino con attributo cambiato: STOP senza scritture' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h)

    # 13 the backup copy was altered: restore does not put it back blindly
    $c = New-Case
    $r = Run $c @('-Apply'); $bk = Backups $c
    [IO.File]::AppendAllText((Join-Path $bk[0].FullName 'applicationHost.config'), '<!-- x -->'); $h = Hash $c.AH
    $r = Run $c @('-Restore', $bk[0].FullName, '-Apply')
    Check 'copia alterata: nessun ripristino cieco' ($r.Code -eq 2 -and (Hash $c.AH) -eq $h)
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item Env:\KS_FAKE_AH -ErrorAction SilentlyContinue
}
Write-Output ('{0} controlli, {1} falliti' -f $script:count, $script:fail)
if ($script:fail -gt 0) { exit 1 }
exit 0
