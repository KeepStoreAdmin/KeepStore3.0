[CmdletBinding()]
param([switch]$SkipLab, [switch]$NoStatic, [string]$DocPath, [string]$Root)

# GESTIONALE-ASSISTENZA-1A. Database dell'assistenza tecnica: colonne nuove di schedeinterventoin, tabelle schedeinterventopezzi, schedamodelli,
# schedalistino, schedatipobenevoci e schedaimpostazioni, codice di sblocco, prossimo numero, routine AssistenzaSalva (numero della scheda per azienda e anno), Newschedeinterventoin aggiornata.
# (A) regole statiche su docs/ASSISTENZA_DB_SCRIPTS.md, con mutanti.
# (B) LAB MySQL 8.4: forward, routine, numero, due postazioni insieme, richiesta ripetuta, modifica, due aziende, routine vecchie, rollback.
#     Schede di prova col nome "KSAT ...", tolte alla fine: il LAB torna com'era.
# -DocPath e -NoStatic servono alle mutazioni di comportamento. Solo ASCII. Mai segreti ne nomi di clienti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = if ($Root) { $Root } else { Split-Path -Parent $PSScriptRoot }
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\ASSISTENZA_DB_SCRIPTS.md' }
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'ASSISTENZA_DB FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$tag = '20261226_ASSISTENZA_DB_1A_'
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$conf = 'COALESCE(@KeepStoreConfirmAssistenzaRollback, 0) = 1'
$routines = 'AssistenzaSalva|Newschedeinterventoin|Modschedeinterventoin'
function Get-Script([string]$d, [string]$t, [string]$k) {
    $m = [regex]::Match($d, '(?s)## ' + $t + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}

# ---------------------------------------------------------------- (A) statico
function Test-Static([string]$d) {
    $fails = New-Object Collections.Generic.List[string]
    function T([bool]$ok, [string]$n) { if (-not $ok) { $fails.Add($n) } }
    foreach ($k in @('preflight', 'forward', 'routine', 'verify', 'rollback')) {
        $s = Get-Script $d $tag $k
        T ($null -ne $s) ('D01 script ' + $k)
        if ($null -eq $s) { continue }
        T ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';")) ('D02 parametri ' + $k)
        T ($s.Contains($guard) -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI')) ('D03 controllo ' + $k)
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        T (-not ($code -match '(?i)DEFINER|(^|\n)\s*USE\s')) ('D04 niente DEFINER e USE ' + $k)
        T (-not ($s -match '[^\x00-\x7F]')) ('D05 solo ASCII ' + $k)
        if ($k -eq 'forward' -or $k -eq 'routine' -or $k -eq 'rollback') { T ($code.Contains("'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');")) ('D06 sola lettura se non prescritto ' + $k) }
        $inBody = $false
        foreach ($line in ($code -split "`n")) {
            if ($line -eq 'DELIMITER $$') { $inBody = $true; if ($k -ne 'routine' -and $k -ne 'rollback') { $fails.Add('D07 corpo fuori posto ' + $k) }; continue }
            if ($line -eq 'DELIMITER ;') { $inBody = $false; continue }
            if ($inBody) { if ($line -match '--|/\*|#') { $fails.Add('D12 commento nel corpo ' + $k) }; continue }
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE|CALL)\s') {
                if (-not (($k -eq 'routine' -or $k -eq 'rollback') -and ($line -cmatch ('^DROP PROCEDURE IF EXISTS (' + $routines + ');$')))) { $fails.Add('D08 scrittura fuori da PREPARE ' + $k) }
            }
            if ($line -match "'(ALTER TABLE|CREATE TABLE|DROP TABLE|DELETE FROM|INSERT INTO|UPDATE) ") {
                $prefix = if ($k -eq 'rollback') { 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', IF(@ks_pre = 1, IF(' } else { 'SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, IF(' }
                if (-not $line.StartsWith($prefix)) { $fails.Add('D09 scrittura senza controllo ' + $k) }
            }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not ($code -match "(?i)'(ALTER TABLE|CREATE TABLE|DROP TABLE|DROP PROCEDURE|DELETE FROM|INSERT INTO|UPDATE \w+ SET) ")) ('D10 sola lettura ' + $k) }
    }
    $r = Get-Script $d $tag 'routine'
    if ($null -ne $r) {
        T ($r -match 'CREATE PROCEDURE AssistenzaSalva\(' -and $r -match 'OUT parRetVal int\)\nBEGIN') 'D20 un solo OUT, ultimo'
        T (([regex]::Match($r, '(?m)^CREATE PROCEDURE AssistenzaSalva\(.*$').Value -split ' OUT ').Count -eq 2) 'D21 un solo OUT'
        T ($r.Contains('SET TRANSACTION ISOLATION LEVEL READ COMMITTED;') -and $r.Contains('FOR UPDATE NOWAIT') -and -not ($r -match 'FOR UPDATE;')) 'D22 nessuna lettura col blocco che aspetta'
        $corpo = [regex]::Match($r, '(?s)CREATE PROCEDURE AssistenzaSalva\(.*?\nEND\$\$').Value
        T ($corpo.Length -gt 0 -and -not ($corpo -match '(?i)Password')) 'D23 il codice di sblocco non si scrive'
    }
    $f = Get-Script $d $tag 'forward'
    if ($null -ne $f) { T (-not ($f -match '(?i)MODIFY|CHANGE COLUMN|DROP COLUMN|schedatipobenevariante ')) 'D24 il forward non cambia colonne esistenti ne schedatipobenevariante' }
    return ,$fails
}
if (-not $NoStatic) {
    $f = Test-Static $doc
    if ($f.Count -gt 0) { $f | ForEach-Object { Write-Host ('  FAIL ' + $_) }; Write-Host ('ASSISTENZA_DB FAIL statico: ' + $f.Count); exit 1 }
    $mut = @(
        @('M1 controllo tolto da una scrittura', { param($x) $x.Replace('SET @ks_s = IF(' + $guard + ", IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0, 'ALTER TABLE", "SET @ks_s = IF(1 = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0, 'ALTER TABLE") }),
        @('M2 DEFINER', { param($x) $x.Replace('CREATE PROCEDURE AssistenzaSalva(', 'CREATE DEFINER=CURRENT_USER PROCEDURE AssistenzaSalva(') }),
        @('M3 lettura col blocco che aspetta', { param($x) $x.Replace('FOR UPDATE NOWAIT;', 'FOR UPDATE;') }),
        @('M4 scrittura diretta', { param($x) $x.Replace('-- PASSO 4, indici', "ALTER TABLE schedeinterventoin ADD INDEX idx_x (Marca);`n-- PASSO 4, indici") }),
        @('M5 codice di sblocco', { param($x) $x.Replace('OperatoriId, Privacy, Richiesta, Versione, ', 'OperatoriId, Privacy, Password, Richiesta, Versione, ') }))
    foreach ($m in $mut) { $md = & $m[1] $doc; if ($md -eq $doc -or (Test-Static $md).Count -eq 0) { Write-Host ('  FAIL mutante non visto: ' + $m[0]); exit 1 } }
    Write-Host ('  ok   statico: regole rispettate, ' + $mut.Count + ' mutanti visti')
}
if ($SkipLab) { Write-Host 'ASSISTENZA_DB PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$lucchetto = $null
for ($i = 0; $i -lt 180 -and $null -eq $lucchetto; $i++) {
    try { $lucchetto = [IO.File]::Open('C:\Temp\KeepStoreLabSiteTests.lock', [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) } catch { Start-Sleep -Seconds 10 }
}
if ($null -eq $lucchetto) { Write-Host 'ASSISTENZA_DB STOP: LAB occupato da un altra prova'; exit 1 }
$tmp = Join-Path $env:TEMP ('ks-assistenza-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$labFails = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name, [string]$visto = '') { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); if ($visto) { Write-Host ('       visto: ' + $visto.Substring(0, [Math]::Min(900, $visto.Length))) }; $labFails.Add($name) } }
function Get-SqlArgs([string]$sql, [switch]$Write, [switch]$Force) {
    $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
    $a = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $labSql, '-SqlFile', $f, '-MaxChars', '400000')
    if ($Write) { $a += '-Write' }
    if ($Force) { $a += '-Force' }
    return ,$a
}
function Invoke-Sql([string]$sql, [switch]$Write, [switch]$Force) { $a = Get-SqlArgs $sql -Write:$Write -Force:$Force; return (@($null | & powershell.exe @a) -join "`n") }
function Start-Insieme([string]$sql, [string]$file) {
    $a = (Get-SqlArgs $sql -Write -Force) + '-NoLabMutex'
    return (Start-Process powershell.exe -ArgumentList (@($a | ForEach-Object { '"' + $_ + '"' })) -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $tmp $file))
}
function Read-Uscita([string]$file) {
    for ($i = 0; $i -lt 40; $i++) { try { return [IO.File]::ReadAllText((Join-Path $tmp $file)) } catch { Start-Sleep -Milliseconds 500 } }
    return 'ERROR uscita non leggibile'
}
function Get-Value([string]$out, [string]$label) {
    $lines = $out -split "`n"
    for ($i = 0; $i -lt $lines.Count - 1; $i++) { if ($lines[$i].Trim() -eq $label) { return $lines[$i + 1].Trim() } }
    return ''
}
function Get-Errors([string]$out) { return (@([regex]::Matches($out, 'ERROR 1644 \(45000\) at line \d+: KEEPSTORE_ASSISTENZA_(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',') }
$labDb = 'keepstore_regorder_lab_20261025'
function Lab-Script([string]$k) {
    $s = [regex]::Replace((Get-Script $doc $tag $k), "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $labDb + "';")
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = 'ks_claude_lab';")
}
$confSql = "SET @KeepStoreConfirmAssistenzaRollback = 1;`n"
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'ASSISTENZA_DB STOP: LAB non riconosciuto o non 8.4'; $lucchetto.Dispose(); exit 1 }
$tabelle = "'schedeinterventoin', 'schedelavorazione', 'schedainterventoin_varianti', 'schedadocumenti', 'schedeinterventoout', 'tokencollaboratori', 'schedatipobenevariante', 'schedatipobene'"
$nuove = "'schedeinterventopezzi', 'schedamodelli', 'schedalistino', 'schedatipobenevoci', 'schedaimpostazioni'"
$stateSql = @"
SET SESSION group_concat_max_len = 1000000;
SET SESSION information_schema_stats_expiry = 0;
SELECT CONCAT_WS('|',
  (SELECT GROUP_CONCAT(CONCAT(TABLE_NAME, '=', COALESCE(AUTO_INCREMENT, 1)) ORDER BY TABLE_NAME SEPARATOR ',') FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ($tabelle)),
  (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ($nuove)),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, 'NULL'), COALESCE(COLLATION_NAME, '-')) ORDER BY TABLE_NAME, ORDINAL_POSITION SEPARATOR ';')) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ($tabelle)),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, INDEX_NAME, NON_UNIQUE, COLUMN_NAME) ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';')) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ($tabelle)),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', r.ROUTINE_NAME, r.SQL_MODE, SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256)) ORDER BY r.ROUTINE_NAME SEPARATOR ';')) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND (r.ROUTINE_NAME LIKE '%sched%' OR r.ROUTINE_NAME LIKE 'Assistenza%')),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', p.SPECIFIC_NAME, p.ORDINAL_POSITION, p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.SPECIFIC_NAME, p.ORDINAL_POSITION SEPARATOR ';')) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND (p.SPECIFIC_NAME LIKE '%schedeinterventoin%' OR p.SPECIFIC_NAME LIKE 'Assistenza%'))
) AS ksval;
CHECKSUM TABLE schedeinterventoin, schedelavorazione, schedainterventoin_varianti, schedadocumenti, schedeinterventoout, tokencollaboratori, schedatipobenevariante, schedatipobene;
"@
function Get-State {
    $o = Invoke-Sql $stateSql
    return ((Get-Value $o 'ksval') + '|' + (@([regex]::Matches($o, '(?m)^\S+\.(\w+)\t(\d+)\s*$') | ForEach-Object { $_.Groups[1].Value + ':' + $_.Groups[2].Value }) -join ','))
}
function U([int]$n) { return "'00000000-0000-4000-8000-0000000002" + $n.ToString('00') + "'" }
$ids = "SET @v = (SELECT MIN(id) FROM schedatipobenevariante);`nSET @tipo = (SELECT schedatipobeneid FROM schedatipobenevariante WHERE id = @v);`nSET @v2 = (SELECT MAX(id) FROM schedatipobenevariante WHERE schedatipobeneid = @tipo);`nSET @valtro = (SELECT MIN(id) FROM schedatipobenevariante WHERE schedatipobeneid <> @tipo);`nSET @az2 = (SELECT MAX(id) FROM aziende);`nSET @op = 10820;`n"
$due = "JSON_ARRAY(JSON_OBJECT('Descrizione', 'Notebook'), JSON_OBJECT('Descrizione', ' Alimentatore '))"
$rip = "JSON_ARRAY(JSON_OBJECT('VarianteId', @v, 'Prezzo', 100))"
function Salva([string]$id, [string]$vers, [string]$az, [string]$nome, [string]$rich, [string]$pezzi = $due, [string]$ripar = $rip, [string]$cell = "'333 000-0001'", [string]$tipo = '@tipo', [string]$accordo = '1', [string]$difetto = "'Schermo rotto'", [string]$sbt = 'NULL', [string]$sb = 'NULL') {
    return "CALL AssistenzaSalva($id, $vers, $az, @op, 0, $nome, $cell, NULL, NULL, $tipo, 0, 0, 'iPhone 13', ' ', $difetto, 'Graffi', 'Custodia', 'Copia dei dati', NULL, $accordo, 120, 20, DATE_ADD(CURDATE(), INTERVAL 400 DAY), 0, 90, 0, NULL, $pezzi, $ripar, $rich, $sbt, $sb, @n);`n"
}
$mie = "(SELECT id FROM (SELECT id FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %') ks)"
function Remove-TestData([string]$autoInc, [switch]$Figli, [switch]$Impostazioni) {
    $sql = "DELETE FROM schedelavorazione WHERE SchedaId IN $mie;`nDELETE FROM schedainterventoin_varianti WHERE schedeinterventoinid IN $mie;`n"
    if ($Figli) { $sql += "DELETE FROM schedeinterventopezzi WHERE SchedaId IN $mie OR SchedaId NOT IN (SELECT id FROM schedeinterventoin);`n" }
    if ($Impostazioni) { $sql += "DELETE FROM schedaimpostazioni;`n" }
    $sql += "DELETE FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %';`n"
    foreach ($p in ($autoInc -split ',')) { $kv = $p -split '='; if ($kv.Count -eq 2 -and $kv[1] -match '^\d+$' -and $kv[0] -match '^(schedeinterventoin|schedelavorazione|schedainterventoin_varianti)$') { $sql += 'ALTER TABLE ' + $kv[0] + ' AUTO_INCREMENT = ' + $kv[1] + ";`n" } }
    [void](Invoke-Sql ($sql + "SELECT 'ok' AS ksval;") -Write -Force)
}
$stopAcc = 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'
$stopPre = 'KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'
$fwd = Lab-Script 'forward'; $rtn = Lab-Script 'routine'; $rbk = $confSql + (Lab-Script 'rollback')
$anno = (Get-Date).Year
$state0 = Get-State
$parts0 = $state0 -split '\|'
$applicato = $false
try {
    $o = Invoke-Sql (Lab-Script 'preflight')
    Check ($o.Contains('ASSISTENZA_DB_PREFLIGHT_OK')) 'S01 preflight sul LAB di partenza' $o
    $o1 = Invoke-Sql (Get-Script $doc $tag 'forward') -Write -Force; $o2 = Invoke-Sql (Get-Script $doc $tag 'routine') -Write -Force; $o3 = Invoke-Sql ($confSql + (Get-Script $doc $tag 'rollback')) -Write -Force
    Check ($o1.Contains($stopAcc) -and $o2.Contains($stopAcc) -and $o3.Contains($stopAcc) -and $state0 -eq (Get-State)) 'S02 script non adattati (taikun, ks_taikun), in --force: nessuna scrittura' ($o1 + $o2)
    $o = Invoke-Sql $rtn -Write -Force
    Check ($o.Contains($stopPre) -and $state0 -eq (Get-State)) 'S03 routine prima del forward, in --force: nessuna scrittura' $o
    $applicato = $true
    $o = Invoke-Sql ($fwd + "`n" + $rtn) -Write
    Check ($o.Contains('ASSISTENZA_DB_FORWARD_OK') -and $o.Contains('ASSISTENZA_DB_ROUTINE_OK')) 'S04 forward e routine' $o
    $s1 = Get-State
    $o = Invoke-Sql ($fwd + "`n" + $rtn) -Write; $v = Invoke-Sql (Lab-Script 'verify')
    Check ($o.Contains('ASSISTENZA_DB_FORWARD_OK') -and $o.Contains('ASSISTENZA_DB_ROUTINE_OK') -and $v.Contains('ASSISTENZA_DB_VERIFY_OK') -and $s1 -eq (Get-State)) 'S05 ripetibile, verify OK' ($o + $v)
    $x = Get-Value (Invoke-Sql "SELECT CONCAT_WS('|', COUNT(*), SUM(IF(AnnoIntervento = YEAR(DataIngresso), 1, 0))) AS ksval FROM schedeinterventoin;") 'ksval'
    Check ($x -match '^(\d+)\|\1$') 'S06 le schede che c erano hanno l anno' $x

    $max0 = [int](Get-Value (Invoke-Sql "SELECT COALESCE(MAX(NumIntervento), 0) AS ksval FROM schedeinterventoin WHERE AziendeId = 1 AND AnnoIntervento = $anno;") 'ksval')
    $leggi = "SELECT CONCAT_WS('|', s.NumIntervento, s.AnnoIntervento, s.CellulareNorm, CHAR_LENGTH(s.NumUnivoco), s.Versione, COALESCE(s.Accessori, 'NULL'), COALESCE(s.Articolo, 'NULL'), COALESCE(s.Seriale1, 'NULL'), s.TipoAccordo, s.DataIngresso = CURDATE(), COALESCE(s.Password, 'NULL'), (SELECT GROUP_CONCAT(CONCAT(p.Progressivo, ':', p.Descrizione) ORDER BY p.Progressivo SEPARATOR ',') FROM schedeinterventopezzi p WHERE p.SchedaId = s.id), (SELECT GROUP_CONCAT(CONCAT_WS(':', v.Schedatipobenevarianteid = @v, v.PrezzoManualeIvato, v.PrezzoManuale < v.PrezzoManualeIvato) SEPARATOR ',') FROM schedainterventoin_varianti v WHERE v.schedeinterventoinid = s.id), (SELECT GROUP_CONCAT(l.StatoInterventoId SEPARATOR ',') FROM schedelavorazione l WHERE l.SchedaId = s.id)) AS ksval FROM schedeinterventoin s WHERE s.id = @n;"
    $o = Invoke-Sql ($ids + (Salva '0' 'NULL' '1' "' KSAT Uno '" (U 1)) + $leggi) -Write -Force
    $x = Get-Value $o 'ksval'
    Check ($x -eq (($max0 + 1).ToString() + "|$anno|3330000001|8|0|Custodia|iPhone 13|NULL|1|1|NULL|1:Notebook,2:Alimentatore|1:100.000:1|-1")) 'N01 prima accettazione: numero successivo, anno, pezzi, riparazione, stato di apertura, nessun codice di sblocco' ($x + ' ' + $o)
    $o = Invoke-Sql ($ids + (Salva '0' 'NULL' '1' "'KSAT Uno'" (U 1)) + "SET @a = @n;`n" + (Salva '0' 'NULL' '1' "'KSAT Altro'" (U 1)) + "SELECT CONCAT_WS('|', @a = (SELECT id FROM schedeinterventoin WHERE Richiesta = $(U 1)), (SELECT COUNT(*) FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %'), (SELECT COUNT(*) FROM schedeinterventopezzi WHERE SchedaId = @a), (SELECT COUNT(*) FROM schedainterventoin_varianti WHERE schedeinterventoinid = @a), (SELECT COUNT(*) FROM schedelavorazione WHERE SchedaId = @a)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '1|1|2|1|1 RICHIESTA_GIA_USATA') 'N02 stessa richiesta due volte: una scheda sola, figli non raddoppiati; con altri dati rifiuta' $x
    $casi = (Salva '0' 'NULL' '1' "' '" (U 2)) + (Salva '0' 'NULL' '1' "'KSAT x'" (U 2) $due $rip 'NULL') + (Salva '0' 'NULL' '1' "'KSAT x'" (U 2) $due $rip "'1'" '-5') + (Salva '0' 'NULL' '1' "'KSAT x'" (U 2) $due $rip "'1'" '@tipo' '9') +
        (Salva '0' 'NULL' '1' "'KSAT x'" (U 2) $due 'NULL' "'1'" '@tipo' '1' "' '") + (Salva '0' 'NULL' '1' "'KSAT x'" (U 2) "JSON_ARRAY(JSON_OBJECT('Descrizione', ' '))") + (Salva '0' 'NULL' '1' "'KSAT x'" (U 2) $due "JSON_ARRAY(JSON_OBJECT('VarianteId', @valtro))") +
        (Salva '0' 'NULL' '1' "'KSAT x'" (U 2) $due "JSON_ARRAY(JSON_OBJECT('VarianteId', @v), JSON_OBJECT('VarianteId', @v))") + (Salva '0' 'NULL' '1' "'KSAT x'" (U 2) "'{'") + (Salva '0' 'NULL' '-3' "'KSAT x'" (U 2)) + (Salva '0' 'NULL' '1' "'KSAT x'" "'corta'")
    $o = Invoke-Sql ($ids + $casi + "SELECT COUNT(*) AS ksval FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %';") -Write -Force
    $x = (Get-Errors $o) + ' ' + (Get-Value $o 'ksval')
    Check ($x -eq 'MANCA_IL_NOME,MANCA_UN_RECAPITO,TIPO_NON_VALIDO,ACCORDO_NON_VALIDO,MANCA_IL_DIFETTO,PEZZO_SENZA_NOME,RIPARAZIONE_NON_VALIDA,RIPARAZIONE_NON_VALIDA,ELENCHI_NON_VALIDI,AZIENDA_NON_VALIDA,RICHIESTA_NON_VALIDA 1') 'N03 dati mancanti o sbagliati: undici rifiuti, niente scritto' $x
    $o = Invoke-Sql ($ids + (Salva '0' 'NULL' '1' "'KSAT Solo difetto'" (U 3) 'NULL' 'NULL') + "SELECT CONCAT_WS('|', (SELECT NumIntervento FROM schedeinterventoin WHERE id = @n), (SELECT COUNT(*) FROM schedeinterventopezzi WHERE SchedaId = @n), (SELECT COUNT(*) FROM schedainterventoin_varianti WHERE schedeinterventoinid = @n)) AS ksval;") -Write -Force
    $x = Get-Value $o 'ksval'
    Check ($x -eq (($max0 + 2).ToString() + '|0|0')) 'N04 accettazione minima, senza pezzi ne riparazioni dal listino' ($x + $o)

    $az2 = Get-Value (Invoke-Sql "SELECT CONCAT_WS('|', MAX(id), (SELECT COUNT(*) FROM schedeinterventoin WHERE AziendeId = (SELECT MAX(id) FROM aziende))) AS ksval FROM aziende;") 'ksval'
    if ($az2 -notmatch '^[2-9]\d*\|0$') { Check $false 'N05 serve una seconda azienda senza schede' $az2 } else {
        $t0 = [long](Get-Value (Invoke-Sql 'SELECT UNIX_TIMESTAMP() + 15 AS ksval;') 'ksval')
        $procs = @(foreach ($k in 0, 1) {
            $sql = $ids + "DO SLEEP(GREATEST(0, $t0 - UNIX_TIMESTAMP(NOW(3))));`n"
            for ($j = 0; $j -lt 20; $j++) { $sql += (Salva '0' 'NULL' '@az2' "'KSAT Insieme'" (U (10 + $k * 20 + $j)) 'NULL') }
            Start-Insieme ($sql + "SELECT 'fatto' AS ksval;") "due$k.txt"
        })
        $procs | Wait-Process -Timeout 120
        $out = (@(0, 1) | ForEach-Object { (Read-Uscita "due$_.txt") }) -join "`n"
        $o = Invoke-Sql ("SELECT CONCAT_WS('|', COUNT(*), COUNT(DISTINCT NumIntervento), MIN(NumIntervento), MAX(NumIntervento), COUNT(DISTINCT NumUnivoco), TIMESTAMPDIFF(SECOND, MIN(l.Data), MAX(l.Data)) < 10) AS ksval FROM schedeinterventoin s JOIN schedelavorazione l ON l.SchedaId = s.id WHERE s.AziendeId = (SELECT MAX(id) FROM aziende) AND s.AnnoIntervento = $anno;")
        $x = (Get-Value $o 'ksval') + ' ' + ([regex]::Matches($out, 'ERROR').Count) + ' ' + ([regex]::Matches($out, 'fatto').Count)
        Check ($x -eq '40|40|1|40|40|1 0 2') 'N05 due postazioni davvero insieme su un azienda senza schede: 40 numeri da 1 a 40, nessun doppio, nessun errore' ($x + ' ' + $out.Substring(0, [Math]::Min(400, $out.Length)))

        $t0 = [long](Get-Value (Invoke-Sql 'SELECT UNIX_TIMESTAMP() + 15 AS ksval;') 'ksval')
        $p = Start-Insieme ("DO SLEEP(GREATEST(0, $t0 - UNIX_TIMESTAMP(NOW(3))));`nSTART TRANSACTION;`nINSERT INTO schedeinterventoin (AziendeId, NumIntervento, AnnoIntervento, DataIngresso, Nominativo) SELECT MAX(id), 41, $anno, CURDATE(), 'KSAT in corso' FROM aziende;`nDO SLEEP(4);`nCOMMIT;`nSELECT 'fatto' AS ksval;") 'corso.txt'
        $o = Invoke-Sql ($ids + "DO SLEEP(GREATEST(0, $t0 + 1.5 - UNIX_TIMESTAMP(NOW(3))));`nSET @t = NOW(3);`n" + (Salva '0' 'NULL' '@az2' "'KSAT Dopo'" (U 60) 'NULL') + "SET @m = TIMESTAMPDIFF(MICROSECOND, @t, NOW(3));`n" + (Salva '0' 'NULL' '@az2' "'KSAT Dopo'" (U 61) 'NULL') +
            "SELECT CONCAT_WS('|', COUNT(*), COUNT(DISTINCT NumIntervento), MAX(NumIntervento), @m > 1000000, @@innodb_lock_wait_timeout) AS ksval FROM schedeinterventoin WHERE AziendeId = @az2 AND AnnoIntervento = $anno;") -Write -Force
        $p | Wait-Process -Timeout 90
        $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o) + ' ' + ([regex]::Matches((Read-Uscita 'corso.txt'), 'ERROR').Count)
        Check ($x -eq '43|43|43|1|50  0') 'N05b numero preso da un salvataggio ancora in corso: aspetta, riprova da sola e prende il successivo' $x
    }
    $o = Invoke-Sql ("INSERT INTO schedeinterventoin (AziendeId, NumIntervento, AnnoIntervento, DataIngresso, Nominativo) VALUES (1, " + ($max0 + 1) + ", $anno, CURDATE(), 'KSAT doppio');`nSELECT COUNT(*) AS ksval FROM schedeinterventoin WHERE Nominativo = 'KSAT doppio';") -Write -Force
    Check ($o.Contains('ERROR 1062') -and (Get-Value $o 'ksval') -eq '0') 'N06 numero doppio scritto a mano: il database lo rifiuta' $o

    $sel = "SET @a = (SELECT id FROM schedeinterventoin WHERE Richiesta = $(U 1));`n"
    $o = Invoke-Sql ($ids + $sel + (Salva '@a' '0' '1' "'KSAT Uno bis'" 'NULL' "JSON_ARRAY(JSON_OBJECT('Descrizione', 'Tablet'))" "JSON_ARRAY(JSON_OBJECT('VarianteId', @v2, 'Prezzo', 55.5))") + (Salva '@a' '0' '1' "'KSAT Uno ter'" 'NULL') + (Salva '@a' '1' '@az2' "'KSAT Uno ter'" 'NULL') +
        "SELECT CONCAT_WS('|', s.Nominativo, s.Versione, s.NumIntervento, (SELECT GROUP_CONCAT(CONCAT(p.Progressivo, ':', p.Descrizione)) FROM schedeinterventopezzi p WHERE p.SchedaId = s.id), (SELECT GROUP_CONCAT(v.PrezzoManualeIvato) FROM schedainterventoin_varianti v WHERE v.schedeinterventoinid = s.id), (SELECT COUNT(*) FROM schedelavorazione l WHERE l.SchedaId = s.id)) AS ksval FROM schedeinterventoin s WHERE s.id = @a;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq ('KSAT Uno bis|1|' + ($max0 + 1) + '|1:Tablet|55.500|1 SCHEDA_CAMBIATA,INESISTENTE')) 'N07 modifica: stesso numero, pezzi e riparazioni sostituiti; versione vecchia o altra azienda rifiutate' $x
    $t0 = [long](Get-Value (Invoke-Sql 'SELECT UNIX_TIMESTAMP() + 15 AS ksval;') 'ksval')
    $p = Start-Insieme ($sel + "DO SLEEP(GREATEST(0, $t0 - UNIX_TIMESTAMP(NOW(3))));`nSTART TRANSACTION;`nSELECT id FROM schedeinterventoin WHERE id = @a FOR UPDATE;`nDO SLEEP(6);`nROLLBACK;`nSELECT 'fatto' AS ksval;") 'blocco.txt'
    $o = Invoke-Sql ($ids + $sel + "DO SLEEP(GREATEST(0, $t0 + 2 - UNIX_TIMESTAMP(NOW(3))));`nSET @t = NOW(3);`n" + (Salva '@a' '1' '1' "'KSAT Uno quater'" 'NULL') + "SELECT CONCAT_WS('|', Nominativo, Versione, @@innodb_lock_wait_timeout, TIMESTAMPDIFF(MICROSECOND, @t, NOW(3)) < 2000000) AS ksval FROM schedeinterventoin WHERE id = @a;") -Write -Force
    $p | Wait-Process -Timeout 90
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq 'KSAT Uno bis|1|50|1 OCCUPATA_RIPROVARE') 'N08 scheda tenuta da un altro: risposta subito, niente attesa, attesa della sessione rimessa a posto' $x
    $o = Invoke-Sql ($ids + $sel + "INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, OperatoriId) SELECT @a, -2, @op FROM DUAL WHERE @a IS NOT NULL;`n" + (Salva '@a' '1' '1' "'KSAT Uno quater'" 'NULL') + "DELETE FROM schedelavorazione WHERE SchedaId = @a AND StatoInterventoId = -2;`nUPDATE schedeinterventopezzi SET Reso = 1 WHERE SchedaId = @a;`n" + (Salva '@a' '1' '1' "'KSAT Uno quater'" 'NULL') + "UPDATE schedeinterventopezzi SET Reso = 0 WHERE SchedaId = @a;`nSELECT Nominativo AS ksval FROM schedeinterventoin WHERE id = @a;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq 'KSAT Uno bis GIA_CONSEGNATA,PEZZI_GIA_RESI') 'N09 scheda consegnata o con pezzi gia resi: non si modifica' $x

    $o = Invoke-Sql ($ids + $sel + "CALL GetNextIntervento($anno, @nx);`nCALL Newschedeinterventoin(1, 'ksat0001', @nx, CURDATE(), NULL, 0, 10820, 'KSAT Vecchio programma', NULL, NULL, '333 9', 0, NULL, NULL, NULL, 0, NULL, 0, NULL, @tipo, NULL, 'x', NULL, NULL, NULL, NULL, NULL, 'difetto', NULL, NULL, 0, 0, 0, 0, 1, NULL, @nv);`nCALL GetSchedeConStato($anno);`nSELECT CONCAT_WS('|', @nx, NumIntervento, AnnoIntervento, CellulareNorm) AS ksval FROM schedeinterventoin WHERE id = @nv;") -Write -Force
    $x = Get-Value $o 'ksval'
    Check ($x -match ('^(\d+)\|\1\|' + $anno + '\|3339$') -and $o.Contains('KSAT Uno bis') -and -not $o.Contains('ERROR')) 'N10 programma vecchio sullo schema nuovo: numero, anno, elenco per stato' $x

    $o = Invoke-Sql ($ids + "DELIMITER `$`$`nCREATE TRIGGER ksat_pezzi_stop BEFORE INSERT ON schedeinterventopezzi FOR EACH ROW BEGIN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KSAT_STOP'; END`$`$`nDELIMITER ;`n" + (Salva '0' 'NULL' '1' "'KSAT A meta'" (U 70)) + "DROP TRIGGER IF EXISTS ksat_pezzi_stop;`nSELECT CONCAT_WS('|', (SELECT COUNT(*) FROM schedeinterventoin WHERE Richiesta = $(U 70)), (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME = 'ksat_pezzi_stop'), @@innodb_lock_wait_timeout) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + ([regex]::Matches($o, 'KSAT_STOP').Count)
    Check ($x -eq '0|0|50 1') 'N11 errore mentre si scrivono i pezzi: della scheda non resta niente' $x

    $o = Invoke-Sql ($ids + (Salva '0' 'NULL' '1' "CONCAT('KSAT ', CONVERT(0xC898 USING utf8mb4), 'tefan')" (U 71) 'NULL') + "SET @a = @n;`n" + (Salva '0' 'NULL' '1' "CONCAT('KSAT ', CONVERT(0xC898 USING utf8mb4), 'tefan')" (U 71) 'NULL') + "SELECT CONCAT_WS('|', @a = @n, @a > 0, (SELECT Nominativo FROM schedeinterventoin WHERE id = @a)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o) + ' ' + ([regex]::Matches($o, 'ERROR').Count)
    Check ($x -eq '1|1|KSAT ?tefan  0') 'N12 nome con una lettera che la tabella non sa scrivere: si salva lo stesso, e il salvataggio ripetuto rende la stessa scheda' $x
    $o = Invoke-Sql ($ids + "SET @a = (SELECT id FROM schedeinterventoin WHERE Richiesta = $(U 3));`nSET @vv = (SELECT Versione FROM schedeinterventoin WHERE id = @a);`nCALL Modschedeinterventoin(1, (SELECT NumUnivoco FROM (SELECT NumUnivoco FROM schedeinterventoin WHERE id = @a) k), (SELECT NumIntervento FROM (SELECT NumIntervento FROM schedeinterventoin WHERE id = @a) k), CURDATE(), NULL, 0, 10820, 'KSAT Solo difetto', NULL, NULL, '333 77', 0, NULL, NULL, NULL, 0, NULL, 0, NULL, @tipo, NULL, 'x', NULL, NULL, NULL, NULL, NULL, 'difetto', NULL, NULL, 0, 0, 0, 0, 1, NULL, @a, @nv);`n" + (Salva '@a' '@vv' '1' "'KSAT Solo difetto due'" 'NULL' 'NULL' 'NULL') + "CALL Newschedainterventoin_varianti(@a, @tipo, 'KSAT riparazione a mano', 10, 12.2, 22, @nv2);`nCALL GetVariantiCustom(@a);`nSELECT CONCAT_WS('|', Nominativo, Versione - @vv, CellulareNorm, AnnoIntervento) AS ksval FROM schedeinterventoin WHERE id = @a;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o) + ' ' + $o.Contains('KSAT riparazione a mano')
    Check ($x -eq "KSAT Solo difetto|1|33377|$anno SCHEDA_CAMBIATA True") 'N13 scheda cambiata dal programma vecchio: il nuovo se ne accorge; le riparazioni del vecchio si rileggono' $x

    $sb = "SELECT CONCAT_WS('|', SbloccoTipo, COALESCE(SbloccoCifrato, 'NULL'), Versione) AS ksval FROM schedeinterventoin WHERE id = @a;`n"
    $o = Invoke-Sql ($ids + (Salva '0' 'NULL' '1' "'KSAT Sblocco'" (U 80) 'NULL' 'NULL' -sbt '1' -sb "' KS1:QUJD '") + "SET @a = @n;`n" + $sb + (Salva '@a' '0' '1' "'KSAT Sblocco'" 'NULL' 'NULL' 'NULL') + $sb + (Salva '@a' '1' '1' "'KSAT Sblocco'" 'NULL' 'NULL' 'NULL' -sbt '2' -sb "'KS1:REVG'") + $sb + (Salva '@a' '2' '1' "'KSAT Sblocco'" 'NULL' 'NULL' 'NULL' -sbt '0' -sb "'KS1:REVG'") + $sb +
        (Salva '@a' '3' '1' "'KSAT Sblocco'" 'NULL' 'NULL' 'NULL' -sbt '5' -sb "'x'") + (Salva '@a' '3' '1' "'KSAT Sblocco'" 'NULL' 'NULL' 'NULL' -sbt '2' -sb "' '") + (Salva '0' 'NULL' '1' "'KSAT Senza'" (U 81) 'NULL' 'NULL') + "SET @a = @n;`n" + $sb) -Write -Force
    $x = (@([regex]::Matches($o, '(?m)^ksval\r?\n(.+)$') | ForEach-Object { $_.Groups[1].Value.Trim() }) -join ' ') + ' ' + (Get-Errors $o)
    Check ($x -eq '1|KS1:QUJD|0 1|KS1:QUJD|1 2|KS1:REVG|2 0|NULL|3 0|NULL|0 SBLOCCO_NON_VALIDO,SBLOCCO_NON_VALIDO') 'N14 codice di sblocco: scritto, lasciato com e se non indicato, cambiato, tolto; valori sbagliati rifiutati' $x
    if ($az2 -match '^[2-9]\d*\|0$') {
        $imp = "INSERT INTO schedaimpostazioni (AziendeId, NomeComputer, Chiave, Valore) VALUES (@az2, '', 'ProssimoNumero$anno', '500') ON DUPLICATE KEY UPDATE Valore = "
        $num = "SELECT NumIntervento INTO @q FROM schedeinterventoin WHERE id = @n;`nSET @tutti = CONCAT_WS(',', @tutti, @q);`n"
        $o = Invoke-Sql ($ids + "SET @tutti = NULL;`n" + $imp + "'500';`n" + (Salva '0' 'NULL' '@az2' "'KSAT Soglia'" (U 82) 'NULL') + $num + (Salva '0' 'NULL' '@az2' "'KSAT Soglia'" (U 83) 'NULL') + $num + $imp + "'10';`n" + (Salva '0' 'NULL' '@az2' "'KSAT Soglia'" (U 84) 'NULL') + $num + $imp + "'abc';`n" + (Salva '0' 'NULL' '@az2' "'KSAT Soglia'" (U 85) 'NULL') + $num +
            "INSERT INTO schedaimpostazioni (AziendeId, NomeComputer, Chiave, Valore) VALUES (1, '', 'ProssimoNumero$anno', '900'), (@az2, 'PC1', 'ProssimoNumero$anno', '800'), (@az2, '', 'ProssimoNumero$($anno + 1)', '700');`n" + (Salva '0' 'NULL' '@az2' "'KSAT Soglia'" (U 86) 'NULL') + $num + "DELETE FROM schedaimpostazioni WHERE AziendeId = 1;`nSELECT @tutti AS ksval;") -Write -Force
        $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
        Check ($x -eq '500,501,502,503,504 ') 'N15 prossimo numero dalle impostazioni: parte dalla soglia, poi prosegue; soglia piu bassa, non numerica, di un altra azienda, di una postazione o di un altro anno non contano' $x
    }

    $s3 = Get-State
    $o = Invoke-Sql $rbk -Write -Force
    Check ($o.Contains($stopPre) -and $s3 -eq (Get-State)) 'B01 rollback con schede del programma nuovo, in --force: nessuna scrittura' $o
    $o = Invoke-Sql (Lab-Script 'rollback') -Write -Force
    Check ($o.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and $s3 -eq (Get-State)) 'B02 rollback senza conferma, in --force: nessuna scrittura' $o
} catch {
    Write-Host ('  FAIL prova interrotta: ' + $_.Exception.Message); $labFails.Add('prova interrotta')
} finally {
    if ($applicato) {
        [void](Invoke-Sql "DROP TRIGGER IF EXISTS ksat_pezzi_stop;`nSELECT 'ok' AS ksval;" -Write -Force)
        Remove-TestData $parts0[0] -Figli -Impostazioni
        $s4 = Get-State
        [void](Invoke-Sql "INSERT INTO schedaimpostazioni (AziendeId, NomeComputer, Chiave, Valore) VALUES (1, '', 'KSAT', 'x');`nSELECT 'ok' AS ksval;" -Write -Force)
        $o = Invoke-Sql $rbk -Write -Force
        [void](Invoke-Sql "DELETE FROM schedaimpostazioni;`nALTER TABLE schedaimpostazioni AUTO_INCREMENT = 1;`nSELECT 'ok' AS ksval;" -Write -Force)
        Check ($o.Contains($stopPre) -and $s4 -eq (Get-State)) 'B01b rollback con sole impostazioni scritte, in --force: nessuna scrittura' $o
        $o = Invoke-Sql $rbk -Write
        Check ($o.Contains('ASSISTENZA_DB_ROLLBACK_OK')) 'B03 rollback OK' $o
        Remove-TestData $parts0[0]
    }
    $end = Get-State
    Check ($state0 -eq $end) 'Z01 LAB identico a prima: colonne, indici, routine, parametri, dati, contatori'
    if ($state0 -ne $end) { Write-Host ('       prima: ' + $state0); Write-Host ('       dopo:  ' + $end) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    $lucchetto.Dispose()
}
if ($labFails.Count -gt 0) { Write-Host ('ASSISTENZA_DB FAIL: ' + $labFails.Count); exit 1 }
Write-Host 'ASSISTENZA_DB PASS'
exit 0
