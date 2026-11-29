[CmdletBinding()]
param([switch]$SkipMutants, [string]$MutantFilter = '')

# NEWSLETTER-VIEWS-1A. Prova degli script di docs/NEWSLETTER_VIEWS_DB_SCRIPTS.md sul database LAB locale (identita verificata da Tools\Invoke-KeepStoreLabSql.ps1),
# sopra la migrazione NEWSLETTER-TABLE-1A (docs/NEWSLETTER_DB_SCRIPTS.md), con gli script REALI estratti dai documenti:
#  - preflight: elenca le viste di prova (forma esatta) e lascia fuori due viste esca con nome numerico e forma diversa;
#  - forward: archivio, cancellazione delle sole viste di prova, vista vnewsletter_destinatari, trigger NewsletterUtenti_au corretto; verify;
#  - vista = calcolo indipendente (EXCEPT nei due sensi); tempi sotto 10 s;
#  - 13 sequenze con clienti SINTETICI (RagioneSociale KSNLTEST, indirizzi example.test) e risultati attesi scritti a mano: due aziende con lo stesso indirizzo, disiscrizione
#    in una sola, due listini, cliente piu recente di tipo 5, iscritto diretto, tipo NULL, maiuscole e spazi, solo tipo 5, listino NULL, cliente con flag 0, prefisso comune,
#    cambio di e-mail accentata (trigger), indirizzo disiscritto nella tabella con il flag del cliente ancora a 1;
#  - verify che si ferma con una vista di prova ricreata; forward rieseguito e ripreso prima di OGNI passo; rollback di TABLE-1A rifiutato prima di quello di VIEWS-1A;
#    rollback di VIEWS-1A = vecchie viste con definizione identica;
#  - mutazioni del forward (una per volta): la prova deve fallire.
# Alla fine il LAB torna allo stato iniziale (vecchie viste come prima, nessun oggetto della newsletter). Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-newsletterviews-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
function Get-Scripts([string]$docName, [string]$prefix, [string[]]$kinds) {
    $doc = [IO.File]::ReadAllText((Join-Path $root ('docs\' + $docName)), $utf8)
    $r = @{}
    foreach ($k in $kinds) {
        $m = [regex]::Match($doc, '(?s)## ' + [regex]::Escape($prefix + $k) + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
        if (-not $m.Success) { throw ('script non trovato nel documento: ' + $prefix + $k) }
        $r[$k] = ($m.Groups[1].Value -replace '\r\n', "`n")
    }
    return $r
}
$tab = Get-Scripts 'NEWSLETTER_DB_SCRIPTS.md' '20261129_NEWSLETTER_TABLE_1A_' @('forward', 'rollback')
$mig = Get-Scripts 'NEWSLETTER_VIEWS_DB_SCRIPTS.md' '20261129_NEWSLETTER_VIEWS_1A_' @('preflight', 'forward', 'verify', 'rollback')
$failures = New-Object System.Collections.Generic.List[string]
$script:quiet = $false
function Check([bool]$ok, [string]$name) {
    if ($ok) { if (-not $script:quiet) { Write-Host ('  ok ' + $name) } }
    else { $failures.Add($name); if (-not $script:quiet) { Write-Host ('  FAIL ' + $name) } }
}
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
$isProva = "TABLE_NAME REGEXP '^[1-9][0-9]*_' AND TABLE_NAME NOT LIKE '%ksnltest%'"
function Get-OldViews { return (Get-Value "SELECT COALESCE(GROUP_CONCAT(CONCAT(TABLE_NAME, '=', CRC32(VIEW_DEFINITION)) ORDER BY TABLE_NAME SEPARATOR ';'), '') FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND $isProva") }
function Get-Has([string]$name) { return (Get-Value "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '$name'") }
function Remove-Synthetic {
    $sql = "DELETE FROM utenti WHERE RagioneSociale = 'KSNLTEST'; DELETE FROM logoperazioni WHERE Descrizione LIKE '%KSNLTEST%';"
    if ((Get-Has 'newsletter_iscritti') -eq '1') { $sql += " DELETE FROM newsletter_iscritti WHERE Email LIKE '%example.test%';" }
    $null = Invoke-Sql $sql -Write
}
function Rollback-Views { return (Invoke-Sql $mig['rollback'] -Write) }
function Rollback-Table { return (Invoke-Sql ("SET @KeepStoreConfirmDropNewsletter = 1;`n" + $tab['rollback']) -Write) }
$decoys = "DROP VIEW IF EXISTS ``99_ksnltest``, ``98_ksnltest``, ``97_ksnltest``;`n"
# Rete di sicurezza: ricrea dalle definizioni lette all'inizio le vecchie viste che mancassero (per esempio dopo un'interruzione del test)
$script:orig = @()
function Restore-Original {
    foreach ($o in $script:orig) {
        if ((Get-Has $o.Name) -eq '0') { $null = Invoke-Sql ('CREATE VIEW `' + $o.Name.Replace('`', '``') + '` AS ' + $o.Def + ';') -Write }
    }
}
function Get-ForwardBefore([int]$step, [string]$text) {
    $ms = [regex]::Matches($text, '(?m)^-- STEP (\d+)')
    foreach ($x in $ms) { if ([int]$x.Groups[1].Value -eq $step) { return $text.Substring(0, $x.Index) } }
    throw ('passo non trovato: ' + $step)
}
function Ins([int]$az, [string]$tag, [string]$email, [int]$nl, [string]$tipo, [string]$listino) {
    return "INSERT INTO utenti (AziendeId, RagioneSociale, CognomeNome, Email, NewsLetter, UtentiTipoId, Listino) VALUES ($az, 'KSNLTEST', '$tag', '$email', $nl, $tipo, $listino);`n"
}
function Flag([string]$tag) { return (Get-Value "SELECT NewsLetter FROM utenti WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = '$tag'") }
function Rows([string]$email) { return (Get-Value "SELECT COALESCE(GROUP_CONCAT(CONCAT(AziendeId, ':', COALESCE(Listino, 'N')) ORDER BY AziendeId, Listino SEPARATOR ','), '') FROM vnewsletter_destinatari WHERE Email = '$email'") }
$oracle = @"
WITH p AS (
  SELECT DISTINCT u.AziendeId, u.Listino, CONVERT(LOWER(TRIM(u.Email)) USING utf8mb4) COLLATE utf8mb4_bin AS e
    FROM utenti u JOIN newsletter_iscritti n ON n.AziendeId = u.AziendeId AND CONVERT(n.Email USING utf8mb4) COLLATE utf8mb4_bin = CONVERT(LOWER(TRIM(u.Email)) USING utf8mb4) COLLATE utf8mb4_bin
   WHERE n.Iscritto = 1 AND u.NewsLetter = 1 AND IFNULL(u.UtentiTipoId, 0) <> 5 AND ASCII(u.Email) NOT IN (9, 10, 11, 12, 13, 32)),
o AS (
  SELECT AziendeId, Listino, e FROM p
  UNION
  SELECT n.AziendeId, NULL, CONVERT(n.Email USING utf8mb4) COLLATE utf8mb4_bin FROM newsletter_iscritti n
    LEFT JOIN (SELECT DISTINCT AziendeId, e FROM p) x ON x.AziendeId = n.AziendeId AND x.e = CONVERT(n.Email USING utf8mb4) COLLATE utf8mb4_bin
   WHERE n.Iscritto = 1 AND x.e IS NULL),
d AS (SELECT AziendeId, Listino, CONVERT(Email USING utf8mb4) COLLATE utf8mb4_bin AS e FROM vnewsletter_destinatari)
SELECT CONCAT((SELECT COUNT(*) FROM (SELECT * FROM o EXCEPT SELECT * FROM d) a), '/', (SELECT COUNT(*) FROM (SELECT * FROM d EXCEPT SELECT * FROM o) b), '/', (SELECT COUNT(*) FROM d));
"@
function Check-Structure([int]$n) {
    Check ((Get-OldViews) -eq '') 'le vecchie viste di prova non ci sono piu'
    Check ((Get-Value 'SELECT COUNT(*) FROM newsletter_viste_archivio') -eq [string]$n) ('archivio di ' + $n + ' viste')
    Check ((Get-Has '99_ksnltest') -eq '1' -and (Get-Has '98_ksnltest') -eq '1') 'le viste esca (nome numerico, forma diversa) restano'
    Check ((Invoke-Sql $mig['verify']) -match 'NEWSLETTER_VIEWS_VERIFY_OK') 'verify OK'
    $r = Get-Value $oracle
    Check ($r -match '^0/0/\d+$' -and [int]($r.Split('/')[2]) -gt 1000) ('vista = calcolo indipendente (in meno/in piu/righe: ' + $r + ')')
}

# Sequenze sintetiche (dopo il forward). Restituisce il numero di fallimenti.
function Run-Scenarios {
    $before = $failures.Count
    Remove-Synthetic
    $null = Run-Write ((Ins 1 'w1' 'v1@example.test' 1 '1' '6') + (Ins 2 'w2' 'v1@example.test' 1 '1' '6'))
    Check ((Rows 'v1@example.test') -eq '1:6,2:6') 'V1 stesso indirizzo in due aziende = una riga per azienda'
    $null = Run-Write "CALL NewsletterImposta(1, 'v1@example.test', 0, 'gestionale', 0, @r);"
    Check ((Rows 'v1@example.test') -eq '2:6') 'V2 disiscritto in Azienda 1 = assente in 1, presente in 2'
    $null = Run-Write ((Ins 1 'w3' 'v3@example.test' 1 '1' '1') + (Ins 1 'w4' 'v3@example.test' 1 '1' '5'))
    Check ((Rows 'v3@example.test') -eq '1:1,1:5') 'V3 due clienti iscritti in due listini = due righe'
    $null = Run-Write ((Ins 1 'w5' 'v4@example.test' 1 '1' '2') + (Ins 1 'w6' 'v4@example.test' 1 '5' '9'))
    Check ((Rows 'v4@example.test') -eq '1:2') 'V4 cliente piu recente di tipo 5 = solo il listino dell altro cliente'
    $null = Run-Write "CALL NewsletterImposta(1, 'v5@example.test', 1, 'gestionale', 1, @r);"
    Check ((Rows 'v5@example.test') -eq '1:N') 'V5 iscritto diretto senza cliente = senza listino'
    $null = Run-Write (Ins 1 'w7' 'v6@example.test' 1 'NULL' '3')
    Check ((Rows 'v6@example.test') -eq '1:3') 'V6 cliente con tipo NULL = presente'
    $null = Run-Write (Ins 1 'w8' 'V7@Example.TEST  ' 1 '1' '4')
    Check ((Rows 'v7@example.test') -eq '1:4') 'V7 maiuscole e spazi finali = indirizzo normalizzato'
    $null = Run-Write (Ins 1 'w9' 'v8@example.test' 1 '5' '6')
    Check ((Rows 'v8@example.test') -eq '') 'V8 solo cliente di tipo 5 = assente'
    $null = Run-Write (Ins 1 'w10' 'v9@example.test' 1 '1' 'NULL')
    Check ((Rows 'v9@example.test') -eq '1:N') 'V9 cliente iscritto senza listino = senza listino'
    $null = Run-Write ((Ins 1 'w11' 'v10@example.test' 1 '1' '1') + (Ins 1 'w12' 'v10@example.test' 0 '1' '7'))
    Check ((Rows 'v10@example.test') -eq '1:1') 'V10 cliente con flag 0 = il suo listino non compare'
    $null = Run-Write ((Ins 1 'w13' 'p@v11.example.test' 1 '1' '1') + (Ins 1 'w14' 'p@v11.example.test.it' 1 '1' '2'))
    Check ((Rows 'p@v11.example.test') -eq '1:1' -and (Rows 'p@v11.example.test.it') -eq '1:2') 'V11 indirizzi con prefisso comune restano separati'
    $null = Run-Write (Ins 1 'w15' 'a@v12.example.test' 1 '1' '3')
    $v12a = Rows 'a@v12.example.test'
    $null = Run-Write "UPDATE utenti SET Email = CONVERT(X'c3a1407631322e6578616d706c652e74657374' USING utf8mb4) WHERE RagioneSociale = 'KSNLTEST' AND CognomeNome = 'w15';"
    Check ($v12a -eq '1:3' -and (Rows 'a@v12.example.test') -eq '' -and (Get-Value "SELECT Iscritto FROM newsletter_iscritti WHERE AziendeId = 1 AND Email = 'a@v12.example.test'") -eq '0') 'V12 cambio da a@ ad a accentata@ = vecchio indirizzo disiscritto (trigger corretto)'
    # V13 per le campagne decide la tabella: un indirizzo disiscritto scritto direttamente in newsletter_iscritti (flag del cliente ancora a 1) non compare
    $null = Run-Write (Ins 1 'w16' 'v13@example.test' 1 '1' '2')
    $v13a = Rows 'v13@example.test'
    $null = Run-Write "UPDATE newsletter_iscritti SET Iscritto = 0, DisiscrittoEsplicito = 1 WHERE AziendeId = 1 AND Email = 'v13@example.test';"
    Check ($v13a -eq '1:2' -and (Flag 'w16') -eq '1' -and (Rows 'v13@example.test') -eq '') 'V13 indirizzo disiscritto nella tabella = assente anche con il flag del cliente a 1'
    Remove-Synthetic
    return ($failures.Count - $before)
}

try {
    Write-Host 'preparazione: LAB allo stato iniziale'
    Remove-Synthetic
    $null = Rollback-Views
    $null = Rollback-Table
    $null = Invoke-Sql $decoys -Write
    $defs = Invoke-Sql "SELECT TABLE_NAME, VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND $isProva ORDER BY TABLE_NAME;"
    $script:orig = @($defs -split "`n" | Where-Object { $_ -match '^[1-9][0-9]*_[^\t]*\t' } | ForEach-Object { $p = $_.Split("`t"); New-Object PSObject -Property @{ Name = $p[0]; Def = $p[1] } })
    $old0 = Get-OldViews
    $n0 = $script:orig.Count
    Check ($n0 -ge 1 -and (Get-Has 'newsletter_iscritti') -eq '0' -and (Get-Has 'newsletter_viste_archivio') -eq '0') ('stato iniziale: ' + $n0 + ' viste di prova, nessun oggetto della newsletter')
    $null = Invoke-Sql ($decoys + "CREATE VIEW ``99_ksnltest`` AS SELECT Email AS email FROM utenti WHERE Listino = 99;`nCREATE VIEW ``98_ksnltest`` AS SELECT Email AS email FROM utenti WHERE UtentiTipoId <> 5 AND Email <> '' AND Listino = 97 AND NewsLetter = 1;") -Write

    Write-Host '(1) preflight, forward, verify'
    $o = Invoke-Sql $tab['forward'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_DB_FORWARD_OK') 'forward di NEWSLETTER-TABLE-1A OK'
    $o = Invoke-Sql $mig['preflight']
    $toRemove = @([regex]::Matches($o, '(?m)^\S+\tARCHIVIA_E_TOGLIE')).Count
    Check ($o -match 'NEWSLETTER_VIEWS_PREFLIGHT_OK' -and $toRemove -eq $n0 -and $o -match '(?m)^98_ksnltest\tNON_TOCCA' -and $o -match '(?m)^99_ksnltest\tNON_TOCCA') ('preflight OK: ' + $toRemove + ' viste da togliere, esche non toccate')
    $o = Invoke-Sql $mig['forward'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_VIEWS_FORWARD_OK') 'forward OK'
    Check-Structure $n0
    $sw = [Diagnostics.Stopwatch]::StartNew(); $all = Get-Value 'SELECT COUNT(*) FROM vnewsletter_destinatari'; $t1 = $sw.Elapsed.TotalSeconds
    $sw = [Diagnostics.Stopwatch]::StartNew(); $one = Get-Value 'SELECT COUNT(*) FROM vnewsletter_destinatari WHERE AziendeId = 2 AND Listino = 10'; $t2 = $sw.Elapsed.TotalSeconds
    Check ($all -match '^\d+$' -and $one -match '^\d+$' -and $t1 -lt 10 -and $t2 -lt 10) ('tempi: vista intera ' + [Math]::Round($t1, 1) + ' s, un azienda e un listino ' + [Math]::Round($t2, 1) + ' s (con l avvio del client)')

    Write-Host '(2) sequenze con clienti sintetici'
    $null = Run-Scenarios
    Check ((Invoke-Sql $mig['verify']) -match 'NEWSLETTER_VIEWS_VERIFY_OK') 'verify OK dopo le sequenze'
    $null = Invoke-Sql "CREATE VIEW ``97_ksnltest`` AS SELECT Email AS email FROM utenti WHERE UtentiTipoId <> 5 AND Email <> '' AND Listino = 97 AND NewsLetter = 1;" -Write
    $o = Invoke-Sql $mig['verify']
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_VIEWS_VERIFY' -and $o -notmatch 'NEWSLETTER_VIEWS_VERIFY_OK') 'verify si ferma se rimane una vista con la forma di prova'
    $null = Invoke-Sql 'DROP VIEW IF EXISTS `97_ksnltest`;' -Write

    Write-Host '(3) rieseguito, interruzioni, rollback'
    $o = Invoke-Sql $mig['forward'] -Write
    Check ((-not (Failed $o)) -and (Get-Value 'SELECT COUNT(*) FROM newsletter_viste_archivio') -eq [string]$n0 -and (Invoke-Sql $mig['verify']) -match 'NEWSLETTER_VIEWS_VERIFY_OK') 'forward rieseguito: nulla cambia'
    $o = Rollback-Table
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_DB_ROLLBACK_VIEWS_FIRST' -and (Get-Has 'newsletter_iscritti') -eq '1' -and (Get-Has 'vnewsletter_destinatari') -eq '1') 'rollback di TABLE-1A rifiutato finche c e VIEWS-1A, nulla tolto'
    $steps = @([regex]::Matches($mig['forward'], '(?m)^-- STEP (\d+)') | ForEach-Object { [int]$_.Groups[1].Value })
    foreach ($s in $steps) {
        $null = Rollback-Views
        $p = Invoke-Sql (Get-ForwardBefore $s $mig['forward']) -Write
        $o = Invoke-Sql $mig['forward'] -Write
        Check ((-not (Failed $p)) -and (-not (Failed $o)) -and (Get-OldViews) -eq '' -and (Get-Value 'SELECT COUNT(*) FROM newsletter_viste_archivio') -eq [string]$n0 -and (Invoke-Sql $mig['verify']) -match 'NEWSLETTER_VIEWS_VERIFY_OK') ('ripresa dopo un interruzione prima del passo ' + $s)
    }
    $o = Rollback-Views
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_VIEWS_ROLLBACK_OK' -and (Get-OldViews) -eq $old0 -and (Get-Has 'vnewsletter_destinatari') -eq '0' -and (Get-Has 'newsletter_viste_archivio') -eq '0' -and (Get-Has '99_ksnltest') -eq '1' -and (Get-Value "SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterVisteRipristina'") -eq '0') 'rollback: vecchie viste con definizione identica, vista nuova e archivio tolti, esche intatte'
    $o = Rollback-Views
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_VIEWS_ROLLBACK_OK') 'rollback rieseguito senza archivio: nessun errore'

    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(4) mutanti'
        $nl = "`n"
        $mutants = @(
            @('join-senza-azienda', 'ON n.AziendeId = u.AziendeId AND n.Email = NewsletterEmail(u.Email)', 'ON n.Email = NewsletterEmail(u.Email)'),
            @('iscritto-tolto', 'WHERE n.Iscritto = 1 AND u.NewsLetter = 1 AND', 'WHERE u.NewsLetter = 1 AND'),
            @('tipo5-tolto', 'AND u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5 AND', 'AND u.NewsLetter = 1 AND'),
            @('flag-tolto', 'WHERE n.Iscritto = 1 AND u.NewsLetter = 1 AND', 'WHERE n.Iscritto = 1 AND'),
            @('gruppo-null-sempre', ' WHERE n.Iscritto = 1 AND q.e IS NULL;', ' WHERE n.Iscritto = 1;'),
            @('riconoscimento-solo-nome', ("REGEXP '^[1-9][0-9]*_'" + $nl + "   AND CAST(v.VIEW_DEFINITION"), ("REGEXP '^[1-9][0-9]*_'" + $nl + "   AND 1 = 1 OR CAST(v.VIEW_DEFINITION")),
            @('archivio-saltato', 'WHERE @ks_go = 1 AND v.TABLE_SCHEMA', 'WHERE 1 = 0 AND v.TABLE_SCHEMA'),
            @('trigger-vecchio', 'NOT (NewsletterEmail(OLD.Email) <=> NewsletterEmail(NEW.Email))', 'NOT (OLD.Email <=> NEW.Email)')
        )
        $killed = 0; $count = 0
        foreach ($m in $mutants) {
            if ($MutantFilter -ne '' -and $m[0] -notlike $MutantFilter) { continue }
            $count++
            if (-not $mig['forward'].Contains($m[1])) { $failures.Add('mutante ' + $m[0] + ': testo da mutare non trovato'); Write-Host ('  FAIL mutante ' + $m[0] + ': testo non trovato'); continue }
            $fw = $mig['forward'].Replace($m[1], $m[2])
            $null = Rollback-Views
            Restore-Original
            $o = Invoke-Sql $fw -Write
            if (Failed $o) { $failures.Add('mutante ' + $m[0] + ': forward mutato non eseguibile'); Write-Host ('  FAIL mutante ' + $m[0] + ': forward mutato non eseguibile'); continue }
            $script:quiet = $true
            $before = $failures.Count
            Check-Structure $n0
            $null = Run-Scenarios
            $n = $failures.Count - $before
            $script:quiet = $false
            for ($i = 0; $i -lt $n; $i++) { $failures.RemoveAt($failures.Count - 1) }
            if ($n -gt 0) { $killed++; Write-Host ('  ok   mutante ' + $m[0] + ' ucciso') } else { $failures.Add('mutante ' + $m[0] + ' SOPRAVVISSUTO'); Write-Host ('  FAIL mutante ' + $m[0] + ' SOPRAVVISSUTO') }
        }
        $null = Rollback-Views
        Restore-Original
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $count)
    }
}
finally {
    $script:quiet = $false
    try {
        Remove-Synthetic
        $null = Rollback-Views
        Restore-Original
        $null = Rollback-Table
        $null = Invoke-Sql $decoys -Write
        if ($script:orig.Count -gt 0) {
            Check ((Get-OldViews) -eq $old0 -and (Get-Has 'newsletter_iscritti') -eq '0' -and (Get-Has 'newsletter_viste_archivio') -eq '0' -and (Get-Has '99_ksnltest') -eq '0') 'stato finale uguale a quello iniziale'
        }
    } catch { $failures.Add('pulizia finale: ' + $_.Exception.Message) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count -gt 0) { Write-Host ('NEWSLETTER_VIEWS FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'NEWSLETTER_VIEWS PASS'
