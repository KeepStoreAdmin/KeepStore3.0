# CONNECTIONSTRINGS-CONFIG-SOURCE-1A - moves the connectionStrings section of each KeepStore site out of web.config into
# connectionStrings.config, a file that lives only on the server next to web.config (like machineKey.config).
# On the server, as Administrator (Windows PowerShell 5.1):
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreConnectionStringsFile.ps1 -AllIisSites            (simulation)
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreConnectionStringsFile.ps1 -AllIisSites -Apply     (writes)
#   ... -SitePath C:\inetpub\wwwroot\www.example.it -Apply      (one site)
#   ... -Restore C:\KeepStoreBackup\connectionstrings-<date> -Apply    (puts back the copied web.config files)
# Targets: only <physicalPath>\web.config of the root application of each IIS site, never subfolders; same folder once.
# The section is moved as it is (clear, remove, every add, comments); nothing is generated. An encrypted section, a section
# inside <location>, a second occurrence (also in a comment) or any configSource other than the exact reference: STOP.
# Preflight of every site before any write, proof on a copy read by .NET (same entries, order, providers and values);
# one STOP stops everything. connectionStrings.config is written first with the permissions of web.config (not referenced:
# no restart), then web.config (one restart of that site). Values are never printed: only names and a database fingerprint.
[CmdletBinding()]
param(
    [string[]]$SitePath,
    [switch]$AllIisSites,
    [switch]$Apply,
    [string]$Restore,
    [string]$BackupRoot = 'C:\KeepStoreBackup',
    [string]$ApplicationHostPath = (Join-Path $env:windir 'System32\inetsrv\config\applicationHost.config'),
    [string]$TestFailAfterFile,
    [switch]$SkipAdminCheck
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
Add-Type -AssemblyName System.Web, System.Configuration, System.Data

$FileName = 'connectionStrings.config'
$Reference = '<connectionStrings configSource="' + $FileName + '" />'
$utf8 = New-Object Text.UTF8Encoding($false)
$strictUtf8 = New-Object Text.UTF8Encoding($false, $true)
$script:exitCode = 0
function Say([string]$Text) { Write-Output $Text }
function Get-Sha([byte[]]$Bytes) { return ((([Security.Cryptography.SHA256]::Create().ComputeHash($Bytes)) | ForEach-Object { $_.ToString('x2') }) -join '') }
function Read-Text([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $start = if ($bom) { 3 } else { 0 }
    return [pscustomobject]@{ Text = $strictUtf8.GetString($bytes, $start, $bytes.Length - $start); Bom = $bom }
}
function Get-Bytes([string]$Text, [bool]$Bom) {
    $body = $utf8.GetBytes($Text)
    if (-not $Bom) { return $body }
    return [byte[]](@(0xEF, 0xBB, 0xBF) + $body)
}
function Read-NetSet([string]$Folder) {
    $map = New-Object System.Web.Configuration.WebConfigurationFileMap
    $map.VirtualDirectories.Add('/', (New-Object System.Web.Configuration.VirtualDirectoryMapping($Folder, $true)))
    $s = [System.Web.Configuration.WebConfigurationManager]::OpenMappedWebConfiguration($map, '/').GetSection('connectionStrings')
    $items = @($s.ConnectionStrings | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Provider = $_.ProviderName; Value = $_.ConnectionString } })
    $key = (@($items | ForEach-Object { $_.Name + [char]1 + $_.Provider + [char]1 + $_.Value }) -join [string][char]2)
    $main = @($items | Where-Object { $_.Name -ceq 'EntropicConnectionString' })
    $print = ''
    if ($main.Count -eq 1 -and -not [string]::IsNullOrWhiteSpace($main[0].Value)) {
        $b = New-Object System.Data.Common.DbConnectionStringBuilder
        $b.set_ConnectionString($main[0].Value)   # property setter: on a dictionary PowerShell would add a key instead
        $server = ''; $port = ''; $database = ''
        $v = $null
        foreach ($k in @('server', 'host', 'data source', 'datasource', 'address', 'addr', 'network address')) { if ($b.TryGetValue($k, [ref]$v) -and $server -eq '') { $server = [string]$v } }
        if ($b.TryGetValue('port', [ref]$v)) { $port = [string]$v }
        foreach ($k in @('database', 'initial catalog')) { if ($b.TryGetValue($k, [ref]$v) -and $database -eq '') { $database = [string]$v } }
        $h = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($server.Trim().ToLowerInvariant() + '|' + $port.Trim() + '|' + $database.Trim().ToLowerInvariant()))
        $print = ((($h | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 16))
    }
    return [pscustomobject]@{ Source = $s.SectionInformation.ConfigSource; Key = $key; Count = $items.Count; Names = (@($items | ForEach-Object { $_.Name }) -join ', '); Print = $print; HasMain = ($print -ne '') }
}
function Get-Targets {
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $list = New-Object System.Collections.Generic.List[object]
    $folders = @()
    if ($SitePath) { $folders = @($SitePath | ForEach-Object { [pscustomobject]@{ Folder = $_; Explicit = $true } }) }
    if ($AllIisSites) {
        [xml]$ahc = [IO.File]::ReadAllText($ApplicationHostPath)
        foreach ($vd in @($ahc.SelectNodes('/configuration/system.applicationHost/sites/site/application[@path="/"]/virtualDirectory[@path="/"]'))) {
            $folders += [pscustomobject]@{ Folder = [Environment]::ExpandEnvironmentVariables($vd.GetAttribute('physicalPath')); Explicit = $false }
        }
    }
    foreach ($f in $folders) {
        $full = [IO.Path]::GetFullPath($f.Folder).TrimEnd('\')
        if (-not $seen.Add($full)) { continue }
        $wc = Join-Path $full 'web.config'
        if (-not (Test-Path -LiteralPath $wc -PathType Leaf)) { if ($f.Explicit) { Say ('STOP ' + $full + ' | web.config assente'); $script:exitCode = 2 }; continue }
        $list.Add([pscustomobject]@{ Folder = $full; WebConfig = $wc; Explicit = $f.Explicit })
    }
    return $list
}
function Get-Plan($Target) {
    $p = [pscustomobject]@{ Target = $Target; Action = ''; Reason = ''; NewWebText = $null; Bom = $false; FileText = $null; Before = $null; Info = '' }
    try { $read = Read-Text $Target.WebConfig } catch { $p.Action = 'STOP'; $p.Reason = 'web.config non leggibile come UTF-8'; return $p }
    $p.Bom = $read.Bom
    $text = $read.Text
    try { $doc = New-Object System.Xml.XmlDocument; $doc.LoadXml($text) } catch { $p.Action = 'STOP'; $p.Reason = 'web.config non e XML valido'; return $p }
    $nodes = @($doc.SelectNodes('//*[local-name()="connectionStrings"]'))
    $csFile = Join-Path $Target.Folder $FileName
    $textCount = [regex]::Matches($text, '(?i)<connectionStrings\b').Count
    if ($nodes.Count -eq 0 -and $textCount -eq 0) {
        if (-not $Target.Explicit) { $p.Action = 'IGNORATO'; $p.Reason = 'nessuna stringa di connessione (con -AllIisSites si toccano solo i siti che la hanno)'; return $p }
        $p.Action = 'STOP'; $p.Reason = 'nessuna stringa di connessione da spostare'; return $p
    }
    if ($nodes.Count -ne 1 -or $textCount -ne 1) { $p.Action = 'STOP'; $p.Reason = 'connectionStrings ripetuta nel testo (anche commentata)'; return $p }
    $node = $nodes[0]
    if ($node.ParentNode -ne $doc.DocumentElement -or $doc.DocumentElement.Name -ne 'configuration') { $p.Action = 'STOP'; $p.Reason = 'connectionStrings fuori da configuration (location?)'; return $p }
    if ($node.HasAttribute('configSource')) {
        if ($node.GetAttribute('configSource') -cne $FileName -or $node.Attributes.Count -ne 1 -or $node.HasChildNodes) { $p.Action = 'STOP'; $p.Reason = 'configSource diverso dal riferimento esatto a connectionStrings.config'; return $p }
        if (-not (Test-Path -LiteralPath $csFile -PathType Leaf)) { $p.Action = 'STOP'; $p.Reason = 'configSource senza connectionStrings.config: il sito non parte'; return $p }
        try { [xml]$ext = (Read-Text $csFile).Text } catch { $p.Action = 'STOP'; $p.Reason = 'connectionStrings.config non valido'; return $p }
        if ($ext.DocumentElement.HasAttribute('configProtectionProvider')) { $p.Action = 'STOP'; $p.Reason = 'connectionStrings.config cifrato: fuori da questo script'; return $p }
        try { $set = Read-NetSet $Target.Folder } catch { $p.Action = 'STOP'; $p.Reason = 'connectionStrings.config non letto da .NET'; return $p }
        if (-not $set.HasMain) { $p.Action = 'STOP'; $p.Reason = 'connectionStrings.config senza EntropicConnectionString'; return $p }
        $p.Action = 'GIA FATTO'; $p.Info = $set.Count.ToString() + ' voci (' + $set.Names + ') | database ' + $set.Print
        return $p
    }
    if ($node.HasAttribute('configProtectionProvider') -or @($node.SelectNodes('*[local-name()="EncryptedData"]')).Count -gt 0) { $p.Action = 'STOP'; $p.Reason = 'sezione cifrata: la cifratura e un task futuro, nessuno spostamento'; return $p }
    if ($node.Attributes.Count -ne 0) { $p.Action = 'STOP'; $p.Reason = 'connectionStrings con attributi non previsti'; return $p }
    if (@($node.SelectNodes('*[local-name()="add"]')).Count -eq 0) { $p.Action = 'STOP'; $p.Reason = 'connectionStrings senza voci'; return $p }
    $m = [regex]::Matches($text, '(?is)<connectionStrings\b[^>]*?/>|<connectionStrings\b[^>]*?>.*?</connectionStrings\s*>')
    if ($m.Count -ne 1) { $p.Action = 'STOP'; $p.Reason = 'elemento connectionStrings non riconosciuto nel testo'; return $p }
    try { $p.Before = Read-NetSet $Target.Folder } catch { $p.Action = 'STOP'; $p.Reason = 'web.config non letto da .NET'; return $p }
    if (-not $p.Before.HasMain) { $p.Action = 'STOP'; $p.Reason = 'EntropicConnectionString assente o vuota'; return $p }
    $p.FileText = '<?xml version="1.0" encoding="utf-8"?>' + "`r`n" + $m[0].Value + "`r`n"
    $p.NewWebText = $text.Remove($m[0].Index, $m[0].Length).Insert($m[0].Index, $Reference)
    $check = New-Object System.Xml.XmlDocument; $check.LoadXml($p.NewWebText)
    $old = New-Object System.Xml.XmlDocument; $old.LoadXml($text)
    foreach ($d in @($check, $old)) { $n = $d.SelectSingleNode('/configuration/*[local-name()="connectionStrings"]'); [void]$n.ParentNode.RemoveChild($n) }
    if ($check.OuterXml -ne $old.OuterXml) { $p.Action = 'STOP'; $p.Reason = 'la sostituzione cambierebbe altro oltre alla sezione'; return $p }
    if (Test-Path -LiteralPath $csFile) {
        $same = $false
        try {
            [xml]$existing = (Read-Text $csFile).Text
            [xml]$mine = $p.FileText
            $same = $existing.DocumentElement.OuterXml -ceq $mine.DocumentElement.OuterXml
        } catch { $same = $false }
        if (-not $same) { $p.Action = 'STOP'; $p.Reason = 'connectionStrings.config gia presente e diverso dalla sezione in linea'; return $p }
        $p.FileText = $null
        $p.Action = 'RIPRESA'
    } else {
        $p.Action = 'SPOSTATA'
    }
    $p.Info = $p.Before.Count.ToString() + ' voci (' + $p.Before.Names + ') | database ' + $p.Before.Print
    return $p
}
function Test-PlanOnCopy($Plan, [string]$Work) {
    $dir = Join-Path $Work ([guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir | Out-Null
    try {
        [IO.File]::WriteAllBytes((Join-Path $dir 'web.config'), (Get-Bytes $Plan.NewWebText $Plan.Bom))
        $fileText = if ($null -ne $Plan.FileText) { $Plan.FileText } else { (Read-Text (Join-Path $Plan.Target.Folder $FileName)).Text }
        [IO.File]::WriteAllText((Join-Path $dir $FileName), $fileText, $utf8)
        [xml]$nw = $Plan.NewWebText
        foreach ($a in @($nw.SelectNodes('//@configSource'))) {
            $name = $a.Value
            if ($name -eq $FileName) { continue }
            if ($name -match '[\\/:]' -or $name -match '\.\.') { throw 'configSource con percorso' }
            $src = Join-Path $Plan.Target.Folder $name
            if (Test-Path -LiteralPath $src -PathType Leaf) { Copy-Item -LiteralPath $src -Destination (Join-Path $dir $name) }
        }
        $after = Read-NetSet $dir
        if ($after.Key -cne $Plan.Before.Key -or $after.Source -ne $FileName) { throw 'insieme diverso' }
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
}
function New-ProtectedFolder([string]$Path) {
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    if (-not $SkipAdminCheck) { & icacls.exe $Path /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'permessi della cartella di copia non impostati' } }
}
function Get-Sddl([string]$Path) { return [IO.File]::GetAccessControl($Path, [Security.AccessControl.AccessControlSections]::Access).GetSecurityDescriptorSddlForm([Security.AccessControl.AccessControlSections]::Access) }
function Write-NewFile([string]$Path, [byte[]]$Bytes, [string]$AclFrom) {
    # Temporary name ends in .config (blocked by IIS) and gets the permissions of web.config before it takes its final name.
    $tmp = Join-Path ([IO.Path]::GetDirectoryName($Path)) ('ks-tmp-' + [guid]::NewGuid().ToString('N') + '.config')
    try {
        $fs = New-Object IO.FileStream($tmp, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        try { $fs.Write($Bytes, 0, $Bytes.Length) } finally { $fs.Dispose() }
        $sec = New-Object Security.AccessControl.FileSecurity
        $sec.SetSecurityDescriptorSddlForm((Get-Sddl $AclFrom), [Security.AccessControl.AccessControlSections]::Access)
        [IO.File]::SetAccessControl($tmp, $sec)
        [IO.File]::Move($tmp, $Path)
    } catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw }
    if ((Get-Sddl $Path) -cne (Get-Sddl $AclFrom)) { throw 'permessi del file diversi da quelli del web.config' }
}
function Replace-File([string]$Path, [byte[]]$Bytes) {
    $tmp = Join-Path ([IO.Path]::GetDirectoryName($Path)) ('ks-tmp-' + [guid]::NewGuid().ToString('N') + '.config')
    [IO.File]::WriteAllBytes($tmp, $Bytes)
    try { [IO.File]::Replace($tmp, $Path, [NullString]::Value) } catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw }
}

if (-not $SkipAdminCheck) {
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) { Say 'STOP: apri PowerShell come Amministratore.'; exit 1 }
}

if ($Restore) {
    $manifestPath = Join-Path $Restore 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) { Say 'STOP: manifest.json assente nella cartella di copia'; exit 2 }
    $entries = @(Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json)
    foreach ($e in $entries) {
        $wc = Join-Path $e.Folder 'web.config'
        if (-not $e.AfterHash -or -not (Test-Path -LiteralPath $wc) -or (Get-Sha ([IO.File]::ReadAllBytes($wc))) -ne $e.AfterHash) {
            Say ('STOP ' + $e.Folder + ' | web.config cambiato dopo lo spostamento (o spostamento non concluso): ripristino a mano'); $script:exitCode = 2; continue
        }
        if (-not $Apply) { Say ('SIMULAZIONE ripristino ' + $e.Folder); continue }
        Replace-File $wc ([IO.File]::ReadAllBytes((Join-Path $Restore $e.Copy)))
        if ($e.CreatedFile) { Remove-Item -LiteralPath (Join-Path $e.Folder $FileName) -Force -ErrorAction SilentlyContinue }
        Say ('RIPRISTINATO ' + $e.Folder)
    }
    exit $script:exitCode
}

if (-not $SitePath -and -not $AllIisSites) { Say 'STOP: indica -AllIisSites oppure -SitePath'; exit 2 }
$ts = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $BackupRoot ('connectionstrings-' + $ts + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
$targets = @(Get-Targets)
foreach ($t in $targets) { if ($backup.StartsWith($t.Folder + '\', [StringComparison]::OrdinalIgnoreCase)) { Say 'STOP: la cartella di copia e dentro un sito'; exit 2 } }
New-ProtectedFolder $backup
$plans = New-Object System.Collections.Generic.List[object]
foreach ($t in $targets) {
    $p = Get-Plan $t
    if ($p.Action -in @('SPOSTATA', 'RIPRESA')) {
        try { Test-PlanOnCopy $p $backup } catch { $p.Action = 'STOP'; $p.Reason = 'prova su copia fallita (' + $_.Exception.GetType().Name + ')' }
    }
    $plans.Add($p)
    Say ($p.Action + ' ' + $t.Folder + $(if ($p.Info) { ' | ' + $p.Info } else { '' }) + $(if ($p.Reason) { ' | ' + $p.Reason } else { '' }))
}
if (@($plans | Where-Object { $_.Action -eq 'STOP' }).Count -gt 0 -or $script:exitCode -ne 0) { Say 'STOP: nessuna scrittura. Correggi i siti segnati e riesegui.'; Remove-Item -LiteralPath $backup -Recurse -Force; exit 2 }
$todo = @($plans | Where-Object { $_.Action -in @('SPOSTATA', 'RIPRESA') })
if (-not $Apply) { Say ('SIMULAZIONE: ' + $todo.Count + ' siti da cambiare. Riesegui con -Apply.'); Remove-Item -LiteralPath $backup -Recurse -Force; exit 0 }
if ($todo.Count -eq 0) { Say 'Niente da cambiare.'; Remove-Item -LiteralPath $backup -Recurse -Force; exit 0 }

$manifest = New-Object System.Collections.Generic.List[object]
$i = 0
foreach ($p in $todo) {
    $i++
    $copyName = ('{0:D2}' -f $i) + '-web.config'
    Copy-Item -LiteralPath $p.Target.WebConfig -Destination (Join-Path $backup $copyName)
    $manifest.Add([pscustomobject]@{ Folder = $p.Target.Folder; Copy = $copyName; Action = $p.Action; CreatedFile = ($null -ne $p.FileText); AfterHash = '' })
}
$manifestPath = Join-Path $backup 'manifest.json'
[IO.File]::WriteAllText($manifestPath, (ConvertTo-Json -InputObject @($manifest.ToArray()) -Depth 3), $utf8)
$i = 0
foreach ($p in $todo) {
    try {
        if ($null -ne $p.FileText) { Write-NewFile (Join-Path $p.Target.Folder $FileName) ($utf8.GetBytes($p.FileText)) $p.Target.WebConfig }
        if ($TestFailAfterFile -and [IO.Path]::GetFullPath($TestFailAfterFile).TrimEnd('\') -ieq $p.Target.Folder) { throw 'interruzione di prova' }
        Replace-File $p.Target.WebConfig (Get-Bytes $p.NewWebText $p.Bom)
        $now = Read-NetSet $p.Target.Folder
        if ($now.Key -cne $p.Before.Key -or $now.Source -ne $FileName) { throw 'verifica finale diversa' }
        $manifest[$i].AfterHash = Get-Sha ([IO.File]::ReadAllBytes($p.Target.WebConfig))
        [IO.File]::WriteAllText($manifestPath, (ConvertTo-Json -InputObject @($manifest.ToArray()) -Depth 3), $utf8)
        Say ('FATTO ' + $p.Target.Folder + ' | ' + $p.Info)
    } catch {
        Say ('ERRORE ' + $p.Target.Folder + ' | ' + $_.Exception.GetType().Name + ' | ripristino con -Restore ' + $backup + ' oppure riesegui')
        exit 3
    }
    $i++
}
Say ('Copie dei web.config in ' + $backup + ' (solo Amministratori). Controlla ora che https://<sito>/connectionStrings.config risponda 404 per ogni sito. Non copiare mai connectionStrings.config da un sito a un altro.')
exit 0
