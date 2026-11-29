[CmdletBinding()]
param([switch]$SkipMutants, [string]$MutantFilter = '')

# NEWSLETTER-TABLE-1A. Prova degli script di docs/NEWSLETTER_DB_SCRIPTS.md sul database LAB locale (identita verificata da Tools\Invoke-KeepStoreLabSql.ps1):
#  - preflight, forward, dati, verify, rollback REALI (estratti dal documento, nessuna copia di prova);
#  - forward e dati non cambiano utenti (impronta di Id, Email, NewsLetter, AziendeId); importazione: un indirizzo per azienda, iscritti come i clienti iscritti di tipo diverso da 5;
#  - 16 sequenze con clienti SINTETICI (RagioneSociale KSNLTEST, indirizzi @example.test) e risultati attesi scritti a mano: iscrizione, disiscrizione, doppioni, disiscrizione
#    esplicita che una scheda vecchia o una registrazione automatica non annullano, reiscrizione esplicita con consenso, iscritto senza cliente, cambio di e-mail (anche da NULL),
#    cancellazione, e-mail non valida, isolamento fra aziende, tipo 5, UPDATE su piu righe, privacy senza effetti, normalizzazione, dati rieseguiti, routine con e-mail non valida;
#  - due connessioni concorrenti sullo stesso indirizzo; piano con l'indice nuovo;
#  - forward rieseguito (idempotente) e ripreso dopo un'interruzione prima di OGNI passo; verify che si ferma se uno stato e corrotto; dati che si ferma senza struttura;
#    rollback rifiutato senza conferma, con conferma riporta lo stato iniziale;
#  - mutazioni degli script (una per volta): la prova deve fallire.
# Scrive solo righe sintetiche e gli oggetti della migrazione; alla fine il LAB torna allo stato iniziale (rollback). Solo ASCII (Windows PowerShell 5.1). Durata circa 10 minuti.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$doc = [IO.File]::ReadAllText((Join-Path $root 'docs\NEWSLETTER_DB_SCRIPTS.md'), $utf8)
$prefix = '20261129_NEWSLETTER_TABLE_1A_'
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-newsletterdb-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$mig = @{}
foreach ($k in @('preflight', 'forward', 'dati', 'verify', 'rollback')) {
    $m = [regex]::Match($doc, '(?s)## ' + [regex]::Escape($prefix + $k) + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if (-not $m.Success) { throw ('script non trovato nel documento: ' + $k) }
    $mig[$k] = ($m.Groups[1].Value -replace '\r\n', "`n")
}
$confirm = "SET @KeepStoreConfirmDropNewsletter = 1;`n"
$failures = New-Object System.Collections.Generic.List[string]
$script:quiet = $false
function Check([bool]$ok, [string]$name) {
    if ($ok) { if (-not $script:quiet) { Write-Host ('  ok ' + $name) } }
    else { $failures.Add($name); if (-not $script:quiet) { Write-Host ('  FAIL ' + $name) } }
}
function Invoke-Sql([string]$sql, [switch]$Write) {
    $f = Join-Path $tmp ([Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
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
    return $lines[$lines.Count - 1].Trim()
}
function Run-Write([string]$sql) { $o = Invoke-Sql $sql -Write; return (-not (Failed $o)) }
function Get-Footprint { return (Get-Value "SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', Id, COALESCE(Email, ''), COALESCE(NewsLetter, -1), COALESCE(AziendeId, -1)))), 0)) FROM utenti WHERE COALESCE(RagioneSociale, '') <> 'KSNLTEST'") }
function Get-Objects { return (Get-Value "SELECT CONCAT((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('newsletter_iscritti', 'vnewsletter_iscritti')), '/', (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'Newsletter%'), '/', (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME LIKE 'NewsletterUtenti%'), '/', (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND INDEX_NAME = 'ix_utenti_azienda_email'), '/', (SELECT COUNT(*) FROM sysparametristored WHERE NomeStore = 'NewsletterImposta'))") }
function Remove-Synthetic {
    $exists = Get-Value "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti'"
    $sql = "DELETE FROM utenti WHERE RagioneSociale = 'KSNLTEST'; DELETE FROM logoperazioni WHERE Descrizione LIKE '%KSNLTEST%';"
    if ($exists -eq '1') { $sql += " DELETE FROM newsletter_iscritti WHERE Email LIKE '%@example.test';" }
    $null = Invoke-Sql $sql -Write
}
function Rollback { return (Invoke-Sql ($confirm + $mig['rollback']) -Write) }
function Get-ForwardBefore([int]$step) {
    $ms = [regex]::Matches($mig['forward'], '(?m)^-- STEP (\d+)')
    foreach ($x in $ms) { if ([int]$x.Groups[1].Value -eq $step) { return $mig['forward'].Substring(0, $x.Index) } }
    throw ('passo non trovato: ' + $step)
}
function Ins([int]$az, [string]$tag, [string]$email, [int]$nl, [int]$tipo = 1) {
    # '<NULL>' = e-mail NULL vera (un $null passato a [string] diventa "" in PowerShell)
    $e = if ($email -eq '<NULL>') { 'NULL' } else { "'" + $email + "'" }
    return "INSERT INTO utenti (AziendeId, RagioneSociale, CognomeNome, Email, NewsLetter, UtentiTipoId) VALUES ($az, 'KSNLTEST', '$tag', $e, $nl, $tipo);`n"
}
function State([int]$az, [string]$email) { return (Get-Value "SELECT CONCAT_WS('/', Iscritto, DisiscrittoEsplicito, IscrittoDiretto, ConsensoVerificato, IF(UtentiId IS NULL, 'N', 'S'), Origine) FROM newsletter_iscritti WHERE AziendeId = $az AND Email = '$email'") }
function Flag([string]$tag) { return (Get-Value "SELECT NewsLetter FROM utenti WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = '$tag'") }
function Flags([string[]]$tags) { return ((@($tags | ForEach-Object { Flag $_ })) -join ',') }

# Le sequenze: ognuna usa indirizzi propri. Restituisce il numero di fallimenti (con $script:quiet i nomi non si stampano).
function Run-Scenarios([string]$datiText) {
    $before = $failures.Count
    Remove-Synthetic
    # S1-S2 iscrizione e disiscrizione dalla scheda
    $null = Run-Write (Ins 1 'a1' 's1@example.test' 1)
    Check ((State 1 's1@example.test') -eq '1/0/0/0/S/utenti') 'S1 cliente nuovo iscritto = riga iscritta, collegata al cliente'
    $null = Run-Write "UPDATE utenti SET NewsLetter = 0 WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'a1';"
    Check ((State 1 's1@example.test') -eq '0/0/0/0/S/utenti' -and (Get-Value "SELECT DataDisiscrizione IS NOT NULL FROM newsletter_iscritti WHERE AziendeId = 1 AND Email = 's1@example.test'") -eq '1') 'S2 flag tolto dalla scheda = disiscritto con data'
    # S3 due clienti con lo stesso indirizzo
    $null = Run-Write ((Ins 1 'b1' 's3@example.test' 1) + (Ins 1 'b2' 's3@example.test' 0))
    $s3a = State 1 's3@example.test'
    $null = Run-Write "UPDATE utenti SET NewsLetter = 0 WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'b1';"
    Check ($s3a -eq '1/0/0/0/S/utenti' -and (State 1 's3@example.test') -eq '0/0/0/0/S/utenti') 'S3 doppioni: iscritto finche almeno un cliente e iscritto'
    # S4 disiscrizione esplicita: scheda vecchia e registrazione automatica non reiscrivono
    $null = Run-Write ((Ins 1 'c1' 's4@example.test' 1) + (Ins 1 'c2' 's4@example.test' 1))
    $null = Run-Write "CALL NewsletterImposta(1, 'S4@example.test', 0, 'gestionale', 0, @r);"
    $s4a = (State 1 's4@example.test') + '|' + (Flags @('c1', 'c2'))
    $null = Run-Write ("UPDATE utenti SET NewsLetter = 1 WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'c1';`n" + (Ins 1 'c3' 's4@example.test' 1))
    Check ($s4a -eq '0/1/0/0/S/utenti|0,0' -and (Flags @('c1', 'c2', 'c3')) -eq '0,0,0' -and (State 1 's4@example.test') -eq '0/1/0/0/S/utenti') 'S4 disiscrizione esplicita: tutti i clienti a 0; scheda vecchia e registrazione automatica restano a 0'
    # S5 reiscrizione esplicita con consenso
    $null = Run-Write "CALL NewsletterImposta(1, 's4@example.test', 1, 'registrazione_web', 1, @r);"
    Check ((State 1 's4@example.test') -eq '1/0/1/1/S/utenti' -and (Flags @('c1', 'c2', 'c3')) -eq '1,1,1' -and (Get-Value "SELECT DataConsenso IS NOT NULL FROM newsletter_iscritti WHERE AziendeId = 1 AND Email = 's4@example.test'") -eq '1') 'S5 reiscrizione esplicita: blocco tolto, clienti a 1, consenso verificato con data'
    # S6 iscritto senza cliente, poi cliente con flag 0: resta iscritto
    $null = Run-Write "CALL NewsletterImposta(1, 's6@example.test', 1, 'modulo_web', 1, @r);"
    $s6a = State 1 's6@example.test'
    $null = Run-Write (Ins 1 'd1' 's6@example.test' 0)
    Check ($s6a -eq '1/0/1/1/N/modulo_web' -and (State 1 's6@example.test') -eq '1/0/1/1/S/modulo_web') 'S6 iscritto diretto: un cliente nuovo con flag 0 non lo cancella'
    # S7 cambio di e-mail
    $null = Run-Write (Ins 1 'e1' 's7a@example.test' 1)
    $null = Run-Write "UPDATE utenti SET Email = 's7b@example.test' WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'e1';"
    Check ((State 1 's7a@example.test') -eq '0/0/0/0/N/utenti' -and (State 1 's7b@example.test') -eq '1/0/0/0/S/utenti') 'S7 cambio di e-mail: vecchio indirizzo senza cliente e disiscritto, nuovo iscritto'
    # S8 cancellazione del cliente
    $null = Run-Write (Ins 1 'f1' 's8@example.test' 1)
    $null = Run-Write "DELETE FROM utenti WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'f1';"
    Check ((State 1 's8@example.test') -eq '0/0/0/0/N/utenti') 'S8 cliente cancellato: riga scollegata e disiscritta'
    # S9 e-mail non valida o NULL, poi valida
    $null = Run-Write ((Ins 1 'g1' 'non valida' 1) + (Ins 1 'g2' '<NULL>' 1))
    $s9a = Get-Value "SELECT COUNT(*) FROM newsletter_iscritti WHERE Email IN ('non valida', 'nonvalida')"
    $s9n = Get-Value "SELECT COUNT(*) FROM utenti WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'g2' AND Email IS NULL"
    $null = Run-Write "UPDATE utenti SET Email = 's9@example.test' WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'g2';"
    Check ($s9a -eq '0' -and $s9n -eq '1' -and (State 1 's9@example.test') -eq '1/0/0/0/S/utenti') 'S9 e-mail non valida o NULL = nessuna riga; da NULL a valida = iscritto'
    # S10 isolamento fra aziende
    $null = Run-Write ((Ins 1 'h1' 's10@example.test' 1) + (Ins 2 'h2' 's10@example.test' 1))
    $null = Run-Write "CALL NewsletterImposta(1, 's10@example.test', 0, 'gestionale', 0, @r);"
    Check ((State 1 's10@example.test') -eq '0/1/0/0/S/utenti' -and (State 2 's10@example.test') -eq '1/0/0/0/S/utenti' -and (Flag 'h2') -eq '1') 'S10 disiscrizione per azienda: l altra azienda resta iscritta'
    # S10b il ricalcolo conta solo i clienti della stessa azienda
    $null = Run-Write ((Ins 2 'h3' 's10b@example.test' 1) + (Ins 1 'h4' 's10b@example.test' 0))
    Check ((State 1 's10b@example.test') -eq '0/0/0/0/S/utenti' -and (State 2 's10b@example.test') -eq '1/0/0/0/S/utenti') 'S10b un cliente iscritto di un altra azienda non iscrive l indirizzo in questa'
    # S11 tipo 5
    $null = Run-Write (Ins 1 'i1' 's11@example.test' 1 5)
    Check ((State 1 's11@example.test') -eq '0/0/0/0/S/utenti') 'S11 cliente di tipo 5 con flag 1 = non iscritto (come le viste)'
    # S12 UPDATE su piu righe; S13 privacy senza effetti
    $null = Run-Write ((Ins 1 'j1' 's12@example.test' 0) + (Ins 1 'j2' 's12@example.test' 0))
    $null = Run-Write "UPDATE utenti SET NewsLetter = 1 WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome IN ('j1', 'j2');"
    $s12 = State 1 's12@example.test'
    $dm = Get-Value "SELECT DataModifica FROM newsletter_iscritti WHERE AziendeId = 1 AND Email = 's12@example.test'"
    $null = Run-Write "DO SLEEP(1.2); UPDATE utenti SET Privacy = 1 - COALESCE(Privacy, 0) WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'j1';"
    Check ($s12 -eq '1/0/0/0/S/utenti') 'S12 UPDATE su due clienti nella stessa istruzione = iscritto'
    Check ((Get-Value "SELECT DataModifica FROM newsletter_iscritti WHERE AziendeId = 1 AND Email = 's12@example.test'") -eq $dm) 'S13 un salvataggio che non tocca e-mail e flag non cambia la riga'
    # S14 normalizzazione; spazio iniziale = limite dichiarato (nessuna riga)
    $null = Run-Write ((Ins 1 'k1' 'K14@Example.TEST  ' 1) + (Ins 1 'k2' ' s14b@example.test' 1))
    Check ((State 1 'k14@example.test') -eq '1/0/0/0/S/utenti' -and (State 1 's14b@example.test') -eq '') 'S14 maiuscole e spazi finali normalizzati; spazio iniziale non trovato (limite dichiarato)'
    # S15 dati rieseguito: le scelte esplicite restano
    $null = Run-Write "CALL NewsletterImposta(1, 's3@example.test', 0, 'gestionale', 0, @r);"
    $ok15 = Run-Write $datiText
    Check ($ok15 -and (State 1 's3@example.test') -eq '0/1/0/0/S/utenti' -and (State 1 's4@example.test') -eq '1/0/1/1/S/utenti') 'S15 dati rieseguito non annulla disiscrizioni e consensi'
    # S16 routine con e-mail non valida
    Check ((Get-Value "CALL NewsletterImposta(1, 'senza chiocciola', 1, 'gestionale', 1, @r); SELECT @r;") -eq '-1') 'S16 NewsletterImposta con e-mail non valida = -1, nessuna scrittura'
    # S17 cambio di e-mail che la collation ai_ci della colonna giudica uguale (a@ -> a accentata @, byte C3 A1): il vecchio indirizzo va ricalcolato
    $null = Run-Write (Ins 1 'm1' 'a@s17.example.test' 1)
    $s17a = State 1 'a@s17.example.test'
    $null = Run-Write "UPDATE utenti SET Email = CONVERT(X'c3a1407331372e6578616d706c652e74657374' USING utf8mb4) WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'm1';"
    Check ($s17a -eq '1/0/0/0/S/utenti' -and (State 1 'a@s17.example.test') -eq '0/0/0/0/N/utenti') 'S17 cambio da a@ ad a accentata@: vecchio indirizzo disiscritto e scollegato'
    return ($failures.Count - $before)
}

try {
    Write-Host 'preparazione: LAB allo stato iniziale'
    Remove-Synthetic
    $null = Rollback
    Remove-Synthetic
    $fp0 = Get-Footprint
    $obj0 = Get-Objects
    Check ($obj0 -eq '0/0/0/0/0' -and (Get-Value "SELECT COUNT(*) FROM utenti WHERE RagioneSociale = 'KSNLTEST' OR Email LIKE '%@example.test'") -eq '0') 'stato iniziale senza oggetti della migrazione ne clienti sintetici'

    Write-Host '(1) preflight, forward, verify'
    $o = Invoke-Sql $mig['preflight']
    Check ($o -match 'NEWSLETTER_DB_PREFLIGHT_OK') 'preflight OK'
    $o = Invoke-Sql $mig['forward'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_DB_FORWARD_OK') 'forward OK'
    Check ((Get-Objects) -eq '2/3/5/2/6') 'oggetti: tabella e vista, 3 routine, 5 trigger, indice su utenti, 6 righe del registro'
    $o = Invoke-Sql $mig['verify']
    Check ($o -match 'NEWSLETTER_DB_VERIFY_OK') 'verify OK'
    Check ((Get-Footprint) -eq $fp0) 'forward non cambia utenti'
    $expRows = Get-Value "SELECT COUNT(DISTINCT u.AziendeId, NewsletterEmail(u.Email)) FROM utenti u WHERE NewsletterEmail(u.Email) IS NOT NULL AND u.Email NOT REGEXP '^[[:space:]]' AND COALESCE(u.RagioneSociale, '') <> 'KSNLTEST'"
    $expSub = Get-Value "SELECT COUNT(DISTINCT u.AziendeId, NewsletterEmail(u.Email)) FROM utenti u WHERE NewsletterEmail(u.Email) IS NOT NULL AND u.Email NOT REGEXP '^[[:space:]]' AND u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5 AND COALESCE(u.RagioneSociale, '') <> 'KSNLTEST'"
    $gotRows = Get-Value "SELECT COUNT(*) FROM newsletter_iscritti WHERE Origine = 'import_utenti'"
    $gotSub = Get-Value "SELECT COALESCE(SUM(Iscritto), 0) FROM newsletter_iscritti WHERE Origine = 'import_utenti'"
    Check ([int]$gotRows -gt 1000 -and $gotRows -eq $expRows -and $gotSub -eq $expSub -and (Get-Value "SELECT COUNT(*) FROM newsletter_iscritti WHERE ConsensoVerificato = 1 OR DataIscrizione IS NOT NULL") -eq '0') ('importazione: ' + $gotRows + ' indirizzi e ' + $gotSub + ' iscritti come i clienti, nessun consenso verificato ne data inventata')
    $o = Invoke-Sql $mig['forward'] -Write
    Check ((-not (Failed $o)) -and (Get-Value "SELECT COUNT(*) FROM newsletter_iscritti WHERE Origine = 'import_utenti'") -eq $gotRows -and (Get-Objects) -eq '2/3/5/2/6') 'forward rieseguito: nessuna riga doppia, registro di 6 righe'
    $plan = Invoke-Sql "EXPLAIN SELECT COUNT(*) FROM utenti u WHERE u.AziendeId = 1 AND u.Email = 'mario@example.test';"
    Check ($plan -match 'ix_utenti_azienda_email') 'piano: la ricerca dei clienti di un indirizzo usa l indice nuovo'

    Write-Host '(2) sequenze con clienti sintetici'
    $null = Run-Scenarios $mig['dati']
    # due connessioni concorrenti sullo stesso indirizzo
    $null = Run-Write ((Ins 1 'm1' 's17@example.test' 1) + (Ins 1 'm2' 's17@example.test' 1))
    $fa = Join-Path $tmp 'cA.sql'; $fb = Join-Path $tmp 'cB.sql'
    [IO.File]::WriteAllText($fa, "START TRANSACTION; UPDATE utenti SET NewsLetter = 0 WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'm1'; DO SLEEP(2); COMMIT;", $utf8)
    [IO.File]::WriteAllText($fb, "DO SLEEP(0.5); START TRANSACTION; UPDATE utenti SET NewsLetter = 0 WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'm2'; COMMIT;", $utf8)
    $oa = Join-Path $tmp 'cA.out'; $ob = Join-Path $tmp 'cB.out'
    $pa = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $labSql, '-SqlFile', $fa, '-Write') -RedirectStandardOutput $oa -RedirectStandardError ($oa + '.err') -PassThru -WindowStyle Hidden
    $pb = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $labSql, '-SqlFile', $fb, '-Write') -RedirectStandardOutput $ob -RedirectStandardError ($ob + '.err') -PassThru -WindowStyle Hidden
    $pa.WaitForExit(); $pb.WaitForExit()
    $ta = [IO.File]::ReadAllText($oa) + [IO.File]::ReadAllText($oa + '.err'); $tb = [IO.File]::ReadAllText($ob) + [IO.File]::ReadAllText($ob + '.err')
    Check ((-not (Failed $ta)) -and (-not (Failed $tb)) -and (State 1 's17@example.test') -eq '0/0/0/0/S/utenti') 'due connessioni concorrenti sullo stesso indirizzo: nessun errore ne stallo, stato finale giusto'
    $o = Invoke-Sql $mig['verify']
    Check ($o -match 'NEWSLETTER_DB_VERIFY_OK') 'verify OK dopo le sequenze'
    $null = Run-Write "UPDATE newsletter_iscritti SET Iscritto = 1 - Iscritto WHERE AziendeId = 1 AND Email = 's1@example.test';"
    $o = Invoke-Sql $mig['verify']
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_DB_VERIFY' -and $o -notmatch 'NEWSLETTER_DB_VERIFY_OK') 'verify si ferma se uno stato non corrisponde ai clienti'
    $null = Run-Write "CALL NewsletterRicalcola(1, 's1@example.test');"
    Check ((Invoke-Sql $mig['verify']) -match 'NEWSLETTER_DB_VERIFY_OK') 'NewsletterRicalcola ripara lo stato'
    Remove-Synthetic

    Write-Host '(3) dati, interruzioni, rollback'
    $null = Run-Write "DELETE FROM newsletter_iscritti; DELETE FROM sysparametristored WHERE NomeStore = 'NewsletterImposta';"
    $o = Invoke-Sql $mig['dati'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_DB_DATI_OK' -and (Invoke-Sql $mig['verify']) -match 'NEWSLETTER_DB_VERIFY_OK') 'dati: struttura presente senza dati = righe e registro completati'
    $o = Invoke-Sql $mig['rollback'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_DB_ROLLBACK_NOT_CONFIRMED' -and (Get-Objects) -eq '2/3/5/2/6') 'rollback senza conferma: rifiutato, nulla tolto'
    $o = Rollback
    Check ((-not (Failed $o)) -and (Get-Objects) -eq '0/0/0/0/0' -and (Get-Footprint) -eq $fp0) 'rollback confermato: oggetti tolti, utenti come prima'
    $o = Invoke-Sql $mig['dati'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_DB_STRUCTURE_MISSING' -and (Get-Objects) -eq '0/0/0/0/0') 'dati senza struttura: si ferma senza scrivere'
    $steps = @([regex]::Matches($mig['forward'], '(?m)^-- STEP (\d+)') | ForEach-Object { [int]$_.Groups[1].Value })
    foreach ($s in $steps) {
        $null = Rollback
        $p = Invoke-Sql (Get-ForwardBefore $s) -Write
        $o = Invoke-Sql $mig['forward'] -Write
        Check ((-not (Failed $p)) -and (-not (Failed $o)) -and (Invoke-Sql $mig['verify']) -match 'NEWSLETTER_DB_VERIFY_OK') ('ripresa dopo un interruzione prima del passo ' + $s)
    }

    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(4) mutanti'
        $mutants = @(
            @('ricalcolo-senza-azienda', 'WHERE u.AziendeId = parAziendeId AND u.Email LIKE eLike', 'WHERE u.Email LIKE eLike'),
            @('vecchio-indirizzo-ignorato', "            CALL NewsletterRicalcola(OLD.AziendeId, OLD.Email);`n", "            DO 0;`n"),
            @('confronto-non-null-safe', 'OR NOT (NewsletterEmail(OLD.Email) <=> NewsletterEmail(NEW.Email)) OR NOT (OLD.AziendeId <=> NEW.AziendeId) OR NOT (OLD.UtentiTipoId', 'OR NewsletterEmail(OLD.Email) <> NewsletterEmail(NEW.Email) OR NOT (OLD.AziendeId <=> NEW.AziendeId) OR NOT (OLD.UtentiTipoId'),
            @('cambio-email-con-collation', 'NOT (NewsletterEmail(OLD.Email) <=> NewsletterEmail(NEW.Email))', 'NOT (OLD.Email <=> NEW.Email)'),
            @('scheda-vecchia-reiscrive', '        SET NEW.NewsLetter = 0;', '        SET NEW.NewsLetter = NEW.NewsLetter;'),
            @('ordine-invertito', "            UPDATE newsletter_iscritti SET DisiscrittoEsplicito = 0, IscrittoDiretto = 1, ConsensoVerificato = IF(parConsenso = 1, 1, ConsensoVerificato), DataConsenso = IF(parConsenso = 1, NOW(), DataConsenso) WHERE AziendeId = parAziendeId AND Email = e;`n            UPDATE utenti SET NewsLetter = 1 WHERE AziendeId = parAziendeId AND Email LIKE eLike ESCAPE '!' AND NewsletterEmail(Email) = e AND NOT (NewsLetter <=> 1);",
              "            UPDATE utenti SET NewsLetter = 1 WHERE AziendeId = parAziendeId AND Email LIKE eLike ESCAPE '!' AND NewsletterEmail(Email) = e AND NOT (NewsLetter <=> 1);`n            UPDATE newsletter_iscritti SET DisiscrittoEsplicito = 0, IscrittoDiretto = 1, ConsensoVerificato = IF(parConsenso = 1, 1, ConsensoVerificato), DataConsenso = IF(parConsenso = 1, NOW(), DataConsenso) WHERE AziendeId = parAziendeId AND Email = e;"),
            @('dati-sovrascrive', 'ON DUPLICATE KEY UPDATE Id = newsletter_iscritti.Id', 'ON DUPLICATE KEY UPDATE Iscritto = VALUES(Iscritto), DisiscrittoEsplicito = 0'),
            @('tipo-5-iscritto', "COALESCE(SUM(IF(u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5, 1, 0)), 0)", "COALESCE(SUM(IF(u.NewsLetter = 1, 1, 0)), 0)"),
            @('cancellazione-ignorata', "    CALL NewsletterRicalcola(OLD.AziendeId, OLD.Email);`nEND`$`$`nDELIMITER ;", "    DO 0;`nEND`$`$`nDELIMITER ;")
        )
        $killed = 0; $count = 0
        foreach ($m in $mutants) {
            if ($MutantFilter -ne '' -and $m[0] -notlike $MutantFilter) { continue }
            $count++
            $fw = $mig['forward']; $dt = $mig['dati']
            if (-not ($fw.Contains($m[1]) -or $dt.Contains($m[1]))) { $failures.Add('mutante ' + $m[0] + ': testo da mutare non trovato'); Write-Host ('  FAIL mutante ' + $m[0] + ': testo non trovato'); continue }
            $fw = $fw.Replace($m[1], $m[2]); $dt = $dt.Replace($m[1], $m[2])
            $null = Rollback
            $o = Invoke-Sql $fw -Write
            $script:quiet = $true
            $n = 0
            $fwBroken = Failed $o
            if (-not $fwBroken) { $n = Run-Scenarios $dt }
            $script:quiet = $false
            for ($i = 0; $i -lt $n; $i++) { $failures.RemoveAt($failures.Count - 1) }
            # un mutante che rompe il forward non prova nulla: lo si segnala invece di contarlo ucciso
            if ($fwBroken) { $failures.Add('mutante ' + $m[0] + ': forward mutato non eseguibile'); Write-Host ('  FAIL mutante ' + $m[0] + ': forward mutato non eseguibile'); Remove-Synthetic; continue }
            Remove-Synthetic
            if ($n -gt 0) { $killed++; Write-Host ('  ok   mutante ' + $m[0] + ' ucciso') } else { $failures.Add('mutante ' + $m[0] + ' SOPRAVVISSUTO'); Write-Host ('  FAIL mutante ' + $m[0] + ' SOPRAVVISSUTO') }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $count)
    }
}
finally {
    $script:quiet = $false
    try { Remove-Synthetic; $null = Rollback } catch { }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count -gt 0) { Write-Host ('NEWSLETTER_DB FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'NEWSLETTER_DB PASS'
