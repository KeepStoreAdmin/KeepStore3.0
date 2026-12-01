[CmdletBinding()]
param([switch]$SkipMutants, [string]$MutantFilter = '')

# NEWSLETTER-ORIGIN-1A. Prova degli script di docs/NEWSLETTER_ORIGIN_DB_SCRIPTS.md sul database LAB locale (identita verificata da Tools\Invoke-KeepStoreLabSql.ps1),
# sopra NEWSLETTER-TABLE-1A, NEWSLETTER-VIEWS-1A e NEWSLETTER-DOUBLE-OPTIN-1A VERI (estratti dai documenti), installati con un sql_mode diverso da quello della sessione:
#  - controlli sul testo: solo ASCII, nessun DEFINER/USE, nessun nome di database o account, nessuna istruzione vuota, impronte nel testo;
#  - ROSSO prima: colonna presente e routine vecchia, consenso confermato dal link e-mail = provenienza vuota (il difetto);
#  - preflight, forward, verify; percorsi veri: link e-mail (Richiedi + Esegui), gestionale su riga importata, iscrizione senza consenso, disiscrizione,
#    secondo consenso, origine vuota o NULL, indirizzo senza cliente, rifiuti -1/-2/-3/-5, altra azienda, trigger dei clienti, vista;
#  - forward rieseguito, ripresa dopo un'interruzione prima di ogni passo, riparazione con il flag, arresti senza scrivere (routine diversa, colonna diversa,
#    vista diversa, vista destinatari mancante = OWNER non applicato, routine mancante senza flag); rollback (consenso nuovo = provenienza azzerata) e forward di nuovo;
#  - mutazioni degli script (una per volta): la prova deve fallire.
# Limiti dichiarati (LAB: un solo account, log binario spento): non prova un proprietario davvero diverso ne i permessi reali di ks_taikun.
# Scrive solo righe sintetiche (RagioneSociale KSNLTEST, indirizzi @example.test) e gli oggetti delle migrazioni; alla fine il LAB torna allo stato iniziale. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-newsletterorigin-' + [Guid]::NewGuid().ToString('N'))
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
$tab = Get-Scripts (Get-Doc 'NEWSLETTER_DB_SCRIPTS.md') '20261129_NEWSLETTER_TABLE_1A_' @('forward', 'rollback')
$vws = Get-Scripts (Get-Doc 'NEWSLETTER_VIEWS_DB_SCRIPTS.md') '20261129_NEWSLETTER_VIEWS_1A_' @('forward', 'rollback')
$opt = Get-Scripts (Get-Doc 'NEWSLETTER_OPTIN_DB_SCRIPTS.md') '20261130_NEWSLETTER_OPTIN_1A_' @('forward', 'rollback')
$docPath = Join-Path $root 'docs\NEWSLETTER_ORIGIN_DB_SCRIPTS.md'
if (-not (Test-Path -LiteralPath $docPath)) { Write-Host 'NEWSLETTER_ORIGIN FAIL (documento docs/NEWSLETTER_ORIGIN_DB_SCRIPTS.md assente)'; exit 1 }
$org = Get-Scripts (Get-Doc 'NEWSLETTER_ORIGIN_DB_SCRIPTS.md') '20261201_NEWSLETTER_ORIGIN_1A_' @('preflight', 'forward', 'verify', 'rollback')
$fpTable = 'd305fc676ef2a5aa00b448c252d0d207'
$fpOrigin = 'cf1ccb3f7f7f50376cdb37b39b7c7775'
$fpRollback = '05eff1d0f317be7092a2ddd1eebd803e'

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
function Get-Value([string]$sql, [switch]$Write) {
    if ($Write) { $out = Invoke-Sql $sql -Write } else { $out = Invoke-Sql $sql }
    if (Failed $out) { return '<ERRORE>' }
    $lines = @($out -split "`n" | Where-Object { $_ -ne '' -and $_ -notmatch '^mode=' })
    if ($lines.Count -lt 2) { return '' }
    $v = $lines[$lines.Count - 1].Trim()
    if ($v -eq 'NULL') { return '' }
    return $v
}
function Run-Write([string]$sql) { $o = Invoke-Sql $sql -Write; return (-not (Failed $o)) }
function Get-Has([string]$name) { return (Get-Value "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '$name'") }
function Get-ForwardBefore([int]$step, [string]$text) {
    $m = [regex]::Match($text, '(?m)^-- STEP ' + $step + ' ')
    if (-not $m.Success) { throw ('passo non trovato: ' + $step) }
    return $text.Substring(0, $m.Index)
}
function Get-Section([string]$text, [int]$from, [int]$to) {
    $a = [regex]::Match($text, '(?m)^-- STEP ' + $from + ' '); $b = [regex]::Match($text, '(?m)^-- STEP ' + $to + ' ')
    if (-not $a.Success -or -not $b.Success) { throw ('passi non trovati: ' + $from + '-' + $to) }
    return $text.Substring($a.Index, $b.Index - $a.Index)
}

$modeX = 'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION'
$setX = "SET SESSION sql_mode = '$modeX';`n"
$repair = "SET @KeepStoreRepairNewsletterOrigin = 1;`n"
# stato "prima": routine, trigger e vista iscritti di TABLE-1A, vista destinatari e trigger _au di VIEWS-1A, senza la colonna nuova
$tableView = [regex]::Match($tab['forward'], '(?s)CREATE OR REPLACE VIEW vnewsletter_iscritti AS.*?;\n').Value
$originView = [regex]::Match($org['forward'], '(?s)CREATE OR REPLACE VIEW vnewsletter_iscritti AS.*?;\n').Value
$canonicalRoutines = $setX + "DELIMITER `$`$`n" + [regex]::Match($tab['forward'], '(?s)DROP PROCEDURE IF EXISTS `NewsletterImposta`\$\$.*?END\$\$').Value + "`nDELIMITER ;`n"
function Reset-Before {
    # vista come TABLE-1A (prima, perche la colonna sparisce), colonna tolta, routine come TABLE-1A
    $null = Run-Write ($tableView + "SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso') = 1, 'ALTER TABLE newsletter_iscritti DROP COLUMN OrigineConsenso', 'DO 0');`nPREPARE ks_st FROM @ks_s;`nEXECUTE ks_st;`nDEALLOCATE PREPARE ks_st;`n")
    $null = Run-Write $canonicalRoutines
}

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
    if ((Get-Has 'newsletter_conferme') -eq '1') { $sql += " DELETE FROM newsletter_conferme WHERE Email LIKE '%example.test%';" }
    if ((Get-Has 'newsletter_iscritti') -eq '1') { $sql += " DELETE FROM newsletter_iscritti WHERE Email LIKE '%example.test%';" }
    $null = Invoke-Sql $sql -Write
}
function Rollback-All {
    $null = Invoke-Sql 'DROP VIEW IF EXISTS ks_origin_mutante;' -Write
    $null = Invoke-Sql ("SET @KeepStoreConfirmDropNewsletterOptin = 1;`n" + $opt['rollback']) -Write
    $null = Invoke-Sql $vws['rollback'] -Write
    $null = Invoke-Sql ("SET @KeepStoreConfirmDropNewsletter = 1;`n" + $tab['rollback']) -Write
}

function Ins([int]$az, [string]$tag, [string]$email, [int]$nl) {
    return "INSERT INTO utenti (AziendeId, RagioneSociale, CognomeNome, Email, NewsLetter, UtentiTipoId, Listino) VALUES ($az, 'KSNLTEST', '$tag', '$email', $nl, 1, 1);`n"
}
function KsHash([string]$t) { return "SHA2('ks-origin-" + $t + "', 256)" }
function Req([int]$az, [string]$email, [string]$t, [string]$origine) { return (Get-Value ("CALL NewsletterConfermaRichiedi($az, '$email', " + (KsHash $t) + ", '$origine', @r); SELECT @r;") -Write) }
function Esegui([int]$az, [string]$t) { return (Get-Value ("CALL NewsletterConfermaEsegui($az, " + (KsHash $t) + ", @r); SELECT @r;") -Write) }
function Imposta([int]$az, [string]$email, [int]$iscr, [string]$origine, [int]$cons) {
    $o = if ($origine -eq '<NULL>') { 'NULL' } else { "'" + $origine + "'" }
    return (Get-Value ("CALL NewsletterImposta($az, '$email', $iscr, $o, $cons, @r); SELECT @r;") -Write)
}
# Origine / OrigineConsenso / ConsensoVerificato (NULL scritto <NULL>, riga assente = vuoto)
function State([int]$az, [string]$email) { return (Get-Value "SELECT CONCAT_WS('/', Origine, COALESCE(OrigineConsenso, '<NULL>'), ConsensoVerificato) FROM newsletter_iscritti WHERE AziendeId = $az AND Email = '$email'") }
function Get-Iscritti { return (Get-Value "SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', Id, AziendeId, Email, Iscritto, ConsensoVerificato, DisiscrittoEsplicito, IscrittoDiretto, Origine, DataIscrizione, DataDisiscrizione, DataConsenso, UtentiId, CodiceDisiscrizione))), 0)) FROM newsletter_iscritti") }
function Get-Fp {
    return (Get-Value ("SELECT MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), CONCAT('--[^', CHAR(10 USING utf8mb4), ']*'), ''), '[[:space:]]+', ' '))) " +
        "FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterImposta'"))
}
function Get-Created { return (Get-Value "SELECT CREATED FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterImposta'") }
function Get-ImpostaMode { return (Get-Value "SELECT CONCAT_WS('|', SQL_MODE, CHARACTER_SET_CLIENT, COLLATION_CONNECTION) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterImposta'") }
function Get-Column { return (Get-Value "SELECT CONCAT_WS('|', COLUMN_TYPE, CHARACTER_SET_NAME, COLLATION_NAME, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, '<NULL>'), ORDINAL_POSITION = (SELECT MAX(ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti')) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso'") }
function Get-ViewCols { return (Get-Value "SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti'") }
$colExpected = 'varchar(30)|ascii|ascii_general_ci|YES|<NULL>|1'
$viewBase = 'Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note'
function Get-Registro { return (Get-Value "SELECT GROUP_CONCAT(CONCAT(NomeParametro, ':', Tipo, ':', Direzione) ORDER BY id) FROM sysparametristored WHERE NomeStore = 'NewsletterImposta'") }

# Dopo il forward: struttura e dati. Restituisce il numero di fallimenti.
function Check-After([string]$iscrittiBefore) {
    $before = $failures.Count
    Check ((Get-Fp) -eq $fpOrigin) 'NewsletterImposta con il testo nuovo'
    Check ((Get-ImpostaMode) -eq ($modeX + '|utf8mb4|utf8mb4_0900_ai_ci')) ('impostazioni di NewsletterRicalcola conservate: ' + (Get-ImpostaMode))
    Check ((Get-Column) -eq $colExpected) ('colonna OrigineConsenso attesa e ultima: ' + (Get-Column))
    Check ((Get-ViewCols) -eq ($viewBase + ',OrigineConsenso')) 'vista vnewsletter_iscritti con OrigineConsenso in coda'
    Check ((Get-Iscritti) -eq $iscrittiBefore) 'righe esistenti di newsletter_iscritti invariate'
    Check ((Get-Value 'SELECT COUNT(*) FROM newsletter_iscritti WHERE OrigineConsenso IS NOT NULL') -eq '0') 'nessuna provenienza ricostruita sulle righe esistenti'
    Check ((Get-Registro) -eq $script:registro0) 'registro dei parametri (sysparametristored) invariato'
    Check ((Invoke-Sql $org['verify']) -match 'NEWSLETTER_ORIGIN_VERIFY_OK') 'verify OK'
    return ($failures.Count - $before)
}

# Percorsi veri dopo il forward. Restituisce il numero di fallimenti.
function Run-Scenarios {
    $before = $failures.Count
    Remove-Synthetic
    $null = Run-Write (Ins 1 'k1' 'k1@example.test' 0)
    $null = Req 1 'k1@example.test' 'k1' 'registrazione_web'
    $r = Esegui 1 'k1'
    Check ([int]$r -gt 0 -and (State 1 'k1@example.test') -eq 'utenti/registrazione_web/1') ('S1 link e-mail confermato = consenso da registrazione_web, Origine utenti: ' + (State 1 'k1@example.test'))
    $null = Run-Write "INSERT INTO newsletter_iscritti (AziendeId, Email, Origine) VALUES (1, 'k2@example.test', 'import_utenti');"
    $null = Imposta 1 'k2@example.test' 1 'gestionale' 1
    Check ((State 1 'k2@example.test') -eq 'import_utenti/gestionale/1') ('S2 consenso dal gestionale su una riga importata: ' + (State 1 'k2@example.test'))
    $null = Run-Write (Ins 1 'k3' 'k3@example.test' 1)
    $null = Imposta 1 'k3@example.test' 1 'gestionale' 0
    Check ((State 1 'k3@example.test') -eq 'utenti/<NULL>/0') ('S3 iscrizione senza consenso = provenienza vuota: ' + (State 1 'k3@example.test'))
    $null = Imposta 1 'k1@example.test' 1 'gestionale' 0
    Check ((State 1 'k1@example.test') -eq 'utenti/registrazione_web/1') 'S4a iscrizione senza consenso dopo un consenso = provenienza invariata'
    $null = Imposta 1 'k1@example.test' 0 'gestionale' 0
    Check ((State 1 'k1@example.test') -eq 'utenti/registrazione_web/1') 'S4b disiscrizione = provenienza invariata'
    $null = Imposta 1 'k1@example.test' 1 'modulo_web' 1
    Check ((State 1 'k1@example.test') -eq 'utenti/modulo_web/1') 'S5 nuovo consenso da un altra origine = provenienza aggiornata'
    $null = Imposta 1 'k6@example.test' 1 '' 1
    $null = Imposta 1 'k7@example.test' 1 '<NULL>' 1
    Check ((State 1 'k6@example.test') -eq 'gestionale/gestionale/1' -and (State 1 'k7@example.test') -eq 'gestionale/gestionale/1') 'S6 origine vuota o NULL = gestionale (indirizzo senza cliente: Origine e provenienza uguali)'
    $null = Run-Write (Ins 1 'k8' 'k8@example.test' 0)
    $null = Req 1 'k8@example.test' 'k8' ''
    $null = Esegui 1 'k8'
    Check ((State 1 'k8@example.test') -eq 'utenti/registrazione_web/1') 'S7 richiesta con origine vuota = registrazione_web'
    Check ((Esegui 1 'nessuno') -eq '-1') 'S8a codice sconosciuto = -1'
    Check ((Esegui 1 'k1') -eq '-2' -and (State 1 'k1@example.test') -eq 'utenti/modulo_web/1') 'S8b codice gia usato = -2, provenienza invariata'
    $null = Run-Write (Ins 1 'k9' 'k9@example.test' 1)
    $null = Req 1 'k9@example.test' 'k9' 'registrazione_web'
    $null = Run-Write "UPDATE newsletter_conferme SET DataScadenza = NOW() - INTERVAL 1 MINUTE WHERE AziendeId = 1 AND Email = 'k9@example.test';"
    Check ((Esegui 1 'k9') -eq '-3' -and (State 1 'k9@example.test') -eq 'utenti/<NULL>/0') 'S8c codice scaduto = -3, nessuna provenienza'
    $null = Run-Write (Ins 1 'k10' 'k10@example.test' 1)
    $null = Req 1 'k10@example.test' 'k10' 'registrazione_web'
    $null = Run-Write "UPDATE newsletter_conferme SET DataRichiesta = NOW() - INTERVAL 2 MINUTE WHERE AziendeId = 1 AND Email = 'k10@example.test';"
    $null = Imposta 1 'k10@example.test' 0 'gestionale' 0
    Check ((Esegui 1 'k10') -eq '-5' -and (State 1 'k10@example.test') -eq 'utenti/<NULL>/0') 'S8d disiscritto dopo la richiesta = -5, nessuna provenienza'
    $null = Run-Write (Ins 2 'k11' 'k1@example.test' 1)
    Check ((State 2 'k1@example.test') -eq 'utenti/<NULL>/0' -and (State 1 'k1@example.test') -eq 'utenti/modulo_web/1') 'S9a stesso indirizzo in un altra azienda: nessuna provenienza copiata'
    $null = Imposta 2 'k1@example.test' 1 'gestionale' 1
    Check ((State 2 'k1@example.test') -eq 'utenti/gestionale/1' -and (State 1 'k1@example.test') -eq 'utenti/modulo_web/1') 'S9b consenso nell altra azienda: la prima non cambia'
    $null = Run-Write "UPDATE utenti SET NewsLetter = 0 WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'k1';"
    $null = Run-Write "UPDATE utenti SET NewsLetter = 1, Email = 'K1@Example.test' WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'k1';"
    Check ((State 1 'k1@example.test') -eq 'utenti/modulo_web/1') 'S10 salvataggi della scheda cliente (trigger) = provenienza invariata'
    Check ((Get-Value "SELECT CONCAT_WS('/', Origine, OrigineConsenso) FROM vnewsletter_iscritti WHERE AziendeId = 1 AND Email = 'k1@example.test'") -eq 'utenti/modulo_web') 'S11 la vista mostra la provenienza'
    Check ((Invoke-Sql $org['verify']) -match 'NEWSLETTER_ORIGIN_VERIFY_OK') 'S12 verify OK dopo i percorsi'
    Remove-Synthetic
    return ($failures.Count - $before)
}

try {
    Write-Host '(0) controlli sul testo degli script'
    $all = $org['preflight'] + $org['forward'] + $org['verify'] + $org['rollback']
    Check ($all -notmatch '[^\x09\x0A\x0D\x20-\x7E]') 'script solo ASCII'
    Check ($all -notmatch '(?i)CREATE\s+(OR\s+REPLACE\s+)?(ALGORITHM\s*=\s*\w+\s+)?DEFINER' -and $all -notmatch '(?i)SQL\s+SECURITY' -and $all -notmatch '(?im)^\s*USE\s') 'nessuna clausola DEFINER, SQL SECURITY o USE'
    Check ($all -notmatch '(?i)taikun|keepstore_regorder|adminroot|ks_claude') 'nessun nome di database o di account nel codice'
    Check ($all -notmatch '\$\$\s*\$\$' -and $all -notmatch '(?m)^\s*;\s*$' -and $all -notmatch ';\s*;') 'nessuna istruzione vuota'
    Check ($org['forward'].Contains($fpTable) -and $org['forward'].Contains($fpOrigin) -and $org['forward'].Contains($fpRollback) -and $org['verify'].Contains($fpOrigin) -and $org['rollback'].Contains($fpRollback)) 'impronte nel testo degli script'
    Check ($org['forward'] -match 'ALGORITHM=INSTANT' -and $org['forward'] -match 'lock_wait_timeout\s*=\s*10') 'colonna senza ricostruire la tabella, lock_wait_timeout'
    Check ($org['forward'] -notmatch 'UPDATE newsletter_iscritti SET[^;]*\bOrigine\s*=' -and $org['forward'] -notmatch 'ON DUPLICATE KEY UPDATE Origine') 'Origine mai sovrascritta'
    Check ($org['forward'] -notmatch '(?i)newsletter_conferme') 'nessun recupero dello storico dalle conferme'

    Write-Host 'preparazione: LAB allo stato iniziale, poi TABLE-1A, VIEWS-1A e DOUBLE-OPTIN-1A con sql_mode diverso'
    Remove-Synthetic
    Rollback-All
    $defs = Invoke-Sql "SELECT TABLE_NAME, VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND $isProva ORDER BY TABLE_NAME;"
    $script:orig = @($defs -split "`n" | Where-Object { $_ -match '^[1-9][0-9]*_[^\t]*\t' } | ForEach-Object { $p = $_.Split("`t"); New-Object PSObject -Property @{ Name = $p[0]; Def = $p[1] } })
    $old0 = Get-OldViews
    Check ((Get-Has 'newsletter_iscritti') -eq '0') ('stato iniziale: ' + $script:orig.Count + ' viste di prova, nessun oggetto della newsletter')
    Check ((Get-Value 'SELECT @@session.sql_mode') -ne $modeX) 'il forward gira con un sql_mode diverso da quello degli oggetti'
    $o = Invoke-Sql ($setX + $tab['forward']) -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_DB_FORWARD_OK') 'TABLE-1A installato'
    $o = Invoke-Sql ($setX + $vws['forward']) -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_VIEWS_FORWARD_OK') 'VIEWS-1A installato'
    $o = Invoke-Sql ($setX + $opt['forward']) -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_OPTIN_FORWARD_OK') 'DOUBLE-OPTIN-1A installato'
    Check ((Get-Fp) -eq $fpTable) ('impronta TABLE-1A sul LAB = costante dello script (' + (Get-Fp) + ')')
    $script:registro0 = Get-Registro
    Check ($script:registro0 -match '^parAziendeId:') 'registro dei parametri presente'

    Write-Host '(1) ROSSO prima: colonna presente, routine vecchia'
    $null = Run-Write 'ALTER TABLE newsletter_iscritti ADD COLUMN OrigineConsenso varchar(30) CHARACTER SET ascii COLLATE ascii_general_ci NULL DEFAULT NULL;'
    $null = Run-Write (Ins 1 'r1' 'r1@example.test' 0)
    $null = Req 1 'r1@example.test' 'r1' 'registrazione_web'
    $r = Esegui 1 'r1'
    $red = State 1 'r1@example.test'
    Check ([int]$r -gt 0 -and $red -eq 'utenti/<NULL>/1') ('difetto riprodotto: consenso confermato dal link, provenienza vuota (' + $red + ')')
    Remove-Synthetic
    $null = Run-Write 'ALTER TABLE newsletter_iscritti DROP COLUMN OrigineConsenso;'

    Write-Host '(2) preflight, forward, verify'
    $isc0 = Get-Iscritti
    $o = Invoke-Sql $org['preflight']
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_PREFLIGHT_OK' -and $o -match 'NEWSLETTER-TABLE-1A') 'preflight OK (testo NEWSLETTER-TABLE-1A riconosciuto)'
    $o = Invoke-Sql $org['forward'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_FORWARD_OK') 'forward OK'
    $null = Check-After $isc0
    $null = Run-Scenarios

    Write-Host '(3) rieseguito, interruzioni, riparazione, arresti'
    $isc1 = Get-Iscritti
    $o = Invoke-Sql $org['forward'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_FORWARD_OK' -and (Get-Iscritti) -eq $isc1 -and (Invoke-Sql $org['verify']) -match 'NEWSLETTER_ORIGIN_VERIFY_OK') 'forward rieseguito: nessun cambiamento'
    $steps = @([regex]::Matches($org['forward'], '(?m)^-- STEP (\d+) ') | ForEach-Object { [int]$_.Groups[1].Value })
    Check ($steps.Count -eq 5) ('passi del forward: ' + $steps.Count)
    foreach ($s in $steps) {
        Reset-Before
        $p = Invoke-Sql (Get-ForwardBefore $s $org['forward']) -Write
        $o = Invoke-Sql $org['forward'] -Write
        Check ((-not (Failed $p)) -and (-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_FORWARD_OK' -and (Invoke-Sql $org['verify']) -match 'NEWSLETTER_ORIGIN_VERIFY_OK') ('ripresa dopo un interruzione prima del passo ' + $s)
    }
    # interruzione dentro il passo 3: routine cancellata, non ricreata
    $null = Run-Write 'DROP PROCEDURE NewsletterImposta;'
    $o = Invoke-Sql $org['forward'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION' -and (Get-Fp) -eq '') 'routine mancante senza flag: STOP'
    $o = Invoke-Sql ($repair + $org['forward']) -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_FORWARD_OK' -and (Invoke-Sql $org['verify']) -match 'NEWSLETTER_ORIGIN_VERIFY_OK') 'routine mancante con il flag: riparata'
    # arresti senza scrivere, partendo dallo stato "prima"
    Reset-Before
    $null = Run-Write ($setX + "DELIMITER `$`$`n" + [regex]::Match($tab['forward'], '(?s)DROP PROCEDURE IF EXISTS `NewsletterImposta`\$\$.*?END\$\$').Value.Replace("'gestionale'", "'gestionale2'") + "`nDELIMITER ;`n")
    $c1 = Get-Created
    $o = Invoke-Sql ($repair + $org['forward']) -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION' -and (Get-Created) -eq $c1 -and (Get-Column) -eq '') 'routine con un testo diverso: STOP senza scrivere (anche con il flag)'
    Check ((Invoke-Sql $org['preflight']) -notmatch 'NEWSLETTER_ORIGIN_PREFLIGHT_OK') 'routine con un testo diverso: preflight non OK'
    Reset-Before
    $null = Run-Write 'ALTER TABLE newsletter_iscritti ADD COLUMN OrigineConsenso varchar(40) CHARACTER SET ascii COLLATE ascii_general_ci NULL;'
    $c2 = Get-Created
    $o = Invoke-Sql $org['forward'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION' -and (Get-Created) -eq $c2 -and (Get-Fp) -eq $fpTable) 'colonna gia presente con un altro tipo: STOP senza scrivere'
    Reset-Before
    $null = Run-Write 'CREATE OR REPLACE VIEW vnewsletter_iscritti AS SELECT n.Id, n.AziendeId FROM newsletter_iscritti n;'
    $o = Invoke-Sql $org['forward'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION' -and (Get-Fp) -eq $fpTable -and (Get-Column) -eq '') 'vista diversa: STOP senza scrivere'
    Reset-Before
    $destDef = Get-Value "SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_destinatari'"
    $null = Run-Write 'DROP VIEW vnewsletter_destinatari;'
    $o = Invoke-Sql $org['forward'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION' -and (Get-Fp) -eq $fpTable -and (Get-Column) -eq '') 'un oggetto della newsletter mancante (OWNER/VIEWS non completi): STOP senza scrivere'
    $null = Run-Write ('CREATE VIEW vnewsletter_destinatari AS ' + $destDef + ';')
    $o = Invoke-Sql $org['forward'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_FORWARD_OK') 'forward dopo le prove di arresto OK'

    Write-Host '(4) rollback e forward di nuovo'
    $null = Run-Write (Ins 1 'q1' 'q1@example.test' 0)
    $null = Req 1 'q1@example.test' 'q1' 'registrazione_web'
    $null = Esegui 1 'q1'
    $null = Imposta 1 'q2@example.test' 1 'gestionale' 1
    $o = Invoke-Sql $org['rollback'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_ROLLBACK_OK' -and (Get-Fp) -eq $fpRollback) 'rollback OK'
    Check ((Get-Column) -eq $colExpected -and (Get-ViewCols) -eq ($viewBase + ',OrigineConsenso') -and (State 1 'q1@example.test') -eq 'utenti/registrazione_web/1') 'rollback: colonna, vista e provenienze registrate restano'
    Check ((Invoke-Sql $org['verify']) -notmatch 'NEWSLETTER_ORIGIN_VERIFY_OK') 'dopo il rollback il verify non e OK'
    $null = Imposta 1 'q1@example.test' 1 'gestionale' 1
    $null = Imposta 1 'q2@example.test' 1 'gestionale' 0
    Check ((State 1 'q1@example.test') -eq 'utenti/<NULL>/1' -and (State 1 'q2@example.test') -eq 'gestionale/gestionale/1') 'rollback: un consenso nuovo azzera la provenienza, senza consenso resta'
    $o = Invoke-Sql $org['rollback'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_ROLLBACK_OK') 'rollback rieseguito OK'
    $o = Invoke-Sql $org['forward'] -Write
    $null = Imposta 1 'q1@example.test' 1 'gestionale' 1
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_FORWARD_OK' -and (State 1 'q1@example.test') -eq 'utenti/gestionale/1' -and (Invoke-Sql $org['verify']) -match 'NEWSLETTER_ORIGIN_VERIFY_OK') 'forward dopo il rollback: provenienza di nuovo registrata'
    Reset-Before
    $o = Invoke-Sql $org['rollback'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_ORIGIN_ROLLBACK' -and (Get-Fp) -eq $fpTable) 'rollback senza il forward applicato: STOP senza scrivere'
    Remove-Synthetic

    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(5) mutanti'
        # tipo: corpo = routine mutata (il controllo finale la rifiuterebbe: conta il comportamento); script = struttura o controlli; rollback = rollback mutato
        $mutants = @(
            @('provenienza-senza-consenso', 'forward', 'OrigineConsenso = IF(parConsenso = 1, vOrigine, OrigineConsenso)', 'OrigineConsenso = vOrigine', 'corpo'),
            @('provenienza-alla-disiscrizione', 'forward', 'SET DisiscrittoEsplicito = 1, IscrittoDiretto = 0 WHERE', 'SET DisiscrittoEsplicito = 1, IscrittoDiretto = 0, OrigineConsenso = vOrigine WHERE', 'corpo'),
            @('origine-sovrascritta', 'forward', 'VALUES (parAziendeId, e, vOrigine) ON DUPLICATE KEY UPDATE Id = Id', 'VALUES (parAziendeId, e, vOrigine) ON DUPLICATE KEY UPDATE Origine = vOrigine', 'corpo'),
            @('colonna-not-null', 'forward', 'NULL DEFAULT NULL, ALGORITHM=INSTANT', "NOT NULL DEFAULT '''', ALGORITHM=INSTANT", 'script'),
            @('vista-non-aggiornata', 'forward', 'CREATE OR REPLACE VIEW vnewsletter_iscritti AS', 'CREATE OR REPLACE VIEW ks_origin_mutante AS', 'script'),
            @('impronta-ignorata', 'forward', 'AND @ks_i_ammessa = 1 AND @ks_propri = 10', 'AND @ks_propri = 10', 'diverso'),
            @('oggetti-non-contati', 'forward', 'AND @ks_i_ammessa = 1 AND @ks_propri = 10', 'AND @ks_i_ammessa = 1', 'mancante'),
            @('flag-ignorato', 'forward', 'OR (@ks_repair = 1 AND @ks_i_presente = 0 AND @ks_propri = 9)', 'OR (@ks_i_presente = 0 AND @ks_propri = 9)', 'senzaflag'),
            @('rollback-con-provenienza-vecchia', 'rollback', ', OrigineConsenso = IF(parConsenso = 1, NULL, OrigineConsenso)', '', 'rollback')
        )
        $killed = 0; $count = 0
        foreach ($mu in $mutants) {
            if ($MutantFilter -ne '' -and $mu[0] -notlike $MutantFilter) { continue }
            $count++
            $src = $org[$mu[1]]
            if (-not $src.Contains($mu[2])) { $failures.Add('mutante ' + $mu[0] + ': testo da mutare non trovato'); Write-Host ('  FAIL mutante ' + $mu[0] + ': testo non trovato'); continue }
            $mf = $src.Replace($mu[2], $mu[3])
            $null = Invoke-Sql 'DROP VIEW IF EXISTS ks_origin_mutante;' -Write
            Remove-Synthetic
            Reset-Before
            $script:quiet = $true
            $before = $failures.Count
            if ($mu[4] -eq 'corpo') {
                $ib = Get-Iscritti
                $null = Invoke-Sql $mf -Write
                $null = Run-Scenarios
            } elseif ($mu[4] -eq 'script') {
                $ib = Get-Iscritti
                $o = Invoke-Sql $mf -Write
                Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_ORIGIN_FORWARD_OK') 'forward mutato OK'
                $null = Check-After $ib
                $null = Run-Scenarios
            } elseif ($mu[4] -eq 'diverso') {
                $null = Run-Write ($setX + "DELIMITER `$`$`n" + [regex]::Match($tab['forward'], '(?s)DROP PROCEDURE IF EXISTS `NewsletterImposta`\$\$.*?END\$\$').Value.Replace("'gestionale'", "'gestionale2'") + "`nDELIMITER ;`n")
                $o = Invoke-Sql $mf -Write
                Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION') 'STOP con una routine diversa'
            } elseif ($mu[4] -eq 'mancante') {
                $destDef = Get-Value "SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_destinatari'"
                $null = Run-Write 'DROP VIEW vnewsletter_destinatari;'
                $o = Invoke-Sql $mf -Write
                Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION') 'STOP con un oggetto della newsletter mancante'
                $null = Run-Write ('CREATE VIEW vnewsletter_destinatari AS ' + $destDef + ';')
            } elseif ($mu[4] -eq 'senzaflag') {
                $null = Run-Write 'DROP PROCEDURE NewsletterImposta;'
                $o = Invoke-Sql $mf -Write
                Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION') 'STOP con la routine mancante senza flag'
            } else {
                $null = Invoke-Sql $org['forward'] -Write
                $null = Run-Write (Ins 1 'm1' 'm1@example.test' 0)
                $null = Req 1 'm1@example.test' 'm1' 'registrazione_web'
                $null = Esegui 1 'm1'
                $null = Invoke-Sql $mf -Write
                $null = Imposta 1 'm1@example.test' 1 'gestionale' 1
                Check ((State 1 'm1@example.test') -eq 'utenti/<NULL>/1') 'rollback: nessuna provenienza vecchia accanto a un consenso nuovo'
            }
            $n = $failures.Count - $before
            $script:quiet = $false
            for ($i = 0; $i -lt $n; $i++) { $failures.RemoveAt($failures.Count - 1) }
            if ($n -gt 0) { $killed++; Write-Host ('  ok   mutante ' + $mu[0] + ' ucciso') } else { $failures.Add('mutante ' + $mu[0] + ' SOPRAVVISSUTO'); Write-Host ('  FAIL mutante ' + $mu[0] + ' SOPRAVVISSUTO') }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $count)
    }
}
finally {
    $script:quiet = $false
    try {
        Remove-Synthetic
        Rollback-All
        Restore-Original
        if ($script:orig.Count -gt 0) {
            Check ((Get-OldViews) -eq $old0 -and (Get-Has 'newsletter_iscritti') -eq '0' -and (Get-Has 'newsletter_conferme') -eq '0' -and (Get-Has 'ks_origin_mutante') -eq '0') 'stato finale uguale a quello iniziale'
        }
    } catch { $failures.Add('pulizia finale: ' + $_.Exception.Message) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count -gt 0) { Write-Host ('NEWSLETTER_ORIGIN FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'NEWSLETTER_ORIGIN PASS'
