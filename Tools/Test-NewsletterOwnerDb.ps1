[CmdletBinding()]
param([switch]$SkipMutants, [string]$MutantFilter = '')

# NEWSLETTER-DB-OWNER-1A. Prova degli script di docs/NEWSLETTER_OWNER_DB_SCRIPTS.md sul database LAB locale (identita verificata da Tools\Invoke-KeepStoreLabSql.ps1),
# sopra NEWSLETTER-TABLE-1A e NEWSLETTER-VIEWS-1A installati con un sql_mode DIVERSO da quello della sessione che esegue il forward:
#  - controlli sul testo: solo ASCII, nessun DEFINER/USE, nomi provvisori fuori dal prefisso NewsletterUtenti_, prova dei permessi prima di ogni DROP,
#    ogni trigger sostituito con un provvisorio creato PRIMA del DROP, lock_wait_timeout;
#  - impronte: il testo dei documenti (con commenti e CRLF) e il corpo memorizzato danno la stessa impronta, uguale alle costanti dello script;
#  - preflight, forward, verify: oggetti ricreati (CREATED cambiato), sql_mode e set di caratteri originali conservati, trigger ultimi nel loro ordine,
#    nessun oggetto provvisorio o di prova, newsletter_iscritti identica, viste ricreate, sincronizzazione su clienti sintetici;
#  - forward rieseguito; ripresa dopo un'interruzione prima di ogni passo; riparazione (funzione o trigger mancante) solo con il flag;
#  - STOP senza scrivere con: oggetto mancante senza flag, trigger con corpo diverso, impostazioni miste; verify si ferma con un provvisorio rimasto;
#  - mutazioni del forward (una per volta): la prova deve fallire.
# Limiti dichiarati (LAB: log binario spento, un solo account): non prova l'errore 1419, i permessi reali di ks_taikun, ne un proprietario davvero diverso.
# Alla fine il LAB torna allo stato iniziale (vecchie viste di prova come prima, nessun oggetto della newsletter). Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-newsletterowner-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
$script:quiet = $false
function Check([bool]$ok, [string]$name) {
    if ($ok) { if (-not $script:quiet) { Write-Host ('  ok ' + $name) } }
    else { $failures.Add($name); if (-not $script:quiet) { Write-Host ('  FAIL ' + $name) } }
}
function Get-Doc([string]$docName) { return [IO.File]::ReadAllText((Join-Path $root ('docs\' + $docName)), $utf8) }
function Get-Scripts([string]$doc, [string]$prefix, [string[]]$kinds) {
    $r = @{}
    foreach ($k in $kinds) {
        $m = [regex]::Match($doc, '(?s)## ' + [regex]::Escape($prefix + $k) + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
        if (-not $m.Success) { throw ('script non trovato nel documento: ' + $prefix + $k) }
        $r[$k] = ($m.Groups[1].Value -replace '\r\n', "`n")
    }
    return $r
}
$tabDoc = Get-Doc 'NEWSLETTER_DB_SCRIPTS.md'
$viewsDoc = Get-Doc 'NEWSLETTER_VIEWS_DB_SCRIPTS.md'
$tab = Get-Scripts $tabDoc '20261129_NEWSLETTER_TABLE_1A_' @('forward', 'rollback')
$vws = Get-Scripts $viewsDoc '20261129_NEWSLETTER_VIEWS_1A_' @('forward', 'rollback')
$ownDocPath = Join-Path $root 'docs\NEWSLETTER_OWNER_DB_SCRIPTS.md'
if (-not (Test-Path -LiteralPath $ownDocPath)) { Write-Host 'NEWSLETTER_OWNER FAIL (documento docs/NEWSLETTER_OWNER_DB_SCRIPTS.md assente)'; exit 1 }
$own = Get-Scripts (Get-Doc 'NEWSLETTER_OWNER_DB_SCRIPTS.md') '20261130_NEWSLETTER_OWNER_1A_' @('preflight', 'forward', 'verify')

function Invoke-Sql([string]$sql, [switch]$Write) {
    $f = Join-Path $tmp ([Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, "SET SESSION max_execution_time = 120000;`n" + $sql, $utf8)
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        if ($Write) { $o = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f -Write 2>&1 }
        else { $o = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f 2>&1 }
    } finally { $ErrorActionPreference = $prev; Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
    return (@($o | ForEach-Object { [string]$_ }) -join "`n")
}
function Failed([string]$out) { return ($out -match '(?m)^stderr:' -or $out -match 'ERROR \d+' -or $out -notmatch 'client exit=0') }
function Get-Value([string]$sql) {
    $out = Invoke-Sql $sql
    if (Failed $out) { return '<ERRORE>' }
    $lines = @($out -split "`n" | Where-Object { $_ -ne '' -and $_ -notmatch '^mode=' })
    if ($lines.Count -lt 2) { return '' }
    $v = $lines[$lines.Count - 1].Trim()
    if ($v -eq 'NULL') { return '' }
    return $v
}
function Run-Write([string]$sql) { $o = Invoke-Sql $sql -Write; return (-not (Failed $o)) }
function Get-Has([string]$name) { return (Get-Value "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '$name'") }
function Get-Between([string]$text, [int]$from, [int]$to) {
    $a = [regex]::Match($text, '(?m)^-- STEP ' + $from + ' '); $b = [regex]::Match($text, '(?m)^-- STEP ' + $to + ' ')
    if (-not $a.Success -or -not $b.Success) { throw ('passi non trovati: ' + $from + '-' + $to) }
    return $text.Substring($a.Index, $b.Index - $a.Index)
}
function Get-ForwardBefore([int]$step, [string]$text) {
    $m = [regex]::Match($text, '(?m)^-- STEP ' + $step + ' ')
    if (-not $m.Success) { throw ('passo non trovato: ' + $step) }
    return $text.Substring(0, $m.Index)
}

# sql_mode degli oggetti "originali" (diverso da quello della sessione del forward: il forward deve copiare quello degli oggetti)
$modeX = 'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION'
$setX = "SET SESSION sql_mode = '$modeX';`n"
$repair = "SET @KeepStoreRepairNewsletterOwner = 1;`n"
# Oggetti canonici come li avevano creati TABLE-1A e VIEWS-1A: routine, trigger e vista iscritti di TABLE (passi 3-5), vista destinatari e trigger _au di VIEWS (passi 4-5)
$canonical = $setX + (Get-Between $tab['forward'] 3 6) + "`n" + (Get-Between $vws['forward'] 4 6)
function Restore-Canonical { return (Run-Write $canonical) }

$isProva = "TABLE_NAME REGEXP '^[1-9][0-9]*_' AND TABLE_NAME NOT LIKE '%ksnltest%'"
function Get-OldViews { return (Get-Value "SELECT COALESCE(GROUP_CONCAT(CONCAT(TABLE_NAME, '=', CRC32(VIEW_DEFINITION)) ORDER BY TABLE_NAME SEPARATOR ';'), '') FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND $isProva") }
$script:orig = @()
function Restore-Original {
    foreach ($o in $script:orig) {
        if ((Get-Has $o.Name) -eq '0') { $null = Invoke-Sql ('CREATE VIEW `' + $o.Name.Replace('`', '``') + '` AS ' + $o.Def + ';') -Write }
    }
}
function Remove-Synthetic {
    $sql = "DELETE FROM utenti WHERE RagioneSociale = 'KSNLTEST'; DELETE FROM logoperazioni WHERE Descrizione LIKE '%KSNLTEST%';"
    if ((Get-Has 'newsletter_iscritti') -eq '1') { $sql += " DELETE FROM newsletter_iscritti WHERE Email LIKE '%example.test%';" }
    $null = Invoke-Sql $sql -Write
}
$cleanupExtra = "DROP TRIGGER IF EXISTS KeepStoreTmpNewsletter_bi; DROP TRIGGER IF EXISTS KeepStoreTmpNewsletter_bu; DROP TRIGGER IF EXISTS KeepStoreTmpNewsletter_ai; DROP TRIGGER IF EXISTS KeepStoreTmpNewsletter_au; DROP TRIGGER IF EXISTS KeepStoreTmpNewsletter_ad;`nDROP TABLE IF EXISTS keepstore_prova_proprietario; DROP PROCEDURE IF EXISTS KeepStoreProvaProprietarioScrive; DROP FUNCTION IF EXISTS KeepStoreProvaProprietarioMinuscole;`n"
function Rollback-All {
    $null = Invoke-Sql $cleanupExtra -Write
    $null = Invoke-Sql $vws['rollback'] -Write
    $null = Invoke-Sql ("SET @KeepStoreConfirmDropNewsletter = 1;`n" + $tab['rollback']) -Write
}

$trg = @('NewsletterUtenti_bi', 'NewsletterUtenti_bu', 'NewsletterUtenti_ai', 'NewsletterUtenti_au', 'NewsletterUtenti_ad')
$rtn = @('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')
$inTrg = "('" + ($trg -join "', '") + "')"
$inRtn = "('" + ($rtn -join "', '") + "')"
function Get-Created {
    return (Get-Value ("SELECT CONCAT((SELECT GROUP_CONCAT(CONCAT(ROUTINE_NAME, '=', CREATED) ORDER BY ROUTINE_NAME) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN $inRtn), ';', " +
        "(SELECT GROUP_CONCAT(CONCAT(TRIGGER_NAME, '=', CREATED) ORDER BY TRIGGER_NAME) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN $inTrg))"))
}
function Get-Modes {
    return (Get-Value ("SELECT GROUP_CONCAT(DISTINCT m ORDER BY m SEPARATOR ';') FROM (SELECT CONCAT_WS('|', SQL_MODE, CHARACTER_SET_CLIENT, COLLATION_CONNECTION) m FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN $inRtn " +
        "UNION ALL SELECT CONCAT_WS('|', SQL_MODE, CHARACTER_SET_CLIENT, COLLATION_CONNECTION) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN $inTrg) x"))
}
function Get-NotLast {
    return (Get-Value ("SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN $inTrg AND t.ACTION_ORDER < " +
        "(SELECT MAX(t2.ACTION_ORDER) FROM information_schema.TRIGGERS t2 WHERE t2.TRIGGER_SCHEMA = t.TRIGGER_SCHEMA AND t2.EVENT_OBJECT_TABLE = t.EVENT_OBJECT_TABLE AND t2.ACTION_TIMING = t.ACTION_TIMING AND t2.EVENT_MANIPULATION = t.EVENT_MANIPULATION)"))
}
function Get-Leftovers {
    return (Get-Value ("SELECT (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND (TRIGGER_NAME LIKE 'KeepStoreTmp%' OR TRIGGER_NAME LIKE 'KeepStoreProva%'))" +
        " + (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'KeepStoreProva%') + (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'keepstore_prova_proprietario')"))
}
function Get-Iscritti { return (Get-Value "SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', Id, AziendeId, Email, Iscritto, ConsensoVerificato, DisiscrittoEsplicito, IscrittoDiretto, Origine, DataIscrizione, DataDisiscrizione, DataConsenso, UtentiId))), 0)) FROM newsletter_iscritti") }
$marker = 'KSOWNERMARCATORE'
$markViews = "CREATE OR REPLACE VIEW vnewsletter_iscritti AS SELECT n.Id, '$marker' AS Marcatore FROM newsletter_iscritti n;`nCREATE OR REPLACE VIEW vnewsletter_destinatari AS SELECT n.AziendeId, '$marker' AS Marcatore FROM newsletter_iscritti n;`n"
function Get-ViewsMarked { return (Get-Value "SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari') AND VIEW_DEFINITION LIKE '%$marker%'") }
function Get-ViewsCount { return (Get-Value "SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari')") }
function Get-AllOwned { return (Get-Value ("SELECT (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN $inRtn AND DEFINER = CURRENT_USER()) + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN $inTrg AND DEFINER = CURRENT_USER()) + (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari') AND DEFINER = CURRENT_USER())")) }

# Stato "dopo il forward": tutto quello che si puo osservare sul LAB. Restituisce il numero di fallimenti.
function Check-After([string]$createdBefore, [string]$iscrittiBefore) {
    $before = $failures.Count
    $c = Get-Created
    $parts = @{}
    foreach ($p in ($c -replace ';', ',').Split(',')) { $kv = $p.Split('='); if ($kv.Count -eq 2) { $parts[$kv[0]] = $kv[1] } }
    $old = @{}
    foreach ($p in ($createdBefore -replace ';', ',').Split(',')) { $kv = $p.Split('='); if ($kv.Count -eq 2) { $old[$kv[0]] = $kv[1] } }
    $changed = 0
    foreach ($n in ($trg + $rtn)) { if ($parts.ContainsKey($n) -and $old.ContainsKey($n) -and $parts[$n] -ne $old[$n]) { $changed++ } }
    Check ($changed -eq 8) ('3 routine e 5 trigger ricreati (CREATED cambiato: ' + $changed + '/8)')
    Check ((Get-Modes) -eq ($modeX + '|utf8mb4|utf8mb4_0900_ai_ci')) ('impostazioni originali conservate: ' + (Get-Modes))
    Check ((Get-NotLast) -eq '0') 'trigger della newsletter ultimi nel loro momento ed evento'
    Check ((Get-Leftovers) -eq '0') 'nessun oggetto provvisorio o di prova'
    Check ((Get-Iscritti) -eq $iscrittiBefore) 'newsletter_iscritti identica'
    Check ((Get-ViewsCount) -eq '2' -and (Get-ViewsMarked) -eq '0') 'due viste presenti e ricreate con il testo canonico'
    Check ((Get-AllOwned) -eq '10') '10 oggetti dell utente collegato'
    Check ((Invoke-Sql $own['verify']) -match 'NEWSLETTER_OWNER_VERIFY_OK') 'verify OK'
    return ($failures.Count - $before)
}
function Ins([int]$az, [string]$tag, [string]$email, [int]$nl) {
    return "INSERT INTO utenti (AziendeId, RagioneSociale, CognomeNome, Email, NewsLetter, UtentiTipoId, Listino) VALUES ($az, 'KSNLTEST', '$tag', '$email', $nl, 1, 1);`n"
}
function Iscr([int]$az, [string]$email) { return (Get-Value "SELECT CONCAT(Iscritto, DisiscrittoEsplicito) FROM newsletter_iscritti WHERE AziendeId = $az AND Email = '$email'") }
function Flag([string]$tag) { return (Get-Value "SELECT NewsLetter FROM utenti WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = '$tag'") }
function Run-Scenarios {
    $before = $failures.Count
    Remove-Synthetic
    $null = Run-Write (Ins 1 'o1' 'o1@example.test' 1)
    Check ((Iscr 1 'o1@example.test') -eq '10') 'S1 nuovo cliente iscritto = riga iscritta (trigger _ai)'
    $null = Run-Write "CALL NewsletterImposta(1, 'o1@example.test', 0, 'gestionale', 0, @r);"
    Check ((Iscr 1 'o1@example.test') -eq '01' -and (Flag 'o1') -eq '0') 'S2 disiscrizione esplicita = riga disiscritta e flag del cliente a 0'
    $null = Run-Write "UPDATE utenti SET NewsLetter = 1 WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'o1';"
    Check ((Flag 'o1') -eq '0' -and (Iscr 1 'o1@example.test') -eq '01') 'S3 salvataggio con flag 1 dopo la disiscrizione = flag rimesso a 0 (trigger _bu)'
    $null = Run-Write (Ins 1 'o2' 'o2@example.test' 1)
    $null = Run-Write "UPDATE utenti SET Email = 'o2b@example.test' WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'o2';"
    Check ((Iscr 1 'o2@example.test') -eq '00' -and (Iscr 1 'o2b@example.test') -eq '10') 'S4 cambio di e-mail = vecchio indirizzo non iscritto, nuovo iscritto (trigger _au)'
    $null = Run-Write "DELETE FROM utenti WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'o2';"
    Check ((Iscr 1 'o2b@example.test') -eq '00') 'S5 cliente cancellato = indirizzo non iscritto (trigger _ad)'
    $null = Run-Write (Ins 1 'o3' 'o3@example.test' 1)
    $null = Run-Write "CALL NewsletterImposta(1, 'o3@example.test', 0, 'gestionale', 0, @r);"
    $null = Run-Write (Ins 1 'o4' 'O3@Example.TEST' 1)
    Check ((Flag 'o4') -eq '0') 'S6 nuovo cliente con un indirizzo disiscritto = flag rimesso a 0 (trigger _bi)'
    Remove-Synthetic
    return ($failures.Count - $before)
}

try {
    Write-Host '(0) controlli sul testo degli script'
    $all = $own['preflight'] + $own['forward'] + $own['verify']
    Check ($all -notmatch '[^\x09\x0A\x0D\x20-\x7E]') 'script solo ASCII'
    Check ($all -notmatch '(?i)CREATE\s+(OR\s+REPLACE\s+)?(ALGORITHM\s*=\s*\w+\s+)?DEFINER' -and $all -notmatch '(?i)SQL\s+SECURITY\s+INVOKER' -and $all -notmatch '(?im)^\s*USE\s') 'nessuna clausola DEFINER e nessun USE'
    Check ($all -notmatch '(?i)taikun|keepstore_regorder|adminroot|ks_claude') 'nessun nome di database o di account'
    Check ($all -notmatch 'NewsletterUtenti_tmp' -and $own['forward'] -match 'KeepStoreTmpNewsletter_') 'nomi provvisori fuori dal prefisso NewsletterUtenti_'
    Check ($own['forward'] -match 'lock_wait_timeout\s*=\s*10') 'lock_wait_timeout = 10 nel forward'
    $fw = $own['forward']
    $iProva = $fw.IndexOf('INSERT INTO keepstore_prova_proprietario')
    $iDrop = [regex]::Match($fw, 'DROP (FUNCTION|PROCEDURE|TRIGGER) IF EXISTS `Newsletter').Index
    Check ($iProva -gt 0 -and $iDrop -gt $iProva) 'prova dei permessi prima di ogni DROP di un oggetto vero'
    $swapOk = $true
    foreach ($t in $trg) {
        $sfx = $t.Substring($t.Length - 2)
        $a = $fw.IndexOf('CREATE TRIGGER IF NOT EXISTS `KeepStoreTmpNewsletter_' + $sfx + '`')
        $b = $fw.IndexOf('DROP TRIGGER IF EXISTS `' + $t + '`')
        $c = $fw.IndexOf('CREATE TRIGGER `' + $t + '`')
        $d = $fw.IndexOf('DROP TRIGGER `KeepStoreTmpNewsletter_' + $sfx + '`')
        if (-not ($a -ge 0 -and $a -lt $b -and $b -lt $c -and $c -lt $d)) { $swapOk = $false }
    }
    Check $swapOk 'ogni trigger: provvisorio creato, originale tolto, originale ricreato, provvisorio tolto (in quest ordine)'
    Check ($fw -notmatch 'LOCK TABLES') 'nessun LOCK TABLES'
    # un'istruzione vuota (delimitatore doppio o ';' isolato) ferma SQLyog con 'Query was empty' anche se il client mysql la ignora
    Check ($all -notmatch '\$\$\s*\$\$' -and $all -notmatch '(?m)^\s*;\s*$' -and $all -notmatch ';\s*;') 'nessuna istruzione vuota'

    Write-Host 'preparazione: LAB allo stato iniziale, poi TABLE-1A e VIEWS-1A con sql_mode diverso'
    Remove-Synthetic
    Rollback-All
    $defs = Invoke-Sql "SELECT TABLE_NAME, VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND $isProva ORDER BY TABLE_NAME;"
    $script:orig = @($defs -split "`n" | Where-Object { $_ -match '^[1-9][0-9]*_[^\t]*\t' } | ForEach-Object { $p = $_.Split("`t"); New-Object PSObject -Property @{ Name = $p[0]; Def = $p[1] } })
    $old0 = Get-OldViews
    Check ($script:orig.Count -ge 1 -and (Get-Has 'newsletter_iscritti') -eq '0') ('stato iniziale: ' + $script:orig.Count + ' viste di prova, nessun oggetto della newsletter')
    $sessMode = Get-Value 'SELECT @@session.sql_mode'
    Check ($sessMode -ne $modeX) 'il forward gira con un sql_mode diverso da quello degli oggetti originali'
    $o = Invoke-Sql ($setX + $tab['forward']) -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_DB_FORWARD_OK') 'TABLE-1A installato'
    $o = Invoke-Sql ($setX + $vws['forward']) -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_VIEWS_FORWARD_OK') 'VIEWS-1A installato'

    Write-Host '(1) impronte'
    $normalize = "MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(x USING utf8mb4), CHAR(13 USING utf8mb4), ''), CONCAT('--[^', CHAR(10 USING utf8mb4), ']*'), ''), '[[:space:]]+', ' ')))"
    $m = [regex]::Match($viewsDoc, '(?s)CREATE TRIGGER `NewsletterUtenti_au`[^\n]*FOR EACH ROW\r?\n(BEGIN.*?END)\$\$')
    $rawHex = -join ($utf8.GetBytes($m.Groups[1].Value) | ForEach-Object { $_.ToString('x2') })
    Check ($m.Groups[1].Value -match "`r`n" -and $m.Groups[1].Value -match '-- ') 'testo del documento con CRLF e commenti'
    $fpDoc = Get-Value ('SELECT ' + $normalize.Replace('CONVERT(x', "CONVERT(X'" + $rawHex + "'") + ' AS f')
    $fpLab = Get-Value ("SELECT " + $normalize.Replace('CONVERT(x', 'CONVERT(ACTION_STATEMENT') + " FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME = 'NewsletterUtenti_au'")
    Check ($fpDoc -match '^[0-9a-f]{32}$' -and $fpDoc -eq $fpLab -and $own['forward'].Contains($fpLab)) ('impronta del documento = impronta del corpo memorizzato = costante dello script (' + $fpLab + ')')

    Write-Host '(2) preflight, forward, verify'
    $created0 = Get-Created
    $iscritti0 = Get-Iscritti
    $o = Invoke-Sql $own['preflight']
    Check ($o -match 'NEWSLETTER_OWNER_PREFLIGHT_OK') 'preflight OK'
    $null = Run-Write $markViews
    Start-Sleep -Seconds 2
    $o = Invoke-Sql $own['forward'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_OWNER_FORWARD_OK') 'forward OK'
    $null = Check-After $created0 $iscritti0
    $null = Run-Scenarios

    Write-Host '(3) rieseguito, interruzioni, riparazione, arresti'
    $iscritti1 = Get-Iscritti
    $c1 = Get-Created
    Start-Sleep -Seconds 2
    $o = Invoke-Sql $own['forward'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_OWNER_FORWARD_OK' -and (Get-Modes) -eq ($modeX + '|utf8mb4|utf8mb4_0900_ai_ci') -and (Get-Iscritti) -eq $iscritti1 -and (Invoke-Sql $own['verify']) -match 'NEWSLETTER_OWNER_VERIFY_OK') 'forward rieseguito: OK, impostazioni e dati invariati'
    $steps = @([regex]::Matches($own['forward'], '(?m)^-- STEP (\d+) ') | ForEach-Object { [int]$_.Groups[1].Value })
    Check ($steps.Count -ge 5) ('passi del forward: ' + $steps.Count)
    foreach ($s in $steps) {
        $p = Invoke-Sql (Get-ForwardBefore $s $own['forward']) -Write
        $o = Invoke-Sql $own['forward'] -Write
        Check ((-not (Failed $p)) -and (-not (Failed $o)) -and $o -match 'NEWSLETTER_OWNER_FORWARD_OK' -and (Get-Leftovers) -eq '0' -and (Invoke-Sql $own['verify']) -match 'NEWSLETTER_OWNER_VERIFY_OK') ('ripresa dopo un interruzione prima del passo ' + $s)
    }
    # interruzione dentro il passo dei trigger: provvisorio creato, originale tolto
    $tmpAu = [regex]::Match($own['forward'], '(?s)CREATE TRIGGER IF NOT EXISTS `KeepStoreTmpNewsletter_au`.*?END\$\$').Value
    $null = Run-Write ($setX + "DELIMITER `$`$`n" + $tmpAu + "`nDROP TRIGGER IF EXISTS ``NewsletterUtenti_au```$`$`nDELIMITER ;`n")
    $c2 = Get-Created
    $o = Invoke-Sql $own['forward'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION' -and $o -notmatch 'NEWSLETTER_OWNER_FORWARD_OK' -and (Get-Created) -eq $c2) 'trigger mancante senza flag: STOP senza scrivere'
    $o = Invoke-Sql ($repair + $own['forward']) -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_OWNER_FORWARD_OK' -and (Get-Leftovers) -eq '0' -and (Get-NotLast) -eq '0' -and (Invoke-Sql $own['verify']) -match 'NEWSLETTER_OWNER_VERIFY_OK') 'trigger mancante con il flag: riparato'
    $null = Run-Write 'DROP FUNCTION NewsletterEmail;'
    $o = Invoke-Sql $own['forward'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION' -and (Get-Value "SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterEmail'") -eq '0') 'funzione mancante senza flag: STOP'
    $o = Invoke-Sql ($repair + $own['forward']) -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_OWNER_FORWARD_OK' -and (Invoke-Sql $own['verify']) -match 'NEWSLETTER_OWNER_VERIFY_OK' -and (Get-Modes) -eq ($modeX + '|utf8mb4|utf8mb4_0900_ai_ci')) 'funzione mancante con il flag: riparata'
    # trigger con un corpo diverso
    $null = Run-Write ($setX + "DROP TRIGGER NewsletterUtenti_bu;`nCREATE TRIGGER NewsletterUtenti_bu BEFORE UPDATE ON utenti FOR EACH ROW SET NEW.NewsLetter = NEW.NewsLetter;`n")
    $c3 = Get-Created
    $o = Invoke-Sql ($repair + $own['forward']) -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION' -and (Get-Created) -eq $c3) 'trigger con un corpo diverso: STOP senza scrivere (anche con il flag)'
    $o = Invoke-Sql $own['preflight']
    Check ($o -notmatch 'NEWSLETTER_OWNER_PREFLIGHT_OK') 'trigger con un corpo diverso: preflight non OK'
    $null = Restore-Canonical
    # impostazioni miste
    $null = Run-Write ("SET SESSION sql_mode = 'NO_ENGINE_SUBSTITUTION';`n" + "DROP TRIGGER NewsletterUtenti_ad;`n" + "DELIMITER `$`$`n" + [regex]::Match($tab['forward'], '(?s)CREATE TRIGGER `NewsletterUtenti_ad`.*?END\$\$').Value + "`nDELIMITER ;`n")
    $c4 = Get-Created
    $o = Invoke-Sql $own['forward'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION' -and (Get-Created) -eq $c4) 'impostazioni miste fra gli oggetti: STOP senza scrivere'
    $null = Restore-Canonical
    # verify con un provvisorio rimasto
    $o0 = Invoke-Sql $own['forward'] -Write
    $null = Run-Write ($setX + "DELIMITER `$`$`n" + $tmpAu + "`nDELIMITER ;`n")
    $o = Invoke-Sql $own['verify']
    Check ((-not (Failed $o0)) -and $o -notmatch 'NEWSLETTER_OWNER_VERIFY_OK') 'verify non OK con un trigger provvisorio rimasto'
    $o = Invoke-Sql $own['forward'] -Write
    Check ($o -match 'NEWSLETTER_OWNER_FORWARD_OK' -and (Get-Leftovers) -eq '0') 'forward con un provvisorio rimasto (stesso corpo): OK e provvisorio tolto'
    $null = Run-Write 'CREATE TABLE keepstore_prova_proprietario (Id int NOT NULL PRIMARY KEY);'
    $o = Invoke-Sql $own['forward'] -Write
    Check ($o -match 'NEWSLETTER_OWNER_FORWARD_OK' -and (Get-Leftovers) -eq '0') 'forward con una tabella di prova rimasta: OK e prova tolta'

    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(4) mutanti'
        # scenario: normale = oggetti canonici con sql_mode originale e viste marcate; diverso = trigger _bu con un corpo diverso; mancante = funzione assente senza flag
        $mutants = @(
            @('sql-mode-non-copiato', 'SET SESSION sql_mode = COALESCE(@ks_mode, @@session.sql_mode);', 'SET SESSION sql_mode = @@session.sql_mode;', 'normale'),
            @('provvisorio-non-tolto', 'DROP TRIGGER `KeepStoreTmpNewsletter_ai`$$', 'DO 0$$', 'normale'),
            @('routine-non-ricreata', ('DROP PROCEDURE IF EXISTS `NewsletterRicalcola`$$' + "`n" + 'CREATE PROCEDURE `NewsletterRicalcola`'), 'CREATE PROCEDURE IF NOT EXISTS `NewsletterRicalcola`', 'normale'),
            @('vista-saltata', 'CREATE OR REPLACE VIEW vnewsletter_destinatari AS', 'CREATE OR REPLACE VIEW ks_owner_mutante AS', 'normale'),
            @('impronta-sempre-vera', 'SET @ks_t_ok = IF(@ks_t_diversi = 0', 'SET @ks_t_ok = IF(1 = 1', 'diverso'),
            @('flag-ignorato', 'OR (@ks_t_presenti = 5 AND @ks_r_presenti = 3)', 'OR 1 = 1', 'mancante'),
            @('trigger-non-ultimo-ignorato', 'AND @ks_t_non_ultimi = 0', 'AND 1 = 1', 'nonultimo')
        )
        $killed = 0; $count = 0
        foreach ($mu in $mutants) {
            if ($MutantFilter -ne '' -and $mu[0] -notlike $MutantFilter) { continue }
            $count++
            if (-not $own['forward'].Contains($mu[1])) { $failures.Add('mutante ' + $mu[0] + ': testo da mutare non trovato'); Write-Host ('  FAIL mutante ' + $mu[0] + ': testo non trovato'); continue }
            $mf = $own['forward'].Replace($mu[1], $mu[2])
            $null = Invoke-Sql ($cleanupExtra + 'DROP VIEW IF EXISTS ks_owner_mutante;') -Write
            $null = Restore-Canonical
            $null = Run-Write $markViews
            $script:quiet = $true
            $before = $failures.Count
            if ($mu[3] -eq 'normale') {
                $cb = Get-Created; $ib = Get-Iscritti
                Start-Sleep -Seconds 2
                $o = Invoke-Sql $mf -Write
                Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_OWNER_FORWARD_OK') 'forward mutato OK'
                $null = Check-After $cb $ib
            } elseif ($mu[3] -eq 'diverso') {
                $null = Run-Write ($setX + "DROP TRIGGER NewsletterUtenti_bu;`nCREATE TRIGGER NewsletterUtenti_bu BEFORE UPDATE ON utenti FOR EACH ROW SET NEW.NewsLetter = NEW.NewsLetter;`n")
                $o = Invoke-Sql $mf -Write
                Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION') 'STOP con un corpo diverso'
            } elseif ($mu[3] -eq 'mancante') {
                $null = Run-Write 'DROP FUNCTION NewsletterEmail;'
                $o = Invoke-Sql $mf -Write
                Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION') 'STOP con un oggetto mancante senza flag'
            } else {
                # un trigger del gestionale creato DOPO quello della newsletter: il forward non deve cambiare l'ordine
                $null = Run-Write 'CREATE TRIGGER KsOwnerGestionaleDopo AFTER DELETE ON utenti FOR EACH ROW SET @ks_owner_x = 0;'
                $o = Invoke-Sql $mf -Write
                Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION') 'STOP con un trigger della newsletter non ultimo'
                $null = Run-Write 'DROP TRIGGER IF EXISTS KsOwnerGestionaleDopo;'
            }
            $n = $failures.Count - $before
            $script:quiet = $false
            for ($i = 0; $i -lt $n; $i++) { $failures.RemoveAt($failures.Count - 1) }
            if ($n -gt 0) { $killed++; Write-Host ('  ok   mutante ' + $mu[0] + ' ucciso') } else { $failures.Add('mutante ' + $mu[0] + ' SOPRAVVISSUTO'); Write-Host ('  FAIL mutante ' + $mu[0] + ' SOPRAVVISSUTO') }
        }
        $null = Invoke-Sql ($cleanupExtra + 'DROP VIEW IF EXISTS ks_owner_mutante; DROP TRIGGER IF EXISTS KsOwnerGestionaleDopo;') -Write
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $count)
    }
}
finally {
    $script:quiet = $false
    try {
        Remove-Synthetic
        $null = Invoke-Sql 'DROP VIEW IF EXISTS ks_owner_mutante; DROP TRIGGER IF EXISTS KsOwnerGestionaleDopo;' -Write
        Rollback-All
        Restore-Original
        if ($script:orig.Count -gt 0) {
            Check ((Get-OldViews) -eq $old0 -and (Get-Has 'newsletter_iscritti') -eq '0' -and (Get-Has 'newsletter_viste_archivio') -eq '0' -and (Get-Leftovers) -eq '0') 'stato finale uguale a quello iniziale'
        }
    } catch { $failures.Add('pulizia finale: ' + $_.Exception.Message) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count -gt 0) { Write-Host ('NEWSLETTER_OWNER FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'NEWSLETTER_OWNER PASS'
