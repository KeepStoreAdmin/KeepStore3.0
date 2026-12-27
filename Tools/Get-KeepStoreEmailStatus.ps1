# EMAIL-SITO-1A. Controllo in SOLA LETTURA delle e-mail di tutti i siti KeepStore di questo server.
# Non spedisce e-mail, non scrive nel database, non cambia file. Non mostra password, utenti, indirizzi, porte o riferimenti.
# Uso (PowerShell come Amministratore):  powershell -NoProfile -ExecutionPolicy RemoteSigned -File C:\KeepStoreEmail\Controlla-Email.ps1
[CmdletBinding()]
param([string]$CredentialRoot = 'C:\ProgramData\KeepStore\EmailCredentials', [string]$ProvaCartella, [string]$ProvaNome, [string]$ProvaPool)
$ErrorActionPreference = 'Stop'
$qui = $PSScriptRoot
$bin = Join-Path $qui 'bin'
# Il connettore chiede versioni vecchie di alcune librerie: si risponde con quelle nella cartella bin.
# Scritto in C#: il connettore apre il collegamento in un altro filo, dove PowerShell non puo rispondere.
Add-Type -TypeDefinition 'using System;using System.IO;using System.Reflection;public static class KsLibrerie{static string d;public static string Sito;public static void Usa(string cartella){d=cartella;AppDomain.CurrentDomain.AssemblyResolve+=Trova;}static Assembly Trova(object s,ResolveEventArgs e){string n=new AssemblyName(e.Name).Name;foreach(var a in AppDomain.CurrentDomain.GetAssemblies())if(a.GetName().Name==n)return a;foreach(var c in new[]{d,Sito}){if(c==null)continue;string f=Path.Combine(c,n+".dll");if(File.Exists(f))return Assembly.LoadFrom(f);}return null;}}'
[KsLibrerie]::Usa($bin)
Get-ChildItem -LiteralPath $bin -Filter *.dll | ForEach-Object { [void][Reflection.Assembly]::LoadFrom($_.FullName) }
. (Join-Path $qui 'Tools\Set-EmailTransportCredential.ps1') -AziendaId 1 -Purpose TRANSACTIONAL
Set-StrictMode -Off
. (Join-Path $qui 'Tools\Import-KeepStoreConfigurationReader.ps1')
Set-StrictMode -Off
Import-KeepStoreConfigurationReader -ReaderSource (Join-Path $qui 'Tools\KeepStoreConfigurationReader.vb')

function Get-NomeHost([string]$v) { $t = ([string]$v).Trim().ToLowerInvariant() -replace '^https?://', ''; return ($t -split '[/:]')[0] }

function Get-RigheRegistro([string]$cartella) {
    $f = Join-Path $cartella 'App_Data\Logs\email-delivery-facade.log'
    if (-not [IO.File]::Exists($f)) { return $null }
    $esiti = @{}; $ultima = $null
    $fs = New-Object IO.FileStream($f, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    $sr = New-Object IO.StreamReader($fs)
    try {
        while ($null -ne ($r = $sr.ReadLine())) {
            if ($r -notmatch '^(\d{4}-\d\d-\d\d \d\d:\d\d):\d\d \| \w+ \| status=(\w+).* code=([A-Za-z0-9_.-]+) classification=([A-Za-z0-9_.-]+)') { continue }
            $q = $Matches[1]; $k = $Matches[4] + ' | ' + $Matches[3]
            if ($Matches[2] -eq 'Succeeded') { $ultima = $q }
            if ($esiti.ContainsKey($k)) { $esiti[$k].N++; $esiti[$k].Al = $q } else { $esiti[$k] = [pscustomobject]@{ Tipo = $k; N = 1; Dal = $q; Al = $q } }
        }
    } finally { $sr.Dispose() }
    return [pscustomobject]@{ Ultima = $ultima; Esiti = @($esiti.Values | Sort-Object Al -Descending) }
}

function Get-Profili([string]$cs) {
    $b = New-Object MySql.Data.MySqlClient.MySqlConnectionStringBuilder($cs)
    $b.ConnectionTimeout = 15; $b.DefaultCommandTimeout = 15; $b.Pooling = $false
    $c = New-Object MySql.Data.MySqlClient.MySqlConnection($b.ConnectionString)
    try {
        $c.Open()
        $cmd = $c.CreateCommand()
        $cmd.CommandText = 'SET SESSION TRANSACTION READ ONLY'; [void]$cmd.ExecuteNonQuery()
        $cmd.CommandText = "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport'"
        $haTabella = [int]$cmd.ExecuteScalar() -eq 1
        $cmd.CommandText = if ($haTabella) { "SELECT a.id, a.url1, a.url2, t.Enabled, t.VerificationStatus, t.CredentialReference, IF(COALESCE(t.ReplyToAddress, '') = '', 0, 1) AS Casella FROM aziende a LEFT JOIN aziende_email_transport t ON t.AziendeId = a.id AND t.Purpose = 'TRANSACTIONAL' ORDER BY a.id LIMIT 50" }
            else { 'SELECT a.id, a.url1, a.url2 FROM aziende a ORDER BY a.id LIMIT 50' }
        $t = New-Object Data.DataTable
        $rd = $cmd.ExecuteReader(); try { $t.Load($rd) } finally { $rd.Dispose() }
        return [pscustomobject]@{ HaTabella = $haTabella; Righe = @($t.Rows) }
    } finally { $c.Dispose() }
}

$siti = @()
if ($ProvaCartella) { $siti += [pscustomobject]@{ Nome = $ProvaNome; Pool = $ProvaPool; Cartella = $ProvaCartella; Host = @($ProvaNome) } }
else {
    Assert-Administrator
    [void][Reflection.Assembly]::LoadFrom((Join-Path $env:windir 'System32\inetsrv\Microsoft.Web.Administration.dll'))
    $m = New-Object Microsoft.Web.Administration.ServerManager
    foreach ($s in $m.Sites) {
        $app = $s.Applications['/']; if ($null -eq $app) { continue }
        $siti += [pscustomobject]@{ Nome = $s.Name; Pool = $app.ApplicationPoolName
            Cartella = [Environment]::ExpandEnvironmentVariables($app.VirtualDirectories['/'].PhysicalPath)
            Host = @($s.Bindings | ForEach-Object { Get-NomeHost $_.Host } | Where-Object { $_ } | Select-Object -Unique) }
    }
}

'CONTROLLO E-MAIL DEI SITI - sola lettura - ' + (Get-Date -Format 'dd/MM/yyyy HH:mm')
foreach ($s in $siti) {
    if (-not (Test-Path -LiteralPath (Join-Path $s.Cartella 'App_Code\TenantEmailTransportProfileResolver.vb'))) { continue }
    ''; '==== ' + $s.Nome + ' ===='
    try {
        $reg = Get-RigheRegistro $s.Cartella
        if ($null -eq $reg) { 'Registro degli invii: non trovato in App_Data\Logs.' }
        else {
            'Ultima e-mail partita: ' + $(if ($reg.Ultima) { $reg.Ultima } else { 'nessuna nel registro' })
            foreach ($e in ($reg.Esiti | Select-Object -First 12)) { '   {0,5} volte  {1}   dal {2} al {3}' -f $e.N, $e.Tipo, $e.Dal, $e.Al }
        }
    } catch { 'Registro degli invii: non leggibile (' + $_.Exception.GetType().Name + ').' }

    [KsLibrerie]::Sito = Join-Path $s.Cartella 'Bin'
    $cs = $null
    try { $cs = [KeepStoreConfigurationReader]::ReadConnectionString($s.Cartella, 'EntropicConnectionString') } catch { 'STOP: collegamento al database del sito non leggibile.'; continue }
    try { $impronta = Get-DatabaseIdentityFromConnectionString $cs (Join-Path $bin 'MySql.Data.dll'); $p = Get-Profili $cs }
    catch { $x = $_.Exception; while ($x.InnerException) { $x = $x.InnerException }; 'STOP: database non leggibile (' + $x.GetType().Name + $(if ($x.Number) { ' ' + $x.Number }) + ').'; continue }
    finally { $cs = $null }

    $mie = @($p.Righe | Where-Object { $r = $_; $s.Host | Where-Object { $_ -and ($_ -eq (Get-NomeHost $r.url1) -or $_ -eq (Get-NomeHost $r.url2)) } })
    if ($mie.Count -ne 1) { 'STOP: azienda del sito non riconosciuta (' + $mie.Count + ' corrispondenze).'; continue }
    $a = $mie[0]
    'Azienda numero ' + $a.id
    if (-not $p.HaTabella) { 'CAUSA: manca la tabella della posta nel database di questo negozio.'; continue }
    if ($a.Enabled -is [DBNull]) { 'CAUSA: posta mai configurata per questo negozio.'; continue }
    'Profilo: acceso=' + [int]$a.Enabled + ' stato=' + $a.VerificationStatus + ' casella del negozio=' + $a.Casella

    $rif = [regex]::Match([string]$a.CredentialReference, '^dpapi-v1:([0-9a-f]{64}):([1-9][0-9]{0,9}):(TRANSACTIONAL):([0-9a-f]{32})$')
    $serve = $true
    if ([string]$a.CredentialReference -cmatch '^dpapi-v2:[A-Za-z0-9+/]{40,500}={0,2}$') { 'Password salvata dal gestionale (Pannello del sito, pagina E-mail). Se le e-mail non partono, rimetterla da quella pagina: qui non serve nessun comando.'; $serve = $false }
    elseif (-not $rif.Success -or [int]$rif.Groups[2].Value -ne [int]$a.id) { 'CAUSA: riferimento della password non valido.' }
    elseif ($rif.Groups[1].Value -cne $impronta) { 'CAUSA: la password e legata al VECCHIO collegamento del database (indirizzo o porta cambiati). Va inserita di nuovo.' }
    elseif (-not (Test-Path -LiteralPath (Join-Path $CredentialRoot (Join-Path $impronta (Join-Path ([string]$a.id) ('TRANSACTIONAL\' + $rif.Groups[4].Value + '.bin')))))) { 'CAUSA: la password non e depositata su questo server.' }
    else { 'Password depositata e legata al collegamento giusto. Se le e-mail non partono, la causa e il codice qui sopra.'; $serve = $false }

    if ($serve) {
        $okAcl = $true
        try {
            if ((Test-Path -LiteralPath $CredentialRoot) -and (Get-ChildItem -LiteralPath $CredentialRoot -Force | Select-Object -First 1)) {
                $sids = @(Get-RequiredStoreSids (Get-ApplicationPoolIdentitySid $s.Pool)); $okAcl = Test-ProtectedAcl (Get-Acl -LiteralPath $CredentialRoot) $sids
            }
        } catch { $okAcl = $false }
        if ($okAcl) {
            'RIPRISTINO, passo 1 (chiede la password due volte, senza mostrarla):'
            '   powershell -NoProfile -ExecutionPolicy RemoteSigned -File "' + (Join-Path $qui 'Tools\Set-EmailTransportCredential.ps1') + '" -AziendaId ' + $a.id + ' -Purpose TRANSACTIONAL -ApplicationRoot "' + $s.Cartella.TrimEnd('\') + '" -ApplicationPoolName "' + $s.Pool + '"'
        } else { 'RIPRISTINO: i permessi della cartella delle password sono di un altro sito. NON forzare: manda questo risultato a Claude.' }
    }
}
''; 'FINE. Nessuna modifica fatta.'
