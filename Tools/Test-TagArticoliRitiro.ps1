[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants)

# GESTIONALE-TAG-ARTICOLI-1A (fase 1). Ritiro della tabella dei tag (articoli_tag) e della maschera Tag articoli del gestionale.
# (A) script del documento docs/TAG_ARTICOLI_RITIRO_DB_SCRIPTS.md: parametri, guardia esatta, scritture solo in PREPARE con guardia
#     e precondizione, nessuna procedura toccata, DELETE solo per id dalle copie verificate, RENAME al posto della copia, solo ASCII; mutanti.
# (B) LAB MySQL 8.4 (parametri sostituiti con LAB e ks_claude_lab): preflight; parametri sbagliati in --force = nessuna scrittura;
#     forward -> verify; tabella rinominata identica; forward ripetuto = STOP senza scritture; rollback senza conferma = STOP;
#     rollback = stato identico a prima (CHECKSUM, SHOW CREATE, definizione della vista); LAB riportato come all'inizio.
# Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = Join-Path $root 'docs\TAG_ARTICOLI_RITIRO_DB_SCRIPTS.md'
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'TAG_RITIRO FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$names = @('preflight', 'forward', 'verify', 'rollback')
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261218_GESTIONALE_TAG_ARTICOLI_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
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
        T (-not ($code -match '(?i)DEFINER|\bUSE\s|PROCEDURE')) ('D04 niente DEFINER, USE ne procedure ' + $k)
        T (-not ($s -match '[^\x00-\x7F]')) ('D05 solo ASCII ' + $k)
        foreach ($line in ($code -split "`n")) {
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE)\s') { $fails.Add('D06 scrittura fuori da PREPARE ' + $k) }
            if ($line -match "^SET @ks_s = IF\(" -and $line -match "(?i)'(CREATE|DROP|INSERT|DELETE|RENAME) " -and -not $line.StartsWith('SET @ks_s = IF(' + $guard + ' AND ')) { $fails.Add('D07 scrittura senza guardia e precondizione ' + $k) }
            if ($line -match "(?i)'DELETE FROM" -and -not ($line -match "(?i)'DELETE FROM \w+ WHERE id IN \(SELECT id FROM ks_bak_tag_\w+\)'")) { $fails.Add('D08 DELETE non per id dalla copia ' + $k) }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not ($code -match "(?i)'(CREATE|DROP|INSERT|DELETE|RENAME|UPDATE) ")) ('D09 sola lettura ' + $k) }
    }
    $f = Get-Script $d 'forward'
    if ($null -ne $f) {
        T ($f.Contains("'RENAME TABLE articoli_tag TO ks_ritirato_articoli_tag'")) 'F01 tabella rinominata, non copiata'
        T (-not ($f -match '(?i)DROP TABLE articoli_tag|CREATE TABLE ks_bak_tag_articoli_tag')) 'F02 nessuna copia ne cancellazione della tabella dei tag'
        T ($f -match '(?s)SET @ks_copie = .*ks_bak_tag_sysmenuitems.*ks_bak_tag_profilioperatore.*ks_bak_tag_menubar') 'F03 copie verificate'
        foreach ($t in @('profilioperatore', 'profilioperatore_menubar', 'sysmenuitems')) { T ($f -match ("(?i)'DELETE FROM " + $t + " WHERE id IN \(SELECT id FROM ks_bak_tag_\w+\)'")) ('F04 DELETE per id ' + $t) }
        foreach ($line in ($f -split "`n")) { if ($line -match "(?i)'DELETE FROM" -and -not $line.Contains('AND @ks_copie = 1, ')) { $fails.Add('F05 DELETE senza copie verificate') } }
        T ($f.Contains('TAG_RITIRO_FORWARD_OK') -and $f -match "IF\(.*'TAG_RITIRO_FORWARD_OK'") 'F06 esito da una verifica'
    }
    $r = Get-Script $d 'rollback'
    if ($null -ne $r) {
        T ($r.Contains("'RENAME TABLE ks_ritirato_articoli_tag TO articoli_tag'")) 'R01 RENAME inverso'
        T ($r.Contains('@KeepStoreConfirmTagRitiroRollback')) 'R02 conferma'
        T ($r -match '(?s)@ks_collisioni') 'R03 controllo delle collisioni degli id'
    }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
$staticFails = Test-Static $doc
if ($staticFails.Count -eq 0) { Write-Host '  ok   script del documento (regole statiche)' }
if (-not $SkipMutants -and $staticFails.Count -eq 0) {
    $fw = Get-Script $doc 'forward'
    $firstWrite = [regex]::Match($fw, "SET @ks_s = IF\(" + [regex]::Escape($guard) + " AND [^\n]*'DELETE FROM sysmenuitems[^\n]*").Value
    $mutants = @(
        @{ Id = 'M01 scrittura senza guardia'; Old = $firstWrite; New = $firstWrite.Replace($guard, '1 = 1') },
        @{ Id = 'M02 DELETE di menu per nome'; Old = "'DELETE FROM sysmenuitems WHERE id IN (SELECT id FROM ks_bak_tag_sysmenuitems)'"; New = "'DELETE FROM sysmenuitems WHERE NomeMaschera = ''frmTagArticoli'''" },
        @{ Id = 'M03 controllo copie tolto'; Old = 'AND @ks_copie = 1, ''DELETE FROM profilioperatore '; New = 'AND 1 = 1, ''DELETE FROM profilioperatore ' },
        @{ Id = 'M04 procedure cancellate'; Old = "SELECT IF(@ks_fatto"; New = "DROP PROCEDURE IF EXISTS Newarticoli_tag;`nSELECT IF(@ks_fatto" },
        @{ Id = 'M05 copia al posto del RENAME'; Old = "'RENAME TABLE articoli_tag TO ks_ritirato_articoli_tag'"; New = "'DROP TABLE articoli_tag'" }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        if ([string]::IsNullOrEmpty($mu.Old) -or -not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        if ((Test-Static ($doc.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('TAG_RITIRO FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
}
if ($staticFails.Count -gt 0) { Write-Host 'TAG_RITIRO FAIL (statico): LAB non eseguito'; exit 1 }
if ($SkipLab) { Write-Host 'TAG_RITIRO PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-tagritiro-' + [Guid]::NewGuid().ToString('N'))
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
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'TAG_RITIRO STOP: LAB non riconosciuto o non 8.4'; exit 1 }

# stato: impronta di tutto cio che gli script possono toccare
$stateSql = @"
SET SESSION group_concat_max_len = 4000000;
SELECT CONCAT_WS('|',
  (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_tag'),
  (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND (TABLE_NAME = 'ks_ritirato_articoli_tag' OR TABLE_NAME LIKE 'ks\_bak\_tag\_%')),
  COALESCE((SELECT MD5(VIEW_DEFINITION) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoli_tag'), 'nessuna'),
  (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('Newarticoli_tag', 'Modarticoli_tag', 'Delarticoli_tag')),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, SysMenuRootId, NomeMaschera, NomeMenu, Descrizione, Posizione, Icona, Proprieta, Valore) ORDER BY id SEPARATOR ';')) FROM sysmenuitems),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, utentiid, nomemaschera, nomecontrollo, stato) ORDER BY id SEPARATOR ';')) FROM profilioperatore),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, sysmenurootid, sysmenuitemid, utentiid, stato) ORDER BY id SEPARATOR ';')) FROM profilioperatore_menubar)
) AS ksval;
"@
function Get-State { return (Get-Value (Invoke-Sql $stateSql) 'ksval') }
function Get-TagTable([string]$name) {
    $o = Invoke-Sql ("SET SESSION group_concat_max_len = 1000000; SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, AziendeId, Tag, CategorieId, TipologieId, GruppiId, SottoGruppiId, ArticoliId) ORDER BY id SEPARATOR ';')) AS ksval FROM " + $name + ";`nSHOW CREATE TABLE " + $name + ";")
    $create = [regex]::Match($o, '(?s)CREATE TABLE `\w+` (\(.*?\) ENGINE=\S+ AUTO_INCREMENT=\d+ DEFAULT CHARSET=\w+)').Groups[1].Value
    return ((Get-Value $o 'ksval') + '#' + $create)
}

# fixture: un permesso e una riga di barra del menu sulla voce dei tag (id alti), cosi le copie non sono vuote
$fixtureIns = @"
INSERT INTO profilioperatore (id, utentiid, nomemaschera, nomecontrollo, stato) VALUES (9900901, 9900901, 'frmTagArticoli', NULL, 1), (9900902, 9900901, 'frmTagArticoli_Dett', 'btnSalva', 0);
INSERT INTO profilioperatore_menubar (id, sysmenurootid, sysmenuitemid, utentiid, stato) SELECT 9900901, SysMenuRootId, id, 9900901, 1 FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli';
SELECT 'FIXTURE_OK' AS ksval;
"@
$fixtureDel = "DELETE FROM profilioperatore WHERE id IN (9900901, 9900902); DELETE FROM profilioperatore_menubar WHERE id = 9900901; SELECT 'FIXTURE_TOLTA' AS ksval;"
$pristine = Get-State
$pristineTag = Get-TagTable 'articoli_tag'
Check ($pristine.StartsWith('1|0|')) 'L00 LAB di partenza: tabella dei tag presente, nessuna copia'
if (-not $pristine.StartsWith('1|0|')) { Write-Host 'TAG_RITIRO STOP: LAB non nello stato di partenza'; exit 1 }
$fx = Invoke-Sql $fixtureIns -Write
try {
    Check ((Get-Value $fx 'ksval') -eq 'FIXTURE_OK') 'L01 fixture inserita'
    $base = Get-State

    $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
    Check ($o.Contains('TAG_RITIRO_PREFLIGHT_OK')) 'L02 preflight OK sul LAB'
    Check ($base -eq (Get-State)) 'L03 preflight non scrive'

    foreach ($k in @('forward', 'rollback')) {
        $o = Invoke-Sql ("SET @KeepStoreConfirmTagRitiroRollback = 1;`n" + (Lab-Script $k 'taikun' 'ks_claude_lab')) -Write -Force
        Check ($base -eq (Get-State)) ('L04 ' + $k + ' con database sbagliato in --force: nessuna scrittura')
        $o = Invoke-Sql ("SET @KeepStoreConfirmTagRitiroRollback = 1;`n" + (Lab-Script $k $labDb 'ks_taikun')) -Write -Force
        Check ($base -eq (Get-State)) ('L05 ' + $k + ' con account sbagliato in --force: nessuna scrittura')
    }

    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    Check ($o.Contains('TAG_RITIRO_FORWARD_OK')) 'L06 forward OK'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check ($o.Contains('TAG_RITIRO_VERIFY_OK')) 'L07 verify OK'
    $after = Get-State
    Check ($after.StartsWith('0|4|') -and $after.Split('|')[2] -eq 'nessuna' -and $after.Split('|')[3] -eq '3') 'L08 tabella tolta, 4 tabelle (rinominata + 3 copie), vista tolta, procedure intatte'
    Check ((Get-TagTable 'ks_ritirato_articoli_tag') -eq $pristineTag) 'L09 tabella rinominata identica (righe, struttura, AUTO_INCREMENT, charset)'
    $left = Invoke-Sql "SELECT CONCAT((SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli'), '|', (SELECT COUNT(*) FROM profilioperatore WHERE nomemaschera IN ('frmTagArticoli', 'frmTagArticoli_Dett')), '|', (SELECT COUNT(*) FROM profilioperatore_menubar WHERE id = 9900901), '|', (SELECT COUNT(*) FROM ks_bak_tag_profilioperatore), '|', (SELECT COUNT(*) FROM ks_bak_tag_menubar)) AS ksval;"
    Check ((Get-Value $left 'ksval') -eq '0|0|0|2|1') 'L10 voce di menu, permessi e barra tolti; copie con 2 e 1 righe'

    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
    Check ($after -eq (Get-State) -and -not $o.Contains('TAG_RITIRO_FORWARD_OK')) 'L11 forward ripetuto: STOP senza scritture'
    $o = Invoke-Sql (Lab-Script 'rollback' $labDb 'ks_claude_lab') -Write -Force
    Check ($after -eq (Get-State) -and -not $o.Contains('TAG_RITIRO_ROLLBACK_OK')) 'L12 rollback senza conferma: STOP senza scritture'

    $o = Invoke-Sql ("SET @KeepStoreConfirmTagRitiroRollback = 1;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write
    Check ($o.Contains('TAG_RITIRO_ROLLBACK_OK')) 'L13 rollback OK'
    Check ($base -eq (Get-State)) 'L14 rollback: menu, permessi, barra, vista, procedure e tabelle come prima'
    Check ((Get-TagTable 'articoli_tag') -eq $pristineTag) 'L15 rollback: tabella dei tag identica'
} finally {
    $now = Get-State
    if ($now.StartsWith('0|')) {
        Write-Host '  ...  ripristino di emergenza con il rollback'
        [void](Invoke-Sql ("SET @KeepStoreConfirmTagRitiroRollback = 1;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write)
    }
    $fd = Invoke-Sql $fixtureDel -Write
    $end = Get-State
    Check ($end -eq $pristine -and (Get-TagTable 'articoli_tag') -eq $pristineTag) 'L16 LAB come all''inizio'
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('TAG_RITIRO FAIL (LAB): ' + $labFails.Count); exit 1 }
Write-Host 'TAG_RITIRO PASS'
exit 0
