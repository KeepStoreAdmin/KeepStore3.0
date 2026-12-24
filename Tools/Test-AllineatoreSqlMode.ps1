[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$AlignerRoot, [switch]$AttesoRosso, [switch]$Mutanti, [string]$LibBin = '', [string]$OggettiAltrui = '')

# GESTIONALE-ALLINEATORE-SQLMODE-1A e GESTIONALE-ALLINEATORE-TRIGGER-1A (ordine di esecuzione e modo SQL dei trigger). Prova del programma di allineamento dei database (MySqlSchemaAligner, repository del
# gestionale KeepStoreRepo): ogni procedura, funzione, trigger ed evento ricreato in destinazione deve nascere col modo SQL
# che ha nella sorgente, e una procedura, funzione o evento con lo stesso testo ma modo diverso deve risultare differente.
# Compila con il compilatore C# di Visual Studio i file VERI Models\*.cs e Services\*.cs del programma insieme a
# Tools\AllineatoreSqlModeHarness.cs e li esegue sul LAB MySQL 8.4 (solo oggetti di prova col prefisso ks_al_, creati e
# cancellati dalla prova; alla fine il LAB deve essere identico).
#   -AlignerRoot  cartella MySqlSchemaAligner di una copia del repository del gestionale (sola lettura).
#   -AttesoRosso  per provare il codice di PRIMA della correzione: la prova passa se i controlli del meccanismo sono rossi.
#   -LibBin       cartella con MySql.Data e le sue dipendenze (per esempio bin\Release del programma compilato, 8.4.0);
#                 senza, si usa la libreria del sito (Bin).
#   -OggettiAltrui  LAB condiviso: prefissi (separati da virgola) degli oggetti di prova che un'altra sessione sta usando in
#                  questo momento; restano fuori dal controllo "LAB identico". Il prefisso deve essere di soli oggetti di prova.
#   -Mutanti      dopo il giro verde esegue le mutazioni del meccanismo su una copia dei sorgenti: ognuna deve dare rosso.
# La credenziale del LAB passa solo nell'ambiente del processo figlio. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$labDb = 'keepstore_regorder_lab_20261025'
$tag = 'ALLINEATORE_SQLMODE'

$aligner = (Resolve-Path -LiteralPath $AlignerRoot).Path
foreach ($f in @('Models\SchemaModels.cs', 'Services\SchemaComparer.cs', 'Services\AlignmentScriptGenerator.cs', 'Services\MySqlMetadataService.cs')) {
    if (-not (Test-Path -LiteralPath (Join-Path $aligner $f))) { Write-Host "$tag STOP: nella cartella indicata manca $f"; exit 1 }
}
$csc = @(Get-ChildItem -Path 'C:\Program Files\Microsoft Visual Studio\*\*\MSBuild\Current\Bin\Roslyn\csc.exe' -ErrorAction SilentlyContinue | Sort-Object FullName | Select-Object -Last 1)
$credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
$harnessSrc = Join-Path $root 'Tools\AllineatoreSqlModeHarness.cs'
$siteBin = if ($LibBin) { (Resolve-Path -LiteralPath $LibBin).Path } else { Join-Path $root 'Bin' }
if ($csc.Count -eq 0 -or -not (Test-Path -LiteralPath $credFile) -or -not (Test-Path -LiteralPath (Join-Path $siteBin 'MySql.Data.dll'))) {
    Write-Host "$tag STOP: compilatore C# di Visual Studio, credenziale del LAB o libreria MySql.Data assenti"; exit 1
}

$cfgXml = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
    '<dependentAssembly><assemblyIdentity name="System.Threading.Tasks.Extensions" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.2.4.0" newVersion="4.2.4.0"/></dependentAssembly>' +
    '<dependentAssembly><assemblyIdentity name="System.Buffers" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
    '<dependentAssembly><assemblyIdentity name="System.Memory" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
    '<dependentAssembly><assemblyIdentity name="System.Runtime.CompilerServices.Unsafe" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-6.0.3.0" newVersion="6.0.3.0"/></dependentAssembly>' +
    '<dependentAssembly><assemblyIdentity name="System.Numerics.Vectors" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.1.6.0" newVersion="4.1.6.0"/></dependentAssembly>' +
    '</assemblyBinding></runtime></configuration>'

Write-Host ('  libreria MySql.Data: ' + (Get-Item -LiteralPath (Join-Path $siteBin 'MySql.Data.dll')).VersionInfo.FileVersion)
$tmp = Join-Path $env:TEMP ('ks-allineatore-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

# Compila harness + sorgenti del programma (eventualmente mutati) in una cartella propria. Ritorna il percorso dell'exe o $null.
function Build-Harness([string]$name, [hashtable]$mutation) {
    $work = Join-Path $tmp $name
    $srcDir = Join-Path $work 'src'
    New-Item -ItemType Directory -Force -Path $srcDir | Out-Null
    Get-ChildItem -LiteralPath $siteBin -Filter *.dll | Where-Object { $_.Name -match '^(MySql\.Data|Google\.Protobuf|BouncyCastle|System\.|K4os|ZstdSharp|Ubiety|Microsoft\.Bcl)' } | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $work -Force }
    $sources = @()
    foreach ($sub in @('Models', 'Services')) {
        foreach ($f in (Get-ChildItem -LiteralPath (Join-Path $aligner $sub) -Filter *.cs)) {
            $text = [IO.File]::ReadAllText($f.FullName)
            if ($mutation -and $mutation.File -eq $f.Name) {
                $changed = [regex]::Replace($text, $mutation.Find, $mutation.Replace)
                if ($changed -eq $text) { Write-Host "       mutazione $name non applicabile a $($f.Name)"; return $null }
                $text = $changed
            }
            $dest = Join-Path $srcDir ($sub + '_' + $f.Name)
            [IO.File]::WriteAllText($dest, $text, (New-Object Text.UTF8Encoding($true)))
            $sources += $dest
        }
    }
    $exe = Join-Path $work ($name + '.exe')
    $ownCfg = @(Get-ChildItem -LiteralPath $siteBin -Filter 'MySqlSchemaAligner.exe.config' -ErrorAction SilentlyContinue)
    if ($ownCfg.Count -eq 1) { Copy-Item -LiteralPath $ownCfg[0].FullName -Destination ($exe + '.config') -Force } else { [IO.File]::WriteAllText($exe + '.config', $cfgXml) }
    $cscArgs = @('/nologo', '/target:exe', '/nowarn:1591', ('/out:' + $exe), ('/reference:' + (Join-Path $work 'MySql.Data.dll')),
        '/reference:System.dll', '/reference:System.Data.dll', '/reference:System.Core.dll', '/reference:System.Xml.dll', $harnessSrc) + $sources
    $build = & $csc[0].FullName @cscArgs 2>&1
    if ($LASTEXITCODE -ne 0) { $build | Select-Object -First 12 | ForEach-Object { Write-Host ('       ' + $_) }; return $null }
    return $exe
}

function Run-Harness([string]$exe) {
    $cred = Import-Clixml -LiteralPath $credFile
    $plain = $cred.GetNetworkCredential().Password
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $exe; $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
    $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
    $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
    $info.EnvironmentVariables['KS_LAB_DB'] = $labDb
    $info.EnvironmentVariables['KS_LAB_ALTRUI'] = $OggettiAltrui
    $p = [Diagnostics.Process]::Start($info)
    $o = $p.StandardOutput.ReadToEnd(); $e = $p.StandardError.ReadToEnd(); $p.WaitForExit()
    if ($plain) { $o = $o.Replace($plain, '<hidden>'); $e = $e.Replace($plain, '<hidden>') }
    $plain = $null; $cred = $null
    return ($o + $(if ($e.Trim()) { "`nstderr: " + $e.Trim() } else { '' }))
}

function Get-Fails([string]$o) { return @(($o -split "`n") | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^(FAIL|HARNESS_ERROR|stderr)' }) }
function Get-Total([string]$o) { return [regex]::Match($o, 'ALLINEATORE_SQLMODE_HARNESS OK=(\d+) FAIL=(\d+)') }
function Lab-Same([string]$o) { return ($o -match '(?m)^OK\s+Z01 ') }

$exit = 1
try {
    $exe = Build-Harness 'candidato' $null
    if ($null -eq $exe) { Write-Host "$tag FAIL: il banco non si compila con i sorgenti del programma"; exit 1 }
    $out = Run-Harness $exe
    $fails = @(Get-Fails $out)
    $tot = Get-Total $out
    if (-not $tot.Success -or -not (Lab-Same $out)) {
        # prima le righe che spiegano perche la prova non vale (errore del banco, LAB diverso), poi i primi controlli rossi
        @($fails | Where-Object { $_ -notmatch '^FAIL\s+[A-Y]\d' }) + @($fails | Where-Object { $_ -match '^FAIL\s+[A-Y]\d' } | Select-Object -First 12) | ForEach-Object { Write-Host ('       ' + $_.Substring(0, [Math]::Min(400, $_.Length))) }
        @(($out -split "`n") | ForEach-Object { $_.Trim() } | Where-Object { $_ }) | Select-Object -Last 3 | ForEach-Object { Write-Host ('       ultime righe: ' + $_.Substring(0, [Math]::Min(400, $_.Length))) }
        Write-Host "$tag FAIL: la prova non e arrivata in fondo o il LAB non e tornato identico"; exit 1
    }

    if ($AttesoRosso) {
        # codice di prima della correzione: i controlli del meccanismo devono essere rossi e la prova deve arrivare in fondo
        $core = @('A11', 'T02', 'T03', 'T04', 'T05', 'T08', 'T10', 'T11', 'T12', 'T16', 'T22')
        $red = @($fails | ForEach-Object { if ($_ -match '^FAIL\s+(\w+)') { $Matches[1] } })
        $missing = @($core | Where-Object { $red -notcontains $_ })
        Write-Host ("  rossi: " + ($red -join ' '))
        if ($missing.Count -eq 0 -and @($fails | Where-Object { $_ -match '^HARNESS_ERROR' }).Count -eq 0) {
            Write-Host "$tag ROSSO ATTESO: il codice di prima non ha il meccanismo ($($red.Count) controlli rossi, LAB identico)"; $exit = 0
        } else {
            $fails | Where-Object { $_ -notmatch '^FAIL' } | Select-Object -First 5 | ForEach-Object { Write-Host ('       ' + $_.Substring(0, [Math]::Min(300, $_.Length))) }
            Write-Host ("$tag FAIL: rosso diverso dall'atteso; non rossi: " + ($missing -join ' '))
        }
        return
    }

    if ($fails.Count -gt 0 -or [int]$tot.Groups[2].Value -ne 0) {
        $fails | Select-Object -First 20 | ForEach-Object { Write-Host ('       ' + $_.Substring(0, [Math]::Min(300, $_.Length))) }
        Write-Host "$tag FAIL: $($tot.Groups[2].Value) controlli rossi"; return
    }
    Write-Host ("  giro completo: " + $tot.Groups[1].Value + " controlli ok, LAB identico")

    if ($Mutanti) {
        # ogni mutazione toglie un pezzo del meccanismo dai sorgenti del programma (su una copia) e deve dare rosso.
        # m4 si vede solo nel testo dello script generato (A13): dopo l'ultimo oggetto la connessione dello script viene chiusa.
        $mutants = @(
            @{ Name = 'm1'; What = 'confronto senza il modo SQL'; File = 'SchemaComparer.cs'; Find = 'ComparesSqlMode\(kind\) && !SameSqlMode\(s\.SqlMode, d\.SqlMode\)'; Replace = 'false' },
            @{ Name = 'm2'; What = 'nessun SET davanti al DROP'; File = 'SchemaComparer.cs'; Find = 'item\.ApplyStatements\.Add\(BuildSetSqlMode\(obj\.SqlMode\)\);'; Replace = '' },
            @{ Name = 'm3'; What = 'SET col modo dello script invece di quello della sorgente'; File = 'SchemaComparer.cs'; Find = 'BuildSetSqlMode\(obj\.SqlMode\)'; Replace = 'BuildSetSqlMode(ScriptSqlMode)' },
            @{ Name = 'm4'; What = 'nessun ritorno al modo dello script'; File = 'SchemaComparer.cs'; Find = 'item\.ApplyStatements\.Add\(BuildSetSqlMode\(ScriptSqlMode\)\);'; Replace = '' },
            @{ Name = 'm5'; What = 'modo vuoto trattato come non leggibile'; File = 'SchemaComparer.cs'; Find = 'if \(obj\.SqlMode == null\)'; Replace = 'if (string.IsNullOrEmpty(obj.SqlMode))' },
            @{ Name = 'm6'; What = 'script eseguito su una connessione del pool'; File = 'MySqlMetadataService.cs'; Find = 'new MySqlConnection\(_scriptConnectionString\)'; Replace = 'new MySqlConnection(_connectionString)' },
            @{ Name = 'm7'; What = 'script interrotto dato per riuscito'; File = 'MySqlMetadataService.cs'; Find = 'if \(stopped && !result\.Aborted\)'; Replace = 'if (false)' },
            @{ Name = 'm8'; What = 'sezione dei trigger non ordinata (ordine della maschera)'; File = 'AlignmentScriptGenerator.cs'; Find = 'items = items\.OrderBy\(i => i\.SortKey \?\? string\.Empty, StringComparer\.Ordinal\)\.ToList\(\);'; Replace = '{ }' },
            @{ Name = 'm9'; What = 'posizione ordinata come testo (10 prima di 2)'; File = 'SchemaComparer.cs'; Find = 'o\.ActionOrder\.ToString\("D10", System\.Globalization\.CultureInfo\.InvariantCulture\)'; Replace = 'o.ActionOrder.ToString(System.Globalization.CultureInfo.InvariantCulture)' },
            @{ Name = 'm10'; What = 'si ricrea solo il trigger diverso, non quelli che lo seguono'; File = 'SchemaComparer.cs'; Find = 'var tail = s\.Skip\(keep\)\.ToList\(\);'; Replace = 'var tail = s.Skip(keep).Where(o => !dst.TryGetValue(o.Name, out var dd) || !SameTriggerContent(o, dd)).ToList();' },
            @{ Name = 'm11'; What = 'trigger in piu contati nell ordine'; File = 'SchemaComparer.cs'; Find = 'string\.Equals\(o\.TriggerGroup, group\.Key, StringComparison\.OrdinalIgnoreCase\) &&\s+names\.Contains\(o\.Name\)\)'; Replace = 'string.Equals(o.TriggerGroup, group.Key, StringComparison.OrdinalIgnoreCase))' },
            @{ Name = 'm12'; What = 'successivi non aggiunti nella selezione parziale'; File = 'AlignmentScriptGenerator.cs'; Find = 'if \(follower\.OrderOnly && Recreates\(follower\) && present\.Add\(follower\)\)'; Replace = 'if (false)' },
            @{ Name = 'm13'; What = 'modo SQL dei trigger fuori dal confronto'; File = 'SchemaComparer.cs'; Find = 'SameSqlMode\(s\.SqlMode, d\.SqlMode\);'; Replace = 'true;' },
            @{ Name = 'm14'; What = 'coda ricreata anche con un trigger non leggibile'; File = 'SchemaComparer.cs'; Find = 'if \(unreadable != null\)'; Replace = 'if (false)' },
            @{ Name = 'm15'; What = 'successivi aggiunti anche se hanno testo diverso'; File = 'AlignmentScriptGenerator.cs'; Find = 'if \(follower\.OrderOnly && Recreates\(follower\)'; Replace = 'if (Recreates(follower)' }
        )
        $killed = 0
        foreach ($m in $mutants) {
            $mexe = Build-Harness $m.Name $m
            if ($null -eq $mexe) { Write-Host ("  FAIL mutazione " + $m.Name + ': non applicabile o non compila'); continue }
            $mout = Run-Harness $mexe
            $mf = @(Get-Fails $mout)
            if (-not (Lab-Same $mout)) { Write-Host ("  FAIL mutazione " + $m.Name + ': LAB non identico dopo la prova'); continue }
            $onlyChecks = @($mf | Where-Object { $_ -notmatch '^FAIL' }).Count -eq 0
            if ($mf.Count -gt 0 -and $onlyChecks) { $killed++; Write-Host ("  ok   mutazione " + $m.Name + ' (' + $m.What + '): ' + $mf.Count + ' rossi') }
            else { Write-Host ("  FAIL mutazione " + $m.Name + ' (' + $m.What + '): non rilevata') }
        }
        if ($killed -ne $mutants.Count) { Write-Host "$tag FAIL: mutazioni rilevate $killed su $($mutants.Count)"; return }
        Write-Host "  mutazioni rilevate: $killed su $($mutants.Count)"
    }
    if ($OggettiAltrui) { Write-Host "  LAB condiviso: fuori dal controllo 'LAB identico' gli oggetti di prova di altre sessioni ($OggettiAltrui)" }
    Write-Host "$tag PASS"; $exit = 0
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    exit $exit
}
