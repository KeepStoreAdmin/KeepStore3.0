[CmdletBinding()]
param([switch]$SkipLab, [string]$DocPath, [string]$Root)

# GESTIONALE-ASSISTENZA-3B. Script della consegna firmata, del gettone e della pagina web: sedici colonne, due indici, cinque routine e AssistenzaLavora con la nota per il web.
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
$mie = "(SELECT id FROM (SELECT id FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %') ks)"
function Remove-TestData([string]$autoInc, [switch]$Nuove) {
    $sql = "DELETE FROM schedeinterventoout WHERE SchedaId IN $mie;`nDELETE FROM tokencollaboratori WHERE schedeinterventoid IN $mie;`n"
    if ($Nuove) { $sql += "DELETE FROM schedeinterventopezzi;`nDELETE FROM schedaimpostazioni;`n" }
    $sql += "DELETE FROM schedelavorazione WHERE SchedaId IN $mie;`nDELETE FROM schedadocumenti WHERE SchedaId IN $mie;`n"
    $sql += "DELETE FROM schedainterventoin_varianti WHERE schedeinterventoinid IN $mie;`n"
    if ($Nuove) { $sql += "DELETE FROM schedatipobenevoci;`nDELETE FROM schedalistino;`n" }
    $sql += "DELETE FROM schedatipobenevariante WHERE Variante LIKE 'KSAT %';`n"
    $sql += "DELETE FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %';`n"
    foreach ($p in ($autoInc -split ',')) { $kv = $p -split '='; if ($kv.Count -eq 2 -and $kv[1] -match '^\d+$' -and $kv[0] -match '^(schedeinterventoout|tokencollaboratori|schedeinterventoin|schedelavorazione|schedadocumenti|schedainterventoin_varianti|schedatipobenevariante)$') { $sql += 'ALTER TABLE ' + $kv[0] + ' AUTO_INCREMENT = ' + $kv[1] + ";`n" } }
    [void](Invoke-Sql ($sql + "SELECT 'ok' AS ksval;") -Write -Force)
}
function Lavora([string]$azione, [string]$vers, [string]$resto, [string]$az = '1', [string]$id = '@a', [string]$coda = 'NULL, NULL, NULL') { return "CALL AssistenzaLavora($id, $vers, $az, 7, '$azione', $resto, $coda, @n);`n" }
function Salva([string]$id, [string]$vers, [string]$nome, [string]$rip, [string]$spesa = '50', [string]$difetto = "'Rotto'", [string]$tel = "'081 000.0002'") { return "CALL AssistenzaSalva($id, $vers, 1, 7, 0, 'KSAT $nome', '333 0000001', $tel, NULL, (SELECT MIN(id) FROM schedatipobene), NULL, NULL, 'Prova', NULL, $difetto, NULL, NULL, NULL, NULL, 1, $spesa, 0, NULL, 0, NULL, 0, NULL, '[]', '$rip', UUID(), NULL, NULL, @a);`n" }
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
$f3 = (Lab-Script 'forward' $doc3 $tag3) + "`n" + (Lab-Script 'routine' $doc3 $tag3)
$conf3 = "SET @KeepStoreConfirmAssistenzaLavoraRollback = 1;`n"
$fatto3 = $false; $s2 = ''
$rq = "'11111111-1111-1111-1111-11111111111{0}'"
# Consegna: versione, richiesta, esito, sconto, totale visto, pagata, resto dei valori
function Consegna([string]$vers, [string]$n, [string]$es, [string]$sc, [string]$tot, [string]$pag, [string]$persona = 'NULL', [string]$manca = 'NULL', [string]$testo = "'Ritiro l oggetto'", [string]$modo = "1, 'png'", [string]$az = '1', [string]$id = '@a') { return "CALL AssistenzaConsegna($id, $vers, $az, 7, " + ($rq -f $n) + ", $es, $sc, $tot, $pag, 15, $persona, NULL, $manca, $testo, $modo, @n);`n" }
function Gettone([string]$azione, [string]$id, [string]$tec, [string]$modo, [string]$val, [string]$op = '7', [string]$az = '1') { return "CALL AssistenzaGettone('$azione', @a, $id, $az, $op, $tec, $modo, $val, @n);`n" }
function Conta() { return "(SELECT CONCAT_WS('|', (SELECT COUNT(*) FROM schedeinterventoout WHERE SchedaId = @a), (SELECT COUNT(*) FROM schedelavorazione WHERE SchedaId = @a AND StatoInterventoId = -2), (SELECT Versione FROM schedeinterventoin WHERE id = @a)))" }
$usc = "(SELECT CONCAT_WS('|', ROUND(TotRicambi, 2), Sconto, ROUND(Arrotonda, 2), ROUND(PrezzoTotale, 2), Esito, GiorniGaranzia, Saldata IS NOT NULL, ModoFirma, LENGTH(FirmaRitiro)) FROM schedeinterventoout WHERE SchedaId = @a)"
$riga = "INSERT INTO schedadocumenti (SchedaId, ArticoliId, Descrizione, Qnt, Importo, Tipo, CostoInterno, DaPrezzare) VALUES (@a, -1, 'KSAT', {0}, {1}, {2}, {3}, {4});`n"
$gt = "(SELECT GROUP_CONCAT(CONCAT_WS('|', utentiid, compenso, pagato, Modo, COALESCE(Base, 'NULL')) ORDER BY utentiid SEPARATOR ',') FROM tokencollaboratori WHERE schedeinterventoid = @a)"
$liv = "DELETE FROM schedaimpostazioni WHERE Chiave IN ('Livello7', 'Livello8');`nINSERT INTO schedaimpostazioni (AziendeId, NomeComputer, Chiave, Valore) VALUES (1, '', 'Livello7', '3'), (1, '', 'Livello8', '2');`n"
function Vai([string]$sql, [string]$leggi) { $o = Invoke-Sql ($sql + "SELECT CONCAT_WS('#', $leggi) AS ksval;") -Write -Force; $script:o = $o; return (Get-Value $o 'ksval') + ' ' + (Get-Errors $o) }
try {
    $fatto1 = $true
    $o = Invoke-Sql $f1 -Write; $s1 = Get-State
    $o = Invoke-Sql $fwd -Write -Force
    Check ($o.Contains($stopPre) -and $s1 -eq (Get-State)) 'S01 senza lo script della lavorazione, in --force: nessuna scrittura' $o
    $fatto2 = $true
    $o = Invoke-Sql $f3 -Write; $s2 = Get-State
    Check ($o.Contains('ASSISTENZA_LAVORA_ROUTINE_OK')) 'S02 script delle fasi prima' $o
    $o = (Invoke-Sql (Get-Script $doc $tag 'forward') -Write -Force) + (Invoke-Sql (Get-Script $doc $tag 'routine') -Write -Force) + (Invoke-Sql $rtn -Write -Force)
    Check (([regex]::Matches($o, 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI').Count -ge 2) -and $o.Contains($stopPre) -and $s2 -eq (Get-State)) 'S03 database sbagliato o routine prima del forward: nessuna scrittura' $o
    $fatto3 = $true
    $p = Invoke-Sql (Lab-Script 'preflight'); $o = Invoke-Sql ($fwd + "`n" + $rtn) -Write; $s3 = Get-State
    $o2 = Invoke-Sql ($fwd + "`n" + $rtn) -Write; $v = Invoke-Sql (Lab-Script 'verify')
    Check ($p.Contains('ASSISTENZA_CONSEGNA_PREFLIGHT_OK') -and $o.Contains('ASSISTENZA_CONSEGNA_ROUTINE_OK') -and $o2.Contains('ASSISTENZA_CONSEGNA_ROUTINE_OK') -and $v.Contains('ASSISTENZA_CONSEGNA_VERIFY_OK') -and $s3 -eq (Get-State)) 'S04 preflight, forward, routine, verify; ripetibile' ($p + $o + $v)

    $x = Vai ((Nuova 'C1' '1') + ($riga -f '2', '20.67', '2', '6', '0') + "UPDATE schedelavorazione SET Costo = 30 WHERE SchedaId = @a;`n" + (Consegna '0' '1' '1' '0.67' '20' '0') + (Consegna '0' '1' '1' '0.67' '50' '0')) "$usc, $(Conta)"
    Check ($x -eq '50.67|0.000|0.67|50|1|15|0|1|3#1|1|1 TOTALE_CAMBIATO') 'C01 totale: righe piu passi di prima meno sconto; un totale diverso da quello firmato si rifiuta' ($x + $script:o)
    $x = Vai (($chi -f 'C1') + (Consegna '0' '1' '1' '0.67' '50' '0') + "SET @u = @n > 0;`n" + (Consegna '0' '1' '1' '0.67' '50' '0' "'Altra persona'") + (Consegna '1' '2' '1' '0.67' '50' '0')) "@u, $(Conta)"
    Check ($x -eq '1#1|1|1 RICHIESTA_GIA_USATA,GIA_CONSEGNATA') 'C02 risposta persa: ripetere non raddoppia; stessa richiesta con altri dati e seconda consegna rifiutate' ($x + $script:o)
    $x = Vai ((Nuova 'C2' '2') + "UPDATE schedeinterventoin SET Acconto = 20 WHERE id = @a;`n" + (Consegna '5' '3' '1' '0' '50' '0') + (Consegna '0' '3' '1' '0' '50' '0' 'NULL' 'NULL' 'NULL') + (Consegna '0' '3' '1' '0' '50' '0' 'NULL' 'NULL' "'x'" '1, NULL') + (Consegna '0' '3' '1' '60' '0' '0') + (Consegna '0' '3' '1' '0' '50' '0' 'NULL' 'NULL' "'x'" '1, 1' '-9')) (Conta)
    Check ($x -eq '0|0|0 SCHEDA_CAMBIATA,MANCA_LA_FIRMA,MANCA_LA_FIRMA,TOTALE_CAMBIATO,INESISTENTE') 'C03 scheda cambiata dopo la firma, firma o testo mancanti, sconto troppo alto, altra azienda: niente scritto' ($x + $script:o)
    $x = Vai (($chi -f 'C2') + (Consegna '0' '3' '1' '30' '20' '0' "'Delegato'" 'NULL' "'x'" '2, NULL')) "$usc, (SELECT CONCAT(Persona, PersonaDifferente) FROM schedeinterventoout WHERE SchedaId = @a)"
    Check ($x -eq '50|0.000|30|20|1|15|1|2#Delegato1 ') 'C04 nessuna riga: vale il prezzo pattuito; acconto che copre tutto = saldata; firma su carta e delega' ($x + $script:o)
    $x = Vai ((Nuova 'C3' '1') + ($riga -f '1', '0', '1', 'NULL', '1') + (Consegna '0' '4' '1' '0' '0' '0') + "INSERT INTO schedeinterventopezzi (SchedaId, Progressivo, Descrizione) VALUES (@a, 1, 'Notebook'), (@a, 2, 'Alimentatore');`nSELECT MAX(id) INTO @p FROM schedeinterventopezzi;`n" + (Consegna '0' '4' '2' '0' '0' '0' 'NULL' "CONCAT('[{""Id"":', @p, '}]')") + (Consegna '0' '4' '2' '0' '0' '0' 'NULL' "CONCAT('[{""Id"":', @p, ',""Nota"":""Resta da noi""}]')")) "$usc, (SELECT GROUP_CONCAT(CONCAT_WS('/', Reso, DataReso IS NOT NULL, NotaMancante) ORDER BY id) FROM schedeinterventopezzi WHERE SchedaId = @a)"
    Check ($x -eq '0|0.000|0|0|2|0|1|1|3#1/1,0/0/Resta da noi MANCA_UN_PREZZO,PEZZO_SENZA_MOTIVO') 'C05 riga senza prezzo ferma la riparata, non la non riparata; pezzo che resta solo col motivo; niente garanzia' ($x + $script:o)
    $sql = ($chi -f 'C4')
    [void](Invoke-Sql ((Nuova 'C4' '2') + "SELECT 1;") -Write)
    $pp = @(5, 6 | ForEach-Object { Start-Insieme ($sql + (Consegna '0' ([string]$_) '1' '0' '50' '0')) ('due' + $_ + '.txt') })
    $pp | ForEach-Object { [void]$_.WaitForExit(120000) }
    $e = (5, 6 | ForEach-Object { Get-Errors (Read-Uscita ('due' + $_ + '.txt')) }) -join ''
    $x = Vai $sql (Conta)
    Check ($x -eq '1|1|1 ' -and $e -match '^(GIA_CONSEGNATA|OCCUPATA_RIPROVARE)$') 'C06 due postazioni insieme: una sola consegna' ($x + $e)

    $x = Vai (($chi -f 'C1') + $liv + (Gettone 'METTI' '0' '11' '1' '5' '8') + (Gettone 'METTI' '0' '11' '1' '5' '9') + (Gettone 'METTI' '0' '11' '1' '5') + (Gettone 'METTI' '0' '12' '2' '10')) $gt
    $iva = Get-Value (Invoke-Sql "SELECT FORMAT(MAX(i.Valore), 0) AS ksval FROM iva i WHERE i.id IN (SELECT d.IvaVId FROM ivadefault d WHERE CURDATE() BETWEEN d.Dal AND d.Al);") 'ksval'
    Check ($iva -eq '22' -and $x -eq '11|5.00|0|1|NULL,12|2.90|0|2|28.98 SOLO_AMMINISTRATORE,SOLO_AMMINISTRATORE') 'G01 gettone solo dall amministratore; percentuale sul guadagno senza IVA e senza ricambi' ($x + $script:o)
    $x = Vai (($chi -f 'C1') + "SELECT id INTO @g FROM tokencollaboratori WHERE schedeinterventoid = @a AND utentiid = 11;`n" + (Gettone 'PAGA' '@g' '0' 'NULL' 'NULL') + "UPDATE schedeinterventoout SET Saldata = NOW() WHERE SchedaId = @a;`n" + (Gettone 'PAGA' '@g' '0' 'NULL' 'NULL') + (Gettone 'METTI' '0' '11' '1' '9') + (Gettone 'METTI' '0' '12' '1' '3')) $gt
    Check ($x -eq '11|5.00|1|1|NULL,12|3.00|0|1|NULL NON_ANCORA_PAGATA,GETTONE_GIA_PAGATO') 'G02 si paga solo a incasso fatto, un tecnico alla volta; pagato non si cambia' ($x + $script:o)
    $x = Vai (($chi -f 'C1') + "UPDATE schedadocumenti SET CostoInterno = NULL WHERE SchedaId = @a;`n" + (Gettone 'METTI' '0' '12' '2' '10') + (Gettone 'METTI' '0' '12' '1' '0') + "INSERT INTO schedeinterventoin (AziendeId, DataIngresso, Nominativo, TipoBeneId) VALUES (1, CURDATE(), 'KSAT C5', 1);`nSET @b = @a, @a = LAST_INSERT_ID();`n" + (Gettone 'METTI' '0' '12' '1' '3') + "SET @a = @b;`n") $gt
    Check ($x -eq '11|5.00|1|1|NULL MANCA_UN_COSTO,NON_CONSEGNATA') 'G03 costo mancante o riparazione non consegnata: rifiutato; zero toglie il gettone' ($x + $script:o)
    # pagina web: codice, riservatezza, scadenza
    $cw = "(SELECT CodiceWeb FROM schedeinterventoin WHERE id = @a)"
    function Codice([string]$cambia, [string]$az = '1') { return "CALL AssistenzaCodiceWeb(@a, $az, $cambia, @n);`n" }
    $x = Vai ((Nuova 'W1' '1') + (Codice '0') + "SET @k = $cw;`n" + (Codice '0') + "SET @u = @k = $cw;`n" + (Codice '1') + "SET @d = @k <> $cw;`n" + (Codice '1' '2')) "@u, @d, $cw REGEXP '^[0-9A-F]{32}`$', (SELECT COUNT(*) FROM schedeinterventoin WHERE CodiceWeb IS NOT NULL)"
    Check ($x -eq '1#1#1#1 INESISTENTE') 'W01 codice: nasce una volta, resta uguale, cambia solo a richiesta; altra azienda rifiutata' ($x + $script:o)
    $sql = ($chi -f 'W1') + "UPDATE schedeinterventoin SET CodiceWeb = NULL WHERE id = @a;`n"
    [void](Invoke-Sql ($sql + "SELECT 1;") -Write)
    $pp = @(1, 2 | ForEach-Object { Start-Insieme (($chi -f 'W1') + (Codice '0') + "SELECT $cw AS ksval;") ('cod' + $_ + '.txt') })
    $pp | ForEach-Object { [void]$_.WaitForExit(120000) }
    $c1 = Get-Value (Read-Uscita 'cod1.txt') 'ksval'; $c2 = Get-Value (Read-Uscita 'cod2.txt') 'ksval'
    Check ($c1.Length -eq 32 -and $c1 -ceq $c2) 'W02 due postazioni insieme: un solo codice'
    $x = Vai (($chi -f 'W1') + "UPDATE schedeinterventoin SET NumIntervento = 7, AnnoIntervento = 2026, Articolo = 'KSMODELLO', Cellulare = '3339999991', Seriale1 = 'KSSEGRETO1', InfoNote = 'KSSEGRETO2', Difetto = 'KSSEGRETO3' WHERE id = @a;`nINSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data, Motivazione, Costo, NotaInterna, OperatoriId, ImportoDopo) VALUES (@a, 1, NOW(), 'KSSEGRETO4', 77.31, 'KSSEGRETO5', 7, 77.32);`n" + (Lavora 'RIGA' '0' (Riga '1' "'KSLAVORO'" '1' '77.33' 'NULL' "'KSSEGRETO6'")) + (Lavora 'RIGA' '1' (Riga '2' "'KSSEGRETO7'" '1' '77.34')) + (Lavora 'STATO' '2' (Stato '3' 'NULL' "'ok'" "'KSNOTA'" "'KSSEGRETO8'"))) $ver
    $w = Invoke-Sql "CALL AssistenzaStatoWeb(1, '$c1');"
    $ps = (@([regex]::Matches($w, '(?m)^(-?\d+)\t\d{4}-\d\d-\d\d \S+\t(.*?)\s*$') | ForEach-Object { $_.Groups[1].Value + '=' + $_.Groups[2].Value }) -join ',')
    Check ($w -match 'KSMODELLO' -and $ps -eq '-1=NULL,1=NULL,1=KSLAVORO,3=KSNOTA') 'W03 passi: stato, data e nota nuova; i passi senza novita e le note di prima non escono' ($ps + $w + $script:o)
    Check ($w -notmatch 'KSSEGRETO|77[.]3|3339999991|KSAT') 'W04 mai importi, nome, telefono, seriale, note interne o ricambi' $w
    $w1 = Invoke-Sql "CALL AssistenzaStatoWeb(2, '$c1');"; $w2 = Invoke-Sql "CALL AssistenzaStatoWeb(1, '%');"; $w3 = Invoke-Sql ("CALL AssistenzaStatoWeb(1, '" + $c1.Substring(0, 31) + "');")
    Check (($w1 + $w2 + $w3) -notmatch 'KSMODELLO|KSNOTA|(?m)^-?\d+\t') 'W05 codice di un altra azienda, parziale o inventato: niente' ($w1 + $w2 + $w3)
    function Visibile([string]$sql) { $r = Invoke-Sql (($chi -f 'W1') + $sql + "SELECT 1;") -Write; return [int]((Invoke-Sql "CALL AssistenzaStatoWeb(1, '$c1');") -match 'KSMODELLO') }
    $esce = "DELETE FROM schedeinterventoout WHERE SchedaId = @a;`nINSERT INTO schedeinterventoout (SchedaId, DataConsegna, Esito, GiorniGaranzia) VALUES (@a, DATE_SUB(CURDATE(), INTERVAL {0} DAY), 1, 15);`n"
    $gg = "DELETE FROM schedaimpostazioni WHERE Chiave = 'GiorniPaginaWeb';`nINSERT INTO schedaimpostazioni (AziendeId, NomeComputer, Chiave, Valore) VALUES (1, '', 'GiorniPaginaWeb', '{0}');`n"
    $x = @((Visibile ($esce -f '90')), (Visibile ($esce -f '91')), (Visibile ($gg -f '91')), (Visibile ($gg -f '10')), (Visibile ($gg -f 'abc')), (Visibile (($esce -f '91') + "INSERT INTO schedeinterventoout (SchedaId, DataConsegna) VALUES (@a, CURDATE());`n")), (Visibile ("DELETE FROM schedeinterventoout WHERE SchedaId = @a;`n")), (Visibile "INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data) VALUES (@a, -2, DATE_SUB(NOW(), INTERVAL 91 DAY));`n")) -join ''
    Check ($x -eq '10100010') 'W06 90 giorni compresi, 91 no; giorni impostabili, valore sbagliato = 90; doppia consegna conta la prima; non consegnata sempre visibile; consegna senza data usa il passo' $x
    $x = [string](Visibile ("DELETE FROM schedelavorazione WHERE SchedaId = @a AND StatoInterventoId = -2;`n" + ($esce -f '3'))) + (Invoke-Sql "CALL AssistenzaStatoWeb(1, '$c1');")
    $fino = [DateTime]::Today.AddDays(12).ToString('yyyy-MM-dd'); $il = [DateTime]::Today.AddDays(-3).ToString('yyyy-MM-dd')
    Check ($x.Contains("`t-2`t$il`t1`t$fino")) 'W07 consegnata: esito e garanzia fino al giorno giusto' $x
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
