[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [switch]$NoStatic, [string]$DocPath)

# GESTIONALE-COSTI-ARTICOLI-1A. Routine AggiornaCostiArticoli con la stessa regola a 1 mese della funzione delle statistiche.
# (A) script del documento docs/COSTI_ARTICOLI_DB_SCRIPTS.md: parametri, controllo esatto, sola lettura prima di DROP e CREATE, niente DEFINER.
# (B) LAB MySQL 8.4: parametri sbagliati in --force = nessuna scrittura; regola su dati di prova con valori scritti a mano; confronto con la
#     funzione delle statistiche su TUTTI gli articoli; distinta su due livelli; errore a meta e transazione aperta; modo SQL conservato; rollback.
#     Istantanea unica prima del primo giro, su tutte le colonne delle tabelle toccate (articoli.Visite a parte: la scrive il sito); i costi
#     tornano da una copia della tabella. Dati di prova: articoli col codice KSCA-.
# -DocPath e -NoStatic servono alle mutazioni di comportamento. Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\COSTI_ARTICOLI_DB_SCRIPTS.md' }
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'COSTI_ARTICOLI_DB FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$conf = 'COALESCE(@KeepStoreConfirmCostiArticoliRollback, 0) = 1'
$rw = ", 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');"
$names = @('preflight', 'routine', 'verify', 'rollback')
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261224_COSTI_ARTICOLI_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}

# ---------------------------------------------------------------- (A) statico
function Test-Static([string]$d) {
    $fails = New-Object Collections.Generic.List[string]
    function T([bool]$ok, [string]$n) { if (-not $ok) { $fails.Add($n) } }
    foreach ($k in $names) {
        $s = Get-Script $d $k
        T ($null -ne $s) ('D01 script ' + $k)
        if ($null -eq $s) { continue }
        T ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';")) ('D02 parametri ' + $k)
        T ($s.Contains($guard) -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI')) ('D03 controllo ' + $k)
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        T (-not ($code -match '(?i)DEFINER|(^|\n)\s*USE\s|CREATE\s+(TABLE|VIEW|FUNCTION|TRIGGER|EVENT)|ALTER\s+TABLE')) ('D04 niente DEFINER, USE o altri oggetti ' + $k)
        T (-not ($s -match '[^\x00-\x7F]')) ('D05 solo ASCII ' + $k)
        $drop = $s.IndexOf('DROP PROCEDURE')
        if ($k -eq 'preflight' -or $k -eq 'verify') { T ($drop -lt 0 -and -not $s.Contains('READ WRITE')) ('D06 sola lettura ' + $k) }
        else {
            $c = if ($k -eq 'rollback') { $guard + ' AND ' + $conf } else { $guard }
            $a = $s.IndexOf('SET @ks_s = IF(' + $c + $rw); $b = $s.IndexOf('SET @ks_s = IF(' + $c + ' AND @ks_pre = 1' + $rw)
            T ($a -ge 0 -and $b -gt $a -and $drop -gt $b) ('D07 sola lettura prima di DROP ' + $k)
            T ($s.IndexOf('SET SESSION sql_mode = @ks_modo;') -gt 0 -and $s.IndexOf('SET SESSION sql_mode = @ks_modo;') -lt $drop) ('D08 modo SQL conservato ' + $k)
            T ([regex]::Matches($s, 'DROP PROCEDURE|CREATE PROCEDURE').Count -eq 2) ('D09 una sola routine ' + $k)
        }
    }
    return ,$fails
}
if (-not $NoStatic) {
    $f = Test-Static $doc
    if ($f.Count -gt 0) { Write-Host ('COSTI_ARTICOLI_DB FAIL (statico): ' + ($f -join ', ')); exit 1 }
    Write-Host '  ok   statico'
    if (-not $SkipMutants) {
        $mutants = @(
            @{ Id = 'M01 account non controllato'; Old = "SET @ks_account_atteso = 'ks_taikun';"; New = "SET @ks_account_atteso = 'ADMINROOT';" },
            @{ Id = 'M02 DROP senza sola lettura'; Old = ' AND @ks_pre = 1' + $rw; New = ' AND @ks_pre = 1, ''SET SESSION TRANSACTION READ WRITE'', ''SET SESSION TRANSACTION READ WRITE'');' },
            @{ Id = 'M03 modo SQL fisso'; Old = 'SET SESSION sql_mode = @ks_modo;'; New = "SET SESSION sql_mode = '';" },
            @{ Id = 'M04 DEFINER'; Old = 'CREATE PROCEDURE Aggiorna'; New = 'CREATE DEFINER=CURRENT_USER PROCEDURE Aggiorna' })
        $alive = @($mutants | Where-Object { -not $doc.Contains($_.Old) -or (Test-Static ($doc.Replace($_.Old, $_.New))).Count -eq 0 } | ForEach-Object { $_.Id })
        if ($alive.Count -gt 0) { Write-Host ('COSTI_ARTICOLI_DB FAIL mutanti sopravvissuti: ' + ($alive -join ', ')); exit 1 }
        Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
    }
}
if ($SkipLab) { Write-Host 'COSTI_ARTICOLI_DB PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-costi-' + [Guid]::NewGuid().ToString('N'))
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
$labAcct = 'ks_claude_lab'
function Lab-Script([string]$k, [string]$db, [string]$acct) {
    return (Get-Script $doc $k).Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = '" + $db + "';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = '" + $acct + "';")
}
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'COSTI_ARTICOLI_DB STOP: LAB non riconosciuto o non 8.4'; exit 1 }

# istantanea: ogni colonna di ogni riga (tranne articoli.Visite), contatori, routine, trigger
$tables = @('articoli', 'articoli_costi', 'articoli_padcom', 'articoli_distinta', 'articoli_giacenze', 'articoli_listini', 'documenti', 'documentirighe', 'documentidestinazioni', 'triggerstatus')
$inT = "('" + ($tables -join "','") + "')"
$stateSql = "SET SESSION group_concat_max_len = 1000000;`nSET SESSION information_schema_stats_expiry = 0;`n"
foreach ($t in $tables) {
    $stateSql += "SET @c = (SELECT GROUP_CONCAT(CONCAT('COALESCE(CAST(``', COLUMN_NAME, '`` AS BINARY), 0x00FF00)') ORDER BY ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '$t' AND NOT (TABLE_NAME = 'articoli' AND COLUMN_NAME = 'Visite'));`n"
    $stateSql += "SET @q = CONCAT('SELECT CONCAT_WS('':'', COUNT(*), COALESCE(SUM(CRC32(CONCAT_WS(0x01, ', @c, '))), 0), COALESCE(BIT_XOR(CRC32(CONCAT_WS(0x02, ', @c, '))), 0)) AS s_$t FROM $t');`nPREPARE s FROM @q; EXECUTE s; DEALLOCATE PREPARE s;`n"
}
$stateSql += "SELECT GROUP_CONCAT(CONCAT(TABLE_NAME, '=', AUTO_INCREMENT) ORDER BY TABLE_NAME SEPARATOR ',') AS s_auto FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN $inT AND AUTO_INCREMENT IS NOT NULL;`n"
$stateSql += "SELECT CONCAT_WS('|', (SELECT GROUP_CONCAT(CONCAT_WS(',', ROUTINE_NAME, SQL_MODE, MD5(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''))) ORDER BY ROUTINE_NAME) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('AggiornaCostiArticoli', 'CostomedioAcquistoPeriodo', 'DistintaBaseRicalcolaCosti')), (SELECT GROUP_CONCAT(TRIGGER_NAME ORDER BY TRIGGER_NAME) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE IN $inT), (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'ks\_ca\_%')) AS s_rout;"
function Get-State {
    $o = Invoke-Sql $stateSql
    return ((@($tables | ForEach-Object { $_ + '=' + (Get-Value $o ('s_' + $_)) }) + @('auto=' + (Get-Value $o 's_auto'), 'routine=' + (Get-Value $o 's_rout'))) -join "`n")
}
$ids = "SELECT MAX(IF(Codice='KSCA-1',id,0)), MAX(IF(Codice='KSCA-2',id,0)), MAX(IF(Codice='KSCA-3',id,0)), MAX(IF(Codice='KSCA-4',id,0)), MAX(IF(Codice='KSCA-5',id,0)), MAX(IF(Codice='KSCA-6',id,0)), MAX(IF(Codice='KSCA-7',id,0)), MAX(IF(Codice='KSCA-8',id,0)), MAX(IF(Codice='KSCA-P',id,0)), MAX(IF(Codice='KSCA-Q',id,0)) INTO @a1,@a2,@a3,@a4,@a5,@a6,@a7,@a8,@p,@q FROM articoli WHERE Codice LIKE 'KSCA-%';`n"
$setup = "SET @m = (SELECT MIN(id) FROM articoli WHERE Abilitato = 1);`nINSERT INTO articoli (Codice, Descrizione1, Abilitato, PrezzoAcquisto, iva, SettoriId, CategorieId, TipologieId, GruppiId, SottoGruppiId, MarcheId) SELECT x.c, 'ks prova costi', 1, 0, 27, s.SettoriId, s.CategorieId, s.TipologieId, s.GruppiId, s.SottoGruppiId, s.MarcheId FROM (SELECT 'KSCA-1' c UNION ALL SELECT 'KSCA-2' UNION ALL SELECT 'KSCA-3' UNION ALL SELECT 'KSCA-4' UNION ALL SELECT 'KSCA-5' UNION ALL SELECT 'KSCA-6' UNION ALL SELECT 'KSCA-7' UNION ALL SELECT 'KSCA-8' UNION ALL SELECT 'KSCA-P' UNION ALL SELECT 'KSCA-Q') x JOIN articoli s ON s.id = @m;`n" + $ids
# articolo, tipo documento, data documento, data protocollo, importo, quantita, omaggio
$righe = @(
    @('a1', 11, '2026-03-31', '2026-03-31', 100, 10, 0), @('a1', 12, '2026-02-28', '2026-02-28', 60, 5, 0), @('a1', 11, '2026-02-27', '2026-02-27', 999, 1, 0),
    @('a2', 11, '2026-05-10', '2026-05-10', 10, 1, 0), @('a2', 11, '2026-05-10', '2026-05-10', 40, 8, 0),
    @('a3', 11, '2026-04-01', '2026-04-01', 20, 2, 0), @('a3', 11, '2026-04-20', '2026-04-20', 5, 1, 1), @('a3', 10, '2026-04-25', '2026-04-25', 90, 1, 0),
    @('a4', 11, '2026-06-30', '2026-01-10', 30, 3, 0), @('a4', 11, '2026-02-01', '2026-06-01', 80, 4, 0),
    @('a5', 11, '2026-07-01', '2026-07-01', 100, 10, 0), @('a5', 11, '2026-07-01', '2026-07-01', -20, 1, 0),
    @('a6', 11, '2026-07-02', '2026-07-02', 50, 5, 0), @('a6', 11, '2026-07-02', '2026-07-02', -40, -5, 0),
    @('a8', 11, '2026-03-01', '2026-03-01', 10, 10, 0), @('a8', 11, '2026-06-01', '2026-06-01', 100, 10, 0), @('a8', 11, '2026-05-20', '2026-05-20', 90, 5, 0),
    @('p', 11, '2026-06-01', '2026-06-01', 500, 1, 0))
foreach ($r in $righe) {
    $setup += ("INSERT INTO documenti (TipoDocumentiId, DataDocumento, DataProtocollo, UtentiId) VALUES ({1}, '{2}', '{3}', 0);`nINSERT INTO documentirighe (DocumentiId, ArticoliId, importo, qnt, omaggio) VALUES (LAST_INSERT_ID(), @{0}, {4}, {5}, {6});`n" -f $r)
}
$setup += "INSERT INTO articoli_padcom (articoliid, Tipo, TipoDistinta) VALUES (@p, 'P', 'A'), (@q, 'P', 'K');`nINSERT INTO articoli_distinta (pArticoliId, ArticoliId, Qnt) VALUES (@p, @a1, 2), (@p, @a2, 1), (@q, @p, 2);`nINSERT INTO articoli_costi (ArticoliId, CostoMedio, UltimoCosto, CostoValorizzazione, DataUltimoCosto, DataCalcolo) VALUES (@a2, 1, 1, 1, '2026-01-01', '2026-01-01'), (@a7, 99, 99, 99, '2020-01-01', '2026-01-01');`nSELECT COUNT(*) AS ksval FROM documentirighe r JOIN articoli a ON a.id = r.ArticoliId WHERE a.Codice LIKE 'KSCA-%';`n"
$read = $ids + "SELECT GROUP_CONCAT(CONCAT_WS('/', RIGHT(a.Codice, 1), c.CostoMedio, c.UltimoCosto, c.CostoValorizzazione, COALESCE(c.DataUltimoCosto, 'N'), c.DataCalcolo = CURDATE()) ORDER BY a.Codice SEPARATOR ' ') AS t_costi FROM articoli a JOIN articoli_costi c ON c.ArticoliId = a.id WHERE a.Codice LIKE 'KSCA-%';`n"
$attesi = '1/10.66667/10.00000/10.66667/2026-03-31/1 2/5.55556/5.55556/5.55556/2026-05-10/1 3/10.00000/10.00000/10.00000/2026-04-01/1 4/20.00000/20.00000/20.00000/2026-06-01/1 5/7.27273/7.27273/7.27273/2026-07-01/1 6/0.00000/0.00000/0.00000/2026-07-02/1 8/12.66667/10.00000/12.66667/2026-06-01/1 P/26.88890/26.88890/26.88890/N/1 Q/53.77780/53.77780/53.77780/N/1'
$tutti = "SELECT CONCAT_WS('|', (SELECT COUNT(*) > 9000 FROM articoli_costi), (SELECT COUNT(*) FROM articoli_costi c WHERE NOT EXISTS (SELECT 1 FROM articoli_padcom p WHERE p.articoliid = c.ArticoliId AND p.TipoDistinta IS NOT NULL) AND ABS(c.CostoValorizzazione - CostomedioAcquistoPeriodo(c.ArticoliId)) > 0.0000051), (SELECT COUNT(*) FROM (SELECT DISTINCT r.ArticoliId FROM documentirighe r JOIN documenti d ON d.id = r.DocumentiId JOIN tipodocumenti t ON t.id = d.TipoDocumentiId AND t.Usanelcalcolacosti = 1 WHERE r.importo <> 0 AND r.qnt <> 0 AND r.omaggio = 0 AND r.ArticoliId IS NOT NULL) x LEFT JOIN articoli_costi c ON c.ArticoliId = x.ArticoliId WHERE c.ArticoliId IS NULL), (SELECT COUNT(*) FROM articoli_costi WHERE DataCalcolo <> CURDATE())) AS t_tutti;"
$costiMd5 = "(SELECT CONCAT_WS(':', COUNT(*), SUM(CRC32(CONCAT_WS(',', ArticoliId, CostoMedio, UltimoCosto, CostoValorizzazione, COALESCE(DataUltimoCosto, 'N'), DataCalcolo)))) FROM articoli_costi)"
function Remove-TestData([string]$auto) {
    $sql = "DROP TRIGGER IF EXISTS ks_ca_blocca;`nCREATE TEMPORARY TABLE ks_a AS SELECT id FROM articoli WHERE Codice LIKE 'KSCA-%';`nCREATE TEMPORARY TABLE ks_d AS SELECT DISTINCT r.DocumentiId id FROM documentirighe r JOIN ks_a a ON a.id = r.ArticoliId;`nDELETE r FROM documentirighe r JOIN ks_d d ON d.id = r.DocumentiId;`nDELETE x FROM documentidestinazioni x JOIN ks_d d ON d.id = x.DocumentiId;`nDELETE x FROM documenti x JOIN ks_d d ON d.id = x.id;`nDELETE x FROM articoli_distinta x JOIN ks_a a ON a.id = x.pArticoliId;`nDELETE x FROM articoli_padcom x JOIN ks_a a ON a.id = x.articoliid;`nDELETE x FROM articoli x JOIN ks_a a ON a.id = x.id;`n"
    $sql += "DELETE FROM articoli_costi;`nINSERT INTO articoli_costi SELECT * FROM ks_ca_costi;`nDROP TABLE ks_ca_costi;`n"
    foreach ($p in ($auto -split ',')) { $kv = $p -split '='; if ($kv.Count -eq 2 -and $kv[1] -match '^\d+$') { $sql += 'ALTER TABLE ' + $kv[0] + ' AUTO_INCREMENT = ' + $kv[1] + ";`n" } }
    return (Invoke-Sql $sql -Write)
}
if ((Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ca_costi';") 'ksval') -ne '0') { Write-Host '  ...  corsa interrotta: ripristino'; [void](Remove-TestData '') }
$state0 = Get-State
if (-not ($state0 -match '(?m)^articoli=\d+:\d+:\d+$') -or -not ($state0 -match 'AggiornaCostiArticoli')) { Write-Host 'COSTI_ARTICOLI_DB STOP: stato del LAB non leggibile'; exit 1 }
$auto0 = [regex]::Match($state0, '(?m)^auto=(.*)$').Groups[1].Value
$giaNuova = (Invoke-Sql (Lab-Script 'verify' $labDb $labAcct)).Contains('COSTI_ARTICOLI_DB_VERIFY_OK')
$confSql = "SET @KeepStoreConfirmCostiArticoliRollback = 1;`n"
$rtn = Lab-Script 'routine' $labDb $labAcct
$rbk = $confSql + (Lab-Script 'rollback' $labDb $labAcct)
$stop = 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'
$copia = $false
function Same-State([string]$name) {
    $now = Get-State
    Check ($state0 -eq $now) $name
    if ($state0 -ne $now) { Compare-Object ($state0 -split "`n") ($now -split "`n") | ForEach-Object { Write-Host ('       ' + $_.SideIndicator + ' ' + $_.InputObject) } }
}
try {
    $o1 = Invoke-Sql (Get-Script $doc 'routine') -Write -Force
    $o2 = Invoke-Sql ($confSql + (Get-Script $doc 'rollback')) -Write -Force
    $o3 = Invoke-Sql (Lab-Script 'routine' $labDb 'ks_taikun') -Write -Force
    $o4 = Invoke-Sql (Lab-Script 'rollback' $labDb $labAcct) -Write -Force
    Check ($o1.Contains($stop) -and $o2.Contains($stop) -and $o3.Contains($stop) -and $o4.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE')) 'L01 database, account o conferma sbagliati, in --force: STOP'
    Same-State 'L01b nessuna scrittura'
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb $labAcct)
    Check ($o.Contains('COSTI_ARTICOLI_DB_PREFLIGHT_OK')) 'L02 preflight OK'
    $o = Invoke-Sql $rtn -Write
    Check ($o.Contains('COSTI_ARTICOLI_DB_ROUTINE_OK')) 'L03 routine OK'
    $o = Invoke-Sql $rtn -Write
    $o2 = Invoke-Sql (Lab-Script 'verify' $labDb $labAcct)
    Check ($o.Contains('COSTI_ARTICOLI_DB_ROUTINE_OK') -and $o2.Contains('COSTI_ARTICOLI_DB_VERIFY_OK')) 'L04 routine ripetuta e verify OK'

    $o = Invoke-Sql 'CREATE TABLE ks_ca_costi LIKE articoli_costi; INSERT INTO ks_ca_costi SELECT * FROM articoli_costi; SELECT (SELECT COUNT(*) FROM ks_ca_costi) = (SELECT COUNT(*) FROM articoli_costi) AS ksval;' -Write
    if ((Get-Value $o 'ksval') -ne '1') { throw 'copia dei costi non riuscita' }
    $copia = $true
    $o = Invoke-Sql $setup -Write
    if ((Get-Value $o 'ksval') -ne [string]$righe.Count) { throw ('dati di prova non creati: ' + $o) }

    # errore dentro il calcolo delle distinte: niente resta scritto, blocco libero
    $o = Invoke-Sql ($ids + "SET @s = CONCAT('CREATE TRIGGER ks_ca_blocca BEFORE INSERT ON articoli_costi FOR EACH ROW BEGIN IF NEW.ArticoliId = ', @p, ' THEN SIGNAL SQLSTATE ''45000'' SET MESSAGE_TEXT = ''KS_CA_ERRORE_DI_PROVA''; END IF; END'); SELECT @s AS ksval;")
    $trg = Get-Value $o 'ksval'
    [void](Invoke-Sql ("DELIMITER `$`$`n" + $trg + "`$`$`nDELIMITER ;") -Write)
    $o = Invoke-Sql ("SELECT $costiMd5 INTO @prima;`nCALL AggiornaCostiArticoli();`nSELECT CONCAT_WS('|', @prima = $costiMd5, IS_FREE_LOCK(LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64))) AS t_errore;") -Write -Force
    Check ($o.Contains('KS_CA_ERRORE_DI_PROVA') -and (Get-Value $o 't_errore') -eq '1|1') 'E01 errore nelle distinte: nessun costo scritto, blocco rilasciato'
    [void](Invoke-Sql 'DROP TRIGGER IF EXISTS ks_ca_blocca;' -Write)

    # dentro una transazione del programma: rifiuto, e il lavoro in corso resta aperto e intatto
    $o = Invoke-Sql ($ids + "SELECT $costiMd5 INTO @prima;`nSTART TRANSACTION;`nUPDATE articoli SET Descrizione1 = 'ks in corso' WHERE id = @a1;`nCALL AggiornaCostiArticoli();`nSET @durante = (SELECT Descrizione1 FROM articoli WHERE id = @a1);`nROLLBACK;`nSELECT CONCAT_WS('|', @durante, (SELECT Descrizione1 FROM articoli WHERE id = @a1), @prima = $costiMd5, IS_FREE_LOCK(LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64))) AS t_trn;") -Write -Force
    Check ($o.Contains('ERROR 1568') -and (Get-Value $o 't_trn') -eq 'ks in corso|ks prova costi|1|1') 'E02 transazione gia aperta: rifiuto, il lavoro in corso resta aperto e intatto'

    $o = Invoke-Sql ("SET @t = NOW(6);`nCALL AggiornaCostiArticoli();`nSELECT TIMESTAMPDIFF(MICROSECOND, @t, NOW(6)) DIV 1000 AS t_ms;`n" + $read + $tutti) -Write
    Write-Host ('  ...  durata ms ' + (Get-Value $o 't_ms'))
    $got = Get-Value $o 't_costi'
    Check ($got -eq $attesi) 'C01 regola a 1 mese: bordo, protocollo, media pesata, omaggi e DDT esclusi, storni, quantita zero, distinta a due livelli, costo rimasto tolto'
    if ($got -ne $attesi) { Write-Host ('       attesi ' + $attesi); Write-Host ('       letti  ' + $got) }
    Check ((Get-Value $o 't_tutti') -eq '1|0|0|0') ('C02 ogni articolo: stesso costo della funzione delle statistiche, nessuno mancante, nessuno vecchio (' + (Get-Value $o 't_tutti') + ')')
    $o = Invoke-Sql ("SELECT $costiMd5 INTO @prima;`nCALL AggiornaCostiArticoli();`nSELECT @prima = $costiMd5 AS t_due;") -Write
    Check ((Get-Value $o 't_due') -eq '1') 'C03 ripetuto: stesso risultato'

    # la routine tiene il modo SQL che trova: con il modo rigoroso della produzione da gli stessi costi
    $strict = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION'
    $crea = [regex]::Match($rbk, '(?s)DROP PROCEDURE.*?DELIMITER ;\n').Value
    $o = Invoke-Sql ("SET SESSION sql_mode = '$strict';`n" + $crea) -Write
    $o = Invoke-Sql $rtn -Write
    $o2 = Invoke-Sql ("CALL AggiornaCostiArticoli();`nSELECT SQL_MODE AS t_modo FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AggiornaCostiArticoli';`n" + $read) -Write
    Check ($o.Contains('COSTI_ARTICOLI_DB_ROUTINE_OK') -and (Get-Value $o2 't_modo') -eq $strict -and (Get-Value $o2 't_costi') -eq $attesi) 'C04 modo SQL conservato, stessi costi in modo rigoroso'
    $o = Invoke-Sql ("SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';`n" + $crea) -Write
} catch {
    Write-Host ('  FAIL prova interrotta: ' + $_.Exception.Message); $labFails.Add('prova interrotta')
} finally {
    if ($copia) { $o = Remove-TestData $auto0; if ($o -match 'ERROR') { Write-Host $o } }
    if ($giaNuova) { $o = Invoke-Sql $rtn -Write; Check ($o.Contains('COSTI_ARTICOLI_DB_ROUTINE_OK')) 'B01 routine nuova rimessa' }
    else {
        [void](Invoke-Sql $rtn -Write)
        $o = Invoke-Sql $rbk -Write
        Check ($o.Contains('COSTI_ARTICOLI_DB_ROLLBACK_OK')) 'B01 rollback OK'
    }
    Same-State 'Z01 LAB identico a prima, su tutte le colonne delle tabelle toccate'
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('COSTI_ARTICOLI_DB FAIL: ' + $labFails.Count); exit 1 }
Write-Host 'COSTI_ARTICOLI_DB PASS'
exit 0
