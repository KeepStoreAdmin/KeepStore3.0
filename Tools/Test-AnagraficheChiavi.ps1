[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants)

# DB-ANAGRAFICHE-INDICI-FK-1A (parte chiavi esterne, si del PO del 19/12/2026). Quattro chiavi esterne sulla gerarchia:
# categorie.SettoriId -> settori, tipologie.CategorieId -> categorie, gruppi.IdPadre -> tipologie, sottogruppi.IdPadre -> gruppi,
# con la copia e la cancellazione delle tipologie di prova orfane non usate.
# (A) script del documento docs/ANAGRAFICHE_CHIAVI_DB_SCRIPTS.md: parametri, guardia esatta, ogni scrittura in PREPARE con guardia e
#     precondizione, foreign_key_checks = 1 e lock_wait_timeout prima delle scritture, ADD CONSTRAINT con COPY e LOCK=SHARED, copia
#     prima della cancellazione, precondizioni su orfani e indici, rollback con conferma solo sui nomi FK_ e ripristino della copia; mutanti.
# (B) LAB MySQL 8.4 (parametri sostituiti con LAB e ks_claude_lab): senza indici = STOP; con gli indici: preflight; parametri sbagliati
#     in --force = nessuna scrittura; forward -> verify; orfane copiate e tolte; le chiavi rifiutano -1 e la cancellazione di un padre
#     usato; forward ripetuto senza cambi; rollback senza conferma = STOP; rollback = dati e SHOW CREATE TABLE identici; orfana usata,
#     categoria orfana e nome FK_ con altra definizione = STOP senza scritture; chiave equivalente con altro nome saltata e lasciata;
#     LAB come all'inizio. Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = Join-Path $root 'docs\ANAGRAFICHE_CHIAVI_DB_SCRIPTS.md'
$ixDocPath = Join-Path $root 'docs\ANAGRAFICHE_INDICI_DB_SCRIPTS.md'
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'ANAGRAFICHE_CHIAVI FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$names = @('preflight', 'forward', 'verify', 'rollback')
$bak = 'keepstore_backup_tipologie_orfane'
$chiavi = @(
    @{ T = 'categorie'; C = 'SettoriId'; P = 'settori' }, @{ T = 'tipologie'; C = 'CategorieId'; P = 'categorie' },
    @{ T = 'gruppi'; C = 'IdPadre'; P = 'tipologie' }, @{ T = 'sottogruppi'; C = 'IdPadre'; P = 'gruppi' }
)
$fkNames = @($chiavi | ForEach-Object { 'FK_' + $_.T + '_' + $_.C })
$fkcOk = @('SET @ks_fkc = @@SESSION.foreign_key_checks;', 'SET SESSION foreign_key_checks = 1;', 'SET SESSION foreign_key_checks = COALESCE(@ks_fkc, @@SESSION.foreign_key_checks);')
function Get-Script([string]$d, [string]$k, [string]$prefix = 'CHIAVI') {
    $m = [regex]::Match($d, '(?s)## 20261219_DB_ANAGRAFICHE_' + $prefix + '_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}

# ---------------------------------------------------------------- (A) statico
function Test-Static([string]$d, [switch]$Quiet) {
    $fails = New-Object Collections.Generic.List[string]
    function T([bool]$ok, [string]$n) { if (-not $ok) { $fails.Add($n) } }
    $writeRx = "(?i)'(ALTER TABLE|CREATE TABLE|INSERT INTO|DELETE FROM|DROP TABLE|UPDATE)\s"
    foreach ($k in $names) {
        $s = Get-Script $d $k
        T ($null -ne $s) ('D01 script ' + $k)
        if ($null -eq $s) { continue }
        T ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';")) ('D02 parametri ' + $k)
        T ($s.Contains($guard) -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI')) ('D03 guardia ' + $k)
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        T (-not ($code -match '(?i)DEFINER|\bUSE\s|PROCEDURE|ON DELETE CASCADE|SET NULL')) ('D04 niente DEFINER, USE, procedure, cascate ' + $k)
        T (-not ($s -match '[^\x00-\x7F]')) ('D05 solo ASCII ' + $k)
        foreach ($line in ($code -split "`n")) {
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE)\s') { $fails.Add('D06 scrittura fuori da PREPARE ' + $k) }
            if ($line -match '(?i)foreign_key_checks' -and -not ($fkcOk -contains $line.Trim())) { $fails.Add('D04 foreign_key_checks diverso da 1 ' + $k) }
            if ($line -match $writeRx -and -not $line.StartsWith('SET @ks_s = IF(' + $guard + ' AND @ks_pre = 1 AND ')) { $fails.Add('D07 scrittura senza guardia e precondizione ' + $k) }
            if ($line -match "(?i)ADD CONSTRAINT" -and -not ($line -match "(?i), ALGORITHM=COPY, LOCK=SHARED'")) { $fails.Add('D08 ADD CONSTRAINT non COPY LOCK=SHARED ' + $k) }
            if ($line -match "(?i)DROP FOREIGN KEY" -and -not ($line -match "(?i), ALGORITHM=INPLACE, LOCK=NONE'")) { $fails.Add('D08 DROP FOREIGN KEY non INPLACE ' + $k) }
            if ($line -match "(?i)(ADD|DROP) INDEX") { $fails.Add('D09 indici fuori dal loro documento ' + $k) }
            if ($line -match "(?i)'DROP TABLE" -and -not $line.Contains("'DROP TABLE " + $bak + "'")) { $fails.Add('D09 DROP TABLE diverso dalla copia ' + $k) }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not ($code -match $writeRx)) ('D10 sola lettura ' + $k) }
        T ($k -eq 'preflight' -or $k -eq 'verify' -or ($code -match '(?m)^SET @ks_priv = [^\n]*USER_PRIVILEGES[^\n]*SCHEMA_PRIVILEGES')) ('P01 privilegi ' + $k)
    }
    $f = Get-Script $d 'forward'
    if ($null -ne $f) {
        $firstW = [regex]::Match($f, $writeRx).Index
        $fkc = $f.IndexOf('SET SESSION foreign_key_checks = 1;')
        $lwt = $f.IndexOf('SET SESSION lock_wait_timeout = 10;')
        T ($fkc -ge 0 -and $lwt -ge 0 -and $firstW -gt $fkc -and $firstW -gt $lwt) 'F01 foreign_key_checks = 1 e lock_wait_timeout = 10 prima della prima scrittura'
        $i = 0
        foreach ($c in $chiavi) {
            T ($f.Contains("'ALTER TABLE " + $c.T + " ADD CONSTRAINT " + $fkNames[$i] + " FOREIGN KEY (" + $c.C + ") REFERENCES " + $c.P + " (id) ON DELETE RESTRICT ON UPDATE RESTRICT, ALGORITHM=COPY, LOCK=SHARED'")) ('F02 ADD CONSTRAINT ' + $fkNames[$i])
            $i++
        }
        T ([regex]::Match($f, '(?m)^SET @ks_priv = [^\n]*').Value.Contains("'REFERENCES'")) 'F03 privilegio REFERENCES'
        $ins = $f.IndexOf("'INSERT INTO " + $bak + ' ')
        $del = $f.IndexOf("'DELETE FROM tipologie ")
        $delLine = [regex]::Match($f, "(?m)^[^\n]*'DELETE FROM tipologie [^\n]*").Value
        T ($ins -ge 0 -and $del -gt $ins -and $delLine.Contains('IN (SELECT id FROM ' + $bak + ')')) 'F04 copia delle orfane prima di cancellarle, solo le copiate'
        $pre = [regex]::Match($f, '(?m)^SET @ks_pre = [^\n]*').Value
        T ($pre.Contains('@ks_orfusate = 0') -and $pre.Contains('@ks_orf1 = 0') -and $pre.Contains('@ks_orf3 = 0') -and $pre.Contains('@ks_orf4 = 0') -and $pre.Contains('@ks_idx1 > 0') -and $pre.Contains('@ks_idx4 > 0') -and $pre.Contains('@ks_priv = 6')) 'F05 precondizione: orfani, indici, privilegi'
        T ($f -match "IF\(.*'ANAGRAFICHE_CHIAVI_FORWARD_OK'") 'F06 esito da una verifica'
        T ($f.IndexOf("ADD CONSTRAINT FK_tipologie_CategorieId") -gt $del) 'F07 chiave sulle tipologie dopo la cancellazione delle orfane'
    }
    foreach ($k in $names) {
        $s = Get-Script $d $k
        if ($null -eq $s) { continue }
        if ($k -eq 'preflight' -or $k -eq 'forward') {
            $init = $s.IndexOf('SET @ks_orfusate = NULL, @ks_gcl = @@SESSION.group_concat_max_len;')
            $prep = $s.IndexOf('PREPARE ks_q FROM @ks_q;')
            $preIx = $s.IndexOf('SET @ks_pre = ')
            T (-not ($s -match '(?i)articoli_tag') -and $s.Contains("c.COLUMN_NAME IN ('TipologieId', 'idTipologia')") -and $s.Contains("TABLE_TYPE = 'BASE TABLE'") -and $init -ge 0 -and $prep -gt $init -and $preIx -gt $prep -and $s.LastIndexOf('PREPARE ks_q FROM @ks_q;') -eq $prep -and -not $s.Contains('`')) ('F08 tipologie orfane usate: tabelle lette dal database, partenza NULL prima del calcolo ' + $k)
        } else {
            T (-not ($s -match '(?i)articoli_tag|PREPARE ks_q|@ks_orfusate = \(')) ('F08 nessun calcolo delle orfane usate ' + $k)
        }
    }
    $r = Get-Script $d 'rollback'
    if ($null -ne $r) {
        T ($r.Contains('@KeepStoreConfirmChiaviRollback')) 'R01 conferma'
        $drops = @([regex]::Matches($r, "(?i)DROP FOREIGN KEY (\w+),") | ForEach-Object { $_.Groups[1].Value })
        T ($drops.Count -eq 4 -and @($drops | Where-Object { $fkNames -notcontains $_ }).Count -eq 0) 'R02 quattro DROP FOREIGN KEY sui soli nomi FK_'
        $lastDrop = $r.LastIndexOf('DROP FOREIGN KEY')
        $rest = $r.IndexOf("'INSERT INTO tipologie ")
        $dropBak = $r.IndexOf("'DROP TABLE " + $bak + "'")
        T ($rest -gt $lastDrop -and $dropBak -gt $rest) 'R03 ripristino delle orfane dopo le chiavi e prima di togliere la copia'
    }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
$staticFails = Test-Static $doc
if ($staticFails.Count -eq 0) { Write-Host '  ok   script del documento (regole statiche)' }
if (-not $SkipMutants -and $staticFails.Count -eq 0) {
    $fw = Get-Script $doc 'forward'
    $firstFk = [regex]::Match($fw, "SET @ks_s = IF\(" + [regex]::Escape($guard) + " AND [^\n]*'ALTER TABLE categorie ADD CONSTRAINT[^\n]*").Value
    $insLine = [regex]::Match($fw, "(?m)^SET @ks_s = IF\([^\n]*'INSERT INTO " + $bak + " [^\n]*\n").Value
    $mutants = @(
        @{ Id = 'M01 chiave senza guardia'; Old = $firstFk; New = $firstFk.Replace($guard, '1 = 1') },
        @{ Id = 'M02 foreign_key_checks non forzato'; Old = 'SET SESSION foreign_key_checks = 1;'; New = '' },
        @{ Id = 'M03 chiave INPLACE'; Old = "ON UPDATE RESTRICT, ALGORITHM=COPY, LOCK=SHARED'"; New = "ON UPDATE RESTRICT, ALGORITHM=INPLACE, LOCK=NONE'" },
        @{ Id = 'M04 cancellazione senza copia'; Old = $insLine; New = '' },
        @{ Id = 'M05 rollback su una chiave non FK_'; Old = 'DROP FOREIGN KEY FK_gruppi_IdPadre,'; New = 'DROP FOREIGN KEY documentirighe_ibfk_1,' },
        @{ Id = 'M06 orfane usate non controllate'; Old = ' AND @ks_orfusate = 0'; New = '' },
        @{ Id = 'M07 anche le viste'; Old = "TABLE_TYPE = 'BASE TABLE'"; New = "TABLE_TYPE = 'VIEW'" },
        @{ Id = 'M08 solo TipologieId'; Old = "c.COLUMN_NAME IN ('TipologieId', 'idTipologia')"; New = "c.COLUMN_NAME IN ('TipologieId')" },
        @{ Id = 'M09 orfane usate partono da 0'; Old = 'SET @ks_orfusate = NULL, @ks_gcl'; New = 'SET @ks_orfusate = 0, @ks_gcl' }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        if ([string]::IsNullOrEmpty($mu.Old) -or -not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        if ((Test-Static ($doc.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('ANAGRAFICHE_CHIAVI FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
}
if ($staticFails.Count -gt 0) { Write-Host 'ANAGRAFICHE_CHIAVI FAIL (statico): LAB non eseguito'; exit 1 }
if ($SkipLab) { Write-Host 'ANAGRAFICHE_CHIAVI PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$ixDoc = [IO.File]::ReadAllText($ixDocPath, $utf8)
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-anachiavi-' + [Guid]::NewGuid().ToString('N'))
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
$labDb = 'keepstore_regorder_lab_20261025'
function Lab-Script([string]$k, [string]$db, [string]$acct, [string]$prefix = 'CHIAVI') {
    $src = if ($prefix -eq 'CHIAVI') { $doc } else { $ixDoc }
    $s = Get-Script $src $k $prefix
    $s = [regex]::Replace($s, "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $db + "';")
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = '" + $acct + "';")
}
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'ANAGRAFICHE_CHIAVI STOP: LAB non riconosciuto o non 8.4'; exit 1 }

$tipRow = "CONCAT_WS(',', id, COALESCE(CategorieId, 'N'), COALESCE(Codice, 'N'), COALESCE(Descrizione, 'N'), COALESCE(Abilitato, 'N'), COALESCE(Ordinamento, 'N'))"
$stateSql = @"
SET SESSION group_concat_max_len = 1000000;
SELECT CONCAT_WS('|',
  (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(',', r.TABLE_NAME, r.CONSTRAINT_NAME, r.REFERENCED_TABLE_NAME, r.DELETE_RULE, r.UPDATE_RULE) ORDER BY r.TABLE_NAME, r.CONSTRAINT_NAME SEPARATOR ';'), '-') FROM information_schema.REFERENTIAL_CONSTRAINTS r WHERE r.CONSTRAINT_SCHEMA = DATABASE() AND r.TABLE_NAME IN ('settori', 'categorie', 'tipologie', 'gruppi', 'sottogruppi')),
  (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '$bak'),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';')) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('settori', 'categorie', 'tipologie', 'gruppi', 'sottogruppi')),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, COALESCE(Codice, 'N'), COALESCE(Descrizione, 'N'), COALESCE(Abilitato, 'N'), COALESCE(Ordinamento, 'N'), COALESCE(Predefinito, 'N'), COALESCE(Img, 'N')) ORDER BY id SEPARATOR ';')) FROM settori),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, COALESCE(SettoriId, 'N'), COALESCE(Codice, 'N'), COALESCE(Descrizione, 'N'), COALESCE(Abilitato, 'N'), COALESCE(Ordinamento, 'N')) ORDER BY id SEPARATOR ';')) FROM categorie),
  (SELECT MD5(GROUP_CONCAT($tipRow ORDER BY id SEPARATOR ';')) FROM tipologie),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, COALESCE(CategorieId, 'N'), COALESCE(Codice, 'N'), COALESCE(Descrizione, 'N'), COALESCE(Abilitato, 'N'), COALESCE(Ordinamento, 'N'), COALESCE(IdPadre, 'N')) ORDER BY id SEPARATOR ';')) FROM gruppi),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, COALESCE(CategorieId, 'N'), COALESCE(Codice, 'N'), COALESCE(Descrizione, 'N'), COALESCE(Abilitato, 'N'), COALESCE(Ordinamento, 'N'), COALESCE(IdPadre, 'N')) ORDER BY id SEPARATOR ';')) FROM sottogruppi)
) AS ksval;
"@
function Get-State { return (Get-Value (Invoke-Sql $stateSql) 'ksval') }
function Get-Create {
    $o = Invoke-Sql "SHOW CREATE TABLE settori; SHOW CREATE TABLE categorie; SHOW CREATE TABLE tipologie; SHOW CREATE TABLE gruppi; SHOW CREATE TABLE sottogruppi;"
    return ([regex]::Replace($o, 'AUTO_INCREMENT=\d+ ', ''))
}
function Get-Fk { return (Get-Value (Invoke-Sql "SELECT COALESCE(GROUP_CONCAT(CONCAT(TABLE_NAME, '.', CONSTRAINT_NAME, '(', COLUMN_NAME, '->', REFERENCED_TABLE_NAME, ')') ORDER BY TABLE_NAME, CONSTRAINT_NAME SEPARATOR ' '), '-') AS ksval FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND REFERENCED_TABLE_NAME IS NOT NULL AND TABLE_NAME IN ('settori', 'categorie', 'tipologie', 'gruppi', 'sottogruppi');") 'ksval') }
$orfSql = "SET SESSION group_concat_max_len = 1000000; SELECT CONCAT(COUNT(*), ':', COALESCE(MD5(GROUP_CONCAT($tipRow ORDER BY id SEPARATOR ';')), '-')) AS ksval FROM {0} WHERE id IN (391, 392, 434);"
function Get-Orf([string]$table) { return (Get-Value (Invoke-Sql ($orfSql -f $table)) 'ksval') }
function Part([string]$st, [int[]]$idx) { $p = $st.Split('|'); return (@($idx | ForEach-Object { $p[$_] }) -join '|') }
function Confirm-Rollback { return ("SET @KeepStoreConfirmChiaviRollback = 1;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) }
$expected = 'categorie.FK_categorie_SettoriId(SettoriId->settori) gruppi.FK_gruppi_IdPadre(IdPadre->tipologie) sottogruppi.FK_sottogruppi_IdPadre(IdPadre->gruppi) tipologie.FK_tipologie_CategorieId(CategorieId->categorie)'

$pristine = Get-State
$pristineCreate = Get-Create
$orfStart = Get-Orf 'tipologie'
$startOk = ((Get-Fk) -eq '-') -and $orfStart.StartsWith('3:') -and $pristine.Split('|')[1] -eq '0'
Check $startOk 'L00 LAB di partenza: nessuna chiave sulla gerarchia, tre tipologie orfane, nessuna copia'
if (-not $startOk) { Write-Host 'ANAGRAFICHE_CHIAVI STOP: LAB non nello stato di partenza'; exit 1 }
$ixDone = $false
try {
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
    Check (-not $o.Contains('ANAGRAFICHE_CHIAVI_PREFLIGHT_OK')) 'L01 senza gli indici il preflight dice STOP'
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
    Check ($pristine -eq (Get-State) -and -not $o.Contains('ANAGRAFICHE_CHIAVI_FORWARD_OK')) 'L01 senza gli indici il forward non scrive'

    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab' 'INDICI') -Write
    $ixDone = $o.Contains('ANAGRAFICHE_INDICI_FORWARD_OK')
    if (-not $ixDone) { throw 'indici non creati sul LAB' }
    $base = Get-State
    $baseCreate = Get-Create

    $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_PREFLIGHT_OK') -and $base -eq (Get-State)) 'L02 preflight OK con gli indici e non scrive'
    foreach ($k in @('forward', 'rollback')) {
        [void](Invoke-Sql ("SET @KeepStoreConfirmChiaviRollback = 1;`n" + (Lab-Script $k 'taikun' 'ks_claude_lab')) -Write -Force)
        Check ($base -eq (Get-State)) ('L03 ' + $k + ' con database sbagliato in --force: nessuna scrittura')
        [void](Invoke-Sql ("SET @KeepStoreConfirmChiaviRollback = 1;`n" + (Lab-Script $k $labDb 'ks_taikun')) -Write -Force)
        Check ($base -eq (Get-State)) ('L04 ' + $k + ' con account sbagliato in --force: nessuna scrittura')
    }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    $sw.Stop()
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_FORWARD_OK')) ('L05 forward OK (' + $sw.ElapsedMilliseconds + ' ms compreso l''avvio del client)')
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_VERIFY_OK')) 'L06 verify OK'
    Check ((Get-Fk) -eq $expected) 'L07 quattro chiavi FK_ sulle colonne giuste'
    $after = Get-State
    Check ((Get-Orf 'tipologie') -eq '0:-' -and (Get-Orf $bak) -eq $orfStart -and (Part $after @(2, 3, 4, 6, 7)) -eq (Part $base @(2, 3, 4, 6, 7))) 'L08 orfane copiate identiche e tolte; altri dati e indici identici'

    $o = Invoke-Sql "START TRANSACTION; INSERT INTO gruppi (CategorieId, Codice, Descrizione, Abilitato, Ordinamento, IdPadre) VALUES ((SELECT MIN(id) FROM categorie), '', 'ks prova chiavi', 0, 0, -1); DELETE FROM settori WHERE id = (SELECT MIN(SettoriId) FROM categorie); ROLLBACK; SELECT 'fine' AS ksval;" -Write -Force
    Check ($o.Contains('ERROR 1452') -and $o.Contains('ERROR 1451') -and $after -eq (Get-State)) 'L09 le chiavi rifiutano un gruppo con -1 e la cancellazione di un settore usato'

    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_FORWARD_OK') -and $after -eq (Get-State)) 'L10 forward ripetuto: nessun cambio'
    $o = Invoke-Sql (Lab-Script 'rollback' $labDb 'ks_claude_lab') -Write -Force
    Check ($after -eq (Get-State) -and -not $o.Contains('ANAGRAFICHE_CHIAVI_ROLLBACK_OK')) 'L11 rollback senza conferma: STOP senza scritture'
    $o = Invoke-Sql (Confirm-Rollback) -Write
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_ROLLBACK_OK') -and $base -eq (Get-State) -and $baseCreate -eq (Get-Create)) 'L12 rollback OK: chiavi tolte, orfane rimesse, SHOW CREATE TABLE identico'

    # orfana usata da un gruppo: STOP senza scritture
    [void](Invoke-Sql "INSERT INTO gruppi (CategorieId, Codice, Descrizione, Abilitato, Ordinamento, IdPadre) VALUES (123, '', 'ks prova chiavi', 0, 0, 391); SELECT 'ok' AS ksval;" -Write)
    $mid = Get-State
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
    Check ($mid -eq (Get-State) -and -not $o.Contains('ANAGRAFICHE_CHIAVI_FORWARD_OK')) 'L13 tipologia orfana usata da un gruppo: STOP senza scritture'
    [void](Invoke-Sql "DELETE FROM gruppi WHERE Descrizione = 'ks prova chiavi'; SELECT 'ok' AS ksval;" -Write)

    # categoria con un settore inesistente: STOP senza scritture
    [void](Invoke-Sql "INSERT INTO categorie (SettoriId, Codice, Descrizione, Abilitato, Ordinamento) VALUES (999999, '', 'ks prova chiavi', 0, 0); SELECT 'ok' AS ksval;" -Write)
    $mid = Get-State
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
    Check ($mid -eq (Get-State) -and -not $o.Contains('ANAGRAFICHE_CHIAVI_FORWARD_OK')) 'L14 categoria con un settore inesistente: STOP senza scritture'
    [void](Invoke-Sql "DELETE FROM categorie WHERE Descrizione = 'ks prova chiavi'; SELECT 'ok' AS ksval;" -Write)
    Check ($base -eq (Get-State)) 'L14 prove tolte: dati come prima'

    # altro database di Enzo: una chiave equivalente con un altro nome esiste gia
    [void](Invoke-Sql "ALTER TABLE gruppi ADD CONSTRAINT ks_prova_fk_gruppi FOREIGN KEY (IdPadre) REFERENCES tipologie (id); SELECT 'ok' AS ksval;" -Write)
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    $fk = Get-Fk
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_FORWARD_OK') -and $fk.Contains('gruppi.ks_prova_fk_gruppi(IdPadre->tipologie)') -and -not $fk.Contains('FK_gruppi_IdPadre')) 'L15 chiave equivalente con altro nome: saltata'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_VERIFY_OK')) 'L15 verify OK con la chiave equivalente'
    $o = Invoke-Sql (Confirm-Rollback) -Write
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_ROLLBACK_OK') -and (Get-Fk) -eq 'gruppi.ks_prova_fk_gruppi(IdPadre->tipologie)' -and (Get-Orf 'tipologie') -eq $orfStart) 'L15 rollback lascia la chiave che non ha creato e rimette le orfane'
    [void](Invoke-Sql "ALTER TABLE gruppi DROP FOREIGN KEY ks_prova_fk_gruppi; SELECT 'ok' AS ksval;" -Write)

    # nome FK_ gia usato con un'altra definizione: STOP senza scritture
    [void](Invoke-Sql "ALTER TABLE gruppi ADD CONSTRAINT FK_gruppi_IdPadre FOREIGN KEY (IdPadre) REFERENCES tipologie (id) ON DELETE CASCADE; SELECT 'ok' AS ksval;" -Write)
    $mid = Get-State
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
    Check ($mid -eq (Get-State) -and -not $o.Contains('ANAGRAFICHE_CHIAVI_FORWARD_OK')) 'L16 nome FK_ con altra definizione: STOP senza scritture'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check (-not $o.Contains('ANAGRAFICHE_CHIAVI_VERIFY_OK')) 'L16 verify non OK'
    [void](Invoke-Sql (Confirm-Rollback) -Write -Force)
    Check ($mid -eq (Get-State)) 'L16 rollback non tocca la chiave con altra definizione'
    [void](Invoke-Sql "ALTER TABLE gruppi DROP FOREIGN KEY FK_gruppi_IdPadre; SELECT 'ok' AS ksval;" -Write)

    # tabella dei tag ritirata (rinominata, come su taikun dal 18/12/2026): il preflight non deve fallire
    [void](Invoke-Sql "RENAME TABLE articoli_tag TO ks_ritirato_articoli_tag; SELECT 'ok' AS ksval;" -Write)
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_PREFLIGHT_OK') -and -not $o.Contains('ERROR')) 'L19 tabella dei tag ritirata: preflight OK senza errori'
    # una tabella non elencata usa una tipologia orfana: STOP senza scritture
    [void](Invoke-Sql "CREATE TABLE ks_prova_chiavi_rif (id int NOT NULL PRIMARY KEY, TipologieId int NOT NULL); INSERT INTO ks_prova_chiavi_rif VALUES (1, 434); SELECT 'ok' AS ksval;" -Write)
    $mid = Get-State
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
    Check ($o.Contains("`t3`t1`t0`t0`t") -and $o.Contains('STOP: non procedere') -and -not $o.Contains('ERROR')) 'L19 preflight: TipologieOrfaneUsate = 1 per la tabella non elencata'
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
    Check ($mid -eq (Get-State) -and -not $o.Contains('ANAGRAFICHE_CHIAVI_FORWARD_OK') -and $o.Contains('KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE') -and -not ($o -match 'ERROR (?!1109 |1243 )\d+')) 'L19 tipologia orfana usata da una tabella non elencata: STOP della precondizione e nessuna scrittura'
    [void](Invoke-Sql "DROP TABLE ks_prova_chiavi_rif; SELECT 'ok' AS ksval;" -Write)
    # ciclo completo con la tabella dei tag ritirata (forma reale di taikun)
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_FORWARD_OK') -and (Get-Fk) -eq $expected) 'L19 forward OK con la tabella dei tag ritirata'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_VERIFY_OK')) 'L19 verify OK con la tabella dei tag ritirata'
    $o = Invoke-Sql (Confirm-Rollback) -Write
    Check ($o.Contains('ANAGRAFICHE_CHIAVI_ROLLBACK_OK') -and $base -eq (Get-State) -and $baseCreate -eq (Get-Create)) 'L19 rollback OK con la tabella dei tag ritirata: tutto come prima'
    [void](Invoke-Sql "RENAME TABLE ks_ritirato_articoli_tag TO articoli_tag; SELECT 'ok' AS ksval;" -Write)
} catch {
    Check $false ('ERRORE ' + $_.Exception.Message)
} finally {
    [void](Invoke-Sql "DROP TABLE IF EXISTS ks_prova_chiavi_rif; SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ritirato_articoli_tag') = 1 AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_tag') = 0, 'RENAME TABLE ks_ritirato_articoli_tag TO articoli_tag', 'SELECT 1'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st; SELECT 'ok' AS ksval;" -Write)
    if ((Get-State) -ne $pristine) {
        Write-Host '  ...  ripristino del LAB (prove e indici)'
        foreach ($n in ($fkNames + @('ks_prova_fk_gruppi'))) {
            $t = if ($n -eq 'ks_prova_fk_gruppi') { 'gruppi' } else { $n.Split('_')[1] }
            [void](Invoke-Sql ("SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = '" + $n + "') > 0, 'ALTER TABLE " + $t + " DROP FOREIGN KEY " + $n + "', 'SELECT 1'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st;") -Write)
        }
        [void](Invoke-Sql ("SET @ks_b = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '" + $bak + "');`nSET @ks_s = IF(@ks_b > 0, 'INSERT INTO tipologie SELECT b.* FROM " + $bak + " b WHERE NOT EXISTS (SELECT 1 FROM tipologie t WHERE t.id = b.id)', 'SELECT 1'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st;`nSET @ks_s = IF(@ks_b > 0, 'DROP TABLE " + $bak + "', 'SELECT 1'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st;") -Write)
        [void](Invoke-Sql "DELETE FROM gruppi WHERE Descrizione = 'ks prova chiavi'; DELETE FROM categorie WHERE Descrizione = 'ks prova chiavi'; SELECT 'ok' AS ksval;" -Write)
        if ($ixDone -or (Get-State) -ne $pristine) { [void](Invoke-Sql ("SET @KeepStoreConfirmIndiciRollback = 1;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab' 'INDICI')) -Write) }
    }
    Check ((Get-State) -eq $pristine -and (Get-Create) -eq $pristineCreate) 'L18 LAB come all''inizio (chiavi, indici, dati, SHOW CREATE TABLE)'
    Check ((Get-Value (Invoke-Sql "SELECT CONCAT(SUM(TABLE_NAME = 'articoli_tag'), ':', SUM(TABLE_NAME IN ('ks_ritirato_articoli_tag', 'ks_prova_chiavi_rif'))) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE();") 'ksval') -eq '1:0') 'L18 tabella dei tag al suo posto, nessuna tabella di prova'
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('ANAGRAFICHE_CHIAVI FAIL (LAB): ' + $labFails.Count); exit 1 }
Write-Host 'ANAGRAFICHE_CHIAVI PASS'
exit 0
