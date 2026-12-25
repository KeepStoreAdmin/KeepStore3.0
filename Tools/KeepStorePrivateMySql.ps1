# NEWSLETTER-DB-TESTS-PRIVATE-1A - MySQL privato e temporaneo per i test che creano e cancellano oggetti del database (installazione, ripresa, rollback).
# NON e il LAB condiviso e non lo puo raggiungere: il server privato ha la rete spenta e risponde solo su una named pipe col nome casuale di questo giro; il client
# usa solo quella pipe (nessuna porta, nessuna credenziale, nessun ripiego). Dal LAB prende soltanto i programmi MySQL. Nessun dato di clienti.
# I test lavorano come ks_prova, con gli stessi permessi dell'account del LAB (tutto sullo schema, SHOW_ROUTINE); root solo per avvio e spegnimento.
# Uso:  . KeepStorePrivateMySql.ps1;  Start-PrivateMySql;  Invoke-PrivateSql $sql [-Write];  in finally: Stop-PrivateMySql (restituisce '' oppure il problema).
# Il server sta in un Job di Windows legato a questo processo: se il test viene interrotto, si chiude da solo; la cartella la toglie l'avvio successivo.
# Solo ASCII (Windows PowerShell 5.1). Prova: Test-PrivateMySql.ps1.

$script:PmPrefix = 'ks-private-mysql-'
$script:PmEngine = 'C:\Temp\KeepStoreRegOrderLab-20261025\mysql\engine'
$script:PmDir = ''; $script:PmPipe = ''; $script:PmUser = 'root'; $script:PmProc = $null; $script:PmJob = [IntPtr]::Zero; $script:PmDatabase = ''

function Initialize-PrivateMySqlJob {
    if (-not ('KsPrivateJob' -as [type])) {
        Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class KsPrivateJob {
  [StructLayout(LayoutKind.Sequential)] struct Basic { public long a; public long b; public uint LimitFlags; public UIntPtr c; public UIntPtr d; public uint e; public UIntPtr f; public uint g; public uint h; }
  [StructLayout(LayoutKind.Sequential)] struct Io { public ulong a, b, c, d, e, f; }
  [StructLayout(LayoutKind.Sequential)] struct Ext { public Basic B; public Io I; public UIntPtr a, b, c, d; }
  [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr a, string n);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetInformationJobObject(IntPtr j, int c, ref Ext i, int l);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr j, IntPtr p);
  [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
  public static IntPtr Create() { IntPtr j = CreateJobObject(IntPtr.Zero, null); Ext e = new Ext(); e.B.LimitFlags = 0x2000; if (j == IntPtr.Zero || !SetInformationJobObject(j, 9, ref e, Marshal.SizeOf(typeof(Ext)))) throw new Exception("job"); return j; }
  public static void Add(IntPtr j, IntPtr p) { if (!AssignProcessToJobObject(j, p)) throw new Exception("job assign " + Marshal.GetLastWin32Error()); }
}
'@
    }
    if ($script:PmJob -eq [IntPtr]::Zero) { $script:PmJob = [KsPrivateJob]::Create() }
}

# Toglie le cartelle lasciate da un giro interrotto: solo le proprie (nome col numero di processo) e solo se quel processo non c'e piu.
function Remove-PrivateMySqlLeftovers {
    foreach ($d in @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter ($script:PmPrefix + '*') -ErrorAction SilentlyContinue)) {
        $m = [regex]::Match($d.Name, '^' + $script:PmPrefix + '(\d+)-[0-9a-f]{32}$')
        if ($m.Success -and $null -eq (Get-Process -Id ([int]$m.Groups[1].Value) -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function Start-PrivateMySqlProcess([string]$arguments) {
    $i = New-Object Diagnostics.ProcessStartInfo
    $i.FileName = Join-Path $script:PmEngine 'bin\mysqld.exe'; $i.Arguments = $arguments; $i.UseShellExecute = $false; $i.CreateNoWindow = $true
    $p = [Diagnostics.Process]::Start($i)
    [KsPrivateJob]::Add($script:PmJob, $p.Handle)
    return $p
}

# $ServerUuid: solo per la prova dell'aiuto del LAB (Test-NewsletterLabState), che rifiuta di scrivere su un server con un'altra identita.
function Start-PrivateMySql([string]$Database, [string]$ServerUuid = '') {
    if ($Database -notmatch '^[a-z0-9_]+$') { throw 'nome del database privato non valido' }
    if (-not (Test-Path -LiteralPath (Join-Path $script:PmEngine 'bin\mysqld.exe'))) { throw 'programmi MySQL del LAB assenti' }
    Remove-PrivateMySqlLeftovers
    Initialize-PrivateMySqlJob
    $script:PmDir = Join-Path ([IO.Path]::GetTempPath()) ($script:PmPrefix + $PID + '-' + [Guid]::NewGuid().ToString('N'))
    $data = Join-Path $script:PmDir 'data'
    $null = New-Item -ItemType Directory -Path $data
    $init = Start-PrivateMySqlProcess ('--no-defaults --initialize-insecure "--basedir=' + $script:PmEngine + '" "--datadir=' + $data + '" "--log-error=' + (Join-Path $script:PmDir 'init.log') + '"')
    if (-not $init.WaitForExit(120000) -or $init.ExitCode -ne 0) { throw 'creazione dei dati del MySQL privato fallita' }
    if ($ServerUuid -ne '') { [IO.File]::WriteAllText((Join-Path $data 'auto.cnf'), "[auto]`nserver-uuid=$ServerUuid`n") }
    $script:PmPipe = Split-Path -Leaf $script:PmDir
    $script:PmUser = 'root'; $script:PmDatabase = ''
    # --no-monitor: un processo solo (senza, su Windows mysqld ne apre un secondo, che sopravvive alla chiusura del primo)
    $script:PmProc = Start-PrivateMySqlProcess ('--no-defaults --no-monitor "--basedir=' + $script:PmEngine + '" "--datadir=' + $data + '" --skip-networking --enable-named-pipe --socket=' + $script:PmPipe +
        ' --mysqlx=OFF --skip-log-bin --innodb-buffer-pool-size=64M --innodb-flush-log-at-trx-commit=2 --performance-schema=OFF "--log-error=' + (Join-Path $script:PmDir 'err.log') + '"')
    $limit = (Get-Date).AddSeconds(60)
    while ($true) {
        if ($script:PmProc.HasExited -or (Get-Date) -gt $limit) { throw 'MySQL privato non partito' }
        if ((Invoke-PrivateSql 'SELECT 1;') -match 'client exit=0') { break }
        Start-Sleep -Milliseconds 300
    }
    $o = Invoke-PrivateSql ("CREATE DATABASE $Database CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; CREATE USER ks_prova@localhost; GRANT ALL PRIVILEGES ON $Database.* TO ks_prova@localhost; GRANT SHOW_ROUTINE ON *.* TO ks_prova@localhost;") -Write
    if ($o -notmatch 'client exit=0') { throw ('database privato non creato: ' + $o) }
    $script:PmDatabase = $Database; $script:PmUser = 'ks_prova'
}

function New-PrivateSqlClient {
    if ($script:PmPipe -eq '') { throw 'MySQL privato non avviato' }
    $i = New-Object Diagnostics.ProcessStartInfo
    $i.FileName = Join-Path $script:PmEngine 'bin\mysql.exe'
    $i.Arguments = '--no-defaults --protocol=PIPE --socket=' + $script:PmPipe + ' --user=' + $script:PmUser + ' --connect-timeout=8 --batch --default-character-set=utf8mb4 ' + $script:PmDatabase
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardInput = $true; $i.RedirectStandardOutput = $true; $i.RedirectStandardError = $true
    $i.StandardOutputEncoding = [Text.Encoding]::UTF8; $i.StandardErrorEncoding = [Text.Encoding]::UTF8
    $i.EnvironmentVariables.Remove('MYSQL_PWD')
    return $i
}
# Avvia e non aspetta (per due connessioni insieme); Complete-PrivateSql ne raccoglie l'uscita.
function Start-PrivateSql([string]$sql, [switch]$Write) {
    $p = [Diagnostics.Process]::Start((New-PrivateSqlClient))
    $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
    $b = (New-Object Text.UTF8Encoding($false)).GetBytes($(if ($Write) { '' } else { "SET SESSION TRANSACTION READ ONLY;`n" }) + $sql)
    try { $p.StandardInput.BaseStream.Write($b, 0, $b.Length); $p.StandardInput.Close() } catch [IO.IOException] { }   # il client puo chiudere prima (errore gia nello script)
    return [pscustomobject]@{ Process = $p; Out = $o; Err = $e; Mode = $(if ($Write) { 'READ-WRITE' } else { 'READ-ONLY' }) }
}
# Stesso formato di Invoke-KeepStoreLabSql.ps1.
function Complete-PrivateSql($run) {
    if (-not $run.Process.WaitForExit(300000)) { $run.Process.Kill(); return 'stderr: tempo scaduto' }
    $run.Process.WaitForExit()
    $r = 'mode=' + $run.Mode + ' client exit=' + $run.Process.ExitCode + "`n" + ($run.Out.Result -replace "`r`n", "`n")
    if ($run.Err.Result.Trim()) { $r += "`nstderr: " + $run.Err.Result.Trim() }
    $run.Process.Dispose()
    return $r
}
function Invoke-PrivateSql([string]$sql, [switch]$Write) { return (Complete-PrivateSql (Start-PrivateSql $sql -Write:$Write)) }

# Spegne e cancella; la chiusura del Job e la rete di sicurezza. Un server morto prima della fine e un problema: i suoi errori potevano sembrare mutazioni viste.
function Stop-PrivateMySql {
    $bad = ''
    try {
        if ($null -ne $script:PmProc -and $script:PmProc.HasExited) { $bad = 'server spento prima della fine del test' }
        elseif ($null -ne $script:PmProc) {
            $script:PmDatabase = ''; $script:PmUser = 'root'
            try { $null = Invoke-PrivateSql 'SHUTDOWN;' -Write } catch { }
            if (-not $script:PmProc.WaitForExit(20000)) { $bad = 'spento con la forza' }
        }
    } finally {
        if ($script:PmJob -ne [IntPtr]::Zero) { $null = [KsPrivateJob]::CloseHandle($script:PmJob); $script:PmJob = [IntPtr]::Zero }
        for ($k = 0; $k -lt 10 -and $script:PmDir -ne '' -and (Test-Path -LiteralPath $script:PmDir); $k++) {
            Remove-Item -LiteralPath $script:PmDir -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath $script:PmDir) { Start-Sleep -Milliseconds 500 }
        }
        if ($script:PmDir -ne '' -and (Test-Path -LiteralPath $script:PmDir)) { $bad = ($bad + ' cartella temporanea rimasta').Trim() }
        $script:PmProc = $null; $script:PmPipe = ''; $script:PmDir = ''
    }
    return $bad
}

# Base sintetica per gli script della newsletter: le tre tabelle toccate con i tipi veri (LAB del 25/12/2026), i due trigger del gestionale su utenti,
# 3.000 clienti inventati (@negozio.test: dominio riservato) e tre vecchie viste di prova nella forma esatta che gli script riconoscono.
function Initialize-NewsletterBase {
    $u = 'CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL'
    $sql = "SET SESSION cte_max_recursion_depth = 5000;`n" + "CREATE TABLE utenti (Id int NOT NULL AUTO_INCREMENT, AziendeId int NOT NULL DEFAULT '1', Codice int DEFAULT '0', UtentiTipoId int DEFAULT '0', RagioneSociale varchar(200) $u, CognomeNome varchar(150) $u," +
        " Email varchar(50) $u, Listino int DEFAULT '1', Privacy int DEFAULT '0', Abilitato int DEFAULT '1', DataRegistrazione timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP, NewsLetter int DEFAULT '0', email_pec varchar(256) $u," +
        " PRIMARY KEY (Id), KEY Id (Id), KEY idxUtentiTipoId (UtentiTipoId), KEY idx_Codice (Codice), KEY idx_RagioneSociale (RagioneSociale)) ENGINE=InnoDB DEFAULT CHARSET=latin1;`n" +
        "CREATE TABLE logoperazioni (id int NOT NULL AUTO_INCREMENT, Descrizione varchar(500) $u, NDoc int DEFAULT '0', Datadoc date DEFAULT NULL, AziendeId int DEFAULT '0', Utente varchar(100) $u," +
        " dataoperazione timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (id)) ENGINE=InnoDB DEFAULT CHARSET=latin1;`n" +
        "CREATE TABLE sysparametristored (id int NOT NULL AUTO_INCREMENT, NomeStore varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL, NomeParametro varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL," +
        " Tipo varchar(50) $u, Lunghezza double(15,3) DEFAULT '-1.000', Direzione varchar(15) $u, PRIMARY KEY (NomeStore, NomeParametro), UNIQUE KEY id (id)) ENGINE=InnoDB DEFAULT CHARSET=latin1;`n" +
        "INSERT INTO sysparametristored (NomeStore, NomeParametro, Tipo, Lunghezza, Direzione) VALUES ('Newlogin', 'parUserName', 'varchar', 50, 'IN'), ('Newlogin', 'parRetVal', 'int', -1, 'OUT');`n" +
        "DELIMITER `$`$`nCREATE TRIGGER ControllaUtenti_ins BEFORE INSERT ON utenti FOR EACH ROW BEGIN INSERT INTO logoperazioni SET Descrizione = CONCAT('Inserito nuovo utente :', NEW.RagioneSociale), NDoc = 0, AziendeId = 1, Utente = SESSION_USER(); END`$`$`n" +
        "CREATE TRIGGER ControllaUtenti_upd BEFORE UPDATE ON utenti FOR EACH ROW BEGIN INSERT INTO logoperazioni SET Descrizione = CONCAT('Aggiornato utente :', NEW.RagioneSociale, ' con id:', NEW.Id), NDoc = 0, AziendeId = 1, Utente = CONCAT(USER()); END`$`$`nDELIMITER ;`n" +
        # n = 1..3000: due aziende, listini 1-10, un cliente su 3 non iscritto, tipo 5 o NULL, doppioni (stesso indirizzo, altro listino o altra azienda), maiuscole, spazi, tab,
        # indirizzi NULL, vuoti, senza chiocciola, accentati, flag NULL
        "INSERT INTO utenti (AziendeId, UtentiTipoId, RagioneSociale, CognomeNome, Email, Listino, NewsLetter) WITH RECURSIVE s (n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM s WHERE n < 3000)" +
        " SELECT IF(n MOD 7 IN (0, 1), 2, 1), CASE WHEN n MOD 23 = 0 THEN 5 WHEN n MOD 29 = 0 THEN NULL ELSE 1 END, IF(n MOD 37 = 0, NULL, CONCAT('Cliente ', n)), CONCAT('Prova ', n)," +
        " CASE WHEN n MOD 101 = 0 THEN NULL WHEN n MOD 103 = 0 THEN '' WHEN n MOD 107 = 0 THEN 'senza chiocciola' WHEN n MOD 109 = 0 THEN CONCAT(' c', n, '@negozio.test') WHEN n MOD 113 = 0 THEN CONCAT(CHAR(9 USING utf8mb4), 'c', n, '@negozio.test')" +
        " WHEN n MOD 127 = 0 THEN CONCAT('c', n, CONVERT(X'c3a8' USING utf8mb4), '@negozio.test') WHEN n MOD 11 = 0 THEN CONCAT('C', n - 1, '@Negozio.TEST') WHEN n MOD 13 = 0 THEN CONCAT('c', n, '@negozio.test  ')" +
        " WHEN n MOD 17 = 0 THEN CONCAT('c', n - 4, '@negozio.test') ELSE CONCAT('c', n, '@negozio.test') END, IF(n MOD 41 = 0, NULL, 1 + n MOD 10), CASE WHEN n MOD 3 = 0 THEN 0 WHEN n MOD 43 = 0 THEN NULL ELSE 1 END FROM s;`n"
    foreach ($l in 1, 2, 10) { $sql += "CREATE VIEW ``$($l)_listino`` AS SELECT Email AS email FROM utenti WHERE UtentiTipoId <> 5 AND Email <> '' AND Listino = $l AND NewsLetter = 1;`n" }
    $o = Invoke-PrivateSql $sql -Write
    if ($o -notmatch 'client exit=0' -or $o -match 'stderr:') { throw ('base sintetica non creata: ' + $o) }
}
