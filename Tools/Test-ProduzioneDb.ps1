[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [switch]$NoStatic, [string]$DocPath)

# GESTIONALE-PRODUZIONE-1A. Database della produzione del gestionale: tabelle produzione e produzione_righe allargate, routine
# ProduzioneSalva e ProduzioneAnnulla, ArticoloInDocumenti (maschera "Correggi") che conta le produzioni e non fonde righe uguali,
# via le sei routine e i tre trigger del 2010.
# (A) script del documento docs/PRODUZIONE_DB_SCRIPTS.md: parametri, controllo esatto, scritture in PREPARE, sola lettura prima delle routine; mutanti.
# (B) LAB MySQL 8.4: parametri sbagliati in --force = nessuna scrittura; forward, routine, verify; produzione, doppio clic, componenti mancanti,
#     annullo, rifiuti, trigger vecchi rimasti, "Correggi"; rollback. Articoli di prova col codice KSPRD-, tolti alla fine: il LAB torna com'era.
# -DocPath e -NoStatic servono alle mutazioni di comportamento. Solo ASCII. Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\PRODUZIONE_DB_SCRIPTS.md' }
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'PRODUZIONE_DB FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$conf = 'COALESCE(@KeepStoreConfirmProduzioneRollback, 0) = 1'
$rw = "'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');"
$run = "`nPREPARE ks_st FROM @ks_s;`nEXECUTE ks_st;"
$lockPre = 'SET @ks_s = IF(' + $guard + ' AND @ks_pre = 1, ' + $rw
$lockRb = 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ' AND @ks_pre = 1, ' + $rw
$names = @('preflight', 'forward', 'routine', 'verify', 'rollback')
$nuove = 'ProduzioneSalva|ProduzioneAnnulla'
$vecchie = 'Newproduzione|Newproduzione_righe|Modproduzione|Modproduzione_righe|Delproduzione|Delproduzione_righe'
$trigger = 'CaricaArticoloPadreProduzione|ScaricaArticoliDaProduzione|CaricaArticoliDaProduzione'
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261224_PRODUZIONE_DB_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}
function Get-Body([string]$s, [string]$name) {
    $m = [regex]::Match($s, '(?s)\nCREATE PROCEDURE ' + $name + '\([^\n]*\)\n(BEGIN\n.*?\nEND)\$\$')
    if ($m.Success) { return $m.Groups[1].Value } else { return '' }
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
        $inBody = $false
        foreach ($line in ($code -split "`n")) {
            if ($line -eq 'DELIMITER $$') { $inBody = $true; if ($k -ne 'routine' -and $k -ne 'rollback') { $fails.Add('D07 corpo fuori posto ' + $k) }; continue }
            if ($line -eq 'DELIMITER ;') { $inBody = $false; continue }
            if ($inBody) { if ($line -match '--|/\*|#') { $fails.Add('D12 commento nel corpo ' + $k) }; continue }
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE|CALL)\s') {
                $ok = ($k -eq 'routine' -or $k -eq 'rollback') -and ($line -cmatch ('^(DROP PROCEDURE IF EXISTS (' + $nuove + '|' + $vecchie + '|ArticoloInDocumenti)|DROP TRIGGER IF EXISTS (' + $trigger + '));$'))
                if (-not $ok) { $fails.Add('D08 scrittura fuori da PREPARE ' + $k) }
            }
            if ($line -match "'(ALTER TABLE|CREATE TABLE|CREATE OR REPLACE VIEW|DROP VIEW|DROP TABLE|DELETE FROM|INSERT INTO|UPDATE) ") {
                $prefix = if ($k -eq 'rollback') { 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', IF(@ks_pre = 1, IF(' } else { 'SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, IF(' }
                if (-not $line.StartsWith($prefix)) { $fails.Add('D09 scrittura senza controllo ' + $k) }
            }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not $s.Contains('READ WRITE')) ('D11 sola lettura ' + $k) }
    }
    $f = Get-Script $d 'forward'
    if ($null -ne $f) {
        T ($f.IndexOf($lockPre + $run) -ge 0 -and $f.IndexOf("'ALTER TABLE") -gt $f.IndexOf($lockPre + $run)) 'F01 sessione bloccata prima della prima scrittura'
        T ([regex]::Matches($f, "'ALTER TABLE produzione(_righe)? ADD COLUMN ").Count -eq 11 -and [regex]::Matches($f, "'ALTER TABLE produzione(_righe)? MODIFY COLUMN Qnt decimal").Count -eq 2) 'F02 undici colonne, due quantita decimali'
        T ($f.Contains('ALTER TABLE produzione ADD UNIQUE INDEX idx_Richiesta (Richiesta)')) 'F03 richiesta unica'
        T (-not ($f -match "(?i)DROP COLUMN|'CREATE TABLE|'DELETE FROM|'UPDATE |'INSERT INTO|'ALTER TABLE articoli")) 'F04 nessun dato cambiato, nessuna altra tabella'
    }
    $r = Get-Script $d 'routine'
    if ($null -ne $r) {
        $first = $r.IndexOf('DROP PROCEDURE IF EXISTS')
        T ($r.IndexOf($lockPre + $run) -ge 0 -and $first -gt $r.IndexOf($lockPre + $run)) 'R01 sessione bloccata prima delle routine'
        T ([regex]::Matches($r, '(?m)^CREATE PROCEDURE ').Count -eq 3 -and [regex]::Matches($r, '(?m)^DROP TRIGGER IF EXISTS ').Count -eq 3 -and -not ($r -match '(?m)^CREATE TRIGGER')) 'R02 tre routine create, tre trigger tolti'
        foreach ($n in @('ProduzioneSalva', 'ProduzioneAnnulla')) {
            $b = Get-Body $r $n
            T ($b.Contains("SET TRANSACTION ISOLATION LEVEL READ COMMITTED;`n  START TRANSACTION;") -and $b.IndexOf('GET_LOCK') -lt $b.IndexOf('START TRANSACTION')) ('R03 blocco, isolamento, transazione in quest ordine ' + $n)
            T ($b.Contains('AND g.TCid = -1 FOR UPDATE;') -and $b.Contains('ORDER BY t.ArticoliId;')) ('R04 giacenze bloccate in ordine di articolo ' + $n)
            T ([regex]::Matches($b, 'SET g\.Giacenza').Count -eq 2 -and [regex]::Matches($b, 'AND g\.MagazziniId = 1 AND g\.TCid = -1;').Count -ge 2) ('R05 si muove solo il magazzino 1 ' + $n)
            T (-not ($b -match 'PrezzoAcquisto|logmovimenti|movimentimagazzino')) ('R06 niente prezzi ne registri ' + $n)
        }
        $a = Get-Body $r 'ArticoloInDocumenti'
        $rb0 = Get-Script $d 'rollback'
        $a0 = if ($rb0) { Get-Body $rb0 'ArticoloInDocumenti' } else { '' }
        $cut = { param($t) $i = [regex]::Match($t, '(?im)^\s*else\s*$').Index; $t.Substring(0, $i) }
        T ($a -ne '' -and $a0 -ne '' -and (& $cut $a) -eq (& $cut $a0)) 'R07 Articolo in Documenti: ramo dei documenti identico'
        T ($a -ne '' -and -not ($a.Substring((& $cut $a).Length) -match 'DISTINCT') -and [regex]::Matches($a, 'p\.Annullata = 0').Count -eq 2) 'R08 righe uguali non fuse, produzioni annullate escluse'
    }
    $b = Get-Script $d 'rollback'
    if ($null -ne $b) {
        T ($b.IndexOf($lockRb + $run) -ge 0 -and $b.IndexOf('DROP PROCEDURE IF EXISTS') -gt $b.IndexOf($lockRb + $run)) 'B01 rollback solo con conferma e precondizioni'
        T ($b.Contains('SET @ks_pre = IF(@ks_pre = 1 AND @ks_d1 = 0 AND @ks_trg = 1, 1, 0);')) 'B02 rollback rifiutato se esistono produzioni nuove'
        T ([regex]::Matches($b, '(?m)^CREATE PROCEDURE ').Count -eq 7 -and [regex]::Matches($b, '(?m)^CREATE TRIGGER ').Count -eq 3 -and [regex]::Matches($b, 'DROP COLUMN ').Count -eq 11) 'B03 rollback completo'
    }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
if (-not $NoStatic) {
    $staticFails = Test-Static $doc
    if ($staticFails.Count -gt 0) { Write-Host 'PRODUZIONE_DB FAIL (statico): LAB non eseguito'; exit 1 }
    Write-Host '  ok   script del documento (regole statiche)'
    if (-not $SkipMutants) {
        $mutants = @(
            @{ Id = 'M01 scrittura senza controllo'; Old = ('SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0'); New = 'SET @ks_s = IF(1 = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0' },
            @{ Id = 'M02 rollback anche con produzioni'; Old = '@ks_pre = 1 AND @ks_d1 = 0 AND @ks_trg = 1'; New = '@ks_pre = 1 AND @ks_trg = 1' },
            @{ Id = 'M03 richiesta non unica'; Old = 'ADD UNIQUE INDEX idx_Richiesta'; New = 'ADD INDEX idx_Richiesta' },
            @{ Id = 'M04 trigger vecchio lasciato'; Old = 'DROP TRIGGER IF EXISTS ScaricaArticoliDaProduzione;' + "`r`n" + 'DROP TRIGGER'; New = 'DROP TRIGGER' }
        )
        $survived = @()
        foreach ($mu in $mutants) {
            if (-not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
            if ((Test-Static ($doc.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
        }
        if ($survived.Count -gt 0) { Write-Host ('PRODUZIONE_DB FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
        Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
    }
}
if ($SkipLab) { Write-Host 'PRODUZIONE_DB PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-produzione-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$labFails = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $labFails.Add($name) } }
function Invoke-Sql([string]$sql, [switch]$Write, [switch]$Force) {
    $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
    try {
        $a = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $labSql, '-SqlFile', $f, '-MaxChars', '400000')
        if ($Write) { $a += '-Write' }
        if ($Force) { $a += '-Force' }
        return (@($null | & powershell.exe @a) -join "`n")
    } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}
function Get-Value([string]$out, [string]$label) {
    $lines = $out -split "`n"
    for ($i = 0; $i -lt $lines.Count - 1; $i++) { if ($lines[$i].Trim() -eq $label) { return $lines[$i + 1].Trim() } }
    return ''
}
function Get-Errors([string]$out) { return (@([regex]::Matches($out, 'ERROR 1644 \(45000\) at line \d+: KEEPSTORE_PRODUZIONE_(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',') }
function Lab-Script([string]$k, [string]$db, [string]$acct) {
    $s = Get-Script $doc $k
    $s = [regex]::Replace($s, "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $db + "';")
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = '" + $acct + "';")
}
$labDb = 'keepstore_regorder_lab_20261025'
$labAcct = 'ks_claude_lab'
$confSql = "SET @KeepStoreConfirmProduzioneRollback = 1;`n"
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'PRODUZIONE_DB STOP: LAB non riconosciuto o non 8.4'; exit 1 }
$stateSql = @'
SET SESSION group_concat_max_len = 1000000;
SET SESSION information_schema_stats_expiry = 0;
SELECT CONCAT_WS('|',
  (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla')),
  (SELECT GROUP_CONCAT(CONCAT(TABLE_NAME, '=', COALESCE(AUTO_INCREMENT, 1)) ORDER BY TABLE_NAME SEPARATOR ',') FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_giacenze', 'articoli_distinta', 'articoli_padcom', 'produzione', 'produzione_righe')),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, 'NULL'), COALESCE(COLLATION_NAME, '-')) ORDER BY TABLE_NAME, ORDINAL_POSITION SEPARATOR ';')) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE '%produzione%'),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, INDEX_NAME, NON_UNIQUE, COLUMN_NAME) ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';')) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'produzione%'),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', r.ROUTINE_NAME, r.SQL_MODE, SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256)) ORDER BY r.ROUTINE_NAME SEPARATOR ';')) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND (r.ROUTINE_NAME LIKE '%produzione%' OR r.ROUTINE_NAME = 'ArticoloInDocumenti')),
  (SELECT COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(',', TRIGGER_NAME, EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION, SQL_MODE, REGEXP_REPLACE(CONVERT(ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', '')) ORDER BY TRIGGER_NAME SEPARATOR ';')), '-') FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE LIKE 'produzione%')
) AS ksval;
CHECKSUM TABLE articoli, articoli_giacenze, articoli_costi, articoli_padcom, articoli_distinta, produzione, produzione_righe, movimentimagazzino, logmovimentiarticoli, documenti, documentirighe;
'@
function Get-State {
    $o = Invoke-Sql $stateSql
    $sums = (@([regex]::Matches($o, '(?m)^\S+\.(\w+)\t(\d+)\s*$') | ForEach-Object { $_.Groups[1].Value + ':' + $_.Groups[2].Value }) -join ',')
    return ((Get-Value $o 'ksval') + '|' + $sums)
}
$idsSql = (@('c1', 'c2', 'c3', 'c4', 'p1', 'p2', 'p3', 'p4', 'p5', 'p6') | ForEach-Object { "SET @$_ = (SELECT id FROM articoli WHERE Codice = 'KSPRD-" + $_.ToUpper() + "');" }) -join "`n"
$impSql = "SELECT CONCAT_WS('|', COUNT(*), COALESCE(MAX(d.id), 0), COALESCE(SUM(d.id), 0), COALESCE((SELECT MAX(p.TipoDistinta) FROM articoli_padcom p WHERE p.articoliid = @x), '-')) INTO @i FROM articoli_distinta d WHERE d.pArticoliId = @x;"
function Produci([string]$art, [string]$qnt, [string]$rich, [string]$prosegui, [string]$nota = "''") { return "SET @x = @$art; $impSql`nCALL ProduzioneSalva(@x, $qnt, @i, $rich, 'prova', $nota, $prosegui, @n);`n" }
$giac = "(SELECT GROUP_CONCAT(CONCAT_WS('/', SUBSTRING(a.Codice, 7), g.MagazziniId, g.TCid, g.Giacenza) ORDER BY a.Codice, g.MagazziniId, g.TCid SEPARATOR ' ') FROM articoli_giacenze g JOIN articoli a ON a.id = g.ArticoliId WHERE a.Codice LIKE 'KSPRD-%')"
$setupSql = @'
SET @m = (SELECT MIN(id) FROM articoli WHERE Abilitato = 1);
INSERT INTO articoli (Codice, Descrizione1, Abilitato, PrezzoAcquisto, iva, SettoriId, CategorieId, TipologieId, GruppiId, SottoGruppiId, MarcheId)
SELECT x.c, CONCAT('ks prova produzione ', x.c), 1, 2, 27, s.SettoriId, s.CategorieId, s.TipologieId, s.GruppiId, s.SottoGruppiId, s.MarcheId
FROM (SELECT 'KSPRD-C1' c UNION ALL SELECT 'KSPRD-C2' UNION ALL SELECT 'KSPRD-C3' UNION ALL SELECT 'KSPRD-C4' UNION ALL SELECT 'KSPRD-P1' UNION ALL SELECT 'KSPRD-P2' UNION ALL SELECT 'KSPRD-P3'
      UNION ALL SELECT 'KSPRD-P4' UNION ALL SELECT 'KSPRD-P5' UNION ALL SELECT 'KSPRD-P6') x JOIN articoli s ON s.id = @m;
'@ + "`n" + $idsSql + "`n" + @'
INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, Impegnata, TCid) VALUES (1, @c1, 10, 0, -1), (2, @c1, 100, 0, -1), (1, @c1, 50, 0, 5), (1, @c2, 20, 9, -1), (1, @c4, 0.9996, 0, -1), (1, @p1, 1, 0, -1), (2, @p1, 7, 0, -1);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c2, 'Qnt', 3, 'Note', 'rosso'), JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1.5), JSON_OBJECT('ArticoliId', 0, 'Qnt', 1, 'Descrizione', 'Manodopera', 'Costo', 4)), @n);
CALL DistintaBaseSalva(@p2, 'A', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c4, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@p3, 'S', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@p5, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', 0, 'Qnt', 1, 'Descrizione', 'Manodopera', 'Costo', 4)), @n);
CALL DistintaBaseSalva(@p6, 'A', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c3, 'Qnt', 0.333)), @n);
'@ + "`nSELECT $giac AS t_setup;"
$u = { param($n) "'00000000-0000-4000-8000-00000000000$n'" }
$t1 = $idsSql + "`n" + (Produci 'p1' '2' (& $u 1) '0' "'  per Natale '") + "SET @id1 = @n;`nSELECT $giac AS t_produce;`n" +
    "SELECT (SELECT CONCAT_WS('/', NProduzione > 0, DataProduzione = CURDATE(), Qnt, TipoDistinta, CostoUnitario, Note, Utente, Annullata, Nuova, Codice) FROM vproduzione WHERE id = @id1) AS t_testata;`n" +
    "SELECT GROUP_CONCAT(CONCAT_WS('/', SUBSTRING(Codice, 7), Qnt, QntUnitaria, COALESCE(Note, 'N')) ORDER BY id SEPARATOR ' ') AS t_righe FROM vproduzionerighe WHERE ProduzioneId = @id1;`n" +
    "SELECT 'inizio' AS doc_c1; CALL ArticoloInDocumenti(@c1); SELECT 'inizio' AS doc_p1; CALL ArticoloInDocumenti(@p1); SELECT 'fine' AS doc_fine;`n" +
    (Produci 'p1' '2' (& $u 1) '0') + "SELECT CONCAT_WS('|', @n = @id1, (SELECT COUNT(*) FROM produzione WHERE pArticoliId = @p1), $giac) AS t_doppio;`n" +
    (Produci 'p1' '3' (& $u 1) '0') +
    "CALL ProduzioneAnnulla(@id1, 'altro', 0, @n);`nSELECT CONCAT_WS('|', @n = @id1, $giac, (SELECT CONCAT_WS('/', Annullata, UtenteAnnullo, DataAnnullo IS NOT NULL) FROM produzione WHERE id = @id1)) AS t_annulla;`n" +
    "SELECT 'inizio' AS doc2_c1; CALL ArticoloInDocumenti(@c1); SELECT 'fine' AS doc2_fine;`nCALL ProduzioneAnnulla(@id1, 'altro', 1, @n);`nSELECT $giac AS t_annulla2;`n"
$t2 = $idsSql + "`nSET @q0 = (SELECT COUNT(*) FROM produzione);`n" + (Produci 'p1' '4' (& $u 2) '0') + "SELECT CONCAT_WS('|', (SELECT COUNT(*) FROM produzione) - @q0, $giac) AS t_manca;`n" +
    (Produci 'p1' '4' (& $u 2) '1') + "SELECT $giac AS t_prosegue;`nSET @id2 = @n;`n" +
    "SELECT (SELECT NProduzione FROM produzione WHERE id = @id2) - (SELECT NProduzione FROM produzione WHERE Richiesta = $(& $u 1)) AS t_numero;`n" +
    "CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 5)), @k);`nCALL ProduzioneAnnulla(@id2, 'x', 0, @n);`nSELECT $giac AS t_storico;`n" +
    (Produci 'p2' '1' (& $u 3) '0') + (Produci 'p6' '0.35' (& $u 4) '0') + "SELECT $giac AS t_scarsi;`n" + (Produci 'p6' '0.35' (& $u 4) '1') + "SELECT $giac AS t_creata;`nSET @id4 = @n;`n" +
    "UPDATE articoli_giacenze SET Giacenza = 0 WHERE ArticoliId = @p6;`nCALL ProduzioneAnnulla(@id4, 'x', 0, @n);`nSELECT CONCAT_WS('|', (SELECT Annullata FROM produzione WHERE id = @id4), $giac) AS t_uscito;`n" +
    "CALL ProduzioneAnnulla(@id4, 'x', 1, @n);`nSELECT CONCAT_WS('|', (SELECT Annullata FROM produzione WHERE id = @id4), $giac) AS t_uscito_si;`n"
$t3 = $idsSql + "`nSET @g0 = $giac; SET @q0 = (SELECT COUNT(*) FROM produzione);`n" + (Produci 'p1' '0' (& $u 5) '1') + (Produci 'p1' '1.005' (& $u 5) '1') + (Produci 'p1' '100000' (& $u 5) '1') + (Produci 'p1' '1' 'NULL' '1') + (Produci 'p1' '1' "'corta'" '1') +
    (Produci 'p3' '1' (& $u 5) '1') + (Produci 'p4' '1' (& $u 5) '1') + (Produci 'p5' '1' (& $u 5) '1') + "CALL ProduzioneSalva(@p1, 1, 'vecchia', $(& $u 5), 'x', '', 1, @n);`nCALL ProduzioneSalva(@p1, 1, NULL, $(& $u 5), 'x', '', 1, @n);`n" +
    "CALL ProduzioneSalva(2000000000, 1, '-', $(& $u 5), 'x', '', 1, @n);`nCALL ProduzioneAnnulla(2000000000, 'x', 1, @n);`n" +
    "START TRANSACTION; SELECT COUNT(*) INTO @z FROM magazzini;`n" + (Produci 'p1' '1' (& $u 5) '1') + "ROLLBACK;`n" +
    "SELECT CONCAT_WS('|', IF(@g0 = $giac, 'invariato', 'CAMBIATO'), (SELECT COUNT(*) FROM produzione) - @q0, IS_FREE_LOCK(LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64))) AS t_rifiuti;`n"
function Get-Trigger([string]$n) { return [regex]::Match((Get-Script $doc 'rollback'), '(?s)DELIMITER \$\$\nCREATE TRIGGER ' + $n + ' .*?END\$\$\nDELIMITER ;').Value }
$t4 = $idsSql + "`nSET @g0 = $giac; SET @q0 = (SELECT COUNT(*) FROM produzione);`n"
foreach ($n in @('CaricaArticoloPadreProduzione', 'ScaricaArticoliDaProduzione')) { $t4 += (Get-Trigger $n) + "`n" + (Produci 'p1' '1' (& $u 6) '1') + "DROP TRIGGER IF EXISTS $n;`n" }
$t4 += "SELECT CONCAT_WS('|', IF(@g0 = $giac, 'invariato', 'CAMBIATO'), (SELECT COUNT(*) FROM produzione) - @q0) AS t_trigger;`n"
$dupSql = @'
SELECT CONCAT_WS('|', q.ArticoliId, q.tutte) AS ksval FROM (SELECT x.ArticoliId, CAST(SUM(x.q * x.n) AS DECIMAL(20,3)) AS tutte, SUM(x.n - 1) AS doppie
 FROM (SELECT r.ArticoliId, r.Qnt * t.Segno AS q, COUNT(*) AS n FROM documentirighe r JOIN documenti d ON d.id = r.DocumentiId JOIN tipodocumenti t ON t.id = d.TipoDocumentiId JOIN utenti u ON u.id = d.UtentiId JOIN documentipie p ON p.DocumentiId = d.id
  WHERE t.Segno <> 0 AND r.ArticoliId > 0 GROUP BY r.ArticoliId, r.DocumentiId, r.Qnt, t.Segno, r.QntEvasa, r.QntEvadibile, r.prezzo, r.sc1, r.sc2, r.sc3, r.iva) x GROUP BY x.ArticoliId HAVING doppie > 0) q ORDER BY q.ArticoliId LIMIT 1;
SELECT ArticoliId AS semplice FROM (SELECT r.ArticoliId, COUNT(*) n, COUNT(DISTINCT r.DocumentiId) d FROM documentirighe r WHERE r.ArticoliId > 0 GROUP BY r.ArticoliId HAVING n = d AND n BETWEEN 40 AND 80) z ORDER BY ArticoliId LIMIT 1;
'@
function Get-DocRows([string]$out) { return @($out -split "`n" | Where-Object { $_ -match "^[^\t]+\t(Carico|Scarico|No Mov\.)\t" }) }
function Get-Saldo([string]$out) { $s = [decimal]0; foreach ($l in (Get-DocRows $out)) { $c = $l -split "`t"; if ($c[1] -ne 'No Mov.') { $s += [decimal]::Parse($c[2], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture) } }; return [math]::Round($s, 3) }
function Get-Fra([string]$out, [string]$a, [string]$b) { $m = [regex]::Match($out, '(?s)\n' + $a + '\n(.*?)\n' + $b + '(\n|$)'); return $m.Groups[1].Value }
$mark = "(SELECT id FROM (SELECT id FROM articoli WHERE Codice LIKE 'KSPRD-%') ks)"
function Remove-TestData([string]$autoInc) {
    $sql = "DELETE FROM produzione_righe WHERE pArticoliId IN $mark;`nDELETE FROM produzione WHERE pArticoliId IN $mark;`nDELETE FROM articoli_distinta WHERE pArticoliId IN $mark;`nDELETE FROM articoli_padcom WHERE articoliid IN $mark;`nDELETE FROM articoli_costi WHERE ArticoliId IN $mark;`nDELETE FROM articoli_giacenze WHERE ArticoliId IN $mark;`nDELETE FROM articoli WHERE Codice LIKE 'KSPRD-%';`n"
    foreach ($p in ($autoInc -split ',')) { $kv = $p -split '='; if ($kv.Count -eq 2 -and $kv[1] -match '^\d+$') { $sql += 'ALTER TABLE ' + $kv[0] + ' AUTO_INCREMENT = ' + $kv[1] + ";`n" } }
    [void](Invoke-Sql ($sql + "SELECT 'ok' AS ksval;") -Write -Force)
}
$left = Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM articoli WHERE Codice LIKE 'KSPRD-%';") 'ksval'
if ($left -ne '0') { Write-Host '  ...  dati di prova rimasti da una corsa interrotta: rimossi'; Remove-TestData '' }
$state0 = Get-State
$parts0 = @($state0 -split '\|')
if ($parts0.Count -lt 7 -or $parts0[1] -notmatch '^articoli=\d+,') { Write-Host 'PRODUZIONE_DB STOP: stato del LAB non leggibile'; exit 1 }
$applied = ($parts0[0] -eq '2')
if ($applied) { Write-Host '  ...  il LAB ha gia lo schema della produzione: rollback finale saltato' }
$fwd = Lab-Script 'forward' $labDb $labAcct
$rtn = Lab-Script 'routine' $labDb $labAcct
$rbk = $confSql + (Lab-Script 'rollback' $labDb $labAcct)
$stop = 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'
try {
    $o1 = Invoke-Sql (Get-Script $doc 'forward') -Write -Force
    $o2 = Invoke-Sql (Get-Script $doc 'routine') -Write -Force
    $o3 = Invoke-Sql ($confSql + (Get-Script $doc 'rollback')) -Write -Force
    $o4 = Invoke-Sql (Lab-Script 'rollback' $labDb $labAcct) -Write -Force
    Check ($o1.Contains($stop) -and $o2.Contains($stop) -and $o3.Contains($stop) -and $o4.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and $state0 -eq (Get-State)) 'L01 database, account o conferma mancanti, in --force: STOP e nessuna scrittura'
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb $labAcct)
    Check ($o.Contains('PRODUZIONE_DB_PREFLIGHT_OK')) 'L02 preflight OK'
    $d = Invoke-Sql $dupSql
    $doppio = (Get-Value $d 'ksval') -split '\|'; $semplice = Get-Value $d 'semplice'
    $callSempl = "CALL ArticoloInDocumenti($semplice);"; $callDoppio = "CALL ArticoloInDocumenti($($doppio[0]));"
    $prima = Get-DocRows (Invoke-Sql $callSempl); $saldoPrima = Get-Saldo (Invoke-Sql $callDoppio)
    if (-not $applied) {
        $o = Invoke-Sql $rtn -Write -Force
        Check ($o.Contains('KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE') -and $state0 -eq (Get-State)) 'L03 routine prima del forward, in --force: nessuna scrittura'
    }
    $o = Invoke-Sql $fwd -Write
    Check ($o.Contains('PRODUZIONE_DB_FORWARD_OK')) 'L04 forward OK'
    if (-not $applied) {
        $o = Invoke-Sql "START TRANSACTION; SET @c = (SELECT ArticoliId FROM articoli_giacenze WHERE MagazziniId = 1 ORDER BY id LIMIT 1); SET @g = (SELECT Giacenza FROM articoli_giacenze WHERE MagazziniId = 1 AND TCid = -1 AND ArticoliId = @c); CALL Newproduzione(1, CURDATE(), @c, 2, @x); SELECT Giacenza - @g AS ksval FROM articoli_giacenze WHERE MagazziniId = 1 AND TCid = -1 AND ArticoliId = @c; ROLLBACK;" -Write -Force
        Check ((Get-Value $o 'ksval') -match '^2(\.0+)?$') 'L05 fra forward e routine il programma vecchio lavora come prima'
        Remove-TestData $parts0[1]
    }
    $o = Invoke-Sql $rtn -Write
    Check ($o.Contains('PRODUZIONE_DB_ROUTINE_OK')) 'L06 routine OK'
    $s2 = Get-State
    $o = Invoke-Sql ($fwd + "`n" + $rtn) -Write
    Check ($o.Contains('PRODUZIONE_DB_FORWARD_OK') -and $o.Contains('PRODUZIONE_DB_ROUTINE_OK') -and $s2 -eq (Get-State)) 'L07 forward e routine ripetuti: stesso stato'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb $labAcct)
    Check ($o.Contains('PRODUZIONE_DB_VERIFY_OK')) 'L08 verify OK'

    $dopo = Get-DocRows (Invoke-Sql $callSempl); $o = Invoke-Sql $callDoppio
    Check ($prima.Count -ge 40 -and ($prima -join "`n") -eq ($dopo -join "`n")) ('K01 Articolo in Documenti: ' + $prima.Count + ' righe identiche e nello stesso ordine per un articolo senza righe uguali')
    $vero = [decimal]::Parse($doppio[1], [Globalization.CultureInfo]::InvariantCulture)
    Check ((Get-Saldo $o) -eq $vero -and ($applied -or $saldoPrima -ne $vero)) ('K02 righe uguali dello stesso documento contate tutte (prima ' + $saldoPrima + ', ora ' + $vero + ')')

    $o = Invoke-Sql $setupSql -Write
    $g0 = 'C1/1/-1/10.00000 C1/1/5/50.00000 C1/2/-1/100.00000 C2/1/-1/20.00000 C4/1/-1/0.99960 P1/1/-1/1.00000 P1/2/-1/7.00000'
    if ((Get-Value $o 't_setup') -ne $g0) { throw ('dati di prova non creati: ' + (Get-Value $o 't_setup')) }
    $o = Invoke-Sql $t1 -Write -Force
    $g1 = $g0.Replace('C1/1/-1/10.00000', 'C1/1/-1/7.00000').Replace('C2/1/-1/20.00000', 'C2/1/-1/14.00000').Replace('P1/1/-1/1.00000', 'P1/1/-1/3.00000')
    Check ((Get-Value $o 't_produce') -eq $g1) 'P01 produce 2: prodotto +2, componenti -3 e -6, solo magazzino 1 senza taglia'
    Check ((Get-Value $o 't_testata') -eq '1/1/2.000/K/13.00000/per Natale/prova/0/1/KSPRD-P1') 'P02 testata: numero, data, quantita, tipo, costo del giorno, nota, utente'
    Check ((Get-Value $o 't_righe') -eq 'C2/6.00000/3.000/rosso C1/3.00000/1.500/N') 'P03 righe: quantita totale e unitaria, nell ordine della distinta, senza la manodopera'
    $rc = @(Get-DocRows (Get-Fra $o 'doc_c1' 'doc_p1')); $rp = @(Get-DocRows (Get-Fra $o 'doc_p1' 'doc_fine'))
    Check ($rc.Count -eq 1 -and $rc[0] -match "^Produzione\tScarico\t-3(\.0+)?\t.*\tUsato per KSPRD-P1\t" -and $rp.Count -eq 1 -and $rp[0] -match "^Produzione\tCarico\t2(\.0+)?\t.*\tProdotto in casa\t") 'P04 Articolo in Documenti mostra la produzione: scarico del componente, carico del prodotto'
    Check ((Get-Value $o 't_doppio') -eq ('1|1|' + $g1)) 'P05 stessa richiesta due volte (doppio clic): una produzione sola'
    Check ((Get-Value $o 't_annulla') -eq ('1|' + $g0 + '|1/altro/1') -and (Get-Value $o 't_annulla2') -eq $g0) 'P06 annullo: giacenze identiche a prima, segnato chi e quando; secondo annullo senza effetto'
    Check (@(Get-DocRows (Get-Fra $o 'doc2_c1' 'doc2_fine')).Count -eq 0) 'P07 una produzione annullata non conta piu in Articolo in Documenti'
    Check ((Get-Errors $o) -eq 'RICHIESTA_GIA_USATA,GIA_ANNULLATA') 'P08 errori previsti, e solo quelli'

    $o = Invoke-Sql $t2 -Write -Force
    $g2 = $g0.Replace('C1/1/-1/10.00000', 'C1/1/-1/4.00000').Replace('C2/1/-1/20.00000', 'C2/1/-1/8.00000').Replace('P1/1/-1/1.00000', 'P1/1/-1/5.00000')
    Check ((Get-Value $o 't_manca') -eq ('0|' + $g0)) 'Q01 20 pezzi di cui 9 impegnati, ne servono 12: avviso e niente scritto'
    Check ((Get-Value $o 't_prosegue') -eq $g2 -and (Get-Value $o 't_numero') -eq '1') 'Q02 con la conferma produce; numero seguente'
    Check ((Get-Value $o 't_storico') -eq $g0) 'Q03 annullo dopo aver cambiato la distinta: usa le quantita di allora'
    Check ((Get-Value $o 't_scarsi') -eq $g0) 'Q04 0,99960 non basta per 1; componente senza riga di giacenza: avviso, niente creato'
    $g4 = $g0.Replace('C4/1', 'C3/1/-1/-0.11655 C4/1') + ' P6/1/-1/0.35000'
    Check ((Get-Value $o 't_creata') -eq $g4) 'Q05 con la conferma crea le righe mancanti; cinque decimali esatti, giacenza negativa ammessa'
    Check ((Get-Value $o 't_uscito') -eq ('0|' + $g4.Replace('P6/1/-1/0.35000', 'P6/1/-1/0.00000')) -and (Get-Value $o 't_uscito_si') -eq ('1|' + $g4.Replace('P6/1/-1/0.35000', 'P6/1/-1/-0.35000').Replace('-0.11655', '0.00000'))) 'Q06 prodotto gia uscito: avviso, annullo solo con la conferma'
    Check ((Get-Errors $o) -eq 'COMPONENTI_MANCANTI,COMPONENTI_MANCANTI,COMPONENTI_MANCANTI,PRODOTTO_GIA_USCITO') 'Q07 errori previsti, e solo quelli'

    $o = Invoke-Sql $t3 -Write -Force
    Check ((Get-Value $o 't_rifiuti') -eq 'invariato|0|1') 'R01 tredici richieste non valide: niente scritto, blocco rilasciato'
    Check ((Get-Errors $o) -eq 'QUANTITA_NON_VALIDA,QUANTITA_NON_VALIDA,QUANTITA_NON_VALIDA,RICHIESTA_NON_VALIDA,RICHIESTA_NON_VALIDA,DISTINTA_SOLO_COSTO,SENZA_DISTINTA,SENZA_COMPONENTI,DISTINTA_CAMBIATA,DISTINTA_CAMBIATA,ARTICOLO_INESISTENTE,INESISTENTE' -and $o.Contains('ERROR 1568')) 'R02 ogni rifiuto col suo codice; dentro una transazione aperta si ferma'
    $o = Invoke-Sql $t4 -Write -Force
    Check ((Get-Value $o 't_trigger') -eq 'invariato|0' -and (Get-Errors $o) -eq 'DATABASE_NON_ALLINEATO,DATABASE_NON_ALLINEATO') 'R03 database con un trigger vecchio rimasto: si ferma e non muove niente'

    $s3 = Get-State
    $o = Invoke-Sql $rbk -Write -Force
    Check ($o.Contains('KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE') -and $s3 -eq (Get-State)) 'B01 rollback con produzioni registrate, in --force: nessuna scrittura'
} catch {
    Write-Host ('  FAIL prova interrotta: ' + $_.Exception.Message); $labFails.Add('prova interrotta')
} finally {
    Remove-TestData $parts0[1]
    if (-not $applied) {
        $o = Invoke-Sql $rbk -Write
        Check ($o.Contains('PRODUZIONE_DB_ROLLBACK_OK')) 'B02 rollback OK'
        Remove-TestData $parts0[1]
    }
    $end = Get-State
    Check ($state0 -eq $end) 'Z01 LAB identico a prima: colonne, indici, viste, routine, trigger, dati, contatori'
    if ($state0 -ne $end) { Write-Host ('       prima: ' + $state0); Write-Host ('       dopo:  ' + $end) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('PRODUZIONE_DB FAIL: ' + $labFails.Count); exit 1 }
Write-Host 'PRODUZIONE_DB PASS'
exit 0
