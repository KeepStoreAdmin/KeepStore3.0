# SITE-STATIC-COMPRESSION-1B - IIS compresses static files (CSS, JS) already at the FIRST request: sets
# httpCompression@staticCompressionIgnoreHitFrequency="true" at server level (applicationHost.config only: the section is
# AppHostOnly). Today IIS compresses a static file only when it is asked twice within 10 seconds, so with little traffic
# the visitor gets the uncompressed file. Static files are public and carry no secret (no BREACH).
# On the server, as Administrator (Windows PowerShell 5.1), in an hour with little traffic (a change of applicationHost
# can recycle the worker processes and the shops keep sessions in memory: carts and logins of that moment are lost):
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreStaticCompression.ps1                (simulation, no writes)
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File Set-KeepStoreStaticCompression.ps1 -Apply         (writes)
#   ... -Restore C:\KeepStoreBackup\static-compression-<date> -Apply   (puts back what -Apply changed)
# How it writes: no XML rewrite. Only the text ' staticCompressionIgnoreHitFrequency="true"' is inserted in the original
# bytes, right after the single '<httpCompression' of the file; the XML parser is used only to check. The new file goes
# through a temporary file and File.Replace with a copy of the replaced file: if that copy is not the file that was read
# (someone saved in between), the other change is put back and nothing of ours stays. Then appcmd must read the section
# and see the value; otherwise the original bytes are put back. STOP (no write) if the IIS schema of this server does not
# know the attribute (an unknown attribute would stop every site with 500.19), if httpCompression is not exactly one, or
# if the attribute already has another value. Nothing secret is printed: site names, values and fingerprints only.
[CmdletBinding()]
param(
    [switch]$Apply,
    [string]$Restore,
    [string]$BackupRoot = 'C:\KeepStoreBackup',
    [string]$ApplicationHostPath = (Join-Path $env:windir 'System32\inetsrv\config\applicationHost.config'),
    [string]$SchemaPath = (Join-Path $env:windir 'System32\inetsrv\config\schema\IIS_schema.xml'),
    [string]$AppCmdPath = (Join-Path $env:windir 'System32\inetsrv\appcmd.exe'),
    [switch]$TestTouchBeforeWrite,
    [switch]$SkipAdminCheck
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

$AttrName = 'staticCompressionIgnoreHitFrequency'
$Insert = ' ' + $AttrName + '="true"'
$Tag = '<httpCompression'
$ascii = [Text.Encoding]::ASCII
$utf8 = New-Object Text.UTF8Encoding($false)
function Say([string]$Text) { Write-Output $Text }
function Stop-Here([string]$Text) { Say ('STOP: ' + $Text); exit 2 }
function Get-Sha([byte[]]$Bytes) { return ((([Security.Cryptography.SHA256]::Create().ComputeHash($Bytes)) | ForEach-Object { $_.ToString('x2') }) -join '') }
function Find-All([byte[]]$Hay, [byte[]]$Needle) {
    $list = New-Object System.Collections.Generic.List[int]
    for ($i = 0; $i -le $Hay.Length - $Needle.Length; $i++) {
        $ok = $true
        for ($j = 0; $j -lt $Needle.Length; $j++) { if ($Hay[$i + $j] -ne $Needle[$j]) { $ok = $false; break } }
        if ($ok) { $list.Add($i) }
    }
    return , $list.ToArray()
}
function Get-Doc([byte[]]$Bytes) {
    $start = if ($Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF) { 3 } else { 0 }
    $doc = New-Object Xml.XmlDocument
    $settings = New-Object Xml.XmlReaderSettings
    $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $reader = [Xml.XmlReader]::Create((New-Object IO.StringReader($utf8.GetString($Bytes, $start, $Bytes.Length - $start))), $settings)
    try { $doc.Load($reader) } finally { $reader.Dispose() }
    return $doc
}
function Get-State([byte[]]$Bytes) {
    # Returns the single httpCompression element and the byte index of '<httpCompression', or a STOP reason.
    try { $doc = Get-Doc $Bytes } catch { return [pscustomobject]@{ Stop = 'applicationHost.config non e XML leggibile come UTF-8'; Doc = $null; Element = $null; Index = -1 } }
    $all = @($doc.SelectNodes('//httpCompression'))
    $el = $doc.SelectSingleNode('/configuration/system.webServer/httpCompression')
    if ($all.Count -ne 1 -or $null -eq $el) { return [pscustomobject]@{ Stop = ('httpCompression trovato ' + $all.Count + ' volte (serve uno solo, a livello server)'); Doc = $doc; Element = $null; Index = -1 } }
    $pos = Find-All $Bytes ($ascii.GetBytes($Tag))
    if ($pos.Count -ne 1) { return [pscustomobject]@{ Stop = ('il testo ' + $Tag + ' compare ' + $pos.Count + ' volte nel file (anche nei commenti): serve una volta sola'); Doc = $doc; Element = $el; Index = -1 } }
    $next = $Bytes[$pos[0] + $Tag.Length]
    if (@(0x20, 0x09, 0x0D, 0x0A, 0x3E, 0x2F) -notcontains $next) { return [pscustomobject]@{ Stop = 'tag httpCompression non riconosciuto'; Doc = $doc; Element = $el; Index = -1 } }
    return [pscustomobject]@{ Stop = ''; Doc = $doc; Element = $el; Index = $pos[0] }
}
function Write-Safe([byte[]]$NewBytes, [string]$ExpectedHash) {
    # Writes only if the file is still the one read; File.Replace keeps a copy of what it replaced: if that copy is not the
    # file read, someone saved in the window, so their file is put back and nothing of ours stays.
    $now = Get-Sha ([IO.File]::ReadAllBytes($ApplicationHostPath))
    if ($now -ne $ExpectedHash) { Stop-Here 'applicationHost.config cambiato da un altro programma dopo la lettura: nessuna scrittura' }
    $dir = [IO.Path]::GetDirectoryName($ApplicationHostPath)
    $id = [guid]::NewGuid().ToString('N')
    $tmp = Join-Path $dir ('ks-tmp-' + $id + '.config')
    $replaced = Join-Path $dir ('ks-replaced-' + $id + '.config')
    [IO.File]::WriteAllBytes($tmp, $NewBytes)
    if ($TestTouchBeforeWrite) { [IO.File]::AppendAllText($ApplicationHostPath, '<!-- altro -->') }
    try { [IO.File]::Replace($tmp, $ApplicationHostPath, $replaced) } catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw }
    if ((Get-Sha ([IO.File]::ReadAllBytes($replaced))) -ne $ExpectedHash) {
        [IO.File]::Replace($replaced, $ApplicationHostPath, [NullString]::Value)
        Stop-Here 'un altro programma ha salvato applicationHost.config durante la scrittura: rimessa la sua versione, nessuna modifica nostra'
    }
    Remove-Item -LiteralPath $replaced -Force
}
function Test-AppCmd([bool]$WantTrue) {
    # IIS must read the section of the file on disk; after -Apply it must also show the value.
    # Any error (appcmd missing, text on stderr that Windows PowerShell 5.1 turns into an exception) = not valid, so the
    # caller puts the previous bytes back instead of stopping half way.
    try {
        $ErrorActionPreference = 'Continue'
        $out = & $AppCmdPath list config '-section:system.webServer/httpCompression' 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { return $false }
    } catch { return $false }
    if ($WantTrue -and -not $out.Contains($AttrName + '="true"')) { return $false }
    return $true
}

if (-not $SkipAdminCheck) {
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) { Say 'STOP: apri PowerShell come Amministratore.'; exit 1 }
}
if (-not (Test-Path -LiteralPath $ApplicationHostPath -PathType Leaf)) { Stop-Here 'applicationHost.config non trovato' }

# ---------- Restore ----------
if ($Restore) {
    $mf = Join-Path $Restore 'manifest.json'
    if (-not (Test-Path -LiteralPath $mf -PathType Leaf)) { Stop-Here 'manifest.json non trovato nella cartella indicata' }
    $m = Get-Content -LiteralPath $mf -Raw | ConvertFrom-Json
    if ([string]$m.Path -ne $ApplicationHostPath) { Stop-Here ('il manifest riguarda un altro file: ' + [string]$m.Path) }
    $bytes = [IO.File]::ReadAllBytes($ApplicationHostPath); $hash = Get-Sha $bytes
    if ($hash -eq [string]$m.HashBefore) { Say 'GIA RIPRISTINATO: applicationHost.config e quello di prima di -Apply.'; exit 0 }
    if ($hash -eq [string]$m.HashAfter) {
        $copy = [IO.File]::ReadAllBytes((Join-Path $Restore 'applicationHost.config'))
        if ((Get-Sha $copy) -ne [string]$m.HashBefore) { Stop-Here 'la copia di applicationHost.config non e quella salvata da -Apply: non la rimetto' }
        $new = $copy; Say 'RIMETTERE la copia (il file e ancora quello scritto da -Apply)'
    } else {
        $st = Get-State $bytes
        if ($st.Stop) { Stop-Here $st.Stop }
        if ($st.Element.GetAttribute($AttrName) -cne 'true') { Stop-Here ('il valore di ' + $AttrName + ' e stato cambiato dopo -Apply: non lo tocco') }
        $pos = Find-All $bytes ($ascii.GetBytes($Tag + $Insert))
        if ($pos.Count -ne 1 -or $pos[0] -ne $st.Index) { Stop-Here 'attributo non piu nella forma scritta da -Apply: non lo tocco' }
        $new = [byte[]]($bytes[0..($st.Index + $Tag.Length - 1)] + $bytes[($st.Index + $Tag.Length + $Insert.Length)..($bytes.Length - 1)])
        Say 'TOGLIERE solo l attributo (il file e stato cambiato anche da altri dopo -Apply: le loro modifiche restano)'
    }
    if (-not $Apply) { Say 'SIMULAZIONE: nessuna scrittura. Rilancia con -Apply.'; exit 0 }
    Write-Safe $new $hash
    if (-not (Test-AppCmd $false)) { Write-Safe $bytes (Get-Sha $new); Stop-Here 'appcmd non legge il file ripristinato: rimesso il file di prima del ripristino' }
    Say 'RIPRISTINATO.'
    Say ('impronta applicationHost.config: ' + (Get-Sha ([IO.File]::ReadAllBytes($ApplicationHostPath))).Substring(0, 16))
    exit 0
}

# ---------- Simulation / Apply ----------
$bytes = [IO.File]::ReadAllBytes($ApplicationHostPath); $hash = Get-Sha $bytes
$schema = New-Object Xml.XmlDocument
try { $schema.Load($SchemaPath) } catch { Stop-Here 'schema di IIS non leggibile' }
if ($null -eq $schema.SelectSingleNode("/configSchema/sectionSchema[@name='system.webServer/httpCompression']/attribute[@name='$AttrName']")) {
    Stop-Here ('lo schema di IIS di questo server non conosce ' + $AttrName + ' (scriverlo fermerebbe tutti i siti): nessuna scrittura')
}
$st = Get-State $bytes
if ($st.Stop) { Stop-Here $st.Stop }
foreach ($s in @($st.Doc.SelectNodes('/configuration/system.applicationHost/sites/site'))) { Say ('sito coinvolto: ' + $s.GetAttribute('name')) }
$gz = $st.Element.SelectSingleNode("scheme[@name='gzip']")
Say ('gzip: ' + $(if ($null -eq $gz) { 'assente' } elseif ($gz.HasAttribute('doStaticCompression')) { 'doStaticCompression=' + $gz.GetAttribute('doStaticCompression') } else { 'presente' }) + ' | maxDiskSpaceUsage: ' + $(if ($st.Element.HasAttribute('maxDiskSpaceUsage')) { $st.Element.GetAttribute('maxDiskSpaceUsage') } else { 'predefinito (100 MB)' }))
if ($st.Element.HasAttribute($AttrName)) {
    $v = $st.Element.GetAttribute($AttrName)
    if ($v -ceq 'true') { Say 'GIA FATTO: IIS comprime i file statici gia alla prima richiesta.'; exit 0 }
    Stop-Here ($AttrName + '="' + $v + '" gia presente: decide il PO, lo script non lo cambia')
}
Say ('piano: aggiunge' + $Insert + ' a httpCompression (livello server, tutti i siti qui sopra)')
Say 'ATTENZIONE: esegui -Apply in un ora di poco traffico (IIS puo riciclare i siti: carrelli e accessi in corso si perdono).'
if (-not $Apply) { Say 'SIMULAZIONE: nessuna scrittura. Rilancia con -Apply.'; exit 0 }

$new = [byte[]]($bytes[0..($st.Index + $Tag.Length - 1)] + $ascii.GetBytes($Insert) + $bytes[($st.Index + $Tag.Length)..($bytes.Length - 1)])
$check = Get-State $new
if ($check.Stop -or $check.Element.GetAttribute($AttrName) -cne 'true') { Stop-Here 'verifica del file nuovo non riuscita: nessuna scrittura' }
$backup = Join-Path $BackupRoot ('static-compression-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
New-Item -ItemType Directory -Force -Path $backup | Out-Null
if (-not $SkipAdminCheck) { & icacls.exe $backup /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'permessi della cartella di copia non impostati' } }
[IO.File]::WriteAllBytes((Join-Path $backup 'applicationHost.config'), $bytes)
[pscustomobject]@{ Path = $ApplicationHostPath; HashBefore = $hash; HashAfter = (Get-Sha $new); Inserted = $Insert } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $backup 'manifest.json') -Encoding UTF8
Say ('copia: ' + $backup)
Write-Safe $new $hash
if (-not (Test-AppCmd $true)) {
    Write-Safe $bytes (Get-Sha $new)
    Stop-Here 'appcmd non accetta il file nuovo: rimessi i byte originali, nessuna modifica'
}
Say 'FATTO: IIS comprime CSS e JS gia alla prima richiesta.'
Say ('impronta applicationHost.config: ' + (Get-Sha ([IO.File]::ReadAllBytes($ApplicationHostPath))).Substring(0, 16))
Say ('Ripristino: -Restore ' + $backup + ' -Apply')
Say 'Prova: apri un CSS del sito con Ctrl+F5 e guarda negli strumenti del browser (F12, Rete) Content-Encoding: gzip.'
exit 0
