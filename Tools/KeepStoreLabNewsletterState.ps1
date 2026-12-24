# NEWSLETTER-LAB-TESTS-1A - stato degli oggetti newsletter del LAB per Test-NewsletterRegistration e Test-NewsletterConfirmation.
# Il LAB puo avere gia gli oggetti (copia di taikun dal 23/12/2026) oppure no:
#   presenti = si usano cosi come sono, mai cancellati ne ricreati; alla fine si tolgono le sole righe sintetiche del test e si rimettono
#              le righe vere che la routine NewsletterConfermaRichiedi puo aver pulito (richieste scadute da 30 giorni) e i contatori;
#   assenti  = il test applica gli script dal documento e li toglie alla fine.
# Uno stato a meta (anche solo l'indice, la vista o il registro rimasti) ferma il test senza scrivere. Prima e dopo si confronta la stessa impronta (definizioni con data di creazione, dati, contatori).
# Si carica con il punto DOPO la guardia (KeepStoreLabSiteGuard.ps1): usa Invoke-Sql e Get-Scalar di KeepStoreLabSiteHttp.ps1.
# Nell'output solo impronte e conteggi, mai indirizzi. Solo ASCII (Windows PowerShell 5.1).

$script:NlSnapshot = 'ks_nltest_conferme'   # copia di sicurezza nel LAB (non in un file: contiene indirizzi); se resta da un giro interrotto si rimette al successivo

function Get-NlObjects {
    return (Get-Scalar "SELECT CONCAT((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('newsletter_iscritti', 'newsletter_conferme')), '/', (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'Newsletter%'), '/', (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME LIKE 'NewsletterUtenti%')) AS ksval;")
}
function Get-NlMode([string]$objects) {
    if ($objects -eq '0/0/0') { return 'assenti' }
    if ($objects -eq '2/6/5') { return 'presenti' }
    return ''
}

# Impronta per parti: cosi un confronto rosso dice quale parte e cambiata.
function Get-NlPrint {
    $t = "TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('newsletter_iscritti', 'newsletter_conferme')"
    $sql = "SET SESSION group_concat_max_len = 16000000; SET SESSION information_schema_stats_expiry = 0;`n" +
        "SELECT CONCAT_WS('|'" +
        ", CONCAT('tabelle=', SHA2(CONCAT_WS('#', (SELECT GROUP_CONCAT(CONCAT_WS('~', TABLE_NAME, ENGINE, TABLE_COLLATION, CREATE_OPTIONS, TABLE_COMMENT) ORDER BY TABLE_NAME) FROM information_schema.TABLES WHERE $t)" +
        ", (SELECT GROUP_CONCAT(CONCAT_WS('~', TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COALESCE(COLUMN_DEFAULT, '<N>'), COALESCE(COLLATION_NAME, '<N>'), EXTRA, COLUMN_COMMENT) ORDER BY TABLE_NAME, ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE $t)" +
        ", (SELECT GROUP_CONCAT(CONCAT_WS('~', TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX) FROM information_schema.STATISTICS WHERE ($t) OR (TABLE_SCHEMA = DATABASE() AND INDEX_NAME = 'ix_utenti_azienda_email'))" +
        ", (SELECT GROUP_CONCAT(CONCAT_WS('~', CONSTRAINT_NAME, CHECK_CLAUSE) ORDER BY CONSTRAINT_NAME) FROM information_schema.CHECK_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME LIKE 'ck_newsletter%')), 256))" +
        ", CONCAT('routine=', SHA2(CONCAT_WS('#', (SELECT GROUP_CONCAT(CONCAT_WS('~', ROUTINE_NAME, ROUTINE_TYPE, DEFINER, SECURITY_TYPE, SQL_MODE, CREATED, LAST_ALTERED, ROUTINE_DEFINITION) ORDER BY ROUTINE_NAME) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'Newsletter%')" +
        ", (SELECT GROUP_CONCAT(CONCAT_WS('~', SPECIFIC_NAME, ORDINAL_POSITION, PARAMETER_MODE, PARAMETER_NAME, DTD_IDENTIFIER) ORDER BY SPECIFIC_NAME, ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME LIKE 'Newsletter%')), 256))" +
        ", CONCAT('trigger=', SHA2(COALESCE((SELECT GROUP_CONCAT(CONCAT_WS('~', TRIGGER_NAME, EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION, ACTION_ORDER, DEFINER, SQL_MODE, CREATED, ACTION_STATEMENT) ORDER BY TRIGGER_NAME) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME LIKE 'Newsletter%'), ''), 256))" +
        ", CONCAT('viste=', SHA2(COALESCE((SELECT GROUP_CONCAT(CONCAT_WS('~', TABLE_NAME, DEFINER, SECURITY_TYPE, VIEW_DEFINITION) ORDER BY TABLE_NAME) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'vnewsletter%'), ''), 256))" +
        ", CONCAT('registro=', SHA2(COALESCE((SELECT GROUP_CONCAT(CONCAT_WS('~', id, NomeStore, NomeParametro, Tipo, Lunghezza, Direzione) ORDER BY NomeStore, id) FROM sysparametristored WHERE NomeStore LIKE 'Newsletter%'), ''), 256))" +
        ", CONCAT('contatori=', COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', TABLE_NAME, COALESCE(AUTO_INCREMENT, 1)) ORDER BY TABLE_NAME) FROM information_schema.TABLES WHERE $t), ''))" +
        ") AS ksval;`nCHECKSUM TABLE newsletter_iscritti, newsletter_conferme;"
    $lines = @(Invoke-Sql $sql | ForEach-Object { [string]$_ })
    $text = $lines -join "`n"
    $defs = ''
    for ($i = 0; $i -lt $lines.Count - 1; $i++) { if ($lines[$i] -eq 'ksval') { $defs = $lines[$i + 1].Trim() } }
    $sum = @([regex]::Matches($text, '(?m)^\S+\.(newsletter_iscritti|newsletter_conferme)\t(\d+|NULL)') | ForEach-Object { $_.Groups[1].Value + ':' + $_.Groups[2].Value })
    if ($text -notmatch 'client exit=0' -or $defs -notmatch '^tabelle=[0-9a-f]{64}\|' -or $sum.Count -ne 2) { throw 'impronta newsletter non leggibile' }
    return ($defs + '|dati=' + ($sum -join ','))
}
# Nomi delle parti diverse ('' = identiche).
function Compare-NlPrint([string]$a, [string]$b) {
    $x = $a.Split('|'); $y = $b.Split('|')
    if ($a -eq '' -or $x.Count -ne $y.Count) { return 'impronta' }
    return (@(for ($i = 0; $i -lt $x.Count; $i++) { if ($x[$i] -cne $y[$i]) { $x[$i].Split('=')[0] } }) -join ', ')
}
function Invoke-NlWrite([string]$sql) {
    $o = (@(Invoke-Sql $sql -Write) | ForEach-Object { [string]$_ }) -join "`n"
    if ($o -notmatch 'client exit=0' -or $o -match 'ERROR \d+') { throw ('scrittura newsletter sul LAB fallita: ' + [regex]::Match($o, 'ERROR \d+').Value) }
}
function Test-NlTable([string]$name) { return ((Get-Scalar ("SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '" + $name + "';")) -eq '1') }
# Data di creazione di newsletter_conferme: cambia se la tabella e ricreata (LAB ricaricato da un dump).
function Get-NlTableBirth { return (Get-Scalar "SELECT CONCAT('origine ', DATE_FORMAT(CREATE_TIME, '%Y%m%d%H%i%s')) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_conferme';") }
# Rimette le righe vere tolte dalla pulizia della routine e cancella la copia di sicurezza.
function Restore-NlSnapshot {
    if (-not (Test-NlTable $script:NlSnapshot)) { return }
    $s = $script:NlSnapshot
    # se intanto il LAB e stato ricaricato da un dump, la copia parla della tabella di prima: non si rimette nulla e si dice che cosa fare
    $made = Get-Scalar "SELECT TABLE_COMMENT AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '$s';"
    if ($made -eq '' -or $made -ne (Get-NlTableBirth)) { throw "copia $s di un LAB poi ricaricato: nulla rimesso, togliere la tabella $s a mano" }
    Invoke-NlWrite ("INSERT INTO newsletter_conferme SELECT s.* FROM $s s LEFT JOIN newsletter_conferme n ON n.Id = s.Id WHERE n.Id IS NULL; DROP TABLE $s;")
}

# Prima del test: identita del LAB, stato, resti di un giro interrotto, righe a rischio messe da parte, impronta.
# $MailLike = indirizzi sintetici del test (per esempio 'ks.nlweb.%@example.test': dominio riservato, mai un cliente vero).
function Enter-NewsletterLab([string]$MailLike) {
    if ($MailLike -notmatch '^ks\.[a-z.]+%@example\.test$') { throw 'indirizzi sintetici non riconosciuti' }
    if ((Get-Scalar "SELECT IF(@@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10' AND DATABASE() = 'keepstore_regorder_lab_20261025', 'LAB', 'NO') AS ksval;") -ne 'LAB') { throw 'non e il LAB: nessuna scrittura' }
    $objects = Get-NlObjects
    # il rollback del documento toglie anche indice, viste e registro: se uno c'e gia senza le tabelle non e un LAB vuoto
    if ($objects -eq '0/0/0') {
        $rest = Get-Scalar "SELECT (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND INDEX_NAME = 'ix_utenti_azienda_email') + (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'vnewsletter%') + (SELECT COUNT(*) FROM sysparametristored WHERE NomeStore LIKE 'Newsletter%') AS ksval;"
        if ($rest -ne '0') { $objects += '+' + $rest }
    }
    $st = [pscustomobject]@{ Objects = $objects; Mode = (Get-NlMode $objects); MailLike = $MailLike; Before = ''; Applied = $false }
    if ($st.Mode -eq '') { return $st }
    if ($st.Mode -eq 'presenti') {
        Restore-NlSnapshot
        Remove-NlSynthetic $MailLike
        # la routine cancella le richieste mai confermate scadute da 30 giorni: un giorno di margine per la durata del test
        $risk = 'DataUso IS NULL AND DataScadenza < NOW() - INTERVAL 29 DAY'
        if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM newsletter_conferme WHERE $risk;") -ne '0') {
            Invoke-NlWrite ("CREATE TABLE $($script:NlSnapshot) LIKE newsletter_conferme; ALTER TABLE $($script:NlSnapshot) COMMENT = '$(Get-NlTableBirth)'; INSERT INTO $($script:NlSnapshot) SELECT * FROM newsletter_conferme WHERE $risk;")
        }
    }
    $st.Before = Get-NlPrint
    if ($st.Mode -eq 'presenti' -and $st.Before -match ':NULL') { throw 'dati newsletter non leggibili' }
    return $st
}
function Remove-NlSynthetic([string]$MailLike) {
    Invoke-NlWrite ("DELETE FROM newsletter_conferme WHERE Email LIKE '" + $MailLike + "'; DELETE FROM newsletter_iscritti WHERE Email LIKE '" + $MailLike + "';")
}
# Dopo il test. Restituisce '' se gli oggetti e i dati newsletter sono identici a prima, altrimenti le parti diverse.
# $Rollback = script che tolgono gli oggetti, usati solo se li ha messi il test ($State.Applied).
function Exit-NewsletterLab($State, [string[]]$Rollback) {
    if ($State.Applied) {
        # ogni script da solo: un errore sul primo non lascia il secondo non eseguito
        $bad = ''
        foreach ($r in $Rollback) { try { Invoke-NlWrite $r } catch { $bad = $_.Exception.Message } }
        if ($bad -ne '') { throw $bad }
        $State.Applied = $false
    }
    elseif ($State.Mode -eq 'presenti') {
        Remove-NlSynthetic $State.MailLike
        Restore-NlSnapshot
        $counters = @($State.Before.Split('|') | Where-Object { $_.StartsWith('contatori=') })[0]
        $sql = @([regex]::Matches($counters, '(newsletter_iscritti|newsletter_conferme):(\d+)') | ForEach-Object { 'ALTER TABLE ' + $_.Groups[1].Value + ' AUTO_INCREMENT = ' + $_.Groups[2].Value + ';' }) -join ' '
        Invoke-NlWrite $sql
    }
    return (Compare-NlPrint $State.Before (Get-NlPrint))
}
