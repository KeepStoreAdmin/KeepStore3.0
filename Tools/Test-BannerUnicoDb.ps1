[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants)

# BANNER-UNICO-DB-1A. Database della gestione unica dei banner: sei colonne in fondo a bannerv2, tabella bannerv2_click,
# viste vbannersito e vbannersitoclick, routine NewBannerSito, ModBannerSito, BannerSitoClick e righe del registro.
# (A) script del documento docs/BANNER_UNICO_DB_SCRIPTS.md: parametri, controllo esatto, ogni scrittura in PREPARE col controllo,
#     sessione in sola lettura prima delle routine (che non stanno in PREPARE), UPDATE ultima istruzione di ModBannerSito,
#     routine vecchie mai toccate, solo ASCII; mutanti.
# (B) LAB MySQL 8.4 (parametri sostituiti con LAB e ks_claude_lab): parametri sbagliati in --force = nessuna scrittura;
#     forward, routine, verify; stati e date; click; New e Mod; registro; routine vecchie invariate; rollback con conferma.
#     Se il LAB ha gia lo schema applicato (banco del gestionale) il ciclo forward/rollback si salta e il LAB resta com'era.
# BANNER-UNICO-DB-1B: le tre colonne di testo nuove e i parametri di testo delle routine sono utf8mb4 (collation utf8mb4_0900_ai_ci);
#     il forward converte le colonne nate in un altro set di caratteri. Sul LAB con lo schema gia applicato la conversione si prova
#     prima dell'istantanea: stato misto (una colonna tolta, una latin1 con un valore accentato, una gia giusta), poi forward.
# Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = Join-Path $root 'docs\BANNER_UNICO_DB_SCRIPTS.md'
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'BANNER_UNICO_DB FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$conf = 'COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1'
$rw = "'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');"
$run = "`nPREPARE ks_st FROM @ks_s;`nEXECUTE ks_st;"
$lockOk = 'SET @ks_s = IF(' + $guard + ', ' + $rw
$lockPre = 'SET @ks_s = IF(' + $guard + ' AND @ks_pre = 1, ' + $rw
$lockConf = 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', ' + $rw
$names = @('preflight', 'forward', 'routine', 'verify', 'rollback')
$nuove = 'NewBannerSito|ModBannerSito|BannerSitoClick'
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261221_BANNER_UNICO_DB_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}

# ---------------------------------------------------------------- (A) statico
function Test-Static([string]$d, [switch]$Quiet) {
    $fails = New-Object Collections.Generic.List[string]
    function T([bool]$ok, [string]$n) { if (-not $ok) { $fails.Add($n) } }
    foreach ($k in $names) {
        $s = Get-Script $d $k
        T ($null -ne $s) ('D01 script ' + $k)
        if ($null -eq $s) { continue }
        T ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';")) ('D02 parametri ' + $k)
        T ($s.Contains($guard) -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI')) ('D03 controllo ' + $k)
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        T (-not ($code -match '(?i)DEFINER|(^|\n)\s*USE\s')) ('D04 niente DEFINER e USE ' + $k)
        T (-not ($s -match '[^\x00-\x7F]')) ('D05 solo ASCII ' + $k)
        T (-not ($code -match '(?i)PROCEDURE\s+(IF\s+EXISTS\s+)?(NewbannerV2|ModbannerV2|DelbannerV2)\b')) ('D06 routine vecchie non toccate ' + $k)
        $inBody = $false
        foreach ($line in ($code -split "`n")) {
            if ($line -eq 'DELIMITER $$') { $inBody = $true; if ($k -ne 'routine') { $fails.Add('D07 corpo di routine fuori dal blocco routine ' + $k) }; continue }
            if ($line -eq 'DELIMITER ;') { $inBody = $false; continue }
            if ($inBody) { continue }
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE|CALL)\s') {
                $allowed = (($k -eq 'routine' -or $k -eq 'rollback') -and ($line -cmatch ('^DROP PROCEDURE IF EXISTS (' + $nuove + ');$')))
                if (-not $allowed) { $fails.Add('D08 scrittura fuori da PREPARE ' + $k) }
            }
            if ($line -match "'(ALTER TABLE|CREATE TABLE|CREATE OR REPLACE VIEW|DROP VIEW|DROP TABLE|DELETE FROM|INSERT INTO|UPDATE) ") {
                $prefix = if ($k -eq 'rollback') { 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', IF(' } else { 'SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, IF(' }
                if (-not $line.StartsWith($prefix)) { $fails.Add('D09 scrittura senza controllo ' + $k) }
                if ($k -eq 'preflight' -or $k -eq 'verify') { $fails.Add('D10 scrittura in un blocco di sola lettura ' + $k) }
            }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not $s.Contains('READ WRITE')) ('D11 la sola lettura non tocca la sessione ' + $k) }
    }
    $f = Get-Script $d 'forward'
    if ($null -ne $f) {
        $first = $f.IndexOf("'ALTER TABLE")
        T ($f.Contains($lockOk + $run) -and $f.IndexOf($lockPre + $run) -ge 0 -and $first -gt $f.IndexOf($lockPre + $run)) 'F01 sessione bloccata prima della prima scrittura'
        $lwt = $f.IndexOf('SET SESSION lock_wait_timeout = 10;')
        T ($lwt -ge 0 -and $first -gt $lwt) 'F02 lock_wait_timeout prima del primo ALTER'
        T ([regex]::Matches($f, "'ALTER TABLE bannerv2 ADD COLUMN ").Count -eq 6) 'F03 sei colonne'
        $iDis = $f.IndexOf("THEN ''disabilitato''"); $iSca = $f.IndexOf("THEN ''scaduto''"); $iPro = $f.IndexOf("THEN ''programmato''")
        T ($iDis -gt 0 -and $iSca -gt $iDis -and $iPro -gt $iSca -and $f.Contains('b.DataFine < b.DataInizio')) 'F04 precedenza degli stati: disabilitato, scaduto, programmato'
        T ($f.Contains('FROM bannerv2 b LEFT JOIN bannerv2_click c ON c.BannerId = b.ID GROUP BY b.ID') -and $f.Contains('COALESCE(SUM(c.Click), 0) AS ClickTotale')) 'F05 vista dei click: da bannerv2, zeri'
        T ($f -match "IF\(.*'BANNER_UNICO_DB_FORWARD_OK'") 'F06 esito da una verifica'
        $addVar = [regex]::Matches($f, "'ALTER TABLE bannerv2 ADD COLUMN \w+ varchar\(\d+\)").Count
        $addOk = [regex]::Matches($f, "'ALTER TABLE bannerv2 ADD COLUMN \w+ varchar\(\d+\) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL'").Count
        T ($addVar -eq 3 -and $addOk -eq 3) 'F07 colonne di testo create in utf8mb4 (utf8mb4_0900_ai_ci)'
        $n = 4; $modOk = $true
        foreach ($c in @('ImmagineMobile varchar(300)', 'Sottotitolo varchar(300)', 'TestoPulsante varchar(60)')) {
            if (-not $f.Contains('IF(@ks_c' + $n + ' = 1 AND @ks_t' + $n + " = 0, 'ALTER TABLE bannerv2 MODIFY COLUMN " + $c + " CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL'")) { $modOk = $false }
            $n++
        }
        T ($modOk -and [regex]::Matches($f, "'ALTER TABLE bannerv2 MODIFY COLUMN ").Count -eq 3) 'F08 conversione delle tre colonne di testo, solo se la collation e diversa'
        T ($f -match "IF\(.*@ks_t4 = 1 AND @ks_t5 = 1 AND @ks_t6 = 1.*'BANNER_UNICO_DB_FORWARD_OK'" -and $f.Contains("(@ks_c4 = 0 OR @ks_t4 = 1 OR @ks_m4 = 1)") -and $f.Contains("AND EXTRA = '' AND COLUMN_COMMENT = '')")) 'F09 esito solo con le colonne in utf8mb4; STOP se la colonna da convertire ha altri attributi'
    }
    $r = Get-Script $d 'routine'
    if ($null -ne $r) {
        $firstDrop = $r.IndexOf('DROP PROCEDURE IF EXISTS')
        T ($r.Contains($lockOk + $run) -and $r.IndexOf($lockPre + $run) -ge 0 -and $firstDrop -gt $r.IndexOf($lockPre + $run)) 'R01 sessione bloccata prima delle routine'
        T ($r.Contains('SELECT v.ID, CURDATE(), 1 FROM vbannersito v') -and $r.Contains('v.AziendeId = parAziendeId') -and $r.Contains('parAziendeId > 0') -and $r.Contains('v.Visibile = 1')) 'R02 click: primo valore 1, azienda, visibile'
        $mod = [regex]::Match($r, '(?s)CREATE PROCEDURE ModBannerSito\(.*?\nBEGIN\n(.*?)\nEND\$\$').Groups[1].Value
        $modLines = @($mod -split "`n")
        T ($modLines.Count -eq 3 -and $modLines[0].StartsWith('  DELETE FROM bannerv2_click WHERE BannerId = parId AND EXISTS') -and $modLines[1].StartsWith('  UPDATE bannerv2 SET AziendeId = parAziendeId, ') -and $modLines[1].EndsWith(' WHERE ID = parId;') -and $modLines[2] -eq '  SET parRetVal = parId;') 'R03 ModBannerSito: UPDATE ultima istruzione che tocca righe'
        T ($r.Contains('SET parRetVal = LAST_INSERT_ID();')) 'R04 NewBannerSito restituisce l id inserito'
        T ($r.Contains("SET SESSION sql_mode = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';") -and $r.IndexOf('SET SESSION sql_mode = ') -lt $firstDrop) 'R05 sql_mode fissata prima delle routine'
        T ($r.Contains('ORDER BY p.ORDINAL_POSITION') -and $r.Contains('p.SPECIFIC_SCHEMA = DATABASE()')) 'R06 registro dai parametri reali, in ordine'
        T ($r -match "IF\(.*'BANNER_UNICO_DB_ROUTINE_OK'") 'R07 esito da una verifica'
        $parOk = $true
        foreach ($pn in @('NewBannerSito', 'ModBannerSito')) {
            $sig = [regex]::Match($r, '(?m)^CREATE PROCEDURE ' + $pn + '\((.*)\)$').Groups[1].Value
            if ([regex]::Matches($sig, 'varchar\(\d+\)').Count -ne 7 -or [regex]::Matches($sig, 'varchar\(\d+\) CHARACTER SET utf8mb4(,|$)').Count -ne 7) { $parOk = $false }
        }
        T ($parOk -and $r -match "IF\(.*@ks_parcs = 1.*'BANNER_UNICO_DB_ROUTINE_OK'" -and $r -match 'SET @ks_pre = IF\(.*@ks_t4 = 1 AND @ks_t5 = 1 AND @ks_t6 = 1') 'R08 parametri di testo in utf8mb4; routine solo dopo la conversione delle colonne'
    }
    $v = Get-Script $d 'verify'
    if ($null -ne $v) {
        T ([regex]::Matches($v, "AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'\)").Count -eq 3 -and $v -match "(?s)IF\([^;]*@ks_t4 = 1 AND @ks_t5 = 1 AND @ks_t6 = 1[^;]*@ks_parcs = 1[^;]*'BANNER_UNICO_DB_VERIFY_OK'" -and $v.Contains("AND DATA_TYPE = 'varchar' AND CHARACTER_SET_NAME = 'utf8mb4') = 14")) 'V01 verify: collation delle tre colonne e set di caratteri dei quattordici parametri'
    }
    $b = Get-Script $d 'rollback'
    if ($null -ne $b) {
        $firstDrop = $b.IndexOf('DROP PROCEDURE IF EXISTS')
        T ($b.IndexOf($lockConf + $run) -ge 0 -and $firstDrop -gt $b.IndexOf($lockConf + $run) -and -not $b.Contains($lockOk)) 'B01 rollback: sessione scrivibile solo con la conferma'
        T ($b.Contains("NomeStore IN (''NewBannerSito'', ''ModBannerSito'', ''BannerSitoClick'')")) 'B02 rollback: registro dei tre nomi'
        T ([regex]::Matches($b, "'ALTER TABLE bannerv2 DROP COLUMN ").Count -eq 6) 'B03 rollback: sei colonne'
        T ($b.Contains('BannerPosizione3CheTornerannoVisibili')) 'B04 rollback: conta i banner che tornano visibili'
        T (-not $b.Contains('@ks_t4 = ') -and -not $b.Contains('MODIFY COLUMN')) 'B05 rollback: non dipende dal set di caratteri'
    }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
$staticFails = Test-Static $doc
if ($staticFails.Count -eq 0) { Write-Host '  ok   script del documento (regole statiche)' }
if (-not $SkipMutants -and $staticFails.Count -eq 0) {
    $fw = Get-Script $doc 'forward'
    $firstAlter = [regex]::Match($fw, "SET @ks_s = IF\(" + [regex]::Escape($guard) + "[^\n]*'ALTER TABLE bannerv2 ADD COLUMN Abilitato[^\n]*").Value
    $whenSca = [regex]::Match($fw, "WHEN b\.DataFine IS NOT NULL AND \(.*?\) THEN ''scaduto'' ").Value
    $whenPro = [regex]::Match($fw, "WHEN b\.DataInizio IS NOT NULL AND b\.DataInizio > CURDATE\(\) THEN ''programmato'' ").Value
    $mutants = @(
        @{ Id = 'M01 scrittura senza controllo'; Old = $firstAlter; New = $firstAlter.Replace($guard, '1 = 1') },
        @{ Id = 'M02 routine senza sessione in sola lettura'; Old = ($lockPre + $run + "`nDEALLOCATE PREPARE ks_st;").Replace("`n", "`r`n"); New = '' },
        @{ Id = 'M03 precedenza delle date invertita'; Old = ($whenSca + $whenPro); New = ($whenPro + $whenSca) },
        @{ Id = 'M04 primo click non esplicito'; Old = 'SELECT v.ID, CURDATE(), 1 FROM vbannersito v'; New = 'SELECT v.ID, CURDATE(), 0 FROM vbannersito v' },
        @{ Id = 'M05 istruzione dopo l UPDATE di Mod'; Old = '  SET parRetVal = parId;'; New = "  SET parRetVal = parId;`r`n  SELECT COUNT(*) INTO @ks_x FROM bannerv2;" },
        @{ Id = 'M06 colonna di testo creata senza set di caratteri'; Old = "'ALTER TABLE bannerv2 ADD COLUMN Sottotitolo varchar(300) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL'"; New = "'ALTER TABLE bannerv2 ADD COLUMN Sottotitolo varchar(300) NULL'" },
        @{ Id = 'M07 conversione mai eseguita'; Old = "IF(@ks_c5 = 1 AND @ks_t5 = 0, 'ALTER TABLE bannerv2 MODIFY COLUMN Sottotitolo"; New = "IF(1 = 0, 'ALTER TABLE bannerv2 MODIFY COLUMN Sottotitolo" },
        @{ Id = 'M08 collation non controllata'; Old = " AND COLLATION_NAME = 'utf8mb4_0900_ai_ci')"; New = ')' },
        @{ Id = 'M09 un parametro senza set di caratteri'; Old = 'IN parTestoPulsante varchar(60) CHARACTER SET utf8mb4, IN parId double'; New = 'IN parTestoPulsante varchar(60), IN parId double' },
        @{ Id = 'M10 altra collation'; Old = 'COLLATE utf8mb4_0900_ai_ci NULL'; New = 'COLLATE utf8mb4_unicode_ci NULL' }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        if ([string]::IsNullOrEmpty($mu.Old) -or -not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        if ((Test-Static ($doc.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('BANNER_UNICO_DB FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
}
if ($staticFails.Count -gt 0) { Write-Host 'BANNER_UNICO_DB FAIL (statico): LAB non eseguito'; exit 1 }
if ($SkipLab) { Write-Host 'BANNER_UNICO_DB PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-bannerunico-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$labFails = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $labFails.Add($name) } }
function Invoke-Sql([string]$sql, [switch]$Write, [switch]$Force) {
    $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
    try {
        $a = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $labSql, '-SqlFile', $f, '-MaxChars', '200000')
        if ($Write) { $a += '-Write' }
        if ($Force) { $a += '-Force' }
        return (@(& powershell.exe @a) -join "`n")
    } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}
function Get-Value([string]$out, [string]$label) {
    $lines = $out -split "`n"
    for ($i = 0; $i -lt $lines.Count - 1; $i++) { if ($lines[$i].Trim() -eq $label) { return $lines[$i + 1].Trim() } }
    return ''
}
function Lab-Script([string]$k, [string]$db, [string]$acct) {
    $s = Get-Script $doc $k
    $s = [regex]::Replace($s, "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $db + "';")
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = '" + $acct + "';")
}
$labDb = 'keepstore_regorder_lab_20261025'
$confSql = "SET @KeepStoreConfirmBannerUnicoRollback = 1;`n"
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'BANNER_UNICO_DB STOP: LAB non riconosciuto o non 8.4'; exit 1 }

# stato: colonne e dati di bannerv2, oggetti nuovi, routine (nuove e vecchie, con data di modifica), registro
$stateSql = @"
SET SESSION group_concat_max_len = 1000000;
SELECT CONCAT_WS('|',
  (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME IN ('Abilitato', 'DataInizio', 'DataFine', 'ImmagineMobile', 'Sottotitolo', 'TestoPulsante')),
  (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewBannerSito', 'ModBannerSito', 'BannerSitoClick')),
  (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('bannerv2_click', 'vbannersito', 'vbannersitoclick')),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', ORDINAL_POSITION, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, 'NULL'), COALESCE(COLLATION_NAME, '-'), EXTRA, COLUMN_COMMENT) ORDER BY ORDINAL_POSITION SEPARATOR ';')) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2'),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', ID, COALESCE(AziendeId, 'N'), COALESCE(Posizione, 'N'), COALESCE(Ordinamento, 'N'), COALESCE(Descrizione, 'N'), COALESCE(Immagine, 'N'), COALESCE(Link, 'N'), COALESCE(MD5(Html), 'N'), COALESCE(Target, 'N'), COALESCE(Coupon, 'N')) ORDER BY ID SEPARATOR ';')) FROM bannerv2),
  (SELECT COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(',', ROUTINE_NAME, ROUTINE_TYPE, DEFINER, SQL_MODE, MD5(ROUTINE_DEFINITION), LAST_ALTERED) ORDER BY ROUTINE_NAME SEPARATOR ';')), '-') FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewBannerSito', 'ModBannerSito', 'BannerSitoClick', 'NewbannerV2', 'ModbannerV2', 'DelbannerV2')),
  (SELECT COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(',', NomeStore, NomeParametro, Tipo, Lunghezza, Direzione) ORDER BY NomeStore, id SEPARATOR ';')), '-') FROM sysparametristored WHERE NomeStore IN ('NewBannerSito', 'ModBannerSito', 'BannerSitoClick', 'NewbannerV2', 'ModbannerV2', 'DelbannerV2'))
) AS ksval;
"@
function Get-State { return (Get-Value (Invoke-Sql $stateSql) 'ksval') }
function Get-Old { return (Get-Value (Invoke-Sql "SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', ROUTINE_NAME, DEFINER, SQL_MODE, MD5(ROUTINE_DEFINITION), LAST_ALTERED) ORDER BY ROUTINE_NAME SEPARATOR ';')) AS ksval FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewbannerV2', 'ModbannerV2', 'DelbannerV2');") 'ksval') }
function Get-Create { return (Invoke-Sql 'SHOW CREATE TABLE bannerv2;') }
function Get-AutoInc { $m = [regex]::Match((Get-Create), 'AUTO_INCREMENT=(\d+)'); if ($m.Success) { return [int64]$m.Groups[1].Value } else { return [int64]0 } }
function Get-Clicks { return (Get-Value (Invoke-Sql "SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click') = 0, '-', 'presente') AS ksval;") 'ksval') }

# ---- BANNER-UNICO-DB-1B: conversione delle colonne di testo. Con lo schema gia applicato si prova PRIMA dell'istantanea:
# stato misto preparato dal test (Sottotitolo latin1 con un valore accentato, ImmagineMobile gia giusta, TestoPulsante tolta:
# e l'ultima colonna, quindi il forward la ricrea nella stessa posizione), poi forward, routine e verify del documento.
function Get-Col([string]$out, [string]$label) {
    $lines = $out -split "`n"
    for ($i = 0; $i -lt $lines.Count - 1; $i++) {
        $h = $lines[$i].TrimEnd("`r") -split "`t"
        $ix = [Array]::IndexOf($h, $label)
        if ($ix -ge 0) { $v = $lines[$i + 1].TrimEnd("`r") -split "`t"; if ($ix -lt $v.Count) { return $v[$ix] } }
    }
    return ''
}
$utf8col = ' CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL'
$collSql = "SELECT GROUP_CONCAT(CONCAT(COLUMN_NAME, ':', COALESCE(COLLATION_NAME, '-')) ORDER BY ORDINAL_POSITION SEPARATOR ',') AS ksval FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME IN ('ImmagineMobile', 'Sottotitolo', 'TestoPulsante');"
$collOk = 'ImmagineMobile:utf8mb4_0900_ai_ci,Sottotitolo:utf8mb4_0900_ai_ci,TestoPulsante:utf8mb4_0900_ai_ci'
$orderSql = "SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') AS ksval FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2';"
function Get-Coll { return (Get-Value (Invoke-Sql $collSql) 'ksval') }
if ((Get-State).StartsWith('6|3|3|')) {
    $ai0 = Get-AutoInc
    $inUse = Get-Value (Invoke-Sql 'SELECT COUNT(*) AS ksval FROM bannerv2 WHERE ImmagineMobile IS NOT NULL OR Sottotitolo IS NOT NULL OR TestoPulsante IS NOT NULL;') 'ksval'
    if ($ai0 -le 0 -or $inUse -ne '0') {
        Write-Host '  ...  conversione non provata: sul LAB le colonne di testo nuove sono in uso'
    } else {
        $order0 = Get-Value (Invoke-Sql $orderSql) 'ksval'
        try {
            [void](Invoke-Sql "ALTER TABLE bannerv2 MODIFY COLUMN Sottotitolo varchar(300) CHARACTER SET latin1 COLLATE latin1_swedish_ci NULL COMMENT 'ksprova'; SELECT 'ok' AS ksval;" -Write)
            $mid = Get-State
            $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
            Check ($mid -eq (Get-State) -and -not $o.Contains('BANNER_UNICO_DB_FORWARD_OK')) 'LC01 colonna da convertire con un commento: STOP senza scritture'
            $o = Invoke-Sql ("ALTER TABLE bannerv2 MODIFY COLUMN Sottotitolo varchar(300) CHARACTER SET latin1 COLLATE latin1_swedish_ci NULL;`nINSERT INTO bannerv2 (AziendeId, Posizione, Ordinamento, Descrizione, Immagine, Link, Html, Target, Sottotitolo) VALUES (1, 4, 7, 'ks prova conversione', 'ks_prova.jpg', '', '', '', CONVERT(0xC3A8E282AC USING utf8mb4));`nSELECT HEX(Sottotitolo) AS ksval FROM bannerv2 WHERE Descrizione = 'ks prova conversione';") -Write
            $latin = Get-Value $o 'ksval'
            $mid = Get-State
            $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
            Check ($latin -eq 'E880' -and $o.Contains('BANNER_UNICO_DB_PREFLIGHT_OK') -and [int](Get-Col $o 'ColonneDiTestoDaConvertire') -ge 1 -and (Get-Col $o 'CollationDescrizione') -ne '' -and (Get-Value $o 'RigheConTestiNuovi') -eq '1') 'LC02 preflight: OK, dice che c e una colonna da convertire e una riga con un testo nuovo'
            $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
            Check (-not $o.Contains('BANNER_UNICO_DB_VERIFY_OK')) 'LC03 verify rifiuta una colonna di testo in latin1'
            $o = Invoke-Sql (Lab-Script 'routine' $labDb 'ks_claude_lab') -Write -Force
            Check ($mid -eq (Get-State) -and -not $o.Contains('BANNER_UNICO_DB_ROUTINE_OK')) 'LC04 routine prima della conversione in --force: STOP senza scritture'
            [void](Invoke-Sql ("ALTER TABLE bannerv2 MODIFY COLUMN ImmagineMobile varchar(300)" + $utf8col + ", DROP COLUMN TestoPulsante; SELECT 'ok' AS ksval;") -Write)
            $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
            Check ($o.Contains('BANNER_UNICO_DB_FORWARD_OK') -and $o.Contains('ImmagineMobile: set di caratteri gia giusto') -and (Get-Coll) -eq $collOk) 'LC05 forward sullo stato misto: colonna mancante creata, latin1 convertita, quella giusta non toccata'
            $hex = Get-Value (Invoke-Sql "SELECT CONCAT((SELECT HEX(Sottotitolo) FROM bannerv2 WHERE Descrizione = 'ks prova conversione'), ',', (SELECT HEX(Sottotitolo) FROM vbannersito WHERE Descrizione = 'ks prova conversione'), ',', (SELECT COLLATION_NAME FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito' AND COLUMN_NAME = 'Sottotitolo')) AS ksval;") 'ksval'
            Check ($hex -eq 'C3A8E282AC,C3A8E282AC,utf8mb4_0900_ai_ci' -and $order0 -eq (Get-Value (Invoke-Sql $orderSql) 'ksval')) 'LC06 valore accentato conservato (tabella e vista), ordine delle colonne invariato'
            $afterC = Get-State
            $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
            Check ($o.Contains('BANNER_UNICO_DB_FORWARD_OK') -and [regex]::Matches($o, ': set di caratteri gia giusto').Count -eq 3 -and $o.Contains('TestoPulsante: gia presente') -and $afterC -eq (Get-State)) 'LC07 forward ripetuto: nessuna conversione, nessun cambio'
            $o = Invoke-Sql (Lab-Script 'routine' $labDb 'ks_claude_lab') -Write
            Check ($o.Contains('BANNER_UNICO_DB_ROUTINE_OK')) 'LC08 routine OK dopo la conversione (parametri di testo utf8mb4)'
        } finally {
            [void](Invoke-Sql "SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click') = 1, 'DELETE FROM bannerv2_click WHERE BannerId >= $ai0', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`nDELETE FROM bannerv2 WHERE ID >= $ai0;`nALTER TABLE bannerv2 AUTO_INCREMENT = $ai0;`nSELECT 'ok' AS ksval;" -Write)
            if ((Get-Coll) -ne $collOk -or -not (Get-State).StartsWith('6|3|3|')) {
                Write-Host '  ...  ripristino di emergenza dello schema (forward e routine)'
                [void](Invoke-Sql ("SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo') = 1, 'ALTER TABLE bannerv2 MODIFY COLUMN Sottotitolo varchar(300)" + $utf8col + "', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`nSELECT 'ok' AS ksval;") -Write)
                [void](Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force)
                [void](Invoke-Sql (Lab-Script 'routine' $labDb 'ks_claude_lab') -Write -Force)
            }
        }
    }
}

$pristine = Get-State
$pristineCreate = Get-Create
$pristineOld = Get-Old
$ai = Get-AutoInc
$applied = $pristine.StartsWith('6|3|3|')
if (-not $applied -and -not $pristine.StartsWith('0|0|0|')) { Write-Host ('BANNER_UNICO_DB STOP: LAB in uno stato parziale (' + $pristine.Substring(0, 5) + ')'); exit 1 }
if ($ai -le 0) { Write-Host 'BANNER_UNICO_DB STOP: AUTO_INCREMENT di bannerv2 non letto'; exit 1 }
$clicksBefore = ''
if ($applied) { $clicksBefore = Get-Value (Invoke-Sql "SELECT CONCAT(COUNT(*), ',', COALESCE(SUM(Click), 0)) AS ksval FROM bannerv2_click;") 'ksval' }
Write-Host ('  ...  LAB di partenza: ' + $(if ($applied) { 'schema gia applicato (ciclo forward/rollback saltato)' } else { 'senza lo schema nuovo' }))

$behaviour = @"
SET @t = CURDATE();
CALL NewBannerSito(1, 4, 7, 'ks prova attivo', 'ks_prova.jpg', '', '_self', NULL, NULL, NULL, NULL, '  ', 'Scopri', @id1);
CALL NewBannerSito(1, 4, 7, 'ks prova spento', 'ks_prova.jpg', '', '', 0, @t + INTERVAL 5 DAY, @t + INTERVAL 1 DAY, NULL, NULL, NULL, @id2);
CALL NewBannerSito(1, 6, 7, 'ks prova scaduto', NULL, '', '', 1, NULL, @t - INTERVAL 1 DAY, NULL, NULL, NULL, @id3);
CALL NewBannerSito(1, 6, 7, 'ks prova invertito', NULL, '', '', 1, @t + INTERVAL 5 DAY, @t + INTERVAL 2 DAY, NULL, NULL, NULL, @id4);
CALL NewBannerSito(1, 3, 7, 'ks prova programmato', 'ks_prova.jpg', '', '', 1, @t + INTERVAL 1 DAY, NULL, NULL, NULL, NULL, @id5);
CALL NewBannerSito(2, 3, 7, 'ks prova oggi', 'ks_prova.jpg', '', '', 1, @t, @t, NULL, NULL, NULL, @id6);
SELECT CONCAT_WS(',', (SELECT CONCAT(Stato, Visibile) FROM vbannersito WHERE ID = @id1), (SELECT CONCAT(Stato, Visibile) FROM vbannersito WHERE ID = @id2), (SELECT CONCAT(Stato, Visibile) FROM vbannersito WHERE ID = @id3), (SELECT CONCAT(Stato, Visibile) FROM vbannersito WHERE ID = @id4), (SELECT CONCAT(Stato, Visibile) FROM vbannersito WHERE ID = @id5), (SELECT CONCAT(Stato, Visibile) FROM vbannersito WHERE ID = @id6)) AS b_stati;
SELECT IF(@id1 = (SELECT ID FROM bannerv2 WHERE Descrizione = 'ks prova attivo') AND @id1 >= $ai AND @id6 = @id1 + 5 AND @id1 <> (SELECT COALESCE(MAX(id), 0) FROM banner), 'ok', 'no') AS b_id;
SELECT (SELECT IF(Sottotitolo IS NULL AND TestoPulsante = 'Scopri' AND Abilitato = 1 AND Html IS NULL AND COALESCE(Coupon, 0) = 0 AND ImmagineMobile IS NULL AND Posizione = 4 AND AziendeId = 1, 'ok', 'no') FROM bannerv2 WHERE ID = @id1) AS b_campi;
CALL BannerSitoClick(@id1, 1);
CALL BannerSitoClick(@id1, 1);
CALL BannerSitoClick(@id1, 2);
CALL BannerSitoClick(@id1, 0);
CALL BannerSitoClick(@id3, 1);
CALL BannerSitoClick(@id5, 1);
CALL BannerSitoClick(@id6, 2);
SELECT CONCAT_WS(',', (SELECT Click FROM bannerv2_click WHERE BannerId = @id1 AND Giorno = @t), (SELECT Click FROM bannerv2_click WHERE BannerId = @id6 AND Giorno = @t), (SELECT COUNT(*) FROM bannerv2_click WHERE BannerId >= $ai)) AS b_click;
INSERT INTO bannerv2_click (BannerId, Giorno, Click) VALUES (@id1, @t - INTERVAL 6 DAY, 10), (@id1, @t - INTERVAL 7 DAY, 100), (@id1, @t - INTERVAL 29 DAY, 1000), (@id1, @t - INTERVAL 30 DAY, 10000), (@id1, @t + INTERVAL 1 DAY, 100000);
SELECT CONCAT((SELECT CONCAT_WS(',', Click7, Click30, ClickTotale) FROM vbannersitoclick WHERE BannerId = @id1), '|', (SELECT CONCAT_WS(',', Click7, Click30, ClickTotale) FROM vbannersitoclick WHERE BannerId = @id5)) AS b_finestre;
CALL ModBannerSito(1, 6, 3, 'ks prova modificato', NULL, 'x', '_blank', 1, NULL, NULL, NULL, 'sotto', '', @id1, @r1);
SET @rc1 = ROW_COUNT();
SELECT CONCAT_WS(',', @rc1, IF(@r1 = @id1, 'id', 'no'), (SELECT CONCAT_WS('/', AziendeId, Posizione, Ordinamento, Descrizione, COALESCE(Immagine, 'N'), Link, Target, Sottotitolo, COALESCE(TestoPulsante, 'N')) FROM bannerv2 WHERE ID = @id1), (SELECT COUNT(*) FROM bannerv2_click WHERE BannerId = @id1)) AS b_mod;
CALL ModBannerSito(2, 6, 3, 'ks prova spostato', NULL, 'x', '_blank', 1, NULL, NULL, NULL, 'sotto', '', @id1, @r2);
SET @rc2 = ROW_COUNT();
SELECT CONCAT_WS(',', @rc2, (SELECT AziendeId FROM bannerv2 WHERE ID = @id1), (SELECT COUNT(*) FROM bannerv2_click WHERE BannerId = @id1), (SELECT COUNT(*) FROM bannerv2_click WHERE BannerId = @id6)) AS b_sposta;
CALL ModBannerSito(1, 6, 3, 'ks prova nessuno', NULL, 'x', '_blank', 1, NULL, NULL, NULL, NULL, NULL, 999999999, @r3);
SET @rc3 = ROW_COUNT();
SELECT @rc3 AS b_assente;
INSERT INTO bannerv2 (AziendeId, Posizione, Ordinamento, Descrizione, Immagine, Link, Html, Target) VALUES (1, 3, 99, 'ks prova vecchio', 'ks_prova.jpg', '', '', '');
SET @id7 = LAST_INSERT_ID();
CALL NewbannerV2(1, 3, 98, 'ks prova vecchia routine', 'ks_prova.jpg', '', '', '', @old);
SELECT CONCAT_WS(',', (SELECT CONCAT(Stato, Visibile) FROM vbannersito WHERE ID = @id7), (SELECT CONCAT(Stato, Visibile) FROM vbannersito WHERE Descrizione = 'ks prova vecchia routine')) AS b_vecchio;
CALL NewBannerSito(1, 4, 8, 'ks prova unicode', 'ks_prova.jpg', '', '', 1, NULL, NULL, CONVERT(0x6BC3A82E6A7067 USING utf8mb4), CONVERT(0xC3A820E28692 USING utf8mb4), CONVERT(0xF09F9B92 USING utf8mb4), @id8);
SELECT CONCAT_WS(',', (SELECT CONCAT_WS('/', HEX(ImmagineMobile), HEX(Sottotitolo), HEX(TestoPulsante)) FROM bannerv2 WHERE ID = @id8), (SELECT CONCAT_WS('/', HEX(ImmagineMobile), HEX(Sottotitolo), HEX(TestoPulsante)) FROM vbannersito WHERE ID = @id8)) AS b_unicode;
CALL ModBannerSito(1, 4, 8, 'ks prova unicode', 'ks_prova.jpg', '', '', 1, NULL, NULL, CONVERT(0xE29C93 USING utf8mb4), CONVERT(0xF09F9B92E28692 USING utf8mb4), CONVERT(0xC3A9 USING utf8mb4), @id8, @r8);
SELECT (SELECT CONCAT_WS('/', HEX(ImmagineMobile), HEX(Sottotitolo), HEX(TestoPulsante)) FROM vbannersito WHERE ID = @id8) AS b_unicode_mod;
"@
$cleanup = "SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click') = 1, 'DELETE FROM bannerv2_click WHERE BannerId >= $ai', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`nDELETE FROM bannerv2 WHERE ID >= $ai;`nALTER TABLE bannerv2 AUTO_INCREMENT = $ai;`nSELECT 'ok' AS ksval;"

try {
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
    Check ($o.Contains('BANNER_UNICO_DB_PREFLIGHT_OK') -and $o.Contains('mode=READ-ONLY')) 'L01 preflight OK sul LAB, in sola lettura'
    Check ($pristine -eq (Get-State)) 'L02 preflight non scrive'

    foreach ($k in @('forward', 'routine', 'rollback')) {
        $o = Invoke-Sql ($confSql + (Lab-Script $k 'taikun' 'ks_claude_lab')) -Write -Force
        Check ($pristine -eq (Get-State) -and -not $o.Contains('BANNER_UNICO_DB_')) ('L03 ' + $k + ' con database sbagliato in --force: nessuna scrittura, nessun esito OK')
        $o = Invoke-Sql ($confSql + (Lab-Script $k $labDb 'ks_taikun')) -Write -Force
        Check ($pristine -eq (Get-State) -and -not $o.Contains('BANNER_UNICO_DB_')) ('L04 ' + $k + ' con account sbagliato in --force: nessuna scrittura, nessun esito OK')
    }
    $o = Invoke-Sql (Lab-Script 'rollback' $labDb 'ks_claude_lab') -Write -Force
    Check ($pristine -eq (Get-State) -and -not $o.Contains('BANNER_UNICO_DB_ROLLBACK_OK')) 'L05 rollback senza conferma in --force: nessuna scrittura'

    if (-not $applied) {
        $o = Invoke-Sql (Lab-Script 'routine' $labDb 'ks_claude_lab') -Write -Force
        Check ($pristine -eq (Get-State) -and -not $o.Contains('BANNER_UNICO_DB_ROUTINE_OK')) 'L06 routine prima del forward in --force: STOP senza scritture'
        $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
        Check ($o.Contains('BANNER_UNICO_DB_FORWARD_OK')) 'L07 forward OK'
        $afterF = Get-State
        $pd = $pristine.Split('|'); $ad = $afterF.Split('|')
        Check ($afterF.StartsWith('6|0|3|') -and $pd[4] -eq $ad[4] -and (Get-Coll) -eq $collOk) 'L08 sei colonne (le tre di testo in utf8mb4), tabella e viste; dati di bannerv2 identici'
        $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
        Check ($o.Contains('BANNER_UNICO_DB_FORWARD_OK') -and $afterF -eq (Get-State)) 'L09 forward ripetuto: nessun cambio'
        $o = Invoke-Sql (Lab-Script 'routine' $labDb 'ks_claude_lab') -Write
        Check ($o.Contains('BANNER_UNICO_DB_ROUTINE_OK')) 'L10 routine OK (firma, registro e sql_mode come da contratto)'
    }
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check ($o.Contains('BANNER_UNICO_DB_VERIFY_OK') -and $o.Contains('mode=READ-ONLY')) 'L11 verify OK, in sola lettura'
    Check ($pristineOld -eq (Get-Old)) 'L12 routine vecchie invariate (testo, proprietario, sql_mode, data di modifica)'
    $reg = Get-Value (Invoke-Sql "SELECT GROUP_CONCAT(CONCAT_WS(' ', Direzione, NomeParametro, Tipo, CAST(Lunghezza AS SIGNED)) ORDER BY id SEPARATOR ',') AS ksval FROM sysparametristored WHERE NomeStore = 'ModBannerSito';") 'ksval'
    Check ($reg -eq 'IN parAziendeId double -1,IN parPosizione double -1,IN parOrdinamento double -1,IN parDescrizione varchar 300,IN parImmagine varchar 300,IN parLink varchar 300,IN parTarget varchar 300,IN parAbilitato double -1,IN parDataInizio date -1,IN parDataFine date -1,IN parImmagineMobile varchar 300,IN parSottotitolo varchar 300,IN parTestoPulsante varchar 60,IN parId double -1,OUT parRetVal int -1') 'L13 registro di ModBannerSito: quindici righe nell ordine del contratto'
    $regN = Get-Value (Invoke-Sql "SELECT CONCAT(COUNT(*), ',', SUM(NomeParametro = 'parId'), ',', (SELECT NomeParametro FROM sysparametristored WHERE NomeStore = 'NewBannerSito' ORDER BY id DESC LIMIT 1)) AS ksval FROM sysparametristored WHERE NomeStore = 'NewBannerSito';") 'ksval'
    Check ($regN -eq '14,0,parRetVal') 'L14 registro di NewBannerSito: quattordici righe, senza parId, OUT per ultimo'

    $o = Invoke-Sql $behaviour -Write
    Check ((Get-Value $o 'b_stati') -eq 'attivo1,disabilitato0,scaduto0,scaduto0,programmato0,attivo1') 'L15 stati: spento, scaduto, intervallo invertito, programmato, oggi'
    Check ((Get-Value $o 'b_id') -eq 'ok') 'L16 NewBannerSito restituisce l id inserito in bannerv2'
    Check ((Get-Value $o 'b_campi') -eq 'ok') 'L17 testo vuoto = NULL, Abilitato NULL = 1, Html e Coupon non toccati'
    Check ((Get-Value $o 'b_click') -eq '2,1,2') 'L18 click: solo banner visibile della propria azienda, azienda 0 rifiutata'
    Check ((Get-Value $o 'b_finestre') -eq '12,1112,111112|0,0,0') 'L19 finestre: 7 e 30 giorni compreso oggi, domani escluso, zero senza click'
    Check ((Get-Value $o 'b_mod') -eq '1,id,1/6/3/ks prova modificato/N/x/_blank/sotto/N,6') 'L20 ModBannerSito: una riga toccata, valori scritti, click conservati'
    Check ((Get-Value $o 'b_sposta') -eq '1,2,0,1') 'L21 cambio di azienda: click del banner azzerati, quelli degli altri no'
    Check ((Get-Value $o 'b_assente') -eq '0') 'L22 ModBannerSito su un id assente: zero righe'
    Check ((Get-Value $o 'b_vecchio') -eq 'attivo1,attivo1') 'L23 righe scritte alla vecchia maniera (INSERT e NewbannerV2): attive'
    Check ((Get-Value $o 'b_unicode') -eq '6BC3A82E6A7067/C3A820E28692/F09F9B92,6BC3A82E6A7067/C3A820E28692/F09F9B92' -and (Get-Value $o 'b_unicode_mod') -eq 'E29C93/F09F9B92E28692/C3A9') 'L23b accenti, freccia (U+2192), spunta ed emoji (U+1F6D2): salvati e riletti byte per byte, da tabella e vista, con New e Mod'
    $o = Invoke-Sql "CALL NewBannerSito(1, 4, 1, 'ks prova lungo', 'ks_prova.jpg', '', '', 1, NULL, NULL, NULL, NULL, REPEAT('x', 70), @idx);`nSELECT 'eseguito' AS ksval;" -Write -Force
    $lungo = Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM bannerv2 WHERE Descrizione = 'ks prova lungo';") 'ksval'
    Check ($o.Contains('ERROR 1406') -and $lungo -eq '0') 'L24 testo del pulsante oltre 60 caratteri: errore, niente troncamento'
    [void](Invoke-Sql $cleanup -Write)
    Check ((Get-AutoInc) -eq $ai) 'L25 righe di prova tolte, AUTO_INCREMENT come all inizio'

    if (-not $applied) {
        $o = Invoke-Sql ($confSql + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write
        Check ($o.Contains('BANNER_UNICO_DB_ROLLBACK_OK') -and $pristine -eq (Get-State) -and $pristineCreate -eq (Get-Create)) 'L26 rollback con conferma: LAB come all inizio'
        # colonna omonima ma diversa (altro database): STOP senza scritture
        [void](Invoke-Sql "ALTER TABLE bannerv2 ADD COLUMN Abilitato int NULL DEFAULT 0; SELECT 'ok' AS ksval;" -Write)
        $mid = Get-State
        $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
        Check ($mid -eq (Get-State) -and -not $o.Contains('BANNER_UNICO_DB_FORWARD_OK')) 'L27 colonna omonima di tipo diverso: STOP senza scritture'
        $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
        Check ($o.Contains('STOP: non procedere')) 'L28 preflight dice STOP con la colonna diversa'
        $o = Invoke-Sql ($confSql + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write -Force
        Check ($mid -eq (Get-State)) 'L29 rollback non toglie una colonna che non ha creato'
        [void](Invoke-Sql "ALTER TABLE bannerv2 DROP COLUMN Abilitato; SELECT 'ok' AS ksval;" -Write)
    }
} finally {
    [void](Invoke-Sql $cleanup -Write)
    if (-not $applied -and (Get-State) -ne $pristine) {
        Write-Host '  ...  ripristino di emergenza'
        [void](Invoke-Sql ($confSql + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write -Force)
        [void](Invoke-Sql "SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato') = 1, 'ALTER TABLE bannerv2 DROP COLUMN Abilitato', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`nSELECT 'ok' AS ksval;" -Write)
    }
    $endOk = ((Get-State) -eq $pristine -and (Get-Create) -eq $pristineCreate)
    if ($applied) { $endOk = ($endOk -and $clicksBefore -eq (Get-Value (Invoke-Sql "SELECT CONCAT(COUNT(*), ',', COALESCE(SUM(Click), 0)) AS ksval FROM bannerv2_click;") 'ksval')) }
    Check $endOk 'L30 LAB come all inizio (colonne, dati, routine, registro, SHOW CREATE TABLE)'
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('BANNER_UNICO_DB FAIL (LAB): ' + $labFails.Count); exit 1 }
Write-Host 'BANNER_UNICO_DB PASS'
exit 0
