[CmdletBinding()]
param([switch]$SkipLab, [switch]$NoStatic, [string]$DocPath)

# GESTIONALE-VALORE-MAGAZZINO-PREZZO-1A e GESTIONALE-COSTO-SCHEDA-E-TAGLIE-1A. Viste valoremagazzino e valoremagazzinotc: senza costo vale il
# prezzo di acquisto della scheda; con taglie e colori ogni riga di giacenza conta una volta sola.
# (A) script in docs/COSTI_ARTICOLI_DB_SCRIPTS.md: parametri, controllo esatto, ogni CREATE dentro PREPARE, niente DEFINER, solo ASCII.
# (B) LAB MySQL 8.4: parametri sbagliati in --force = nessuna scrittura; articoli di prova con valori scritti a mano (creati e annullati nella
#     stessa transazione); confronto di TUTTE le altre righe prima e dopo; colonne; rollback; LAB identico alla fine.
# -DocPath e -NoStatic servono alle mutazioni. Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\COSTI_ARTICOLI_DB_SCRIPTS.md' }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$conf = 'COALESCE(@KeepStoreConfirmValoreMagazzinoRollback, 0) = 1'
$names = @('preflight', 'viste', 'verify', 'rollback')
function Get-Script([string]$k) {
    $m = [regex]::Match($doc, '(?s)## 20261224_VALORE_MAGAZZINO_1B_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}
$fails = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fails.Add($name) } }

foreach ($k in $names) { if ($null -eq (Get-Script $k)) { Write-Host ('VALORE_MAGAZZINO_DB FAIL: manca il blocco ' + $k); exit 1 } }
if (-not $NoStatic) {
    foreach ($k in $names) {
        $s = Get-Script $k
        $code = @($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') })
        $ddl = @($code | Where-Object { -not $_.StartsWith('SET @ks_priv = ') -and $_ -match '(?i)\b(CREATE|ALTER|DROP|INSERT|UPDATE|DELETE)\s+(OR|VIEW|TABLE|INTO|FROM)\b' })
        $testa = if ($k -eq 'rollback') { 'SET @ks_s = IF(' + $guard + ', IF(' + $conf + ', IF(@ks_pre = 1, ''CREATE OR REPLACE VIEW valoremagazzino' } else { 'SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, ''CREATE OR REPLACE VIEW valoremagazzino' }
        $attese = if ($k -eq 'viste' -or $k -eq 'rollback') { 2 } else { 0 }   # rollback: la coppia 1A
        Check ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';") -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI') -and
            -not (($code -join "`n") -match '(?i)DEFINER\s*=|SQL\s+SECURITY|(^|\n)\s*USE\s') -and -not ($s -match '[^\x00-\x7F]') -and
            $ddl.Count -eq $attese -and @($ddl | Where-Object { -not $_.StartsWith($testa) }).Count -eq 0) ('S01 ' + $k + ': parametri, controllo, scritture solo in PREPARE, niente DEFINER')
    }
    if ($fails.Count -gt 0) { Write-Host 'VALORE_MAGAZZINO_DB FAIL (statico)'; exit 1 }
}
if ($SkipLab) { Write-Host 'VALORE_MAGAZZINO_DB PASS (senza LAB)'; exit 0 }

$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
if (-not (Test-Path -LiteralPath $labSql)) { $labSql = 'C:\KeepStoreWeb\KeepStore3.0\Tools\Invoke-KeepStoreLabSql.ps1' }
$tmp = Join-Path $env:TEMP ('ks-vm-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
function Invoke-Sql([string]$sql, [switch]$Write, [switch]$Force) {
    $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
    $a = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $labSql, '-SqlFile', $f, '-MaxChars', '200000')
    if ($Write) { $a += '-Write' }
    if ($Force) { $a += '-Force' }
    return (@(& powershell.exe @a) -join "`n")
}
function Get-Value([string]$out, [string]$label) {
    $lines = $out -split "`n"
    for ($i = 0; $i -lt $lines.Count - 1; $i++) { if ($lines[$i].Trim() -eq $label) { return $lines[$i + 1].Trim() } }
    return ''
}
$labDb = 'keepstore_regorder_lab_20261025'
$acct = 'ks_claude_lab'
function Lab-Script([string]$k, [string]$db, [string]$ac) {
    return (Get-Script $k).Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = '" + $db + "';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = '" + $ac + "';")
}
if ((Get-Value (Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;") 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'VALORE_MAGAZZINO_DB STOP: LAB non riconosciuto o non 8.4'; exit 1 }

$viste = "TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('valoremagazzino', 'valoremagazzinotc')"
$statoSql = "SET SESSION group_concat_max_len = 1000000;`nSET SESSION information_schema_stats_expiry = 0;`nSELECT CONCAT_WS('|', (SELECT GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, SHA2(VIEW_DEFINITION, 256), DEFINER, SECURITY_TYPE) ORDER BY TABLE_NAME) FROM information_schema.VIEWS WHERE $viste), (SELECT CONCAT_WS(':', COUNT(*), SUM(CRC32(CONCAT_WS(',', id, Codice, Abilitato, COALESCE(PrezzoAcquisto, 'N'))))) FROM articoli), (SELECT CONCAT_WS(':', COUNT(*), SUM(CRC32(CONCAT_WS(',', ArticoliId, CostoMedio, UltimoCosto, CostoValorizzazione, DataCalcolo)))) FROM articoli_costi), (SELECT CONCAT_WS(':', COUNT(*), SUM(CRC32(CONCAT_WS(',', id, ArticoliId, MagazziniId, TCid, Giacenza)))) FROM articoli_giacenze), (SELECT COUNT(*) FROM articoli_tagliecolori), (SELECT GROUP_CONCAT(TABLE_NAME, '=', AUTO_INCREMENT ORDER BY TABLE_NAME) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_giacenze', 'articoli_tagliecolori')), (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'ks\_vm\_%')) AS s_stato;"
$stato0 = Get-Value (Invoke-Sql $statoSql) 's_stato'
$testo0 = @{}
foreach ($v in @('valoremagazzino', 'valoremagazzinotc')) { $testo0[$v] = Get-Value (Invoke-Sql "SELECT VIEW_DEFINITION AS s_def FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '$v';") 's_def'; if ($testo0[$v].Length -lt 500) { Write-Host 'VALORE_MAGAZZINO_DB STOP: testo delle viste del LAB non leggibile'; exit 1 } }
$auto = [regex]::Match($stato0, 'articoli=(\d+),articoli_giacenze=(\d+),articoli_tagliecolori=(\d+)')
if (-not $auto.Success) { Write-Host 'VALORE_MAGAZZINO_DB STOP: stato del LAB non leggibile'; exit 1 }
$rbk = "SET @KeepStoreConfirmValoreMagazzinoRollback = 1;`n" + (Lab-Script 'rollback' $labDb $acct)
$stop = 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'
$colonne = "SELECT GROUP_CONCAT(CONCAT_WS(' ', TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, DATA_TYPE) ORDER BY TABLE_NAME, ORDINAL_POSITION) AS s_col FROM information_schema.COLUMNS WHERE $viste;"

# caso, abilitato, prezzo scheda, costo salvato (NULL = nessuna riga), giacenza
$casi = @(
    @('A', 1, '7.5', 'NULL', 4), @('B', 1, '7.5', '6', 4), @('C', 1, '7.5', '0', 2), @('D', 1, '7.5', '-3', 2), @('E', 1, 'NULL', 'NULL', 5), @('F', 1, '0', 'NULL', 5),
    @('G', 1, '-2', 'NULL', 5), @('H', 1, '1.23456789', 'NULL', 1000), @('I', 0, '7.5', 'NULL', 4), @('L', 1, '7.5', 'NULL', 0), @('M', 1, '0', '-3', 2), @('T', 1, '7.5', 'NULL', 1), @('U', 1, '7.5', '6', 1))
$prova = "SET SESSION group_concat_max_len = 1000000;`nSTART TRANSACTION;`n"
foreach ($c in $casi) {
    $prova += "INSERT INTO articoli (Codice, Descrizione1, Abilitato, PrezzoAcquisto) VALUES ('KSVM-$($c[0])', 'ks prova $($c[0])', $($c[1]), $($c[2]));`nSET @a = LAST_INSERT_ID();`nINSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) VALUES (1, @a, $($c[4]), -1);`n"
    if ($c[3] -ne 'NULL') { $prova += "INSERT INTO articoli_costi (ArticoliId, CostoMedio, UltimoCosto, CostoValorizzazione, DataUltimoCosto, DataCalcolo) VALUES (@a, 9, 8, $($c[3]), '2026-01-01', '2026-01-02');`n" }
}
foreach ($t in @('T', 'U')) { $prova += "INSERT INTO articoli_tagliecolori (ArticoliId, TagliaId, ColoreId, Barcode) SELECT id, (SELECT MIN(id) FROM taglie), (SELECT MIN(id) FROM colori), 'KSVMTC$t' FROM articoli WHERE Codice = 'KSVM-$t';`nINSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) SELECT 1, ArticoliId, 3, id FROM articoli_tagliecolori WHERE Barcode = 'KSVMTC$t';`n" }
$prova += "INSERT INTO articoli_tagliecolori (ArticoliId, TagliaId, ColoreId, Barcode) SELECT id, (SELECT MIN(id) FROM taglie), (SELECT MAX(id) FROM colori), 'KSVMTCV' FROM articoli WHERE Codice = 'KSVM-T';`n"
$prova += "INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) SELECT m.n, t.ArticoliId, m.q, t.id FROM articoli_tagliecolori t JOIN (SELECT 1 n, 2 q UNION ALL SELECT 2, 5) m WHERE t.Barcode = 'KSVMTCV';`n"
$prova += "INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) SELECT 2, ArticoliId, -4, id FROM articoli_tagliecolori WHERE Barcode = 'KSVMTCT';`n"
$prova += "INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) SELECT 1, id, 6, 2000000001 FROM articoli WHERE Codice = 'KSVM-T';`n"
$prova += "INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) SELECT 1, a.id, 4, t.id FROM articoli a JOIN articoli_tagliecolori t WHERE a.Codice = 'KSVM-U' AND t.Barcode = 'KSVMTCV';`n"
$prova += "SELECT GROUP_CONCAT(CONCAT_WS('/', RIGHT(Codice, 1), Abilitato, Giacenza, CostoMedio, UltimoCosto, CAST(CostoValorizzazione AS DECIMAL(15,5)), COALESCE(DataCalcolo, 'N'), CAST(TotaleMagazzino AS DECIMAL(15,5))) ORDER BY Codice, Giacenza SEPARATOR ' ') AS t_vista FROM valoremagazzino WHERE Codice LIKE 'KSVM-%';`n"
$prova += "SELECT GROUP_CONCAT(CONCAT_WS('/', RIGHT(Descrizione1, 1), IF(Codice = CONCAT('KSVM-', RIGHT(Descrizione1, 1)), 'articolo', RIGHT(Ean, 1)), CAST(Giacenza AS DECIMAL(15,2)), CostoMedio, CAST(CostoValorizzazione AS DECIMAL(15,5)), CAST(TotaleMagazzino AS DECIMAL(15,5))) ORDER BY Descrizione1, Giacenza SEPARATOR ' ') AS t_tc FROM valoremagazzinotc WHERE Descrizione1 IN ('ks prova T', 'ks prova U');`nROLLBACK;`n"
$attesi = 'A/1/4.00000/0.00000/0.00000/7.50000/N/30.00000 B/1/4.00000/9.00000/8.00000/6.00000/2026-01-02/24.00000 C/1/2.00000/9.00000/8.00000/0.00000/2026-01-02/0.00000 D/1/2.00000/9.00000/8.00000/-3.00000/2026-01-02/0.00000 E/1/5.00000/0.00000/0.00000/0.00000/N/0.00000 F/1/5.00000/0.00000/0.00000/0.00000/N/0.00000 G/1/5.00000/0.00000/0.00000/0.00000/N/0.00000 H/1/1000.00000/0.00000/0.00000/1.23457/N/1234.57000 I/0/4.00000/0.00000/0.00000/7.50000/N/30.00000 M/1/2.00000/9.00000/8.00000/-3.00000/2026-01-02/0.00000 T/1/1.00000/0.00000/0.00000/7.50000/N/7.50000 T/1/2.00000/0.00000/0.00000/7.50000/N/15.00000 T/1/3.00000/0.00000/0.00000/7.50000/N/22.50000 T/1/5.00000/0.00000/0.00000/7.50000/N/37.50000 T/1/6.00000/0.00000/0.00000/7.50000/N/45.00000 U/1/1.00000/9.00000/8.00000/6.00000/2026-01-02/6.00000 U/1/3.00000/9.00000/8.00000/6.00000/2026-01-02/18.00000 U/1/4.00000/9.00000/8.00000/6.00000/2026-01-02/24.00000'
# T: Unico 1, variante V 2 (magazzino 1) e 5 (magazzino 2), variante T 3 (la giacenza -4 non conta), variante cancellata 6. U: Unico 1, variante 3, giacenza 4 con la variante di T
$attesiTc = 'T/articolo/1.00/0.00000/7.50000/7.50000 T/V/2.00/0.00000/7.50000/15.00000 T/T/3.00/0.00000/7.50000/22.50000 T/V/5.00/0.00000/7.50000/37.50000 T/articolo/6.00/0.00000/7.50000/45.00000 U/articolo/1.00/9.00000/6.00000/6.00000 U/U/3.00/9.00000/6.00000/18.00000 U/articolo/4.00/9.00000/6.00000/24.00000'
$chiavi = 'Codice, Ean, Descrizione1, Abilitato, Marcheid, Settoriid, CategorieId, Tipologieid, GruppiId, SottogruppiId, Giacenza, CostoMedio, UltimoCosto, DataCalcolo'
$indipendente = "(SELECT CONCAT_WS(':', COUNT(*), ROUND(SUM(t), 2)) FROM (SELECT g.Giacenza * GREATEST(IF(c.ArticoliId IS NULL, ROUND(COALESCE(a.PrezzoAcquisto, 0), 5), c.CostoValorizzazione), 0) AS t FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id AND g.Giacenza > 0 LEFT JOIN articoli_costi c ON c.ArticoliId = a.id) z)"
$confronto = "SELECT CONCAT_WS('|', (SELECT COUNT(*) FROM (SELECT $chiavi FROM ks_vm_prima EXCEPT ALL SELECT $chiavi FROM valoremagazzino) x), (SELECT COUNT(*) FROM (SELECT $chiavi FROM valoremagazzino EXCEPT ALL SELECT $chiavi FROM ks_vm_prima) x), (SELECT COUNT(*) FROM (SELECT * FROM ks_vm_prima WHERE DataCalcolo IS NOT NULL EXCEPT ALL SELECT * FROM valoremagazzino) x), (SELECT CONCAT_WS(':', COUNT(*), ROUND(SUM(TotaleMagazzino), 2)) FROM valoremagazzino WHERE CostoValorizzazione IS NOT NULL AND TotaleMagazzino IS NOT NULL) = $indipendente, (SELECT COUNT(*) FROM valoremagazzinotc) = (SELECT COUNT(*) FROM valoremagazzino), (SELECT CONCAT_WS(':', COUNT(*), ROUND(SUM(TotaleMagazzino), 2)) FROM valoremagazzinotc) = (SELECT CONCAT_WS(':', COUNT(*), ROUND(SUM(TotaleMagazzino), 2)) FROM valoremagazzino), (SELECT COUNT(*) FROM (SELECT * FROM valoremagazzino EXCEPT ALL SELECT * FROM valoremagazzinotc) x)) AS t_tutte, (SELECT CONCAT_WS(' -> ', (SELECT ROUND(SUM(TotaleMagazzino), 2) FROM ks_vm_prima), ROUND(SUM(TotaleMagazzino), 2)) FROM valoremagazzino) AS Valore;"
try {
    if ((Invoke-Sql (Lab-Script 'verify' $labDb $acct)).Contains('VERIFY_OK')) { Write-Host 'VALORE_MAGAZZINO_DB STOP: le viste del LAB sono gia nuove, il confronto prima e dopo non si puo fare'; exit 1 }
    $o1 = Invoke-Sql (Get-Script 'viste') -Write -Force
    $o2 = Invoke-Sql (Lab-Script 'viste' $labDb 'ks_taikun') -Write -Force
    $o3 = Invoke-Sql (Lab-Script 'rollback' $labDb $acct) -Write -Force
    Check ($o1.Contains($stop) -and $o2.Contains($stop) -and $o3.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and (Get-Value (Invoke-Sql $statoSql) 's_stato') -eq $stato0) 'L01 database, account o conferma sbagliati, in --force: STOP e nessuna scrittura'
    Check ((Invoke-Sql (Lab-Script 'preflight' $labDb $acct)).Contains('VALORE_MAGAZZINO_DB_PREFLIGHT_OK')) 'L02 preflight OK'
    $col0 = Get-Value (Invoke-Sql $colonne) 's_col'
    [void](Invoke-Sql 'CREATE TABLE ks_vm_prima AS SELECT * FROM valoremagazzino;' -Write)
    # partenza reale di taikun: le due viste dei blocchi 1A, gia eseguiti dal PO il 24/12/2026
    [void](Invoke-Sql 'CREATE OR REPLACE VIEW valoremagazzino AS SELECT a.Codice AS Codice, a.Ean AS Ean, a.Descrizione1 AS Descrizione1, a.Abilitato AS Abilitato, a.MarcheId AS Marcheid, a.SettoriId AS Settoriid, a.CategorieId AS CategorieId, a.TipologieId AS Tipologieid, a.GruppiId AS GruppiId, a.SottoGruppiId AS SottogruppiId, g.Giacenza AS Giacenza, IFNULL(c.CostoMedio, 0) AS CostoMedio, IFNULL(c.UltimoCosto, 0) AS UltimoCosto, IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) AS CostoValorizzazione, c.DataCalcolo AS DataCalcolo, CASE WHEN g.Giacenza * IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) <= 0 THEN 0 ELSE g.Giacenza * IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) END AS TotaleMagazzino FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id LEFT JOIN articoli_costi c ON c.ArticoliId = a.id WHERE g.Giacenza > 0; CREATE OR REPLACE VIEW valoremagazzinotc AS SELECT v.Sku AS Codice, v.Barcode AS Ean, a.Descrizione1 AS Descrizione1, a.Abilitato AS Abilitato, a.MarcheId AS Marcheid, a.SettoriId AS Settoriid, a.CategorieId AS CategorieId, a.TipologieId AS Tipologieid, a.GruppiId AS GruppiId, a.SottoGruppiId AS SottogruppiId, SUM(v.Giacenza) AS Giacenza, IFNULL(c.CostoMedio, 0) AS CostoMedio, IFNULL(c.UltimoCosto, 0) AS UltimoCosto, IFNULL(c.CostoValorizzazione, IF(MAX(a.PrezzoAcquisto) > 0, ROUND(CAST(MAX(a.PrezzoAcquisto) AS DECIMAL(20,8)), 5), 0)) AS CostoValorizzazione, c.DataCalcolo AS DataCalcolo, CASE WHEN SUM(v.Giacenza) * IFNULL(c.CostoValorizzazione, IF(MAX(a.PrezzoAcquisto) > 0, ROUND(CAST(MAX(a.PrezzoAcquisto) AS DECIMAL(20,8)), 5), 0)) <= 0 THEN 0 ELSE SUM(v.Giacenza) * IFNULL(c.CostoValorizzazione, IF(MAX(a.PrezzoAcquisto) > 0, ROUND(CAST(MAX(a.PrezzoAcquisto) AS DECIMAL(20,8)), 5), 0)) END AS TotaleMagazzino FROM articoli a LEFT JOIN articoli_giacenze g ON a.id = g.ArticoliId LEFT JOIN articoli_costi c ON a.id = c.ArticoliId LEFT JOIN varticoli_tagliacolore_giacenza v ON a.id = v.ArticoliId WHERE g.MagazziniId = 1 GROUP BY v.Sku, v.Barcode, a.Descrizione1, a.Abilitato, a.MarcheId, a.SettoriId, a.CategorieId, a.TipologieId, a.GruppiId, a.SottoGruppiId, c.CostoMedio, c.UltimoCosto, c.CostoValorizzazione, c.DataCalcolo;' -Write)
    $o0 = Invoke-Sql (Lab-Script 'preflight' $labDb $acct)
    Check ($o0.Contains('VALORE_MAGAZZINO_DB_PREFLIGHT_OK') -and $o0.Contains('INTERMEDIA') -and -not (Invoke-Sql (Lab-Script 'verify' $labDb $acct)).Contains('VERIFY_OK')) 'L02b si parte anche dalle viste 1A; il verify le riconosce come non aggiornate'
    $o = Invoke-Sql (Lab-Script 'viste' $labDb $acct) -Write
    $o2 = Invoke-Sql (Lab-Script 'viste' $labDb $acct) -Write
    $o3 = Invoke-Sql (Lab-Script 'verify' $labDb $acct)
    Check ($o.Contains('VALORE_MAGAZZINO_DB_VISTE_OK') -and $o2.Contains('VALORE_MAGAZZINO_DB_VISTE_OK') -and $o3.Contains('VALORE_MAGAZZINO_DB_VERIFY_OK')) 'L03 viste, ripetute, e verify OK'
    Check ($col0.Length -gt 100 -and $col0 -eq (Get-Value (Invoke-Sql $colonne) 's_col')) 'C01 stesse colonne, ordine e tipi'
    $o = Invoke-Sql $prova -Write
    $got = Get-Value $o 't_vista'
    Check ($got -eq $attesi) 'C02 senza riga di costo il prezzo della scheda, altrimenti il costo; niente prezzo = zero; prezzo negativo ignorato'
    if ($got -ne $attesi) { Write-Host ('       attesi ' + $attesi); Write-Host ('       letti  ' + $got) }
    $got = Get-Value $o 't_tc'
    Check ($got -eq $attesiTc) 'C03 taglie e colori: ogni riga di giacenza una volta sola, tutti i magazzini, stessa regola del costo'
    if ($got -ne $attesiTc) { Write-Host ('       attesi ' + $attesiTc); Write-Host ('       letti  ' + $got) }
    $o = Invoke-Sql $confronto
    $got = ((@($o -split "`n") | Where-Object { $_ -match '^\d+\|\d+\|\d+\|' }) -join '').Trim()
    Write-Host ('  ...  ' + $got)
    Check ($got -like '0|0|0|1|1|1|0*') 'C04 tutte le righe delle due viste: stesse righe e colonne, invariate quelle col costo, totale uguale al calcolo indipendente; senza varianti le due viste sono identiche'
} catch {
    Write-Host ('  FAIL prova interrotta: ' + $_.Exception.Message); $fails.Add('prova interrotta')
} finally {
    $o = Invoke-Sql $rbk -Write
    Check ($o.Contains('VALORE_MAGAZZINO_DB_ROLLBACK_OK') -and $o.Contains('INTERMEDIA')) 'B01 rollback OK: torna alle viste 1A'
    [void](Invoke-Sql ('CREATE OR REPLACE VIEW valoremagazzino AS ' + $testo0['valoremagazzino'] + '; CREATE OR REPLACE VIEW valoremagazzinotc AS ' + $testo0['valoremagazzinotc'] + ';') -Write)
    [void](Invoke-Sql ("DROP TABLE IF EXISTS ks_vm_prima;`nALTER TABLE articoli AUTO_INCREMENT = " + $auto.Groups[1].Value + ";`nALTER TABLE articoli_giacenze AUTO_INCREMENT = " + $auto.Groups[2].Value + ";`nALTER TABLE articoli_tagliecolori AUTO_INCREMENT = " + $auto.Groups[3].Value + ";") -Write)
    $stato1 = Get-Value (Invoke-Sql $statoSql) 's_stato'
    Check ($stato1 -eq $stato0) 'Z01 LAB identico a prima'
    if ($stato1 -ne $stato0) { Write-Host ('       prima ' + $stato0); Write-Host ('       dopo  ' + $stato1) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fails.Count -gt 0) { Write-Host ('VALORE_MAGAZZINO_DB FAIL: ' + $fails.Count); exit 1 }
Write-Host 'VALORE_MAGAZZINO_DB PASS'
exit 0
