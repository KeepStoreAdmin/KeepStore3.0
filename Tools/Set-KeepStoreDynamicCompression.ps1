# SERVER-COMPRESSION-1A - turns on IIS dynamic compression ONLY for catalog-menu.ashx of each KeepStore shop (public menu
# panels, no session, no secret, no reflected input). HTML pages with a session are NOT compressed (BREACH: per-session
# token, signed ViewState and RawUrl in the same body); they come with SERVER-COMPRESSION-1B after their protections.
# On the server, as Administrator (Windows PowerShell 5.1):
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreDynamicCompression.ps1            (simulation, no writes)
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreDynamicCompression.ps1 -Apply     (writes)
#   ... -Restore C:\KeepStoreBackup\compression-<date> -Apply   (removes only what -Apply added, puts back the server value)
# Order of -Apply (installing the module turns compression on wherever doDynamicCompression is true, and the IIS default
# is true): (1) server level urlCompression doDynamicCompression="false"; (2) Windows feature Web-Dyn-Compression if the
# module is missing (no restart: if one is required, STOP); (3) <location path="<site>/catalog-menu.ashx"> with
# doDynamicCompression="true" for each KeepStore shop; if httpCompression has no dynamicTypes (module never installed)
# it is created with the IIS defaults (text/*, message/*, javascript on, */* off) and removed again by -Restore;
# for each KeepStore shop (root web.config with connectionStrings.config). applicationHost.config
# is edited as XML, written through a temporary file only if it is still the file that was read, and verified after.
# Nothing secret is printed: only site names, values of urlCompression and fingerprints of applicationHost.config.
[CmdletBinding()]
param(
    [switch]$Apply,
    [string]$Restore,
    [string]$BackupRoot = 'C:\KeepStoreBackup',
    [string]$ApplicationHostPath = (Join-Path $env:windir 'System32\inetsrv\config\applicationHost.config'),
    [string]$TestInstallLog,
    [string]$TestTouchBeforeWrite,
    [switch]$SkipAdminCheck
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

$MenuFile = 'catalog-menu.ashx'
$ShopMarker = 'connectionStrings.config'
$ModuleName = 'DynamicCompressionModule'
$utf8 = New-Object Text.UTF8Encoding($false)
$script:exitCode = 0
function Say([string]$Text) { Write-Output $Text }
function Get-Sha([byte[]]$Bytes) { return ((([Security.Cryptography.SHA256]::Create().ComputeHash($Bytes)) | ForEach-Object { $_.ToString('x2') }) -join '') }
function Read-Host-Config {
    $bytes = [IO.File]::ReadAllBytes($ApplicationHostPath)
    $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $start = if ($bom) { 3 } else { 0 }
    $doc = New-Object Xml.XmlDocument
    $doc.PreserveWhitespace = $true
    $doc.LoadXml($utf8.GetString($bytes, $start, $bytes.Length - $start))
    return [pscustomobject]@{ Doc = $doc; Bom = $bom; Hash = (Get-Sha $bytes) }
}
function Get-Bytes($Doc, [bool]$Bom) {
    $sw = New-Object IO.StringWriter
    $settings = New-Object Xml.XmlWriterSettings
    $settings.OmitXmlDeclaration = ($Doc.FirstChild -isnot [Xml.XmlDeclaration])
    $settings.Encoding = $utf8
    $settings.NewLineHandling = [Xml.NewLineHandling]::None
    $xw = [Xml.XmlWriter]::Create($sw, $settings)
    $Doc.Save($xw); $xw.Dispose()
    $text = $sw.ToString() -replace '^<\?xml version="1.0" encoding="utf-16"\?>', '<?xml version="1.0" encoding="UTF-8"?>'
    $body = $utf8.GetBytes($text)
    if (-not $Bom) { return $body }
    return [byte[]](@(0xEF, 0xBB, 0xBF) + $body)
}
function Write-Host-Config($Cfg) {
    # Written only if applicationHost.config is still the file that was read; temporary file next to it, checked as XML, then
    # File.Replace (keeps the permissions of the original).
    if ($TestTouchBeforeWrite) { [IO.File]::AppendAllText($ApplicationHostPath, ' ') }
    $now = Get-Sha ([IO.File]::ReadAllBytes($ApplicationHostPath))
    if ($now -ne $Cfg.Hash) { throw 'applicationHost.config cambiato da un altro programma: nessuna scrittura' }
    $bytes = Get-Bytes $Cfg.Doc $Cfg.Bom
    $check = New-Object Xml.XmlDocument
    $check.LoadXml($utf8.GetString($bytes, $(if ($Cfg.Bom) { 3 } else { 0 }), $bytes.Length - $(if ($Cfg.Bom) { 3 } else { 0 })))
    $tmp = Join-Path ([IO.Path]::GetDirectoryName($ApplicationHostPath)) ('ks-tmp-' + [guid]::NewGuid().ToString('N') + '.config')
    [IO.File]::WriteAllBytes($tmp, $bytes)
    try { [IO.File]::Replace($tmp, $ApplicationHostPath, [NullString]::Value) } catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw }
}
function Get-ServerUrl($Doc) { return $Doc.SelectSingleNode('/configuration/system.webServer/urlCompression') }
function Get-ServerValue($Doc) {
    $n = Get-ServerUrl $Doc
    if ($null -eq $n) { return 'assente' }
    if (-not $n.HasAttribute('doDynamicCompression')) { return 'assente' }
    return $n.GetAttribute('doDynamicCompression')
}
function Test-Module($Doc) { return $null -ne $Doc.SelectSingleNode("/configuration/system.webServer/globalModules/add[@name='$ModuleName']") }
# The rule that every KeepStore web.config carries (same text as web.config.example): a new shop copied from a standard
# web.config gets menu compression without running this script again (server level off and module are once per server).
$WebConfigBlock = @('  <location path="catalog-menu.ashx">', '    <system.webServer>', '      <urlCompression doDynamicCompression="true" />', '    </system.webServer>', '  </location>')
function Get-WebConfigState([string]$Text) {
    # 'block' = only the exact menu rule; 'none' = no urlCompression at all; 'bad' = anything else (STOP); 'xml' = not XML.
    $d = New-Object Xml.XmlDocument
    try { $d.LoadXml($Text.TrimStart([char]0xFEFF)) } catch { return 'xml' }
    $all = @($d.SelectNodes('//urlCompression'))
    if ($all.Count -eq 0) { return 'none' }
    if ($all.Count -gt 1) { return 'bad' }
    $u = $all[0]
    $ok = $u.Attributes.Count -eq 1 -and $u.GetAttribute('doDynamicCompression') -eq 'true' -and -not $u.HasChildNodes -and
        $u.ParentNode.Name -eq 'system.webServer' -and $u.ParentNode.ParentNode.Name -eq 'location' -and
        $u.ParentNode.ParentNode.GetAttribute('path') -eq $MenuFile -and $u.ParentNode.ParentNode.ParentNode -eq $d.DocumentElement
    if ($ok) { return 'block' }
    return 'bad'
}
function Add-WebConfigBlock([string]$Path, [string]$ExpectedHash) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ((Get-Sha $bytes) -ne $ExpectedHash) { throw ($Path + ': web.config cambiato dopo il controllo: nessuna scrittura') }
    $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $start = if ($bom) { 3 } else { 0 }
    $text = $utf8.GetString($bytes, $start, $bytes.Length - $start)
    $m = [regex]::Matches($text, '</configuration>')
    if ($m.Count -ne 1 -or $text.Substring($m[0].Index + $m[0].Length).Trim().Length -ne 0) { throw ($Path + ': </configuration> non unico o non in fondo') }
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $before = $text.Substring(0, $m[0].Index)
    if (-not $before.EndsWith("`n")) { $before += $nl }
    $new = $before + ($WebConfigBlock -join $nl) + $nl + $text.Substring($m[0].Index)
    if ((Get-WebConfigState $new) -ne 'block') { throw ($Path + ': verifica del blocco non riuscita') }
    $out = $utf8.GetBytes($new)
    if ($bom) { $out = [byte[]](@(0xEF, 0xBB, 0xBF) + $out) }
    $tmp = Join-Path ([IO.Path]::GetDirectoryName($Path)) ('ks-tmp-' + [guid]::NewGuid().ToString('N') + '.config')
    [IO.File]::WriteAllBytes($tmp, $out)
    try { [IO.File]::Replace($tmp, $Path, [NullString]::Value) } catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw }
    return (Get-Sha $out)
}
function Get-Shops($Doc) {
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($site in @($Doc.SelectNodes('/configuration/system.applicationHost/sites/site'))) {
        $vd = $site.SelectSingleNode('application[@path="/"]/virtualDirectory[@path="/"]')
        if ($null -eq $vd) { continue }
        $folder = [Environment]::ExpandEnvironmentVariables($vd.GetAttribute('physicalPath'))
        $wc = Join-Path $folder 'web.config'
        $isShop = $false; $state = 'none'; $hash = ''
        if (Test-Path -LiteralPath $wc -PathType Leaf) {
            $text = [IO.File]::ReadAllText($wc)
            $isShop = $text.Contains('configSource="' + $ShopMarker + '"')
            if ($isShop) { $state = Get-WebConfigState $text; $hash = Get-Sha ([IO.File]::ReadAllBytes($wc)) }
        }
        $list.Add([pscustomobject]@{ Name = $site.GetAttribute('name'); Shop = $isShop; WebConfig = $wc; State = $state; Hash = $hash })
    }
    return $list
}
function Get-LocationUrl($Doc, [string]$Path) {
    foreach ($loc in @($Doc.SelectNodes('/configuration/location'))) {
        if ($loc.GetAttribute('path') -ne $Path) { continue }
        $u = $loc.SelectSingleNode('system.webServer/urlCompression')
        if ($null -ne $u) { return $u }
    }
    return $null
}
function Add-MenuLocation($Doc, [string]$Path) {
    $loc = $Doc.CreateElement('location'); $loc.SetAttribute('path', $Path)
    $ws = $Doc.CreateElement('system.webServer'); $u = $Doc.CreateElement('urlCompression')
    $u.SetAttribute('doDynamicCompression', 'true')
    [void]$ws.AppendChild($u); [void]$loc.AppendChild($ws)
    [void]$Doc.DocumentElement.AppendChild($Doc.CreateWhitespace('    '))
    [void]$Doc.DocumentElement.AppendChild($loc)
    [void]$Doc.DocumentElement.AppendChild($Doc.CreateWhitespace("`r`n"))
}
$DefaultDynamicTypes = '<dynamicTypes><add mimeType="text/*" enabled="true" /><add mimeType="message/*" enabled="true" /><add mimeType="application/x-javascript" enabled="true" /><add mimeType="application/javascript" enabled="true" /><add mimeType="*/*" enabled="false" /></dynamicTypes>'
function Get-DynamicTypes($Doc) { return $Doc.SelectSingleNode('/configuration/system.webServer/httpCompression/dynamicTypes') }
function Add-DynamicTypes($Doc) {
    $frag = $Doc.CreateDocumentFragment(); $frag.InnerXml = $DefaultDynamicTypes
    [void]$Doc.SelectSingleNode('/configuration/system.webServer/httpCompression').AppendChild($frag)
}
function Get-Checks($Doc, $Shops) {
    # Returns the list of STOP reasons (empty = ok).
    $stops = New-Object System.Collections.Generic.List[string]
    $sec = $Doc.SelectSingleNode("/configuration/configSections/sectionGroup[@name='system.webServer']/section[@name='urlCompression']")
    if ($null -ne $sec -and $sec.GetAttribute('overrideModeDefault') -eq 'Deny') { $stops.Add('urlCompression bloccata a livello server (overrideModeDefault=Deny)') }
    $hc = $Doc.SelectSingleNode('/configuration/system.webServer/httpCompression')
    if ($null -eq $hc) { $stops.Add('httpCompression assente') }
    else {
        if ($null -eq $hc.SelectSingleNode("scheme[@name='gzip']")) { $stops.Add('schema gzip assente in httpCompression') }
        # dynamicTypes absent (module never installed): created by -Apply with the IIS defaults; present without text/* on: STOP.
        if ($null -ne $hc.SelectSingleNode('dynamicTypes')) {
            $tx = $hc.SelectSingleNode("dynamicTypes/add[@mimeType='text/*']")
            if ($null -eq $tx -or $tx.GetAttribute('enabled') -ne 'true') { $stops.Add('text/* assente o spento in dynamicTypes (il menu non sarebbe compresso)') }
        }
    }
    $shopNames = @($Shops | Where-Object { $_.Shop } | ForEach-Object { $_.Name })
    if ($shopNames.Count -eq 0) { $stops.Add('nessun negozio KeepStore trovato') }
    foreach ($s in @($Shops | Where-Object { $_.Shop -and $_.State -eq 'bad' })) { $stops.Add($s.Name + ': il web.config contiene urlCompression diverso dalla regola del menu') }
    foreach ($s in @($Shops | Where-Object { $_.Shop -and $_.State -eq 'xml' })) { $stops.Add($s.Name + ': il web.config non e XML valido') }
    foreach ($loc in @($Doc.SelectNodes('/configuration/location'))) {
        $u = $loc.SelectSingleNode('system.webServer/urlCompression')
        if ($null -eq $u -or -not $u.HasAttribute('doDynamicCompression')) { continue }
        $p = $loc.GetAttribute('path'); $v = $u.GetAttribute('doDynamicCompression')
        $isMenu = $false
        foreach ($n in $shopNames) { if ($p -eq ($n + '/' + $MenuFile)) { $isMenu = $true } }
        if ($isMenu) { if ($v -ne 'true') { $stops.Add($p + ': doDynamicCompression=' + $v + ' gia presente') } }
        elseif ($v -ne 'false') { $stops.Add('location "' + $p + '" con doDynamicCompression=' + $v + ' (resterebbe compressa)') }
    }
    return $stops
}
function Install-Module {
    if ($TestInstallLog) {
        # Test double: records the server value at install time and adds the module like the Windows feature does.
        $cfg = Read-Host-Config
        Add-Content -LiteralPath $TestInstallLog -Value ('INSTALL server=' + (Get-ServerValue $cfg.Doc))
        $gm = $cfg.Doc.SelectSingleNode('/configuration/system.webServer/globalModules')
        $a = $cfg.Doc.CreateElement('add'); $a.SetAttribute('name', $ModuleName); $a.SetAttribute('image', '%windir%\System32\inetsrv\compdyn.dll')
        [void]$gm.AppendChild($a)
        Write-Host-Config $cfg
        return
    }
    $r = Install-WindowsFeature -Name Web-Dyn-Compression
    if (-not $r.Success) { throw 'installazione di Web-Dyn-Compression non riuscita' }
    if ([string]$r.RestartNeeded -ne 'No') { throw ('installazione fatta ma Windows chiede un riavvio (' + [string]$r.RestartNeeded + '): nessuna location aggiunta; riavvia quando puoi e rilancia -Apply') }
}

if (-not $SkipAdminCheck) {
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) { Say 'STOP: apri PowerShell come Amministratore.'; exit 1 }
}
if (-not (Test-Path -LiteralPath $ApplicationHostPath -PathType Leaf)) { Say 'STOP: applicationHost.config non trovato'; exit 2 }

# ---------- Restore ----------
if ($Restore) {
    $mf = Join-Path $Restore 'manifest.json'
    if (-not (Test-Path -LiteralPath $mf -PathType Leaf)) { Say 'STOP: manifest.json non trovato nella cartella indicata'; exit 2 }
    $m = Get-Content -LiteralPath $mf -Raw | ConvertFrom-Json
    $cfg = Read-Host-Config
    $todo = New-Object System.Collections.Generic.List[string]
    foreach ($p in @($m.Added)) {
        $u = Get-LocationUrl $cfg.Doc $p
        if ($null -eq $u) { Say ('GIA TOLTA ' + $p); continue }
        $loc = $u.ParentNode.ParentNode
        if ($u.GetAttribute('doDynamicCompression') -ne 'true' -or $loc.ChildNodes.Count -ne 1 -or $u.ParentNode.ChildNodes.Count -ne 1 -or $u.Attributes.Count -ne 1) {
            Say ('STOP ' + $p + ': la location e stata cambiata dopo -Apply, non la tocco'); $script:exitCode = 2; continue
        }
        $todo.Add($p)
        if ($Apply) {
            $next = $loc.NextSibling; $prev = $loc.PreviousSibling
            [void]$loc.ParentNode.RemoveChild($loc)
            if ($null -ne $next -and $next.NodeType -eq [Xml.XmlNodeType]::Whitespace -and $next.Value -eq "`r`n") { [void]$next.ParentNode.RemoveChild($next) }
            if ($null -ne $prev -and $prev.NodeType -eq [Xml.XmlNodeType]::Whitespace -and $prev.Value.EndsWith('    ')) { if ($prev.Value -eq '    ') { [void]$prev.ParentNode.RemoveChild($prev) } else { $prev.Value = $prev.Value.Substring(0, $prev.Value.Length - 4) } }
        }
        Say ('TOGLIERE ' + $p)
    }
    if (($m.PSObject.Properties.Name -contains 'TypesCreated') -and $m.TypesCreated) {
        $dt = Get-DynamicTypes $cfg.Doc
        $ref = New-Object Xml.XmlDocument; $ref.LoadXml($DefaultDynamicTypes)
        if ($null -eq $dt) { Say 'GIA TOLTO dynamicTypes' }
        elseif ($dt.OuterXml -cne $ref.DocumentElement.OuterXml) { Say 'STOP dynamicTypes cambiato dopo -Apply, non lo tocco'; $script:exitCode = 2 }
        else { Say 'TOGLIERE dynamicTypes creato da -Apply'; if ($Apply) { [void]$dt.ParentNode.RemoveChild($dt) } }
    }
    $wcTodo = New-Object System.Collections.Generic.List[object]
    if ($m.PSObject.Properties.Name -contains 'WebConfigs') {
        foreach ($w in @($m.WebConfigs)) {
            if (-not (Test-Path -LiteralPath $w.Path -PathType Leaf)) { Say ('STOP ' + $w.Site + ': web.config assente'); $script:exitCode = 2; continue }
            $h = Get-Sha ([IO.File]::ReadAllBytes($w.Path))
            if ($h -eq $w.HashBefore) { Say ('GIA RIPRISTINATO web.config ' + $w.Site); continue }
            if ($h -ne $w.HashAfter -or (Get-Sha ([IO.File]::ReadAllBytes($w.Copy))) -ne $w.HashBefore) { Say ('STOP ' + $w.Site + ': web.config cambiato dopo -Apply, non lo tocco'); $script:exitCode = 2; continue }
            Say ('RIMETTERE web.config ' + $w.Site); $wcTodo.Add($w)
        }
    }
    $now = Get-ServerValue $cfg.Doc
    if ($now -ne 'false') { Say ('server: doDynamicCompression=' + $now + ' (cambiato dopo -Apply), non lo tocco') }
    else {
        Say ('server: doDynamicCompression torna a ' + $m.ServerBefore)
        if ($Apply) {
            $n = Get-ServerUrl $cfg.Doc
            if ($m.ServerBefore -eq 'assente') { $n.RemoveAttribute('doDynamicCompression') } else { $n.SetAttribute('doDynamicCompression', [string]$m.ServerBefore) }
            if ($m.ElementCreated -and $n.Attributes.Count -eq 0 -and -not $n.HasChildNodes) {
                $prev = $n.PreviousSibling
                [void]$n.ParentNode.RemoveChild($n)
                if ($null -ne $prev -and $prev.NodeType -eq [Xml.XmlNodeType]::Whitespace) { [void]$prev.ParentNode.RemoveChild($prev) }
            }
        }
    }
    if (-not $Apply) { Say 'SIMULAZIONE: nessuna scrittura. Rilancia con -Apply.'; exit $script:exitCode }
    if ($script:exitCode -ne 0) { Say 'STOP: nessuna scrittura.'; exit $script:exitCode }
    Write-Host-Config $cfg
    foreach ($w in $wcTodo) {
        $tmp = Join-Path ([IO.Path]::GetDirectoryName($w.Path)) ('ks-tmp-' + [guid]::NewGuid().ToString('N') + '.config')
        [IO.File]::WriteAllBytes($tmp, [IO.File]::ReadAllBytes($w.Copy))
        try { [IO.File]::Replace($tmp, $w.Path, [NullString]::Value) } catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw }
    }
    Say 'RIPRISTINATO (il modulo di compressione resta installato, spento a livello server come prima di -Apply se era spento).'
    Say ('impronta applicationHost.config: ' + (Get-Sha ([IO.File]::ReadAllBytes($ApplicationHostPath))).Substring(0, 16))
    exit 0
}

# ---------- Simulation / Apply ----------
$cfg = Read-Host-Config
$shops = Get-Shops $cfg.Doc
$module = Test-Module $cfg.Doc
$serverBefore = Get-ServerValue $cfg.Doc
Say ('modulo ' + $ModuleName + ': ' + $(if ($module) { 'installato' } else { 'NON installato' }))
Say ('server: doDynamicCompression=' + $serverBefore + $(if ($serverBefore -eq 'assente') { ' (predefinito di IIS: true)' } else { '' }))
foreach ($s in $shops) { Say ($s.Name + ' | ' + $(if ($s.Shop) { 'negozio KeepStore' } else { 'IGNORATO (non KeepStore)' })) }
$stops = @(Get-Checks $cfg.Doc $shops)
foreach ($s in $stops) { Say ('STOP ' + $s) }
if ($stops.Count -gt 0) { Say 'STOP: nessuna scrittura.'; exit 2 }

$menuPaths = @($shops | Where-Object { $_.Shop } | ForEach-Object { $_.Name + '/' + $MenuFile })
$missing = @($menuPaths | Where-Object { $null -eq (Get-LocationUrl $cfg.Doc $_) })
$typesAbsent = $null -eq (Get-DynamicTypes $cfg.Doc)
$noBlock = @($shops | Where-Object { $_.Shop -and $_.State -eq 'none' })
if ($serverBefore -eq 'false' -and $module -and $missing.Count -eq 0 -and -not $typesAbsent -and $noBlock.Count -eq 0) { Say 'GIA FATTO: compressione spenta a livello server e accesa solo per il menu di ogni negozio.'; exit 0 }
Say ('piano: 1) server doDynamicCompression=false' + $(if ($serverBefore -eq 'false') { ' (gia)' } else { '' }) + '; 2) ' + $(if ($module) { 'modulo gia installato' } else { 'installa Web-Dyn-Compression' }) + '; 3) ' + $(if ($typesAbsent) { 'crea dynamicTypes con i predefiniti di IIS (text/*), ' } else { '' }) + 'accende ' + $missing.Count + ' menu')
foreach ($p in $missing) { Say ('   ACCENDE ' + $p) }
Say ('4) regola del menu nel web.config di ' + $noBlock.Count + ' negozi (riavvio della sola applicazione del negozio, sessioni perse)')
foreach ($s in $noBlock) { Say ('   WEB.CONFIG ' + $s.Name) }
if (-not $Apply) { Say 'SIMULAZIONE: nessuna scrittura. Rilancia con -Apply.'; exit 0 }

$backup = Join-Path $BackupRoot ('compression-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
New-Item -ItemType Directory -Force -Path $backup | Out-Null
if (-not $SkipAdminCheck) { & icacls.exe $backup /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'permessi della cartella di copia non impostati' } }
Copy-Item -LiteralPath $ApplicationHostPath -Destination (Join-Path $backup 'applicationHost.config')
$elementCreated = $null -eq (Get-ServerUrl $cfg.Doc)
$manifest = [pscustomobject]@{ ServerBefore = $serverBefore; ElementCreated = $elementCreated; Added = $missing; HashBefore = $cfg.Hash; TypesCreated = $false; WebConfigs = @() }
$manifest | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $backup 'manifest.json') -Encoding UTF8
Say ('copia: ' + $backup)

# 1) server level off, before the module exists
if ($serverBefore -ne 'false') {
    $n = Get-ServerUrl $cfg.Doc
    if ($null -eq $n) {
        $n = $cfg.Doc.CreateElement('urlCompression')
        $ws = $cfg.Doc.SelectSingleNode('/configuration/system.webServer')
        [void]$ws.AppendChild($cfg.Doc.CreateWhitespace('  '))
        [void]$ws.AppendChild($n)
        [void]$ws.AppendChild($cfg.Doc.CreateWhitespace("`r`n    "))
    }
    $n.SetAttribute('doDynamicCompression', 'false')
    Write-Host-Config $cfg
    Say 'FATTO 1: compressione dinamica spenta a livello server'
}
# 2) module
if (-not $module) { Install-Module; Say 'FATTO 2: modulo installato' }
# 3) menu locations (re-read: the feature install changed the file)
$cfg = Read-Host-Config
if ((Get-ServerValue $cfg.Doc) -ne 'false') { throw 'dopo il passo 1 il server non e piu false: nessuna location aggiunta' }
$typesCreated = $false
if ($null -eq (Get-DynamicTypes $cfg.Doc)) { Add-DynamicTypes $cfg.Doc; $typesCreated = $true }
foreach ($p in $missing) { Add-MenuLocation $cfg.Doc $p }
if ($missing.Count -gt 0 -or $typesCreated) {
    if ($typesCreated) { $manifest.TypesCreated = $true; $manifest | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $backup 'manifest.json') -Encoding UTF8 }
    Write-Host-Config $cfg
    if ($typesCreated) { Say 'FATTO 3: dynamicTypes creato con i predefiniti di IIS' }
}
# 4) web.config of each shop without the rule (copy first; manifest keeps the fingerprint after the write)
$done = New-Object System.Collections.Generic.List[object]
$i = 0
foreach ($s in $noBlock) {
    $i++
    $copy = Join-Path $backup ('web-' + $i + '.config')
    Copy-Item -LiteralPath $s.WebConfig -Destination $copy
    $after = Add-WebConfigBlock $s.WebConfig $s.Hash
    $done.Add([pscustomobject]@{ Site = $s.Name; Path = $s.WebConfig; Copy = $copy; HashBefore = $s.Hash; HashAfter = $after })
    $manifest.WebConfigs = [object[]]$done.ToArray()
    $manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $backup 'manifest.json') -Encoding UTF8
    Say ('FATTO 4: web.config ' + $s.Name)
}
foreach ($s in @(Get-Shops (Read-Host-Config).Doc | Where-Object { $_.Shop })) { if ($s.State -ne 'block') { Say ('STOP: ' + $s.Name + ' senza la regola nel web.config dopo la scrittura'); exit 2 } }
# verify
$cfg = Read-Host-Config
$tx = $cfg.Doc.SelectSingleNode("/configuration/system.webServer/httpCompression/dynamicTypes/add[@mimeType='text/*']")
$ok = (Get-ServerValue $cfg.Doc) -eq 'false' -and (Test-Module $cfg.Doc) -and $null -ne $tx -and $tx.GetAttribute('enabled') -eq 'true'
foreach ($p in $menuPaths) { $u = Get-LocationUrl $cfg.Doc $p; if ($null -eq $u -or $u.GetAttribute('doDynamicCompression') -ne 'true') { $ok = $false } }
if (-not $ok) { Say ('STOP: verifica finale non riuscita; ripristino con -Restore ' + $backup + ' -Apply'); exit 2 }
foreach ($p in $missing) { Say ('FATTO 3: ' + $p) }
Say ('impronta applicationHost.config: ' + $cfg.Hash.Substring(0, 16))
Say ('Ripristino: -Restore ' + $backup + ' -Apply')
exit 0
