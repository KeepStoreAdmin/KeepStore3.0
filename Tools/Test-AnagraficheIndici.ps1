[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants)

# DB-ANAGRAFICHE-INDICI-FK-1A (parte indici). Sei indici sulla gerarchia delle anagrafiche (categorie, tipologie, gruppi, sottogruppi).
# (A) script del documento docs/ANAGRAFICHE_INDICI_DB_SCRIPTS.md: parametri, guardia esatta, ogni ALTER in PREPARE con guardia e
#     precondizione, lock_wait_timeout prima degli ALTER, INPLACE e LOCK=NONE, rollback con conferma solo sui nomi IX_, solo ASCII; mutanti.
# (B) LAB MySQL 8.4 (parametri sostituiti con LAB e ks_claude_lab): preflight; parametri sbagliati in --force = nessuna scrittura;
#     forward -> verify; dati identici; forward ripetuto senza cambi; rollback senza conferma = STOP; indice equivalente con altro nome
#     saltato e lasciato; nome IX_ su altra colonna = STOP senza scritture; rollback = SHOW CREATE TABLE identico; LAB come all'inizio.
# Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = Join-Path $root 'docs\ANAGRAFICHE_INDICI_DB_SCRIPTS.md'
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'ANAGRAFICHE_INDICI FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$names = @('preflight', 'forward', 'verify', 'rollback')
$indici = @(
    @{ T = 'categorie'; C = 'SettoriId' }, @{ T = 'tipologie'; C = 'CategorieId' },
    @{ T = 'gruppi'; C = 'IdPadre' }, @{ T = 'gruppi'; C = 'CategorieId' },
    @{ T = 'sottogruppi'; C = 'IdPadre' }, @{ T = 'sottogruppi'; C = 'CategorieId' }
)
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261219_DB_ANAGRAFICHE_INDICI_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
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
        T (-not ($code -match '(?i)DEFINER|\bUSE\s|PROCEDURE|FOREIGN_KEY_CHECKS')) ('D04 niente DEFINER, USE, procedure, foreign_key_checks ' + $k)
        T (-not ($s -match '[^\x00-\x7F]')) ('D05 solo ASCII ' + $k)
        foreach ($line in ($code -split "`n")) {
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE)\s') { $fails.Add('D06 scrittura fuori da PREPARE ' + $k) }
            if ($line -match "(?i)'ALTER TABLE" -and -not $line.StartsWith('SET @ks_s = IF(' + $guard + ' AND @ks_pre = 1 AND ')) { $fails.Add('D07 ALTER senza guardia e precondizione ' + $k) }
            if ($line -match "(?i)'ALTER TABLE" -and -not ($line -match "(?i), ALGORITHM=INPLACE, LOCK=NONE'")) { $fails.Add('D08 ALTER non INPLACE LOCK=NONE ' + $k) }
            if ($line -match "(?i)'ALTER TABLE \w+ DROP INDEX" -and -not ($line -match "(?i)'ALTER TABLE \w+ DROP INDEX IX_\w+, ")) { $fails.Add('D09 DROP INDEX non IX_ ' + $k) }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not ($code -match "(?i)'(CREATE|DROP|INSERT|DELETE|RENAME|UPDATE|ALTER) ")) ('D10 sola lettura ' + $k) }
    }
    $f = Get-Script $d 'forward'
    if ($null -ne $f) {
        $first = $f.IndexOf("'ALTER TABLE")
        $lwt = $f.IndexOf('SET SESSION lock_wait_timeout = 10;')
        T ($lwt -ge 0 -and $first -gt $lwt) 'F01 lock_wait_timeout = 10 prima del primo ALTER'
        foreach ($i in $indici) {
            $n = 'IX_' + $i.T + '_' + $i.C
            T ($f.Contains("'ALTER TABLE " + $i.T + " ADD INDEX " + $n + " (" + $i.C + "), ALGORITHM=INPLACE, LOCK=NONE'")) ('F02 ADD INDEX ' + $n)
        }
        T ($f -match '(?s)@ks_priv.*USER_PRIVILEGES.*SCHEMA_PRIVILEGES') 'F03 controllo dei privilegi'
        T ($f -match "IF\(.*'ANAGRAFICHE_INDICI_FORWARD_OK'") 'F04 esito da una verifica'
    }
    $r = Get-Script $d 'rollback'
    if ($null -ne $r) {
        T ($r.Contains('@KeepStoreConfirmIndiciRollback')) 'R01 conferma'
        T ($r -match '(?s)REFERENCED_TABLE_NAME') 'R02 controllo delle chiavi esterne'
        $drops = [regex]::Matches($r, "(?i)'ALTER TABLE \w+ DROP INDEX (\w+),").Count
        T ($drops -eq 6) 'R03 sei DROP INDEX IX_'
    }
    $p = Get-Script $d 'preflight'
    if ($null -ne $p) { T ($p -match '(?s)@ks_priv.*USER_PRIVILEGES.*SCHEMA_PRIVILEGES') 'P01 privilegi nel preflight' }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
$staticFails = Test-Static $doc
if ($staticFails.Count -eq 0) { Write-Host '  ok   script del documento (regole statiche)' }
if (-not $SkipMutants -and $staticFails.Count -eq 0) {
    $fw = Get-Script $doc 'forward'
    $firstAlter = [regex]::Match($fw, "SET @ks_s = IF\(" + [regex]::Escape($guard) + " AND [^\n]*'ALTER TABLE categorie ADD INDEX[^\n]*").Value
    $mutants = @(
        @{ Id = 'M01 ALTER senza guardia'; Old = $firstAlter; New = $firstAlter.Replace($guard, '1 = 1') },
        @{ Id = 'M02 timeout tolto'; Old = 'SET SESSION lock_wait_timeout = 10;'; New = '' },
        @{ Id = 'M03 rollback su un indice non IX_'; Old = "'ALTER TABLE categorie DROP INDEX IX_categorie_SettoriId,"; New = "'ALTER TABLE categorie DROP INDEX PRIMARY," },
        @{ Id = 'M04 forward senza privilegi'; Old = [regex]::Match($fw, '(?m)^SET @ks_priv = [^\n]*').Value; New = 'SET @ks_priv = 4;' },
        @{ Id = 'M05 ALTER bloccante'; Old = "'ALTER TABLE gruppi ADD INDEX IX_gruppi_IdPadre (IdPadre), ALGORITHM=INPLACE, LOCK=NONE'"; New = "'ALTER TABLE gruppi ADD INDEX IX_gruppi_IdPadre (IdPadre)'" }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        if ([string]::IsNullOrEmpty($mu.Old) -or -not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        if ((Test-Static ($doc.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('ANAGRAFICHE_INDICI FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
}
if ($staticFails.Count -gt 0) { Write-Host 'ANAGRAFICHE_INDICI FAIL (statico): LAB non eseguito'; exit 1 }
if ($SkipLab) { Write-Host 'ANAGRAFICHE_INDICI PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-anaindici-' + [Guid]::NewGuid().ToString('N'))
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
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'ANAGRAFICHE_INDICI STOP: LAB non riconosciuto o non 8.4'; exit 1 }

# stato: struttura (indici) e dati delle quattro tabelle
$stateSql = @"
SET SESSION group_concat_max_len = 1000000;
SELECT CONCAT_WS('|',
  (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND INDEX_NAME LIKE 'IX\_%' AND TABLE_NAME IN ('categorie', 'tipologie', 'gruppi', 'sottogruppi')),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';')) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('categorie', 'tipologie', 'gruppi', 'sottogruppi')),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, SettoriId, Codice, Descrizione, Abilitato, Ordinamento) ORDER BY id SEPARATOR ';')) FROM categorie),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, CategorieId, Codice, Descrizione, Abilitato, Ordinamento) ORDER BY id SEPARATOR ';')) FROM tipologie),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, CategorieId, IdPadre, Codice, Descrizione, Abilitato, Ordinamento) ORDER BY id SEPARATOR ';')) FROM gruppi),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', id, CategorieId, IdPadre, Codice, Descrizione, Abilitato, Ordinamento) ORDER BY id SEPARATOR ';')) FROM sottogruppi)
) AS ksval;
"@
function Get-State { return (Get-Value (Invoke-Sql $stateSql) 'ksval') }
function Get-Create {
    $o = Invoke-Sql "SHOW CREATE TABLE categorie; SHOW CREATE TABLE tipologie; SHOW CREATE TABLE gruppi; SHOW CREATE TABLE sottogruppi;"
    return ([regex]::Replace($o, 'AUTO_INCREMENT=\d+ ', ''))
}
function Get-Ix { return (Get-Value (Invoke-Sql "SELECT COALESCE(GROUP_CONCAT(CONCAT(TABLE_NAME, '.', INDEX_NAME, '(', COLUMN_NAME, ')') ORDER BY TABLE_NAME, INDEX_NAME SEPARATOR ' '), '-') AS ksval FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND (INDEX_NAME LIKE 'IX\_%' OR INDEX_NAME LIKE 'ks\_prova\_%') AND TABLE_NAME IN ('categorie', 'tipologie', 'gruppi', 'sottogruppi');") 'ksval') }

$pristine = Get-State
$pristineCreate = Get-Create
Check ($pristine.StartsWith('0|')) 'L00 LAB di partenza: nessun indice IX_ sulla gerarchia'
if (-not $pristine.StartsWith('0|')) { Write-Host 'ANAGRAFICHE_INDICI STOP: LAB non nello stato di partenza'; exit 1 }
$expected = 'categorie.IX_categorie_SettoriId(SettoriId) gruppi.IX_gruppi_CategorieId(CategorieId) gruppi.IX_gruppi_IdPadre(IdPadre) sottogruppi.IX_sottogruppi_CategorieId(CategorieId) sottogruppi.IX_sottogruppi_IdPadre(IdPadre) tipologie.IX_tipologie_CategorieId(CategorieId)'
try {
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb 'ks_claude_lab')
    Check ($o.Contains('ANAGRAFICHE_INDICI_PREFLIGHT_OK')) 'L01 preflight OK sul LAB'
    Check ($pristine -eq (Get-State)) 'L02 preflight non scrive'

    foreach ($k in @('forward', 'rollback')) {
        $o = Invoke-Sql ("SET @KeepStoreConfirmIndiciRollback = 1;`n" + (Lab-Script $k 'taikun' 'ks_claude_lab')) -Write -Force
        Check ($pristine -eq (Get-State)) ('L03 ' + $k + ' con database sbagliato in --force: nessuna scrittura')
        $o = Invoke-Sql ("SET @KeepStoreConfirmIndiciRollback = 1;`n" + (Lab-Script $k $labDb 'ks_taikun')) -Write -Force
        Check ($pristine -eq (Get-State)) ('L04 ' + $k + ' con account sbagliato in --force: nessuna scrittura')
    }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    $sw.Stop()
    Check ($o.Contains('ANAGRAFICHE_INDICI_FORWARD_OK')) ('L05 forward OK (' + $sw.ElapsedMilliseconds + ' ms compreso l''avvio del client)')
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check ($o.Contains('ANAGRAFICHE_INDICI_VERIFY_OK')) 'L06 verify OK'
    Check ((Get-Ix) -eq $expected) 'L07 sei indici IX_ sulle colonne giuste'
    $after = Get-State
    $pd = $pristine.Split('|'); $ad = $after.Split('|')
    Check (($pd[2..5] -join '|') -eq ($ad[2..5] -join '|')) 'L08 dati delle quattro tabelle identici'

    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    Check ($o.Contains('ANAGRAFICHE_INDICI_FORWARD_OK') -and $after -eq (Get-State)) 'L09 forward ripetuto: nessun cambio'
    $o = Invoke-Sql (Lab-Script 'rollback' $labDb 'ks_claude_lab') -Write -Force
    Check ($after -eq (Get-State) -and -not $o.Contains('ANAGRAFICHE_INDICI_ROLLBACK_OK')) 'L10 rollback senza conferma: STOP senza scritture'

    $o = Invoke-Sql ("SET @KeepStoreConfirmIndiciRollback = 1;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write
    Check ($o.Contains('ANAGRAFICHE_INDICI_ROLLBACK_OK') -and $pristine -eq (Get-State)) 'L11 rollback OK: indici e dati come all''inizio'

    # altro database di Enzo: un indice equivalente con un altro nome esiste gia
    [void](Invoke-Sql "ALTER TABLE gruppi ADD INDEX ks_prova_gruppi_padre (IdPadre); SELECT 'ok' AS ksval;" -Write)
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write
    $ix = Get-Ix
    Check ($o.Contains('ANAGRAFICHE_INDICI_FORWARD_OK') -and $ix.Contains('gruppi.ks_prova_gruppi_padre(IdPadre)') -and -not $ix.Contains('IX_gruppi_IdPadre')) 'L12 indice equivalente con altro nome: saltato'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check ($o.Contains('ANAGRAFICHE_INDICI_VERIFY_OK')) 'L13 verify OK con l''indice equivalente'
    $o = Invoke-Sql ("SET @KeepStoreConfirmIndiciRollback = 1;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write
    Check ($o.Contains('ANAGRAFICHE_INDICI_ROLLBACK_OK') -and (Get-Ix) -eq 'gruppi.ks_prova_gruppi_padre(IdPadre)') 'L14 rollback lascia l''indice che non ha creato'
    [void](Invoke-Sql "ALTER TABLE gruppi DROP INDEX ks_prova_gruppi_padre; SELECT 'ok' AS ksval;" -Write)

    # nome IX_ gia usato su un'altra colonna: STOP senza scritture
    [void](Invoke-Sql "ALTER TABLE gruppi ADD INDEX IX_gruppi_IdPadre (Codice); SELECT 'ok' AS ksval;" -Write)
    $mid = Get-State
    $o = Invoke-Sql (Lab-Script 'forward' $labDb 'ks_claude_lab') -Write -Force
    Check ($mid -eq (Get-State) -and -not $o.Contains('ANAGRAFICHE_INDICI_FORWARD_OK')) 'L15 nome IX_ su un''altra colonna: STOP senza scritture'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab')
    Check (-not $o.Contains('ANAGRAFICHE_INDICI_VERIFY_OK')) 'L16 verify non OK con il nome sbagliato'
    $o = Invoke-Sql ("SET @KeepStoreConfirmIndiciRollback = 1;`n" + (Lab-Script 'rollback' $labDb 'ks_claude_lab')) -Write -Force
    Check ($mid -eq (Get-State)) 'L17 rollback non toglie un IX_ su un''altra colonna'
    [void](Invoke-Sql "ALTER TABLE gruppi DROP INDEX IX_gruppi_IdPadre; SELECT 'ok' AS ksval;" -Write)
} finally {
    $now = Get-State
    if ($now -ne $pristine) {
        Write-Host '  ...  ripristino di emergenza'
        foreach ($i in $indici) {
            $n = 'IX_' + $i.T + '_' + $i.C
            [void](Invoke-Sql ("SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '" + $i.T + "' AND INDEX_NAME = '" + $n + "') > 0, 'ALTER TABLE " + $i.T + " DROP INDEX " + $n + "', 'SELECT 1'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st;") -Write)
        }
        [void](Invoke-Sql "SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'ks_prova_gruppi_padre') > 0, 'ALTER TABLE gruppi DROP INDEX ks_prova_gruppi_padre', 'SELECT 1'); PREPARE ks_st FROM @ks_s; EXECUTE ks_st; DEALLOCATE PREPARE ks_st;" -Write)
    }
    Check ((Get-State) -eq $pristine -and (Get-Create) -eq $pristineCreate) 'L18 LAB come all''inizio (indici, dati, SHOW CREATE TABLE)'
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('ANAGRAFICHE_INDICI FAIL (LAB): ' + $labFails.Count); exit 1 }
Write-Host 'ANAGRAFICHE_INDICI PASS'
exit 0
