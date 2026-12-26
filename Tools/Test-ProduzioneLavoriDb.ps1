[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [switch]$NoStatic, [switch]$SoloBase, [string]$DocPath)

# GESTIONALE-PRODUZIONE-SERIALI-1A (prima LAVORI-1A). Database dei lavori di produzione e dei numeri di serie: colonne e viste nuove, routine ProduzioneLavoroSalva, ProduzioneLavoroPronto e
# ProduzioneLavoroAnnulla, ProduzioneSalva, ProduzioneAnnulla e ArticoloInDocumenti aggiornate.
# (A) regole statiche su docs/PRODUZIONE_LAVORI_DB_SCRIPTS.md, con mutanti.
# (B) LAB MySQL 8.4: se manca applica prima lo script di base (docs/PRODUZIONE_DB_SCRIPTS.md), poi quello dei lavori; impegno dei componenti, pronto, annullo,
#     ordini, rifiuti, trigger vecchi, due operatori insieme, rollback. Articoli KSPRL- e un ordine di prova, tolti alla fine: il LAB torna com'era.
# -DocPath, -NoStatic e -SoloBase servono alle mutazioni di comportamento. Solo ASCII. Mai segreti ne nomi di clienti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\PRODUZIONE_LAVORI_DB_SCRIPTS.md' }
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'PRODUZIONE_LAVORI_DB FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$docBase = [IO.File]::ReadAllText((Join-Path $root 'docs\PRODUZIONE_DB_SCRIPTS.md'), $utf8)
$tag = '20261226_PRODUZIONE_LAVORI_DB_1B_'
$tag1A = '20261226_PRODUZIONE_LAVORI_DB_1A_'
$tagBase = '20261224_PRODUZIONE_DB_1A_'
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$conf = 'COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1'
$rw = "'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');"
$run = "`nPREPARE ks_st FROM @ks_s;`nEXECUTE ks_st;"
$lockPre = 'SET @ks_s = IF(' + $guard + ' AND @ks_pre = 1, ' + $rw
$lockRb = 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ' AND @ks_pre = 1, ' + $rw
$lavori = @('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla')
$seriali = @('ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli')
$tutte = ($lavori + $seriali + @('Newproduzione_seriali', 'Modproduzione_seriali', 'Delproduzione_seriali', 'ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti')) -join '|'
function Get-Script([string]$d, [string]$t, [string]$k) {
    $m = [regex]::Match($d, '(?s)## ' + $t + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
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
    foreach ($k in @('preflight', 'forward', 'routine', 'verify', 'rollback')) {
        $s = Get-Script $d $tag $k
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
                if (-not (($k -eq 'routine' -or $k -eq 'rollback') -and ($line -cmatch ('^DROP PROCEDURE IF EXISTS (' + $tutte + ');$')))) { $fails.Add('D08 scrittura fuori da PREPARE ' + $k) }
            }
            if ($line -match "'(ALTER TABLE|CREATE TABLE|CREATE OR REPLACE VIEW|DROP VIEW|DROP TABLE|DELETE FROM|INSERT INTO|UPDATE) ") {
                $prefix = if ($k -eq 'rollback') { 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', IF(@ks_pre = 1, IF(' } else { 'SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, IF(' }
                if (-not $line.StartsWith($prefix)) { $fails.Add('D09 scrittura senza controllo ' + $k) }
            }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not $s.Contains('READ WRITE')) ('D11 sola lettura ' + $k) }
    }
    $f = Get-Script $d $tag 'forward'
    if ($null -ne $f) {
        T ($f.IndexOf($lockPre + $run) -ge 0 -and $f.IndexOf("'ALTER TABLE") -gt $f.IndexOf($lockPre + $run)) 'F01 sessione bloccata prima della prima scrittura'
        T ([regex]::Matches($f, "'ALTER TABLE produzione(_righe)? ADD COLUMN ").Count -eq 7 -and [regex]::Matches($f, "'CREATE OR REPLACE VIEW ").Count -eq 4 -and [regex]::Matches($f, ' ADD INDEX ').Count -eq 3) 'F02 sette colonne, tre indici, quattro viste'
        T (-not ($f -match "(?i)DROP COLUMN|MODIFY COLUMN|'CREATE TABLE|'DELETE FROM|'UPDATE |'INSERT INTO|'ALTER TABLE articoli|'ALTER TABLE documenti")) 'F03 nessun dato cambiato, nessuna altra tabella'
    }
    $r = Get-Script $d $tag 'routine'
    if ($null -ne $r) {
        T ($r.IndexOf($lockPre + $run) -ge 0 -and $r.IndexOf('DROP PROCEDURE IF EXISTS') -gt $r.IndexOf($lockPre + $run)) 'R01 sessione bloccata prima delle routine'
        T ([regex]::Matches($r, '(?m)^CREATE PROCEDURE ').Count -eq 8 -and -not ($r -match '(?m)^CREATE TRIGGER')) 'R02 otto routine create'
        foreach ($n in $lavori) {
            $b = Get-Body $r $n
            T ($b.Contains("SET TRANSACTION ISOLATION LEVEL READ COMMITTED;`n  START TRANSACTION;") -and $b.IndexOf('GET_LOCK') -ge 0 -and $b.IndexOf('GET_LOCK') -lt $b.IndexOf('START TRANSACTION')) ('R03 blocco, isolamento, transazione in quest ordine ' + $n)
            T ($b.Contains('AND g.TCid = -1 FOR UPDATE;') -and $b.Contains('j ORDER BY j.a;')) ('R04 giacenze bloccate in ordine di articolo ' + $n)
            T (-not ($b -match 'documentirighe SET|UPDATE documenti|INSERT INTO documenti|logmovimenti|movimentimagazzino')) ('R05 gli ordini non si toccano ' + $n)
            T ([regex]::Matches($b, 'g\.Impegnata = CAST\(GREATEST\(').Count -eq 1) ('R06 impegno mai sotto quello degli altri lavori ' + $n)
        }
        foreach ($n in $seriali) {
            $b = Get-Body $r $n
            T ($b.Contains("SET TRANSACTION ISOLATION LEVEL READ COMMITTED;`n  START TRANSACTION;") -and $b.IndexOf('GET_LOCK') -ge 0 -and $b.IndexOf('GET_LOCK') -lt $b.IndexOf('START TRANSACTION') -and -not ($b -match 'articoli_giacenze|UPDATE ')) ('R08 blocco e transazione, nessuna giacenza ' + $n)
        }
        T (-not ((Get-Body $r 'ProduzioneLavoroSalva') -match 'g\.Giacenza =|SET g\.Giacenza') -and -not ((Get-Body $r 'ProduzioneLavoroAnnulla') -match 'g\.Giacenza =|SET g\.Giacenza')) 'R07 la giacenza si muove solo a lavoro pronto'
    }
    $b = Get-Script $d $tag 'rollback'
    if ($null -ne $b) {
        T ($b.IndexOf($lockRb + $run) -ge 0 -and $b.IndexOf('DROP PROCEDURE IF EXISTS') -gt $b.IndexOf($lockRb + $run)) 'B01 rollback solo con conferma e precondizioni'
        T ($b.Contains('SET @ks_pre = IF(@ks_pre = 1 AND @ks_d1 = 0 AND @ks_d2 = 0, 1, 0);')) 'B02 rollback rifiutato con lavori aperti'
        T ([regex]::Matches($b, '(?m)^CREATE PROCEDURE ').Count -eq 6 -and [regex]::Matches($b, 'DROP COLUMN ').Count -eq 7 -and [regex]::Matches($b, 'DROP INDEX ').Count -eq 3) 'B03 rollback completo'
    }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
if (-not $NoStatic) {
    if ((Test-Static $doc).Count -gt 0) { Write-Host 'PRODUZIONE_LAVORI_DB FAIL (statico): LAB non eseguito'; exit 1 }
    Write-Host '  ok   script del documento (regole statiche)'
    if (-not $SkipMutants) {
        $mutants = @(
            @{ Id = 'M01 scrittura senza controllo'; Old = ('SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0'); New = 'SET @ks_s = IF(1 = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0' },
            @{ Id = 'M02 rollback anche con lavori aperti'; Old = '@ks_pre = 1 AND @ks_d1 = 0 AND @ks_d2 = 0'; New = '@ks_pre = 1 AND @ks_d2 = 0' },
            @{ Id = 'M03 impegno che puo scendere sotto gli altri'; Old = 'g.Impegnata = CAST(GREATEST('; New = 'g.Impegnata = CAST(LEAST(' }
        )
        $survived = @()
        foreach ($mu in $mutants) {
            if (-not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
            if ((Test-Static ($doc.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
        }
        if ($survived.Count -gt 0) { Write-Host ('PRODUZIONE_LAVORI_DB FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
        Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
    }
}
if ($SkipLab) { Write-Host 'PRODUZIONE_LAVORI_DB PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
# Stesso lucchetto dei test del sito LAB: anche loro scrivono ordini, e il confronto prima/dopo di questa prova li vedrebbe.
$lucchetto = $null
for ($i = 0; $i -lt 180 -and $null -eq $lucchetto; $i++) {
    try { $lucchetto = [IO.File]::Open('C:\Temp\KeepStoreLabSiteTests.lock', [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) } catch { Start-Sleep -Seconds 10 }
}
if ($null -eq $lucchetto) { Write-Host 'PRODUZIONE_LAVORI_DB STOP: LAB occupato da un altra prova'; exit 1 }
$tmp = Join-Path $env:TEMP ('ks-lavori-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$labFails = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name, [string]$visto = '') { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); if ($visto) { Write-Host ('       visto: ' + $visto.Substring(0, [Math]::Min(700, $visto.Length))) }; $labFails.Add($name) } }
function Get-SqlArgs([string]$sql, [switch]$Write, [switch]$Force) {
    $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
    $a = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $labSql, '-SqlFile', $f, '-MaxChars', '400000')
    if ($Write) { $a += '-Write' }
    if ($Force) { $a += '-Force' }
    return ,$a
}
function Invoke-Sql([string]$sql, [switch]$Write, [switch]$Force) { $a = Get-SqlArgs $sql -Write:$Write -Force:$Force; return (@($null | & powershell.exe @a) -join "`n") }
function Get-Value([string]$out, [string]$label) {
    $lines = $out -split "`n"
    for ($i = 0; $i -lt $lines.Count - 1; $i++) { if ($lines[$i].Trim() -eq $label) { return $lines[$i + 1].Trim() } }
    return ''
}
function Get-Errors([string]$out) { return (@([regex]::Matches($out, 'ERROR 1644 \(45000\) at line \d+: KEEPSTORE_PRODUZIONE_(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',') }
$labDb = 'keepstore_regorder_lab_20261025'
function Lab-Script([string]$d, [string]$t, [string]$k) {
    $s = [regex]::Replace((Get-Script $d $t $k), "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $labDb + "';")
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = 'ks_claude_lab';")
}
$confSql = "SET @KeepStoreConfirmProduzioneLavoriRollback = 1;`n"
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'PRODUZIONE_LAVORI_DB STOP: LAB non riconosciuto o non 8.4'; exit 1 }
$contatori = "'articoli', 'articoli_giacenze', 'articoli_distinta', 'articoli_padcom', 'articoli_tagliecolori', 'produzione', 'produzione_righe', 'produzione_seriali', 'documenti', 'documentirighe', 'documentidestinazioni'"
$stateSql = @"
SET SESSION group_concat_max_len = 1000000;
SET SESSION information_schema_stats_expiry = 0;
SELECT CONCAT_WS('|',
  (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneLavoroSalva')),
  (SELECT GROUP_CONCAT(CONCAT(TABLE_NAME, '=', COALESCE(AUTO_INCREMENT, 1)) ORDER BY TABLE_NAME SEPARATOR ',') FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ($contatori)),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, 'NULL'), COALESCE(COLLATION_NAME, '-')) ORDER BY TABLE_NAME, ORDINAL_POSITION SEPARATOR ';')) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE '%produzione%'),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, INDEX_NAME, NON_UNIQUE, COLUMN_NAME) ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';')) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'produzione%'),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', r.ROUTINE_NAME, r.SQL_MODE, SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256)) ORDER BY r.ROUTINE_NAME SEPARATOR ';')) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND (r.ROUTINE_NAME LIKE '%produzione%' OR r.ROUTINE_NAME = 'ArticoloInDocumenti')),
  (SELECT MD5(GROUP_CONCAT(CONCAT(TABLE_NAME, SHA2(VIEW_DEFINITION, 256)) ORDER BY TABLE_NAME SEPARATOR ';')) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE '%produzione%'),
  (SELECT COUNT(*) FROM produzione_seriali),
  (SELECT COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(',', TRIGGER_NAME, EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION, SQL_MODE, REGEXP_REPLACE(CONVERT(ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', '')) ORDER BY TRIGGER_NAME SEPARATOR ';')), '-') FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE LIKE 'produzione%')
) AS ksval;
CHECKSUM TABLE articoli, articoli_giacenze, articoli_costi, articoli_padcom, articoli_distinta, articoli_tagliecolori, produzione, produzione_righe, produzione_seriali, documenti, documentirighe, documentidestinazioni, triggerstatus;
"@
function Get-State {
    $o = Invoke-Sql $stateSql
    return ((Get-Value $o 'ksval') + '|' + (@([regex]::Matches($o, '(?m)^\S+\.(\w+)\t(\d+)\s*$') | ForEach-Object { $_.Groups[1].Value + ':' + $_.Groups[2].Value }) -join ','))
}
$cods = @('c1', 'c2', 'c3', 'c4', 'cv', 'p1', 'p2', 'pv', 'ps', 'pn')
$idsSql = "SET SESSION group_concat_max_len = 1000000;`n" + ((@($cods | ForEach-Object { "SET @$_ = (SELECT id FROM articoli WHERE Codice = 'KSPRL-" + $_.ToUpper() + "');" }) + "SET @d = (SELECT id FROM documenti WHERE NoteInterne = 'KSPRL');" + "SET @r1 = (SELECT MIN(id) FROM documentirighe WHERE DocumentiId = @d);") -join "`n") + "`nSET @r2 = @r1 + 1;`n"
$giac = "(SELECT GROUP_CONCAT(CONCAT_WS('/', SUBSTRING(a.Codice, 7), CAST(g.Giacenza AS DECIMAL(15,3)), CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(15,3))) ORDER BY a.Codice, g.TCid SEPARATOR ' ') FROM articoli_giacenze g JOIN articoli a ON a.id = g.ArticoliId WHERE a.Codice LIKE 'KSPRL-%' AND g.MagazziniId = 1)"
$impSql = "SELECT CONCAT_WS('|', COUNT(*), COALESCE(MAX(d.id), 0), COALESCE(SUM(d.id), 0), COALESCE((SELECT MAX(p.TipoDistinta) FROM articoli_padcom p WHERE p.articoliid = @x), '-')) INTO @i FROM articoli_distinta d WHERE d.pArticoliId = @x;"
function U([int]$n) { return "'00000000-0000-4000-8000-0000000001" + $n.ToString('00') + "'" }
function Lavoro([string]$id, [string]$art, [string]$qnt, [string]$rich, [string]$vers = 'NULL', [string]$righe = 'NULL', [string]$ordine = 'NULL', [string]$prosegui = '0', [string]$stato = '0') {
    return "SET @x = @$art; $impSql`nCALL ProduzioneLavoroSalva($id, @x, $qnt, $stato, '2027-01-20', $ordine, ' urgente ', $righe, @i, $rich, $vers, 'prova', $prosegui, @n);`n"
}
$cp = '(SELECT id FROM (SELECT id FROM articoli WHERE Codice LIKE ''KSPRL-%'') ks)'
function Remove-TestData([string]$autoInc) {
    $sql = "SET @d = (SELECT MIN(id) FROM documenti WHERE NoteInterne = 'KSPRL');`nDELETE FROM documentirighe WHERE DocumentiId = @d;`nDELETE FROM documentidestinazioni WHERE DocumentiId = @d;`nDELETE FROM documenti WHERE id = @d;`n" +
        "DELETE FROM produzione_seriali WHERE ProduzioneId IN (SELECT id FROM produzione WHERE pArticoliId IN $cp);`nDELETE FROM produzione_righe WHERE pArticoliId IN $cp;`nDELETE FROM produzione WHERE pArticoliId IN $cp;`nDELETE FROM articoli_distinta WHERE pArticoliId IN $cp;`nDELETE FROM articoli_padcom WHERE articoliid IN $cp;`nDELETE FROM articoli_costi WHERE ArticoliId IN $cp;`n" +
        "DELETE FROM articoli_tagliecolori WHERE ArticoliId IN $cp;`nDELETE FROM articoli_giacenze WHERE ArticoliId IN $cp;`nDELETE FROM articoli WHERE Codice LIKE 'KSPRL-%';`n"
    foreach ($p in ($autoInc -split ',')) { $kv = $p -split '='; if ($kv.Count -eq 2 -and $kv[1] -match '^\d+$') { $sql += 'ALTER TABLE ' + $kv[0] + ' AUTO_INCREMENT = ' + $kv[1] + ";`n" } }
    [void](Invoke-Sql ($sql + "SELECT 'ok' AS ksval;") -Write -Force)
}
function Get-Trigger([string]$n) { return [regex]::Match((Get-Script $docBase $tagBase 'rollback'), '(?s)DELIMITER \$\$\nCREATE TRIGGER ' + $n + ' .*?END\$\$\nDELIMITER ;').Value }
$zero = "UPDATE articoli_giacenze g JOIN articoli a ON a.id = g.ArticoliId SET g.Giacenza = CASE a.Codice WHEN 'KSPRL-C1' THEN 10 WHEN 'KSPRL-C2' THEN 20 WHEN 'KSPRL-C4' THEN 5 WHEN 'KSPRL-P1' THEN 1 ELSE 0 END, g.Impegnata = IF(a.Codice = 'KSPRL-C2', 9, 0) WHERE a.Codice LIKE 'KSPRL-%';`nDELETE FROM produzione_seriali WHERE ProduzioneId IN (SELECT id FROM produzione WHERE pArticoliId IN $cp);`nDELETE FROM produzione_righe WHERE pArticoliId IN $cp;`nDELETE FROM produzione WHERE pArticoliId IN $cp;`n"
$setupSql = @'
SET @m = (SELECT MIN(id) FROM articoli WHERE Abilitato = 1);
INSERT INTO articoli (Codice, Descrizione1, Abilitato, PrezzoAcquisto, iva, SettoriId, CategorieId, TipologieId, GruppiId, SottoGruppiId, MarcheId)
SELECT CONCAT('KSPRL-', x.c), CONCAT('ks prova lavori ', x.c), 1, 2, 27, s.SettoriId, s.CategorieId, s.TipologieId, s.GruppiId, s.SottoGruppiId, s.MarcheId
FROM (SELECT 'C1' c UNION ALL SELECT 'C2' UNION ALL SELECT 'C3' UNION ALL SELECT 'C4' UNION ALL SELECT 'CV' UNION ALL SELECT 'P1' UNION ALL SELECT 'P2' UNION ALL SELECT 'PV' UNION ALL SELECT 'PS' UNION ALL SELECT 'PN') x JOIN articoli s ON s.id = @m;
INSERT INTO documenti (TipoDocumentiId, DataDocumento, StatiId, UtentiId, NoteInterne, AziendeId) SELECT 4, CURDATE(), 1, MIN(id), 'KSPRL', 1 FROM utenti;
'@ + "`n" + $idsSql + @'
INSERT INTO documentirighe (DocumentiId, ArticoliId, Qnt, QntEvasa, QntEvadibile, MagazziniId, TCid) VALUES (@d, @p1, 3, 0, 3, 1, -1), (@d, @p2, 5, 2, 3, 0, -1), (@d, @pv, 1, 0, 1, 1, -1), (@d, @p1, 4, 0, 4, 2, -1), (@d, @c1, 2, 0, 2, 1, -1);
INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, Impegnata, TCid) VALUES (1, @c1, 0, 0, -1), (2, @c1, 100, 0, -1), (1, @c2, 0, 0, -1), (1, @c4, 0, 0, -1), (1, @p1, 0, 0, -1), (1, @p2, 0, 0, -1), (1, @cv, 3, 0, 5);
INSERT INTO articoli_tagliecolori (ArticoliId) VALUES (@pv);
CALL DistintaBaseSalva(@p1, 'K', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c2, 'Qnt', 3, 'Note', 'rosso'), JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1.5), JSON_OBJECT('ArticoliId', 0, 'Qnt', 1, 'Descrizione', 'Manodopera', 'Costo', 4)), @n);
CALL DistintaBaseSalva(@p2, 'A', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@pv, 'A', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1)), @n);
CALL DistintaBaseSalva(@ps, 'S', JSON_ARRAY(JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1)), @n);
'@ + "`n" + $zero + "SELECT CONCAT_WS('|', $giac, (SELECT COUNT(*) FROM documentirighe WHERE DocumentiId = @d)) AS t_setup;"
$g0 = 'C1/10.000/0.000 C2/20.000/9.000 C4/5.000/0.000 CV/0.000/0.000 P1/1.000/0.000 P2/0.000/0.000'
function G([string[]]$cambi) { $g = $g0; foreach ($c in $cambi) { $g = [regex]::Replace($g, '(^| )' + ($c -split '/')[0] + '/[-\d.]+/[-\d.]+', '$1' + $c) }; return $g }
$ordini = "(SELECT GROUP_CONCAT(CONCAT_WS('/', SUBSTRING(Codice, 7), CAST(InLavorazione AS DECIMAL(15,0)), CAST(DaProdurre AS DECIMAL(15,0))) ORDER BY DocumentiRigheId SEPARATOR ' ') FROM vproduzione_da_ordini WHERE DocumentiId = @d)"
function VRighe([string]$id) { return "(SELECT GROUP_CONCAT(CONCAT_WS('/', SUBSTRING(Codice, 7), CAST(Qnt AS DECIMAL(15,3)), CAST(Disponibile AS DECIMAL(15,3)), CAST(Manca AS DECIMAL(15,3)), COALESCE(Note, 'N')) ORDER BY id SEPARATOR ' ') FROM vproduzione_lavori_righe WHERE ProduzioneId = $id)" }

# creazione, ripetizione, modifica, due lavori che si contendono un componente, pronto, annullo
$t1 = $idsSql + $zero + (Lavoro '0' 'p1' '2' (U 1)) + "SET @l1 = @n;`nSELECT CONCAT_WS('|', $giac, (SELECT CONCAT_WS('/', Stato, DataConsegna, Note, Versione, NProduzione > 0, DataPronto IS NULL, CostoUnitario) FROM vproduzione WHERE id = @l1)) AS t_crea;`n" +
    (Lavoro '0' 'p1' '3' (U 1)) + "SELECT CONCAT_WS('|', @n = @l1, (SELECT COUNT(*) FROM produzione WHERE pArticoliId = @p1), $giac, (SELECT Versione FROM produzione WHERE id = @l1)) AS t_ripeti;`n" +
    (Lavoro '@l1' 'p1' '1' 'NULL' '0' 'NULL' 'NULL' '0' '1') + "SELECT CONCAT_WS('|', $giac, (SELECT CONCAT_WS('/', Versione, Stato) FROM produzione WHERE id = @l1)) AS t_riduci;`n" +
    (Lavoro '@l1' 'p1' '5' 'NULL' '0') + (Lavoro '0' 'p1' '5' (U 1)) + "SELECT $giac AS t_vecchia;`n" +
    (Lavoro '@l1' 'p1' '1' 'NULL' '1' "JSON_ARRAY(JSON_OBJECT('ArticoliId', @c4, 'Qnt', 2, 'Note', ' bianco '), JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1.5))") + "SELECT CONCAT_WS('|', $giac, $(VRighe '@l1'), (SELECT COUNT(*) FROM articoli_distinta WHERE pArticoliId = @p1)) AS t_componenti;`n" +
    (Lavoro '0' 'p2' '9' (U 2)) + "SET @l2 = @n;`nSELECT CONCAT_WS('|', $giac, $(VRighe '@l1'), $(VRighe '@l2')) AS t_contesa;`n" +
    "CALL ProduzioneLavoroPronto(@l2, 0, 'altro', 0, @n);`nSELECT $giac AS t_manca;`nCALL ProduzioneLavoroPronto(@l2, 0, 'altro', 1, @n);`n" +
    "SELECT CONCAT_WS('|', @n = @l2, $giac, (SELECT CONCAT_WS('/', Stato, DataPronto = CURDATE(), UtentePronto, CostoUnitario, Versione) FROM produzione WHERE id = @l2), (SELECT SUM(QntImpegnata) FROM produzione_righe WHERE ProduzioneId = @l2)) AS t_pronto;`n" +
    "SELECT 'inizio' AS doc_c1; CALL ArticoloInDocumenti(@c1); SELECT 'fine' AS doc_fine;`n" +
    "CALL ProduzioneAnnulla(@l1, 'x', 1, @n);`nCALL ProduzioneLavoroPronto(@l2, 0, 'x', 1, @n);`nCALL ProduzioneLavoroAnnulla(@l2, 1, 'x', @n);`n" + (Lavoro '@l2' 'p2' '1' 'NULL' '0') +
    "CALL ProduzioneLavoroAnnulla(@l1, 1, 'x', @n);`nCALL ProduzioneLavoroAnnulla(@l1, 2, 'chi annulla', @n);`nSELECT CONCAT_WS('|', $giac, (SELECT CONCAT_WS('/', Annullata, UtenteAnnullo, Versione) FROM produzione WHERE id = @l1)) AS t_annulla;`n" +
    "CALL ProduzioneLavoroAnnulla(@l1, 3, 'x', @n);`nCALL ProduzioneAnnulla(@l2, 'x', 0, @n);`nSELECT $giac AS t_fine;`n"
# impegno azzerato a mano, altri lavori protetti, mai negativo; costo coi componenti veri; anno a cavallo
$t2 = $idsSql + $zero + (Lavoro '0' 'p1' '2' (U 3)) + "SET @l1 = @n;`n" + (Lavoro '0' 'p2' '2' (U 4)) + "SET @l2 = @n;`nUPDATE articoli_giacenze SET Impegnata = 0 WHERE ArticoliId = @c1;`n" + (Lavoro '@l1' 'p1' '1' 'NULL' '0') + "SELECT $giac AS t_azzerato;`n" +
    "CALL ProduzioneLavoroAnnulla(@l1, 1, 'x', @n);`nSELECT $giac AS t_protetto;`nUPDATE articoli_giacenze SET Impegnata = 0 WHERE ArticoliId = @c1;`nCALL ProduzioneLavoroAnnulla(@l2, 0, 'x', @n);`nSELECT $giac AS t_nonneg;`n" +
    (Lavoro '0' 'p1' '1' (U 5) 'NULL' "JSON_ARRAY(JSON_OBJECT('ArticoliId', @c4, 'Qnt', 2), JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1.5))") + "SET @l3 = @n;`nUPDATE produzione SET DataProduzione = CURDATE() - INTERVAL 40 DAY WHERE id = @l3;`nCALL ProduzioneLavoroPronto(@l3, 0, 'x', 0, @n);`n" +
    "SELECT CONCAT_WS('|', $giac, (SELECT CostoUnitario FROM produzione WHERE id = @l3), DATE_FORMAT(CURDATE(), '%Y-%m-%d')) AS t_costo;`nSELECT 'inizio' AS doc_p1; CALL ArticoloInDocumenti(@p1); SELECT 'fine' AS doc_fine;`n" +
    (Lavoro '0' 'p1' '1' (U 6) 'NULL' "JSON_ARRAY(JSON_OBJECT('ArticoliId', @c3, 'Qnt', 0.333))") + "SELECT CONCAT_WS('|', $giac, $(VRighe '@n')) AS t_senzariga;`n" +
    "SET @x = @p2; $impSql`nCALL ProduzioneSalva(@x, 1, @i, $(U 7), 'subito', '', 0, @n);`nSELECT CONCAT_WS('/', Stato, DataPronto = CURDATE(), UtentePronto) AS t_subito FROM produzione WHERE id = @n;`n"
# ordini
$av = "(SELECT OrdineAvviso FROM vproduzione WHERE id = @l1)"
$t3 = $idsSql + $zero + "SELECT $ordini AS o_inizio;`n" + (Lavoro '0' 'p1' '2' (U 8) 'NULL' 'NULL' '@r1') + "SET @l1 = @n;`nSELECT CONCAT_WS('|', $ordini, (SELECT CONCAT_WS('/', DocumentiId = @d, NDocumento > 0, Cliente <> '', OrdineAvviso = '') FROM vproduzione WHERE id = @l1)) AS o_uno;`n" +
    (Lavoro '0' 'p1' '2' (U 9) 'NULL' 'NULL' '@r1') + (Lavoro '0' 'p1' '2' (U 9) 'NULL' 'NULL' '@r1' '1') + "SET @l2 = @n;`nSELECT $ordini AS o_forzato;`nCALL ProduzioneLavoroAnnulla(@l2, 0, 'x', @n);`n" + (Lavoro '0' 'p2' '1' (U 10) 'NULL' 'NULL' '@r1') +
    "UPDATE documentirighe SET Qnt = 1 WHERE id = @r1; SELECT $av AS o_meno; UPDATE documentirighe SET Qnt = 3, ArticoliId = @p2 WHERE id = @r1; SELECT $av AS o_articolo; UPDATE documentirighe SET ArticoliId = @p1 WHERE id = @r1;`n" +
    "UPDATE documenti SET StatiId = 3 WHERE id = @d; SELECT CONCAT_WS('|', $av, COALESCE($ordini, 'nessuna')) AS o_annullato; UPDATE documenti SET StatiId = NULL WHERE id = @d; SELECT COALESCE($ordini, 'nessuna') AS o_senzastato; UPDATE documenti SET StatiId = 1 WHERE id = @d;`n" +
    "CALL ProduzioneLavoroPronto(@l1, 0, 'x', 1, @n);`nSELECT $ordini AS o_pronto;`nUPDATE documentirighe SET QntEvasa = 2, QntEvadibile = 1 WHERE id = @r1;`nSELECT $ordini AS o_spedito;`nUPDATE documentirighe SET QntEvasa = 0, QntEvadibile = 3 WHERE id = @r1;`n" +
    (Lavoro '0' 'p2' '1' (U 11) 'NULL' 'NULL' '@r2') + "SET @l1 = @n;`nDELETE FROM documentirighe WHERE id = @r2; SELECT $av AS o_tolta;`n"
# rifiuti
$riga = { param($r) "JSON_ARRAY($r)" }
$ok1 = "JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1)"
$t4 = $idsSql + $zero + "SET @g0 = $giac;`n" + (Lavoro '0' 'p1' '0' (U 20)) + (Lavoro '0' 'p1' '1.005' (U 20)) + (Lavoro '0' 'p1' '1' (U 20) 'NULL' 'NULL' 'NULL' '0' '2') + (Lavoro '0' 'p1' '1' "'corta'") + (Lavoro '0' 'pn' '1' (U 20)) + (Lavoro '0' 'ps' '1' (U 20)) +
    (Lavoro '0' 'p1' '1' (U 20) 'NULL' "'non json'") + (Lavoro '0' 'p1' '1' (U 20) 'NULL' "'{}'") + (Lavoro '0' 'p1' '1' (U 20) 'NULL' "'[]'") + (Lavoro '0' 'p1' '1' (U 20) 'NULL' (& $riga "JSON_OBJECT('ArticoliId', @c1, 'Qnt', 1.0005)")) + (Lavoro '0' 'p1' '1' (U 20) 'NULL' (& $riga "JSON_OBJECT('ArticoliId', @c1)")) +
    (Lavoro '0' 'p1' '1' (U 20) 'NULL' (& $riga "JSON_OBJECT('ArticoliId', @p1, 'Qnt', 1)")) + (Lavoro '0' 'p1' '1' (U 20) 'NULL' (& $riga "JSON_OBJECT('ArticoliId', 2000000000, 'Qnt', 1)")) + (Lavoro '0' 'p1' '1' (U 20) 'NULL' (& $riga "$ok1, $ok1")) +
    (Lavoro '0' 'p1' '1' (U 20) 'NULL' (& $riga "JSON_OBJECT('ArticoliId', @cv, 'Qnt', 1)")) + (Lavoro '0' 'pv' '1' (U 20)) + "CALL ProduzioneLavoroSalva(0, @p1, 1, 0, NULL, NULL, '', NULL, 'vecchia', $(U 20), NULL, 'x', 0, @n);`n" +
    (Lavoro '2000000000' 'p1' '1' 'NULL' '0') + "CALL ProduzioneLavoroPronto(2000000000, 0, 'x', 1, @n);`nCALL ProduzioneLavoroAnnulla(NULL, 0, 'x', @n);`nSET @x = @pv; $impSql`nCALL ProduzioneSalva(@x, 1, @i, $(U 20), 'x', '', 1, @n);`n" +
    "SELECT CONCAT_WS('|', IF(@g0 = $giac, 'invariato', 'CAMBIATO'), (SELECT COUNT(*) FROM produzione WHERE pArticoliId IN $cp), IS_FREE_LOCK(LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64))) AS t_rifiuti;`n"
# trigger del 2010 rimasti: anche quando togliere e rimettere le righe si compensa
$t5 = $idsSql + $zero + (Lavoro '0' 'p1' '2' (U 30)) + "SET @l1 = @n; SET @g0 = $giac;`n"
$t5 += (Get-Trigger 'CaricaArticoloPadreProduzione') + "`n" + (Lavoro '0' 'p1' '1' (U 31)) + "DROP TRIGGER IF EXISTS CaricaArticoloPadreProduzione;`n"
$t5 += (Get-Trigger 'ScaricaArticoliDaProduzione') + "`n" + (Get-Trigger 'CaricaArticoliDaProduzione') + "`n" + (Lavoro '@l1' 'p1' '1' 'NULL' '0') + (Lavoro '@l1' 'p1' '2' 'NULL' '0' (& $riga "JSON_OBJECT('ArticoliId', @c4, 'Qnt', 1), JSON_OBJECT('ArticoliId', @c1, 'Qnt', 3.5)"))
$t5 += "DROP TRIGGER IF EXISTS ScaricaArticoliDaProduzione;`nDROP TRIGGER IF EXISTS CaricaArticoliDaProduzione;`nSELECT CONCAT_WS('|', IF(@g0 = $giac, 'invariato', 'CAMBIATO'), (SELECT COUNT(*) FROM produzione WHERE pArticoliId = @p1), (SELECT Versione FROM produzione WHERE id = @l1)) AS t_trigger;`n"
# numeri di serie
function Num([string]$job, [string]$art, [string]$num, [string]$prosegui = '0') { return "CALL ProduzioneSerialeAggiungi($job, @$art, $num, $prosegui, @s);`n" }
function VSer([string]$job) { return "COALESCE((SELECT GROUP_CONCAT(CONCAT_WS('/', SUBSTRING(v.Codice, 7), v.Seriale, v.Prodotto) ORDER BY v.id SEPARATOR ' ') FROM vproduzione_seriali v WHERE v.ProduzioneId = $job), 'nessuno')" }
$t6 = $idsSql + $zero + (Lavoro '0' 'p1' '2' (U 50) 'NULL' 'NULL' '@r1') + "SET @l1 = @n; SET @g1 = $giac;`n" + (Num '@l1' 'c1' "' SN1 '") + "SET @s1 = @s;`n" + (Num '@l1' 'c1' "'SN1'") + (Num '@l1' 'c1' "'SN2'") + (Num '@l1' 'c1' "'SN3'") + (Num '@l1' 'c1' "'SN4'") +
    (Num '@l1' 'c1' "'A|B'") + (Num '@l1' 'c1' "'  '") + (Num '@l1' 'c1' 'NULL') + (Num '@l1' 'c1' "CONCAT('A', CHAR(9), 'B')") + (Num '@l1' 'c1' "REPEAT('x', 101)") + (Num '@l1' 'c4' "'SN9'") + "CALL ProduzioneSerialeAggiungi(@l1, 0, 'SN9', 0, @s);`n" +
    (Num '@l1' 'p1' "'KIT1'") + (Num '@l1' 'p1' "'KIT2'") + (Num '@l1' 'p1' "'KIT3'") + (Num '2000000000' 'c1' "'SN9'") +
    "SELECT CONCAT_WS('|', $(VSer '@l1'), IF(@g1 = $giac, 'invariato', 'CAMBIATO'), (SELECT Versione FROM produzione WHERE id = @l1), (SELECT CONCAT_WS('/', NProduzione > 0, Stato, ProdottoCodice, DocumentiId = @d, NDocumento > 0, Cliente <> '') FROM vproduzione_seriali WHERE id = @s1)) AS s_letti;`n" +
    (Lavoro '0' 'p2' '1' (U 51)) + "SET @l2 = @n;`n" + (Num '@l2' 'c1' "'sn1'") + (Num '@l2' 'c1' "'SN1'" '1') + "SET @s2 = @s;`nCALL ProduzioneSerialeTogli(@s2, @l1, @s);`nSELECT CONCAT_WS('|', $(VSer '@l1'), $(VSer '@l2')) AS s_altrove;`n" +
    (Lavoro '0' 'p2' '1' (U 52) 'NULL' "JSON_ARRAY(JSON_OBJECT('ArticoliId', @p1, 'Qnt', 1))") + "SET @l3 = @n;`n" + (Num '@l3' 'p1' "'KIT1'") + "SELECT $(VSer '@l3') AS s_ruolo;`n" +
    "CALL ProduzioneSerialeTogli(@s1, @l1, @s);`nCALL ProduzioneSerialeTogli(@s1, @l1, @s);`nCALL ProduzioneLavoroAnnulla(@l2, 0, 'x', @n);`n" + (Num '@l2' 'c1' "'SN7'") + "CALL ProduzioneSerialeTogli(@s2, @l2, @s);`n" + (Num '@l1' 'c1' "'SN1'") + "SELECT CONCAT_WS('|', $(VSer '@l1'), $(VSer '@l2')) AS s_annullato;`n" +
    (Lavoro '@l1' 'p1' '2' 'NULL' '0') + "SELECT $(VSer '@l1') AS s_salva;`n" + (Lavoro '@l1' 'p1' '2' 'NULL' '1' "JSON_ARRAY(JSON_OBJECT('ArticoliId', @c4, 'Qnt', 1))") + (Num '@l1' 'c4' "'RAM1'") + "SELECT CONCAT_WS('|', $(VSer '@l1'), (SELECT COUNT(*) FROM produzione_seriali WHERE ProduzioneId = @l1)) AS s_orfani;`n" +
    "CALL ProduzioneLavoroPronto(@l1, 2, 'x', 1, @n); SET @g1 = $giac;`n" + (Num '@l1' 'c4' "'RAM2'") + "CALL ProduzioneSerialeTogli(@s, @l1, @s);`nSELECT CONCAT_WS('|', $(VSer '@l1'), IF(@g1 = $giac, 'invariato', 'CAMBIATO')) AS s_pronto;`nCALL ProduzioneAnnulla(@l1, 'x', 1, @n);`nSELECT CONCAT_WS('|', $(VSer '@l1'), IS_FREE_LOCK(LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64))) AS s_fine;`n"
function Get-DocRows([string]$out) { return @($out -split "`n" | Where-Object { $_ -match "^Produzione\t" }) }

$left = Get-Value (Invoke-Sql "SELECT COUNT(*) + (SELECT COUNT(*) FROM documenti WHERE NoteInterne = 'KSPRL') AS ksval FROM articoli WHERE Codice LIKE 'KSPRL-%';") 'ksval'
if ($left -ne '0') { Write-Host '  ...  dati di prova rimasti da una corsa interrotta: rimossi'; Remove-TestData '' }
$state0 = Get-State
$parts0 = @($state0 -split '\|')
if ($parts0.Count -lt 7 -or $parts0[1] -notmatch '^articoli=\d+,') { Write-Host 'PRODUZIONE_LAVORI_DB STOP: stato del LAB non leggibile'; exit 1 }
if ($parts0[0] -eq '2') { Write-Host 'PRODUZIONE_LAVORI_DB STOP: il LAB ha gia i lavori di produzione, la prova parte da un LAB senza'; exit 1 }
$baseGia = ($parts0[0] -eq '1')
$fwd = Lab-Script $doc $tag 'forward'; $rtn = Lab-Script $doc $tag 'routine'; $rbk = $confSql + (Lab-Script $doc $tag 'rollback')
$stopAcc = 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'; $stopPre = 'KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'
$state1 = $null
try {
    if (-not $baseGia) {
        $o = Invoke-Sql $fwd -Write -Force
        Check ($o.Contains($stopPre) -and $state0 -eq (Get-State)) 'L01 senza lo script di base, in --force: STOP e nessuna scrittura'
        $o = Invoke-Sql ((Lab-Script $docBase $tagBase 'forward') + "`n" + (Lab-Script $docBase $tagBase 'routine')) -Write
        if (-not $o.Contains('PRODUZIONE_DB_ROUTINE_OK')) { throw 'script di base non applicato al LAB' }
    }
    $state1 = Get-State
    if (-not $SoloBase) {
        # database dove il PO ha gia eseguito lo script del passo 1 (1A): il nuovo passa sopra e il ritorno porta alla produzione di base
        $doc1A = (@(& git -C $root show 'c2651e01:docs/PRODUZIONE_LAVORI_DB_SCRIPTS.md') -join "`n")
        $o = Invoke-Sql ((Lab-Script $doc1A $tag1A 'forward') + "`n" + (Lab-Script $doc1A $tag1A 'routine')) -Write
        if (-not $o.Contains('PRODUZIONE_LAVORI_DB_ROUTINE_OK')) { throw 'script 1A non applicato al LAB' }
        $o = (Invoke-Sql (Lab-Script $doc $tag 'preflight')) + (Invoke-Sql ($fwd + "`n" + $rtn) -Write) + (Invoke-Sql (Lab-Script $doc $tag 'verify'))
        Check ($o.Contains('PRODUZIONE_LAVORI_DB_PREFLIGHT_OK') -and $o.Contains('PRODUZIONE_LAVORI_DB_ROUTINE_OK') -and $o.Contains('PRODUZIONE_LAVORI_DB_VERIFY_OK')) 'L07 sopra lo script del passo 1 gia eseguito: tutto OK' $o
        $stato1A = Get-State
        $o = Invoke-Sql $rbk -Write
        Check ($o.Contains('PRODUZIONE_LAVORI_DB_ROLLBACK_OK') -and $state1 -eq (Get-State)) 'L08 e da li si torna alla produzione di base' $o
    }
    $o1 = Invoke-Sql (Get-Script $doc $tag 'forward') -Write -Force; $o2 = Invoke-Sql (Get-Script $doc $tag 'routine') -Write -Force; $o3 = Invoke-Sql ($confSql + (Get-Script $doc $tag 'rollback')) -Write -Force
    $o4 = Invoke-Sql (Lab-Script $doc $tag 'rollback') -Write -Force; $o5 = Invoke-Sql $rtn -Write -Force
    Check ($o1.Contains($stopAcc) -and $o2.Contains($stopAcc) -and $o3.Contains($stopAcc) -and $o4.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and $o5.Contains($stopPre) -and $state1 -eq (Get-State)) 'L02 database, account, conferma o forward mancanti, in --force: nessuna scrittura'
    $o = Invoke-Sql (Lab-Script $doc $tag 'preflight')
    Check ($o.Contains('PRODUZIONE_LAVORI_DB_PREFLIGHT_OK')) 'L03 preflight OK' $o
    $o = Invoke-Sql ($fwd + "`n" + $rtn) -Write
    Check ($o.Contains('PRODUZIONE_LAVORI_DB_FORWARD_OK') -and $o.Contains('PRODUZIONE_LAVORI_DB_ROUTINE_OK')) 'L04 forward e routine OK' $o
    $s2 = Get-State
    if (-not $SoloBase) { Check ($s2 -eq $stato1A) 'L09 stesso risultato dai due punti di partenza' ($s2 + "`n" + $stato1A) }
    $o = Invoke-Sql ($fwd + "`n" + $rtn) -Write; $v = Invoke-Sql (Lab-Script $doc $tag 'verify'); $s3 = Get-State
    Check ($o.Contains('PRODUZIONE_LAVORI_DB_ROUTINE_OK') -and $s2 -eq $s3 -and $v.Contains('PRODUZIONE_LAVORI_DB_VERIFY_OK')) 'L05 ripetuti: stesso stato; verify OK' ($s2 + "`n" + $s3)
    $o = Invoke-Sql (Lab-Script $docBase $tagBase 'forward') -Write -Force; $r = Invoke-Sql (Lab-Script $docBase $tagBase 'routine') -Write -Force
    Check ($s2 -eq (Get-State)) 'L06 lo script di base rieseguito per sbaglio non torna indietro' ($o + $r)

    $o = Invoke-Sql $setupSql -Write
    if ((Get-Value $o 't_setup') -ne ($g0 + '|5')) { throw ('dati di prova non creati: ' + $o) }
    $o = Invoke-Sql $t1 -Write -Force
    $x = Get-Value $o 't_crea'
    Check ($x -eq ((G 'C1/10.000/3.000', 'C2/20.000/15.000') + '|0/2027-01-20/urgente/0/1/1/0.00000')) 'P01 nuovo lavoro: componenti impegnati, nessuna giacenza mossa' $x
    $x = Get-Value $o 't_ripeti'
    Check ($x -eq ('1|1|' + (G 'C1/10.000/4.500', 'C2/20.000/18.000') + '|0')) 'P02 stessa richiesta ripetuta con altra quantita: un lavoro solo, con l ultima quantita' $x
    $x = Get-Value $o 't_riduci'
    Check ($x -eq ((G 'C1/10.000/1.500', 'C2/20.000/12.000') + '|1/1')) 'P03 meno pezzi: l impegno scende, l impegno degli ordini resta' $x
    $x = Get-Value $o 't_vecchia'
    Check ($x -eq (G 'C1/10.000/1.500', 'C2/20.000/12.000')) 'P04 versione vecchia o richiesta gia modificata: niente cambia' $x
    $x = Get-Value $o 't_componenti'
    Check ($x -eq ((G 'C1/10.000/1.500', 'C4/5.000/2.000') + '|C4/2.000/5.000/0.000/bianco C1/1.500/10.000/0.000/N|3')) 'P05 componenti cambiati solo nel lavoro; il proprio impegno non risulta mancante' $x
    $x = Get-Value $o 't_contesa'
    Check ($x -eq ((G 'C1/10.000/10.500', 'C4/5.000/2.000') + '|C4/2.000/5.000/0.000/bianco C1/1.500/1.000/0.500/N|C1/9.000/8.500/0.500/N')) 'P06 due lavori sullo stesso componente: ognuno vede quello che resta' $x
    $x = Get-Value $o 't_manca'
    Check ($x -eq (G 'C1/10.000/10.500', 'C4/5.000/2.000')) 'P07 pronto con componenti mancanti: avviso e niente mosso' $x
    $x = Get-Value $o 't_pronto'
    Check ($x -eq ('1|' + (G 'C1/1.000/1.500', 'C4/5.000/2.000', 'P2/9.000/0.000') + '|2/1/altro/2.00000/1|0.00000')) 'P08 pronto: scioglie il suo impegno, scarica, carica il prodotto, costo per pezzo' $x
    $rc = @(Get-DocRows $o)
    Check ($rc.Count -eq 1 -and $rc[0] -match "^Produzione\tScarico\t-9(\.0+)?\t") 'P09 Articolo in Documenti conta solo il lavoro pronto' ($rc -join ' // ')
    $x = Get-Value $o 't_annulla'
    Check ($x -eq ((G 'C1/1.000/0.000', 'P2/9.000/0.000') + '|1/chi annulla/3')) 'P10 lavoro annullato: impegno sciolto' $x
    Check ((Get-Value $o 't_fine') -eq $g0) 'P11 annullo del lavoro pronto: tutto come prima' (Get-Value $o 't_fine')
    $x = Get-Errors $o
    Check ($x -eq 'LAVORO_CAMBIATO,LAVORO_CAMBIATO,COMPONENTI_MANCANTI,LAVORO_APERTO,GIA_PRONTO,GIA_PRONTO,GIA_PRONTO,LAVORO_CAMBIATO,GIA_ANNULLATA') 'P12 errori previsti, e solo quelli' $x

    $o = Invoke-Sql $t2 -Write -Force
    $x = Get-Value $o 't_azzerato'
    Check ($x -eq (G 'C1/10.000/3.500', 'C2/20.000/12.000')) 'Q01 impegnato azzerato a mano: la modifica rimette il proprio e quello degli altri lavori' $x
    $x = (Get-Value $o 't_protetto') + ' ; ' + (Get-Value $o 't_nonneg')
    Check ($x -eq ((G 'C1/10.000/2.000') + ' ; ' + $g0)) 'Q02 annullando resta l impegno dell altro lavoro; mai un impegno negativo' $x
    $x = Get-Value $o 't_costo'; $oggi = ($x -split '\|')[-1]
    Check ($x.StartsWith((G 'C1/8.500/0.000', 'C4/3.000/0.000', 'P1/2.000/0.000') + '|11.00000|')) 'Q03 costo coi componenti usati davvero piu la manodopera' $x
    $rp = @(Get-DocRows $o)
    Check ($rp.Count -eq 1 -and $rp[0] -match "\t$oggi") 'Q04 lavoro aperto quaranta giorni fa: in Articolo in Documenti vale il giorno in cui e pronto' ($rp -join ' // ')
    $x = Get-Value $o 't_senzariga'
    Check ($x -eq ((G 'C1/8.500/0.000', 'C2/20.000/9.000', 'C4/3.000/0.000', 'P1/2.000/0.000').Replace('C4/', 'C3/0.000/0.333 C4/') + '|C3/0.333/0.000/0.333/N')) 'Q05 componente mai entrato in magazzino: si impegna e risulta mancante' $x
    Check ((Get-Value $o 't_subito') -eq '2/1/subito' -and (Get-Errors $o) -eq '') 'Q06 produci subito nasce gia pronto; nessun errore' ((Get-Value $o 't_subito') + ' ' + (Get-Errors $o))

    $o = Invoke-Sql $t3 -Write -Force
    $x = (Get-Value $o 'o_inizio') + ' ; ' + (Get-Value $o 'o_uno') + ' ; ' + (Get-Value $o 'o_forzato')
    Check ($x -eq 'P1/0/3 P2/0/3 ; P1/2/1 P2/0/3|1/1/1/1 ; P1/4/0 P2/0/3') 'O01 da ordini: evadibile meno i lavori aperti; fuori altri magazzini, varianti e articoli senza distinta' $x
    $x = (Get-Value $o 'o_meno') + ' ; ' + (Get-Value $o 'o_articolo') + ' ; ' + (Get-Value $o 'o_annullato') + ' ; ' + (Get-Value $o 'o_senzastato') + ' ; ' + (Get-Value $o 'o_tolta')
    Check ($x -eq 'MENO_PEZZI ; ARTICOLO_CAMBIATO ; ORDINE_ANNULLATO|nessuna ; P1/2/1 P2/0/3 ; RIGA_TOLTA') 'O02 il lavoro avvisa se l ordine cambia; ordine annullato fuori, senza stato dentro' $x
    $x = (Get-Value $o 'o_pronto') + ' ; ' + (Get-Value $o 'o_spedito')
    Check ($x -eq 'P1/0/1 P2/0/3 ; P1/0/1 P2/0/3') 'O03 pezzi pronti e poi spediti: ne resta sempre uno da produrre' $x
    Check ((Get-Errors $o) -eq 'RIGA_GIA_COPERTA,ORDINE_NON_VALIDO') 'O04 riga gia coperta e articolo diverso rifiutati' (Get-Errors $o)

    $o = Invoke-Sql $t4 -Write -Force
    Check ((Get-Value $o 't_rifiuti') -eq 'invariato|0|1') 'R01 richieste non valide: niente scritto, blocco rilasciato' (Get-Value $o 't_rifiuti')
    $x = Get-Errors $o
    Check ($x -eq ('QUANTITA_NON_VALIDA,QUANTITA_NON_VALIDA,STATO_NON_VALIDO,RICHIESTA_NON_VALIDA,SENZA_DISTINTA,DISTINTA_SOLO_COSTO,RIGHE_NON_VALIDE,RIGHE_NON_VALIDE,SENZA_COMPONENTI,RIGHE_NON_VALIDE,RIGHE_NON_VALIDE,PRODOTTO_FRA_I_COMPONENTI,COMPONENTE_NON_VALIDO,COMPONENTE_DOPPIO,' +
        'TAGLIE_E_COLORI_NON_GESTITI,TAGLIE_E_COLORI_NON_GESTITI,DISTINTA_CAMBIATA,INESISTENTE,INESISTENTE,INESISTENTE,TAGLIE_E_COLORI_NON_GESTITI')) 'R02 ogni rifiuto col suo codice' $x
    $o = Invoke-Sql $t5 -Write -Force
    $x = (Get-Value $o 't_trigger') + ' ' + (Get-Errors $o)
    Check ($x -eq 'invariato|1|0 DATABASE_NON_ALLINEATO,DATABASE_NON_ALLINEATO,DATABASE_NON_ALLINEATO') 'R03 trigger del 2010 rimasti: si ferma anche quando le somme tornano' $x

    $o = Invoke-Sql $t6 -Write -Force
    $kit = 'P1/KIT1/1 P1/KIT2/1'
    $x = Get-Value $o 's_letti'
    Check ($x -eq ('C1/SN1/0 C1/SN2/0 C1/SN3/0 ' + $kit + '|invariato|0|1/0/KSPRL-P1/1/1/1')) 'S01 numeri dei componenti e del prodotto, fino ai pezzi previsti; giacenze e versione ferme' $x
    $x = (Get-Value $o 's_altrove') + ' ; ' + (Get-Value $o 's_ruolo')
    Check ($x -eq ('C1/SN1/0 C1/SN2/0 C1/SN3/0 ' + $kit + '|C1/SN1/0 ; P1/KIT1/0')) 'S02 gia montato altrove: avvisa e lascia proseguire; un kit montato in un altro prodotto non e un doppione' $x
    $x = Get-Value $o 's_annullato'
    Check ($x -eq ('C1/SN2/0 C1/SN3/0 ' + $kit + ' C1/SN1/0|nessuno')) 'S03 il lavoro annullato libera il numero e non si tocca piu' $x
    $x = (Get-Value $o 's_salva') + ' ; ' + (Get-Value $o 's_orfani')
    Check ($x -eq ('C1/SN2/0 C1/SN3/0 ' + $kit + ' C1/SN1/0 ; ' + $kit + ' C4/RAM1/0|3')) 'S04 salvare la scheda non tocca i numeri; tolto un componente vanno via i suoi, mai quelli del prodotto' $x
    $x = (Get-Value $o 's_pronto') + ' ; ' + (Get-Value $o 's_fine')
    Check ($x -eq ($kit + ' C4/RAM1/0|invariato ; nessuno|1')) 'S05 lavoro pronto: si correggono senza muovere il magazzino' $x
    $x = Get-Errors $o
    Check ($x -eq 'SERIALE_DOPPIO,SERIALI_COMPLETI,SERIALE_NON_VALIDO,SERIALE_NON_VALIDO,SERIALE_NON_VALIDO,SERIALE_NON_VALIDO,SERIALE_NON_VALIDO,SERIALE_ARTICOLO_ESTRANEO,SERIALE_ARTICOLO_ESTRANEO,SERIALI_COMPLETI,INESISTENTE,SERIALE_ALTROVE,SERIALE_GIA_TOLTO,SERIALE_GIA_TOLTO,GIA_ANNULLATA,GIA_ANNULLATA') 'S06 ogni rifiuto col suo codice' $x

    [void](Invoke-Sql ($idsSql + $zero) -Write)
    $procs = @(foreach ($n in 40, 41) {
        $a = Get-SqlArgs ($idsSql + "DO SLEEP(1);`n" + (Lavoro '0' 'p1' '3' (U $n) 'NULL' 'NULL' '@r1') + "SELECT 'fatto' AS ksval;") -Write -Force
        Start-Process powershell.exe -ArgumentList (@($a | ForEach-Object { '"' + $_ + '"' })) -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $tmp "due$n.txt")
    })
    $procs | Wait-Process -Timeout 90
    $x = (Get-Errors ((@(40, 41) | ForEach-Object { [IO.File]::ReadAllText((Join-Path $tmp "due$_.txt")) }) -join "`n")) + ' ' + (Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM produzione WHERE Richiesta IN ($(U 40), $(U 41));") 'ksval')
    Check ($x -eq 'RIGA_GIA_COPERTA 1') 'R04 due operatori insieme sulla stessa riga d ordine: nasce un lavoro solo' $x

    $s3 = Get-State
    $o = Invoke-Sql $rbk -Write -Force
    Check ($o.Contains($stopPre) -and $s3 -eq (Get-State)) 'B01 rollback con un lavoro aperto, in --force: nessuna scrittura' $o
} catch {
    Write-Host ('  FAIL prova interrotta: ' + $_.Exception.Message); $labFails.Add('prova interrotta')
} finally {
    Remove-TestData $parts0[1]
    $o = Invoke-Sql $rbk -Write
    Check ($o.Contains('PRODUZIONE_LAVORI_DB_ROLLBACK_OK')) 'B02 rollback OK' $o
    Remove-TestData $parts0[1]
    Check ($null -ne $state1 -and $state1 -eq (Get-State)) 'B03 dopo il rollback il database e quello della produzione di base'
    if (-not $baseGia) {
        $o = Invoke-Sql ("SET @KeepStoreConfirmProduzioneRollback = 1;`n" + (Lab-Script $docBase $tagBase 'rollback')) -Write
        if (-not $o.Contains('PRODUZIONE_DB_ROLLBACK_OK')) { $labFails.Add('rollback di base') }
        Remove-TestData $parts0[1]
    }
    $end = Get-State
    Check ($state0 -eq $end) 'Z01 LAB identico a prima: colonne, indici, viste, routine, trigger, dati, contatori'
    if ($state0 -ne $end) { Write-Host ('       prima: ' + $state0); Write-Host ('       dopo:  ' + $end) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    $lucchetto.Dispose()
}
if ($labFails.Count -gt 0) { Write-Host ('PRODUZIONE_LAVORI_DB FAIL: ' + $labFails.Count); exit 1 }
Write-Host 'PRODUZIONE_LAVORI_DB PASS'
exit 0
