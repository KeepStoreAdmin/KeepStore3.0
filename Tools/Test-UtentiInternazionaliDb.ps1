[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [string]$DocPath = '', [switch]$LabAnyway)

# GESTIONALE-UTENTI-DB-1A. Database dell'anagrafica internazionale di clienti e fornitori: tabelle utentidettagli e
# utentiindirizzidettagli (uno a uno, chiave esterna con cancellazione a cascata), cinque colonne allargate (partita IVA 20,
# CAP delle sedi 10, IBAN 34), le nove routine di salvataggio con i parametri allargati e in utf8mb4, due trigger che svuotano
# seconda riga e quartiere quando l'indirizzo cambia davvero.
# (A) script del documento docs/UTENTI_INTERNAZIONALI_DB_SCRIPTS.md: parametri, controllo esatto, ogni scrittura in PREPARE col
#     controllo, sessione in sola lettura prima di routine e trigger, impronte ricalcolate dal testo, firme con gli stessi nomi
#     nello stesso ordine, set di caratteri esplicito, LAST_INSERT_ID, solo ASCII; mutanti.
# (B) LAB MySQL 8.4 (parametri sostituiti con LAB e ks_claude_lab): parametri sbagliati in --force = nessuna scrittura; forward,
#     routine, verify; salvataggi per posizione, misure nuove e oltre misura, testo non latino, trigger, cascata, ripresa a meta,
#     oggetto estraneo, rollback rifiutato e rollback con conferma identico alla partenza.
#     I salvataggi di prova stanno in una transazione annullata: sul LAB non resta nessuna riga (i contatori AUTO_INCREMENT
#     avanzano e non si confrontano). Se il LAB ha gia lo schema applicato il ciclo forward/rollback si salta e il LAB resta com'era.
#     Il LAB e condiviso con altre prove: del registro logoperazioni si cercano solo le righe di questa prova, non il totale.
# -DocPath e -LabAnyway servono alle mutazioni eseguite sul LAB: un documento alternativo (generato con una mutazione e con le
# impronte coerenti) e il LAB anche se la parte statica boccia il documento.
# Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = if ($DocPath) { $DocPath } else { Join-Path $root 'docs\UTENTI_INTERNAZIONALI_DB_SCRIPTS.md' }
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'UTENTI_INTERNAZIONALI_DB FAIL: documento degli script assente'; exit 1 }
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$conf = 'COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1'
$rw = "'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');"
$run = "`nPREPARE ks_st FROM @ks_s;`nEXECUTE ks_st;"
$lockOk = 'SET @ks_s = IF(' + $guard + ', ' + $rw
$lockPre = 'SET @ks_s = IF(' + $guard + ' AND @ks_pre = 1, ' + $rw
$lockConf = 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', ' + $rw
$lockConfPre = 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ' AND @ks_pre = 1, ' + $rw
$names = @('preflight', 'forward', 'routine', 'verify', 'rollback')
$nine = @('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti')
$nineRx = ($nine -join '|')
$trgRx = 'UtentiDettagli_au|UtentiIndirizziDettagli_au'
$cs = ' CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci'
$trial = 'CREATE TRIGGER KeepStoreProvaUtenti_bu BEFORE UPDATE ON keepstore_prova_utenti FOR EACH ROW SET NEW.Valore = LOWER(NEW.Valore);'
# colonne: tabella, colonna, misura di prima, misura nuova
$cols = @(@('utenti', 'Piva', 12, 20), @('documenti', 'Piva', 11, 20), @('utenticontabili', 'Iban', 27, 34), @('utentiindirizzi', 'CapA', 7, 10), @('documentidestinazioni', 'CapA', 7, 10))
# parametri che cambiano misura: routine, parametro, prima, dopo
$wider = @(@('ControllaUtente', 'pPiva', 11, 20), @('ControllaUtente', 'pCodiceFiscale', 16, 20), @('Newutenti', 'parPiva', 12, 20), @('Modutenti', 'parPiva', 12, 20),
    @('Newutentiindirizzi', 'parCapA', 7, 10), @('Modutentiindirizzi', 'parCapA', 7, 10), @('Newutenticontabili', 'parIban', 27, 34), @('Modutenticontabili', 'parIban', 27, 34),
    @('Newdocumenti', 'parPiva', 11, 20), @('Moddocumenti', 'parPiva', 11, 20))
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261223_UTENTI_INTERNAZIONALI_DB_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}
function Get-Sha([string]$s) {
    $h = [Security.Cryptography.SHA256]::Create()
    try { return (-join ($h.ComputeHash($utf8.GetBytes($s)) | ForEach-Object { $_.ToString('x2') })) } finally { $h.Dispose() }
}
function Get-Blocks([string]$s, [string]$kind) {
    # nome -> @{ Head = resto della riga CREATE; Body = corpo da BEGIN a END }
    $r = @{}
    foreach ($m in [regex]::Matches($s, '(?m)^DELIMITER \$\$\nCREATE ' + $kind + ' (\w+)([^\n]*)\n((?:[^\n]*\n)*?)END\$\$\nDELIMITER ;$')) {
        $r[$m.Groups[1].Value] = @{ Head = $m.Groups[2].Value; Body = ($m.Groups[3].Value + 'END') }
    }
    return $r
}
function Get-Params([string]$head) {
    # '(IN a int, OUT b int)' -> elenco di @{Mode; Name; Type; Text}; $null se una voce non e nella forma attesa
    $inner = $head.Trim()
    if (-not ($inner.StartsWith('(') -and $inner.EndsWith(')'))) { return $null }
    $list = @()
    foreach ($p in ($inner.Substring(1, $inner.Length - 2) -split ', ')) {
        $m = [regex]::Match($p, '^(IN|OUT) (\w+) ([a-z]+(?:\(\d+\))?)( CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci)?$')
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

# ---------------------------------------------------------------- (A) statico
function Test-Static([string]$d, [switch]$Quiet) {
    $fails = New-Object Collections.Generic.List[string]
    function T([bool]$ok, [string]$n) { if (-not $ok) { $fails.Add($n) } }
    $states = @{}
    foreach ($k in $names) {
        $s = Get-Script $d $k
        T ($null -ne $s) ('D01 script ' + $k)
        if ($null -eq $s) { continue }
        T ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';") -and $s.Contains("SET @ks_corpi_letti_fino_al = '2026-12-08 00:00:00';")) ('D02 parametri ' + $k)
        T ($s.Contains($guard) -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI')) ('D03 controllo ' + $k)
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        T (-not ($code -match '(?i)DEFINER|(^|\n)\s*USE\s')) ('D04 niente DEFINER e USE ' + $k)
        T (-not ($s -match '[^\x00-\x7F]') -and -not ($s -match '[ \t]+\n') -and -not $s.Contains("`t")) ('D05 solo ASCII, niente tabulazioni ne spazi finali ' + $k)
        $states[$k] = Get-StateBlock $s
        T ($states[$k].Length -gt 1000) ('D06 blocco dello stato presente ' + $k)
        $inBody = $false
        foreach ($line in ($code -split "`n")) {
            if ($line -eq 'DELIMITER $$') { $inBody = $true; if ($k -ne 'routine' -and $k -ne 'rollback') { $fails.Add('D07 corpo di routine fuori dai blocchi routine e rollback ' + $k) }; continue }
            if ($line -eq 'DELIMITER ;') { $inBody = $false; continue }
            if ($inBody) { continue }
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE|CALL)\s') {
                $allowed = (($k -eq 'routine' -or $k -eq 'rollback') -and ($line -cmatch ('^DROP PROCEDURE IF EXISTS (' + $nineRx + ');$') -or $line -cmatch ('^DROP TRIGGER IF EXISTS (' + $trgRx + ');$')))
                if ($k -eq 'forward' -and $line -ceq $trial) { $allowed = $true }
                if (-not $allowed) { $fails.Add('D08 scrittura fuori da PREPARE ' + $k) }
            }
            if ($line -match "'(ALTER TABLE|CREATE TABLE|DROP TABLE|DELETE FROM|INSERT INTO|UPDATE) ") {
                $prefix = if ($k -eq 'rollback') { 'SET @ks_s = IF(' + $guard + ' AND ' + $conf + ', IF(@ks_pre = 1, IF(' } else { 'SET @ks_s = IF(' + $guard + ', IF(@ks_pre = 1, IF(' }
                if (-not $line.StartsWith($prefix)) { $fails.Add('D09 scrittura senza controllo ' + $k) }
                if ($k -eq 'preflight' -or $k -eq 'verify' -or $k -eq 'routine') { $fails.Add('D10 scrittura di tabelle in un blocco che non ne prevede ' + $k) }
            }
        }
        if ($k -eq 'preflight' -or $k -eq 'verify') { T (-not $s.Contains('READ WRITE') -and -not $s.Contains('DELIMITER')) ('D11 la sola lettura non tocca la sessione ' + $k) }
    }
    if ($states.Count -eq 5) { T (@($states.Values | Select-Object -Unique).Count -eq 1) 'D12 blocco dello stato identico nei cinque script' }

    $f = Get-Script $d 'forward'; $r = Get-Script $d 'routine'; $v = Get-Script $d 'verify'; $b = Get-Script $d 'rollback'
    $allNew = '@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_gt1 = 1 AND @ks_gt2 = 1'
    $st = if ($states.ContainsKey('forward')) { $states['forward'] } else { '' }
    T ($st.Contains("'REFERENCES', 'CREATE ROUTINE', 'ALTER ROUTINE', 'TRIGGER'))") -and $st.Contains('@ks_priv = 11') -and $st.Contains('@ks_ro + @ks_rn = @ks_rp AND @ks_trx = @ks_tr') -and $st.Contains("DELETE_RULE = 'CASCADE'") -and $st.Contains('r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME)')) 'S01 stato: privilegi (REFERENCES, TRIGGER), routine di partenza o nuove, trigger, cascata, corpi non leggibili solo se non modificati'
    if ($null -ne $f) {
        $firstTrial = $f.IndexOf("'DROP TABLE IF EXISTS keepstore_prova_utenti_figlia'")
        $firstReal = $f.IndexOf("'CREATE TABLE utentidettagli ")
        $p1 = $f.IndexOf($lockPre + $run)
        T ($f.Contains($lockOk + $run) -and $p1 -ge 0 -and $firstTrial -gt $p1) 'F01 sessione bloccata prima della prima scrittura'
        $lwt = $f.IndexOf('SET SESSION lock_wait_timeout = 10;')
        T ($lwt -ge 0 -and $firstTrial -gt $lwt) 'F02 lock_wait_timeout prima della prima scrittura'
        $gate = $f.IndexOf('SET @ks_pre = IF(@ks_pre = 1 AND COALESCE(@ks_prova, 0) = 1, 1, 0);')
        $p2 = if ($gate -ge 0) { $f.IndexOf($lockPre + $run, $gate) } else { -1 }
        $iTrg = $f.IndexOf($trial)
        $iClean = if ($iTrg -ge 0) { $f.IndexOf("'DROP TABLE IF EXISTS keepstore_prova_utenti'", $iTrg) } else { -1 }
        T ($firstTrial -ge 0 -and $iTrg -gt $firstTrial -and $iClean -gt $iTrg -and $gate -gt $iClean -and $p2 -gt $gate -and $firstReal -gt $p2 -and $f.Contains('KEEPSTORE_STOP_PERMESSI_NON_SUFFICIENTI') -and $f.Contains('FOREIGN KEY (Id) REFERENCES keepstore_prova_utenti (Id) ON DELETE CASCADE')) 'F03 prova dei permessi (chiave esterna e trigger) prima degli oggetti veri, poi sessione bloccata sul risultato'
        T ($f.Contains("IF(@ks_t1 = 0, 'CREATE TABLE utentidettagli (UtentiId int NOT NULL, Referente varchar(100) NULL, Lingua varchar(5) NULL, IndirizzoRiga2 varchar(200) NULL, Quartiere varchar(100) NULL, Eori varchar(17) NULL, PRIMARY KEY (UtentiId), CONSTRAINT FK_utentidettagli_utenti FOREIGN KEY (UtentiId) REFERENCES utenti (Id) ON DELETE CASCADE) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci'") -and
           $f.Contains("IF(@ks_t2 = 0, 'CREATE TABLE utentiindirizzidettagli (UtentiIndirizziId int NOT NULL, IndirizzoRiga2A varchar(200) NULL, QuartiereA varchar(100) NULL, Sospesa tinyint(1) NOT NULL DEFAULT 0, PRIMARY KEY (UtentiIndirizziId), CONSTRAINT FK_utentiindirizzidettagli_utentiindirizzi FOREIGN KEY (UtentiIndirizziId) REFERENCES utentiindirizzi (id) ON DELETE CASCADE) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci'")) 'F04 due tabelle nuove: chiave esterna con cascata, utf8mb4 esplicito'
        $modOk = $true; $i = 1
        foreach ($c in $cols) {
            if (-not $f.Contains('IF(@ks_o' + $i + " = 1, 'ALTER TABLE " + $c[0] + ' MODIFY COLUMN ' + $c[1] + ' varchar(' + $c[3] + ')' + $cs + " NULL DEFAULT NULL, ALGORITHM=INPLACE, LOCK=NONE'")) { $modOk = $false }
            $i++
        }
        T ($modOk -and [regex]::Matches($f, "'ALTER TABLE \w+ MODIFY COLUMN ").Count -eq 5) 'F05 cinque colonne allargate: definizione completa con set di caratteri, senza ricostruire la tabella'
        T ($f -match ("IF\(.*@ks_pre = 1 AND " + [regex]::Escape($allNew) + ", 'UTENTI_INTERNAZIONALI_DB_FORWARD_OK'")) 'F06 esito del forward da una verifica'
    }
    $newB = @{}; $oldB = @{}; $newT = @{}
    if ($null -ne $r) { $newB = Get-Blocks $r 'PROCEDURE'; $newT = Get-Blocks $r 'TRIGGER' }
    if ($null -ne $b) { $oldB = Get-Blocks $b 'PROCEDURE' }
    if ($null -ne $r) {
        $firstDrop = $r.IndexOf('DROP PROCEDURE IF EXISTS')
        $gate = $r.IndexOf('SET @ks_pre = IF(@ks_pre = 1 AND ' + $allNew + ', 1, 0);')
        $p = if ($gate -ge 0) { $r.IndexOf($lockPre + $run, $gate) } else { -1 }
        T ($r.Contains($lockOk + $run) -and $gate -ge 0 -and $p -gt $gate -and $firstDrop -gt $p) 'R01 sessione bloccata prima delle routine, che partono solo a schema completo'
        $iMode = $r.IndexOf("SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';")
        $iBack = $r.IndexOf('SET SESSION sql_mode = @ks_sql_mode_prima;')
        T ($iMode -gt $p -and $iMode -lt $firstDrop -and $r.IndexOf('SET @ks_sql_mode_prima = @@session.sql_mode;') -lt $iMode -and $iBack -gt $r.LastIndexOf('DELIMITER ;')) 'R02 sql_mode delle routine di oggi fissata prima e rimessa dopo'
        T ($newB.Count -eq 9 -and $oldB.Count -eq 9 -and $newT.Count -eq 2 -and [regex]::Matches($r, '(?m)^DROP PROCEDURE IF EXISTS ').Count -eq 9 -and [regex]::Matches($r, '(?m)^DROP TRIGGER IF EXISTS ').Count -eq 2) 'R03 nove routine e due trigger, ognuno con il suo DROP'
        $sigOk = $true; $csOk = $true; $wideOk = $true; $fpOk = $true
        foreach ($n in $nine) {
            if (-not $newB.ContainsKey($n) -or -not $oldB.ContainsKey($n)) { $sigOk = $false; continue }
            $pn = Get-Params $newB[$n].Head; $po = Get-Params $oldB[$n].Head
            if ($null -eq $pn -or $null -eq $po -or $pn.Count -ne $po.Count) { $sigOk = $false; continue }
            for ($j = 0; $j -lt $pn.Count; $j++) {
                $nm = $pn[$j].Name
                if ($pn[$j].Mode -cne $po[$j].Mode -or $nm -cne $po[$j].Name) { $sigOk = $false }
                $isText = ($pn[$j].Type -match '^(varchar|text|char)')
                if ($isText -ne $pn[$j].Text -or $po[$j].Text) { $csOk = $false }
                $w = $null
                foreach ($x in $wider) { if ($x[0] -eq $n -and $x[1] -ceq $nm) { $w = $x } }
                if ($null -ne $w) {
                    if ($pn[$j].Type -cne ('varchar(' + $w[3] + ')') -or $po[$j].Type -cne ('varchar(' + $w[2] + ')')) { $wideOk = $false }
                } elseif ($pn[$j].Type -cne $po[$j].Type) { $wideOk = $false }
            }
            $sn = Get-Sha ('NO_AUTO_VALUE_ON_ZERO|' + (@($pn | ForEach-Object { $_.Mode + ' ' + $_.Name + ' ' + $_.Type + ' ' + $(if ($_.Text) { 'utf8mb4_0900_ai_ci' } else { '-' }) }) -join ','))
            $so = Get-Sha ('NO_AUTO_VALUE_ON_ZERO|' + (@($po | ForEach-Object { $_.Mode + ' ' + $_.Name + ' ' + $_.Type }) -join ','))
            $bn = Get-Sha ($newB[$n].Body -replace '\s+', ''); $bo = Get-Sha ($oldB[$n].Body -replace '\s+', '')
            if (-not ($st.Contains("'" + $n + '|' + $sn + '|' + $bn + "'") -and $st.Contains("'" + $n + '|' + $so + '|' + $bo + "'") -and $st.Contains("'" + $n + '|' + $so + "|nascosto'"))) { $fpOk = $false }
        }
        T $sigOk 'R04 stessi parametri, stessi nomi, stesso ordine di oggi in tutte e nove le routine'
        T $csOk 'R05 ogni parametro di testo delle routine nuove in utf8mb4 (utf8mb4_0900_ai_ci); quelle di prima senza'
        T $wideOk 'R06 cambiano misura solo i dieci parametri previsti (partita IVA 20, CAP sede 10, IBAN 34, codice fiscale 20)'
        T $fpOk 'R07 impronte nello stato uguali a quelle ricalcolate dal testo (routine nuove, di partenza, di partenza col corpo non leggibile)'
        T (-not ($r -match '(?i)max\s*\(\s*id\s*\)') -and [regex]::Matches($r, '(?m)^SELECT LAST_INSERT_ID\(\) INTO parRetVal;$').Count -eq 3 -and [regex]::Matches($r, 'LAST_INSERT_ID\(\) INTO parRetVal;').Count -eq 4) 'R08 le routine New restituiscono l id appena inserito, mai il piu alto della tabella'
        $trgOk = ($newT.Count -eq 2)
        foreach ($tn in @(@('UtentiDettagli_au', 'utenti'), @('UtentiIndirizziDettagli_au', 'utentiindirizzi'))) {
            if (-not $newT.ContainsKey($tn[0])) { $trgOk = $false; continue }
            if ($newT[$tn[0]].Head -cne (' AFTER UPDATE ON ' + $tn[1] + ' FOR EACH ROW')) { $trgOk = $false }
            if (-not $st.Contains("'" + $tn[0] + '|' + $tn[1] + '|AFTER|UPDATE|' + (Get-Sha ($newT[$tn[0]].Body -replace '\s+', '')) + "'")) { $trgOk = $false }
        }
        if ($trgOk) {
            $t1 = $newT['UtentiDettagli_au'].Body; $t2 = $newT['UtentiIndirizziDettagli_au'].Body
            foreach ($c in @('Indirizzo', 'Cap', 'Citta', 'Nazione')) { if (-not $t1.Contains("TRIM(COALESCE(OLD." + $c + ", '')) <> TRIM(COALESCE(NEW." + $c + ", ''))")) { $trgOk = $false } }
            foreach ($c in @('IndirizzoA', 'CapA', 'CittaA', 'NazioneA')) { if (-not $t2.Contains("TRIM(COALESCE(OLD." + $c + ", '')) <> TRIM(COALESCE(NEW." + $c + ", ''))")) { $trgOk = $false } }
            $shape = '(?s)^BEGIN\n\s+IF [^;]*? THEN\n\s+UPDATE [^\n]*\n\s+END IF;\nEND$'
            if (-not ($t2.Contains('NOT (OLD.UtenteId <=> NEW.UtenteId)') -and $t1.Contains('UPDATE utentidettagli SET IndirizzoRiga2 = NULL, Quartiere = NULL WHERE UtentiId = NEW.Id') -and $t2.Contains('UPDATE utentiindirizzidettagli SET IndirizzoRiga2A = NULL, QuartiereA = NULL WHERE UtentiIndirizziId = NEW.id') -and $t1 -match $shape -and $t2 -match $shape -and -not ($t1 + $t2).Contains('1 = 1'))) { $trgOk = $false }
        }
        T $trgOk 'R09 trigger: solo su un cambio vero di indirizzo, CAP, citta o nazione (senza contare spazi e vuoti), impronta nello stato'
        T ($r -match ("IF\(.*@ks_pre = 1 AND " + [regex]::Escape($allNew) + " AND @ks_rn = 9 AND @ks_tr = 2, 'UTENTI_INTERNAZIONALI_DB_ROUTINE_OK'")) 'R10 esito delle routine da una verifica'
    }
    if ($null -ne $v) {
        T ($v -match ("IF\(.*@ks_pre = 1 AND " + [regex]::Escape($allNew) + " AND @ks_rn = 9 AND @ks_tr = 2, 'UTENTI_INTERNAZIONALI_DB_VERIFY_OK'")) 'V01 verify: colonne, tabelle, nove routine nuove e due trigger'
    }
    if ($null -ne $b) {
        $firstDrop = $b.IndexOf('DROP TRIGGER IF EXISTS')
        $gate = $b.IndexOf('SET @ks_pre = IF(@ks_pre = 1 AND @ks_lunghi = 0 AND @ks_d1 = 0 AND @ks_d2 = 0, 1, 0);')
        $p = if ($gate -ge 0) { $b.IndexOf($lockConfPre + $run, $gate) } else { -1 }
        T ($b.IndexOf($lockConf + $run) -ge 0 -and $gate -gt 0 -and $p -gt $gate -and $firstDrop -gt $p -and $b.IndexOf('DROP PROCEDURE IF EXISTS') -gt $firstDrop -and -not $b.Contains($lockOk) -and -not $b.Contains($lockPre)) 'B01 rollback: sessione scrivibile solo con la conferma e senza valori che andrebbero persi'
        T ($b.Contains('CHAR_LENGTH(Piva) > 12') -and $b.Contains('CHAR_LENGTH(Piva) > 11') -and $b.Contains('CHAR_LENGTH(Iban) > 27') -and [regex]::Matches($b, 'CHAR_LENGTH\(CapA\) > 7').Count -eq 2 -and $b.Contains("COALESCE(IndirizzoRiga2, '''') <> ''''") -and $b.Contains('Sospesa <> 0')) 'B02 rollback: conta i valori oltre le misure di prima e i dettagli compilati'
        $iStrict = $b.IndexOf("SET SESSION sql_mode = 'STRICT_TRANS_TABLES';")
        $firstAlter = $b.IndexOf("'ALTER TABLE ")
        $backOk = ($iStrict -gt 0 -and $firstAlter -gt $iStrict); $i = 1
        foreach ($c in $cols) {
            if (-not $b.Contains('IF(@ks_n' + $i + " = 1, 'ALTER TABLE " + $c[0] + ' MODIFY COLUMN ' + $c[1] + ' varchar(' + $c[2] + ')' + $cs + " NULL DEFAULT NULL'")) { $backOk = $false }
            $i++
        }
        T $backOk 'B03 rollback: colonne alle misure di prima in modo rigoroso (errore, mai taglio)'
        T ($b.Contains("IF(@ks_gt2 = 1, 'DROP TABLE utentiindirizzidettagli'") -and $b.Contains("IF(@ks_gt1 = 1, 'DROP TABLE utentidettagli'") -and [regex]::Matches($b, '(?m)^Select max\(id\) into parRetVal from (utenti|utenticontabili|utentiindirizzi);$').Count -eq 3 -and $b -match "IF\(.*@ks_ro = 9 AND @ks_trx = 0, 'UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK'") 'B04 rollback: tabelle nuove tolte solo se sono quelle dello script, routine di prima, esito da una verifica'
    }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
$staticFails = Test-Static $doc
if ($staticFails.Count -eq 0) { Write-Host '  ok   script del documento (regole statiche)' }
if (-not $SkipMutants -and $staticFails.Count -eq 0) {
    $fw = Get-Script $doc 'forward'
    $firstTable = [regex]::Match($fw, "SET @ks_s = IF\(" + [regex]::Escape($guard) + "[^\n]*'CREATE TABLE utentidettagli [^\n]*").Value
    $mutants = @(
        @{ Id = 'M01 scrittura senza controllo'; Old = $firstTable; New = $firstTable.Replace($guard, '1 = 1') },
        @{ Id = 'M02 scritture senza sessione in sola lettura'; Old = ($lockPre + $run + "`nDEALLOCATE PREPARE ks_st;").Replace("`n", "`r`n"); New = '' },
        @{ Id = 'M03 chiave esterna tolta'; Old = ', CONSTRAINT FK_utentidettagli_utenti FOREIGN KEY (UtentiId) REFERENCES utenti (Id) ON DELETE CASCADE'; New = '' },
        @{ Id = 'M04 colonna allargata senza set di caratteri'; Old = "'ALTER TABLE utentiindirizzi MODIFY COLUMN CapA varchar(10)" + $cs + ' NULL DEFAULT NULL, ALGORITHM'; New = "'ALTER TABLE utentiindirizzi MODIFY COLUMN CapA varchar(10) NULL DEFAULT NULL, ALGORITHM" },
        @{ Id = 'M05 max(id) rimesso'; Old = "    Esigibilita=parEsigibilita;`r`nSELECT LAST_INSERT_ID() INTO parRetVal;"; New = "    Esigibilita=parEsigibilita;`r`nSelect max(id) into parRetVal from utenti;" },
        @{ Id = 'M06 due parametri invertiti'; Old = 'IN parPiva varchar(20)' + $cs + ', IN parIndirizzo varchar(200)' + $cs; New = 'IN parIndirizzo varchar(200)' + $cs + ', IN parPiva varchar(20)' + $cs },
        @{ Id = 'M07 trigger senza condizione'; Old = "  IF TRIM(COALESCE(OLD.Indirizzo, '')) <> TRIM(COALESCE(NEW.Indirizzo, '')) OR "; New = '  IF 1 = 1 OR ' },
        @{ Id = 'M08 un parametro di testo senza set di caratteri'; Old = 'IN parCapA varchar(10)' + $cs; New = 'IN parCapA varchar(10)' },
        @{ Id = 'M09 rollback non rigoroso'; Old = "SET SESSION sql_mode = 'STRICT_TRANS_TABLES';`r`n"; New = '' },
        @{ Id = 'M10 partita IVA lasciata stretta in una routine'; Old = 'IN pPiva varchar(20)'; New = 'IN pPiva varchar(11)' },
        @{ Id = 'M11 trigger che confronta anche gli spazi'; Old = "TRIM(COALESCE(OLD.CapA, '')) <> TRIM(COALESCE(NEW.CapA, ''))"; New = "COALESCE(OLD.CapA, '') <> COALESCE(NEW.CapA, '')" },
        @{ Id = 'M12 rollback anche con dettagli compilati'; Old = 'AND @ks_lunghi = 0 AND @ks_d1 = 0 AND @ks_d2 = 0, 1, 0);'; New = 'AND @ks_lunghi = 0, 1, 0);' }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        if ([string]::IsNullOrEmpty($mu.Old) -or -not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        if ((Test-Static ($doc.Replace($mu.Old, $mu.New)) -Quiet).Count -eq 0) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('UTENTI_INTERNAZIONALI_DB FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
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
function Lab-Script([string]$k, [string]$db, [string]$acct) {
    $s = Get-Script $doc $k
    $s = [regex]::Replace($s, "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $db + "';")
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = '" + $acct + "';")
}
$labDb = 'keepstore_regorder_lab_20261025'
$me = 'ks_claude_lab'
$confSql = "SET @KeepStoreConfirmUtentiInternazionaliRollback = 1;`n"
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'UTENTI_INTERNAZIONALI_DB STOP: LAB non riconosciuto o non 8.4'; exit 1 }

$in9 = "'" + ($nine -join "', '") + "'"
$in5 = "'utenti', 'documenti', 'utenticontabili', 'utentiindirizzi', 'documentidestinazioni'"
# stato: 0 tabelle nuove, 1 colonne larghe, 2 trigger nuovi, 3 colonne delle cinque tabelle, 4 routine (corpo senza spazi, firma, modo, proprietario, caratteristiche), 5 dati delle colonne toccate e righe del registro
$stateSql = @"
SET SESSION group_concat_max_len = 4000000;
SELECT CONCAT_WS('|',
  (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utentidettagli', 'utentiindirizzidettagli')),
  (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME IN ('utenti', 'documenti') AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)') OR (TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)') OR (TABLE_NAME IN ('utentiindirizzi', 'documentidestinazioni') AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)'))),
  (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au')),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, 'NULL'), COALESCE(COLLATION_NAME, '-'), EXTRA, COLUMN_COMMENT) ORDER BY TABLE_NAME, ORDINAL_POSITION SEPARATOR ';')) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ($in5)),
  (SELECT MD5(GROUP_CONCAT(CONCAT_WS(',', r.ROUTINE_NAME, r.ROUTINE_TYPE, r.DEFINER, r.SQL_MODE, r.SECURITY_TYPE, r.IS_DETERMINISTIC, r.SQL_DATA_ACCESS, r.ROUTINE_COMMENT, SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256), (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME)) ORDER BY r.ROUTINE_NAME SEPARATOR ';')) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ($in9)),
  CONCAT_WS(',',
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', Id, COALESCE(Piva, 'N')))), 0)) FROM utenti),
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', id, COALESCE(Piva, 'N')))), 0)) FROM documenti),
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', id, COALESCE(Iban, 'N')))), 0)) FROM utenticontabili),
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', id, COALESCE(CapA, 'N')))), 0)) FROM utentiindirizzi),
    (SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS(',', id, COALESCE(CapA, 'N')))), 0)) FROM documentidestinazioni),
    (SELECT COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(',', NomeStore, NomeParametro, Tipo, Lunghezza, Direzione) ORDER BY NomeStore, id SEPARATOR ';')), '-') FROM sysparametristored WHERE NomeStore IN ($in9)))
) AS ksval;
"@
function Get-State { return (Get-Value (Invoke-Sql $stateSql) 'ksval') }
function Get-Part([string]$s, [int]$i) { $p = $s.Split('|'); if ($i -lt $p.Count) { return $p[$i] } else { return '' } }
function Get-Create {
    $o = Invoke-Sql 'SHOW CREATE TABLE utenti; SHOW CREATE TABLE documenti; SHOW CREATE TABLE utenticontabili; SHOW CREATE TABLE utentiindirizzi; SHOW CREATE TABLE documentidestinazioni;'
    return ($o -replace ' AUTO_INCREMENT=\d+', '')
}
function Get-Order { return (Get-Value (Invoke-Sql "SET SESSION group_concat_max_len = 4000000;`nSELECT MD5(GROUP_CONCAT(CONCAT_WS(' ', SPECIFIC_NAME, ORDINAL_POSITION, PARAMETER_MODE, PARAMETER_NAME) ORDER BY SPECIFIC_NAME, ORDINAL_POSITION SEPARATOR ',')) AS ksval FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME IN ($in9);") 'ksval') }
function Get-Leftover { return (Get-Value (Invoke-Sql "SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'keepstore\_prova\_utenti%') + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME = 'KeepStoreProvaUtenti_bu') + (SELECT COUNT(*) FROM utenti WHERE RagioneSociale LIKE 'ks prova utenti%') + (SELECT COUNT(*) FROM utentiindirizzi WHERE RagioneSocialeA LIKE 'ks prova sede%') + (SELECT COUNT(*) FROM documenti WHERE Utente = 'ks prova utenti doc') + (SELECT COUNT(*) FROM utenticontabili WHERE Banca = 'ks prova banca') + (SELECT COUNT(*) FROM logoperazioni WHERE Descrizione LIKE '%ks prova utenti%') AS ksval;") 'ksval') }

$pristine = Get-State
$pristineCreate = Get-Create
$pristineOrder = Get-Order
$applied = $pristine.StartsWith('2|5|2|')
if (-not $applied -and -not $pristine.StartsWith('0|0|0|')) { Write-Host ('UTENTI_INTERNAZIONALI_DB STOP: LAB in uno stato parziale (' + $pristine.Substring(0, [Math]::Min(5, $pristine.Length)) + ')'); exit 1 }
if ((Get-Leftover) -ne '0') { Write-Host 'UTENTI_INTERNAZIONALI_DB STOP: sul LAB ci sono righe o oggetti di prova di un giro precedente'; exit 1 }
Write-Host ('  ...  LAB di partenza: ' + $(if ($applied) { 'schema gia applicato (ciclo forward/rollback saltato)' } else { 'senza lo schema nuovo' }))

# routine di prima rimessa a mano (serve alla prova della routine modificata da altri e al ripristino di emergenza)
$oldBlocks = Get-Blocks (Get-Script $doc 'rollback') 'PROCEDURE'
$origMuc = "SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';`nDROP PROCEDURE IF EXISTS Modutenticontabili;`nDELIMITER `$`$`nCREATE PROCEDURE Modutenticontabili" + $oldBlocks['Modutenticontabili'].Head + "`n" + $oldBlocks['Modutenticontabili'].Body + "`$`$`nDELIMITER ;`nSELECT 'ok' AS ksval;"

# salvataggi di prova: tutto in una transazione annullata
$behaviour = @'
START TRANSACTION;
SET @n0 = (SELECT MAX(Id) FROM utenti);
SET @tc = (SELECT id FROM utentitipo WHERE Clienti = 1 AND Fornitori = 0 AND Operatori = 0 AND Agenti = 0 ORDER BY id LIMIT 1);
SELECT Listino, IvaTipo, MagazziniID, idEsenzioneIva, ContiId INTO @li, @iv, @mg, @es, @ct FROM utenti WHERE UtentiTipoId = @tc ORDER BY Id DESC LIMIT 1;
SET @cod = (SELECT COALESCE(MAX(Codice), 0) + 1000 FROM utenti);
SET @p20 = '12345678901234567890';
SET @cf = 'CF345678901234567890';
SET @uni = CONVERT(0xE4B88AE6B5B720D09CD0BED181D0BAD0B2D0B020C3A8 USING utf8mb4);
SET @rs = CONCAT('ks prova utenti ', @uni);
CALL Newutenti(1, @cod, @tc, @rs, 'cn', @p20, 'Via Prova 1', 'Citta Prova', 'PR', 'SW1A 1AA', @cf, 'tel', 'cel', 'msn', 'sky', 'fax', '', @li, 'url', 1, 1, 1, @iv, @mg, 'nota', @es, 0, 0, 0, @ct, 0, 'GB', '', 'sdi0000', 0, 'I', @id1);
SELECT IF(@id1 > @n0 AND @id1 = (SELECT Id FROM utenti WHERE Codice = @cod AND RagioneSociale LIKE 'ks prova utenti%'), 'ok', 'no') AS u_id;
SELECT (SELECT CONCAT_WS('/', AziendeId, Codice = @cod, UtentiTipoId = @tc, HEX(RagioneSociale) = HEX(@rs), CognomeNome, Piva, Indirizzo, Citta, Provincia, Cap, CodiceFiscale, Telefono, Cellulare, Msn, Skype, Fax, Email, Listino <=> @li, Url, Privacy, Abilitato, CanOrder, IvaTipo <=> @iv, MagazziniID <=> @mg, InfoNote, idEsenzioneIva <=> @es, genera_html_mail, NewsLetter, genera_html_ebay, ContiId <=> @ct, AbilitatoIvaReverseCharge, Nazione, email_pec, codice_sdi, privato, Esigibilita) FROM utenti WHERE Id = @id1) AS u_campi;
INSERT INTO utentidettagli (UtentiId, Referente, Lingua, IndirizzoRiga2, Quartiere, Eori) VALUES (@id1, @uni, 'en', 'Flat 2', 'Soho', 'GB123456789000');
CALL Modutenti(1, @cod, @tc, @rs, 'cn2', '123456789012345', 'Via Prova 1', 'Citta Prova', 'PR', 'SW1A 1AA', @cf, 'tel2', 'cel', 'msn', 'sky', 'fax', '', @li, 'url', 1, 1, 1, @iv, @mg, 'nota', @es, 0, 0, 0, @ct, 0, 'GB', '', 'sdi0000', 0, 'I', @id1, @r1);
SELECT CONCAT_WS('/', @r1 = @id1, (SELECT CONCAT_WS(',', CognomeNome, Piva, Telefono) FROM utenti WHERE Id = @id1), (SELECT CONCAT_WS(',', IndirizzoRiga2, Quartiere) FROM utentidettagli WHERE UtentiId = @id1)) AS d_tel;
UPDATE utenti SET Indirizzo = 'via prova 1  ', Cap = 'SW1A 1AA ', Citta = 'CITTA PROVA', Piva = @p20 WHERE Id = @id1;
SET @a = (SELECT CONCAT_WS(',', IndirizzoRiga2, Quartiere) FROM utentidettagli WHERE UtentiId = @id1);
UPDATE utenti SET Indirizzo = 'Via Nuova 9' WHERE Id = @id1;
SET @b = (SELECT CONCAT_WS(',', COALESCE(IndirizzoRiga2, 'N'), COALESCE(Quartiere, 'N'), HEX(Referente) = HEX(@uni), Lingua, Eori) FROM utentidettagli WHERE UtentiId = @id1);
INSERT INTO utentidettagli (UtentiId, IndirizzoRiga2, Quartiere) VALUES (@id1, 'Scala B', 'Centro') AS n ON DUPLICATE KEY UPDATE IndirizzoRiga2 = n.IndirizzoRiga2, Quartiere = n.Quartiere;
SET @c = (SELECT CONCAT_WS(',', IndirizzoRiga2, Quartiere, Lingua) FROM utentidettagli WHERE UtentiId = @id1);
UPDATE utenti SET Cap = '00100' WHERE Id = @id1;
SET @d = (SELECT CONCAT_WS(',', COALESCE(IndirizzoRiga2, 'N'), COALESCE(Quartiere, 'N')) FROM utentidettagli WHERE UtentiId = @id1);
UPDATE utentidettagli SET IndirizzoRiga2 = 'Scala B', Quartiere = 'Centro' WHERE UtentiId = @id1;
UPDATE utenti SET Citta = 'Roma' WHERE Id = @id1;
SET @e = (SELECT CONCAT_WS(',', COALESCE(IndirizzoRiga2, 'N'), COALESCE(Quartiere, 'N')) FROM utentidettagli WHERE UtentiId = @id1);
UPDATE utentidettagli SET IndirizzoRiga2 = 'Scala B', Quartiere = NULL WHERE UtentiId = @id1;
UPDATE utenti SET Nazione = NULL WHERE Id = @id1;
SET @f = (SELECT CONCAT_WS(',', COALESCE(IndirizzoRiga2, 'N'), COALESCE(Quartiere, 'N')) FROM utentidettagli WHERE UtentiId = @id1);
UPDATE utentidettagli SET IndirizzoRiga2 = 'Scala B', Quartiere = 'Centro' WHERE UtentiId = @id1;
UPDATE utenti SET Nazione = '', Telefono = 'tel3', Provincia = 'RM' WHERE Id = @id1;
SET @g = (SELECT CONCAT_WS(',', IndirizzoRiga2, Quartiere) FROM utentidettagli WHERE UtentiId = @id1);
SELECT CONCAT_WS('|', @a, @b, @c, @d, @e, @f, @g) AS d_trigger;
CALL Newutentiindirizzi(@id1, 'ks prova sede', 'nome', 'Via Sede 1', 'London', 'SW1A 1AA', 'LND', 'zona', 'note', 0, 't', 'f', 'c', 'GB', @s1);
CALL Newutentiindirizzi(@id1, 'ks prova sede due', 'nome', 'Via Sede 2', 'London', 'EC1A 1BB12', 'LND', 'zona', 'note', 0, 't', 'f', 'c', 'GB', @s2);
SELECT CONCAT_WS('/', @s1 = (SELECT id FROM utentiindirizzi WHERE UtenteId = @id1 AND RagioneSocialeA = 'ks prova sede'), @s2 = (SELECT id FROM utentiindirizzi WHERE UtenteId = @id1 AND RagioneSocialeA = 'ks prova sede due'), (SELECT CONCAT_WS(',', CapA, Predefinito) FROM utentiindirizzi WHERE id = @s1), (SELECT CONCAT_WS(',', NomeA, IndirizzoA, CittaA, CapA, ProvinciaA, Zona, Note, Predefinito, TelefonoA, FaxA, CellulareA, NazioneA) FROM utentiindirizzi WHERE id = @s2)) AS s_new;
INSERT INTO utentiindirizzidettagli (UtentiIndirizziId, IndirizzoRiga2A, QuartiereA, Sospesa) VALUES (@s2, 'Floor 3', 'Mayfair', 1);
CALL Modutentiindirizzi(@id1, 'ks prova sede due', 'nome', 'Via Sede 2 ', 'LONDON', 'EC1A 1BB12', 'LND', 'zona', 'note', 0, 't2', 'f', 'c', 'GB', @s2, @r2);
SET @a = CONCAT_WS(',', @r2 = @s2, (SELECT TelefonoA FROM utentiindirizzi WHERE id = @s2), (SELECT CONCAT_WS(',', IndirizzoRiga2A, QuartiereA, Sospesa) FROM utentiindirizzidettagli WHERE UtentiIndirizziId = @s2));
CALL Modutentiindirizzi(@id1, 'ks prova sede due', 'nome', 'Via Sede 22', 'London', 'EC1A 1BB12', 'LND', 'zona', 'note', 0, 't2', 'f', 'c', 'GB', @s2, @r2);
SET @b = (SELECT CONCAT_WS(',', COALESCE(IndirizzoRiga2A, 'N'), COALESCE(QuartiereA, 'N'), Sospesa) FROM utentiindirizzidettagli WHERE UtentiIndirizziId = @s2);
UPDATE utentiindirizzidettagli SET IndirizzoRiga2A = 'Floor 3', QuartiereA = 'Mayfair' WHERE UtentiIndirizziId = @s2;
UPDATE utentiindirizzi SET CapA = 'W1' WHERE id = @s2;
SET @c = (SELECT CONCAT_WS(',', COALESCE(IndirizzoRiga2A, 'N'), COALESCE(QuartiereA, 'N')) FROM utentiindirizzidettagli WHERE UtentiIndirizziId = @s2);
UPDATE utentiindirizzidettagli SET IndirizzoRiga2A = 'Floor 3', QuartiereA = 'Mayfair' WHERE UtentiIndirizziId = @s2;
UPDATE utentiindirizzi SET UtenteId = 0 WHERE id = @s2;
SET @d = (SELECT CONCAT_WS(',', COALESCE(IndirizzoRiga2A, 'N'), COALESCE(QuartiereA, 'N')) FROM utentiindirizzidettagli WHERE UtentiIndirizziId = @s2);
UPDATE utentiindirizzi SET UtenteId = @id1, CapA = 'EC1A 1BB12' WHERE id = @s2;
UPDATE utentiindirizzidettagli SET IndirizzoRiga2A = 'Floor 3', QuartiereA = 'Mayfair' WHERE UtentiIndirizziId = @s2;
SELECT CONCAT_WS('|', @a, @b, @c, @d) AS s_trigger;
CALL Newutenticontabili(@id1, 'GB82WEST12345698765432GB82WEST1234', '12345', '54321', '123456789012', 'X', 'WESTGB2LXXX', 1, 'GB', 'agenzia', 'ks prova banca', 0, @c1);
SET @a = CONCAT_WS(',', @c1 = (SELECT id FROM utenticontabili WHERE UtenteId = @id1), (SELECT CONCAT_WS(',', Iban, Abi, Cab, CC, Cin, Swift, NumeroControllo, SiglaInt, Agenzia, Banca, Predefinito) FROM utenticontabili WHERE id = @c1));
CALL Modutenticontabili(@id1, 'GB82WEST12345698765432GB82WEST1', '12345', '54321', '123456789012', 'X', 'WESTGB2LXXX', 1, 'GB', 'agenzia', 'ks prova banca', 0, @c1, @r3);
SELECT CONCAT_WS('|', @a, CONCAT_WS(',', @r3 = @c1, (SELECT CHAR_LENGTH(Iban) FROM utenticontabili WHERE id = @c1))) AS c_iban;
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
DELETE FROM utentiindirizzi WHERE Id = @s2 AND UtenteId = @id1;
SET @a = (SELECT COUNT(*) FROM utentiindirizzidettagli WHERE UtentiIndirizziId = @s2);
SET @b = (SELECT COUNT(*) FROM utentidettagli WHERE UtentiId = @id1);
DELETE FROM utenti WHERE Id = @id1;
SELECT CONCAT_WS(',', @a, @b, (SELECT COUNT(*) FROM utentidettagli WHERE UtentiId = @id1)) AS cascata;
ROLLBACK;
SELECT 'fine' AS b_fine;
'@
# oltre misura e chiave esterna: ogni istruzione deve dare errore (client in --force), nessuna riga
$negative = @'
START TRANSACTION;
SET @tc = (SELECT id FROM utentitipo WHERE Clienti = 1 AND Fornitori = 0 AND Operatori = 0 AND Agenti = 0 ORDER BY id LIMIT 1);
SET @cod = (SELECT COALESCE(MAX(Codice), 0) + 1000 FROM utenti);
CALL Newutenti(1, @cod, @tc, 'ks prova utenti lungo', 'cn', '123456789012345678901', 'Via Prova 1', 'Citta Prova', 'PR', '00100', '', 'tel', 'cel', 'msn', 'sky', 'fax', '', 1, 'url', 1, 1, 1, 0, 0, 'nota', 0, 0, 0, 0, 0, 0, 'IT', '', '', 0, 'I', @id1);
CALL ControllaUtente('123456789012345678901', '', @tc, @x1);
CALL Newutentiindirizzi(1, 'ks prova sede lunga', 'nome', 'Via Sede 1', 'London', '12345678901', 'LND', 'zona', 'note', 0, 't', 'f', 'c', 'GB', @s1);
CALL Newutenticontabili(1, 'GB82WEST12345698765432GB82WEST12345', '12345', '54321', '123456789012', 'X', 'WESTGB2LXXX', 1, 'GB', 'agenzia', 'ks prova banca', 0, @c1);
INSERT INTO utentidettagli (UtentiId, Referente) VALUES (-5, 'ks prova');
INSERT INTO utentiindirizzidettagli (UtentiIndirizziId, QuartiereA) VALUES (-5, 'ks prova');
SELECT (SELECT COUNT(*) FROM utenti WHERE RagioneSociale LIKE 'ks prova utenti%') + (SELECT COUNT(*) FROM utentiindirizzi WHERE RagioneSocialeA LIKE 'ks prova sede%') + (SELECT COUNT(*) FROM utenticontabili WHERE Banca = 'ks prova banca') + (SELECT COUNT(*) FROM utentidettagli WHERE UtentiId = -5) AS neg_righe;
ROLLBACK;
'@

try {
    $o = Invoke-Sql (Lab-Script 'preflight' $labDb $me)
    Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_PREFLIGHT_OK') -and $o.Contains('mode=READ-ONLY')) 'L01 preflight OK sul LAB, in sola lettura'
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
        $o = Invoke-Sql (Lab-Script 'routine' $labDb $me) -Write -Force
        Check ($pristine -eq (Get-State) -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_ROUTINE_OK')) 'L06 routine prima del forward in --force: STOP senza scritture'
        $o = Invoke-Sql (Lab-Script 'forward' $labDb $me) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_FORWARD_OK') -and $o.Contains('PROVA_DEI_PERMESSI_OK') -and (Get-Leftover) -eq '0') 'L07 forward OK, prova dei permessi passata e oggetti di prova cancellati'
        $afterF = Get-State
        Check ($afterF.StartsWith('2|5|0|') -and (Get-Part $afterF 4) -eq (Get-Part $pristine 4) -and (Get-Part $afterF 5) -eq (Get-Part $pristine 5)) 'L08 due tabelle e cinque colonne larghe; routine e dati identici a prima'
        $o = Invoke-Sql (Lab-Script 'forward' $labDb $me) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_FORWARD_OK') -and $afterF -eq (Get-State) -and [regex]::Matches($o, ': gia ').Count -eq 7) 'L09 forward ripetuto: nessun cambio'
        $o = Invoke-Sql (Lab-Script 'verify' $labDb $me)
        Check (-not $o.Contains('UTENTI_INTERNAZIONALI_DB_VERIFY_OK')) 'L10 verify dice STOP se mancano routine e trigger'
        $o = Invoke-Sql (Lab-Script 'routine' $labDb $me) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_ROUTINE_OK')) 'L11 routine OK (nove routine e due trigger con le impronte attese)'
        $afterR = Get-State
        $o = Invoke-Sql (Lab-Script 'routine' $labDb $me) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_ROUTINE_OK') -and $afterR -eq (Get-State)) 'L12 routine ripetute: stesso risultato'
    }
    $o = Invoke-Sql (Lab-Script 'verify' $labDb $me)
    Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_VERIFY_OK') -and $o.Contains('mode=READ-ONLY')) 'L13 verify OK, in sola lettura'
    Check ($pristineOrder -eq (Get-Order)) 'L14 nomi, numero e ordine dei parametri delle nove routine come prima'
    $before = Get-State
    $o = Invoke-Sql $behaviour -Write
    Check ((Get-Value $o 'b_fine') -eq 'fine' -and -not $o.Contains('ERROR')) 'L15 salvataggi di prova eseguiti senza errori'
    Check ((Get-Value $o 'u_id') -eq 'ok') 'L16 Newutenti restituisce l id del cliente appena inserito'
    Check ((Get-Value $o 'u_campi') -eq '1/1/1/1/cn/12345678901234567890/Via Prova 1/Citta Prova/PR/SW1A 1AA/CF345678901234567890/tel/cel/msn/sky/fax//1/url/1/1/1/1/1/nota/1/0/0/0/1/0/GB//sdi0000/0/I') 'L17 Newutenti: ogni valore nella sua colonna, partita IVA di 20, codice fiscale di 20, ragione sociale in cinese e cirillico'
    Check ((Get-Value $o 'd_tel') -eq '1/cn2,123456789012345,tel2/Flat 2,Soho') 'L18 Modutenti senza cambio di indirizzo: seconda riga e quartiere restano'
    Check ((Get-Value $o 'd_trigger') -eq 'Flat 2,Soho|N,N,1,en,GB123456789000|Scala B,Centro,en|N,N|N,N|N,N|Scala B,Centro') 'L19 cliente: spazi e maiuscole non contano; indirizzo, CAP, citta, nazione svuotano; la maschera riscrive; da vuoto a vuoto, telefono e provincia non svuotano'
    Check ((Get-Value $o 's_new') -eq '1/1/SW1A 1AA,1/nome,Via Sede 2,London,EC1A 1BB12,LND,zona,note,0,t,f,c,GB') 'L20 Newutentiindirizzi: id della sede appena inserita, CAP di 8 e di 10'
    Check ((Get-Value $o 's_trigger') -eq '1,t2,Floor 3,Mayfair,1|N,N,1|N,N|N,N') 'L21 sede: telefono, spazi e maiuscole non svuotano; indirizzo, CAP e cambio di cliente svuotano; Sospesa resta'
    Check ((Get-Value $o 'c_iban') -eq '1,GB82WEST12345698765432GB82WEST1234,12345,54321,123456789012,X,WESTGB2LXXX,1,GB,agenzia,ks prova banca,0|1,31') 'L22 dati bancari: id appena inserito, IBAN di 34 e di 31'
    Check ((Get-Value $o 'cu') -eq '1/1/0') 'L23 ControllaUtente trova il cliente per partita IVA di 20 e per codice fiscale di 20'
    Check ((Get-Value $o 'doc') -eq '1,12345678901234567890,CF345678901234567890,sede legale,dest,ni,ne,1,EC1A 1BB12|1,123456789012345,sede legale 2') 'L24 documento: partita IVA di 20 salvata, CAP di 10 copiato nella destinazione, modifica'
    Check ((Get-Value $o 'cascata') -eq '0,1,0') 'L25 cancellando la sede (come fa il checkout) o il cliente spariscono i loro dettagli'
    $o = Invoke-Sql $negative -Write -Force
    Check ([regex]::Matches($o, 'ERROR 1406').Count -eq 4 -and [regex]::Matches($o, 'ERROR 1452').Count -eq 2 -and (Get-Value $o 'neg_righe') -eq '0') 'L26 partita IVA di 21, CAP di 11, IBAN di 35: errore, mai taglio; dettagli senza cliente o sede: rifiutati'
    Check ($before -eq (Get-State) -and (Get-Leftover) -eq '0') 'L27 dopo i salvataggi di prova nessuna riga rimasta sul LAB'

    if (-not $applied) {
        # ripresa a meta: una routine e un trigger cancellati come se lo script si fosse fermato fra DROP e CREATE
        [void](Invoke-Sql "DROP PROCEDURE Modutenti; DROP TRIGGER UtentiIndirizziDettagli_au; SELECT 'ok' AS ksval;" -Write)
        $o = Invoke-Sql (Lab-Script 'verify' $labDb $me)
        $o2 = Invoke-Sql (Lab-Script 'routine' $labDb $me) -Write
        Check (-not $o.Contains('UTENTI_INTERNAZIONALI_DB_VERIFY_OK') -and $o2.Contains('UTENTI_INTERNAZIONALI_DB_ROUTINE_OK') -and $afterR -eq (Get-State)) 'L28 ripresa a meta: verify dice STOP, il blocco routine rieseguito rimette tutto'
        # rollback rifiutato: un valore che non sta nelle misure di prima, poi un dettaglio compilato
        [void](Invoke-Sql "INSERT INTO utenticontabili (UtenteId, Iban, Banca) VALUES (0, REPEAT('X', 34), 'ks prova banca'); SELECT 'ok' AS ksval;" -Write)
        $mid = Get-State
        $o = Invoke-Sql ($confSql + (Lab-Script 'rollback' $labDb $me)) -Write -Force
        Check ($mid -eq (Get-State) -and $mid -ne $afterR -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK')) 'L29 rollback con un IBAN di 34 gia salvato: STOP senza scritture'
        [void](Invoke-Sql "DELETE FROM utenticontabili WHERE Banca = 'ks prova banca'; SELECT 'ok' AS ksval;" -Write)
        [void](Invoke-Sql "INSERT INTO utentidettagli (UtentiId, Eori) SELECT MIN(Id), 'KSPROVA' FROM utenti; SELECT 'ok' AS ksval;" -Write)
        $o = Invoke-Sql ($confSql + (Lab-Script 'rollback' $labDb $me)) -Write -Force
        $left = Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM utentidettagli WHERE Eori = 'KSPROVA';") 'ksval'
        Check ($afterR -eq (Get-State) -and $left -eq '1' -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK')) 'L30 rollback con un dettaglio compilato: STOP senza scritture'
        [void](Invoke-Sql "DELETE FROM utentidettagli WHERE Eori = 'KSPROVA'; SELECT 'ok' AS ksval;" -Write)
        $o = Invoke-Sql ($confSql + (Lab-Script 'rollback' $labDb $me)) -Write
        Check ($o.Contains('UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK') -and $pristine -eq (Get-State) -and $pristineCreate -eq (Get-Create) -and $pristineOrder -eq (Get-Order)) 'L31 rollback con conferma: colonne, routine, parametri e dati come all inizio'
        # oggetto estraneo: una colonna con un altra misura
        [void](Invoke-Sql "ALTER TABLE utenti MODIFY COLUMN Piva varchar(15) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL; SELECT 'ok' AS ksval;" -Write)
        $mid = Get-State
        $o = Invoke-Sql (Lab-Script 'forward' $labDb $me) -Write -Force
        $o2 = Invoke-Sql (Lab-Script 'preflight' $labDb $me)
        Check ($mid -eq (Get-State) -and $mid -ne $pristine -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_FORWARD_OK') -and $o2.Contains('STOP: non procedere') -and (Get-Leftover) -eq '0') 'L32 colonna con una misura non prevista: preflight STOP, forward in --force senza scritture'
        [void](Invoke-Sql "ALTER TABLE utenti MODIFY COLUMN Piva varchar(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL; SELECT 'ok' AS ksval;" -Write)
        # routine modificata da altri: corpo diverso da quello letto
        [void](Invoke-Sql ($origMuc.Replace('set parRetVal=parID;', 'set parRetVal=parID+0;')) -Write)
        $mid = Get-State
        $o = Invoke-Sql (Lab-Script 'forward' $labDb $me) -Write -Force
        Check ($mid -eq (Get-State) -and $mid -ne $pristine -and -not $o.Contains('UTENTI_INTERNAZIONALI_DB_FORWARD_OK') -and (Get-Leftover) -eq '0') 'L33 routine con un corpo diverso da quello letto: forward in --force senza scritture'
        [void](Invoke-Sql $origMuc -Write)
    }
} finally {
    if (-not $applied) {
        if ((Get-State) -ne $pristine) {
            Write-Host '  ...  ripristino di emergenza'
            [void](Invoke-Sql "DELETE FROM utenticontabili WHERE Banca = 'ks prova banca'; SELECT 'ok' AS ksval;" -Write -Force)
            [void](Invoke-Sql "DELETE FROM utentidettagli WHERE Eori = 'KSPROVA'; SELECT 'ok' AS ksval;" -Write -Force)
            [void](Invoke-Sql "DROP TABLE IF EXISTS keepstore_prova_utenti_figlia; DROP TABLE IF EXISTS keepstore_prova_utenti; SELECT 'ok' AS ksval;" -Write -Force)
            [void](Invoke-Sql "SET @ks_c = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(15)') = 1, 'ALTER TABLE utenti MODIFY COLUMN Piva varchar(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT 1');`nPREPARE ks_cs FROM @ks_c;`nEXECUTE ks_cs;`nDEALLOCATE PREPARE ks_cs;`nSELECT 'ok' AS ksval;" -Write -Force)
            [void](Invoke-Sql $origMuc -Write -Force)
            if (-not (Get-State).StartsWith('0|0|0|')) {
                [void](Invoke-Sql (Lab-Script 'routine' $labDb $me) -Write -Force)
                [void](Invoke-Sql ($confSql + (Lab-Script 'rollback' $labDb $me)) -Write -Force)
            }
        }
    }
    $endOk = ((Get-State) -eq $pristine -and (Get-Create) -eq $pristineCreate -and (Get-Leftover) -eq '0')
    Check $endOk 'L34 LAB come all inizio (colonne, routine, trigger, dati, SHOW CREATE TABLE, nessun oggetto di prova)'
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($labFails.Count -gt 0) { Write-Host ('UTENTI_INTERNAZIONALI_DB FAIL (LAB): ' + $labFails.Count); exit 1 }
if ($staticFails.Count -gt 0) { Write-Host 'UTENTI_INTERNAZIONALI_DB FAIL (statico)'; exit 1 }
Write-Host 'UTENTI_INTERNAZIONALI_DB PASS'
exit 0
