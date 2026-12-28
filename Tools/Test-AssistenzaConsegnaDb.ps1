[CmdletBinding()]
param([switch]$SkipLab, [string]$DocPath, [string]$Root)

# GESTIONALE-ASSISTENZA-4. Script della consegna firmata, del gettone e della pagina web: sedici colonne, due indici, sette routine nuove.
# (A) regole statiche su docs/ASSISTENZA_CONSEGNA_DB_SCRIPTS.md. (B) LAB MySQL 8.4: mette gli script 1A e 3, poi questi, prova la consegna e toglie tutto.
# Schede di prova col nome "KSAT ...". -DocPath serve alle mutazioni. Solo ASCII. Mai segreti ne nomi di clienti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = if ($Root) { $Root } else { Split-Path -Parent $PSScriptRoot }
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\ASSISTENZA_CONSEGNA_DB_SCRIPTS.md' }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$doc1 = [IO.File]::ReadAllText((Join-Path $root 'docs\ASSISTENZA_DB_SCRIPTS.md'), $utf8)
$doc3 = [IO.File]::ReadAllText((Join-Path $root 'docs\ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md'), $utf8)
$tag = '20261228_ASSISTENZA_DB_4_'
$tag3 = '20261227_ASSISTENZA_DB_3_'
$tag1 = '20261226_ASSISTENZA_DB_1A_'
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
function Get-Script([string]$d, [string]$t, [string]$k) {
    $m = [regex]::Match($d, '(?s)## ' + $t + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}
$fails = New-Object Collections.Generic.List[string]
foreach ($k in @('preflight', 'forward', 'routine', 'verify', 'dati', 'rollback')) {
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
if ($SkipLab) { Write-Host 'ASSISTENZA_CONSEGNA_DB PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$lucchetto = $null
for ($i = 0; $i -lt 180 -and $null -eq $lucchetto; $i++) {
    try { $lucchetto = [IO.File]::Open('C:\Temp\KeepStoreLabSiteTests.lock', [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) } catch { Start-Sleep -Seconds 10 }
}
if ($null -eq $lucchetto) { Write-Host 'ASSISTENZA_CONSEGNA_DB STOP: LAB occupato da un altra prova'; exit 1 }
$tmp = Join-Path $env:TEMP ('ks-assistenza-consegna-' + [Guid]::NewGuid().ToString('N'))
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
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'ASSISTENZA_CONSEGNA_DB STOP: LAB non riconosciuto o non 8.4'; $lucchetto.Dispose(); exit 1 }
$tabelle = "'profilioperatore', 'schedeinterventoin', 'schedelavorazione', 'schedainterventoin_varianti', 'schedadocumenti', 'schedeinterventoout', 'tokencollaboratori', 'schedatipobenevariante', 'schedatipobene', 'marche', 'documenti', 'documentirighe', 'documentipie', 'documentidestinazioni', 'movimentimagazzino', 'logmovimentiarticoli', 'articoli_giacenze', 'tipodocumenti', 'contatori'"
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
CHECKSUM TABLE profilioperatore, schedeinterventoin, schedelavorazione, schedainterventoin_varianti, schedadocumenti, schedeinterventoout, tokencollaboratori, schedatipobenevariante, schedatipobene, marche, documenti, documentirighe, documentipie, documentidestinazioni, movimentimagazzino, logmovimentiarticoli, articoli_giacenze, tipodocumenti, contatori;
"@
function Get-State {
    $o = Invoke-Sql $stateSql
    return ((Get-Value $o 'ksval') + '|' + (@([regex]::Matches($o, '(?m)^\S+\.(\w+)\t(\d+)\s*$') | ForEach-Object { $_.Groups[1].Value + ':' + $_.Groups[2].Value }) -join ','))
}
$mie = "(SELECT id FROM (SELECT id FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %') ks)"
function Remove-TestData([string]$autoInc, [switch]$Nuove) {
    $sql = "DELETE FROM profilioperatore WHERE utentiid BETWEEN 999000001 AND 999000009;`nDELETE FROM schedeinterventoout WHERE SchedaId IN $mie;`nDELETE FROM tokencollaboratori WHERE schedeinterventoid IN $mie;`n"
    if ($Nuove) { $sql += "DELETE FROM schedeinterventopezzi;`nDELETE FROM schedaimpostazioni;`n" }
    $sql += "DELETE FROM schedelavorazione WHERE SchedaId IN $mie;`nDELETE FROM schedadocumenti WHERE SchedaId IN $mie;`n"
    $sql += "DELETE FROM schedainterventoin_varianti WHERE schedeinterventoinid IN $mie;`n"
    if ($Nuove) { $sql += "DELETE FROM schedatipobenevoci;`nDELETE FROM schedalistino;`nDELETE FROM schedamodelli;`n" }
    $sql += "DELETE FROM schedatipobenevariante WHERE Variante LIKE 'KSAT %';`n"
    $sql += "DELETE FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %';`nDELETE FROM marche WHERE Descrizione LIKE 'KSAT %';`n"
    if ($doc0) { foreach ($p in ($doc0 -split ',')) { $kv = $p -split '='; if ($kv[1] -match '^\d+$') { $sql += 'DELETE FROM ' + $kv[0] + ' WHERE id > ' + $kv[1] + ";`n" } }; $sql += "UPDATE articoli_giacenze SET Giacenza = $gia0 WHERE id = $rigaGia;`n" }
    foreach ($p in ($autoInc -split ',')) { $kv = $p -split '='; if ($kv.Count -eq 2 -and $kv[1] -match '^\d+$' -and $kv[0] -match '^(profilioperatore|schedeinterventoout|tokencollaboratori|schedeinterventoin|schedelavorazione|schedadocumenti|schedainterventoin_varianti|schedatipobenevariante|marche|documenti|documentirighe|documentipie|documentidestinazioni|movimentimagazzino|logmovimentiarticoli|articoli_giacenze|tipodocumenti|contatori)$') { $sql += 'ALTER TABLE ' + $kv[0] + ' AUTO_INCREMENT = ' + $kv[1] + ";`n" } }
    [void](Invoke-Sql ($sql + "SELECT 'ok' AS ksval;") -Write -Force)
}
function Lavora([string]$azione, [string]$vers, [string]$resto, [string]$az = '1', [string]$id = '@a', [string]$coda = 'NULL, NULL, NULL') { return "CALL AssistenzaLavora($id, $vers, $az, 7, '$azione', $resto, $coda, @n);`n" }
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
$conf = "SET @KeepStoreConfirmAssistenzaConsegnaRollback = 1;`n"; $rbk = $conf + (Lab-Script 'rollback')
$stopPre = 'KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'
$state0 = Get-State; $auto = ($state0 -split '\|')[0]
$fatto1 = $false; $fatto2 = $false
# Ricambi: un articolo con la giacenza e uno senza, senza varianti; il massimo id di ogni tabella dei documenti serve a togliere solo le righe di prova
$artCon = "(SELECT MIN(a.id) FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id AND g.MagazziniId = 1 AND g.TCid = -1 WHERE NOT EXISTS (SELECT 1 FROM articoli_tagliecolori c WHERE c.ArticoliId = a.id) AND NOT EXISTS (SELECT 1 FROM articoli_giacenze v WHERE v.ArticoliId = a.id AND v.TCid > 0))"
$artSenza = "(SELECT MIN(a.id) FROM articoli a WHERE NOT EXISTS (SELECT 1 FROM articoli_tagliecolori c WHERE c.ArticoliId = a.id) AND NOT EXISTS (SELECT 1 FROM articoli_giacenze v WHERE v.ArticoliId = a.id))"
$o = Invoke-Sql ("SELECT CONCAT_WS('#', (SELECT CONCAT(id, '=', Giacenza) FROM articoli_giacenze WHERE MagazziniId = 1 AND TCid = -1 AND ArticoliId = $artCon), CONCAT_WS(',', " + ((@('documenti', 'documentirighe', 'documentipie', 'documentidestinazioni', 'movimentimagazzino', 'logmovimentiarticoli', 'articoli_giacenze', 'tipodocumenti', 'contatori') | ForEach-Object { "CONCAT('$_=', (SELECT COALESCE(MAX(id), 0) FROM $_))" }) -join ', ') + ")) AS ksval;")
$pz = (Get-Value $o 'ksval') -split '#'; $rigaGia = ($pz[0] -split '=')[0]; $gia0 = ($pz[0] -split '=')[1]; $doc0 = $pz[1]
if ($rigaGia -notmatch '^\d+$' -or $gia0 -notmatch '^-?[\d.]+$' -or $doc0 -notmatch 'contatori=\d+$') { Write-Host 'ASSISTENZA_CONSEGNA_DB STOP: articolo di prova non trovato'; $lucchetto.Dispose(); exit 1 }
$f3 = (Lab-Script 'forward' $doc3 $tag3) + "`n" + (Lab-Script 'routine' $doc3 $tag3)
$conf3 = "SET @KeepStoreConfirmAssistenzaLavoraRollback = 1;`n"
$fatto3 = $false; $s2 = ''
$rq = "'11111111-1111-1111-1111-11111111111{0}'"
# Consegna: versione, richiesta, esito, sconto, totale visto, pagata, resto dei valori
function Consegna([string]$vers, [string]$n, [string]$es, [string]$sc, [string]$tot, [string]$pag, [string]$persona = 'NULL', [string]$manca = 'NULL', [string]$testo = "'Ritiro l oggetto'", [string]$modo = "1, 'png'", [string]$az = '1', [string]$id = '@a') { return "CALL AssistenzaConsegna($id, $vers, $az, 7, " + ($rq -f $n) + ", $es, $sc, $tot, $pag, 15, $persona, NULL, $manca, $testo, $modo, @n);`n" }
function Gettone([string]$azione, [string]$id, [string]$tec, [string]$val, [string]$op = '999000001', [string]$az = '1') { return "CALL AssistenzaGettone('$azione', @a, $id, $az, $op, $tec, $val, @n);`n" }
function Conta() { return "(SELECT CONCAT_WS('|', (SELECT COUNT(*) FROM schedeinterventoout WHERE SchedaId = @a), (SELECT COUNT(*) FROM schedelavorazione WHERE SchedaId = @a AND StatoInterventoId = -2), (SELECT Versione FROM schedeinterventoin WHERE id = @a)))" }
$usc = "(SELECT CONCAT_WS('|', CAST(TotRicambi AS DECIMAL(12,2)), Sconto, CAST(Arrotonda AS DECIMAL(12,2)), CAST(PrezzoTotale AS DECIMAL(12,2)), Esito, GiorniGaranzia, Saldata IS NOT NULL, ModoFirma, LENGTH(FirmaRitiro)) FROM schedeinterventoout WHERE SchedaId = @a)"
$riga = "INSERT INTO schedadocumenti (SchedaId, ArticoliId, Descrizione, Qnt, Importo, Tipo, CostoInterno, DaPrezzare) VALUES (@a, -1, 'KSAT', {0}, {1}, {2}, {3}, {4});`n"
$gt = "(SELECT GROUP_CONCAT(CONCAT_WS('|', utentiid, compenso, pagato, Modo) ORDER BY utentiid SEPARATOR ',') FROM tokencollaboratori WHERE schedeinterventoid = @a)"
$voce = "INSERT INTO profilioperatore (utentiid, nomemaschera, nomecontrollo, stato) VALUES ({0}, '{1}', '{2}', {3});`n"
$pulisci = "DELETE FROM profilioperatore WHERE utentiid BETWEEN 999000001 AND 999000009;`n"
$liv = $pulisci + ($voce -f '999000001', 'frmImpostazioniAssistenza', 'Amministra', '1')
function Vai([string]$sql, [string]$leggi) { $o = Invoke-Sql ($sql + "SELECT CONCAT_WS('#', $leggi) AS ksval;") -Write -Force; $script:o = $o; return (Get-Value $o 'ksval') + ' ' + (Get-Errors $o) }
try {
    $fatto1 = $true
    $o = Invoke-Sql $f1 -Write; $s1 = Get-State
    $o = Invoke-Sql $fwd -Write -Force
    Check ($o.Contains($stopPre) -and $s1 -eq (Get-State)) 'S01 senza lo script della lavorazione, in --force: nessuna scrittura' $o
    $fatto2 = $true
    $dati = Lab-Script 'dati'
    $o = Invoke-Sql $dati -Write -Force
    Check ($o.Contains('KEEPSTORE_STOP_MANCA_ALLINEAMENTO') -and $o.Contains('STOP: mandare questa riga') -and $s1 -eq (Get-State)) 'D11 dati: prima dell allineamento si ferma e non scrive' $o
    # Dagli script del 28/12/2026 (gia sui negozi) a questi: stesse routine di un database nuovo, livelli diventati permessi
    $sha = '516c83adbaf18d1c589101ba881a59b181049d40'
    $v3 = (& git -C $root show ($sha + ':docs/ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md')) -join "`r`n"; $v4 = (& git -C $root show ($sha + ':docs/ASSISTENZA_CONSEGNA_DB_SCRIPTS.md')) -join "`r`n"
    $o = Invoke-Sql ((Lab-Script 'forward' $v3 $tag3) + "`n" + (Lab-Script 'routine' $v3 $tag3)) -Write; $fatto2 = $true
    $o += Invoke-Sql ((Lab-Script 'forward' $v4) + "`n" + (Lab-Script 'routine' $v4)) -Write; $fatto3 = $true
    $o += Invoke-Sql (Lab-Script 'verify' $v4)
    # Un database appena allineato: colonne nuove ma vuote nelle riparazioni vecchie
    $vecchia = "INSERT INTO schedeinterventoin (AziendeId, DataIngresso, NumIntervento, Nominativo, Cellulare, Telefono) VALUES (1, '2026-12-01', {0}, 'KSAT {1}', '+39 333.111-22', '081/555 01');`n"
    $vuota = "UPDATE schedeinterventoin SET AnnoIntervento = NULL, CellulareNorm = NULL, TelefonoNorm = NULL;`n"
    $leggiD = "SELECT CONCAT_WS('#', (SELECT COALESCE(MAX(NumIntervento), 0) + 1 FROM schedeinterventoin WHERE AziendeId = 1 AND AnnoIntervento = 2026), (SELECT COUNT(*) FROM schedeinterventoin WHERE AnnoIntervento IS NULL), (SELECT GROUP_CONCAT(CONCAT_WS('/', COALESCE(AnnoIntervento, 'NULL'), CellulareNorm, TelefonoNorm) ORDER BY id) FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT D%')) AS ksval;"
    [void](Invoke-Sql ($vuota + ($vecchia -f '900001', 'D1')) -Write)
    $sD = Get-State; $o2 = Invoke-Sql (Get-Script $doc $tag 'dati') -Write -Force
    Check ($o2.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI') -and $sD -eq (Get-State)) 'D12 dati: database o account sbagliato, nessuna scrittura' $o2
    $p0 = Get-Value (Invoke-Sql $leggiD) 'ksval'; $o2 = Invoke-Sql $dati -Write; $p1 = Get-Value (Invoke-Sql $leggiD) 'ksval'; $sD = Get-State; $o3 = Invoke-Sql $dati -Write
    Check ($o2.Contains('ASSISTENZA_DATI_OK') -and $o3.Contains('ASSISTENZA_DATI_OK') -and $sD -eq (Get-State) -and $p0 -match '^1#' -and $p1 -eq '900002#0#2026/3933311122/08155501') 'D13 dati: senza, il numero ripartirebbe da 1; con, prosegue e i telefoni si ritrovano; ripetibile' ($p0 + ' poi ' + $p1 + $o2)
    [void](Invoke-Sql ($vuota + ($vecchia -f '900001', 'D2')) -Write)
    $o2 = Invoke-Sql $dati -Write; $p1 = Get-Value (Invoke-Sql $leggiD) 'ksval'
    Check ($o2.Contains('STOP: mandare questa riga') -and $p1 -match '^1#\d+#NULL/3933311122/08155501,NULL/3933311122/08155501$') 'D14 dati: numeri doppi nello stesso anno, STOP e anno non scritto; i telefoni si' ($p1 + $o2)
    [void](Invoke-Sql ("DELETE FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT D%';`nUPDATE schedeinterventoin SET AnnoIntervento = YEAR(DataIngresso);") -Write)
    $u3 = "(SELECT u.id FROM utenti u WHERE NOT EXISTS (SELECT 1 FROM profilioperatore p WHERE p.utentiid = u.id) ORDER BY u.id LIMIT 1 OFFSET {0})"
    [void](Invoke-Sql ("INSERT INTO schedaimpostazioni (AziendeId, NomeComputer, Chiave, Valore) VALUES (1, '', CONCAT('Livello', " + ($u3 -f 0) + "), '1'), (1, '', CONCAT('Livello', " + ($u3 -f 1) + "), '3'), (1, '', CONCAT('Livello', " + ($u3 -f 2) + "), '2'), (1, '', CONCAT('Livello', " + ($u3 -f 3) + "), '3'), (2, '', CONCAT('Livello', " + ($u3 -f 3) + "), '1');`n" + (Nuova 'V1' '1')) -Write)
    $massimo = [regex]::Match($auto, 'profilioperatore=(\d+)').Groups[1].Value
    $p = (Invoke-Sql $f3 -Write) + (Invoke-Sql ($fwd + "`n" + $rtn) -Write) + (Invoke-Sql ($fwd + "`n" + $rtn) -Write) + (Invoke-Sql (Lab-Script 'verify')) + (Invoke-Sql (Lab-Script 'verify' $doc3 $tag3))
    $x = Get-Value (Invoke-Sql "SELECT COALESCE(GROUP_CONCAT(CONCAT_WS('/', nomemaschera, nomecontrollo, stato) ORDER BY utentiid, nomemaschera SEPARATOR ','), '-') AS ksval FROM profilioperatore WHERE id >= $massimo;") 'ksval'
    $dopoAgg = (Get-State) -split '\|'
    Check ($o.Contains('ASSISTENZA_CONSEGNA_VERIFY_OK') -and $p.Contains('ASSISTENZA_CONSEGNA_VERIFY_OK') -and $p.Contains('ASSISTENZA_LAVORA_VERIFY_OK')) 'U01 dagli script gia sui negozi a questi, due volte: verify OK' ($o + $p)
    Check ($x -eq 'frmListaInterventi/Prezzi/-1,frmImpostazioniAssistenza/Amministra/1,frmListaInterventi/Prezzi/-1') 'U02 i livelli diventano permessi, una volta sola; tecnico in un azienda = niente prezzi e niente impostazioni' $x
    $voci = "SELECT COALESCE(GROUP_CONCAT(CONCAT_WS('/', nomemaschera, nomecontrollo, stato) ORDER BY utentiid, nomemaschera SEPARATOR ','), '-') AS ksval FROM profilioperatore WHERE id >= $massimo;"
    [void](Invoke-Sql "DELETE FROM profilioperatore WHERE id >= $massimo;" -Write); $o2 = (Invoke-Sql $dati -Write) + (Invoke-Sql $dati -Write); $x2 = Get-Value (Invoke-Sql $voci) 'ksval'
    Check ($o2.Contains('ASSISTENZA_DATI_OK') -and $x2 -eq $x) 'D15 dati: anche negli altri database i livelli diventano gli stessi permessi, una volta sola' ($x2 + $o2)
    [void](Invoke-Sql "DELETE FROM profilioperatore WHERE id >= $massimo;" -Write); Remove-TestData $auto -Nuove
    $o = Invoke-Sql $rbk -Write; $fatto3 = $false; $o += Invoke-Sql ($conf3 + (Lab-Script 'rollback' $doc3 $tag3)) -Write; $fatto2 = $false
    Check ($o.Contains('ASSISTENZA_CONSEGNA_ROLLBACK_OK') -and $o.Contains('ASSISTENZA_LAVORA_ROLLBACK_OK') -and $s1 -eq (Get-State)) 'U03 e si torna indietro' $o
    $fatto2 = $true
    $o = Invoke-Sql $f3 -Write; $s2 = Get-State
    Check ($o.Contains('ASSISTENZA_LAVORA_ROUTINE_OK')) 'S02 script delle fasi prima' $o
    $o = (Invoke-Sql (Get-Script $doc $tag 'forward') -Write -Force) + (Invoke-Sql (Get-Script $doc $tag 'routine') -Write -Force) + (Invoke-Sql $rtn -Write -Force)
    Check (([regex]::Matches($o, 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI').Count -ge 2) -and $o.Contains($stopPre) -and $s2 -eq (Get-State)) 'S03 database sbagliato o routine prima del forward: nessuna scrittura' $o
    $fatto3 = $true
    $p = Invoke-Sql (Lab-Script 'preflight'); $o = Invoke-Sql ($fwd + "`n" + $rtn) -Write; $s3 = Get-State
    $o2 = Invoke-Sql ($fwd + "`n" + $rtn) -Write; $v = Invoke-Sql (Lab-Script 'verify')
    Check ($p.Contains('ASSISTENZA_CONSEGNA_PREFLIGHT_OK') -and $o.Contains('ASSISTENZA_CONSEGNA_ROUTINE_OK') -and $o2.Contains('ASSISTENZA_CONSEGNA_ROUTINE_OK') -and $v.Contains('ASSISTENZA_CONSEGNA_VERIFY_OK') -and $s3 -eq (Get-State)) 'S04 preflight, forward, routine, verify; ripetibile' ($p + $o + $v)
    $o = (Invoke-Sql (Lab-Script 'preflight' $doc3 $tag3)) + (Invoke-Sql (Lab-Script 'forward' $doc3 $tag3) -Write -Force) + (Invoke-Sql (Lab-Script 'routine' $doc3 $tag3) -Write -Force)
    Check ([regex]::Matches($o, 'KEEPSTORE_STOP_CONSEGNA_GIA_ESEGUITA').Count -ge 3 -and $s3 -eq (Get-State)) 'S05 lo script della lavorazione dopo quello della consegna, anche in --force: si ferma e non scrive' $o
    $nuovo = $s3 -split '\|'
    Check ($nuovo[4] -eq $dopoAgg[4] -and $nuovo[5] -eq $dopoAgg[5]) 'U04 routine e parametri uguali per chi parte da zero e per chi aggiorna'

    $x = Vai ((Nuova 'C1' '1') + ($riga -f '2', '20.67', '2', '6', '0') + "UPDATE schedelavorazione SET Costo = 30 WHERE SchedaId = @a;`n" + (Consegna '0' '1' '1' '0.67' '20' '0') + (Consegna '0' '1' '1' '0.67' '50' '0')) "$usc, $(Conta)"
    Check ($x -eq '50.67|0.000|0.67|50.00|1|15|0|1|3#1|1|1 TOTALE_CAMBIATO') 'C01 totale: righe piu passi di prima meno sconto; un totale diverso da quello firmato si rifiuta' ($x + $script:o)
    $x = Vai (($chi -f 'C1') + (Consegna '0' '1' '1' '0.67' '50' '0') + "SET @u = @n > 0;`n" + (Consegna '0' '1' '1' '0.67' '50' '0' "'Altra persona'") + (Consegna '1' '2' '1' '0.67' '50' '0')) "@u, $(Conta)"
    Check ($x -eq '1#1|1|1 RICHIESTA_GIA_USATA,GIA_CONSEGNATA') 'C02 risposta persa: ripetere non raddoppia; stessa richiesta con altri dati e seconda consegna rifiutate' ($x + $script:o)
    $x = Vai ((Nuova 'C2' '2') + "UPDATE schedeinterventoin SET Acconto = 20 WHERE id = @a;`n" + (Consegna '5' '3' '1' '0' '50' '0') + (Consegna '0' '3' '1' '0' '50' '0' 'NULL' 'NULL' 'NULL') + (Consegna '0' '3' '1' '0' '50' '0' 'NULL' 'NULL' "'x'" '1, NULL') + (Consegna '0' '3' '1' '60' '0' '0') + (Consegna '0' '3' '1' '0' '50' '0' 'NULL' 'NULL' "'x'" '1, 1' '-9')) (Conta)
    Check ($x -eq '0|0|0 SCHEDA_CAMBIATA,MANCA_LA_FIRMA,MANCA_LA_FIRMA,TOTALE_CAMBIATO,INESISTENTE') 'C03 scheda cambiata dopo la firma, firma o testo mancanti, sconto troppo alto, altra azienda: niente scritto' ($x + $script:o)
    # Osservazioni della PR 1155
    $x = Vai (($chi -f 'C1') + (Consegna '0' '1' '1' '0.67' '50' '1') + (Consegna '0' '1' '1' '0.67' '50' '0' 'NULL' 'NULL' "'Ritiro l oggetto'" "2, 'png'") + (Consegna '0' '1' '1' '0.67' '50' '0' 'NULL' 'NULL' "'Ritiro l oggetto'" "1, 'altra'") + (Consegna '0' '1' '1' '0.67' '50' '0' 'NULL' "'[{""Id"":1,""Nota"":""x""}]'") + (Consegna '0' '1' '1' '0.67' '50' '0').Replace(', 15, ', ', 30, ') + "SET @u = @n;`n" + (Consegna '0' '1' '1' '0.67' '50' '0')) "COALESCE(@u, 0), @n > 0, $(Conta)"
    Check ($x -eq '0#1#1|1|1 RICHIESTA_GIA_USATA,RICHIESTA_GIA_USATA,RICHIESTA_GIA_USATA,RICHIESTA_GIA_USATA,RICHIESTA_GIA_USATA') 'C07 stessa richiesta con pagata, firma, pezzi o garanzia diversi: rifiutata; identica: accettata' ($x + $script:o)
    $x = Vai (($chi -f 'C1') + "SET @b = -1; SET @c = -1; SET @d = -1;`nCALL AssistenzaConti(@a, 2, 1, @b, @c, @d);`n") "@b, @c, @d"
    Check ($x -eq '-1#-1#-1 INESISTENTE') 'C08 i conti di una scheda di un altra azienda non si leggono' ($x + $script:o)
    $x = Vai (($chi -f 'C2') + (Consegna '0' '3' '1' '30' '20' '0' "'Delegato'" 'NULL' "'x'" '2, NULL')) "$usc, (SELECT CONCAT(Persona, PersonaDifferente) FROM schedeinterventoout WHERE SchedaId = @a)"
    Check ($x -eq '50.00|0.000|30.00|20.00|1|15|1|2#Delegato1 ') 'C04 nessuna riga: vale il prezzo pattuito; acconto che copre tutto = saldata; firma su carta e delega' ($x + $script:o)
    $x = Vai ((Nuova 'C3' '1') + ($riga -f '1', '0', '1', 'NULL', '1') + (Consegna '0' '4' '1' '0' '0' '0') + "INSERT INTO schedeinterventopezzi (SchedaId, Progressivo, Descrizione) VALUES (@a, 1, 'Notebook'), (@a, 2, 'Alimentatore');`nSELECT MAX(id) INTO @p FROM schedeinterventopezzi;`n" + (Consegna '0' '4' '2' '0' '0' '0' 'NULL' "CONCAT('[{""Id"":', @p, '}]')") + (Consegna '0' '4' '2' '0' '0' '0' 'NULL' "CONCAT('[{""Id"":', @p, ',""Nota"":""Resta da noi""}]')")) "$usc, (SELECT GROUP_CONCAT(CONCAT_WS('/', Reso, DataReso IS NOT NULL, NotaMancante) ORDER BY id) FROM schedeinterventopezzi WHERE SchedaId = @a)"
    Check ($x -eq '0.00|0.000|0.00|0.00|2|0|1|1|3#1/1,0/0/Resta da noi MANCA_UN_PREZZO,PEZZO_SENZA_MOTIVO') 'C05 riga senza prezzo ferma la riparata, non la non riparata; pezzo che resta solo col motivo; niente garanzia' ($x + $script:o)
    $sql = ($chi -f 'C4')
    [void](Invoke-Sql ((Nuova 'C4' '2') + "SELECT 1;") -Write)
    $pp = @(5, 6 | ForEach-Object { Start-Insieme ($sql + (Consegna '0' ([string]$_) '1' '0' '50' '0')) ('due' + $_ + '.txt') })
    $pp | ForEach-Object { [void]$_.WaitForExit(120000) }
    $e = (5, 6 | ForEach-Object { Get-Errors (Read-Uscita ('due' + $_ + '.txt')) }) -join ''
    $x = Vai $sql (Conta)
    Check ($x -eq '1|1|1 ' -and $e -match '^(GIA_CONSEGNATA|OCCUPATA_RIPROVARE)$') 'C06 due postazioni insieme: una sola consegna' ($x + $e)

    $x = Vai (($chi -f 'C1') + $liv + (Gettone 'METTI' '0' '11' '5' '999000002') + (Gettone 'METTI' '0' '11' '5' '7') + (Gettone 'METTI' '0' '11' '5') + (Gettone 'METTI' '0' '12' '2.90') + (Gettone 'METTI' '0' '12' '-1')) $gt
    Check ($x -eq '11|5.00|0|1,12|2.90|0|1 SOLO_AMMINISTRATORE,SOLO_AMMINISTRATORE,GETTONE_NON_VALIDO') 'G01 gettone solo dall amministratore, mai negativo' ($x + $script:o)
    $x = Vai (($chi -f 'C1') + "SELECT id INTO @g FROM tokencollaboratori WHERE schedeinterventoid = @a AND utentiid = 11;`n" + (Gettone 'PAGA' '@g' '0' 'NULL') + "UPDATE schedeinterventoout SET Saldata = NOW() WHERE SchedaId = @a;`n" + (Gettone 'PAGA' '@g' '0' 'NULL') + (Gettone 'METTI' '0' '11' '9') + (Gettone 'METTI' '0' '12' '3')) $gt
    Check ($x -eq '11|5.00|1|1,12|3.00|0|1 NON_ANCORA_PAGATA,GETTONE_GIA_PAGATO') 'G02 si paga solo a incasso fatto, un tecnico alla volta; pagato non si cambia' ($x + $script:o)
    $x = Vai (($chi -f 'C1') + (Gettone 'METTI' '0' '12' '0') + "INSERT INTO schedeinterventoin (AziendeId, DataIngresso, Nominativo, TipoBeneId) VALUES (1, CURDATE(), 'KSAT C5', 1);`nSET @b = @a, @a = LAST_INSERT_ID();`n" + (Gettone 'METTI' '0' '12' '3') + "SET @a = @b;`n") $gt
    Check ($x -eq '11|5.00|1|1 NON_CONSEGNATA') 'G03 riparazione non consegnata: rifiutato; zero toglie il gettone' ($x + $script:o)
    # Riparazioni nate dai resi: -3 e chiusura senza firma soltanto per loro
    $reso = "UPDATE schedeinterventoin SET Richiesta = 'RESO-GARANZIA-0000000000000000000013' WHERE id = @a;`n"
    $x = Vai ((Nuova 'E1' '4') + (Lavora 'STATO' '0' (Stato '-3')) + (Consegna '0' '1' '2' '50' '0' '1' 'NULL' 'NULL' "'x'" '3, NULL').Replace("'11111111-1111-1111-1111-111111111111'", "'CHIUSA-RESO-000000000000000000000014'")) (Conta)
    Check ($x -eq '0|0|0 AZIONE_NON_VALIDA,AZIONE_NON_VALIDA') 'E01 scheda normale: niente -3 e niente chiusura senza firma' ($x + $script:o)
    $x = Vai (($chi -f 'E1') + $reso + (Lavora 'STATO' '0' (Stato '-3')) + (Lavora 'RIGA' '1' (Riga '1' "'Lavoro'" '1' '0')) + "SELECT StatoInterventoId INTO @s1 FROM schedelavorazione WHERE SchedaId = @a ORDER BY id DESC LIMIT 1;`nCALL AssistenzaCodiceWeb(@a, 1, 0, @n);`n" + (Lavora 'STATO' '2' (Stato '1'))) "@s1, (SELECT StatoInterventoId FROM schedelavorazione WHERE SchedaId = @a ORDER BY id DESC LIMIT 1)"
    Check ($x -eq '-3#1 ') 'E02 tornata ai resi: una riga non la riapre, STATO 1 si' ($x + $script:o)
    $chiudi = { param($v, $es) (Consegna $v '2' $es '0' '0' '1' 'NULL' 'NULL' "'Chiusa dalla garanzia'" '3, NULL').Replace("'11111111-1111-1111-1111-111111111112'", "'CHIUSA-RESO-000000000000000000000013'") }
    $x = Vai (($chi -f 'E1') + (& $chiudi '3' '1') + (& $chiudi '3' '2') + (& $chiudi '3' '2')) "$(Conta), (SELECT CONCAT_WS('|', ModoFirma, Esito, FirmaRitiro IS NULL) FROM schedeinterventoout WHERE SchedaId = @a), COALESCE($gt, 'niente')"
    Check ($x -match '^1\|1\|4#3\|2\|1#niente AZIONE_NON_VALIDA$') 'E03 chiusa senza firma: solo non riparata, una volta sola, senza gettone' ($x + $script:o)
    # Gettone scritto dalla consegna: predefinito, senza tecnico, non riparata, listino
    $pre = "DELETE FROM schedaimpostazioni WHERE AziendeId = 1 AND NomeComputer = '' AND Chiave IN ('GettoneTecnico', 'WhatsappNegozio', 'EmailNegozio');`nINSERT INTO schedaimpostazioni (AziendeId, NomeComputer, Chiave, Valore) VALUES (1, '', 'GettoneTecnico', '7.50'), (1, '', 'WhatsappNegozio', '{0}'), (1, '', 'EmailNegozio', 'prova@example.com');`n"
    $tec = "UPDATE schedeinterventoin SET TecnicoId = {0} WHERE id = @a;`n"
    $x = Vai ((Nuova 'D1' '2') + ($pre -f '333 123 4567') + ($tec -f '11') + (Consegna '0' '7' '1' '0' '50' '0')) $gt
    $y = Vai (($chi -f 'D1') + (Gettone 'METTI' '0' '11' '0') + (Consegna '0' '7' '1' '0' '50' '0')) "COALESCE($gt, 'niente')"
    Check ($x -eq '11|7.50|0|2 ' -and $y -eq 'niente ') 'G04 consegna: gettone predefinito al tecnico della riparazione; tolto non ricompare' ($x + $y + $script:o)
    $x = Vai ((Nuova 'D2' '2') + ($tec -f '0') + (Consegna '0' '8' '1' '0' '50' '0')) "COALESCE($gt, 'niente'), $(Conta)"
    $y = Vai ((Nuova 'D3' '2') + ($tec -f '11') + (Consegna '0' '9' '2' '50' '0' '0')) "COALESCE($gt, 'niente'), $(Conta)"
    Check ($x -eq 'niente#1|1|1 ' -and $y -eq 'niente#1|1|1 ') 'G05 senza tecnico o non riparata: consegna si, gettone no' ($x + $y + $script:o)
    # Permessi presi dagli operatori del gestionale: ogni caso dubbio nega
    $amm = { param($righe) $y = Vai (($chi -f 'C1') + $pulisci + $righe + (Gettone 'METTI' '0' '13' '1' '999000003') + (Gettone 'METTI' '0' '13' '0' '999000001')) "1"; return ($y -replace '^1 ', '') }
    $si = $liv.Replace($pulisci, ''); $a3 = { param($s) $voce -f '999000003', 'frmImpostazioniAssistenza', 'Amministra', $s }; $p3 = { param($s) $voce -f '999000003', 'frmListaInterventi', 'Prezzi', $s }
    $casi = @(@('', 'no'), @((& $a3 '0'), 'no'), @((& $a3 '-1'), 'no'), @((& $a3 '2'), 'no'), @(((& $a3 '1') + (& $a3 '-1')), 'no'), @(((& $a3 '1') + (& $p3 '-1')), 'no'), @(((& $a3 '1') + (& $p3 '1') + (& $p3 '2')), 'no'), @((& $a3 '1'), 'si'), @(((& $a3 '1') + (& $a3 '1') + (& $p3 '1')), 'si'))
    $visti = @($casi | ForEach-Object { if ((& $amm ($si + $_[0])) -eq 'SOLO_AMMINISTRATORE') { 'no' } else { 'si' } })
    Check (($visti -join ',') -eq (@($casi | ForEach-Object { $_[1] }) -join ',')) 'P01 permesso assente, non impostato, negato, doppio discorde o prezzi negati: gettone no' ($visti -join ',')
    # Interventi dal cliente: tempo, chilometri, IVA sulla somma
    function Esterna([string]$nome, [string]$acc = '5', [string]$contr = '0', [string]$km = 'NULL') { return "INSERT INTO schedeinterventoin (AziendeId, DataIngresso, Nominativo, TipoBeneId, TipoAccordo, MaxSpesa, Esterno, Indirizzo, Contratto, PrezzoChiamata, MinutiCompresi, PrezzoScatto, MinutiScatto, KmCompresi, PrezzoKm) VALUES (1, CURDATE(), 'KSAT $nome', 1, $acc, 0, 1, 'Via', $contr, 50, 60, 25, 30, 5, $km);`nSET @a = LAST_INSERT_ID();`nINSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data) VALUES (@a, -1, NOW());`n" }
    function Visita([string]$azione, [string]$v, [string]$dalle, [string]$alle, [string]$km = '0', [string]$ch = '1', [string]$imp = 'NULL, NULL, NULL', [string]$az = '1') { return "CALL AssistenzaEsterno(@a, $v, $az, 7, '$azione', $dalle, $alle, $km, $ch, $imp, NULL, @n);`n" }
    function Ora([string]$h) { return "'2026-12-28 $h'" }
    $righe = "(SELECT GROUP_CONCAT(CONCAT_WS('|', Tipo, Importo, DaPrezzare, COALESCE(Minuti, 'NULL')) ORDER BY id SEPARATOR ',') FROM schedadocumenti WHERE SchedaId = @a)"
    $att = @(@('16:00:00', '1|61.000|0|60'), @('16:01:00', '1|61.000|0|61,1|30.500|0|NULL'), @('16:30:00', '1|61.000|0|90,1|30.500|0|NULL'), @('16:31:00', '1|61.000|0|91,1|61.000|0|NULL'))
    $k = 0; $brutti = ''
    foreach ($a in $att) { $k++; $x = Vai ((Esterna ('T' + $k)) + (Visita 'VISITA' '0' (Ora '15:00:00') (Ora $a[0]))) $righe; if ($x.Trim() -ne $a[1]) { $brutti += $x + ' / ' } }
    Check ($brutti -eq '') 'T01 60, 61, 90 e 91 minuti: ora compresa, ogni scatto iniziato si paga' ($brutti + $script:o)
    $x = Vai ((Esterna 'T5') + (Visita 'VISITA' '0' "'2026-12-28 23:30:00'" "'2026-12-29 00:15:00'" '5') + (Visita 'VISITA' '1' (Ora '09:00:00') (Ora '09:40:00') '12.5' '0') + (Visita 'VISITA' '1' (Ora '09:00:00') (Ora '09:40:00') '12.5' '0')) "$righe, (SELECT COUNT(*) FROM schedelavorazione WHERE SchedaId = @a AND PerWeb = 1)"
    Check ($x -eq '1|61.000|0|45,1|61.000|0|40,3|0.000|1|NULL#2 SCHEDA_CAMBIATA') 'T02 mezzanotte, seconda visita senza chiamata, km senza prezzo da prezzare; la stessa visita non si raddoppia' ($x + $script:o)
    $x = Vai ((Esterna 'T6' '5' '0' '0.37') + "UPDATE schedeinterventoin SET PrezzoChiamata = 10.33, PrezzoScatto = 7.77 WHERE id = @a;`n" + (Visita 'VISITA' '0' (Ora '15:00:00') (Ora '16:10:00') '12')) "$righe, (SELECT SUM(Importo) FROM schedadocumenti WHERE SchedaId = @a), ROUND((10.33 + 7.77 + 7 * 0.37) * 1.22, 2)"
    Check ($x -match '#(\d+\.\d\d)0#\1 $') 'T03 con i centesimi: la somma delle righe e l IVA calcolata una volta sola' ($x + $script:o)
    $x = Vai ((Esterna 'T7' '5' '1') + (Visita 'VISITA' '0' (Ora '15:00:00') (Ora '16:10:00')) + "SET @x = $righe;`n" + (Esterna 'T8' '4') + (Visita 'VISITA' '0' (Ora '15:00:00') (Ora '16:10:00') '9') + "SET @y = $righe;`n" + (Esterna 'T9') + (Visita 'VISITA' '0' (Ora '15:00:00') (Ora '16:10:00') '9' '1' '40, 0, 12.5')) "@x, @y, $righe"
    Check ($x -eq '1|0.000|1|70,1|0.000|1|NULL#1|0.000|0|70,1|0.000|0|NULL,3|0.000|0|NULL#1|40.000|0|70,1|0.000|0|NULL,3|12.500|0|NULL ') 'T04 col contratto decide il banco, in garanzia zero, importi scritti a mano rispettati' ($x + $script:o)
    $x = Vai ((Esterna 'T10') + (Visita 'CALCOLA' 'NULL' (Ora '15:00:00') (Ora '16:01:00') '9') + (Visita 'VISITA' '0' (Ora '15:00:00') (Ora '15:00:00')) + (Visita 'VISITA' '0' (Ora '15:00:00') (Ora '16:00:00') '0' '1' 'NULL, NULL, NULL' '-9') + (Visita 'VISITA' '0' (Ora '15:00:00') (Ora '16:00:00') '-1') + "SET @e = @a;`n" + (Nuova 'T11' '1') + (Visita 'LAB' '0' 'NULL' 'NULL') + "SET @a = @e;`n") "$(Conta), COALESCE($righe, 'niente')"
    Check ($x -eq '0|0|0#niente ORARIO_NON_VALIDO,INESISTENTE,IMPORTO_NON_VALIDO,NON_DAL_CLIENTE' -and $script:o -match '61\t1\t4\.0\t61\.00\t30\.50\tNULL\t0') 'T05 il calcolo non scrive; orario, azienda, km e scheda sbagliati rifiutati' ($x + $script:o)
    $x = Vai (($chi -f 'T10') + (Visita 'LAB' '0' 'NULL' 'NULL') + (Visita 'LAB' '1' 'NULL' 'NULL')) "(SELECT CONCAT_WS('|', Esterno, DaCompletare, Versione, Indirizzo) FROM schedeinterventoin WHERE id = @a), (SELECT Motivazione FROM schedelavorazione WHERE SchedaId = @a ORDER BY id DESC LIMIT 1)"
    Check ($x -eq '2|1|1|Via#Portato in laboratorio NON_DAL_CLIENTE') 'T06 portato in laboratorio: una volta sola, da completare, il luogo resta' ($x + $script:o)
    # Codice corto, stato web e recapiti
    $x = Vai (($chi -f 'D1') + "CALL AssistenzaCodiceWeb(@a, 1, 0, @n);`nSELECT CodiceWeb INTO @c1 FROM schedeinterventoin WHERE id = @a;`nCALL AssistenzaCodiceWeb(@a, 1, 0, @n);`nSELECT CodiceWeb INTO @c2 FROM schedeinterventoin WHERE id = @a;`nCALL AssistenzaCodiceWeb(@a, 1, 1, @n);`nSELECT CodiceWeb INTO @c3 FROM schedeinterventoin WHERE id = @a;`nCALL AssistenzaCodiceWeb(@a, -9, 1, @n);`n") "CAST(@c1 AS BINARY) REGEXP '^[0-9A-HJKMNP-TV-Z]{{10}}$', @c1 = @c2, @c1 <> @c3".Replace('{{','{').Replace('}}','}')
    Check ($x -eq '1#1#1 INESISTENTE') 'W01 codice di 10 segni; chiederlo ancora non lo cambia, cambiarlo si; mai di un altra azienda' ($x + $script:o)
    $esiti = @()
    foreach ($n in @('333 123 4567', '+39 333 123 4567', '0039 081 1234567', '081 1234567', 'chiedere in negozio', '')) {
        $o = Invoke-Sql (($chi -f 'D1') + ($pre -f $n) + "SELECT CodiceWeb INTO @c FROM schedeinterventoin WHERE id = @a;`nCALL AssistenzaStatoWeb(1, LOWER(@c));`n") -Write -Force
        $m = [regex]::Match($o, '(\S+)\tprova@example\.com'); $esiti += $m.Groups[1].Value
    }
    Check (($esiti -join '|') -eq '393331234567|393331234567|390811234567|NULL|NULL|NULL') 'W02 WhatsApp del negozio: solo cifre col prefisso, o niente' ($esiti -join '|')
    # Ricambi: escono dal magazzino sul documento a prezzo zero, e tornano
    $art = "SELECT $artCon, $artSenza INTO @art, @art2;`n"
    $accese = "DELETE FROM schedaimpostazioni WHERE Chiave LIKE 'Ricambi%';`nCALL AssistenzaRicambiTipo(@t);`nINSERT INTO schedaimpostazioni (AziendeId, NomeComputer, Chiave, Valore) VALUES (1, '', 'RicambiTipoDocumento', @t), (1, '', 'RicambiCliente', (SELECT MIN(u.Id) FROM utenti u));`n"
    $spente = "DELETE FROM schedaimpostazioni WHERE Chiave LIKE 'Ricambi%';`n"
    $gia = "ROUND(COALESCE((SELECT SUM(g.Giacenza) FROM articoli_giacenze g WHERE g.ArticoliId = @art AND g.MagazziniId = 1 AND g.TCid = -1), 0), 3)"
    $inizio = "SET @g = $gia;`n"
    function Pezzo([string]$v, [string]$q, [string]$a = '@art') { return (Lavora 'RIGA' $v "NULL, 2, NULL, $a, 'KSAT ricambio', $q, 10, 1.5, NULL, NULL, NULL, NULL, NULL") + "SET @r$v = @n;`n" }
    function Togli([string]$v, [string]$r) { return (Lavora 'ANNULLA' $v "NULL, NULL, (SELECT MIN(d.id) + 0 FROM schedadocumenti d WHERE d.SchedaId = @a AND d.Descrizione = '$r'), NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL") }
    $com = "(SELECT CONCAT_WS('|', $gia - @g + 0, (SELECT COUNT(*) FROM schedadocumenti d WHERE d.SchedaId = @a AND d.Movimentata = 1), COALESCE((SELECT GROUP_CONCAT(CONCAT_WS('/', r.ArticoliId = @art, r.Qnt + 0e0, r.prezzo + 0e0, r.importo + 0e0, r.movimento)) FROM documentirighe r JOIN schedeinterventoin s ON s.DocumentoRicambiId = r.DocumentiId WHERE s.id = @a), 'vuoto'), (SELECT DocumentoRicambiId > 0 FROM schedeinterventoin WHERE id = @a)))"
    $x = Vai ($art + $inizio + $spente + (Nuova 'R1' '1') + (Pezzo '0' '2') + "SET @x = $com;`n" + $accese + (Togli '1' 'KSAT ricambio')) "@x, $com"
    Check ($x -eq '0|0|vuoto|0#0|0|vuoto|0 ') 'R01 spento: si segna e basta; una riga scritta da spento non torna in magazzino da acceso' ($x + $script:o)
    $x = Vai ($art + $inizio + $accese + "CALL AssistenzaRicambiTipo(@t2);`n" + (Nuova 'R2' '1') + "UPDATE schedeinterventoin SET NumIntervento = 900001, AnnoIntervento = 2026 WHERE id = @a;`n" + (Pezzo '0' '2') + (Pezzo '1' '1')) "$com, @t = @t2, (SELECT CONCAT_WS('|', d.NDocumento, d.Pagato, d.TipoDocumentiId = @t, d.AziendeId, d.NoteInterne LIKE 'Ricambi della riparazione n. %/20%', (SELECT COUNT(*) FROM documentipie p WHERE p.DocumentiId = d.id)) FROM documenti d JOIN schedeinterventoin s ON s.DocumentoRicambiId = d.id WHERE s.id = @a), (SELECT CONCAT_WS('|', COUNT(*), SUM(l.Scaricato), SUM(l.Caricato)) FROM logmovimentiarticoli l JOIN schedeinterventoin s ON s.DocumentoRicambiId = l.DocumentiId WHERE s.id = @a)"
    Check ($x -eq '-3|2|1/3/0/0/-1|1#1#1|-1|1|1|1|1#2|2|0 ') 'R02 due ricambi uguali: un documento, una riga da 3, prezzo zero, numero suo; il tipo non si crea due volte' ($x + $script:o)
    $lav = Lavora 'RIGA' '2' (Riga '1' "'KSAT lavoro'" '1' '10')
    $x = Vai ($art + $inizio + $accese + (Nuova 'R3' '1') + (Pezzo '0' '2') + (Lavora 'RIGA' '1' (Riga '1' "'KSAT primo'" '1' '10')) + $lav + (Togli '3' 'KSAT primo') + (Togli '3' 'KSAT ricambio') + "SET @x = $com;`n" + (Togli '4' 'KSAT lavoro')) "@x, $com, (SELECT COUNT(*) FROM schedadocumenti WHERE SchedaId = @a)"
    Check ($x -eq '0|0|vuoto|1#0|0|vuoto|1#1 RIGA_NON_ULTIMA') 'R03 un ricambio si toglie anche se non e l ultimo e torna in magazzino; un lavoro no' ($x + $script:o)
    $x = Vai ($art + $inizio + $accese + (Nuova 'R4' '1') + (Pezzo '0' '1.5') + "SET @x = $com;`n" + $spente + (Togli '1' 'KSAT ricambio')) "@x, $com"
    Check ($x -eq '-1.5|1|1/1.5/0/0/-1|1#0|0|vuoto|1 ') 'R04 uscito da acceso, tolto da spento: torna lo stesso' ($x + $script:o)
    $v0 = "(SELECT Versione FROM schedeinterventoin WHERE id = @a)"
    $x = Vai ($art + $inizio + $accese + (Nuova 'R5' '1') + (Pezzo '0' '2') + "UPDATE documentirighe r JOIN schedeinterventoin s ON s.DocumentoRicambiId = r.DocumentiId SET r.Qnt = 5 WHERE s.id = @a;`n" + (Pezzo '1' '1') + (Togli '1' 'KSAT ricambio')) "$com, $v0"
    Check ($x -eq '-2|1|1/5/0/0/-1|1#1 RICAMBI_DOCUMENTO_CAMBIATO,RICAMBI_DOCUMENTO_CAMBIATO') 'R05 documento cambiato a mano: rifiuto, e niente resta a meta' ($x + $script:o)
    $x = Vai ($art + $accese + "INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) VALUES (1, @art, 4, 1);`nSET @v = LAST_INSERT_ID();`n" + $inizio + (Nuova 'R6' '1') + (Pezzo '0' '1') + "SET @x = $com;`nDELETE FROM articoli_giacenze WHERE id = @v;`n") "@x"
    Check ($x -eq '0|0|vuoto|0 ') 'R06 taglie e colori: resta solo sulla scheda' ($x + $script:o)
    $x = Vai ($art + $inizio + $accese + (Nuova 'R7' '1') + "UPDATE tipodocumenti SET Abilitato = 0 WHERE id = @t;`n" + (Pezzo '0' '1') + "UPDATE tipodocumenti SET Abilitato = 1 WHERE id = @t;`n") "$com, $v0, (SELECT COUNT(*) FROM schedadocumenti WHERE SchedaId = @a)"
    Check ($x -eq '0|0|vuoto|0#0#0 RICAMBI_IMPOSTAZIONI') 'R07 tipo di documento non piu adatto: rifiuto con la sua frase, niente scritto' ($x + $script:o)
    $x = Vai ($art + "SET @art = @art2;`n" + $inizio + $accese + (Nuova 'R8' '1') + (Pezzo '0' '1')) "$com"
    Check ($x -eq '-1|1|1/1/0/0/-1|1 ') 'R08 articolo mai entrato in magazzino: la giacenza nasce e va sotto' ($x + $script:o)
    $x = Vai ($art + $inizio + $accese + (Nuova 'R11' '1') + (Pezzo '0' '2') + "CALL AssistenzaRicambio(@a, 2, 7, (SELECT MAX(d.id) FROM schedadocumenti d WHERE d.SchedaId = @a), 1, @m);`n") "@m, $com"
    Check ($x -eq '0#-2|1|1/2/0/0/-1|1 ') 'R11 chiamata con un altra azienda: il magazzino non si muove' ($x + $script:o)
    [void](Invoke-Sql ($accese + (Nuova 'R9' '1') + (Nuova 'R10' '1')) -Write)
    $prima = Get-Value (Invoke-Sql ($art + "SELECT $gia AS ksval;")) 'ksval'
    $f = @('r9.txt', 'r10.txt'); $pp = @()
    foreach ($i in 0, 1) { $pp += Start-Insieme ($art + ($chi -f ('R' + (9 + $i))) + (Pezzo '0' '1') + (Pezzo '1' '1') + (Pezzo '2' '1')) $f[$i] }
    $pp | ForEach-Object { $_.WaitForExit() }
    $x = Vai ($art + "SET @g = $prima;`n") "$gia - @g + 0, (SELECT GROUP_CONCAT(r.Qnt + 0e0) FROM documentirighe r JOIN schedeinterventoin s ON s.DocumentoRicambiId = r.DocumentiId WHERE s.Nominativo IN ('KSAT R9', 'KSAT R10')), (SELECT COUNT(DISTINCT d.NDocumento) FROM documenti d JOIN schedeinterventoin s ON s.DocumentoRicambiId = d.id WHERE s.Nominativo IN ('KSAT R9', 'KSAT R10'))"
    Check ($x -eq '-6#3,3#2 ') 'R09 due postazioni insieme sullo stesso articolo: sei pezzi usciti, due documenti con numeri diversi' ($x + (Read-Uscita $f[0]) + (Read-Uscita $f[1]))
    $s4 = Get-State
    $o = (Invoke-Sql $rbk -Write -Force) + (Invoke-Sql (Lab-Script 'rollback') -Write -Force)
    Check ($o.Contains($stopPre) -and $o.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and $s4 -eq (Get-State)) 'B01 rollback con dati nuovi o senza conferma: nessuna scrittura' $o
} catch {
    Write-Host ('  FAIL prova interrotta: ' + $_.Exception.Message); $labFails.Add('prova interrotta')
} finally {
    if ($fatto1) { Remove-TestData $auto -Nuove }
    if ($fatto3) { $o = Invoke-Sql $rbk -Write; Check ($o.Contains('ASSISTENZA_CONSEGNA_ROLLBACK_OK') -and $s2 -eq (Get-State)) 'B02 rollback OK' $o }
    if ($fatto2) { $o = Invoke-Sql ($conf3 + (Lab-Script 'rollback' $doc3 $tag3)) -Write; Check ($o.Contains('ASSISTENZA_LAVORA_ROLLBACK_OK')) 'B03 rollback della lavorazione' $o }
    if ($fatto1) { $o = Invoke-Sql ("SET @KeepStoreConfirmAssistenzaRollback = 1;`n" + (Lab-Script 'rollback' $doc1 $tag1)) -Write; Check ($o.Contains('ASSISTENZA_DB_ROLLBACK_OK')) 'B04 rollback della fase 1' $o; Remove-TestData $auto }
    $end = Get-State
    Check ($state0 -eq $end) 'Z01 LAB identico a prima'
    if ($state0 -ne $end) { Write-Host ('       prima: ' + $state0); Write-Host ('       dopo:  ' + $end) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    $lucchetto.Dispose()
}
if ($labFails.Count -gt 0) { Write-Host ('ASSISTENZA_CONSEGNA_DB FAIL: ' + $labFails.Count); exit 1 }
Write-Host 'ASSISTENZA_CONSEGNA_DB PASS'
exit 0
