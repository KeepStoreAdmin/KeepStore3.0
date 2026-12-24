[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [string]$DocPath = '', [switch]$LabAnyway, [string]$SitePath = '', [string]$GestionaleBin = '')

# GESTIONALE-UTENTI-DB-1B, corretto da GESTIONALE-UTENTI-DB-1C. Database dell'anagrafica internazionale di clienti e fornitori SENZA tabelle nuove: tre colonne in
# coda alle tabelle esistenti (utenti.Lingua, utenti.Eori, utentiindirizzi.Sospesa), sei colonne allargate (partita IVA 20,
# CAP delle sedi 10, zona 100, IBAN 34), dieci routine (le nove di salvataggio piu utente) con i parametri delle colonne nuove
# nella stessa posizione delle colonne, perche il gestionale installato passa i valori nell'ordine delle colonne.
# (A) script del documento docs/UTENTI_INTERNAZIONALI_DB_SCRIPTS.md e sorgente della registrazione del sito: regole statiche; mutanti.
# (B) LAB MySQL 8.4 (parametri sostituiti con LAB e ks_claude_lab): parametri sbagliati in --force = nessuna scrittura; forward,
#     stato a meta, routine, verify; il salvataggio del gestionale installato imitato da Tools/UtentiInternazionaliGestionaleHarness.vb
#     (registro riscritto come all'avvio, registro vecchio, stato a meta); la registrazione del sito con i parametri letti dal
#     sorgente (Tools/UtentiInternazionaliSitoHarness.vb) sulle routine di oggi e su quelle nuove; misure nuove e oltre misura;
#     ripresa a meta, oggetti estranei, rollback rifiutato e rollback con conferma identico alla partenza.
#     1C: ogni routine deve restare nel modo SQL che ha su taikun (le due dei documenti rigorose, le altre otto no). Il LAB,
#     caricato dal backup, le ha tutte nello stesso modo: la prova legge le dieci routine dal LAB, mette le due dei documenti
#     nel modo di taikun, esegue il ciclo e alla fine rimette le dieci routine lette (ripristino che non usa il documento in prova).
#     Le prove di salvataggio stanno in transazioni annullate. Se il LAB ha gia lo schema applicato il ciclo forward/rollback si
#     salta. Il LAB e condiviso: si cercano solo le righe di questa prova.
# -DocPath, -SitePath e -LabAnyway servono alle mutazioni eseguite sul LAB (documento o sorgente alternativi).
# -GestionaleBin: cartella con la libreria MySql.Data del gestionale (9.7.0); senza, si usa quella del sito (Bin).
# Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\UTENTI_INTERNAZIONALI_DB_SCRIPTS.md' }
$sitePath = if ($SitePath) { $SitePath } else { Join-Path $root 'registrazione.aspx.vb' }
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'UTENTI_INTERNAZIONALI_DB FAIL: documento degli script assente'; exit 1 }
if (-not (Test-Path -LiteralPath $sitePath)) { Write-Host 'UTENTI_INTERNAZIONALI_DB FAIL: sorgente della registrazione assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$site = [IO.File]::ReadAllText($sitePath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$conf = 'COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1'
$rw = "'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');"
$run = "`nPREPARE ks_st FROM @ks_s;`nEXECUTE ks_st;"
$lockOk = 'SET @ks_s = IF(' + $guard + ', ' + $rw
$lockPre = 'SET @ks_s = IF(' + $guard + ' AND @ks_pre = 1, ' + $rw
$lockConf = 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', ' + $rw
$lockConfPre = 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ' AND @ks_pre = 1, ' + $rw
$confFold = "SET @ks_conf = IF(COALESCE(@KeepStoreConfirmUtentiInternazionaliRilascio, 0) = 1, 1, 0);`nSET @ks_pre = IF(@ks_pre = 1 AND @ks_conf = 1, 1, 0);`n"
$names = @('preflight', 'forward', 'routine', 'verify', 'rollback')
$ten = @('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente')
$tenRx = ($ten -join '|')
$cs = ' CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci'
# modo SQL di ogni routine su taikun (preflight del 24/12/2026): dentro il corpo vale il modo con cui la routine e stata creata
$modeLax = 'NO_AUTO_VALUE_ON_ZERO'
$modeStrict = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION'
function Get-Mode([string]$n) { if ($n -ceq 'Newdocumenti' -or $n -ceq 'Moddocumenti') { return $modeStrict } else { return $modeLax } }
function Test-Modes([string]$t, [int]$extra) {
    # ogni routine: SET del SUO modo, poi DROP, poi CREATE; nessun altro SET del modo oltre a quelli previsti
    if ([regex]::Matches($t, "(?m)^SET SESSION sql_mode = '").Count -ne (10 + $extra)) { return $false }
    foreach ($n in $ten) { if (-not $t.Contains("SET SESSION sql_mode = '" + (Get-Mode $n) + "';`nDROP PROCEDURE IF EXISTS " + $n + ";`nDELIMITER `$`$`nCREATE PROCEDURE " + $n + '(')) { return $false } }
    return $true
}
# colonne allargate: tabella, colonna, misura di prima, misura nuova, coda della definizione nel testo SQL, clausola dell'ALTER in avanti
$cols = @(@('utenti', 'Piva', 12, 20, ' NULL DEFAULT NULL', ', ALGORITHM=INPLACE, LOCK=NONE'), @('documenti', 'Piva', 11, 20, ' NULL DEFAULT NULL', ', ALGORITHM=INPLACE, LOCK=NONE'),
    @('utenticontabili', 'Iban', 27, 34, ' NULL DEFAULT NULL', ', ALGORITHM=INPLACE, LOCK=NONE'), @('utentiindirizzi', 'CapA', 7, 10, ' NULL DEFAULT NULL', ', ALGORITHM=INPLACE, LOCK=NONE'),
    @('documentidestinazioni', 'CapA', 7, 10, ' NULL DEFAULT NULL', ', ALGORITHM=INPLACE, LOCK=NONE'), @('utentiindirizzi', 'Zona', 50, 100, " NULL DEFAULT ''''", ''))
# colonne nuove, in coda: tabella, colonna, definizione, colonna precedente
$added = @(@('utenti', 'Lingua', ('varchar(5)' + $cs + ' NULL DEFAULT NULL'), 'Esigibilita'), @('utenti', 'Eori', ('varchar(17)' + $cs + ' NULL DEFAULT NULL'), 'Lingua'), @('utentiindirizzi', 'Sospesa', 'int NOT NULL DEFAULT 0', 'NazioneA'))
# parametri che cambiano misura: routine, parametro, prima, dopo
$wider = @(@('ControllaUtente', 'pPiva', 11, 20), @('ControllaUtente', 'pCodiceFiscale', 16, 20), @('Newutenti', 'parPiva', 12, 20), @('Modutenti', 'parPiva', 12, 20),
    @('Newutentiindirizzi', 'parCapA', 7, 10), @('Modutentiindirizzi', 'parCapA', 7, 10), @('Newutentiindirizzi', 'parZona', 50, 100), @('Modutentiindirizzi', 'parZona', 50, 100),
    @('Newutenticontabili', 'parIban', 27, 34), @('Modutenticontabili', 'parIban', 27, 34), @('Newdocumenti', 'parPiva', 11, 20), @('Moddocumenti', 'parPiva', 11, 20))
# parametri nuovi: routine -> @(parametro davanti al quale stanno, elenco "nome tipo")
$newPar = @{ 'Newutenti' = @('parRetVal', @('parLingua varchar(5)', 'parEori varchar(17)')); 'Modutenti' = @('parId', @('parLingua varchar(5)', 'parEori varchar(17)'));
    'Newutentiindirizzi' = @('parRetVal', @('parSospesa int')); 'Modutentiindirizzi' = @('parId', @('parSospesa int')) }
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261224_UTENTI_INTERNAZIONALI_DB_1C_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}
function Get-Sha([string]$s) {
    $h = [Security.Cryptography.SHA256]::Create()
    try { return (-join ($h.ComputeHash($utf8.GetBytes($s)) | ForEach-Object { $_.ToString('x2') })) } finally { $h.Dispose() }
}
function Get-Blocks([string]$s) {
    # nome -> @{ Head = resto della riga CREATE; Body = corpo da BEGIN a END; At = posizione nel testo }
    $r = @{}
    foreach ($m in [regex]::Matches($s, '(?m)^DELIMITER \$\$\nCREATE PROCEDURE (\w+)([^\n]*)\n((?:[^\n]*\n)*?)END\$\$\nDELIMITER ;$')) {
        $r[$m.Groups[1].Value] = @{ Head = $m.Groups[2].Value; Body = ($m.Groups[3].Value + 'END'); At = $m.Index }
    }
    return $r
}
function Get-Params([string]$head) {
    # '(IN a int, OUT b int)' -> elenco di @{Mode; Name; Type; Text}; $null se una voce non e nella forma attesa
    $inner = $head.Trim()
    if (-not ($inner.StartsWith('(') -and $inner.EndsWith(')'))) { return $null }
    $list = @()
    foreach ($p in ($inner.Substring(1, $inner.Length - 2) -split ', ')) {
        $m = [regex]::Match($p, '^(IN|OUT) (\w+) ([a-z]+(?:\(\d+(?:,\d+)?\))?)( CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci)?$')
        if (-not $m.Success) { return $null }
        $list += @{ Mode = $m.Groups[1].Value; Name = $m.Groups[2].Value; Type = $m.Groups[3].Value; Text = $m.Groups[4].Success }
    }
    return ,$list
}
function Get-StateBlock([string]$s) {
    $a = $s.IndexOf('SET SESSION group_concat_max_len = 1000000;')
    $b = $s.IndexOf('SET @ks_pre = IF(@ks_verok = 1')
    if ($a -lt 0 -or $b -lt $a) { return '' }
    $e = $s.IndexOf("`n", $b)
    return $s.Substring($a, $e - $a)
}
function Get-Names([string]$t) {
    $l = New-Object Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($t, 'AddWithValue\("\?(\w+)"')) { if (-not $l.Contains($m.Groups[1].Value)) { $l.Add($m.Groups[1].Value) } }
    return $l.ToArray()
}
function Get-SiteCalls([string]$src) {
    # i nomi dei parametri che la registrazione passa, nell'ordine del sorgente: Newutenti, e i due rami di Newutentiindirizzi
    $code = (@(($src -replace '\r\n', "`n") -split "`n" | Where-Object { -not $_.TrimStart().StartsWith("'") }) -join "`n")
    $a = $code.IndexOf('cmd.CommandText = "Newutenti"'); if ($a -lt 0) { return $null }
    $b = $code.IndexOf('cmd.ExecuteNonQuery()', $a); if ($b -lt 0) { return $null }
    $c = $code.IndexOf('cmd.CommandText = "Newutentiindirizzi"'); if ($c -lt 0) { return $null }
    $d = $code.IndexOf('cmd.ExecuteNonQuery()', $c); if ($d -lt 0) { return $null }
    $blk = $code.Substring($c, $d - $c)
    $i1 = $blk.IndexOf('AddWithValue("?parUtenteId"'); if ($i1 -lt 0) { return $null }
    $i2 = $blk.IndexOf('AddWithValue("?parUtenteId"', $i1 + 1); if ($i2 -lt 0) { return $null }
    $i3 = $blk.LastIndexOf('End If'); if ($i3 -lt $i2) { return $null }
    $tail = @(Get-Names $blk.Substring($i3))
    $s1 = @(Get-Names $blk.Substring($i1, $i2 - $i1)); $s2 = @(Get-Names $blk.Substring($i2, $i3 - $i2))
    return @{ Cliente = @(Get-Names $code.Substring($a, $b - $a)); Sede1 = @($s1 + $tail); Sede2 = @($s2 + $tail); Tail = $tail; NewBlock = $code.Substring($a, $b - $a); SedeTail = $blk.Substring($i3) }
}

# ---------------------------------------------------------------- (A) statico
function Test-Static([string]$d, [string]$src, [switch]$Quiet) {
    $fails = New-Object Collections.Generic.List[string]
    function T([bool]$ok, [string]$n) { if (-not $ok) { $fails.Add($n) } }
    $states = @{}
    foreach ($k in $names) {
        $s = Get-Script $d $k
        T ($null -ne $s) ('D01 script ' + $k)
        if ($null -eq $s) { continue }
        T ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';") -and $s.Contains("SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';")) ('D02 parametri ' + $k)
        T ($s.Contains($guard) -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI')) ('D03 controllo ' + $k)
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        T (-not ($code -match '(?i)CREATE\s+DEFINER|\bDEFINER\s*=\s*[`''"]|SQL\s+SECURITY|(^|\n)\s*USE\s|\bTRIGGER\b|CREATE TABLE (?!keepstore_prova_utenti )')) ('D04 niente DEFINER ne SQL SECURITY nella creazione, niente USE, trigger, tabelle nuove ' + $k)
        T (-not ($s -match '[^\x00-\x7F]') -and -not ($s -match '[ \t]+\n') -and -not $s.Contains("`t")) ('D05 solo ASCII, niente tabulazioni ne spazi finali ' + $k)
        $states[$k] = Get-StateBlock $s
        T ($states[$k].Length -gt 1000) ('D06 blocco dello stato presente ' + $k)
        $inBody = $false
        foreach ($line in ($code -split "`n")) {
            if ($line -eq 'DELIMITER $$') { $inBody = $true; if ($k -ne 'routine' -and $k -ne 'rollback') { $fails.Add('D07 corpo di routine fuori dai blocchi routine e rollback ' + $k) }; continue }
            if ($line -eq 'DELIMITER ;') { $inBody = $false; continue }
            if ($inBody) { continue }
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE|CALL)\s') {
                $allowed = (($k -eq 'routine' -or $k -eq 'rollback') -and $line -cmatch ('^DROP PROCEDURE IF EXISTS (' + $tenRx + ');$'))
                if (-not $allowed) { $fails.Add('D08 scrittura fuori da PREPARE ' + $k) }
            }
            if ($line -match "'(ALTER TABLE|CREATE TABLE|DROP TABLE|DELETE FROM|INSERT INTO|UPDATE) ") {
                $prefix = if ($k -eq 'rollback') { 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', IF(@ks_pre = 1, IF(' } else { 'SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, IF(' }
                $prefix2 = $prefix.Substring(0, $prefix.Length - 3) + "'"
                if (-not ($line.StartsWith($prefix) -or $line.StartsWith($prefix2))) { $fails.Add('D09 scrittura senza controllo ' + $k) }
                if ($k -eq 'preflight' -or $k -eq 'verify' -or $k -eq 'routine') { $fails.Add('D10 scrittura di tabelle in un blocco che non ne prevede ' + $k) }
            }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not $s.Contains('READ WRITE') -and -not $s.Contains('DELIMITER')) ('D11 la sola lettura non tocca la sessione ' + $k) }
    }
    if ($states.Count -eq 5) { T (@($states.Values | Select-Object -Unique).Count -eq 1) 'D12 blocco dello stato identico nei cinque script' }

    $f = Get-Script $d 'forward'; $r = Get-Script $d 'routine'; $v = Get-Script $d 'verify'; $b = Get-Script $d 'rollback'
    $allNew = '@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1'
    $st = if ($states.ContainsKey('forward')) { $states['forward'] } else { '' }
    T ($st.Contains("'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE'))") -and $st.Contains('@ks_priv = 9 AND') -and $st.Contains('@ks_ord1 = 1 AND @ks_ord2 = 1') -and $st.Contains('@ks_x1 = @ks_a1 AND @ks_x2 = @ks_a2 AND @ks_x3 = @ks_a3') -and $st.Contains('(@ks_rp = 10 OR (' + $allNew + ')) AND @ks_ro + @ks_rn = @ks_rp') -and $st.Contains('r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME)') -and
       ($st -match "SET @ks_ord1 = IF\(\(SELECT SHA2\(GROUP_CONCAT\(LOWER\(c\.COLUMN_NAME\) ORDER BY c\.ORDINAL_POSITION SEPARATOR ','\), 256\) FROM information_schema\.COLUMNS c WHERE c\.TABLE_SCHEMA = DATABASE\(\) AND c\.TABLE_NAME = 'utenti'\) IN \('[0-9a-f]{64}'(, '[0-9a-f]{64}')+\), 1, 0\);") -and
       ($st -match "SET @ks_ord2 = IF\(\(SELECT SHA2\([^\n]*AND c\.TABLE_NAME = 'utentiindirizzi'\) IN \('[0-9a-f]{64}'(, '[0-9a-f]{64}')+\), 1, 0\);")) 'S01 stato: privilegi, ordine delle colonne delle due tabelle, colonne nuove assenti o giuste, routine di partenza o nuove'
    T ([regex]::Matches($st, [regex]::Escape("SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(")).Count -eq 3 -and [regex]::Matches($st, 'SHA2\(CONCAT_WS\(').Count -eq 3) 'S02 impronta di ogni routine: modo SQL, tipo di sicurezza, parametri (partenza, corpo non leggibile, nuove)'
    $pfs = Get-Script $d 'preflight'
    if ($null -ne $pfs) {
        T ($pfs.Contains("IF(r.ROUTINE_NAME IN ('Moddocumenti', 'Newdocumenti'), '" + $modeStrict + "', '" + $modeLax + "') AS BINARY), 1, 0) AS ModoOk") -and $pfs.Contains('r.SECURITY_TYPE AS Sicurezza') -and $pfs.Contains("'DIVERSA')) AS Riconosciuta")) 'P01 preflight: per ogni routine dice se modo e sicurezza sono quelli attesi e se e riconosciuta'
    }
    if ($null -ne $f) {
        $firstTrial = $f.IndexOf("'DROP TABLE IF EXISTS keepstore_prova_utenti'")
        $firstReal = $f.IndexOf("'ALTER TABLE utenti ADD COLUMN Lingua ")
        $p1 = $f.IndexOf($lockPre + $run)
        T ($f.Contains($lockOk + $run) -and $p1 -ge 0 -and $firstTrial -gt $p1) 'F01 sessione bloccata prima della prima scrittura'
        $lwt = $f.IndexOf('SET SESSION lock_wait_timeout = 10;')
        T ($lwt -ge 0 -and $firstTrial -gt $lwt) 'F02 lock_wait_timeout prima della prima scrittura'
        $gate = $f.IndexOf('SET @ks_pre = IF(@ks_pre = 1 AND COALESCE(@ks_prova, 0) = 1, 1, 0);')
        $p2 = if ($gate -ge 0) { $f.IndexOf($lockPre + $run, $gate) } else { -1 }
        $iClean = $f.LastIndexOf("'DROP TABLE IF EXISTS keepstore_prova_utenti'")
        T ($firstTrial -ge 0 -and $iClean -gt $firstTrial -and $gate -gt $iClean -and $p2 -gt $gate -and $firstReal -gt $p2 -and $f.Contains('KEEPSTORE_STOP_PERMESSI_NON_SUFFICIENTI') -and $f.Contains("ALTER TABLE keepstore_prova_utenti ADD COLUMN ") -and $f.Contains("ALTER TABLE keepstore_prova_utenti MODIFY COLUMN ")) 'F03 prova dei permessi (aggiungere e allargare una colonna) prima degli oggetti veri, poi sessione bloccata sul risultato'
        $addOk = $true; $i = 1
        foreach ($c in $added) {
            if (-not $f.Contains('IF(@ks_x' + $i + " = 0, 'ALTER TABLE " + $c[0] + ' ADD COLUMN ' + $c[1] + ' ' + $c[2] + ' AFTER ' + $c[3] + "', ")) { $addOk = $false }
            $i++
        }
        T ($addOk -and [regex]::Matches($f, "'ALTER TABLE (?!keepstore_prova_utenti )\w+ ADD COLUMN ").Count -eq 3) 'F04 tre colonne nuove, ognuna DOPO l ultima colonna di oggi, testo in utf8mb4'
        $modOk = $true; $i = 1
        foreach ($c in $cols) {
            if (-not $f.Contains('IF(@ks_o' + $i + " = 1, 'ALTER TABLE " + $c[0] + ' MODIFY COLUMN ' + $c[1] + ' varchar(' + $c[3] + ')' + $cs + $c[4] + $c[5] + "', ")) { $modOk = $false }
            $i++
        }
        T ($modOk -and [regex]::Matches($f, "'ALTER TABLE (?!keepstore_prova_utenti )\w+ MODIFY COLUMN ").Count -eq 6 -and [regex]::Matches($f, "(?m)^SET @ks_s = [^\n]*'ALTER TABLE (?!keepstore_prova_utenti )[^\n]*ALGORITHM=INPLACE, LOCK=NONE'").Count -eq 5) 'F05 sei colonne allargate: definizione completa; Zona senza INPLACE (MySQL la rifiuta, errore 1846)'
        T ($f -match ("IF\(.*@ks_pre = 1 AND " + [regex]::Escape($allNew) + ", 'UTENTI_INTERNAZIONALI_DB_FORWARD_OK'")) 'F06 esito del forward da una verifica'
        $iConf = $f.IndexOf($confFold)
        T ($iConf -gt 0 -and $iConf -lt $p1 -and $f.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and $f -match ("IF\(" + [regex]::Escape($guard) + " AND @ks_conf = 1 AND @ks_pre = 1 AND ")) 'F07 forward: senza la conferma di rilascio la sessione resta in sola lettura e l esito non e OK'
    }
    $newB = @{}; $oldB = @{}
    if ($null -ne $r) { $newB = Get-Blocks $r }
    if ($null -ne $b) { $oldB = Get-Blocks $b }
    if ($null -ne $r) {
        $firstDrop = $r.IndexOf('DROP PROCEDURE IF EXISTS')
        $gate = $r.IndexOf('SET @ks_pre = IF(@ks_pre = 1 AND ' + $allNew + ', 1, 0);')
        $p = if ($gate -ge 0) { $r.IndexOf($lockPre + $run, $gate) } else { -1 }
        T ($r.Contains($lockOk + $run) -and $gate -ge 0 -and $p -gt $gate -and $firstDrop -gt $p) 'R01 sessione bloccata prima delle routine, che partono solo a colonne complete'
        $iSave = $r.IndexOf('SET @ks_sql_mode_prima = @@session.sql_mode;')
        $iBack = $r.IndexOf('SET SESSION sql_mode = @ks_sql_mode_prima;')
        T ($iSave -gt $p -and $iSave -lt $firstDrop -and $iBack -gt $r.LastIndexOf('DELIMITER ;') -and (Test-Modes $r 0)) 'R02 ogni routine ricreata con il SUO modo SQL (documenti rigoroso, le altre otto come oggi); modo della sessione rimesso dopo'
        T ($newB.Count -eq 10 -and $oldB.Count -eq 10 -and [regex]::Matches($r, '(?m)^DROP PROCEDURE IF EXISTS ').Count -eq 10) 'R03 dieci routine, ognuna con il suo DROP'
        $sigOk = $true; $csOk = $true; $wideOk = $true; $fpOk = $true
        foreach ($n in $ten) {
            if (-not $newB.ContainsKey($n) -or -not $oldB.ContainsKey($n)) { $sigOk = $false; continue }
            $pn = Get-Params $newB[$n].Head; $po = Get-Params $oldB[$n].Head
            if ($null -eq $pn -or $null -eq $po) { $sigOk = $false; continue }
            # i parametri attesi: quelli di prima, con i nuovi inseriti subito davanti a parId / parRetVal
            $exp = New-Object Collections.Generic.List[string]
            foreach ($x in $po) {
                if ($newPar.ContainsKey($n) -and $x.Name -ceq $newPar[$n][0]) { foreach ($e in $newPar[$n][1]) { $exp.Add('IN ' + $e) } }
                $w = $null
                foreach ($y in $wider) { if ($y[0] -eq $n -and $y[1] -ceq $x.Name) { $w = $y } }
                if ($null -ne $w) { if ($x.Type -cne ('varchar(' + $w[2] + ')')) { $wideOk = $false }; $exp.Add($x.Mode + ' ' + $x.Name + ' varchar(' + $w[3] + ')') } else { $exp.Add($x.Mode + ' ' + $x.Name + ' ' + $x.Type) }
                if ($x.Text) { $csOk = $false }
            }
            $got = @($pn | ForEach-Object { $_.Mode + ' ' + $_.Name + ' ' + $_.Type })
            if (($got -join ',') -cne (@($exp) -join ',')) { $sigOk = $false }
            foreach ($x in $pn) { if (($x.Type -match '^(varchar|text|char|longtext|mediumtext|tinytext)') -ne $x.Text) { $csOk = $false } }
            $sn = Get-Sha ((Get-Mode $n) + '|DEFINER|' + (@($pn | ForEach-Object { $_.Mode + ' ' + $_.Name + ' ' + $_.Type + ' ' + $(if ($_.Text) { 'utf8mb4_0900_ai_ci' } else { '-' }) }) -join ','))
            $bn = Get-Sha ($newB[$n].Body -replace '\s+', '')
            if (-not $st.Contains("'" + $n + '|' + $sn + '|' + $bn + "'")) { $fpOk = $false }
            # di partenza: valgono il corpo letto, quello senza commenti (lo strumento che salva il database puo toglierli) e il corpo non leggibile
            $bo = Get-Sha ($oldB[$n].Body -replace '\s+', '')
            if (-not ($st -match ("'" + $n + "\|[0-9a-f]{64}\|" + $bo + "'")) -or -not ($st -match ("'" + $n + "\|[0-9a-f]{64}\|nascosto'"))) { $fpOk = $false }
            if ($newB[$n].Body -match '/\*|(^|\s)-- |#') { $fpOk = $false }
        }
        T $sigOk 'R04 parametri: quelli di oggi, stessi nomi e stesso ordine, con parLingua e parEori (clienti) e parSospesa (sedi) subito davanti a parId / parRetVal'
        T $csOk 'R05 ogni parametro di testo delle routine nuove in utf8mb4 (utf8mb4_0900_ai_ci); quelle di prima senza'
        T $wideOk 'R06 cambiano misura solo i dodici parametri previsti (partita IVA 20, CAP sede 10, zona 100, IBAN 34, codice fiscale 20)'
        T $fpOk 'R07 impronte nello stato uguali a quelle ricalcolate dal testo (routine nuove e di partenza, col corpo non leggibile); corpi nuovi senza commenti'
        T (-not ($r -match '(?i)max\s*\(\s*id\s*\)\s+into') -and [regex]::Matches($r, 'SELECT LAST_INSERT_ID\(\) INTO parRetVal;').Count -eq 4) 'R08 le routine New restituiscono l id appena inserito, mai il piu alto della tabella'
        $bodyOk = ($newB.Count -eq 10)
        $rc = (@($r -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        if ($bodyOk) {
            $bodyOk = (($newB['Newutenti'].Body -replace '\s+', '').Contains('Esigibilita=parEsigibilita,Lingua=parLingua,Eori=parEori;') -and
                ($newB['Modutenti'].Body -replace '\s+', '') -match 'Esigibilita=parEsigibilita,Lingua=parLingua,Eori=parEoriWhereId=parI[dD];' -and
                ($newB['Newutentiindirizzi'].Body -replace '\s+', '').Contains('NazioneA=parNazioneA,Sospesa=IFNULL(parSospesa,0);') -and
                ($newB['Modutentiindirizzi'].Body -replace '\s+', '') -match 'NazioneA=parNazioneA,Sospesa=IFNULL\(parSospesa,0\)WhereId=parI[dD];' -and
                ($newB['utente'].Body -replace '\s+', '') -match ',Esigibilita,Lingua,Eori(FROM|from)utenti' -and
                [regex]::Matches($rc, 'parSospesa').Count -eq 4 -and [regex]::Matches($rc, 'parLingua').Count -eq 4 -and [regex]::Matches($rc, 'parEori').Count -eq 4)
        }
        T $bodyOk 'R09 corpi: Lingua ed Eori scritti e riletti, Sospesa scritta con IFNULL (chi non la passa lascia la sede attiva)'
        $ordOk = ($newB.Count -eq 10 -and $oldB.Count -eq 10)
        if ($ordOk) { foreach ($n in $ten) { if ($n -ne 'utente' -and ($newB[$n].At -gt $newB['utente'].At -or $oldB[$n].At -lt $oldB['utente'].At)) { $ordOk = $false } } }
        T $ordOk 'R10 la routine utente (scheda del cliente) cambia per ultima in avanti e per prima nel ritorno indietro'
        T ($r -match ("IF\(.*@ks_pre = 1 AND " + [regex]::Escape($allNew) + " AND @ks_rn = 10, 'UTENTI_INTERNAZIONALI_DB_ROUTINE_OK'")) 'R11 esito delle routine da una verifica'
        $iConf = $r.IndexOf($confFold)
        T ($iConf -gt $gate -and $iConf -lt $p -and $r.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and $r -match ("IF\(" + [regex]::Escape($guard) + " AND @ks_conf = 1 AND @ks_pre = 1 AND ") -and $r.TrimEnd().EndsWith('SET @KeepStoreConfirmUtentiInternazionaliRilascio = NULL;')) 'R12 routine: senza la conferma di rilascio la sessione resta in sola lettura; la conferma si azzera alla fine'
    }
    if ($null -ne $v) {
        T ($v -match ("IF\(.*@ks_pre = 1 AND " + [regex]::Escape($allNew) + " AND @ks_rn = 10, 'UTENTI_INTERNAZIONALI_DB_VERIFY_OK'") -and $v.Contains('RoutineColRegistroAllineato_su_10')) 'V01 verify: colonne, dieci routine nuove, registro del gestionale confrontato'
    }
    if ($null -ne $b) {
        $firstDrop = $b.IndexOf('DROP PROCEDURE IF EXISTS')
        $gm = [regex]::Match($b, '(?m)^SET @ks_pre = IF\(@ks_pre = 1 AND @ks_lunghi = 0 AND [^\n]*, 1, 0\);$')
        $gate = if ($gm.Success) { $gm.Index } else { -1 }
        $p = if ($gate -ge 0) { $b.IndexOf($lockConfPre + $run, $gate) } else { -1 }
        T ($b.IndexOf($lockConf + $run) -ge 0 -and $gate -gt 0 -and $p -gt $gate -and $firstDrop -gt $p -and -not $b.Contains($lockOk) -and -not $b.Contains($lockPre)) 'B01 rollback: sessione scrivibile solo con la conferma e senza valori che andrebbero persi'
        T ($b.Contains('CHAR_LENGTH(Piva) > 12') -and $b.Contains('CHAR_LENGTH(Piva) > 11') -and $b.Contains('CHAR_LENGTH(Iban) > 27') -and [regex]::Matches($b, 'CHAR_LENGTH\(CapA\) > 7').Count -ge 2 -and $b.Contains('CHAR_LENGTH(Zona) > 50') -and ($b -match 'Lingua') -and ($b -match 'Sospesa <> 0') -and $gm.Success -and ($gm.Value -match 'Lingua|@ks_d1') -and ($gm.Value -match 'Sospesa|@ks_d3')) 'B02 rollback: conta i valori oltre le misure di prima e le colonne nuove compilate'
        $iStrict = $b.IndexOf("SET SESSION sql_mode = 'STRICT_TRANS_TABLES';")
        $firstAlter = $b.IndexOf("'ALTER TABLE ")
        $backOk = ($iStrict -gt 0 -and $firstAlter -gt $iStrict); $i = 1
        foreach ($c in $cols) {
            if (-not $b.Contains('IF(@ks_n' + $i + " = 1, 'ALTER TABLE " + $c[0] + ' MODIFY COLUMN ' + $c[1] + ' varchar(' + $c[2] + ')' + $cs + $c[4] + "', ")) { $backOk = $false }
            $i++
        }
        T $backOk 'B03 rollback: colonne alle misure di prima in modo rigoroso (errore, mai taglio)'
        T (Test-Modes $b 1) 'B05 rollback: ogni routine di prima ricreata con il SUO modo SQL'
        $lastCreate = $b.LastIndexOf('DELIMITER ;')
        $iRo = $b.IndexOf("SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE", [Math]::Max(0, $lastCreate))
        $iGate = $b.IndexOf('SET @ks_pre = IF(@ks_pre = 1 AND @ks_ro = 10, 1, 0);', [Math]::Max(0, $lastCreate))
        $iLock = if ($iGate -ge 0) { $b.IndexOf($lockConfPre + $run, $iGate) } else { -1 }
        T ($lastCreate -gt 0 -and $iRo -gt $lastCreate -and $iGate -gt $iRo -and $iLock -gt $iGate -and $firstAlter -gt $iLock) 'B06 rollback: le colonne si restringono solo se tutte e dieci le routine di prima sono tornate (altrimenti sessione in sola lettura)'
        $i3 = $b.IndexOf("IF(@ks_a3 = 1, 'ALTER TABLE utentiindirizzi DROP COLUMN Sospesa', "); $i2 = $b.IndexOf("IF(@ks_a2 = 1, 'ALTER TABLE utenti DROP COLUMN Eori', "); $i1 = $b.IndexOf("IF(@ks_a1 = 1, 'ALTER TABLE utenti DROP COLUMN Lingua', ")
        T ($i3 -gt $firstDrop -and $i2 -gt $i3 -and $i1 -gt $i2 -and [regex]::Matches($b, ' DROP COLUMN ').Count -eq 3 -and [regex]::Matches($b, '(?m)^Select max\(id\) into parRetVal from (utenti|utenticontabili|utentiindirizzi);$').Count -eq 3 -and $b -match "IF\(.*@ks_x1 = 0 AND @ks_x2 = 0 AND @ks_x3 = 0 AND @ks_ro = 10, 'UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK'") 'B04 rollback: routine di prima, poi colonne nuove tolte solo se sono quelle dello script, esito da una verifica'
    }
    # sorgente del sito: la registrazione passa SEMPRE i tre parametri nuovi (ignorati dalle routine di oggi, usati da quelle nuove)
    $calls = Get-SiteCalls $src
    T ($null -ne $calls) 'W01 le due chiamate della registrazione si leggono dal sorgente'
    if ($null -ne $calls) {
        T ($calls.Cliente.Count -eq 39 -and ($calls.Cliente -ccontains 'parLingua') -and ($calls.Cliente -ccontains 'parEori') -and ($calls.Cliente -ccontains 'parRetVal') -and $calls.NewBlock.Contains('cmd.Parameters.AddWithValue("?parLingua", DBNull.Value)') -and $calls.NewBlock.Contains('cmd.Parameters.AddWithValue("?parEori", DBNull.Value)')) 'W02 Newutenti: i 37 parametri di oggi piu parLingua e parEori vuoti'
        T ($calls.Sede1.Count -eq 16 -and $calls.Sede2.Count -eq 16 -and ($calls.Tail -ccontains 'parSospesa') -and ($calls.Tail -ccontains 'parPredefinito') -and $calls.SedeTail.Contains('cmd.Parameters.AddWithValue("?parSospesa", 0)')) 'W03 Newutentiindirizzi: nei due rami i 15 parametri di oggi piu parSospesa = 0'
        T ($src.Contains('cmd.CommandType = CommandType.StoredProcedure') -and -not ($src -match '(?i)CheckParameters')) 'W04 chiamata per nome con CheckParameters predefinito (i parametri in piu sono ignorati dalle routine di oggi)'
    }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
$staticFails = Test-Static $doc $site
if ($staticFails.Count -eq 0) { Write-Host '  ok   script del documento e sorgente della registrazione (regole statiche)' }
if (-not $SkipMutants -and $staticFails.Count -eq 0) {
    $fw = Get-Script $doc 'forward'
    $firstAdd = [regex]::Match($fw, "SET @ks_s = IF\(" + [regex]::Escape($guard) + "[^\n]*'ALTER TABLE utenti ADD COLUMN Lingua [^\n]*").Value
    $mutants = @(
        @{ Id = 'M01 scrittura senza controllo'; Old = $firstAdd; New = $firstAdd.Replace($guard, '1 = 1') },
        @{ Id = 'M02 scritture senza sessione in sola lettura'; Old = ($lockPre + $run).Replace("`n", "`r`n"); New = '' },
        @{ Id = 'M03 colonna nuova non in coda'; Old = "ADD COLUMN Sospesa int NOT NULL DEFAULT 0 AFTER NazioneA'"; New = "ADD COLUMN Sospesa int NOT NULL DEFAULT 0 AFTER CellulareA'" },
        @{ Id = 'M04 colonna nuova senza set di caratteri'; Old = ('ADD COLUMN Eori varchar(17)' + $cs + ' NULL'); New = 'ADD COLUMN Eori varchar(17) NULL' },
        @{ Id = 'M05 max(id) rimesso'; Old = 'SELECT LAST_INSERT_ID() INTO parRetVal;'; New = 'Select max(id) into parRetVal from utenti;' },
        @{ Id = 'M06 parametri nuovi invertiti'; Old = ('IN parLingua varchar(5)' + $cs + ', IN parEori varchar(17)' + $cs + ', IN parId int'); New = ('IN parEori varchar(17)' + $cs + ', IN parLingua varchar(5)' + $cs + ', IN parId int') },
        @{ Id = 'M07 Sospesa senza IFNULL'; Old = 'Sospesa=IFNULL(parSospesa,0);'; New = 'Sospesa=parSospesa;' },
        @{ Id = 'M08 un parametro di testo senza set di caratteri'; Old = ('IN parCapA varchar(10)' + $cs); New = 'IN parCapA varchar(10)' },
        @{ Id = 'M09 rollback non rigoroso'; Old = "SET SESSION sql_mode = 'STRICT_TRANS_TABLES';`r`n"; New = '' },
        @{ Id = 'M10 partita IVA lasciata stretta in una routine'; Old = 'IN pPiva varchar(20)'; New = 'IN pPiva varchar(11)' },
        @{ Id = 'M11 Zona allargata con INPLACE'; Old = ('MODIFY COLUMN Zona varchar(100)' + $cs + " NULL DEFAULT ''''', "); New = ('MODIFY COLUMN Zona varchar(100)' + $cs + " NULL DEFAULT '''', ALGORITHM=INPLACE, LOCK=NONE', ") },
        @{ Id = 'M12 la scheda del cliente cambiata per prima'; Old = 'DROP PROCEDURE IF EXISTS ControllaUtente;'; New = "DROP PROCEDURE IF EXISTS utente;`r`nDELIMITER `$`$`r`nCREATE PROCEDURE utente(IN idUtente int)`r`nBEGIN`r`nSELECT 1;`r`nEND`$`$`r`nDELIMITER ;`r`nDROP PROCEDURE IF EXISTS ControllaUtente;" }
    )
    $mutants += @(
        @{ Id = 'M16 documenti ricreati col modo delle altre routine'; Old = ("SET SESSION sql_mode = '" + $modeStrict + "';`r`nDROP PROCEDURE IF EXISTS Newdocumenti;"); New = ("SET SESSION sql_mode = '" + $modeLax + "';`r`nDROP PROCEDURE IF EXISTS Newdocumenti;") },
        @{ Id = 'M17 modo non impostato davanti a una routine'; Old = ("SET SESSION sql_mode = '" + $modeLax + "';`r`nDROP PROCEDURE IF EXISTS Modutenti;"); New = 'DROP PROCEDURE IF EXISTS Modutenti;' },
        @{ Id = 'M18 modo dei documenti perso nel ritorno indietro'; From = '_rollback.sql'; Old = ("SET SESSION sql_mode = '" + $modeStrict + "';`r`nDROP PROCEDURE IF EXISTS Moddocumenti;"); New = ("SET SESSION sql_mode = '" + $modeLax + "';`r`nDROP PROCEDURE IF EXISTS Moddocumenti;") },
        @{ Id = 'M19 ritorno indietro che restringe le colonne senza guardare le routine'; Old = "SET @ks_pre = IF(@ks_pre = 1 AND @ks_ro = 10, 1, 0);`r`n"; New = '' },
        @{ Id = 'M20 impronta senza il modo SQL'; Old = "SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, "; New = "SHA2(CONCAT_WS('|', r.SECURITY_TYPE, " },
        @{ Id = 'M22 forward senza la conferma di rilascio'; Old = "SET @ks_pre = IF(@ks_pre = 1 AND @ks_conf = 1, 1, 0);`r`n"; New = '' },
        @{ Id = 'M23 routine senza la conferma di rilascio'; From = '_routine.sql'; Old = "SET @ks_pre = IF(@ks_pre = 1 AND @ks_conf = 1, 1, 0);`r`n"; New = '' },
        @{ Id = 'M21 una routine dei clienti resa rigorosa'; Old = ("SET SESSION sql_mode = '" + $modeLax + "';`r`nDROP PROCEDURE IF EXISTS Newutenti;"); New = ("SET SESSION sql_mode = '" + $modeStrict + "';`r`nDROP PROCEDURE IF EXISTS Newutenti;") }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        $from = if ($mu.ContainsKey('From')) { [Math]::Max(0, $doc.IndexOf($mu.From)) } else { 0 }
        if ([string]::IsNullOrEmpty($mu.Old) -or $doc.IndexOf($mu.Old, $from) -lt 0) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        $i = $doc.IndexOf($mu.Old, $from)
        if ((Test-Static ($doc.Substring(0, $i) + $mu.New + $doc.Substring($i + $mu.Old.Length)) $site -Quiet).Count -eq 0) { $survived += $mu.Id }
    }
    $siteMutants = @(
        @{ Id = 'M13 sito senza parSospesa'; Old = 'cmd.Parameters.AddWithValue("?parSospesa", 0)'; New = '' },
        @{ Id = 'M14 sito senza parLingua'; Old = 'cmd.Parameters.AddWithValue("?parLingua", DBNull.Value)'; New = '' },
        @{ Id = 'M15 sito che crea sedi sospese'; Old = 'AddWithValue("?parSospesa", 0)'; New = 'AddWithValue("?parSospesa", 1)' }
    )
    foreach ($mu in $siteMutants) {
        if (-not $site.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        if ((Test-Static $doc ($site.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('UTENTI_INTERNAZIONALI_DB FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + ($mutants.Count + $siteMutants.Count))
}
if ($staticFails.Count -gt 0 -and -not $LabAnyway) { Write-Host 'UTENTI_INTERNAZIONALI_DB FAIL (statico): LAB non eseguito'; exit 1 }
if ($SkipLab) { Write-Host 'UTENTI_INTERNAZIONALI_DB PASS (senza LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) LAB MySQL 8.4
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-utentiint-' + [Guid]::NewGuid().ToString('N'))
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
function Lab-Script([string]$k, [string]$db, [string]$acct, [switch]$NoConf) {
    $s = Get-Script $doc $k
    $s = [regex]::Replace($s, "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $db + "';")
    $s = [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = '" + $acct + "';")
    # forward e routine chiedono la conferma di rilascio, data prima nella stessa sessione
    if (($k -eq 'forward' -or $k -eq 'routine') -and -not $NoConf) { $s = "SET @KeepStoreConfirmUtentiInternazionaliRilascio = 1;`n" + $s } elseif ($k -eq 'forward' -or $k -eq 'routine') { $s = "SET @KeepStoreConfirmUtentiInternazionaliRilascio = NULL;`n" + $s }
    return $s
}
$labDb = 'keepstore_regorder_lab_20261025'
$me = 'ks_claude_lab'
$confSql = "SET @KeepStoreConfirmUtentiInternazionaliRollback = 1;`n"
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'UTENTI_INTERNAZIONALI_DB STOP: LAB non riconosciuto o non 8.4'; exit 1 }

# le due imitazioni (.NET): si compilano una volta; la credenziale del LAB passa solo nell'ambiente del processo figlio
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
if (-not (Test-Path -LiteralPath $vbc) -or -not (Test-Path -LiteralPath $credFile)) { Write-Host 'UTENTI_INTERNAZIONALI_DB STOP: compilatore VB o credenziale del LAB assenti'; exit 1 }
$cfgXml = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
    '<dependentAssembly><assemblyIdentity name="System.Threading.Tasks.Extensions" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.2.4.0" newVersion="4.2.4.0"/></dependentAssembly>' +
    '<dependentAssembly><assemblyIdentity name="System.Buffers" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
    '<dependentAssembly><assemblyIdentity name="System.Memory" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
    '<dependentAssembly><assemblyIdentity name="System.Runtime.CompilerServices.Unsafe" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-6.0.3.0" newVersion="6.0.3.0"/></dependentAssembly>' +
    '<dependentAssembly><assemblyIdentity name="System.Numerics.Vectors" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.1.6.0" newVersion="4.1.6.0"/></dependentAssembly>' +
    '</assemblyBinding></runtime></configuration>'
function Build-Harness([string]$name, [string]$bin) {
    $work = Join-Path $tmp $name
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    Get-ChildItem -LiteralPath $bin -Filter *.dll | Where-Object { $_.Name -match '^(MySql\.Data|Google\.Protobuf|BouncyCastle|System\.|K4os|ZstdSharp|Ubiety|Microsoft\.Bcl)' } | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $work -Force }
    $exe = Join-Path $work ($name + '.exe')
    [IO.File]::WriteAllText($exe + '.config', $cfgXml)
    $build = & $vbc /nologo /target:exe ('/out:' + $exe) ('/reference:' + (Join-Path $work 'MySql.Data.dll')) /reference:System.dll /reference:System.Data.dll /reference:System.Core.dll /reference:System.Xml.dll (Join-Path $root ('Tools\' + $name + '.vb'))
    if ($LASTEXITCODE -ne 0) { $build | ForEach-Object { Write-Host $_ }; return $null }
    return $exe
}
function Run-Harness([string]$exe, [hashtable]$vars) {
    $cred = Import-Clixml -LiteralPath $credFile
    $plain = $cred.GetNetworkCredential().Password
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $exe; $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
    $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
    $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
    $info.EnvironmentVariables['KS_LAB_DB'] = $labDb
    foreach ($k in $vars.Keys) { $info.EnvironmentVariables[$k] = [string]$vars[$k] }
    $p = [Diagnostics.Process]::Start($info)
    $o = $p.StandardOutput.ReadToEnd(); $e = $p.StandardError.ReadToEnd(); $p.WaitForExit()
    if ($plain) { $o = $o.Replace($plain, '<hidden>'); $e = $e.Replace($plain, '<hidden>') }
    $plain = $null; $cred = $null
    return ($o + $(if ($e.Trim()) { "`nstderr: " + $e.Trim() } else { '' }))
}
function Show-Fails([string]$o) {
    foreach ($l in ($o -split "`n")) { $x = $l.Trim(); if ($x -match '^(FAIL|HARNESS_ERROR|stderr|UTENTI_)') { Write-Host ('       ' + $x.Substring(0, [Math]::Min(300, $x.Length))) } }
}
function Gest([string]$registro, [string]$check) { return (Run-Harness $gestExe @{ KS_REGISTRO = $registro; KS_CHECK = $check }) }
function Gest-Ok([string]$o, [string]$registro, [int]$min) {
    $m = [regex]::Match($o, 'UTENTI_GESTIONALE_HARNESS registro=' + $registro + ' OK=(\d+) FAIL=0\s*$')
    if (-not ($m.Success -and [int]$m.Groups[1].Value -ge $min)) { Show-Fails $o; return $false }
    return $true
}
$siteBin = Join-Path $root 'Bin'
$gestBin = if ($GestionaleBin) { $GestionaleBin } else { $siteBin }
$gestExe = Build-Harness 'UtentiInternazionaliGestionaleHarness' $gestBin
$siteExe = Build-Harness 'UtentiInternazionaliSitoHarness' $siteBin
if ($null -eq $gestExe -or $null -eq $siteExe) { Write-Host 'UTENTI_INTERNAZIONALI_DB FAIL: le imitazioni non si compilano'; Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue; exit 1 }
$siteCalls = Get-SiteCalls $site
$siteParams = Join-Path $tmp 'sito-parametri.txt'
if ($null -ne $siteCalls) { [IO.File]::WriteAllText($siteParams, ('Newutenti|' + ($siteCalls.Cliente -join ',') + "`r`nNewutentiindirizzi|" + ($siteCalls.Sede1 -join ',') + "`r`nNewutentiindirizzi|" + ($siteCalls.Sede2 -join ',') + "`r`n"), $utf8) } else { [IO.File]::WriteAllText($siteParams, '', $utf8) }
function Sito { return (Run-Harness $siteExe @{ KS_SITO_PARAMS = $siteParams }) }
function Sito-Ok([string]$o, [int]$min) {
    $m = [regex]::Match($o, 'UTENTI_SITO_HARNESS OK=(\d+) FAIL=0\s*$')
    if (-not ($m.Success -and [int]$m.Groups[1].Value -ge $min)) { Show-Fails $o; return $false }
    return $true
}

$in10 = "'" + ($ten -join "', '") + "'"
$in5 = "'utenti', 'documenti', 'utenticontabili', 'utentiindirizzi', 'documentidestinazioni'"
# stato: 0 colonne nuove, 1 colonne larghe, 2 colonne delle cinque tabelle, 3 routine (corpo senza spazi, firma, modo, proprietario, caratteristiche), 4 dati delle colonne toccate e righe del registro
$stateSql = @"
SET SESSION group_concat_max_len = 4000000;
SELECT CONCAT_WS('|',
  (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Lingua', 'Eori')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa'))),
  (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME IN ('utenti', 'documenti') AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)') OR (TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)') OR (TABLE_NAME IN ('utentiindirizzi', 'documentidestinazioni') AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)') OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(100)'))),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, 'NULL'), COALESCE(COLLATION_NAME, '-'), EXTRA, COLUMN_COMMENT) ORDER BY TABLE_NAME, ORDINAL_POSITION SEPARATOR ';')) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ($in5)),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', r.ROUTINE_NAME, r.ROUTINE_TYPE, r.DEFINER, r.SQL_MODE, r.SECURITY_TYPE, r.IS_DETERMINISTIC, r.SQL_DATA_ACCESS, r.ROUTINE_COMMENT, SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256), (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME)) ORDER BY r.ROUTINE_NAME SEPARATOR ';')) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ($in10)),
  CONCAT_WS(',',
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', Id, COALESCE(Piva, 'N'), COALESCE(Msn, 'N'), COALESCE(Esigibilita, 'N')))), 0)) FROM utenti),
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', id, COALESCE(Piva, 'N')))), 0)) FROM documenti),
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', id, COALESCE(Iban, 'N')))), 0)) FROM utenticontabili),
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', id, COALESCE(CapA, 'N'), COALESCE(Zona, 'N'), COALESCE(NazioneA, 'N'), COALESCE(Predefinito, -1)))), 0)) FROM utentiindirizzi),
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', id, COALESCE(CapA, 'N')))), 0)) FROM documentidestinazioni),
    (SELECT COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(',', NomeStore, NomeParametro) ORDER BY NomeStore, id SEPARATOR ';')), '-') FROM sysparametristored WHERE NomeStore IN ($in10, 'Utente_DatiIndirizzi')))
) AS ksval;
"@
function Get-State { return (Get-Value (Invoke-Sql $stateSql) 'ksval') }
function Get-Part([string]$s, [int]$i) { $p = $s.Split('|'); if ($i -lt $p.Count) { return $p[$i] } else { return '' } }
function Get-Create {
    $o = Invoke-Sql 'SHOW CREATE TABLE utenti; SHOW CREATE TABLE documenti; SHOW CREATE TABLE utenticontabili; SHOW CREATE TABLE utentiindirizzi; SHOW CREATE TABLE documentidestinazioni;'
    return ($o -replace ' AUTO_INCREMENT=\d+', '')
}
# il contratto per posizione: i parametri di ogni routine di salvataggio nell'ordine delle colonne (senza id e DataRegistrazione), poi parId e parRetVal
$orderSql = @"
SET SESSION group_concat_max_len = 4000000;
SELECT CONCAT_WS('/',
  IF((SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND LOWER(COLUMN_NAME) NOT IN ('id', 'dataregistrazione'))
     = (SELECT GROUP_CONCAT(LOWER(SUBSTRING(PARAMETER_NAME, 4)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Newutenti' AND PARAMETER_MODE = 'IN'), 1, 0),
  IF(CONCAT((SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND LOWER(COLUMN_NAME) NOT IN ('id', 'dataregistrazione')), ',id')
     = (SELECT GROUP_CONCAT(LOWER(SUBSTRING(PARAMETER_NAME, 4)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Modutenti' AND PARAMETER_MODE = 'IN'), 1, 0),
  IF((SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND LOWER(COLUMN_NAME) <> 'id')
     = (SELECT GROUP_CONCAT(LOWER(SUBSTRING(PARAMETER_NAME, 4)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Newutentiindirizzi' AND PARAMETER_MODE = 'IN'), 1, 0),
  IF(CONCAT((SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND LOWER(COLUMN_NAME) <> 'id'), ',id')
     = (SELECT GROUP_CONCAT(LOWER(SUBSTRING(PARAMETER_NAME, 4)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Modutentiindirizzi' AND PARAMETER_MODE = 'IN'), 1, 0),
  IF((SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME IN ('Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi') AND p.PARAMETER_MODE = 'OUT' AND LOWER(p.PARAMETER_NAME) = 'parretval' AND p.ORDINAL_POSITION = (SELECT MAX(q.ORDINAL_POSITION) FROM information_schema.PARAMETERS q WHERE q.SPECIFIC_SCHEMA = p.SPECIFIC_SCHEMA AND q.SPECIFIC_NAME = p.SPECIFIC_NAME)) = 4, 1, 0)
) AS ksval;
"@
function Get-Order { return (Get-Value (Invoke-Sql $orderSql) 'ksval') }
function Get-Leftover { return (Get-Value (Invoke-Sql "SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'keepstore\_prova\_utenti%') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND COLUMN_NAME = 'KsProva') + (SELECT COUNT(*) FROM utenti WHERE RagioneSociale LIKE 'ks prova utenti%' OR RagioneSociale LIKE 'KS PROVA UTENTI%' OR Email LIKE 'ks-sito-%@example.invalid') + (SELECT COUNT(*) FROM utentiindirizzi WHERE RagioneSocialeA LIKE 'ks prova sede%' OR RagioneSocialeA LIKE 'KS PROVA UTENTI%') + (SELECT COUNT(*) FROM documenti WHERE Utente = 'ks prova utenti doc') + (SELECT COUNT(*) FROM utenticontabili WHERE Banca = 'ks prova banca') AS ksval;") 'ksval') }

# identita esatta delle dieci routine (modo, sicurezza, proprietario, set di caratteri alla creazione, corpo byte per byte): solo inizio e fine
function Get-Meta { return (Get-Value (Invoke-Sql ("SET SESSION group_concat_max_len = 4000000;`nSELECT MD5(GROUP_CONCAT(CONCAT_WS(',', ROUTINE_NAME, SQL_MODE, SECURITY_TYPE, DEFINER, SQL_DATA_ACCESS, IS_DETERMINISTIC, ROUTINE_COMMENT, CHARACTER_SET_CLIENT, COLLATION_CONNECTION, DATABASE_COLLATION, SHA2(ROUTINE_DEFINITION, 256)) ORDER BY ROUTINE_NAME SEPARATOR ';')) AS ksval FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN (" + $in10 + ');')) 'ksval') }
function Get-Modes {
    $v = Get-Value (Invoke-Sql ("SELECT GROUP_CONCAT(CONCAT(ROUTINE_NAME, '=', IF(SQL_MODE = '" + $modeStrict + "', 'R', IF(SQL_MODE = '" + $modeLax + "', 'L', '?'))) SEPARATOR ',') AS ksval FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN (" + $in10 + ');')) 'ksval'
    return ((@($v -split ',' | Sort-Object)) -join ',')
}
$modesTaikun = ((@($ten | ForEach-Object { $_ + '=' + $(if ((Get-Mode $_) -eq $modeStrict) { 'R' } else { 'L' }) } | Sort-Object)) -join ',')
# le dieci routine come sono sul LAB, lette dal LAB (non dal documento in prova): servono a preparare i modi e a rimettere tutto alla fine
function Get-LabRoutines {
    $o = Invoke-Sql ("SET SESSION group_concat_max_len = 4000000;`nSELECT CONCAT_WS('|', 'KSR', r.ROUTINE_NAME, r.SQL_MODE, r.CHARACTER_SET_CLIENT, r.COLLATION_CONNECTION, CONCAT_WS(',', r.ROUTINE_TYPE, r.SECURITY_TYPE, r.SQL_DATA_ACCESS, r.IS_DETERMINISTIC, CHAR_LENGTH(r.ROUTINE_COMMENT)), (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ', ') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0), HEX(r.ROUTINE_DEFINITION)) AS riga FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN (" + $in10 + ');')
    $r = @{}
    foreach ($l in ($o -split "`n")) {
        $x = $l.Trim().Split('|')
        if ($x.Count -ne 8 -or $x[0] -ne 'KSR') { continue }
        if ($x[5] -ne 'PROCEDURE,DEFINER,CONTAINS SQL,NO,0' -or $x[7] -notmatch '^([0-9A-F]{2})+$' -or $x[6] -notmatch '^[A-Za-z0-9_ ,()]+$') { return @{} }
        $bytes = New-Object byte[] ($x[7].Length / 2)
        for ($i = 0; $i -lt $bytes.Length; $i++) { $bytes[$i] = [Convert]::ToByte($x[7].Substring(2 * $i, 2), 16) }
        $body = $utf8.GetString($bytes)
        if ($body.Contains('$$')) { return @{} }
        $r[$x[1]] = @{ Mode = $x[2]; Cs = $x[3]; Coll = $x[4]; Params = $x[6]; Body = $body }
    }
    return $r
}
function Get-RoutineSql($row, [string]$n, [string]$mode) {
    return ('SET NAMES ' + $row.Cs + ' COLLATE ' + $row.Coll + ";`nSET SESSION sql_mode = '" + $mode + "';`nDROP PROCEDURE IF EXISTS " + $n + ";`nDELIMITER `$`$`nCREATE PROCEDURE " + $n + '(' + $row.Params + ")`n" + $row.Body + "`$`$`nDELIMITER ;`n")
}

$labOrig = Get-State
$labOrigMeta = Get-Meta
$labOrigCreate = Get-Create
$applied = $labOrig.StartsWith('3|6|')
if (-not $applied -and -not $labOrig.StartsWith('0|0|')) { Write-Host ('UTENTI_INTERNAZIONALI_DB STOP: LAB in uno stato parziale (' + $labOrig.Substring(0, [Math]::Min(3, $labOrig.Length)) + ')'); exit 1 }
if ((Get-Leftover) -ne '0') { Write-Host 'UTENTI_INTERNAZIONALI_DB STOP: sul LAB ci sono righe o oggetti di prova di un giro precedente'; exit 1 }
Write-Host ('  ...  LAB di partenza: ' + $(if ($applied) { 'schema gia applicato (ciclo forward/rollback saltato)' } else { 'senza lo schema nuovo' }))
$labRoutines = Get-LabRoutines
if (-not $applied -and $labRoutines.Count -ne 10) { Write-Host 'UTENTI_INTERNAZIONALI_DB STOP: le dieci routine del LAB non si leggono nella forma attesa (procedure senza caratteristiche particolari)'; exit 1 }
# ripristino indipendente: le dieci routine lette dal LAB, ognuna col modo e col set di caratteri che aveva
$restoreLab = ''
$fixtureSql = ''
$origMuc = ''
if ($labRoutines.Count -eq 10) {
    foreach ($n in @('utente') + @($ten | Where-Object { $_ -ne 'utente' })) { $restoreLab += Get-RoutineSql $labRoutines[$n] $n $labRoutines[$n].Mode }
    $restoreLab += "SELECT 'ok' AS ksval;"
    foreach ($n in $ten) { if ($labRoutines[$n].Mode -ne (Get-Mode $n)) { $fixtureSql += Get-RoutineSql $labRoutines[$n] $n (Get-Mode $n) } }
    # routine di prima rimessa a mano (serve alla prova della routine modificata da altri)
    $origMuc = (Get-RoutineSql $labRoutines['Modutenticontabili'] 'Modutenticontabili' (Get-Mode 'Modutenticontabili')) + "SELECT 'ok' AS ksval;"
}
# le sei colonne e le tre colonne nuove rimesse com erano senza usare il documento in prova (ripristino di emergenza)
$restoreCols = "SET SESSION sql_mode = 'STRICT_TRANS_TABLES';`n"
foreach ($c in $cols) { $restoreCols += "SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '" + $c[0] + "' AND COLUMN_NAME = '" + $c[1] + "' AND COLUMN_TYPE = 'varchar(" + $c[3] + ")') = 1, 'ALTER TABLE " + $c[0] + ' MODIFY COLUMN ' + $c[1] + ' varchar(' + $c[2] + ')' + $cs + $c[4] + "', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`n" }
foreach ($c in @($added[2], $added[1], $added[0])) { $restoreCols += "SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '" + $c[0] + "' AND COLUMN_NAME = '" + $c[1] + "') = 1, 'ALTER TABLE " + $c[0] + ' DROP COLUMN ' + $c[1] + "', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`n" }
$restoreCols += "SELECT 'ok' AS ksval;"
$pristine = $labOrig
$pristineCreate = $labOrigCreate
$fixtureApplied = $false

# misure nuove: tutto in una transazione annullata, sessione in modo rigoroso
$behaviour = @'
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';
START TRANSACTION;
SET @n0 = (SELECT MAX(Id) FROM utenti);
SET @tc = (SELECT id FROM utentitipo WHERE Clienti = 1 AND Fornitori = 0 AND Operatori = 0 AND Agenti = 0 ORDER BY id LIMIT 1);
SELECT Listino, IvaTipo, MagazziniID, idEsenzioneIva, ContiId INTO @li, @iv, @mg, @es, @ct FROM utenti WHERE UtentiTipoId = @tc ORDER BY Id DESC LIMIT 1;
SET @cod = (SELECT COALESCE(MAX(Codice), 0) + 1000 FROM utenti);
SET @p20 = '12345678901234567890';
SET @cf = 'CF345678901234567890';
SET @uni = CONVERT(0xE4B88AE6B5B720D09CD0BED181D0BAD0B2D0B020C3A8 USING utf8mb4);
SET @rs = CONCAT('ks prova utenti ', @uni);
CALL Newutenti(1, @cod, @tc, @rs, 'cn', @p20, 'Via Prova 1', 'Citta Prova', 'PR', 'SW1A 1AA', @cf, 'tel', 'cel', 'msn', 'sky', 'fax', '', @li, 'url', 1, 1, 1, @iv, @mg, 'nota', @es, 0, 0, 0, @ct, 0, 'GB', '', 'sdi0000', 0, 'I', 'en', 'GB123456789012345', @id1);
SELECT IF(@id1 > @n0 AND @id1 = (SELECT Id FROM utenti WHERE Codice = @cod AND RagioneSociale LIKE 'ks prova utenti%'), 'ok', 'no') AS u_id;
SELECT (SELECT CONCAT_WS('/', AziendeId, Codice = @cod, UtentiTipoId = @tc, HEX(RagioneSociale) = HEX(@rs), CognomeNome, Piva, Indirizzo, Citta, Provincia, Cap, CodiceFiscale, Telefono, Cellulare, Msn, Skype, Fax, Email, Listino <=> @li, Url, Privacy, Abilitato, CanOrder, IvaTipo <=> @iv, MagazziniID <=> @mg, InfoNote, idEsenzioneIva <=> @es, genera_html_mail, NewsLetter, genera_html_ebay, ContiId <=> @ct, AbilitatoIvaReverseCharge, Nazione, email_pec, codice_sdi, privato, Esigibilita, Lingua, Eori) FROM utenti WHERE Id = @id1) AS u_campi;
CALL Modutenti(1, @cod, @tc, @rs, 'cn2', '123456789012345', 'Via Prova 1', 'Citta Prova', 'PR', 'SW1A 1AA', @cf, 'tel2', 'cel', 'msn', 'sky', 'fax', '', @li, 'url', 1, 1, 1, @iv, @mg, 'nota', @es, 0, 0, 0, @ct, 0, 'GB', '', 'sdi0000', 0, 'I', NULL, 'GB1', @id1, @r1);
SELECT CONCAT_WS('/', @r1 = @id1, (SELECT CONCAT_WS(',', CognomeNome, Piva, Telefono, COALESCE(Lingua, 'N'), Eori) FROM utenti WHERE Id = @id1)) AS u_mod;
CALL utente(@id1);
CALL Newutentiindirizzi(@id1, 'ks prova sede', 'nome', 'Via Sede 1', 'London', 'SW1A 1AA', 'LND', 'zona', 'note', 0, 't', 'f', 'c', 'GB', NULL, @s1);
CALL Newutentiindirizzi(@id1, 'ks prova sede due', 'nome', 'Via Sede 2', 'London', 'EC1A 1BB12', 'LND', REPEAT('z', 100), 'note', 0, 't', 'f', 'c', 'GB', 1, @s2);
SELECT CONCAT_WS('/', @s1 = (SELECT id FROM utentiindirizzi WHERE UtenteId = @id1 AND RagioneSocialeA = 'ks prova sede'), @s2 = (SELECT id FROM utentiindirizzi WHERE UtenteId = @id1 AND RagioneSocialeA = 'ks prova sede due'), (SELECT CONCAT_WS(',', CapA, Sospesa) FROM utentiindirizzi WHERE id = @s1), (SELECT CONCAT_WS(',', NomeA, IndirizzoA, CittaA, CapA, ProvinciaA, CHAR_LENGTH(Zona), Note, TelefonoA, FaxA, CellulareA, NazioneA, Sospesa) FROM utentiindirizzi WHERE id = @s2)) AS s_new;
CALL Modutentiindirizzi(@id1, 'ks prova sede due', 'nome', 'Via Sede 2', 'London', 'EC1A 1BB12', 'LND', 'zona', 'note', 0, 't2', 'f', 'c', 'GB', NULL, @s2, @r2);
SELECT CONCAT_WS(',', @r2 = @s2, (SELECT CONCAT_WS(',', TelefonoA, Zona, Sospesa) FROM utentiindirizzi WHERE id = @s2), (SELECT Sospesa FROM utentiindirizzi WHERE id = @s1)) AS s_mod;
CALL Newutenticontabili(@id1, 'GB82WEST12345698765432GB82WEST1234', '12345', '54321', '123456789012', 'X', 'WESTGB2LXXX', 1, 'GB', 'agenzia', 'ks prova banca', 0, @c1);
SET @a = CONCAT_WS(',', @c1 = (SELECT id FROM utenticontabili WHERE UtenteId = @id1), (SELECT CONCAT_WS(',', Iban, Abi, Cab, CC, Cin, Swift, NumeroControllo, SiglaInt, Agenzia, Banca, Predefinito) FROM utenticontabili WHERE id = @c1));
CALL Modutenticontabili(@id1, 'GB82WEST12345698765432GB82WEST1', '12345', '54321', '123456789012', 'X', 'WESTGB2LXXX', 1, 'GB', 'agenzia', 'ks prova banca', 0, @c1, @r3);
SELECT CONCAT_WS('|', @a, CONCAT_WS(',', @r3 = @c1, (SELECT CHAR_LENGTH(Iban) FROM utenticontabili WHERE id = @c1))) AS c_iban;
UPDATE utenti SET Piva = @p20 WHERE Id = @id1;
CALL ControllaUtente(@p20, '', @tc, @x1);
CALL ControllaUtente('', @cf, @tc, @x2);
CALL ControllaUtente('99999999999999999999', '', @tc, @x3);
SELECT CONCAT_WS('/', @x1 = @id1, @x2 = @id1, @x3) AS cu;
SELECT TipoDocumentiId, PagamentiTipoId, Listino, StatiId INTO @td, @pg, @dl, @st FROM documenti ORDER BY id DESC LIMIT 1;
CALL Newdocumenti(1, @td, 0, 0, CURDATE(), @id1, 'ks prova utenti doc', 0, 0, 0, 0, 'sede legale', 'dest', @p20, @cf, 0, 0, @pg, @dl, 0, 'ni', 'ne', '', NULL, @st, 0, '', '', 0, 0, 0, '', 0, '', 0, YEAR(CURDATE()), @s2, 0, NULL, '', @d1);
SET @nd = (SELECT NDocumento FROM documenti WHERE id = @d1);
SET @a = CONCAT_WS(',', @d1 = (SELECT id FROM documenti WHERE UtentiId = @id1), (SELECT CONCAT_WS(',', Piva, CodiceFiscale, SedeLegale, DestinazioneMerci, NoteInterne, NoteEsterne, UtentiIndirizziId = @s2) FROM documenti WHERE id = @d1), (SELECT CapA FROM documentidestinazioni WHERE DocumentiId = @d1));
CALL Moddocumenti(1, @td, @nd, 0, CURDATE(), @id1, 'ks prova utenti doc', 0, 0, 0, 0, 'sede legale 2', 'dest', '123456789012345', @cf, 0, 0, @pg, @dl, 0, 'ni', 'ne', '', NULL, @st, 0, '', '', 0, 0, 0, '', 0, '', 0, YEAR(CURDATE()), @s2, 0, NULL, '', @d1, @r4);
SELECT CONCAT_WS('|', @a, CONCAT_WS(',', @r4 = @d1, (SELECT CONCAT_WS(',', Piva, SedeLegale) FROM documenti WHERE id = @d1))) AS doc;
ROLLBACK;
SELECT 'fine' AS b_fine;
'@
# oltre misura: ogni chiamata deve dare errore (client in --force), nessuna riga
$negative = @'
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';
START TRANSACTION;
SET @tc = (SELECT id FROM utentitipo WHERE Clienti = 1 AND Fornitori = 0 AND Operatori = 0 AND Agenti = 0 ORDER BY id LIMIT 1);
SET @cod = (SELECT COALESCE(MAX(Codice), 0) + 1000 FROM utenti);
CALL Newutenti(1, @cod, @tc, 'ks prova utenti lungo', 'cn', '123456789012345678901', 'Via Prova 1', 'Citta Prova', 'PR', '00100', '', 'tel', 'cel', 'msn', 'sky', 'fax', '', 1, 'url', 1, 1, 1, 0, 0, 'nota', 0, 0, 0, 0, 0, 0, 'IT', '', '', 0, 'I', NULL, NULL, @id1);
CALL Newutenti(1, @cod, @tc, 'ks prova utenti lungo', 'cn', '12345678901', 'Via Prova 1', 'Citta Prova', 'PR', '00100', '', 'tel', 'cel', 'msn', 'sky', 'fax', '', 1, 'url', 1, 1, 1, 0, 0, 'nota', 0, 0, 0, 0, 0, 0, 'IT', '', '', 0, 'I', 'en-GBX', NULL, @id1);
CALL Newutenti(1, @cod, @tc, 'ks prova utenti lungo', 'cn', '12345678901', 'Via Prova 1', 'Citta Prova', 'PR', '00100', '', 'tel', 'cel', 'msn', 'sky', 'fax', '', 1, 'url', 1, 1, 1, 0, 0, 'nota', 0, 0, 0, 0, 0, 0, 'IT', '', '', 0, 'I', NULL, '123456789012345678', @id1);
CALL ControllaUtente('123456789012345678901', '', @tc, @x1);
CALL Newutentiindirizzi(1, 'ks prova sede lunga', 'nome', 'Via Sede 1', 'London', '12345678901', 'LND', 'zona', 'note', 0, 't', 'f', 'c', 'GB', 0, @s1);
CALL Newutentiindirizzi(1, 'ks prova sede lunga', 'nome', 'Via Sede 1', 'London', '12345', 'LND', REPEAT('z', 101), 'note', 0, 't', 'f', 'c', 'GB', 0, @s1);
CALL Newutenticontabili(1, 'GB82WEST12345698765432GB82WEST12345', '12345', '54321', '123456789012', 'X', 'WESTGB2LXXX', 1, 'GB', 'agenzia', 'ks prova banca', 0, @c1);
SELECT (SELECT COUNT(*) FROM utenti WHERE RagioneSociale LIKE 'ks prova utenti%') + (SELECT COUNT(*) FROM utentiindirizzi WHERE RagioneSocialeA LIKE 'ks prova sede%') + (SELECT COUNT(*) FROM utenticontabili WHERE Banca = 'ks prova banca') AS neg_righe;
ROLLBACK;
'@
# i documenti restano rigorosi: una data a zero (Newdocumenti) e un valore obbligatorio mancante (Moddocumenti) danno errore DENTRO la routine
# anche se la sessione che chiama non e rigorosa; con le routine non rigorose (misurato sul LAB) i due documenti verrebbero salvati
$strictBody = @'
SET SESSION sql_mode = '';
START TRANSACTION;
SELECT TipoDocumentiId, PagamentiTipoId, Listino, StatiId, UtentiId INTO @td, @pg, @dl, @st, @ut FROM documenti ORDER BY id DESC LIMIT 1;
CALL Newdocumenti(1, @td, 0, 0, CURDATE(), @ut, 'ks prova utenti doc', 0, 0, 0, 0, 'sede legale', 'dest', '12345678901', '', 0, 0, @pg, @dl, 0, 'ni', 'ne', '', NULL, @st, 0, '', '', 0, 0, 0, '', 0, '', 0, YEAR(CURDATE()), 0, 0, NULL, '', @d1);
SET @nd = (SELECT NDocumento FROM documenti WHERE id = @d1);
CALL Newdocumenti(1, @td, 0, 0, '0000-00-00', @ut, 'ks prova utenti doc', 0, 0, 0, 0, 'sede legale', 'dest', '12345678901', '', 0, 0, @pg, @dl, 0, 'ni', 'ne', '', NULL, @st, 0, '', '', 0, 0, 0, '', 0, '', 0, YEAR(CURDATE()), 0, 0, NULL, '', @d2);
CALL Moddocumenti(1, @td, @nd, 0, CURDATE(), @ut, 'ks prova utenti doc', 0, 0, 0, 0, 'sede legale 2', 'dest', '12345678901', '', 0, 0, @pg, @dl, 0, 'ni', 'ne', '', NULL, @st, 0, '', '', 0, 0, 0, '', 0, '', 0, YEAR(CURDATE()), 0, NULL, NULL, '', @d1, @r4);
SELECT CONCAT_WS(',', (SELECT COUNT(*) FROM documenti WHERE Utente = 'ks prova utenti doc'), (SELECT SedeLegale FROM documenti WHERE id = @d1)) AS doc_rig;
ROLLBACK;
'@

try {
    if (-not $applied -and $fixtureSql -ne '') {
        $o = Invoke-Sql (Lab-Script 'preflight' $labDb $me)
        Check (-not $o.Contains('UTENTI_INTERNAZIONALI_DB_PREFLIGHT_OK') -and $labOrig -eq (Get-State)) 'L00 routine con un modo SQL diverso da quello di taikun (LAB caricato dal backup): il preflight dice STOP'
        $o = Invoke-Sql ($confSql + (Lab-Script 'routine' $labDb $me) + "`n" + (Lab-Script 'rollback' $labDb $me)) -Write -Force
        Check ($labOrig -eq (Get-State) -and $labOrigMeta -eq (Get-Meta) -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_R')) 'L00b nello stesso stato routine e rollback in --force non ricreano nulla'
        $fixtureApplied = $true
        [void](Invoke-Sql ($fixtureSql + "SELECT 'ok' AS ksval;") -Write)
        $pristine = Get-State
        $pristineCreate = Get-Create
    }
    if (-not $applied -and (Get-Modes) -ne $modesTaikun) { throw 'KS_MODI: le dieci routine del LAB non sono nei modi di taikun dopo la preparazione' }
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb $me)
    Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_PREFLIGHT_OK') -and $o.Contains('mode=READ-ONLY')) 'L01 preflight OK sul LAB con i modi di taikun, in sola lettura'
    Check ($pristine -eq (Get-State)) 'L02 preflight non scrive'
    foreach ($k in @('forward', 'routine', 'rollback')) {
        $o = Invoke-Sql ($confSql + (Lab-Script $k 'taikun' $me)) -Write -Force
        Check ($pristine -eq (Get-State) -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_') -and (Get-Leftover) -eq '0') ('L03 ' + $k + ' con database sbagliato in --force: nessuna scrittura, nessun esito OK')
        $o = Invoke-Sql ($confSql + (Lab-Script $k $labDb 'ks_taikun')) -Write -Force
        Check ($pristine -eq (Get-State) -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_') -and (Get-Leftover) -eq '0') ('L04 ' + $k + ' con account sbagliato in --force: nessuna scrittura, nessun esito OK')
    }
    $o = Invoke-Sql (Lab-Script 'rollback' $labDb $me) -Write -Force
    Check ($pristine -eq (Get-State) -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK')) 'L05 rollback senza conferma in --force: nessuna scrittura'

    if (-not $applied) {
        $o = Invoke-Sql ((Lab-Script 'forward' $labDb $me -NoConf) + "`n" + (Lab-Script 'routine' $labDb $me -NoConf)) -Write -Force
        Check ($pristine -eq (Get-State) -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_') -and $o.Contains('KEEPSTORE_STOP_CONFERMA_MANCANTE') -and (Get-Leftover) -eq '0') 'L05b forward e routine senza la conferma di rilascio in --force: nessuna scrittura, nessun esito OK'
        Check (Gest-Ok (Gest 'fresco' 'True') 'fresco' 20) 'G01 schema di oggi: l imitazione del gestionale installato salva come oggi (clienti, sedi dalla scheda, dall elenco e dal documento)'
        Check (Sito-Ok (Sito) 7) 'W10 schema di oggi: la registrazione del sito (con i tre parametri in piu) salva cliente e sedi, ogni valore nella sua colonna'
        $o = Invoke-Sql (Lab-Script 'routine' $labDb $me) -Write -Force
        Check ($pristine -eq (Get-State) -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_ROUTINE_OK')) 'L06 routine prima del forward in --force: STOP senza scritture'
        $o = Invoke-Sql (Lab-Script 'forward' $labDb $me) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_FORWARD_OK') -and $o.Contains('PROVA_DEI_PERMESSI_OK') -and (Get-Leftover) -eq '0') 'L07 forward OK, prova dei permessi passata e tabella di prova cancellata'
        $afterF = Get-State
        $newData = Get-Value (Invoke-Sql "SELECT CONCAT_WS(',', (SELECT COUNT(*) FROM utenti WHERE Lingua IS NOT NULL OR Eori IS NOT NULL), (SELECT COUNT(*) FROM utentiindirizzi WHERE Sospesa <> 0), (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION DESC SEPARATOR ' ') FROM information_schema.COLUMNS c WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND ORDINAL_POSITION > (SELECT MAX(ORDINAL_POSITION) - 2 FROM information_schema.COLUMNS d WHERE d.TABLE_SCHEMA = c.TABLE_SCHEMA AND d.TABLE_NAME = 'utenti')), (SELECT COLUMN_NAME FROM information_schema.COLUMNS c WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' ORDER BY ORDINAL_POSITION DESC LIMIT 1)) AS ksval;") 'ksval'
        Check ($afterF.StartsWith('3|6|') -and (Get-Part $afterF 3) -eq (Get-Part $pristine 3) -and (Get-Part $afterF 4) -eq (Get-Part $pristine 4) -and $newData -eq '0,0,Eori Lingua,Sospesa') 'L08 tre colonne nuove in coda (vuote, sedi tutte attive) e sei colonne larghe; routine, dati e registro identici a prima'
        $o = Invoke-Sql (Lab-Script 'forward' $labDb $me) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_FORWARD_OK') -and $afterF -eq (Get-State)) 'L09 forward ripetuto: nessun cambio'
        $o = Invoke-Sql (Lab-Script 'verify' $labDb $me)
        Check (-not $o.Contains('UTENTI_INTERNAZIONALI_DB_VERIFY_OK')) 'L10 verify dice STOP se mancano le routine nuove'
        Check (Gest-Ok (Gest 'misto' 'True') 'misto' 11) 'G02 stato a meta (colonne nuove, routine di oggi): cliente nuovo salvato giusto, modifiche rifiutate, nessuna riga cambiata'
        Check (Sito-Ok (Sito) 7) 'W11 stato a meta: la registrazione del sito salva'
        $o = Invoke-Sql (Lab-Script 'routine' $labDb $me) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_ROUTINE_OK')) 'L11 routine OK (dieci routine con le impronte attese)'
        Check ((Get-Modes) -eq $modesTaikun) 'L11b dopo le routine nuove ogni routine ha il modo SQL che aveva (documenti rigoroso, le altre otto no)'
        $afterR = Get-State
        $o = Invoke-Sql (Lab-Script 'routine' $labDb $me) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_ROUTINE_OK') -and $afterR -eq (Get-State)) 'L12 routine ripetute: stesso risultato'
    }
    $o = Invoke-Sql (Lab-Script 'verify' $labDb $me)
    Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_VERIFY_OK') -and $o.Contains('mode=READ-ONLY')) 'L13 verify OK, in sola lettura'
    Check ((Get-Order) -eq '1/1/1/1/1') 'L14 i parametri delle quattro routine di salvataggio sono nell ordine delle colonne, parId e parRetVal in fondo'
    $before = Get-State
    Check (Gest-Ok (Gest 'vecchio' 'True') 'vecchio' 6) 'G03 gestionale rimasto aperto da prima (registro vecchio): ogni salvataggio rifiutato, nessuna riga cambiata'
    Check (Gest-Ok (Gest 'fresco' 'True') 'fresco' 25) 'G04 gestionale installato riavviato (registro riscritto): clienti e sedi salvati, ogni valore nella sua colonna, lingua, EORI e sede sospesa conservati'
    Check (Gest-Ok (Gest 'fresco' 'False') 'fresco' 25) 'G05 lo stesso con CheckParameters spento'
    Check (Sito-Ok (Sito) 7) 'W12 schema nuovo: la registrazione del sito salva cliente e sedi, lingua ed EORI vuoti, sedi attive'
    $o = Invoke-Sql $behaviour -Write
    Check ((Get-Value $o 'b_fine') -eq 'fine' -and -not $o.Contains('ERROR')) 'L15 salvataggi con le misure nuove eseguiti senza errori'
    Check ((Get-Value $o 'u_id') -eq 'ok') 'L16 Newutenti restituisce l id del cliente appena inserito'
    Check ((Get-Value $o 'u_campi') -eq '1/1/1/1/cn/12345678901234567890/Via Prova 1/Citta Prova/PR/SW1A 1AA/CF345678901234567890/tel/cel/msn/sky/fax//1/url/1/1/1/1/1/nota/1/0/0/0/1/0/GB//sdi0000/0/I/en/GB123456789012345') 'L17 Newutenti: ogni valore nella sua colonna, partita IVA di 20, lingua ed EORI di 17, ragione sociale in cinese e cirillico'
    Check ((Get-Value $o 'u_mod') -eq '1/cn2,123456789012345,tel2,N,GB1' -and $o.Contains('GB1')) 'L18 Modutenti: lingua tolta, EORI cambiato; la scheda del cliente li rilegge'
    Check ((Get-Value $o 's_new') -eq '1/1/SW1A 1AA,0/nome,Via Sede 2,London,EC1A 1BB12,LND,100,note,t,f,c,GB,1') 'L19 Newutentiindirizzi: id della sede appena inserita, CAP di 8 e di 10, zona di 100, Sospesa non passata = attiva'
    Check ((Get-Value $o 's_mod') -eq '1,t2,zona,0,0') 'L20 Modutentiindirizzi: sede riattivata, l altra sede non toccata'
    Check ((Get-Value $o 'c_iban') -eq '1,GB82WEST12345698765432GB82WEST1234,12345,54321,123456789012,X,WESTGB2LXXX,1,GB,agenzia,ks prova banca,0|1,31') 'L21 dati bancari: id appena inserito, IBAN di 34 e di 31'
    Check ((Get-Value $o 'cu') -eq '1/1/0') 'L22 ControllaUtente trova il cliente per partita IVA di 20 e per codice fiscale di 20'
    Check ((Get-Value $o 'doc') -eq '1,12345678901234567890,CF345678901234567890,sede legale,dest,ni,ne,1,EC1A 1BB12|1,123456789012345,sede legale 2') 'L23 documento: partita IVA di 20 salvata, CAP di 10 copiato nella destinazione, modifica'
    $o = Invoke-Sql $negative -Write -Force
    Check ([regex]::Matches($o, 'ERROR 1406').Count -eq 7 -and (Get-Value $o 'neg_righe') -eq '0') 'L24 sessione rigorosa: partita IVA di 21, lingua di 6, EORI di 18, CAP di 11, zona di 101, IBAN di 35 danno errore, mai taglio'
    $o = Invoke-Sql $strictBody -Write -Force
    Check ([regex]::Matches($o, 'ERROR 1292').Count -eq 1 -and [regex]::Matches($o, 'ERROR 1048').Count -eq 1 -and (Get-Value $o 'doc_rig') -eq '1,sede legale') 'L34 i documenti restano rigorosi: data a zero in Newdocumenti e valore obbligatorio mancante in Moddocumenti danno errore anche da una sessione non rigorosa, nulla salvato'
    Check ($before -eq (Get-State) -and (Get-Leftover) -eq '0') 'L25 dopo le prove di salvataggio nessuna riga rimasta sul LAB'

    $cycleOk = ((Get-State).StartsWith('3|6|') -and (Invoke-Sql (Lab-Script 'verify' $labDb $me)).Contains('UTENTI_INTERNAZIONALI_DB_VERIFY_OK'))
    if (-not $applied -and -not $cycleOk) { Check $false 'L26-L32 non eseguiti: lo schema nuovo non e completo (si rimette il LAB com era)' }
    if (-not $applied -and $cycleOk) {
        # ripresa a meta: una routine cancellata come se lo script si fosse fermato fra DROP e CREATE
        [void](Invoke-Sql "DROP PROCEDURE Modutenti; DROP PROCEDURE Newdocumenti; SELECT 'ok' AS ksval;" -Write)
        $o = Invoke-Sql (Lab-Script 'verify' $labDb $me)
        $o2 = Invoke-Sql (Lab-Script 'routine' $labDb $me) -Write
        Check (-not $o.Contains('UTENTI_INTERNAZIONALI_DB_VERIFY_OK') -and $o2.Contains('UTENTI_INTERNAZIONALI_DB_ROUTINE_OK') -and $afterR -eq (Get-State)) 'L26 ripresa a meta (una routine dei clienti e una dei documenti cancellate): verify dice STOP, il blocco routine rieseguito rimette tutto, modi compresi'
        # rollback rifiutato: un valore che non sta nelle misure di prima, poi una colonna nuova compilata
        [void](Invoke-Sql "INSERT INTO utenticontabili (UtenteId, Iban, Banca) VALUES (0, REPEAT('X', 34), 'ks prova banca'); SELECT 'ok' AS ksval;" -Write)
        $mid = Get-State
        $o = Invoke-Sql ($confSql + (Lab-Script 'rollback' $labDb $me)) -Write -Force
        Check ($mid -eq (Get-State) -and $mid -ne $afterR -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK')) 'L27 rollback con un IBAN di 34 gia salvato: STOP senza scritture'
        [void](Invoke-Sql "DELETE FROM utenticontabili WHERE Banca = 'ks prova banca'; SELECT 'ok' AS ksval;" -Write)
        [void](Invoke-Sql "UPDATE utenti SET Eori = 'KSPROVA' ORDER BY Id LIMIT 1; SELECT 'ok' AS ksval;" -Write)
        $o = Invoke-Sql ($confSql + (Lab-Script 'rollback' $labDb $me)) -Write -Force
        $left = Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM utenti WHERE Eori = 'KSPROVA';") 'ksval'
        Check ((Get-State).StartsWith('3|6|') -and $left -eq '1' -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK')) 'L28 rollback con un EORI compilato: STOP senza scritture'
        [void](Invoke-Sql "UPDATE utenti SET Eori = NULL WHERE Eori = 'KSPROVA'; SELECT 'ok' AS ksval;" -Write)
        # ritorno interrotto: una routine non si ricrea e il programma prosegue (come SQLyog senza Halt on error)
        $rbSql = Lab-Script 'rollback' $labDb $me
        $broken = $rbSql.Replace('CREATE PROCEDURE Newutentiindirizzi(', 'CREATE PROCEDURE Newutentiindirizzi(( ')
        $o = Invoke-Sql ($confSql + $broken) -Write -Force
        Check ($broken -ne $rbSql -and (Get-State).StartsWith('3|6|') -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK')) 'L35 rollback interrotto (una routine non si ricrea, il programma prosegue): le colonne restano larghe, nessun esito OK'
        $o = Invoke-Sql ($confSql + $rbSql) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK') -and $pristine -eq (Get-State) -and $pristineCreate -eq (Get-Create) -and (Get-Modes) -eq $modesTaikun) 'L29 rollback rieseguito con conferma: colonne, routine (ognuna col suo modo), parametri, registro e dati come all inizio'
        Check (Gest-Ok (Gest 'fresco' 'True') 'fresco' 20) 'G06 dopo il rollback il gestionale riavviato salva come prima'
        # oggetto estraneo: una colonna con un altra misura
        [void](Invoke-Sql "ALTER TABLE utenti MODIFY COLUMN Piva varchar(15) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL; SELECT 'ok' AS ksval;" -Write)
        $mid = Get-State
        $o = Invoke-Sql (Lab-Script 'forward' $labDb $me) -Write -Force
        $o2 = Invoke-Sql (Lab-Script 'preflight' $labDb $me)
        Check ($mid -eq (Get-State) -and $mid -ne $pristine -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_FORWARD_OK') -and -not $o2.Contains('UTENTI_INTERNAZIONALI_DB_PREFLIGHT_OK') -and (Get-Leftover) -eq '0') 'L30 colonna con una misura non prevista: preflight STOP, forward in --force senza scritture'
        [void](Invoke-Sql "ALTER TABLE utenti MODIFY COLUMN Piva varchar(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL; SELECT 'ok' AS ksval;" -Write)
        # una colonna in piu in mezzo: il salvataggio per posizione non sarebbe piu quello letto
        [void](Invoke-Sql "ALTER TABLE utentiindirizzi ADD COLUMN KsProva int NULL AFTER NazioneA; SELECT 'ok' AS ksval;" -Write)
        $mid = Get-State
        $o = Invoke-Sql (Lab-Script 'forward' $labDb $me) -Write -Force
        Check ($mid -eq (Get-State) -and $mid -ne $pristine -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_FORWARD_OK') -and -not $o.Contains('PROVA_DEI_PERMESSI_OK')) 'L31 tabella delle sedi con una colonna non prevista: forward in --force senza scritture'
        [void](Invoke-Sql "ALTER TABLE utentiindirizzi DROP COLUMN KsProva; SELECT 'ok' AS ksval;" -Write)
        # routine modificata da altri: corpo diverso da quello letto
        $changed = $origMuc.Replace('parRetVal=parID;', 'parRetVal=parID+0;')
        [void](Invoke-Sql $changed -Write)
        $mid = Get-State
        $o = Invoke-Sql (Lab-Script 'forward' $labDb $me) -Write -Force
        Check ($changed -ne $origMuc -and $mid -eq (Get-State) -and $mid -ne $pristine -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_FORWARD_OK') -and (Get-Leftover) -eq '0') 'L32 routine con un corpo diverso da quello letto: forward in --force senza scritture'
        [void](Invoke-Sql $origMuc -Write)
    }
} catch {
    Check $false ('L99 prova interrotta: ' + $_.Exception.Message.Substring(0, [Math]::Min(200, $_.Exception.Message.Length)))
} finally {
    if (-not $applied) {
        if ((Get-State) -ne $pristine) {
            Write-Host '  ...  ripristino di emergenza (non usa il documento in prova)'
            [void](Invoke-Sql "DELETE FROM utenticontabili WHERE Banca = 'ks prova banca'; SELECT 'ok' AS ksval;" -Write -Force)
            [void](Invoke-Sql "SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori') = 1, 'UPDATE utenti SET Eori = NULL WHERE Eori = ''KSPROVA''', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`nSELECT 'ok' AS ksval;" -Write -Force)
            [void](Invoke-Sql "DROP TABLE IF EXISTS keepstore_prova_utenti; SELECT 'ok' AS ksval;" -Write -Force)
            [void](Invoke-Sql "SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'KsProva') = 1, 'ALTER TABLE utentiindirizzi DROP COLUMN KsProva', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`nSELECT 'ok' AS ksval;" -Write -Force)
            [void](Invoke-Sql "SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(15)') = 1, 'ALTER TABLE utenti MODIFY COLUMN Piva varchar(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`nSELECT 'ok' AS ksval;" -Write -Force)
            [void](Invoke-Sql $restoreCols -Write -Force)
        }
        # le dieci routine tornano quelle lette dal LAB all inizio (anche i modi che la prova aveva cambiato)
        if ($restoreLab -ne '' -and ($fixtureApplied -or (Get-State) -ne $labOrig -or (Get-Meta) -ne $labOrigMeta)) { [void](Invoke-Sql $restoreLab -Write -Force) }
    }
    $endOk = ((Get-State) -eq $labOrig -and (Get-Meta) -eq $labOrigMeta -and (Get-Create) -eq $labOrigCreate -and (Get-Leftover) -eq '0')
    Check $endOk 'L33 LAB come all inizio (colonne, dieci routine byte per byte con modo e set di caratteri, registro, dati, SHOW CREATE TABLE, nessun oggetto di prova)'
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('UTENTI_INTERNAZIONALI_DB FAIL (LAB): ' + $labFails.Count); exit 1 }
if ($staticFails.Count -gt 0) { Write-Host 'UTENTI_INTERNAZIONALI_DB FAIL (statico)'; exit 1 }
Write-Host 'UTENTI_INTERNAZIONALI_DB PASS'
exit 0
