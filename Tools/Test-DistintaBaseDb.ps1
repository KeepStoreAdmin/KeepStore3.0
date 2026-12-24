[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [switch]$NoStatic, [string]$DocPath)

# GESTIONALE-DISTINTA-BASE-DB-1A. Database della distinta base nuova del gestionale: quattro colonne e due indici in fondo ad
# articoli_padcom e articoli_distinta, viste vdistintabaserighe e vdistintabasetestata, routine DistintaBaseSalva, DistintaBaseElimina,
# DistintaBaseRicalcolaCosti, DistintaBasePrezzi; rifiuto in testa a Newarticoli_distinta e DelDistinta per le distinte nuove.
# (A) script del documento docs/DISTINTA_BASE_DB_SCRIPTS.md: parametri, controllo esatto, ogni scrittura in PREPARE col controllo,
#     sessione in sola lettura prima delle routine, nessuna funzione e nessun trigger, corpi vecchi ripristinati dal rollback; mutanti.
# (B) LAB MySQL 8.4 (parametri sostituiti con LAB e ks_claude_lab): parametri sbagliati in --force = nessuna scrittura; forward, routine,
#     verify; salvataggio, costi a cascata, cicli e livelli, rifiuti, routine vecchie, prezzi per metodo, eliminazione; rollback.
#     I dati di prova sono articoli nuovi col codice KSDBA-: a fine prova si tolgono e il LAB torna com'era.
#     Se il LAB ha gia lo schema applicato (banco del gestionale) il rollback finale si salta.
# -DocPath e -NoStatic servono alle mutazioni di comportamento (documento generato con una regola cambiata).
# Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\DISTINTA_BASE_DB_SCRIPTS.md' }
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'DISTINTA_BASE_DB FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$conf = 'COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1'
$rw = "'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');"
$run = "`nPREPARE ks_st FROM @ks_s;`nEXECUTE ks_st;"
$lockOk = 'SET @ks_s = IF(' + $guard + ', ' + $rw
$lockPre = 'SET @ks_s = IF(' + $guard + ' AND @ks_pre = 1, ' + $rw
$lockConf = 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', ' + $rw
$names = @('preflight', 'forward', 'routine', 'verify', 'rollback')
$nuove = 'DistintaBaseRicalcolaCosti|DistintaBaseSalva|DistintaBaseElimina|DistintaBasePrezzi'
$vecchie = 'Newarticoli_distinta|DelDistinta'
$rifiuto = "SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_NUOVA_AGGIORNARE_IL_PROGRAMMA';"
$impronte = @{ 'Newarticoli_distinta' = 'daa37eeb40beb32a4f086d129d6c2ec031635beaa089524f7193a4cd5cbbd0cc'; 'DelDistinta' = '92f2251a2840cd61979e1ac4f29446e8f20d024b825f1ad10e352e62d01517cd' }
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261224_DISTINTA_BASE_DB_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}
function Get-Body([string]$s, [string]$name) {
    $m = [regex]::Match($s, '(?s)\nCREATE PROCEDURE ' + $name + '\([^\n]*\)\n(BEGIN\n.*?\nEND)\$\$')
    if ($m.Success) { return $m.Groups[1].Value } else { return '' }
}
function Get-Sha([string]$t) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash($utf8.GetBytes(($t -replace '\s+', ''))) | ForEach-Object { $_.ToString('x2') }) -join '') } finally { $sha.Dispose() }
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
        T (-not ($code -match '(?i)\b(CREATE|DROP)\s+(FUNCTION|TRIGGER|EVENT)\b')) ('D06 niente funzioni, trigger, eventi ' + $k)
        $inBody = $false
        foreach ($line in ($code -split "`n")) {
            if ($line -eq 'DELIMITER $$') { $inBody = $true; if ($k -ne 'routine' -and $k -ne 'rollback') { $fails.Add('D07 corpo di routine fuori dai blocchi routine e rollback ' + $k) }; continue }
            if ($line -eq 'DELIMITER ;') { $inBody = $false; continue }
            if ($inBody) {
                if ($line -match '--|/\*|#') { $fails.Add('D12 commento nel corpo di una routine ' + $k) }
                continue
            }
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE|CALL)\s') {
                $allowed = (($k -eq 'routine' -or $k -eq 'rollback') -and ($line -cmatch ('^DROP PROCEDURE IF EXISTS (' + $nuove + '|' + $vecchie + ');$')))
                if (-not $allowed) { $fails.Add('D08 scrittura fuori da PREPARE ' + $k) }
            }
            if ($line -match "'(ALTER TABLE|CREATE TABLE|CREATE OR REPLACE VIEW|DROP VIEW|DROP TABLE|DELETE FROM|INSERT INTO|UPDATE) ") {
                $prefix = if ($k -eq 'rollback') { 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', IF(@ks_pre = 1, IF(' } else { 'SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, IF(' }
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
        T ([regex]::Matches($f, "'ALTER TABLE articoli_(padcom|distinta) ADD COLUMN ").Count -eq 4 -and [regex]::Matches($f, "'ALTER TABLE articoli_(padcom|distinta) ADD INDEX idx_ArticoliId ").Count -eq 2) 'F03 quattro colonne e due indici'
        T (-not ($f -match "(?i)ADD UNIQUE|ADD CONSTRAINT|MODIFY COLUMN|CHANGE COLUMN|DROP COLUMN|'CREATE TABLE|'DELETE FROM|'UPDATE |'INSERT INTO")) 'F04 nessun vincolo unico, nessuna colonna esistente toccata, nessun dato cambiato'
        $v1 = $f.IndexOf("'CREATE OR REPLACE VIEW vdistintabaserighe "); $v2 = $f.IndexOf("'CREATE OR REPLACE VIEW vdistintabasetestata ")
        T ($v1 -gt 0 -and $v2 -gt $v1 -and [regex]::Matches($f, "'CREATE OR REPLACE VIEW ").Count -eq 2) 'F05 due viste, prima le righe'
        T ($f.Contains('WHEN c.CostoValorizzazione > 0 THEN c.CostoValorizzazione WHEN a.PrezzoAcquisto > 0 THEN a.PrezzoAcquisto ELSE 0 END')) 'F06 costo del componente: Valore Magazzino, poi prezzo di acquisto, poi zero'
        T ($f.Contains('g.MagazziniId = 1') -and $f.Contains('g.TCid = -1') -and $f.Contains('GREATEST(COALESCE((SELECT SUM(')) 'F07 disponibile: magazzino 1, mai sotto zero'
        T ($f -match "IF\(.*'DISTINTA_BASE_DB_FORWARD_OK'") 'F08 esito da una verifica'
        T ([regex]::Matches($f, "ADD COLUMN \w+ (char\(1\)|varchar\(\d+\)) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL'").Count -eq 3) 'F09 colonne di testo in utf8mb4'
    }
    $r = Get-Script $d 'routine'
    if ($null -ne $r) {
        $firstDrop = $r.IndexOf('DROP PROCEDURE IF EXISTS')
        T ($r.Contains($lockOk + $run) -and $r.IndexOf($lockPre + $run) -ge 0 -and $firstDrop -gt $r.IndexOf($lockPre + $run)) 'R01 sessione bloccata prima delle routine'
        $mode = $r.IndexOf("SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';")
        T ($mode -ge 0 -and $mode -lt $firstDrop -and $r.Contains('SET SESSION sql_mode = @ks_sql_mode_prima;')) 'R02 modo fissato prima delle routine e rimesso dopo'
        T ([regex]::Matches($r, '(?m)^CREATE PROCEDURE (' + $nuove + '|' + $vecchie + ')\(').Count -eq 6 -and [regex]::Matches($r, '(?m)^CREATE PROCEDURE ').Count -eq 6) 'R03 sei routine, nessun altra'
        foreach ($n in @('Newarticoli_distinta', 'DelDistinta')) {
            $b = @((Get-Body $r $n) -split "`n")
            T ($b.Count -gt 4 -and $b[1].StartsWith('  IF EXISTS (SELECT 1 FROM articoli_padcom WHERE articoliid = par') -and $b[1].EndsWith(' AND TipoDistinta IS NOT NULL) THEN') -and $b[2].Trim() -eq $rifiuto -and $b[3] -eq '  END IF;') ('R04 rifiuto in testa a ' + $n)
            $resto = (@($b[0]) + @($b | Select-Object -Skip 4)) -join "`n"
            T ((Get-Sha $resto) -eq $impronte[$n]) ('R05 resto del corpo invariato in ' + $n)
        }
        $salva = Get-Body $r 'DistintaBaseSalva'
        T ($salva.Contains("UPDATE articoli_padcom SET TipoDistinta = vTipo, Tipo = 'C' WHERE articoliid = parArticoliId;") -and $salva.Contains("VALUES (parArticoliId, 'C', vTipo);")) 'R06 distinta nuova sempre con Tipo C'
        T ($salva.Contains('WITH RECURSIVE giu') -and $salva.Contains('WITH RECURSIVE su') -and $salva.Contains('IF vCiclo > 0 THEN') -and $salva.Contains('IF vSopra + 1 + vSotto > 5 THEN')) 'R07 cicli e livelli controllati'
        T ($r.Contains("DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);") -and [regex]::Matches($r, 'GET_LOCK\(vBlocco, 10\)').Count -eq 3) 'R08 blocco col nome del database nelle tre routine che scrivono distinte e costi'
        $ric = Get-Body $r 'DistintaBaseRicalcolaCosti'
        T ($ric.Contains('WHILE vGiro < 6 AND vCambiate > 0 DO') -and $ric.Contains('p.TipoDistinta IS NOT NULL') -and -not ($ric -match 'START TRANSACTION|COMMIT')) 'R09 costi: piu giri, solo distinte nuove, nessuna transazione propria'
        $prz = Get-Body $r 'DistintaBasePrezzi'
        T (-not ($prz -match '(?i)UPDATE\s+articoli\s|Export|INSERT INTO') -and [regex]::Matches($prz, 'UPDATE articoli_listini l JOIN').Count -eq 1 -and $prz.Contains('WHERE n.Selezionato = 1;')) 'R10 prezzi: scrive solo i listini scelti, mai la scheda articolo'
        T ($prz.Contains('LEFT JOIN iva i ON i.id = l.iva') -and $prz.Contains('CAST(i.Valore AS DECIMAL(10,3)) AS IvaValore') -and $prz.Contains('l.PrezzoRC = n.PrezzoIvatoNuovo')) 'R11 IVA dal valore della tabella iva'
        T ($prz.Contains("IF(vMetodo = 'R', CAST(COALESCE(l.sconto1, 0) AS DECIMAL(14,8)), CAST(0 AS DECIMAL(14,8))) AS S1")) 'R12 sconti del prodotto solo col ricarico'
        T (-not ($prz -match 'ROUND\([^;]*?, 2\) AS DECIMAL\(20,8\)')) 'R13 prezzi a otto decimali'
        T ([regex]::Matches($r, 'text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci').Count -eq 2 -and [regex]::Matches($r, 'IN par\w+ char\(1\) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci').Count -eq 2) 'R14 parametri di testo in utf8mb4'
        T ($r -match "IF\(.*@ks_rn = 4 AND @ks_rg = 2, 'DISTINTA_BASE_DB_ROUTINE_OK'") 'R15 esito da una verifica'
    }
    $b = Get-Script $d 'rollback'
    if ($null -ne $b) {
        $firstDrop = $b.IndexOf('DROP PROCEDURE IF EXISTS')
        $lockRb = 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ' AND @ks_pre = 1, ' + $rw
        T ($b.IndexOf($lockRb + $run) -ge 0 -and $firstDrop -gt $b.IndexOf($lockRb + $run) -and -not $b.Contains($lockOk)) 'B01 rollback: sessione scrivibile solo con conferma e precondizioni'
        T ($b.Contains('SET @ks_pre = IF(@ks_pre = 1 AND @ks_d1 = 0 AND @ks_d2 = 0, 1, 0);') -and $b.Contains('FROM articoli_padcom WHERE TipoDistinta IS NOT NULL') -and $b.Contains('WHERE Descrizione IS NOT NULL OR Note IS NOT NULL OR Costo <> 0'', ')) 'B02 rollback: si rifiuta se le colonne nuove hanno dati'
        foreach ($n in @('Newarticoli_distinta', 'DelDistinta')) { T ((Get-Sha (Get-Body $b $n)) -eq $impronte[$n]) ('B03 rollback: corpo di partenza di ' + $n) }
        T ([regex]::Matches($b, "'ALTER TABLE articoli_(padcom|distinta) DROP COLUMN ").Count -eq 4 -and [regex]::Matches($b, "'ALTER TABLE articoli_(padcom|distinta) DROP INDEX idx_ArticoliId'").Count -eq 2 -and [regex]::Matches($b, "'DROP VIEW ").Count -eq 2) 'B04 rollback: quattro colonne, due indici, due viste'
        T ([regex]::Matches($b, '(?m)^DROP PROCEDURE IF EXISTS (' + $nuove + ');$').Count -eq 4) 'B05 rollback: quattro procedure nuove'
    }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
if (-not $NoStatic) {
    $staticFails = Test-Static $doc
    if ($staticFails.Count -eq 0) { Write-Host '  ok   script del documento (regole statiche)' }
    if (-not $SkipMutants -and $staticFails.Count -eq 0) {
        $fw = Get-Script $doc 'forward'
        $firstAlter = [regex]::Match($fw, "SET @ks_s = IF\(" + [regex]::Escape($guard) + "[^\n]*'ALTER TABLE articoli_padcom ADD COLUMN TipoDistinta[^\n]*").Value
        $nl = "`r`n"
        $mutants = @(
            @{ Id = 'M01 scrittura senza controllo'; Old = $firstAlter; New = $firstAlter.Replace($guard, '1 = 1') },
            @{ Id = 'M02 routine senza sessione in sola lettura'; Old = ($lockPre + $run + "`nDEALLOCATE PREPARE ks_st;").Replace("`n", $nl); New = '' },
            @{ Id = 'M03 rifiuto tolto da DelDistinta'; Old = ('WHERE articoliid = parPArticoliId AND TipoDistinta IS NOT NULL) THEN' + $nl + '    ' + $rifiuto); New = ('WHERE articoliid = parPArticoliId AND TipoDistinta IS NOT NULL) THEN' + $nl + '    DO 0;') },
            @{ Id = 'M04 rollback anche con dati nuovi'; Old = 'SET @ks_pre = IF(@ks_pre = 1 AND @ks_d1 = 0 AND @ks_d2 = 0, 1, 0);'; New = 'SET @ks_pre = IF(@ks_pre = 1, 1, 0);' },
            @{ Id = 'M05 distinta nuova visibile ai programmi vecchi'; Old = "SET TipoDistinta = vTipo, Tipo = 'C' WHERE"; New = "SET TipoDistinta = vTipo, Tipo = 'P' WHERE" },
            @{ Id = 'M06 prezzo scritto anche nei listini non scelti'; Old = '     WHERE n.Selezionato = 1;'; New = '     WHERE n.id > 0;' },
            @{ Id = 'M07 vincolo unico aggiunto'; Old = 'ADD INDEX idx_ArticoliId (ArticoliId)'; New = 'ADD UNIQUE INDEX idx_ArticoliId (ArticoliId)' }
        )
        $survived = @()
        foreach ($mu in $mutants) {
            if ([string]::IsNullOrEmpty($mu.Old) -or -not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
            if ((Test-Static ($doc.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
        }
        if ($survived.Count -gt 0) { Write-Host ('DISTINTA_BASE_DB FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
        Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
    }
    if ($staticFails.Count -gt 0) { Write-Host 'DISTINTA_BASE_DB FAIL (statico): LAB non eseguito'; exit 1 }
}
if ($SkipLab) { Write-Host 'DISTINTA_BASE_DB PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-distintabase-' + [Guid]::NewGuid().ToString('N'))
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
function Get-Errors([string]$out) { return (@([regex]::Matches($out, 'ERROR 1644 \(45000\) at line \d+: KEEPSTORE_DISTINTA_(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',') }
function Lab-Script([string]$k, [string]$db, [string]$acct) {
    $s = Get-Script $doc $k
    $s = [regex]::Replace($s, "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $db + "';")
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = '" + $acct + "';")
}
$labDb = 'keepstore_regorder_lab_20261025'
$labAcct = 'ks_claude_lab'
$confSql = "SET @KeepStoreConfirmDistintaBaseRollback = 1;`n"
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'DISTINTA_BASE_DB STOP: LAB non riconosciuto o non 8.4'; exit 1 }

# stato: colonne e indici delle due tabelle, viste, routine (nuove e vecchie, senza proprietario e data), righe e contatori delle tabelle toccate
$stateSql = @'
SET SESSION group_concat_max_len = 1000000;
SET SESSION information_schema_stats_expiry = 0;
SELECT CONCAT_WS('|',
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, 'NULL'), COALESCE(COLLATION_NAME, '-'), EXTRA, COLUMN_COMMENT) ORDER BY TABLE_NAME, ORDINAL_POSITION SEPARATOR ';')) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli_padcom', 'articoli_distinta')),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, INDEX_NAME, NON_UNIQUE, SEQ_IN_INDEX, COLUMN_NAME) ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';')) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli_padcom', 'articoli_distinta')),
  (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vdistintabaserighe', 'vdistintabasetestata')),
  (SELECT COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(',', r.ROUTINE_NAME, r.ROUTINE_TYPE, r.SQL_MODE, SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256)) ORDER BY r.ROUTINE_NAME SEPARATOR ';')), '-') FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi', 'Newarticoli_distinta', 'DelDistinta')),
  (SELECT COUNT(*) FROM articoli), (SELECT COUNT(*) FROM articoli_listini), (SELECT COUNT(*) FROM articoli_giacenze), (SELECT COUNT(*) FROM articoli_costi), (SELECT COUNT(*) FROM articoli_padcom), (SELECT COUNT(*) FROM articoli_distinta),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, COALESCE(pArticoliId, 'N'), COALESCE(ArticoliId, 'N'), COALESCE(Qnt, 'N')) ORDER BY id SEPARATOR ';')) FROM articoli_distinta),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, COALESCE(articoliid, 'N'), COALESCE(Tipo, 'N')) ORDER BY id SEPARATOR ';')) FROM articoli_padcom),
  (SELECT GROUP_CONCAT(CONCAT(TABLE_NAME, '=', AUTO_INCREMENT) ORDER BY TABLE_NAME SEPARATOR ',') FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_listini', 'articoli_giacenze', 'articoli_distinta', 'articoli_padcom'))
) AS ksval;
CHECKSUM TABLE articoli, articoli_listini, articoli_giacenze, articoli_costi, iva;
'@
function Get-State {
    $o = Invoke-Sql $stateSql
    $sums = (@([regex]::Matches($o, '(?m)^\S+\.(\w+)\t(\d+)\s*$') | ForEach-Object { $_.Groups[1].Value + ':' + $_.Groups[2].Value }) -join ',')
    return ((Get-Value $o 'ksval') + '|' + $sums)
}
$idsSql = @'
SET @c1 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-C1'), @c2 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-C2'), @c3 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-C3'),
    @c4 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-C4'), @p1 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-P1'), @p2 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-P2'),
    @p3 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-P3'), @p4 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-P4'), @p5 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-P5'),
    @p6 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-P6'), @v1 = (SELECT id FROM articoli WHERE Codice = 'KSDBA-V1');
'@
# articoli di prova: copiano settore, categoria e marca di un articolo esistente (il trigger di cancellazione non spegne nulla), disattivati
$setupSql = @'
SET @m = (SELECT MIN(id) FROM articoli WHERE Abilitato = 1);
INSERT INTO articoli (Codice, Descrizione1, Abilitato, PrezzoAcquisto, iva, SettoriId, CategorieId, TipologieId, GruppiId, SottoGruppiId, MarcheId)
SELECT x.c, CONCAT('ks prova distinta ', x.c), x.ab, x.pa, 27, s.SettoriId, s.CategorieId, s.TipologieId, s.GruppiId, s.SottoGruppiId, s.MarcheId
FROM (SELECT 'KSDBA-C1' c, 1 ab, 2.5 pa UNION ALL SELECT 'KSDBA-C2', 1, 1.2 UNION ALL SELECT 'KSDBA-C3', 1, 0 UNION ALL SELECT 'KSDBA-C4', 0, 4
      UNION ALL SELECT 'KSDBA-P1', 1, 0 UNION ALL SELECT 'KSDBA-P2', 1, 0 UNION ALL SELECT 'KSDBA-P3', 1, 0 UNION ALL SELECT 'KSDBA-P4', 1, 0
      UNION ALL SELECT 'KSDBA-P5', 1, 0 UNION ALL SELECT 'KSDBA-P6', 1, 0 UNION ALL SELECT 'KSDBA-V1', 1, 0) x JOIN articoli s ON s.id = @m;
'@ + "`n" + $idsSql + "`n" + @'
INSERT INTO articoli_costi (ArticoliId, CostoMedio, UltimoCosto, CostoValorizzazione, DataUltimoCosto, DataCalcolo) VALUES (@c1, 2.9, 3, 3, '2026-01-10', '2026-03-17'), (@c3, -5, -5, -5, '2026-01-10', '2026-03-17');
INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, Impegnata, TCid) VALUES (1, @c1, 10, 1, -1), (2, @c1, 100, 0, -1), (1, @c2, 5, 0, -1), (1, @c4, -3, 0, -1), (1, @p1, 7, 0, -1);
INSERT INTO articoli_listini (ArticoliId, NListino, PrezzoAcquisto, Ricarico, PrezzoVendita, sconto1, sconto2, iva, Prezzo, PrezzoIvato, PrezzoRC)
VALUES (@p1, 1, 0, 0, 50, 10, 5, 27, 42.75, 52.155, 52.155), (@p1, 2, 0, 0, 40, 10, 0, 27, 36, 43.92, 43.92), (@p1, 3, 0, 0, 30, 3, 0, 27, 29.1, 35.502, 35.502), (@p1, 4, 1, 2, 33, 4, 5, 27, 30.096, 36.71712, 36.71712),
       (@c1, 1, 2.5, 0, 8, 0, 0, 27, 8, 9.76, 9.76), (@c1, 2, 2.5, 0, 7.5, 0, 0, 27, 7, 8.54, 8.54), (@c2, 1, 1.2, 0, 4, 0, 0, 27, 4, 4.88, 4.88), (@c2, 2, 1.2, 0, 3.333333, 0, 0, 27, 3.333333, 4.06666626, 4.06666626),
       (@p3, 1, 0, 0, 1, 0, 0, 27, 1, 1.22, 1.22), (@p3, 2, 0, 0, 1, 0, 0, 999, 1, 1.22, 1.22);
INSERT INTO articoli_padcom (articoliid, Tipo) VALUES (@p1, 'P'), (@p1, 'P'), (@v1, 'P');
INSERT INTO articoli_distinta (pArticoliId, ArticoliId, Qnt) VALUES (@v1, @c1, 1), (@v1, @c2, 2);
SELECT CONCAT_WS(',', @c1 IS NOT NULL, @p6 IS NOT NULL, @v1 IS NOT NULL, (SELECT COUNT(*) FROM articoli WHERE Codice LIKE 'KSDBA-%'), (SELECT Valore FROM iva WHERE id = 27), (SELECT COUNT(*) FROM iva WHERE id = 999)) AS t_setup;
'@
$t1Sql = $idsSql + "`n" + @'
SET @r1 = JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 2, 'Note', '  colore a scelta  '), JSON_OBJECT('ArticoliId', @c2, 'Qnt', 1.5), JSON_OBJECT('ArticoliId', 0, 'Qnt', 2, 'Descrizione', 'Manodopera', 'Costo', 1.25));
CALL DistintaBaseSalva(@p1, 'K', @r1, @n);
SELECT CONCAT_WS('|', @n, (SELECT CONCAT_WS(',', TipoDistinta, Righe, Costo, PuoiFarne, Giacenza, ComponentiDisattivati, ComponentiSenzaCosto, CostoSalvato, PrezzoListino1, Margine) FROM vdistintabasetestata WHERE id = @p1),
  (SELECT COUNT(*) FROM vdistintabasetestata WHERE id = @p1), (SELECT GROUP_CONCAT(CONCAT_WS('/', TipoDistinta, Tipo) ORDER BY id) FROM articoli_padcom WHERE articoliid = @p1),
  (SELECT CONCAT_WS('/', CostoMedio, UltimoCosto, CostoValorizzazione, COALESCE(DataUltimoCosto, 'N'), DataCalcolo = CURDATE()) FROM articoli_costi WHERE ArticoliId = @p1)) AS t_p1;
SELECT GROUP_CONCAT(CONCAT_WS('/', RigaDiCosto, Codice, Descrizione, Qnt, CostoUnitario, CostoRiga, COALESCE(Disponibile, 'N'), Abilitato, HaDistinta, COALESCE(Note, 'N'), CodicePadre) ORDER BY id SEPARATOR ' ; ') AS t_righe FROM vdistintabaserighe WHERE pArticoliId = @p1;
SET @r2 = JSON_ARRAY(JSON_OBJECT('ArticoliId', @p1, 'Qnt', 1), JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1), JSON_OBJECT('ArticoliId', @c3, 'Qnt', 1), JSON_OBJECT('ArticoliId', @c4, 'Qnt', 1));
CALL DistintaBaseSalva(@p2, 'a', @r2, @n);
SELECT CONCAT_WS('|', @n, (SELECT CONCAT_WS(',', TipoDistinta, Righe, Costo, PuoiFarne, ComponentiDisattivati, ComponentiSenzaCosto, CostoSalvato) FROM vdistintabasetestata WHERE id = @p2),
  (SELECT GROUP_CONCAT(HaDistinta ORDER BY id) FROM vdistintabaserighe WHERE pArticoliId = @p2)) AS t_p2;
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1)), @n);
SELECT CONCAT_WS('|', (SELECT CostoValorizzazione FROM articoli_costi WHERE ArticoliId = @p1), (SELECT CostoValorizzazione FROM articoli_costi WHERE ArticoliId = @p2), (SELECT Costo FROM vdistintabasetestata WHERE id = @p2)) AS t_antenati;
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @p2, 'Qnt', 1)), @n);
SELECT CONCAT_WS('|', (SELECT COUNT(*) FROM articoli_distinta WHERE pArticoliId = @p1), (SELECT ArticoliId = @c1 FROM articoli_distinta WHERE pArticoliId = @p1 LIMIT 1)) AS t_ciclo;
CALL DistintaBaseSalva(@p3, 'S', JSON_ARRAY(JSON_OBJECT('ArticoliId', @p2, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@p4, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @p3, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@p5, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @p4, 'Qnt', 2)), @n);
SELECT CONCAT_WS('|', @n, (SELECT Costo FROM vdistintabasetestata WHERE id = @p5), (SELECT COALESCE(PuoiFarne, 'N') FROM vdistintabasetestata WHERE id = @p3)) AS t_cinque;
CALL DistintaBaseSalva(@p6, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @p5, 'Qnt', 1)), @n);
SELECT (SELECT COUNT(*) FROM articoli_distinta WHERE pArticoliId = @p6) AS t_sei;
CALL DistintaBaseSalva(@p6, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c2, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @p6, 'Qnt', 1)), @n);
SELECT CONCAT_WS('|', (SELECT COUNT(*) FROM articoli_distinta WHERE pArticoliId = @p6), (SELECT ArticoliId = @c1 FROM articoli_distinta WHERE pArticoliId = @p1 LIMIT 1)) AS t_intermedio;
'@
$md5Distinta = "(SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, pArticoliId, ArticoliId, Qnt, COALESCE(Descrizione, 'N'), Costo, COALESCE(Note, 'N')) ORDER BY id)) FROM articoli_distinta)"
$t2Sql = $idsSql + "`nSET @prima = " + $md5Distinta + ";`n" + @'
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1), JSON_OBJECT('ArticoliId', @c1, 'Qnt', 2)), @n);
CALL DistintaBaseSalva(@p1, 'X', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@p1, 'K', '[{"ArticoliId":', @n);
CALL DistintaBaseSalva(@p1, 'K', '{"ArticoliId":1}', @n);
CALL DistintaBaseSalva(@p1, 'K', '[]', @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 0)), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1.2345)), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 'abc')), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1, 'Note', REPEAT('x', 201))), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', 0, 'Qnt', 1, 'Descrizione', REPEAT('x', 101), 'Costo', 1)), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @p1, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', 2000000000, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', 0, 'Qnt', 1, 'Descrizione', '  ', 'Costo', 1)), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', 0, 'Qnt', 1, 'Descrizione', 'x', 'Costo', -1)), @n);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', 1.5, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(2000000000, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@p1, 'K', NULL, @n);
'@ + "`nSELECT CONCAT_WS('|', IF(@prima = " + $md5Distinta + ", 'invariato', 'CAMBIATO'), IS_FREE_LOCK(LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64))) AS t_rifiuti;`n" + @'
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', 0, 'Qnt', 1, 'Descrizione', CONVERT(0x4DC3A06E6F20E282AC USING utf8mb4), 'Costo', '0.5'), JSON_OBJECT('ArticoliId', CAST(@c2 AS CHAR), 'Qnt', '2')), @n);
SELECT CONCAT_WS('|', @n, (SELECT GROUP_CONCAT(CONCAT_WS('/', ArticoliId = @c2, Qnt, HEX(COALESCE(Descrizione, '')), Costo) ORDER BY id) FROM articoli_distinta WHERE pArticoliId = @p1)) AS t_ordine;
CALL Newarticoli_distinta(@p1, @c1, 1, @x);
CALL DelDistinta(@p1);
SELECT (SELECT COUNT(*) FROM articoli_distinta WHERE pArticoliId = @p1) AS t_vecchie_rifiutano;
CALL Newarticoli_distinta(@v1, @c2, 3, @x);
SELECT CONCAT_WS('|', @x = (SELECT MAX(id) FROM articoli_distinta), (SELECT COUNT(*) FROM articoli_distinta WHERE pArticoliId = @v1), (SELECT COALESCE(TipoDistinta, 'N') FROM vdistintabasetestata WHERE id = @v1), (SELECT Costo FROM vdistintabasetestata WHERE id = @v1)) AS t_vecchia_funziona;
CALL DelDistinta(@v1);
SELECT (SELECT COUNT(*) FROM articoli_distinta WHERE pArticoliId = @v1) AS t_vecchia_cancella;
'@
$t3Sql = $idsSql + "`n" + @'
SET @lst = 'SELECT GROUP_CONCAT(CONCAT_WS(''/'', NListino, PrezzoAcquisto, Ricarico, PrezzoVendita, sconto1, sconto2, Prezzo, PrezzoIvato, PrezzoRC) ORDER BY NListino SEPARATOR '' ; '') INTO @o FROM articoli_listini WHERE ArticoliId = @p1';
PREPARE ls FROM @lst;
CALL DistintaBasePrezzi(@p1, 'R', 0, '[{"NListino":1,"Valore":75},{"NListino":2,"Valore":50}]', 0);
EXECUTE ls; SELECT @o AS t_anteprima;
CALL DistintaBasePrezzi(@p1, 'R', 0, '[{"NListino":1,"Valore":75},{"NListino":2,"Valore":50}]', 1);
EXECUTE ls; SELECT @o AS t_ricarico;
CALL DistintaBasePrezzi(@p1, 'S', 10, '[{"NListino":1},{"NListino":2}]', 1);
EXECUTE ls; SELECT @o AS t_somma;
CALL DistintaBasePrezzi(@p1, 'M', NULL, '[{"NListino":3,"Valore":9.99}]', 1);
EXECUTE ls; SELECT @o AS t_mano;
SET @prima = @o;
CALL DistintaBasePrezzi(@p1, 'X', 0, '[{"NListino":1,"Valore":1}]', 1);
CALL DistintaBasePrezzi(@p1, 'S', 100, '[{"NListino":1}]', 1);
CALL DistintaBasePrezzi(@p1, 'M', 0, '[{"NListino":1,"Valore":1},{"NListino":1,"Valore":2}]', 1);
CALL DistintaBasePrezzi(@p1, 'M', 0, '[{"NListino":99,"Valore":1}]', 1);
CALL DistintaBasePrezzi(@p1, 'S', 0, '[{"NListino":3}]', 1);
CALL DistintaBasePrezzi(@p1, 'M', 0, '[]', 1);
CALL DistintaBasePrezzi(@p1, 'M', 0, '[{"NListino":1,"Valore":-1}]', 1);
CALL DistintaBasePrezzi(@p1, 'M', 0, '[{"NListino":1,"Valore":99999999}]', 1);
CALL DistintaBasePrezzi(@p1, 'R', 0, '[{"NListino":1}]', 1);
CALL DistintaBasePrezzi(@p1, 'M', 0, 'x', 1);
CALL DistintaBasePrezzi(@v1, 'M', 0, '[{"NListino":1,"Valore":1}]', 1);
CALL DistintaBasePrezzi(@p3, 'M', 0, '[{"NListino":1,"Valore":1},{"NListino":2,"Valore":1}]', 1);
EXECUTE ls; SELECT CONCAT_WS('|', IF(@o = @prima, 'invariato', 'CAMBIATO'), (SELECT GROUP_CONCAT(Prezzo ORDER BY NListino) FROM articoli_listini WHERE ArticoliId = @p3)) AS t_prezzi_rifiuti;
CALL DistintaBaseElimina(@p6, @n);
SELECT CONCAT_WS('|', @n, (SELECT COUNT(*) FROM articoli_distinta WHERE pArticoliId = @p6), (SELECT COUNT(*) FROM articoli_padcom WHERE articoliid = @p6 AND TipoDistinta IS NOT NULL), (SELECT COUNT(*) FROM articoli_costi WHERE ArticoliId = @p6), (SELECT COUNT(*) FROM vdistintabasetestata WHERE id = @p6)) AS t_elimina;
CALL DistintaBaseElimina(@p6, @n);
INSERT INTO articoli_distinta (pArticoliId, ArticoliId, Qnt) VALUES (@c1, @c2, 1);
CALL DistintaBaseElimina(@c1, @n);
SELECT CONCAT_WS('|', @n, (SELECT COUNT(*) FROM articoli_distinta WHERE pArticoliId = @c1), (SELECT CostoValorizzazione FROM articoli_costi WHERE ArticoliId = @c1)) AS t_elimina_vecchia;
CALL DistintaBaseRicalcolaCosti();
SELECT CONCAT_WS('|', IS_FREE_LOCK(LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64)), (SELECT COUNT(*) FROM articoli_costi c JOIN articoli a ON a.id = c.ArticoliId WHERE a.Codice LIKE 'KSDBA-P%')) AS t_fine;
'@
$markSql = "(SELECT id FROM (SELECT id FROM articoli WHERE Codice LIKE 'KSDBA-%') ks)"
function Remove-TestData([string]$autoInc) {
    $sql = "DELETE FROM articoli_distinta WHERE pArticoliId IN $markSql OR ArticoliId IN $markSql;`nDELETE FROM articoli_padcom WHERE articoliid IN $markSql;`nDELETE FROM articoli_costi WHERE ArticoliId IN $markSql;`nDELETE FROM articoli_giacenze WHERE ArticoliId IN $markSql;`nDELETE FROM articoli_listini WHERE ArticoliId IN $markSql;`nDELETE FROM articoli WHERE Codice LIKE 'KSDBA-%';`n"
    foreach ($p in ($autoInc -split ',')) { $kv = $p -split '='; if ($kv.Count -eq 2 -and $kv[1] -match '^\d+$') { $sql += 'ALTER TABLE ' + $kv[0] + ' AUTO_INCREMENT = ' + $kv[1] + ";`n" } }
    [void](Invoke-Sql ($sql + "SELECT 'ok' AS ksval;") -Write -Force)
}
$left = Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM articoli WHERE Codice LIKE 'KSDBA-%';") 'ksval'
if ($left -ne '0') { Write-Host '  ...  dati di prova rimasti da una corsa interrotta: rimossi'; Remove-TestData '' }
$state0 = Get-State
$parts0 = @($state0 -split '\|')
if ($parts0.Count -lt 14 -or $parts0[12] -notmatch '^articoli=\d+,') { Write-Host 'DISTINTA_BASE_DB STOP: stato del LAB non leggibile'; exit 1 }
$applied = ($parts0[2] -eq '2')
$autoInc0 = $parts0[12]
if ($applied) { Write-Host '  ...  il LAB ha gia lo schema della distinta base: rollback finale saltato' }
$fwd = Lab-Script 'forward' $labDb $labAcct
$rtn = Lab-Script 'routine' $labDb $labAcct
$rbk = $confSql + (Lab-Script 'rollback' $labDb $labAcct)
$stop = 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'
try {
    # parametri non prescritti, con il client che prosegue dopo gli errori: nessuna scrittura
    $o1 = Invoke-Sql (Get-Script $doc 'forward') -Write -Force
    $o2 = Invoke-Sql (Get-Script $doc 'routine') -Write -Force
    $o3 = Invoke-Sql ($confSql + (Get-Script $doc 'rollback')) -Write -Force
    $o4 = Invoke-Sql (Lab-Script 'routine' $labDb 'ks_taikun') -Write -Force
    $o5 = Invoke-Sql (Lab-Script 'forward' 'taikun' $labAcct) -Write -Force
    Check ($o1.Contains($stop) -and $o2.Contains($stop) -and $o3.Contains($stop) -and $o4.Contains($stop) -and $o5.Contains($stop) -and $state0 -eq (Get-State)) 'L01 database o account non prescritti, in --force: STOP e nessuna scrittura'
    $o = Invoke-Sql (Lab-Script 'rollback' $labDb $labAcct) -Write -Force
    Check ($o.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and $state0 -eq (Get-State)) 'L02 rollback senza conferma, in --force: STOP e nessuna scrittura'
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb $labAcct)
    Check ($o.Contains('DISTINTA_BASE_DB_PREFLIGHT_OK') -and $state0 -eq (Get-State)) 'L03 preflight OK, sola lettura'
    if (-not $applied) {
        $o = Invoke-Sql (Lab-Script 'verify' $labDb $labAcct)
        $o2 = Invoke-Sql $rtn -Write -Force
        Check (-not $o.Contains('DISTINTA_BASE_DB_VERIFY_OK') -and $o2.Contains('KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE') -and $state0 -eq (Get-State)) 'L04 prima del forward: verify non passa, routine in --force non scrive'
    }
    $o = Invoke-Sql $fwd -Write
    Check ($o.Contains('DISTINTA_BASE_DB_FORWARD_OK')) 'L05 forward OK'
    $s1 = Get-State
    $o = Invoke-Sql $fwd -Write
    Check ($o.Contains('DISTINTA_BASE_DB_FORWARD_OK') -and [regex]::Matches($o, ': gia presente').Count -eq 6 -and $s1 -eq (Get-State)) 'L06 forward ripetuto: nessun cambio'
    $o = Invoke-Sql $rtn -Write
    Check ($o.Contains('DISTINTA_BASE_DB_ROUTINE_OK')) 'L07 routine OK'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb $labAcct)
    Check ($o.Contains('DISTINTA_BASE_DB_VERIFY_OK')) 'L08 verify OK'
    $s2 = Get-State
    $o = Invoke-Sql $rtn -Write
    Check ($o.Contains('DISTINTA_BASE_DB_ROUTINE_OK') -and $s2 -eq (Get-State)) 'L09 routine ripetute: stesso stato'

    $o = Invoke-Sql $setupSql -Write
    if ((Get-Value $o 't_setup') -ne '1,1,1,11,22.000,0') { throw 'dati di prova non creati' }

    $o = Invoke-Sql $t1Sql -Write -Force
    Check ((Get-Value $o 't_p1') -eq '3|K,3,10.30000000,3,7.000,0,0,10.30000,42.75000000,75.91|1|K/C,K/C|10.30000/10.30000/10.30000/N/1') 'C01 salvataggio: tipo, righe, costo con riga di costo, puoi farne, margine; testata doppia sistemata; costo in articoli_costi'
    Check ((Get-Value $o 't_righe') -eq '0/KSDBA-C1/ks prova distinta KSDBA-C1/2.000/3.00000000/6.00000000/9.000/1/0/colore a scelta/KSDBA-P1 ; 0/KSDBA-C2/ks prova distinta KSDBA-C2/1.500/1.20000000/1.80000000/5.000/1/0/N/KSDBA-P1 ; 1//Manodopera/2.000/1.25000000/2.50000000/N/1/0/N/KSDBA-P1') 'C02 righe: costo da Valore Magazzino o dal prezzo di acquisto, disponibile del solo magazzino 1 meno impegnata, nota ripulita'
    Check ((Get-Value $o 't_p2') -eq '4|A,4,17.30000000,0,1,1,17.30000|1,0,0,0') 'C03 distinta dentro una distinta: costo negativo e mancante = zero con avviso, componente disattivato segnalato, giacenza negativa = 0'
    Check ((Get-Value $o 't_antenati') -eq '3.00000|10.00000|10.00000000') 'C04 cambiando un componente il costo si aggiorna anche nei prodotti che lo contengono'
    Check ((Get-Value $o 't_ciclo') -eq '1|1') 'C05 ciclo rifiutato, distinta invariata'
    Check ((Get-Value $o 't_cinque') -eq '1|20.00000000|N') 'C06 cinque livelli accettati, costo a cascata, tipo S senza puoi farne'
    Check ((Get-Value $o 't_sei') -eq '0' -and (Get-Value $o 't_intermedio') -eq '1|1') 'C07 sesto livello rifiutato, anche inserendo in mezzo'
    Check ((Get-Errors $o) -eq 'CICLO,TROPPI_LIVELLI,TROPPI_LIVELLI') 'C08 errori di ciclo e livelli, e solo quelli'

    $o = Invoke-Sql $t2Sql -Write -Force
    Check ((Get-Value $o 't_rifiuti') -eq 'invariato|1') 'C09 diciassette salvataggi non validi: nessuna scrittura, blocco rilasciato'
    Check ((Get-Errors $o) -eq 'COMPONENTE_RIPETUTO,TIPO_NON_VALIDO,RIGHE_NON_VALIDE,RIGHE_NON_VALIDE,SENZA_RIGHE,QUANTITA_NON_VALIDA,QUANTITA_NON_VALIDA,RIGHE_NON_VALIDE,TESTO_TROPPO_LUNGO,TESTO_TROPPO_LUNGO,COMPONENTE_UGUALE_AL_PADRE,COMPONENTE_INESISTENTE,RIGA_DI_COSTO_NON_VALIDA,RIGA_DI_COSTO_NON_VALIDA,COMPONENTE_NON_VALIDO,ARTICOLO_INESISTENTE,RIGHE_NON_VALIDE,NUOVA_AGGIORNARE_IL_PROGRAMMA,NUOVA_AGGIORNARE_IL_PROGRAMMA') 'C10 ogni rifiuto col suo codice'
    Check ((Get-Value $o 't_ordine') -eq '2|0/1.000/4DC3A06E6F20E282AC/0.50000,1/2.000//0.00000') 'C11 righe nell ordine dato, testo accentato conservato, numeri scritti come testo accettati'
    Check ((Get-Value $o 't_vecchie_rifiutano') -eq '2') 'C12 le routine vecchie non toccano una distinta nuova'
    Check ((Get-Value $o 't_vecchia_funziona') -eq '1|3|N|9.00000000' -and (Get-Value $o 't_vecchia_cancella') -eq '0') 'C13 le routine vecchie lavorano come prima sulle distinte vecchie, che l elenco mostra senza tipo'

    $o = Invoke-Sql $t3Sql -Write -Force
    $fermi = '3/0.00000000/0.00000000/30.00000000/3.00000000/0.00000000/29.10000000/35.50200000/35.50200000 ; 4/1.00000000/2.00000000/33.00000000/4.00000000/5.00000000/30.09600000/36.71712000/36.71712000'
    $riga = "1`t1`t50.00000000`t42.75000000`t52.15500000`t5.07500000`t10.00000000`t5.00000000`t4.33912500`t-38.41087500`t5.29373250`t75.00000000`t33.17`t2.90000000`t22.000`t0"
    Check ($o.Contains($riga) -and (Get-Value $o 't_anteprima') -eq ('1/0.00000000/0.00000000/50.00000000/10.00000000/5.00000000/42.75000000/52.15500000/52.15500000 ; 2/0.00000000/0.00000000/40.00000000/10.00000000/0.00000000/36.00000000/43.92000000/43.92000000 ; ' + $fermi)) 'P01 anteprima: calcola e non scrive'
    Check ((Get-Value $o 't_ricarico') -eq ('1/2.90000000/75.00000000/5.07500000/10.00000000/5.00000000/4.33912500/5.29373250/5.29373250 ; 2/2.90000000/50.00000000/4.35000000/10.00000000/0.00000000/3.91500000/4.77630000/4.77630000 ; ' + $fermi)) 'P02 ricarico: sconti del listino tenuti, IVA dal valore, otto decimali, listini non scelti fermi'
    $somma = '1/2.90000000/163.79310345/7.65000000/0.00000000/0.00000000/7.65000000/9.33300000/9.33300000 ; 2/2.90000000/122.41377241/6.44999940/0.00000000/0.00000000/6.44999940/7.86899927/7.86899927 ; '
    Check ((Get-Value $o 't_somma') -eq ($somma + $fermi)) 'P03 somma dei componenti: prezzi netti del listino, riga di costo al costo, sconto kit, sconti del prodotto a zero'
    Check ((Get-Value $o 't_mano') -eq ($somma + '3/2.90000000/244.48275862/9.99000000/0.00000000/0.00000000/9.99000000/12.18780000/12.18780000 ; 4/1.00000000/2.00000000/33.00000000/4.00000000/5.00000000/30.09600000/36.71712000/36.71712000')) 'P04 a mano: prezzo netto indicato, sconti a zero'
    Check ((Get-Value $o 't_prezzi_rifiuti') -eq 'invariato|1.00000000,1.00000000') 'P05 dodici richieste di prezzo non valide: nessuna scrittura'
    Check ((Get-Errors $o) -eq 'METODO_NON_VALIDO,SCONTO_NON_VALIDO,LISTINO_RIPETUTO,LISTINO_MANCANTE,COMPONENTE_SENZA_LISTINO,LISTINI_NON_VALIDI,VALORE_NON_VALIDO,VALORE_NON_VALIDO,VALORE_NON_VALIDO,LISTINI_NON_VALIDI,INESISTENTE,IVA_MANCANTE,INESISTENTE') 'P06 ogni rifiuto col suo codice (anche IVA mancante e listino che manca a un componente)'
    Check ((Get-Value $o 't_elimina') -eq '1|0|0|0|0') 'E01 elimina: righe, tipo e costo del prodotto tolti; seconda volta rifiutata'
    Check ((Get-Value $o 't_elimina_vecchia') -eq '1|0|3.00000') 'E02 elimina una distinta vecchia: il costo di acquisto resta'
    Check ((Get-Value $o 't_fine') -eq '1|5') 'E03 ricalcolo dei costi richiamabile da solo, blocco libero'

    $s3 = Get-State
    $o = Invoke-Sql $rbk -Write -Force
    Check ($o.Contains('KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE') -and $s3 -eq (Get-State)) 'B01 rollback con distinte nuove presenti, in --force: STOP e nessuna scrittura'
} catch {
    Write-Host ('  FAIL prova interrotta: ' + $_.Exception.Message); $labFails.Add('prova interrotta')
} finally {
    Remove-TestData $autoInc0
    if (-not $applied) {
        $o = Invoke-Sql $rbk -Write
        Check ($o.Contains('DISTINTA_BASE_DB_ROLLBACK_OK')) 'B02 rollback OK'
        $o = Invoke-Sql $rbk -Write
        Check ($o.Contains('DISTINTA_BASE_DB_ROLLBACK_OK')) 'B03 rollback ripetuto OK'
    }
    $end = Get-State
    if ($applied) {
        $a = $state0 -split '\|'; $b = $end -split '\|'; $a[3] = ''; $b[3] = ''
        Check (($a -join '|') -eq ($b -join '|')) 'Z01 LAB come prima (schema gia applicato: routine riallineate al documento)'
    } else {
        Check ($state0 -eq $end) 'Z01 LAB identico a prima: colonne, indici, viste, routine, righe, contatori'
    }
    if ($state0 -ne $end) { Write-Host ('       prima: ' + $state0); Write-Host ('       dopo:  ' + $end) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('DISTINTA_BASE_DB FAIL: ' + $labFails.Count); exit 1 }
Write-Host 'DISTINTA_BASE_DB PASS'
exit 0
