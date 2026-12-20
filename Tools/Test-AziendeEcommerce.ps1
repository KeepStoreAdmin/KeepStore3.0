[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants)

# DB-ECOMMERCE-IMPOSTAZIONI-1A. Tabella aziende_ecommerce (EcommerceAbilitato per azienda).
# (A) script del documento docs/AZIENDE_ECOMMERCE_DB_SCRIPTS.md: parametri, guardia esatta, ogni scrittura in PREPARE con guardia e
#     precondizione, niente DEFINER/USE/chiavi esterne, solo ASCII; forward che non accetta una tabella diversa; dati solo 0/1 e azienda unica;
#     rollback con conferma e con il numero delle righe; mutanti.
# (B) LAB MySQL 8.4 (parametri sostituiti con LAB e ks_claude_lab): preflight non scrive; parametri sbagliati in --force = nessuna scrittura;
#     forward -> verify; forward ripetuto senza cambi; dati 1 poi 0 sulla stessa riga; dati non validi = nessuna scrittura; rollback senza
#     conferma o senza il numero delle righe = STOP; tabella diversa = STOP; schema e aziende identici all'inizio e alla fine.
# Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = Join-Path $root 'docs\AZIENDE_ECOMMERCE_DB_SCRIPTS.md'
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'AZIENDE_ECOMMERCE FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$names = @('preflight', 'forward', 'verify', 'dati', 'rollback')
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261220_DB_ECOMMERCE_IMPOSTAZIONI_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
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
        T ($s.Contains($guard) -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI')) ('D03 guardia ' + $k)
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        T (-not ($code -match '(?i)DEFINER|\bUSE\s|PROCEDURE|FOREIGN|REFERENCES\s|TRIGGER')) ('D04 niente DEFINER, USE, procedure, chiavi esterne ' + $k)
        T (-not ($s -match '[^\x00-\x7F]')) ('D05 solo ASCII ' + $k)
        foreach ($line in ($code -split "`n")) {
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE)\s') { $fails.Add('D06 scrittura fuori da PREPARE ' + $k) }
            if ($line -match "(?i)'(CREATE TABLE|DROP TABLE|INSERT INTO)" -and -not $line.StartsWith('SET @ks_s = IF(' + $guard + ' AND @ks_pre = 1')) { $fails.Add('D07 scrittura senza guardia e precondizione ' + $k) }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not ($code -match "(?i)'(CREATE|DROP|INSERT|DELETE|RENAME|UPDATE|ALTER) ")) ('D10 sola lettura ' + $k) }
    }
    $f = Get-Script $d 'forward'
    if ($null -ne $f) {
        $lwt = $f.IndexOf('SET SESSION lock_wait_timeout = 10;'); $cr = $f.IndexOf("'CREATE TABLE aziende_ecommerce")
        T ($lwt -ge 0 -and $cr -gt $lwt) 'F01 lock_wait_timeout prima del CREATE'
        T ($f.Contains('SET @ks_pre = IF(@ks_privf = 2 AND (@ks_tab = 0 OR @ks_giusto = 1), 1, 0);')) 'F02 tabella diversa = STOP'
        T ($f -match '(?s)@ks_privf = \(.*USER_PRIVILEGES.*SCHEMA_PRIVILEGES') 'F03 controllo dei privilegi'
        T ($f -match "IF\(@ks_giusto = 1, 'ECOMMERCE_IMPOSTAZIONI_FORWARD_OK'") 'F04 esito da una verifica'
        T ($f.Contains("UNIQUE KEY UX_aziende_ecommerce_AziendeId (AziendeId)") -and $f.Contains('EcommerceAbilitato TINYINT(1) NOT NULL DEFAULT 0')) 'F05 indice unico e predefinito 0'
    }
    $x = Get-Script $d 'dati'
    if ($null -ne $x) {
        T ($x.Contains('SET @ks_pre = IF(@ks_giusto = 1 AND @ks_privd = 3 AND @ks_idok = 1 AND @ks_naz = 1 AND @ks_valok = 1, 1, 0);')) 'X01 dati: struttura, privilegi, azienda unica, valore 0/1'
        T ($x.Contains("IN ('0', '1')") -and $x.Contains('ON DUPLICATE KEY UPDATE')) 'X02 dati: solo 0 o 1, una riga per azienda'
    }
    $r = Get-Script $d 'rollback'
    if ($null -ne $r) {
        T ($r.Contains('COALESCE(@KeepStoreConfirmEcommerceRollback, 0) = 1 AND @ks_privr = 2 AND (@ks_tab = 0 OR (@ks_giusto = 1 AND (@ks_righe = 0 OR CAST(COALESCE(@KeepStoreConfirmEcommerceRighe, -1) AS CHAR) = CAST(@ks_righe AS CHAR))))')) 'R01 conferma, numero delle righe, struttura'
        T ($r.Contains('SET @KeepStoreConfirmEcommerceRollback = NULL;') -and $r.Contains('SET @KeepStoreConfirmEcommerceRighe = NULL;')) 'R02 conferme azzerate alla fine'
    }
    if (-not $Quiet) { foreach ($e in $fails) { Write-Host ('  FAIL ' + $e) } }
    return ,$fails
}
$staticFails = Test-Static $doc
if ($staticFails.Count -eq 0) { Write-Host '  ok   script del documento (regole statiche)' }
if (-not $SkipMutants -and $staticFails.Count -eq 0) {
    $fw = Get-Script $doc 'forward'
    $create = [regex]::Match($fw, "SET @ks_s = IF\(" + [regex]::Escape($guard) + " AND @ks_pre = 1 AND @ks_tab = 0, 'CREATE TABLE[^\n]*").Value
    $mutants = @(
        @{ Id = 'M01 CREATE senza guardia'; Old = $create; New = $create.Replace($guard + ' AND @ks_pre = 1 AND @ks_tab = 0', '@ks_tab = 0') },
        @{ Id = 'M02 rollback senza il numero delle righe'; Old = '(@ks_righe = 0 OR CAST(COALESCE(@KeepStoreConfirmEcommerceRighe, -1) AS CHAR) = CAST(@ks_righe AS CHAR))'; New = '1 = 1' },
        @{ Id = 'M03 dati senza controllo 0/1'; Old = ' AND @ks_valok = 1, 1, 0);'; New = ', 1, 0);' },
        @{ Id = 'M04 dati senza azienda unica'; Old = ' AND @ks_naz = 1 AND'; New = ' AND' },
        @{ Id = 'M05 forward che accetta una tabella diversa'; Old = 'SET @ks_pre = IF(@ks_privf = 2 AND (@ks_tab = 0 OR @ks_giusto = 1), 1, 0);'; New = 'SET @ks_pre = IF(@ks_privf = 2, 1, 0);' },
        @{ Id = 'M06 predefinito 1'; Old = 'EcommerceAbilitato TINYINT(1) NOT NULL DEFAULT 0'; New = 'EcommerceAbilitato TINYINT(1) NOT NULL DEFAULT 1' }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        if ([string]::IsNullOrEmpty($mu.Old) -or -not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        if ((Test-Static ($doc.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('AZIENDE_ECOMMERCE FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
}
if ($staticFails.Count -gt 0) { Write-Host 'AZIENDE_ECOMMERCE FAIL (statico): LAB non eseguito'; exit 1 }
if ($SkipLab) { Write-Host 'AZIENDE_ECOMMERCE PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-ecom-' + [Guid]::NewGuid().ToString('N'))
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
function Lab-Script([string]$k, [string]$db, [string]$acct, [string]$azienda = '1', [string]$valore = '1') {
    $s = Get-Script $doc $k
    $s = [regex]::Replace($s, "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $db + "';")
    $s = [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = '" + $acct + "';")
    $s = [regex]::Replace($s, "(?m)^SET @ks_azienda_id = 1;$", "SET @ks_azienda_id = " + $azienda + ";")
    return [regex]::Replace($s, "(?m)^SET @ks_ecommerce_abilitato = 1;$", "SET @ks_ecommerce_abilitato = " + $valore + ";")
}
$labDb = 'keepstore_regorder_lab_20261025'
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'AZIENDE_ECOMMERCE STOP: LAB non riconosciuto o non 8.4'; exit 1 }

# impronta dello schema intero (tabelle, colonne, indici, vincoli) e dei dati di aziende
$schemaSql = @"
SET SESSION group_concat_max_len = 100000000;
SELECT CONCAT_WS('|',
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, TABLE_TYPE, ENGINE, TABLE_COLLATION) ORDER BY TABLE_NAME SEPARATOR ';')) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE()),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, COLUMN_NAME, ORDINAL_POSITION, COLUMN_TYPE, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, '-'), EXTRA) ORDER BY TABLE_NAME, ORDINAL_POSITION SEPARATOR ';')) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE()),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';')) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE()),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, CONSTRAINT_NAME, CONSTRAINT_TYPE) ORDER BY TABLE_NAME, CONSTRAINT_NAME SEPARATOR ';')) FROM information_schema.TABLE_CONSTRAINTS WHERE TABLE_SCHEMA = DATABASE())
) AS ksval;
CHECKSUM TABLE aziende;
"@
function Get-Schema { $o = Invoke-Sql $schemaSql; return ((Get-Value $o 'ksval') + '|' + ([regex]::Match($o, 'aziende\s+(\d+)').Groups[1].Value)) }
function Get-Tab { return (Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce';") 'ksval') }
function Get-Rows { return (Get-Value (Invoke-Sql "SELECT COALESCE(GROUP_CONCAT(CONCAT(id, ':', AziendeId, ':', EcommerceAbilitato) ORDER BY id SEPARATOR ' '), '-') AS ksval FROM aziende_ecommerce;") 'ksval') }

$pristine = Get-Schema
Check ((Get-Tab) -eq '0') 'L00 LAB di partenza: aziende_ecommerce assente'
if ((Get-Tab) -ne '0') { Write-Host 'AZIENDE_ECOMMERCE STOP: LAB non nello stato di partenza'; exit 1 }
$confirm = "SET @KeepStoreConfirmEcommerceRollback = 1;`nSET @KeepStoreConfirmEcommerceRighe = 1;`n"
try {
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
    Check ($o.Contains('ECOMMERCE_IMPOSTAZIONI_PREFLIGHT_OK') -and $pristine -eq (Get-Schema)) 'L01 preflight OK e non scrive'

    foreach ($p in @(@('taikun', 'ks_claude_lab', 'database'), @($labDb, 'ks_taikun', 'account'))) {
        [void](Invoke-Sql (Lab-Script 'forward' $p[0] $p[1]) -Write -Force)
        Check ($pristine -eq (Get-Schema)) ('L02 forward con ' + $p[2] + ' sbagliato in --force: nessuna scrittura')
    }

    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    Check ($o.Contains('ECOMMERCE_IMPOSTAZIONI_FORWARD_OK')) 'L03 forward OK'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check ($o.Contains('ECOMMERCE_IMPOSTAZIONI_VERIFY_OK') -and (Get-Rows) -eq '-') 'L04 verify OK, tabella vuota'
    $create = Invoke-Sql "SHOW CREATE TABLE aziende_ecommerce;"
    Check ($create.Contains('UNIQUE KEY `UX_aziende_ecommerce_AziendeId` (`AziendeId`)') -and $create.Contains("``EcommerceAbilitato`` tinyint(1) NOT NULL DEFAULT '0'") -and -not $create.Contains('FOREIGN KEY')) 'L05 struttura: indice unico, predefinito 0, nessuna chiave esterna'
    $after = Get-Schema
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    Check ($o.Contains('ECOMMERCE_IMPOSTAZIONI_FORWARD_OK') -and $after -eq (Get-Schema)) 'L06 forward ripetuto: nessun cambio'

    foreach ($p in @(@('taikun', 'ks_claude_lab', 'database'), @($labDb, 'ks_taikun', 'account'))) {
        [void](Invoke-Sql (Lab-Script 'dati' $p[0] $p[1]) -Write -Force)
        [void](Invoke-Sql ($confirm + (Lab-Script 'rollback' $p[0] $p[1])) -Write -Force)
        Check ((Get-Tab) -eq '1' -and (Get-Rows) -eq '-') ('L07 dati e rollback con ' + $p[2] + ' sbagliato in --force: nessuna scrittura')
    }

    $o = Invoke-Sql (Lab-Script 'dati' $labDb 'ks_claude_lab' '1' '1') -Write
    $r1 = Get-Rows
    Check ($o.Contains('ECOMMERCE_IMPOSTAZIONI_DATI_OK') -and $r1 -match '^\d+:1:1$') ('L08 dati azienda 1 = 1: una riga (' + $r1 + ')')
    $o = Invoke-Sql (Lab-Script 'dati' $labDb 'ks_claude_lab' '1' '0') -Write
    $r2 = Get-Rows
    Check ($o.Contains('ECOMMERCE_IMPOSTAZIONI_DATI_OK') -and $r2 -eq ($r1 -replace ':1$', ':0')) ('L09 dati azienda 1 = 0: stessa riga aggiornata (' + $r2 + ')')
    foreach ($bad in @(@('1', '2', 'valore 2'), @('999999', '1', 'azienda inesistente'), @("'1 OR 1=1'", '1', 'id non numerico'))) {
        $o = Invoke-Sql (Lab-Script 'dati' $labDb 'ks_claude_lab' $bad[0] $bad[1]) -Write -Force
        Check ((Get-Rows) -eq $r2 -and -not $o.Contains('ECOMMERCE_IMPOSTAZIONI_DATI_OK')) ('L10 dati con ' + $bad[2] + ': nessuna scrittura')
    }
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check ($o.Contains('ECOMMERCE_IMPOSTAZIONI_VERIFY_OK')) 'L11 verify OK con una riga'

    $o = Invoke-Sql (Lab-Script 'rollback' $labDb 'ks_claude_lab') -Write -Force
    Check ((Get-Tab) -eq '1' -and -not $o.Contains('ECOMMERCE_IMPOSTAZIONI_ROLLBACK_OK')) 'L12 rollback senza conferma: STOP'
    $o = Invoke-Sql ("SET @KeepStoreConfirmEcommerceRollback = 1;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write -Force
    Check ((Get-Tab) -eq '1' -and $o.Contains('RigheCheSiPerderebbero') -and -not $o.Contains('ECOMMERCE_IMPOSTAZIONI_ROLLBACK_OK')) 'L13 rollback con righe senza il loro numero: STOP'
    $o = Invoke-Sql ("SET @KeepStoreConfirmEcommerceRollback = 1;`nSET @KeepStoreConfirmEcommerceRighe = 2;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write -Force
    Check ((Get-Tab) -eq '1') 'L14 rollback con un numero sbagliato: STOP'
    $o = Invoke-Sql ($confirm + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write
    Check ($o.Contains('ECOMMERCE_IMPOSTAZIONI_ROLLBACK_OK') -and $pristine -eq (Get-Schema)) 'L15 rollback con conferma e numero: schema come all''inizio'

    # una tabella con lo stesso nome e un'altra struttura (per esempio creata a mano): mai toccata
    [void](Invoke-Sql "CREATE TABLE aziende_ecommerce (id INT NOT NULL PRIMARY KEY, AziendeId INT NOT NULL); SELECT 'ok' AS ksval;" -Write)
    $mid = Get-Schema
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
    Check ($mid -eq (Get-Schema) -and -not $o.Contains('ECOMMERCE_IMPOSTAZIONI_FORWARD_OK')) 'L16 tabella diversa: forward STOP senza scritture'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check (-not $o.Contains('ECOMMERCE_IMPOSTAZIONI_VERIFY_OK')) 'L17 tabella diversa: verify non OK'
    $o = Invoke-Sql ("SET @KeepStoreConfirmEcommerceRollback = 1;`nSET @KeepStoreConfirmEcommerceRighe = 0;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write -Force
    Check ($mid -eq (Get-Schema)) 'L18 tabella diversa: rollback non la toglie'
    [void](Invoke-Sql "DROP TABLE aziende_ecommerce; SELECT 'ok' AS ksval;" -Write)
} finally {
    if ((Get-Tab) -ne '0') { Write-Host '  ...  ripristino di emergenza'; [void](Invoke-Sql "DROP TABLE IF EXISTS aziende_ecommerce; SELECT 'ok' AS ksval;" -Write) }
    Check ((Get-Schema) -eq $pristine) 'L19 LAB come all''inizio (schema intero e dati di aziende)'
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('AZIENDE_ECOMMERCE FAIL (LAB): ' + $labFails.Count); exit 1 }
Write-Host 'AZIENDE_ECOMMERCE PASS'
exit 0
