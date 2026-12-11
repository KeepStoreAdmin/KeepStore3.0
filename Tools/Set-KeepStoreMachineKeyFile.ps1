# MACHINEKEY-CONFIG-SOURCE-1A - moves the machineKey of each KeepStore site out of web.config into machineKey.config, a file that lives
# only on the server, so the standard web.config can be copied between sites changing only the connection string.
# On the server, as Administrator (Windows PowerShell 5.1):
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreMachineKeyFile.ps1 -AllIisSites            (simulation)
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreMachineKeyFile.ps1 -AllIisSites -Apply     (writes)
#   ... -SitePath C:\inetpub\wwwroot\www.example.it -Apply      (one site; also adds a new key if the site has none)
#   New shop with the standard web.config (reference present, machineKey.config missing): -SitePath <folder> -Apply creates
#   the file with a new random key and leaves web.config untouched (CREATA, MACHINEKEY-NEW-SITE-1A); never with -AllIisSites alone.
#   ... -Restore C:\KeepStoreBackup\machinekey-<date> -Apply    (puts back the copied web.config files; refuses burned keys)
# Targets: only <physicalPath>\web.config of the root application of each IIS site, never subfolders; same folder once.
# -AllIisSites only touches web.config files that already have a machineKey. Same keys are kept (no new key) unless the key is
# missing, auto-generated or burned (fingerprint in -BurnedPrints): then a new random key (64 + 32 bytes) is written.
# Preflight of every site before any write; one STOP stops everything. machineKey.config is written first (not referenced: no
# restart), then web.config (one restart of that site: users signed in must sign in again). Key values are never printed.
[CmdletBinding()]
param(
    [string[]]$SitePath,
    [switch]$AllIisSites,
    [switch]$Apply,
    [string]$Restore,
    [string[]]$BurnedPrints = @('501ea8af5f9eb4b7', '85aed68784d0cca3'),
    [string]$BackupRoot = 'C:\KeepStoreBackup',
    [string]$ApplicationHostPath = (Join-Path $env:windir 'System32\inetsrv\config\applicationHost.config'),
    [string]$TestFailAfterFile,
    [switch]$SkipAdminCheck
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
Add-Type -AssemblyName System.Web, System.Configuration

$FileName = 'machineKey.config'
$Reference = '<machine' + 'Key configSource="' + $FileName + '" />'
$utf8 = New-Object Text.UTF8Encoding($false)
$strictUtf8 = New-Object Text.UTF8Encoding($false, $true)
$script:exitCode = 0
function Say([string]$Text) { Write-Output $Text }
function Get-Print([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return '' }
    $h = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($Value.Trim().ToUpperInvariant()))
    return ((($h | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 16))
}
function New-Hex([int]$Bytes) {
    $b = New-Object byte[] $Bytes
    $r = [Security.Cryptography.RandomNumberGenerator]::Create(); $r.GetBytes($b); $r.Dispose()
    return (($b | ForEach-Object { $_.ToString('X2') }) -join '')
}
function Test-UsableKey([string]$Value) {
    return -not [string]::IsNullOrWhiteSpace($Value) -and $Value -notmatch '(?i)AutoGenerate' -and $BurnedPrints -notcontains (Get-Print $Value)
}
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
function Read-NetSection([string]$Folder) {
    $map = New-Object System.Web.Configuration.WebConfigurationFileMap
    $map.VirtualDirectories.Add('/', (New-Object System.Web.Configuration.VirtualDirectoryMapping($Folder, $true)))
    return [System.Web.Configuration.WebConfigurationManager]::OpenMappedWebConfiguration($map, '/').GetSection('system.web/machineKey')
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
function New-FileText($Attributes, [bool]$NewKey) {
    $doc = New-Object System.Xml.XmlDocument
    $el = $doc.CreateElement('machine' + 'Key')
    foreach ($a in $Attributes) { if ($a.Name -ne 'configSource') { $el.SetAttribute($a.Name, $a.Value) } }
    if ($NewKey) {
        $el.SetAttribute('validation' + 'Key', (New-Hex 64))
        $el.SetAttribute('decryption' + 'Key', (New-Hex 32))
        if (-not $el.GetAttribute('validation')) { $el.SetAttribute('validation', 'HMACSHA256') }
        if (-not $el.GetAttribute('decryption')) { $el.SetAttribute('decryption', 'AES') }
    }
    [void]$doc.AppendChild($el)
    return ('<?xml version="1.0" encoding="utf-8"?>' + "`r`n" + $doc.OuterXml + "`r`n")
}
function Get-Plan($Target) {
    $p = [pscustomobject]@{ Target = $Target; Action = ''; Reason = ''; NewWebText = $null; Bom = $false; FileText = $null; Prints = '' }
    try { $read = Read-Text $Target.WebConfig } catch { $p.Action = 'STOP'; $p.Reason = 'web.config non leggibile come UTF-8'; return $p }
    $p.Bom = $read.Bom
    $text = $read.Text
    try { $doc = New-Object System.Xml.XmlDocument; $doc.LoadXml($text) } catch { $p.Action = 'STOP'; $p.Reason = 'web.config non e XML valido'; return $p }
    $nodes = @($doc.SelectNodes('//*[local-name()="machine' + 'Key"]'))
    $mkFile = Join-Path $Target.Folder $FileName
    $textCount = [regex]::Matches($text, '(?i)<machineKey\b').Count
    if ($nodes.Count -gt 1 -or $textCount -gt 1) { $p.Action = 'STOP'; $p.Reason = 'piu di una machineKey nel testo (anche commentata)'; return $p }
    if ($nodes.Count -eq 1 -and ($nodes[0].ParentNode.Name -ne 'system.web' -or $nodes[0].ParentNode.ParentNode.Name -ne 'configuration' -or $nodes[0].ParentNode.ParentNode.ParentNode -ne $doc)) { $p.Action = 'STOP'; $p.Reason = 'machineKey fuori da configuration/system.web (location?)'; return $p }
    if ($nodes.Count -eq 0) {
        if (-not $Target.Explicit) { $p.Action = 'IGNORATO'; $p.Reason = 'nessuna machineKey (con -AllIisSites si toccano solo i siti che la hanno)'; return $p }
        if (Test-Path -LiteralPath $mkFile) { $p.Action = 'STOP'; $p.Reason = 'machineKey.config presente ma non usato'; return $p }
        $close = [regex]::Matches($text, '</system\.web>')
        $open = [regex]::Matches($text, '<system\.web\s*>')
        if ($close.Count -ne 1 -or $open.Count -ne 1) { $p.Action = 'STOP'; $p.Reason = 'system.web assente o ripetuto'; return $p }
        $lineStart = $text.LastIndexOf("`n", $close[0].Index) + 1
        $indent = $text.Substring($lineStart, $close[0].Index - $lineStart)
        $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
        $insert = if ($indent.Trim().Length -eq 0) { $indent + '  ' + $Reference + $nl } else { $Reference }
        $at = if ($indent.Trim().Length -eq 0) { $lineStart } else { $close[0].Index }
        $p.NewWebText = $text.Insert($at, $insert)
        $p.FileText = New-FileText @() $true
        $p.Action = 'AGGIUNTA'
        return $p
    }
    $node = $nodes[0]
    $attrs = @($node.Attributes | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Value = $_.Value } })
    if ($node.HasAttribute('configSource')) {
        if ($node.GetAttribute('configSource') -ne $FileName -or $attrs.Count -ne 1) { $p.Action = 'STOP'; $p.Reason = 'configSource diverso da machineKey.config o con altri attributi'; return $p }
        if (-not (Test-Path -LiteralPath $mkFile)) {
            if (-not $Target.Explicit) { $p.Action = 'STOP'; $p.Reason = 'configSource senza machineKey.config: il sito non parte (per un negozio nuovo usa -SitePath)'; return $p }
            $p.FileText = New-FileText @() $true
            $p.NewWebText = $null
            $p.Action = 'CREATA'
            $p.Reason = 'chiave nuova: se il sito era gia in uso, i clienti collegati devono rientrare'
            return $p
        }
        try { $sec = Read-NetSection $Target.Folder } catch { $p.Action = 'STOP'; $p.Reason = 'machineKey.config non valido'; return $p }
        if (-not (Test-UsableKey $sec.ValidationKey) -or -not (Test-UsableKey $sec.DecryptionKey)) { $p.Action = 'STOP'; $p.Reason = 'machineKey.config con chiave bruciata, automatica o vuota'; return $p }
        $p.Action = 'GIA FATTO'; $p.Prints = (Get-Print $sec.ValidationKey) + ' / ' + (Get-Print $sec.DecryptionKey)
        return $p
    }
    $matches2 = [regex]::Matches($text, '(?is)<machineKey\b[^>]*?/>|<machineKey\b[^>]*?>.*?</machineKey\s*>')
    if ($matches2.Count -ne 1) { $p.Action = 'STOP'; $p.Reason = 'elemento machineKey non riconosciuto nel testo'; return $p }
    $keep = (Test-UsableKey $node.GetAttribute('validation' + 'Key')) -and (Test-UsableKey $node.GetAttribute('decryption' + 'Key'))
    $p.FileText = New-FileText $attrs (-not $keep)
    if (Test-Path -LiteralPath $mkFile) {
        $same = $false
        try {
            [xml]$existing = (Read-Text $mkFile).Text
            $e = $existing.DocumentElement
            $same = $keep -and $e.GetAttribute('validation' + 'Key') -eq $node.GetAttribute('validation' + 'Key') -and $e.GetAttribute('decryption' + 'Key') -eq $node.GetAttribute('decryption' + 'Key')
        } catch { $same = $false }
        if (-not $same) { $p.Action = 'STOP'; $p.Reason = 'machineKey.config gia presente con chiavi diverse da quelle in linea'; return $p }
        $p.FileText = $null
        $p.Action = 'RIPRESA'
    } else {
        $p.Action = if ($keep) { 'SPOSTATA' } else { 'NUOVA' }
    }
    $p.NewWebText = $text.Remove($matches2[0].Index, $matches2[0].Length).Insert($matches2[0].Index, $Reference)
    $check = New-Object System.Xml.XmlDocument; $check.LoadXml($p.NewWebText)
    $old = New-Object System.Xml.XmlDocument; $old.LoadXml($text)
    foreach ($d in @($check, $old)) { $n = $d.SelectSingleNode('/configuration/system.web/*[local-name()="machine' + 'Key"]'); [void]$n.ParentNode.RemoveChild($n) }
    if ($check.OuterXml -ne $old.OuterXml) { $p.Action = 'STOP'; $p.Reason = 'la sostituzione cambierebbe altro oltre alla machineKey'; return $p }
    return $p
}
function Test-PlanOnCopy($Plan, [string]$Work) {
    $dir = Join-Path $Work ([guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir | Out-Null
    try {
        [IO.File]::WriteAllText((Join-Path $dir 'web.config'), ('<?xml version="1.0"?><configuration><system.web>' + $Reference + '</system.web></configuration>'), $utf8)
        $fileText = if ($null -ne $Plan.FileText) { $Plan.FileText } else { (Read-Text (Join-Path $Plan.Target.Folder $FileName)).Text }
        [IO.File]::WriteAllText((Join-Path $dir $FileName), $fileText, $utf8)
        $sec = Read-NetSection $dir
        if (-not (Test-UsableKey $sec.ValidationKey) -or -not (Test-UsableKey $sec.DecryptionKey)) { throw 'chiave non utilizzabile' }
        return ((Get-Print $sec.ValidationKey) + ' / ' + (Get-Print $sec.DecryptionKey))
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
}
function New-ProtectedFolder([string]$Path) {
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    if (-not $SkipAdminCheck) { & icacls.exe $Path /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'permessi della cartella di copia non impostati' } }
}
function Write-Atomic([string]$Path, [byte[]]$Bytes, [bool]$MustNotExist) {
    $tmp = Join-Path ([IO.Path]::GetDirectoryName($Path)) ('ks-tmp-' + [guid]::NewGuid().ToString('N') + '.config')
    [IO.File]::WriteAllBytes($tmp, $Bytes)
    try {
        if ($MustNotExist) { [IO.File]::Move($tmp, $Path) } else { [IO.File]::Replace($tmp, $Path, [NullString]::Value) }
    } catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw }
}
function Get-Sddl([string]$Path) { return [IO.File]::GetAccessControl($Path, [Security.AccessControl.AccessControlSections]::Access).GetSecurityDescriptorSddlForm([Security.AccessControl.AccessControlSections]::Access) }
function Write-NewFile([string]$Path, [byte[]]$Bytes, [string]$AclFrom) {
    # New file only: temporary name ends in .config (blocked by IIS) and gets the permissions of web.config before its final name.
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

if (-not $SkipAdminCheck) {
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) { Say 'STOP: apri PowerShell come Amministratore.'; exit 1 }
}
$BurnedPrints = @($BurnedPrints | ForEach-Object { $_.Trim().ToLowerInvariant() })

if ($Restore) {
    $manifestPath = Join-Path $Restore 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) { Say 'STOP: manifest.json assente nella cartella di copia'; exit 2 }
    $entries = @(Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json)
    foreach ($e in $entries) {
        if ($e.Action -eq 'CREATA') {
            # The web.config was never changed: remove only the file this run created, if .NET still reads the same key from it.
            $mk = Join-Path $e.Folder $FileName
            $now = ''
            try { $s = Read-NetSection $e.Folder; if ($s.SectionInformation.ConfigSource -eq $FileName) { $now = (Get-Print $s.ValidationKey) + ' / ' + (Get-Print $s.DecryptionKey) } } catch { $now = '' }
            if (-not (Test-Path -LiteralPath $mk -PathType Leaf) -or -not $e.Prints -or $now -ne $e.Prints) {
                Say ('STOP ' + $e.Folder + ' | machineKey.config assente o diverso da quello creato: ripristino a mano'); $script:exitCode = 2; continue
            }
            if (-not $Apply) { Say ('SIMULAZIONE ripristino ' + $e.Folder); continue }
            Remove-Item -LiteralPath $mk -Force -ErrorAction Stop
            Say ('RIPRISTINATO ' + $e.Folder)
            continue
        }
        $copy = Join-Path $Restore $e.Copy
        $read = Read-Text $copy
        [xml]$d = $read.Text
        $n = $d.SelectSingleNode('//*[local-name()="machine' + 'Key"]')
        if ($null -ne $n -and -not $n.HasAttribute('configSource') -and (($BurnedPrints -contains (Get-Print $n.GetAttribute('validation' + 'Key'))) -or ($BurnedPrints -contains (Get-Print $n.GetAttribute('decryption' + 'Key'))))) {
            Say ('STOP ' + $e.Folder + ' | la copia contiene una chiave bruciata: non si ripristina'); $script:exitCode = 2; continue
        }
        if (-not $Apply) { Say ('SIMULAZIONE ripristino ' + $e.Folder); continue }
        Write-Atomic (Join-Path $e.Folder 'web.config') ([IO.File]::ReadAllBytes($copy)) $false
        if ($e.CreatedFile) { Remove-Item -LiteralPath (Join-Path $e.Folder $FileName) -Force -ErrorAction SilentlyContinue }
        Say ('RIPRISTINATO ' + $e.Folder)
    }
    exit $script:exitCode
}

if (-not $SitePath -and -not $AllIisSites) { Say 'STOP: indica -AllIisSites oppure -SitePath'; exit 2 }
$ts = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $BackupRoot ('machinekey-' + $ts + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
$targets = @(Get-Targets)
foreach ($t in $targets) { if ($backup.StartsWith($t.Folder + '\', [StringComparison]::OrdinalIgnoreCase)) { Say 'STOP: la cartella di copia e dentro un sito'; exit 2 } }
New-ProtectedFolder $backup
$plans = New-Object System.Collections.Generic.List[object]
foreach ($t in $targets) {
    $p = Get-Plan $t
    if ($p.Action -in @('SPOSTATA', 'NUOVA', 'AGGIUNTA', 'RIPRESA', 'CREATA')) {
        try { $p.Prints = Test-PlanOnCopy $p $backup } catch { $p.Action = 'STOP'; $p.Reason = 'prova su copia fallita (' + $_.Exception.GetType().Name + ')' }
    }
    $plans.Add($p)
    Say ($p.Action + ' ' + $t.Folder + $(if ($p.Prints) { ' | impronte ' + $p.Prints } else { '' }) + $(if ($p.Reason) { ' | ' + $p.Reason } else { '' }))
}
if (@($plans | Where-Object { $_.Action -eq 'STOP' }).Count -gt 0 -or $script:exitCode -ne 0) { Say 'STOP: nessuna scrittura. Correggi i siti segnati e riesegui.'; exit 2 }
$todo = @($plans | Where-Object { $_.Action -in @('SPOSTATA', 'NUOVA', 'AGGIUNTA', 'RIPRESA', 'CREATA') })
if (-not $Apply) { Say ('SIMULAZIONE: ' + $todo.Count + ' siti da cambiare. Riesegui con -Apply.'); Remove-Item -LiteralPath $backup -Recurse -Force; exit 0 }
if ($todo.Count -eq 0) { Say 'Niente da cambiare.'; Remove-Item -LiteralPath $backup -Recurse -Force; exit 0 }

$manifest = New-Object System.Collections.Generic.List[object]
$i = 0
foreach ($p in $todo) {
    $i++
    $copyName = ('{0:D2}' -f $i) + '-web.config'
    Copy-Item -LiteralPath $p.Target.WebConfig -Destination (Join-Path $backup $copyName)
    $manifest.Add([pscustomobject]@{ Folder = $p.Target.Folder; Copy = $copyName; Action = $p.Action; Prints = $p.Prints; CreatedFile = ($null -ne $p.FileText) })
}
[IO.File]::WriteAllText((Join-Path $backup 'manifest.json'), ($manifest | ConvertTo-Json -Depth 3), $utf8)
foreach ($p in $todo) {
    try {
        if ($null -ne $p.FileText) { Write-NewFile (Join-Path $p.Target.Folder $FileName) ($utf8.GetBytes($p.FileText)) $p.Target.WebConfig }
        if ($TestFailAfterFile -and [IO.Path]::GetFullPath($TestFailAfterFile).TrimEnd('\') -ieq $p.Target.Folder) { throw 'interruzione di prova' }
        if ($null -ne $p.NewWebText) { Write-Atomic $p.Target.WebConfig (Get-Bytes $p.NewWebText $p.Bom) $false }
        $sec = Read-NetSection $p.Target.Folder
        $now = (Get-Print $sec.ValidationKey) + ' / ' + (Get-Print $sec.DecryptionKey)
        if ($now -ne $p.Prints -or $sec.SectionInformation.ConfigSource -ne $FileName) { throw 'verifica finale diversa' }
        Say ('FATTO ' + $p.Target.Folder + ' | impronte ' + $now)
    } catch {
        Say ('ERRORE ' + $p.Target.Folder + ' | ' + $_.Exception.GetType().Name + ' | ripristino con -Restore ' + $backup)
        exit 3
    }
}
Say ('Copie dei web.config in ' + $backup + ' (solo Amministratori). Controlla ora che https://<sito>/machineKey.config risponda 404 per ogni sito e per il Default Web Site.')
exit 0
