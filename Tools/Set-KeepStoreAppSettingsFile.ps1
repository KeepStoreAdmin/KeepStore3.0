# APPSETTINGS-PER-SITE-1A - moves the appSettings section of each KeepStore shop out of web.config into appSettings.config,
# a file that lives only on the server next to web.config (like connectionStrings.config and machineKey.config), so that
# the web.config of every shop can become identical.
# On the server, as Administrator (Windows PowerShell 5.1):
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreAppSettingsFile.ps1 -AllIisSites            (simulation)
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreAppSettingsFile.ps1 -AllIisSites -Apply     (writes)
#   ... -SitePath C:\inetpub\wwwroot\www.example.it -Apply      (one site)
#   ... -Restore C:\KeepStoreBackup\appsettings-<date> -Apply    (puts back the copied web.config files)
# Targets: only <physicalPath>\web.config of the root application of each IIS site, never subfolders; same folder once; and
# only KeepStore shops, recognised by <connectionStrings configSource="connectionStrings.config" /> (run that script first):
# other applications are IGNORATO with -AllIisSites and STOP with -SitePath.
# The section is moved as it is (clear, remove, every add, comments); nothing is generated. An encrypted section, a section
# inside <location>, a file= attribute, a second occurrence (also in a comment) or any configSource other than the exact
# reference: STOP. Preflight of every site before any write, proof on a copy read by .NET (same keys, order and values,
# case-sensitive); one STOP stops everything. appSettings.config is written first with the permissions of web.config (not
# referenced: no restart), then web.config (one restart of that site), only if web.config is still the file of the plan.
# Values and keys are never printed: only the number of entries and a fingerprint of each resulting web.config (equal
# fingerprints = identical files). After any later change to appSettings.config recycle the application pool of the site.
[CmdletBinding()]
param(
    [string[]]$SitePath,
    [switch]$AllIisSites,
    [switch]$Apply,
    [string]$Restore,
    [string]$BackupRoot = 'C:\KeepStoreBackup',
    [string]$ApplicationHostPath = (Join-Path $env:windir 'System32\inetsrv\config\applicationHost.config'),
    [string]$TestFailAfterFile,
    [string]$TestTouchBeforeReplace,
    [switch]$SkipAdminCheck
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
Add-Type -AssemblyName System.Web, System.Configuration

$FileName = 'appSettings.config'
$Reference = '<appSettings configSource="' + $FileName + '" />'
$ShopMarker = 'connectionStrings.config'
$utf8 = New-Object Text.UTF8Encoding($false)
$strictUtf8 = New-Object Text.UTF8Encoding($false, $true)
$script:exitCode = 0
function Say([string]$Text) { Write-Output $Text }
function Get-Sha([byte[]]$Bytes) { return ((([Security.Cryptography.SHA256]::Create().ComputeHash($Bytes)) | ForEach-Object { $_.ToString('x2') }) -join '') }
function Get-Print([byte[]]$Bytes) { return (Get-Sha $Bytes).Substring(0, 16) }
function Read-Text([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $start = if ($bom) { 3 } else { 0 }
    return [pscustomobject]@{ Text = $strictUtf8.GetString($bytes, $start, $bytes.Length - $start); Bom = $bom; Hash = (Get-Sha $bytes) }
}
function Get-Bytes([string]$Text, [bool]$Bom) {
    $body = $utf8.GetBytes($Text)
    if (-not $Bom) { return $body }
    return [byte[]](@(0xEF, 0xBB, 0xBF) + $body)
}
function Read-NetSet([string]$Folder) {
    $map = New-Object System.Web.Configuration.WebConfigurationFileMap
    $map.VirtualDirectories.Add('/', (New-Object System.Web.Configuration.VirtualDirectoryMapping($Folder, $true)))
    $s = [System.Web.Configuration.WebConfigurationManager]::OpenMappedWebConfiguration($map, '/').GetSection('appSettings')
    $keys = @($s.Settings.AllKeys)
    $key = (@($keys | ForEach-Object { $_ + [char]1 + $s.Settings[$_].Value }) -join [string][char]2)
    return [pscustomobject]@{ Source = $s.SectionInformation.ConfigSource; Key = $key; Count = $keys.Count }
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
        $wc = Join-Path $full 'web.config'
        if (-not (Test-Path -LiteralPath $wc -PathType Leaf)) { if ($f.Explicit) { Say ('STOP ' + $full + ' | web.config assente'); $script:exitCode = 2 }; continue }
        if (-not $seen.Add($full)) { continue }
        $list.Add([pscustomobject]@{ Folder = $full; WebConfig = $wc; Explicit = $f.Explicit })
    }
    return $list
}
function Get-Plan($Target) {
    $p = [pscustomobject]@{ Target = $Target; Action = ''; Reason = ''; NewWebText = $null; Bom = $false; FileText = $null; Before = $null; Info = ''; WebHash = ''; Print = '' }
    try { $read = Read-Text $Target.WebConfig } catch { $p.Action = 'STOP'; $p.Reason = 'web.config non leggibile come UTF-8'; return $p }
    $p.Bom = $read.Bom
    $p.WebHash = $read.Hash
    $text = $read.Text
    try { $doc = New-Object System.Xml.XmlDocument; $doc.LoadXml($text) } catch { $p.Action = 'STOP'; $p.Reason = 'web.config non e XML valido'; return $p }
    $shop = $doc.SelectSingleNode('/configuration/connectionStrings')
    if ($null -eq $shop -or $shop.Attributes.Count -ne 1 -or $shop.GetAttribute('configSource') -cne $ShopMarker) {
        if (-not $Target.Explicit) { $p.Action = 'IGNORATO'; $p.Reason = 'non e un negozio KeepStore (manca <connectionStrings configSource="connectionStrings.config" />)'; return $p }
        $p.Action = 'STOP'; $p.Reason = 'manca <connectionStrings configSource="connectionStrings.config" />: prima Set-KeepStoreConnectionStringsFile.ps1'; return $p
    }
    $nodes = @($doc.SelectNodes('//*[local-name()="appSettings"]'))
    $asFile = Join-Path $Target.Folder $FileName
    $textCount = [regex]::Matches($text, '(?i)<appSettings\b').Count
    if ($nodes.Count -eq 0 -and $textCount -eq 0) { $p.Action = 'STOP'; $p.Reason = 'nessuna sezione appSettings: aggiungi a mano il riferimento e appSettings.config'; return $p }
    if ($nodes.Count -ne 1 -or $textCount -ne 1) { $p.Action = 'STOP'; $p.Reason = 'appSettings ripetuta nel testo (anche commentata)'; return $p }
    $node = $nodes[0]
    if ($node.ParentNode -ne $doc.DocumentElement -or $doc.DocumentElement.Name -ne 'configuration') { $p.Action = 'STOP'; $p.Reason = 'appSettings fuori da configuration (location?)'; return $p }
    if ($node.HasAttribute('configSource')) {
        if ($node.GetAttribute('configSource') -cne $FileName -or $node.Attributes.Count -ne 1 -or $node.HasChildNodes) { $p.Action = 'STOP'; $p.Reason = 'configSource diverso dal riferimento esatto a appSettings.config'; return $p }
        if (-not (Test-Path -LiteralPath $asFile -PathType Leaf)) { $p.Action = 'STOP'; $p.Reason = 'configSource senza appSettings.config: il negozio non ha le sue impostazioni'; return $p }
        try { [xml]$ext = (Read-Text $asFile).Text } catch { $p.Action = 'STOP'; $p.Reason = 'appSettings.config non valido'; return $p }
        if ($ext.DocumentElement.HasAttribute('configProtectionProvider')) { $p.Action = 'STOP'; $p.Reason = 'appSettings.config cifrato: fuori da questo script'; return $p }
        try { $set = Read-NetSet $Target.Folder } catch { $p.Action = 'STOP'; $p.Reason = 'appSettings.config non letto da .NET'; return $p }
        $p.Action = 'GIA FATTO'; $p.Print = Get-Print ([IO.File]::ReadAllBytes($Target.WebConfig)); $p.Info = $set.Count.ToString() + ' voci | web.config ' + $p.Print
        return $p
    }
    if ($node.HasAttribute('configProtectionProvider') -or @($node.SelectNodes('*[local-name()="EncryptedData"]')).Count -gt 0) { $p.Action = 'STOP'; $p.Reason = 'sezione cifrata: fuori da questo script'; return $p }
    if ($node.Attributes.Count -ne 0) { $p.Action = 'STOP'; $p.Reason = 'appSettings con attributi non previsti (file=?)'; return $p }
    $m = [regex]::Matches($text, '(?is)<appSettings\b[^>]*?/>|<appSettings\b[^>]*?>.*?</appSettings\s*>')
    if ($m.Count -ne 1) { $p.Action = 'STOP'; $p.Reason = 'elemento appSettings non riconosciuto nel testo'; return $p }
    try { $p.Before = Read-NetSet $Target.Folder } catch { $p.Action = 'STOP'; $p.Reason = 'web.config non letto da .NET'; return $p }
    $p.FileText = '<?xml version="1.0" encoding="utf-8"?>' + "`r`n" + $m[0].Value + "`r`n"
    $p.NewWebText = $text.Remove($m[0].Index, $m[0].Length).Insert($m[0].Index, $Reference)
    $check = New-Object System.Xml.XmlDocument; $check.LoadXml($p.NewWebText)
    $old = New-Object System.Xml.XmlDocument; $old.LoadXml($text)
    foreach ($d in @($check, $old)) { $n = $d.SelectSingleNode('/configuration/*[local-name()="appSettings"]'); [void]$n.ParentNode.RemoveChild($n) }
    if ($check.OuterXml -ne $old.OuterXml) { $p.Action = 'STOP'; $p.Reason = 'la sostituzione cambierebbe altro oltre alla sezione'; return $p }
    if (Test-Path -LiteralPath $asFile) {
        $same = $false
        try {
            [xml]$existing = (Read-Text $asFile).Text
            [xml]$mine = $p.FileText
            $same = $existing.DocumentElement.OuterXml -ceq $mine.DocumentElement.OuterXml
        } catch { $same = $false }
        if (-not $same) { $p.Action = 'STOP'; $p.Reason = 'appSettings.config gia presente e diverso dalla sezione in linea'; return $p }
        $p.FileText = $null
        $p.Action = 'RIPRESA'
    } else {
        $p.Action = 'SPOSTATA'
    }
    $p.Print = Get-Print (Get-Bytes $p.NewWebText $p.Bom)
    $p.Info = $p.Before.Count.ToString() + ' voci | web.config dopo ' + $p.Print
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
        $af = Join-Path $e.Folder $FileName
        if (-not $e.AfterHash -or -not (Test-Path -LiteralPath $wc) -or (Get-Sha ([IO.File]::ReadAllBytes($wc))) -ne $e.AfterHash) {
            Say ('STOP ' + $e.Folder + ' | web.config cambiato dopo lo spostamento (o spostamento non concluso): ripristino a mano'); $script:exitCode = 2; continue
        }
        if (-not (Test-Path -LiteralPath $af) -or (Get-Sha ([IO.File]::ReadAllBytes($af))) -ne $e.FileHash) {
            Say ('STOP ' + $e.Folder + ' | appSettings.config cambiato dopo lo spostamento: ripristino a mano'); $script:exitCode = 2; continue
        }
        if (-not $Apply) { Say ('SIMULAZIONE ripristino ' + $e.Folder); continue }
        Replace-File $wc ([IO.File]::ReadAllBytes((Join-Path $Restore $e.Copy)))
        if ($e.CreatedFile) { Remove-Item -LiteralPath $af -Force -ErrorAction Stop }
        Say ('RIPRISTINATO ' + $e.Folder)
    }
    exit $script:exitCode
}

if (-not $SitePath -and -not $AllIisSites) { Say 'STOP: indica -AllIisSites oppure -SitePath'; exit 2 }
$ts = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $BackupRoot ('appsettings-' + $ts + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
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
$shops = @($plans | Where-Object { $_.Action -in @('SPOSTATA', 'RIPRESA', 'GIA FATTO') })
$summary = 'Impronte dei web.config dei negozi dopo lo spostamento: ' + @($shops | ForEach-Object { $_.Print } | Sort-Object -Unique).Count + ' versioni diverse su ' + $shops.Count + ' negozi (1 = tutti identici)'
if (@($plans | Where-Object { $_.Action -eq 'STOP' }).Count -gt 0 -or $script:exitCode -ne 0) { Say 'STOP: nessuna scrittura. Correggi i siti segnati e riesegui.'; Remove-Item -LiteralPath $backup -Recurse -Force; exit 2 }
$todo = @($plans | Where-Object { $_.Action -in @('SPOSTATA', 'RIPRESA') })
if (-not $Apply) { Say $summary; Say ('SIMULAZIONE: ' + $todo.Count + ' siti da cambiare. Riesegui con -Apply.'); Remove-Item -LiteralPath $backup -Recurse -Force; exit 0 }
if ($todo.Count -eq 0) { Say $summary; Say 'Niente da cambiare.'; Remove-Item -LiteralPath $backup -Recurse -Force; exit 0 }

$manifest = New-Object System.Collections.Generic.List[object]
$i = 0
foreach ($p in $todo) {
    $i++
    $copyName = ('{0:D2}' -f $i) + '-web.config'
    Copy-Item -LiteralPath $p.Target.WebConfig -Destination (Join-Path $backup $copyName)
    $manifest.Add([pscustomobject]@{ Folder = $p.Target.Folder; Copy = $copyName; Action = $p.Action; CreatedFile = ($null -ne $p.FileText); AfterHash = ''; FileHash = '' })
}
$manifestPath = Join-Path $backup 'manifest.json'
[IO.File]::WriteAllText($manifestPath, (ConvertTo-Json -InputObject @($manifest.ToArray()) -Depth 3), $utf8)
$i = 0
foreach ($p in $todo) {
    try {
        $af = Join-Path $p.Target.Folder $FileName
        if ($null -ne $p.FileText) { Write-NewFile $af ($utf8.GetBytes($p.FileText)) $p.Target.WebConfig }
        if ($TestFailAfterFile -and [IO.Path]::GetFullPath($TestFailAfterFile).TrimEnd('\') -ieq $p.Target.Folder) { throw 'interruzione di prova' }
        if ($TestTouchBeforeReplace -and [IO.Path]::GetFullPath($TestTouchBeforeReplace).TrimEnd('\') -ieq $p.Target.Folder) { [IO.File]::AppendAllText($p.Target.WebConfig, '<!-- modifica concorrente -->') }
        if ((Get-Sha ([IO.File]::ReadAllBytes($p.Target.WebConfig))) -ne $p.WebHash) { throw 'web.config cambiato dopo il controllo: nessuna sostituzione' }
        Replace-File $p.Target.WebConfig (Get-Bytes $p.NewWebText $p.Bom)
        $now = Read-NetSet $p.Target.Folder
        if ($now.Key -cne $p.Before.Key -or $now.Source -ne $FileName) { throw 'verifica finale diversa' }
        $manifest[$i].AfterHash = Get-Sha ([IO.File]::ReadAllBytes($p.Target.WebConfig))
        $manifest[$i].FileHash = Get-Sha ([IO.File]::ReadAllBytes($af))
        [IO.File]::WriteAllText($manifestPath, (ConvertTo-Json -InputObject @($manifest.ToArray()) -Depth 3), $utf8)
        Say ('FATTO ' + $p.Target.Folder + ' | ' + $p.Before.Count + ' voci | web.config ' + (Get-Print ([IO.File]::ReadAllBytes($p.Target.WebConfig))))
    } catch {
        $why = if ($_.Exception -is [System.Management.Automation.RuntimeException]) { $_.Exception.Message } else { $_.Exception.GetType().Name }
        Say ('ERRORE ' + $p.Target.Folder + ' | ' + $why + ' | ripristino con -Restore ' + $backup + ' oppure riesegui')
        exit 3
    }
    $i++
}
Say $summary
Say ('Copie dei web.config in ' + $backup + ' (solo Amministratori). Ricicla il pool di ogni negozio dopo ogni modifica futura di appSettings.config. Controlla che https://<sito>/appSettings.config risponda 404. Non copiare appSettings.config da un negozio a un altro senza cambiare KeepStore.Sitemap.Audit.Token (nuovo o vuoto).')
exit 0
