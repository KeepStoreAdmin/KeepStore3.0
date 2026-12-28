[CmdletBinding()]
param([switch]$SkipLab, [string]$DocPath, [string]$DocPrima, [string]$Root)

# GESTIONALE-ASSISTENZA-3. Script di accettazione e lavorazione: quattordici colonne, difetto, danni, cose lasciate e nota da 500 lettere o piu, quattro routine.
# (A) regole statiche su docs/ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md. (B) LAB MySQL 8.4: mette prima gli script 1A, poi questi, prova i gesti e toglie tutto.
# Schede di prova col nome "KSAT ...". -DocPath serve alle mutazioni, -DocPrima prova il passaggio dallo script 2B del 27/12 o da una versione precedente di questo. Solo ASCII. Mai segreti ne nomi di clienti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = if ($Root) { $Root } else { Split-Path -Parent $PSScriptRoot }
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md' }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$doc1 = [IO.File]::ReadAllText((Join-Path $root 'docs\ASSISTENZA_DB_SCRIPTS.md'), $utf8)
$tag = '20261227_ASSISTENZA_DB_3_'
$tag1 = '20261226_ASSISTENZA_DB_1A_'
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
function Get-Script([string]$d, [string]$t, [string]$k) {
    $m = [regex]::Match($d, '(?s)## ' + $t + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}
$fails = New-Object Collections.Generic.List[string]
foreach ($k in @('preflight', 'forward', 'routine', 'verify', 'rollback')) {
    $s = Get-Script $doc $tag $k
    if ($null -eq $s) { $fails.Add('D01 manca ' + $k); continue }
    if (-not ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';") -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'))) { $fails.Add('D02 parametri e controllo ' + $k) }
    if ($s -match '[^\x00-\x7F]') { $fails.Add('D03 solo ASCII ' + $k) }
    if ($s -match '(?im)DEFINER|^\s*USE\s') { $fails.Add('D04 DEFINER o USE ' + $k) }
    foreach ($line in ($s -split "`n")) {
        if ($line -match "'ALTER TABLE " -and -not $line.StartsWith('SET @ks_s = IF(' + $guard)) { $fails.Add('D05 scrittura senza controllo ' + $k) }
        if ($line -match '^(ALTER|CREATE TABLE|INSERT|UPDATE|DELETE|TRUNCATE)\s') { $fails.Add('D06 scrittura diretta ' + $k) }
    }
}
if ($fails.Count -gt 0) { $fails | ForEach-Object { Write-Host ('  FAIL ' + $_) }; exit 1 }
Write-Host '  ok   statico'
if ($SkipLab) { Write-Host 'ASSISTENZA_LAVORA_DB PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$lucchetto = $null
for ($i = 0; $i -lt 180 -and $null -eq $lucchetto; $i++) {
    try { $lucchetto = [IO.File]::Open('C:\Temp\KeepStoreLabSiteTests.lock', [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) } catch { Start-Sleep -Seconds 10 }
}
if ($null -eq $lucchetto) { Write-Host 'ASSISTENZA_LAVORA_DB STOP: LAB occupato da un altra prova'; exit 1 }
$tmp = Join-Path $env:TEMP ('ks-assistenza-lavora-' + [Guid]::NewGuid().ToString('N'))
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
function Lab-Script([string]$k, [string]$d = $doc, [string]$t = $tag) {
    $s = [regex]::Replace((Get-Script $d $t $k), "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $labDb + "';")
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = 'ks_claude_lab';")
}
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'ASSISTENZA_LAVORA_DB STOP: LAB non riconosciuto o non 8.4'; $lucchetto.Dispose(); exit 1 }
$tabelle = "'schedeinterventoin', 'schedelavorazione', 'schedainterventoin_varianti', 'schedadocumenti', 'schedeinterventoout', 'tokencollaboratori', 'schedatipobenevariante', 'schedatipobene', 'marche'"
$nuove = "'schedeinterventopezzi', 'schedamodelli', 'schedalistino', 'schedatipobenevoci', 'schedaimpostazioni', 'schedatariffe'"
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
CHECKSUM TABLE schedeinterventoin, schedelavorazione, schedainterventoin_varianti, schedadocumenti, schedeinterventoout, tokencollaboratori, schedatipobenevariante, schedatipobene, marche;
"@
function Get-State {
    $o = Invoke-Sql $stateSql
    return ((Get-Value $o 'ksval') + '|' + (@([regex]::Matches($o, '(?m)^\S+\.(\w+)\t(\d+)\s*$') | ForEach-Object { $_.Groups[1].Value + ':' + $_.Groups[2].Value }) -join ','))
}
$mie = "(SELECT id FROM (SELECT id FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %') ks)"
function Remove-TestData([string]$autoInc, [switch]$Nuove, [switch]$Tariffe) {
    $sql = "DELETE FROM schedelavorazione WHERE SchedaId IN $mie;`nDELETE FROM schedadocumenti WHERE SchedaId IN $mie;`n"
    $sql += "DELETE FROM schedainterventoin_varianti WHERE schedeinterventoinid IN $mie;`n"
    if ($Nuove) { $sql += "DELETE FROM schedatipobenevoci;`nDELETE FROM schedalistino;`nDELETE FROM schedamodelli;`n" }
    if ($Tariffe) { $sql += "DELETE FROM schedatariffe;`n" }
    $sql += "DELETE FROM schedatipobenevariante WHERE Variante LIKE 'KSAT %';`n"
    $sql += "DELETE FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %';`nDELETE FROM marche WHERE Descrizione LIKE 'KSAT %';`n"
    foreach ($p in ($autoInc -split ',')) { $kv = $p -split '='; if ($kv.Count -eq 2 -and $kv[1] -match '^\d+$' -and $kv[0] -match '^(schedeinterventoin|schedelavorazione|schedadocumenti|schedainterventoin_varianti|schedatipobenevariante|marche)$') { $sql += 'ALTER TABLE ' + $kv[0] + ' AUTO_INCREMENT = ' + $kv[1] + ";`n" } }
    [void](Invoke-Sql ($sql + "SELECT 'ok' AS ksval;") -Write -Force)
}
function Lavora([string]$azione, [string]$vers, [string]$resto, [string]$az = '1', [string]$id = '@a', [string]$coda = 'NULL, NULL, NULL') { return "CALL AssistenzaLavora($id, $vers, $az, 7, '$azione', $resto, $coda, @n);`n" }
# coda: da prezzare, riparazione concordata, modo del consenso
function Salva([string]$id, [string]$vers, [string]$nome, [string]$rip, [string]$spesa = '50', [string]$difetto = "'Rotto'", [string]$tel = "'081 000.0002'", [string]$nota = 'NULL', [string]$noteOgg = 'NULL', [string]$marca = 'NULL', [string]$modello = 'NULL', [string]$marcaId = 'NULL', [string]$est = 'NULL', [string]$acc = '1') { return "CALL AssistenzaSalva($id, $vers, 1, 7, 0, 'KSAT $nome', '333 0000001', $tel, NULL, (SELECT MIN(id) FROM schedatipobene), $marcaId, NULL, 'Prova', NULL, $difetto, NULL, NULL, NULL, $nota, $noteOgg, $acc, $spesa, 0, NULL, 0, NULL, 0, NULL, '[]', '$rip', UUID(), NULL, NULL, $marca, $modello, $est, @a);`n" }
# resto: stato, tipo, riga, articolo, descrizione, qnt, prezzo, costo, minuti, nota cliente, nota interna, importo, collaudo
function Riga([string]$tipo, [string]$d, [string]$q, [string]$p, [string]$nc = 'NULL', [string]$ni = 'NULL') { return "NULL, $tipo, NULL, NULL, $d, $q, $p, 1.5, 10, $nc, $ni, NULL, NULL" }
function Stato([string]$st, [string]$imp = 'NULL', [string]$col = 'NULL', [string]$nc = 'NULL', [string]$ni = 'NULL') { return "$st, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, $nc, $ni, $imp, $col" }
function Nuova([string]$nome, [string]$accordo) { return "INSERT INTO schedeinterventoin (AziendeId, DataIngresso, Nominativo, TipoBeneId, TipoAccordo, MaxSpesa) VALUES (1, CURDATE(), 'KSAT $nome', 1, $accordo, 50);`nSET @a = LAST_INSERT_ID();`nINSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data) VALUES (@a, -1, NOW());`n" }
$chi = "SELECT id INTO @a FROM schedeinterventoin WHERE Nominativo = 'KSAT {0}';`n"
$ver = "(SELECT CONCAT_WS('|', Versione, TipoAccordo, MaxSpesa) FROM schedeinterventoin WHERE id = @a)"
$ult = "(SELECT CONCAT_WS('|', StatoInterventoId, OperatoriId, Costo, COALESCE(Motivazione, 'NULL'), COALESCE(NotaInterna, 'NULL')) FROM schedelavorazione WHERE SchedaId = @a ORDER BY id DESC LIMIT 1)"
$f1 = (Lab-Script 'forward' $doc1 $tag1) + "`n" + (Lab-Script 'routine' $doc1 $tag1)
$fwd = Lab-Script 'forward'; $rtn = Lab-Script 'routine'
$conf = "SET @KeepStoreConfirmAssistenzaLavoraRollback = 1;`n"; $rbk = $conf + (Lab-Script 'rollback')
$stopPre = 'KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'
$state0 = Get-State; $auto = ($state0 -split '\|')[0]
$fatto1 = $false; $fatto2 = $false
try {
    $o = Invoke-Sql $fwd -Write -Force
    Check ($o.Contains($stopPre) -and $state0 -eq (Get-State)) 'S01 senza gli script della fase 1, in --force: nessuna scrittura' $o
    $fatto1 = $true
    $o = Invoke-Sql $f1 -Write
    Check ($o.Contains('ASSISTENZA_DB_ROUTINE_OK')) 'S02 script della fase 1' $o
    $s1 = Get-State
    $o = (Invoke-Sql (Get-Script $doc $tag 'forward') -Write -Force) + (Invoke-Sql (Get-Script $doc $tag 'routine') -Write -Force) + (Invoke-Sql ($conf + (Get-Script $doc $tag 'rollback')) -Write -Force)
    Check (([regex]::Matches($o, 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI').Count -ge 3) -and $s1 -eq (Get-State)) 'S03 database e account sbagliati, in --force: nessuna scrittura' $o
    $o = Invoke-Sql $rtn -Write -Force
    Check ($o.Contains($stopPre) -and $s1 -eq (Get-State)) 'S04 routine prima del forward: nessuna scrittura' $o
    $fatto2 = $true
    if ($DocPrima) { $dp = [IO.File]::ReadAllText($DocPrima, $utf8); $tp = if ($dp.Contains($tag)) { $tag } else { '20261227_ASSISTENZA_DB_2B_' }; $o = Invoke-Sql ((Lab-Script 'forward' $dp $tp) + "`n" + (Lab-Script 'routine' $dp $tp)) -Write; $v = Invoke-Sql (Lab-Script 'verify'); Check ($o.Contains('ASSISTENZA_LAVORA_ROUTINE_OK') -and -not $v.Contains('ASSISTENZA_LAVORA_VERIFY_OK')) 'S06 versione precedente messa prima: il verify nuovo la riconosce come vecchia' ($o + $v) ; $o = Invoke-Sql $fwd -Write; $v = Invoke-Sql (Lab-Script 'verify'); Check ($o.Contains('ASSISTENZA_LAVORA_FORWARD_OK') -and -not $v.Contains('ASSISTENZA_LAVORA_VERIFY_OK')) 'S11 campi nuovi ma routine vecchia: il verify se ne accorge' ($o + $v) }
    $p = Invoke-Sql (Lab-Script 'preflight'); $o = Invoke-Sql ($fwd + "`n" + $rtn) -Write; $s2 = Get-State
    $o2 = Invoke-Sql ($fwd + "`n" + $rtn) -Write; $v = Invoke-Sql (Lab-Script 'verify')
    Check ($p.Contains('ASSISTENZA_LAVORA_PREFLIGHT_OK') -and $o.Contains('ASSISTENZA_LAVORA_ROUTINE_OK') -and $o2.Contains('ASSISTENZA_LAVORA_ROUTINE_OK') -and $v.Contains('ASSISTENZA_LAVORA_VERIFY_OK') -and $s2 -eq (Get-State)) 'S05 preflight, forward, routine, verify; ripetibile' ($p + $o + $o2 + $v)
    # Chi ha gia eseguito la versione con la nota da 100: il verify se ne accorge, il forward la completa, il rollback la riporta indietro tutta
    $corta = "ALTER TABLE schedeinterventoin MODIFY COLUMN InfoNote varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL;"
    [void](Invoke-Sql $corta -Write -Force); $v = Invoke-Sql (Lab-Script 'verify'); $r = Invoke-Sql $rtn -Write -Force
    $o = Invoke-Sql $fwd -Write
    Check (-not $v.Contains('ASSISTENZA_LAVORA_VERIFY_OK') -and $r.Contains($stopPre) -and $o.Contains('ASSISTENZA_LAVORA_FORWARD_OK') -and $s2 -eq (Get-State)) 'S07 nota rimasta a 100: verify e routine si fermano, il forward completa' ($v + $r + $o)
    [void](Invoke-Sql $corta -Write -Force); $o = Invoke-Sql $rbk -Write
    Check ($o.Contains('ASSISTENZA_LAVORA_ROLLBACK_OK') -and $s1 -eq (Get-State)) 'S08 rollback da nota a 100 e gli altri a 500: torna tutto a 100' $o
    [void](Invoke-Sql ($fwd + "`n" + $rtn) -Write)
    [void](Invoke-Sql "INSERT INTO schedeinterventoin (AziendeId, DataIngresso, Nominativo, TipoBeneId, InfoNote) VALUES (1, CURDATE(), 'KSAT Nota', 1, REPEAT('n', 101));" -Write -Force); $s9 = Get-State
    $o = Invoke-Sql $rbk -Write -Force
    Check ($o.Contains($stopPre) -and $s9 -eq (Get-State)) 'S09 rollback con la sola nota lunga: si rifiuta e non scrive' $o
    [void](Invoke-Sql "UPDATE schedeinterventoin SET InfoNote = NULL, NoteOggetto = 'x' WHERE Nominativo = 'KSAT Nota';" -Write -Force); $s9 = Get-State
    $o = Invoke-Sql $rbk -Write -Force
    Check ($o.Contains($stopPre) -and $s9 -eq (Get-State)) 'S10 rollback con le sole note sull oggetto: si rifiuta e non scrive' $o
    [void](Invoke-Sql "UPDATE schedeinterventoin SET NoteOggetto = NULL, Richieste = REPEAT('r', 256) WHERE Nominativo = 'KSAT Nota';" -Write -Force); $s9 = Get-State
    $o = Invoke-Sql $rbk -Write -Force
    Check ($o.Contains($stopPre) -and $s9 -eq (Get-State)) 'S12 rollback con il solo chiede anche lungo: si rifiuta e non scrive' $o
    [void](Invoke-Sql "DELETE FROM schedeinterventoin WHERE Nominativo = 'KSAT Nota';" -Write -Force)

    $o = Invoke-Sql ((Nuova 'Uno' '1') + (Lavora 'RIGA' '0' (Riga '2' "' Batteria '" '2' '10.335')) + "SELECT CONCAT_WS('#', @n, $ver, $ult, (SELECT CONCAT_WS('|', Tipo, ArticoliId, Descrizione, Qnt, Importo, CostoInterno, Minuti, OperatoriId, Data IS NOT NULL) FROM schedadocumenti WHERE SchedaId = @a)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '1#1|1|50.000#1|7|0.000|NULL|NULL#2|-1|Batteria|2.000|20.680|1.50|10|7|1 ') 'L01 ricambio per due pezzi: totale della riga, passo in lavorazione, versione che sale' ($x + $o)
    $o = Invoke-Sql (($chi -f 'Uno') + (Lavora 'RIGA' '0' (Riga '3' "'Parcheggio'" '1' '3')) + (Lavora 'RIGA' '1' (Riga '3' "'Parcheggio'" '1' '3') '-9') + (Lavora 'RIGA' '1' (Riga '3' "'Parcheggio'" '1' '3') '1' '-5') + "SELECT CONCAT_WS('#', $ver, (SELECT COUNT(*) FROM schedadocumenti WHERE SchedaId = @a)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '1|1|50.000#1 SCHEDA_CAMBIATA,INESISTENTE,INESISTENTE') 'L02 versione vecchia (doppio clic o altra postazione), altra azienda, scheda che non c e: rifiutate' $x
    $o = Invoke-Sql (($chi -f 'Uno') + (Lavora 'RIGA' '1' (Riga '1' "'Sostituito vetro'" '1' '40' 'NULL' "'vite rovinata'")) + "SELECT CONCAT_WS('#', $ver, $ult) AS ksval;") -Write -Force
    $r = Invoke-Sql (($chi -f 'Uno') + "CALL RiepilogoSchedaIntervento(@a);") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + $r.Contains('Sostituito vetro') + ' ' + $r.Contains('vite rovinata')
    Check ($x -eq '2|1|50.000#1|7|0.000|Sostituito vetro|vite rovinata True False') 'L03 lavoro: il cliente legge il lavoro, mai la nota interna' $x
    $o = Invoke-Sql (($chi -f 'Uno') + "SELECT MIN(id), MAX(id) INTO @r1, @r2 FROM schedadocumenti WHERE SchedaId = @a;`n" + (Lavora 'ANNULLA' '2' 'NULL, NULL, @r1, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL') + (Lavora 'ANNULLA' '2' 'NULL, NULL, @r2, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL') + "SELECT CONCAT_WS('#', $ver, $ult, (SELECT GROUP_CONCAT(Descrizione) FROM schedadocumenti WHERE SchedaId = @a)) AS ksval;") -Write -Force
    $r = Invoke-Sql (($chi -f 'Uno') + "CALL RiepilogoSchedaIntervento(@a);") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o) + ' ' + $r.Contains('Sostituito vetro')
    Check ($x -eq '3|1|50.000#1|7|0.000|NULL|Tolto: Sostituito vetro#Batteria RIGA_NON_ULTIMA False') 'L04 si toglie solo l ultima riga, resta scritto e il cliente non legge piu il lavoro tolto' $x
    $o = Invoke-Sql ((Nuova 'Due' '3') + (Lavora 'STATO' '0' (Stato '4' 'NULL' 'NULL' "'Serve la scheda'")) + (Lavora 'RIGA' '1' (Riga '3' "'Corriere'" '1' '5')) + "SELECT $ult AS ksval;`n" + (Lavora 'STATO' '2' (Stato '1' '120.50')) + "SELECT CONCAT_WS('#', $ver, $ult) AS ksval2;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Value $o 'ksval2') + ' ' + (Get-Errors $o)
    Check ($x -eq '4|7|0.000|NULL|NULL 3|1|120.500#1|7|0.000|NULL|Il cliente accetta la nuova cifra. ') 'L05 preventivo: una spesa non toglie l attesa; accettato diventa fino a un importo, col prima e il dopo' $x
    $o = Invoke-Sql ("INSERT INTO schedatipobenevoci (TipoBeneId, Gruppo, Descrizione) VALUES (1, 3, 'Schermo');`n" + ($chi -f 'Due') + (Lavora 'STATO' '3' (Stato '3')) + (Lavora 'STATO' '3' (Stato '3' 'NULL' "'Schermo: va bene'")) + "SELECT CONCAT_WS('#', $ult, (SELECT Collaudo FROM schedeinterventoin WHERE id = @a)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '3|7|0.000|NULL|NULL#Schermo: va bene MANCA_IL_COLLAUDO') 'L06 pronta solo col collaudo' $x
    $o = Invoke-Sql (($chi -f 'Due') + (Lavora 'BOH' '4' (Stato '1')) + (Lavora 'RIGA' '4' (Riga '9' "'x'" '1' '1')) + (Lavora 'RIGA' '4' (Riga '1' "' '" '1' '1')) + (Lavora 'RIGA' '4' (Riga '1' "'x'" '0' '1')) + (Lavora 'RIGA' '4' (Riga '1' "'x'" '1' '-1')) + (Lavora 'STATO' '4' (Stato '-2')) + (Lavora 'STATO' '4' (Stato '4' '10')) + "SELECT $ver AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '4|1|120.500 AZIONE_NON_VALIDA,AZIONE_NON_VALIDA,MANCA_LA_DESCRIZIONE,QUANTITA_NON_VALIDA,IMPORTO_NON_VALIDO,AZIONE_NON_VALIDA,AZIONE_NON_VALIDA') 'L07 sette richieste sbagliate: niente scritto' $x
    $o = Invoke-Sql ((Nuova 'Quattro' '4') + "UPDATE schedeinterventoin SET Garanzia = 1 WHERE id = @a;`n" + (Lavora 'STATO' '0' (Stato '5')) + (Lavora 'RIGA' '1' (Riga '3' "'Diagnosi'" '1' '0')) + "SELECT $ult AS ksval;`n" + (Lavora 'STATO' '2' (Stato '1' '60')) + "SELECT CONCAT_WS('#', $ver, (SELECT Garanzia FROM schedeinterventoin WHERE id = @a)) AS ksval2;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Value $o 'ksval2') + ' ' + (Get-Errors $o)
    Check ($x -eq '5|7|0.000|NULL|NULL 3|1|60.000#0 ') 'L09 rifiutata resta rifiutata con una riga nuova; chi accetta di pagare non e piu in garanzia' $x
    $o = Invoke-Sql ((Nuova 'Tre' '2') + "UPDATE schedelavorazione SET Data = DATE_ADD(NOW(), INTERVAL 1 DAY) WHERE SchedaId = @a;`n" + (Lavora 'STATO' '0' (Stato '1' '80')) + "SELECT CONCAT_WS('#', $ver, (SELECT StatoInterventoId FROM schedelavorazione WHERE SchedaId = @a ORDER BY DATE_FORMAT(Data, '%Y%m%d%H%i') DESC, id DESC LIMIT 1)) AS ksval;`nINSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data) VALUES (@a, -2, '2020-01-01');`n" + (Lavora 'RIGA' '1' (Riga '1' "'x'" '1' '1'))) -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '1|2|80.000#1 GIA_CONSEGNATA') 'L08 orologio di una postazione avanti: vale l ultimo gesto; prezzo fisso resta fisso; consegnata non si tocca' $x
    $rip = '[{"VarianteId":0,"Nome":" KSAT Orlo ","Prezzo":25.5,"Tieni":1},{"VarianteId":0,"Nome":"KSAT Zip"}]'
    $o = Invoke-Sql ((Salva '0' '0' 'Banco' $rip '50' "REPEAT('x', 500)" "'081 000.0002'" "REPEAT('n', 500)") + "SELECT CONCAT_WS('#', (SELECT CONCAT_WS('|', CHAR_LENGTH(Difetto), CHAR_LENGTH(InfoNote), TelefonoNorm, CellulareNorm) FROM schedeinterventoin WHERE id = @a), (SELECT GROUP_CONCAT(CONCAT_WS('|', v.Variante, v.Attivo, COALESCE(r.PrezzoManualeIvato, 'NULL'), COALESCE((SELECT l.Prezzo FROM schedalistino l WHERE l.VarianteId = v.id), 'NULL')) ORDER BY r.id) FROM schedainterventoin_varianti r JOIN schedatipobenevariante v ON v.id = r.Schedatipobenevarianteid WHERE r.schedeinterventoinid = @a)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -match '^500\|500\|0810000002\|3330000001#KSAT Orlo\|1\|25\.50*\|25\.50,KSAT Zip\|0\|NULL\|NULL $') 'A01 riparazioni scritte al banco: nome, prezzo, tenuta o spenta; difetto e nota da 500 lettere; altro telefono in cifre' ($x + $o)
    $o = Invoke-Sql ((Salva '0' '0' 'Banco2' '[{"VarianteId":0,"Nome":"ksat orlo","Prezzo":30,"Tieni":1}]') + (Salva '0' '0' 'Banco3' '[{"VarianteId":0,"Nome":"KSAT Zip"},{"VarianteId":0,"Nome":"ksat zip "}]') + (Salva '0' '0' 'Banco4' '[{"VarianteId":0,"Nome":" "}]') + "SELECT CONCAT_WS('#', (SELECT COUNT(*) FROM schedatipobenevariante WHERE Variante LIKE 'KSAT %'), (SELECT GROUP_CONCAT(Prezzo) FROM schedalistino), (SELECT COUNT(*) FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT Banco%')) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '2#25.50#2 RIPARAZIONE_NON_VALIDA,RIPARAZIONE_NON_VALIDA') 'A02 stesso nome: niente doppioni e listino non toccato; due volte lo stesso nome o nome vuoto rifiutati' $x
    $o = Invoke-Sql (($chi -f 'Banco') + (Salva '@a' '0' 'Banco' '[]' '60') + ($chi -f 'Banco') + (Lavora 'RIGA' '1' (Riga '1' "'Orlo'" '1' 'NULL') '1' '@a' '1, NULL, NULL') + (Salva '@a' '2' 'Banco' '[]' '99') + ($chi -f 'Banco') + (Salva '@a' '2' 'Banco' '[]' '60') + ($chi -f 'Banco') + "SELECT $ver AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '3|1|60.000 IMPORTO_GIA_PATTUITO') 'A03 prima del lavoro la cifra si corregge; dopo il primo passo dall accettazione no' ($x + $o)
    $o = Invoke-Sql (($chi -f 'Banco') + (Lavora 'IMPORTO' '3' (Stato 'NULL' '85.5')) + (Lavora 'IMPORTO' '3' (Stato 'NULL' 'NULL' 'NULL' 'NULL' "'Zip rotta'")) + (Lavora 'IMPORTO' '3' (Stato 'NULL' '85.5' 'NULL' 'NULL' "'Zip rotta'") '1' '@a' 'NULL, NULL, 2') + "SELECT CONCAT_WS('#', $ver, $ult, (SELECT CONCAT_WS('|', ImportoPrima, ImportoDopo, ModoConsenso) FROM schedelavorazione WHERE SchedaId = @a ORDER BY id DESC LIMIT 1)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '4|1|85.500#1|7|0.000|NULL|Importo cambiato: Zip rotta#60.00|85.50|2 MANCA_IL_MOTIVO,IMPORTO_NON_VALIDO') 'A04 cambio dell importo: serve il motivo, resta il prima, il dopo e come ha detto si' $x
    $o = Invoke-Sql (($chi -f 'Banco') + "SELECT id, DaPrezzare INTO @r, @dp FROM schedadocumenti WHERE SchedaId = @a;`n" + (Lavora 'PREZZO' '4' 'NULL, NULL, @r, NULL, NULL, NULL, 12.345, NULL, NULL, NULL, NULL, NULL, NULL') + (Lavora 'PREZZO' '5' 'NULL, NULL, -5, NULL, NULL, NULL, 12, NULL, NULL, NULL, NULL, NULL, NULL') + "SELECT CONCAT_WS('#', @dp, (SELECT CONCAT_WS('|', Importo, DaPrezzare) FROM schedadocumenti WHERE id = @r)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -match '^1#12\.350*\|0 INESISTENTE$' -or $x -match '^1#12\.340*\|0 INESISTENTE$') 'A05 riga del tecnico senza prezzo: il prezzo lo mette il banco' $x
    $o = Invoke-Sql (($chi -f 'Banco2') + "SELECT id INTO @c FROM schedainterventoin_varianti WHERE schedeinterventoinid = @a;`n" + (Lavora 'RIGA' '0' (Riga '1' "'Orlo'" '1' 'NULL') '1' '@a' '1, @c, NULL') + (Lavora 'RIGA' '1' (Riga '1' "'Altro'" '1' '7' "'per il cliente'") '1' '@a' 'NULL, NULL, NULL') + (Lavora 'RIGA' '2' (Riga '1' "'Falso'" '1' 'NULL') '1' '@a' '1, 999999999, NULL') + "SELECT MAX(id) INTO @u FROM schedadocumenti WHERE SchedaId = @a;`nUPDATE schedelavorazione SET Data = '2020-01-01' WHERE RigaId = @u;`n" + (Lavora 'ANNULLA' '2' 'NULL, NULL, @u, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL') + "SELECT CONCAT_WS('#', (SELECT GROUP_CONCAT(CONCAT_WS('|', Descrizione, Importo, DaPrezzare)) FROM schedadocumenti WHERE SchedaId = @a), (SELECT COUNT(*) FROM schedelavorazione WHERE SchedaId = @a AND Motivazione LIKE '%per il cliente%')) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -match '^Orlo\|30\.0*\|0#0 RIPARAZIONE_NON_VALIDA$') 'A06 lavoro concordato: il prezzo lo prende il database; tolta la riga, il cliente non legge il suo passo anche con ore diverse' $x
    $pp = @(1..3 | ForEach-Object { Start-Insieme ((1..5 | ForEach-Object { Salva '0' '0' ('Tre' + $_) '[]' }) -join '') ('tre' + $_ + '.txt') })
    $pp | ForEach-Object { [void]$_.WaitForExit(120000) }
    $e = (1..3 | ForEach-Object { Get-Errors (Read-Uscita ('tre' + $_ + '.txt')) }) -join ''
    $o = Invoke-Sql "SELECT CONCAT_WS('|', COUNT(*), COUNT(DISTINCT NumIntervento), MAX(NumIntervento) - MIN(NumIntervento) + 1) AS ksval FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT Tre_';"
    $x = (Get-Value $o 'ksval') + ' ' + $e
    Check ($x -eq '15|15|15 ') 'A07 tre postazioni che salvano insieme cinque volte: quindici numeri di fila, nessun doppione e nessun salto' $x
    $vecchia = "1, 'KSATOLD1', 999998, CURDATE(), NULL, 0, 7, 'KSAT Vecchia', NULL, NULL, NULL, 0, NULL, NULL, NULL, 0, NULL, 0, NULL, 1, 0, 'x', NULL, NULL, NULL, NULL, NULL, 'rotto', NULL, NULL, 0, 0, 0, 0, 1"
    $o = Invoke-Sql ("CALL Newschedeinterventoin($vecchia, REPEAT('n', 500), @a);`nSELECT CHAR_LENGTH(InfoNote) INTO @l1 FROM schedeinterventoin WHERE id = @a;`nUPDATE schedeinterventoin SET InfoNote = NULL WHERE id = @a;`nCALL Modschedeinterventoin($vecchia, REPEAT('m', 500), @a, @r);`nSELECT CONCAT_WS('|', @l1, CHAR_LENGTH(InfoNote)) AS ksval FROM schedeinterventoin WHERE id = @a;") -Write -Force
    $x = Get-Value $o 'ksval'
    Check ($x -eq '500|500') 'A08 anche la maschera di prima salva e risalva 500 lettere di nota senza tagliarle' ($x + $o)
    $m1 = "(SELECT CONCAT_WS('|', m.Descrizione, m.Abilitato, d.Descrizione, d.MarcheId = m.id, s.ModelliId = d.id, CHAR_LENGTH(s.NoteOggetto), COALESCE((SELECT l.Prezzo FROM schedalistino l JOIN schedatipobenevariante v ON v.id = l.VarianteId WHERE l.ModelliId = d.id AND v.Variante = 'KSAT Vetro'), 'NULL')) FROM schedeinterventoin s LEFT JOIN marche m ON m.id = s.Marca LEFT JOIN schedamodelli d ON d.id = s.ModelliId WHERE s.id = @a)"
    $o = Invoke-Sql ((Salva '0' '0' 'Live1' '[{"VarianteId":0,"Nome":"KSAT Vetro","Prezzo":90,"Tieni":1}]' '50' "'Rotto'" "'081 1'" 'NULL' "REPEAT('o', 500)" "' KSAT Marca '" "'KSAT Mod'") + "SELECT $m1 AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -match '^KSAT Marca\|0\|KSAT Mod\|1\|1\|500\|90\.0*\s*$') 'M01 marca e modello scritti al banco: aggiunti e collegati, marca spenta, prezzo sul modello nuovo, note da 500' ($x + $o)
    $o = Invoke-Sql ((Salva '0' '0' 'Live2' '[]' '50' "'Rotto'" "'081 1'" 'NULL' 'NULL' "'ksat marca'" "'ksat mod'") + (Salva '0' '0' 'Live3' '[]') + (Salva '0' '0' 'Live4' '[{"VarianteId":0,"Nome":" "}]' '50' "'Rotto'" "'081 1'" 'NULL' 'NULL' "'KSAT Mai'" "'KSAT Mai'") + "SELECT CONCAT_WS('|', (SELECT COUNT(*) FROM marche WHERE Descrizione LIKE 'KSAT %'), (SELECT COUNT(*) FROM schedamodelli), (SELECT COUNT(*) FROM schedeinterventoin WHERE Nominativo = 'KSAT Live3' AND Marca IS NULL AND ModelliId IS NULL)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '1|1|1 RIPARAZIONE_NON_VALIDA') 'M02 gia in elenco: riconosciuti senza doppioni; senza spunta o con un salvataggio rifiutato non si aggiunge niente' ($x + $o)
    $o = Invoke-Sql (($chi -f 'Live2') + (Salva '@a' '0' 'Live2' '[]' '50' "'Rotto'" "'081 1'" 'NULL' "' Blu '" 'NULL' "'KSAT Due'" "(SELECT id FROM marche WHERE Descrizione = 'KSAT Marca')") + "SELECT CONCAT_WS('|', $m1, (SELECT NoteOggetto FROM schedeinterventoin WHERE id = @a)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq 'KSAT Marca|0|KSAT Due|1|1|3|NULL|Blu ') 'M03 correzione: modello nuovo sulla marca che c e gia, note riscritte' ($x + $o)
    $pp = @(1..3 | ForEach-Object { $k = $_; Start-Insieme ((1..5 | ForEach-Object { Salva '0' '0' ('Insieme' + $k + $_) '[]' '50' "'Rotto'" "'081 1'" 'NULL' 'NULL' ("'KSAT Gara" + $_ + "'") ("'KSAT Gara" + $_ + "'") }) -join '') ('gara' + $_ + '.txt') })
    $pp | ForEach-Object { [void]$_.WaitForExit(120000) }
    $e = (1..3 | ForEach-Object { Get-Errors (Read-Uscita ('gara' + $_ + '.txt')) }) -join ''
    $o = Invoke-Sql "SELECT CONCAT_WS('|', (SELECT COUNT(*) FROM marche WHERE Descrizione LIKE 'KSAT Gara%'), (SELECT COUNT(*) FROM schedamodelli WHERE Descrizione LIKE 'KSAT Gara%'), (SELECT COUNT(*) FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT Insieme%' AND ModelliId IS NOT NULL)) AS ksval;"
    $x = (Get-Value $o 'ksval') + ' ' + $e
    Check ($x -eq '5|5|15 ') 'M04 tre postazioni insieme con le stesse cinque marche nuove: cinque marche, nessun doppione' $x
    # un altra postazione ha letto le marche e sta per aggiungere la stessa: senza il blocco le due si fermano a vicenda (errore 1213)
    $pa = Start-Insieme "START TRANSACTION;`nSELECT id INTO @x FROM schedatipobene ORDER BY id LIMIT 1 FOR UPDATE;`nSELECT COUNT(*) INTO @y FROM marche FOR SHARE;`nDO SLEEP(5);`nINSERT INTO marche (Descrizione, Abilitato, Ordinamento) VALUES ('KSAT Attesa', 0, 0);`nCOMMIT;`n" 'attesa.txt'
    Start-Sleep -Milliseconds 2000
    $o = Invoke-Sql ((Salva '0' '0' 'Attesa' '[]' '50' "'Rotto'" "'081 1'" 'NULL' 'NULL' "'KSAT Attesa'").Replace('SELECT MIN(id)', 'SELECT MAX(id)') + "SELECT CONCAT_WS('|', (SELECT COUNT(*) FROM marche WHERE Descrizione = 'KSAT Attesa'), (SELECT COUNT(*) FROM schedeinterventoin s JOIN marche m ON m.id = s.Marca WHERE s.id = @a AND m.Descrizione = 'KSAT Attesa')) AS ksval;") -Write -Force
    [void]$pa.WaitForExit(60000)
    $n = Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM marche WHERE Descrizione = 'KSAT Attesa';") 'ksval'
    $x = (Get-Value $o 'ksval') + ' ' + $n + ' ' + (Get-Errors $o)
    $u = Read-Uscita 'attesa.txt'
    Check ($x -eq '1|1 1 ' -and -not ($o + $u).Contains('ERROR')) 'M05 la stessa marca in arrivo da un altra postazione: si aspetta e non si raddoppia' ($x + $o + $u)
    $o = Invoke-Sql (((Salva '0' '0' 'Lunghi' '[]').Replace("'Rotto', NULL, NULL, NULL,", "'Rotto', REPEAT('d', 1000), REPEAT('l', 1000), REPEAT('r', 1000),")) + "SELECT CONCAT_WS('|', CHAR_LENGTH(StatoUsura), CHAR_LENGTH(Accessori), CHAR_LENGTH(Richieste)) AS ksval FROM schedeinterventoin WHERE id = @a;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '1000|1000|1000 ') 'M06 danni, cose lasciate e chiede anche da 1000 lettere' ($x + $o)
    # Interventi dal cliente: luogo, appuntamento, tariffa copiata sulla scheda
    $tar = '"TariffaNome":"KSAT A chiamata","PrezzoChiamata":50,"MinutiCompresi":60,"PrezzoScatto":25,"MinutiScatto":30,"KmCompresi":5'
    $es = "'{""Esterno"":1,""Indirizzo"":"" Via di Prova 10 "",""Referente"":""Sig. Prova"",""Appuntamento"":""2026-12-30 11:20:00"",""Contratto"":0,$tar}'"
    $de = "(SELECT CONCAT_WS('|', Esterno, COALESCE(Indirizzo, 'NULL'), COALESCE(Referente, 'NULL'), COALESCE(Appuntamento, 'NULL'), Contratto, COALESCE(TariffaNome, 'NULL'), COALESCE(PrezzoChiamata, 'NULL'), COALESCE(MinutiScatto, 'NULL'), COALESCE(PrezzoKm, 'NULL')) FROM schedeinterventoin WHERE id = @a)"
    function Esterna([string]$id, [string]$v, [string]$nome, [string]$e, [string]$acc) { return (Salva $id $v $nome '[]' '0' "'Rete ferma'" "'081 1'" 'NULL' 'NULL' 'NULL' 'NULL' 'NULL' $e $acc) }
    $o = Invoke-Sql ((Esterna '0' '0' 'Est1' $es '5') + "SELECT $de AS ksval;`n" + (Esterna '@a' '0' 'Est1' 'NULL' '1') + ($chi -f 'Est1') + "SELECT $de AS ksval2;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Value $o 'ksval2') + ' ' + (Get-Errors $o)
    Check ($x -eq '1|Via di Prova 10|Sig. Prova|2026-12-30 11:20:00|0|KSAT A chiamata|50.00|30|NULL 0|NULL|NULL|NULL|0|NULL|NULL|NULL|NULL ') 'E01 dal cliente: luogo, giorno e tariffa sulla scheda; rimessa in laboratorio non resta niente' ($x + $o)
    $n0 = Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM schedeinterventoin;") 'ksval'
    $o = Invoke-Sql ((Esterna '0' '0' 'Est2' $es.Replace(' Via di Prova 10 ', ' ') '5') + (Esterna '0' '0' 'Est2' 'NULL' '5') + (Esterna '0' '0' 'Est2' $es.Replace('"MinutiScatto":30', '"MinutiScatto":0') '5') + (Esterna '0' '0' 'Est2' $es.Replace('"PrezzoChiamata":50,', '') '5') + (Esterna '0' '0' 'Est2' "'{no'" '1') + (Esterna '0' '0' 'Est2' $es '6') + "SELECT COUNT(*) AS ksval FROM schedeinterventoin;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq ($n0 + ' MANCA_IL_LUOGO,ACCORDO_NON_VALIDO,TARIFFA_NON_VALIDA,TARIFFA_NON_VALIDA,ELENCHI_NON_VALIDI,ACCORDO_NON_VALIDO')) 'E02 senza luogo, a tariffa in laboratorio, tariffa sbagliata: niente scritto' ($x + $o)
    [void](Invoke-Sql ((Esterna '0' '0' 'Est3' $es '5') + "UPDATE schedeinterventoin SET Esterno = 2 WHERE id = @a;") -Write -Force)
    $o = Invoke-Sql (($chi -f 'Est3') + (Esterna '@a' '0' 'Est3' 'NULL' '5') + ($chi -f 'Est3') + "SELECT $de AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '2|Via di Prova 10|Sig. Prova|2026-12-30 11:20:00|0|KSAT A chiamata|50.00|30|NULL ') 'E03 portata in laboratorio: la correzione non cancella luogo e tariffa' ($x + $o)
    $o = Invoke-Sql "INSERT INTO schedatariffe (AziendeId, Nome) VALUES (1, 'KSAT T');`nINSERT INTO schedatariffe (AziendeId, Nome) VALUES (1, 'ksat t');`nSELECT CONCAT_WS('|', COUNT(*), MAX(MinutiScatto), COALESCE(MAX(PrezzoKm), 'NULL'), MAX(Attiva)) AS ksval FROM schedatariffe;" -Write -Force
    Check ((Get-Value $o 'ksval') -eq '1|30|NULL|1' -and $o.Contains('ERROR 1062')) 'E04 tariffario: un nome una volta sola per azienda' $o
    # Osservazione della PR 1155, stesso difetto nell accettazione: risposta persa, poi si corregge un dato e si salva ancora
    $rq5 = "'55555555-5555-5555-5555-555555555555'"
    $o = Invoke-Sql ((Salva '0' '0' 'Ripeti' '[]').Replace('UUID()', $rq5) + "SET @p = @a;`n" + (Salva '0' '0' 'Ripeti' '[]').Replace('UUID()', $rq5) + "SET @s = @a;`n" + (Salva '0' '0' 'Ripeti' '[]' '50' "'Rotto'" "'081 9'").Replace('UUID()', $rq5) + (Salva '0' '0' 'Ripeti' '[]' '70').Replace('UUID()', $rq5) + "SELECT CONCAT_WS('|', @p = @s, (SELECT COUNT(*) FROM schedeinterventoin WHERE Nominativo = 'KSAT Ripeti'), (SELECT TelefonoNorm FROM schedeinterventoin WHERE id = @p)) AS ksval;") -Write -Force
    $x = (Get-Value $o 'ksval') + ' ' + (Get-Errors $o)
    Check ($x -eq '1|1|0810000002 RICHIESTA_GIA_USATA,RICHIESTA_GIA_USATA') 'E05 salvataggio ripetuto: identico rende la stessa scheda, con un dato diverso lo dice invece di perderlo' ($x + $o)
    $s3 = Get-State
    $o = (Invoke-Sql $rbk -Write -Force) + (Invoke-Sql (Lab-Script 'rollback') -Write -Force)
    Check ($o.Contains($stopPre) -and $o.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and $s3 -eq (Get-State)) 'B01 rollback con dati nuovi o senza conferma: nessuna scrittura' $o
} catch {
    Write-Host ('  FAIL prova interrotta: ' + $_.Exception.Message); $labFails.Add('prova interrotta')
} finally {
    if ($fatto1) { Remove-TestData $auto -Nuove -Tariffe:$fatto2 }
    if ($fatto2) { $o = Invoke-Sql $rbk -Write; Check ($o.Contains('ASSISTENZA_LAVORA_ROLLBACK_OK') -and $s1 -eq (Get-State)) 'B02 rollback OK' $o }
    if ($fatto1) { $o = Invoke-Sql ("SET @KeepStoreConfirmAssistenzaRollback = 1;`n" + (Lab-Script 'rollback' $doc1 $tag1)) -Write; Check ($o.Contains('ASSISTENZA_DB_ROLLBACK_OK')) 'B03 rollback della fase 1' $o; Remove-TestData $auto }
    $end = Get-State
    Check ($state0 -eq $end) 'Z01 LAB identico a prima'
    if ($state0 -ne $end) { Write-Host ('       prima: ' + $state0); Write-Host ('       dopo:  ' + $end) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    $lucchetto.Dispose()
}
if ($labFails.Count -gt 0) { Write-Host ('ASSISTENZA_LAVORA_DB FAIL: ' + $labFails.Count); exit 1 }
Write-Host 'ASSISTENZA_LAVORA_DB PASS'
exit 0
