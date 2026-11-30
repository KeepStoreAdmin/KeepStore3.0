[CmdletBinding()]
param([switch]$SkipMutants)

# NEWSLETTER-DOUBLE-OPTIN-1A. Prova sul database LAB degli script di docs/NEWSLETTER_OPTIN_DB_SCRIPTS.md (estratti dal documento, nessuna copia):
# tabella newsletter_conferme e routine NewsletterConfermaRichiedi / NewsletterConfermaAnnulla / NewsletterConfermaEsegui.
# Il consenso nasce solo alla conferma; una richiesta annulla le aperte dello stesso indirizzo e azienda; al massimo 3 richieste in 24 ore;
# conferma: altra azienda -1, annullata -1, gia usata -2, scaduta -3, limite -4, disiscritto dopo la richiesta -5; con un guasto dentro la
# transazione nulla resta scritto. Applica prima gli script della tabella newsletter (TABLE-1A) se mancano e alla fine riporta il LAB come era.
# Righe sintetiche (@example.test). Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$labSql = Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-optindb-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
function Get-Scripts([string]$file, [string]$prefix, [string[]]$names) {
    $doc = [IO.File]::ReadAllText((Join-Path $root $file), $utf8)
    $h = @{}
    foreach ($k in $names) {
        $m = [regex]::Match($doc, '(?s)## ' + [regex]::Escape($prefix + $k) + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
        if (-not $m.Success) { throw ('script non trovato nel documento: ' + $file + ' ' + $k) }
        $h[$k] = ($m.Groups[1].Value -replace '\r\n', "`n")
    }
    return $h
}
$base = Get-Scripts 'docs\NEWSLETTER_DB_SCRIPTS.md' '20261129_NEWSLETTER_TABLE_1A_' @('forward', 'rollback')
$opt = $null
$failures = New-Object System.Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { $failures.Add($name); Write-Host ('  FAIL ' + $name) } }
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
function Get-Value([string]$sql, [switch]$Write) {
    $out = Invoke-Sql $sql -Write:$Write
    if (Failed $out) { return '<ERRORE>' }
    $lines = @($out -split "`n" | Where-Object { $_ -ne '' -and $_ -notmatch '^mode=' })
    if ($lines.Count -lt 2) { return '' }
    return $lines[$lines.Count - 1].Trim()
}
function KsHash([string]$t) { return "SHA2('ks-optin-" + $t + "', 256)" }
function Req([int]$az, [string]$email, [string]$t) { return (Get-Value ("CALL NewsletterConfermaRichiedi($az, '$email', " + (KsHash $t) + ", 'registrazione_web', @r); SELECT @r;") -Write) }
function Ann([int]$az, [string]$t) { return (Get-Value ("CALL NewsletterConfermaAnnulla($az, " + (KsHash $t) + ", @r); SELECT @r;") -Write) }
# come il sito: transazione, COMMIT solo con esito positivo, altrimenti ROLLBACK
function Ese([int]$az, [string]$t) { return (Get-Value ("START TRANSACTION; CALL NewsletterConfermaEsegui($az, " + (KsHash $t) + ", @r); SET @q = IF(@r > 0, 'COMMIT', 'ROLLBACK'); PREPARE ks_q FROM @q; EXECUTE ks_q; DEALLOCATE PREPARE ks_q; SELECT IF(@r > 0, 'OK', @r);") -Write) }
# conferma: U = usata, A = annullata, - = no
function Row([string]$t) { return (Get-Value ("SELECT CONCAT(IF(DataUso IS NULL, '-', 'U'), IF(DataAnnullo IS NULL, '-', 'A')) FROM newsletter_conferme WHERE CodiceHash = " + (KsHash $t))) }
# iscrizione: Iscritto/IscrittoDiretto/DisiscrittoEsplicito/ConsensoVerificato, 'nessuna' se manca
function NState([int]$az, [string]$email) { $v = Get-Value "SELECT COALESCE((SELECT CONCAT_WS('/', Iscritto, IscrittoDiretto, DisiscrittoEsplicito, ConsensoVerificato) FROM newsletter_iscritti WHERE AziendeId = $az AND Email = '$email'), 'nessuna')"; return $v }
function Objects { return (Get-Value "SELECT CONCAT((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('newsletter_iscritti', 'newsletter_conferme')), '/', (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'Newsletter%'))") }
function Remove-Synthetic {
    $sql = "DELETE FROM utenti WHERE RagioneSociale = 'KSOPTIN';"
    if ((Get-Value "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_conferme'") -eq '1') { $sql += " DELETE FROM newsletter_conferme WHERE Email LIKE 'ks.optin.%';" }
    if ((Get-Value "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti'") -eq '1') { $sql += " DELETE FROM newsletter_iscritti WHERE Email LIKE 'ks.optin.%';" }
    $null = Invoke-Sql $sql -Write
}
$confirmOptin = "SET @KeepStoreConfirmDropNewsletterOptin = 1;`n"
$confirmBase = "SET @KeepStoreConfirmDropNewsletter = 1;`n"
$appliedBase = $false

try {
    $o0 = Objects
    Check ($o0 -eq '0/0') ('D00 LAB senza oggetti newsletter alla partenza (' + $o0 + ')')
    if ($o0 -ne '0/0') { throw 'precondizione' }
    $o = Invoke-Sql $base['forward'] -Write; $appliedBase = $true
    Check (-not (Failed $o)) 'D00 tabella newsletter (TABLE-1A) applicata dal documento'
    $opt = Get-Scripts 'docs\NEWSLETTER_OPTIN_DB_SCRIPTS.md' '20261130_NEWSLETTER_OPTIN_1A_' @('preflight', 'forward', 'verify', 'rollback')
    Remove-Synthetic

    $o = Invoke-Sql $opt['preflight']
    Check ($o -match 'NEWSLETTER_OPTIN_PREFLIGHT_OK') 'D01 preflight OK'
    $o = Invoke-Sql $opt['forward'] -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_OPTIN_FORWARD_OK') 'D01 forward OK'
    $o = Invoke-Sql $opt['verify']
    Check ($o -match 'NEWSLETTER_OPTIN_VERIFY_OK') 'D01 verify OK'

    Write-Host '(2) richieste'
    Check ((Req 1 'non valida' 'x0') -eq '-1' -and (Get-Value ("CALL NewsletterConfermaRichiedi(1, 'ks.optin.x@example.test', 'abc', 'registrazione_web', @r); SELECT @r;") -Write) -eq '-1' -and (Req 0 'ks.optin.x@example.test' 'x1') -eq '-1') 'D02 e-mail, codice o azienda non validi = -1'
    $r = Req 1 'ks.optin.a@example.test' 'a1'
    Check ([int]$r -gt 0 -and (Row 'a1') -eq '--' -and (NState 1 'ks.optin.a@example.test') -eq 'nessuna') 'D03 richiesta valida: aperta, nessuna iscrizione ne consenso'
    $null = Req 1 'KS.Optin.A@example.test ' 'a2'
    Check ((Row 'a1') -eq '-A' -and (Row 'a2') -eq '--') 'D04 una nuova richiesta (stesso indirizzo normalizzato) annulla la precedente'
    $r3 = Req 1 'ks.optin.a@example.test' 'a3'
    $r4 = Req 1 'ks.optin.a@example.test' 'a4'
    Check ([int]$r3 -gt 0 -and $r4 -eq '-4' -and (Row 'a3') -eq '--' -and (Get-Value ("SELECT COUNT(*) FROM newsletter_conferme WHERE CodiceHash = " + (KsHash 'a4'))) -eq '0') 'D05 al massimo 3 richieste in 24 ore: la quarta = -4, nessuna riga'
    Check ([int](Req 2 'ks.optin.a@example.test' 'a5') -gt 0) 'D05 il limite e per azienda'
    Check ((Ann 2 'a3') -eq '0' -and (Ann 1 'a3') -eq '1' -and (Row 'a3') -eq '-A' -and (Ann 1 'a3') -eq '0' -and (Row 'a5') -eq '--') 'D06 annullamento della sola richiesta indicata, solo per la sua azienda'
    Check ((Ese 1 'a3') -eq '-1' -and (NState 1 'ks.optin.a@example.test') -eq 'nessuna') 'D07 richiesta annullata: non conferma'

    Write-Host '(3) conferme'
    $null = Req 1 'ks.optin.b@example.test' 'b1'
    Check ((Ese 2 'b1') -eq '-1' -and (Row 'b1') -eq '--') 'D08 codice di un altra azienda: -1, il codice resta valido'
    Check ((Ese 1 'b1') -eq 'OK' -and (Row 'b1') -eq 'U-' -and (NState 1 'ks.optin.b@example.test') -eq '1/1/0/1' -and (Get-Value "SELECT DataConsenso IS NOT NULL FROM newsletter_iscritti WHERE AziendeId = 1 AND Email = 'ks.optin.b@example.test'") -eq '1') 'D09 conferma: iscritto con consenso e data, codice usato'
    Check ((Ese 1 'b1') -eq '-2') 'D10 seconda conferma con lo stesso codice = -2 (gia confermata)'
    $null = Req 1 'ks.optin.c@example.test' 'c1'
    $null = Invoke-Sql ("UPDATE newsletter_conferme SET DataScadenza = NOW() - INTERVAL 1 MINUTE WHERE CodiceHash = " + (KsHash 'c1') + ";") -Write
    Check ((Ese 1 'c1') -eq '-3' -and (Row 'c1') -eq '--' -and (NState 1 'ks.optin.c@example.test') -eq 'nessuna') 'D11 codice scaduto = -3, nessun consenso'
    Check ((Get-Value ("SELECT TIMESTAMPDIFF(HOUR, DataRichiesta, DataScadenza) FROM newsletter_conferme WHERE CodiceHash = " + (KsHash 'b1'))) -eq '168') 'D12 durata 7 giorni decisa dal database'
    # disiscritto DOPO la richiesta: rifiuto; disiscritto PRIMA: il titolare della casella reiscrive confermando
    $null = Req 1 'ks.optin.d@example.test' 'd1'
    $null = Invoke-Sql "DO SLEEP(1.2); CALL NewsletterImposta(1, 'ks.optin.d@example.test', 0, 'gestionale', 0, @r);" -Write
    Check ((Ese 1 'd1') -eq '-5' -and (NState 1 'ks.optin.d@example.test') -eq '0/0/1/0') 'D13 disiscritto dopo la richiesta = -5, resta disiscritto'
    $null = Invoke-Sql "CALL NewsletterImposta(1, 'ks.optin.e@example.test', 0, 'gestionale', 0, @r); DO SLEEP(1.2);" -Write
    $null = Req 1 'ks.optin.e@example.test' 'e1'
    Check ((NState 1 'ks.optin.e@example.test') -eq '0/0/1/0' -and (Ese 1 'e1') -eq 'OK' -and (NState 1 'ks.optin.e@example.test') -eq '1/1/0/1') 'D14 disiscritto prima: resta disiscritto fino alla conferma, poi reiscritto con consenso'
    # consenso storico non toccato da una richiesta
    $null = Invoke-Sql "CALL NewsletterImposta(1, 'ks.optin.f@example.test', 1, 'gestionale', 1, @r);" -Write
    $null = Req 1 'ks.optin.f@example.test' 'f1'
    Check ((NState 1 'ks.optin.f@example.test') -eq '1/1/0/1') 'D15 una richiesta non cambia uno stato gia esistente'
    # pulizia delle richieste mai confermate, 30 giorni dopo la scadenza; le confermate restano (prova del consenso)
    $null = Invoke-Sql ("INSERT INTO newsletter_conferme (AziendeId, Email, CodiceHash, Origine, DataRichiesta, DataScadenza) VALUES (1, 'ks.optin.old@example.test', " + (KsHash 'old1') + ", 'registrazione_web', NOW() - INTERVAL 40 DAY, NOW() - INTERVAL 33 DAY), (1, 'ks.optin.old2@example.test', " + (KsHash 'old2') + ", 'registrazione_web', NOW() - INTERVAL 40 DAY, NOW() - INTERVAL 33 DAY);" +
        " UPDATE newsletter_conferme SET DataUso = NOW() - INTERVAL 39 DAY WHERE CodiceHash = " + (KsHash 'old2') + ";") -Write
    $null = Req 1 'ks.optin.g@example.test' 'g1'
    Check ((Get-Value ("SELECT COUNT(*) FROM newsletter_conferme WHERE CodiceHash = " + (KsHash 'old1'))) -eq '0' -and (Row 'old2') -eq 'U-') 'D16 richiesta mai confermata cancellata 30 giorni dopo la scadenza, confermata conservata'

    Write-Host '(4) guasto dentro la transazione della conferma'
    $null = Req 1 'ks.optin.guasto@example.test' 'h1'
    $mm = [regex]::Match($base['forward'], '(?s)CREATE PROCEDURE `NewsletterRicalcola`(.*?END)\$\$')
    $inj = "DELIMITER `$`$`nDROP PROCEDURE IF EXISTS KsTestRicalcolaOrig`$`$`nCREATE PROCEDURE KsTestRicalcolaOrig" + $mm.Groups[1].Value + "`$`$`nDROP PROCEDURE IF EXISTS NewsletterRicalcola`$`$`n" +
           "CREATE PROCEDURE NewsletterRicalcola(IN parAziendeId int, IN parEmail varchar(254))`nBEGIN`n  IF parEmail LIKE 'ks.optin.guasto%' AND EXISTS (SELECT 1 FROM newsletter_iscritti WHERE AziendeId = parAziendeId AND Email = NewsletterEmail(parEmail) AND IscrittoDiretto = 1) THEN`n    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ks test guasto';`n  END IF;`n  CALL KsTestRicalcolaOrig(parAziendeId, parEmail);`nEND`$`$`nDELIMITER ;`n"
    $o = Invoke-Sql $inj -Write
    Check ($mm.Success -and -not (Failed $o)) 'D17 guasto iniettato nel ricalcolo (solo LAB)'
    $o = Invoke-Sql ("START TRANSACTION; CALL NewsletterConfermaEsegui(1, " + (KsHash 'h1') + ", @r); COMMIT;") -Write
    Check ((Failed $o) -and (Row 'h1') -eq '--' -and (NState 1 'ks.optin.guasto@example.test') -eq 'nessuna') 'D17 guasto a meta dentro la transazione: nessun consenso, codice ancora valido'
    $o = Invoke-Sql ($base['forward']) -Write
    $null = Invoke-Sql 'DROP PROCEDURE IF EXISTS KsTestRicalcolaOrig;' -Write
    Check ((-not (Failed $o)) -and (Ese 1 'h1') -eq 'OK') 'D17 routine rimessa: lo stesso codice conferma'

    $o = Invoke-Sql $opt['verify']
    Check ($o -match 'NEWSLETTER_OPTIN_VERIFY_OK') 'D18 verify OK dopo le sequenze'

    Write-Host '(5) interruzioni e rollback'
    $o = Invoke-Sql ($confirmBase + $base['rollback']) -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_DB_ROLLBACK_OPTIN_FIRST' -and (Objects) -eq '2/6') 'D19 rollback della tabella newsletter rifiutato finche esistono le conferme'
    $o = Invoke-Sql $opt['rollback'] -Write
    Check ($o -match 'KEEPSTORE_STOP_NEWSLETTER_OPTIN_ROLLBACK_NOT_CONFIRMED' -and (Objects) -eq '2/6') 'D20 rollback delle conferme senza conferma esplicita: rifiutato'
    $steps = @([regex]::Matches($opt['forward'], '(?m)^-- STEP (\d+)') | ForEach-Object { [int]$_.Groups[1].Value })
    foreach ($s in $steps) {
        $null = Invoke-Sql ($confirmOptin + $opt['rollback']) -Write
        $cut = [regex]::Matches($opt['forward'], '(?m)^-- STEP (\d+)') | Where-Object { [int]$_.Groups[1].Value -eq $s } | Select-Object -First 1
        $p = Invoke-Sql ($opt['forward'].Substring(0, $cut.Index)) -Write
        $o = Invoke-Sql $opt['forward'] -Write
        Check ((-not (Failed $p)) -and (-not (Failed $o)) -and (Invoke-Sql $opt['verify']) -match 'NEWSLETTER_OPTIN_VERIFY_OK') ('D21 ripresa dopo un interruzione prima del passo ' + $s)
    }
    $o = Invoke-Sql ($confirmOptin + $opt['rollback']) -Write
    Check ((-not (Failed $o)) -and $o -match 'NEWSLETTER_OPTIN_ROLLBACK_OK' -and (Objects) -eq '1/3') 'D22 rollback confermato: tabella e routine delle conferme tolte, newsletter intatta'

    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(6) mutanti'
        $mutants = @(
            @('scadenza-ignorata', 'ELSEIF vScadenza <= NOW() THEN', 'ELSEIF FALSE THEN'),
            @('azienda-ignorata', 'WHERE CodiceHash = h AND AziendeId = parAziendeId FOR UPDATE', 'WHERE CodiceHash = h FOR UPDATE'),
            @('limite-tolto', '>= 3 THEN', '>= 300 THEN'),
            @('revoca-per-indirizzo', 'WHERE AziendeId = parAziendeId AND CodiceHash = h AND DataUso IS NULL AND DataAnnullo IS NULL', 'WHERE AziendeId = parAziendeId AND DataUso IS NULL AND DataAnnullo IS NULL'),
            @('codice-non-consumato', 'SET DataUso = NOW() WHERE Id = vId', 'SET DataUso = NULL WHERE Id = vId'),
            @('disiscritto-dopo-ignorato', 'SET parRetVal = -5;', 'SET parRetVal = parRetVal;')
        )
        $killed = 0
        foreach ($m in $mutants) {
            $i = $opt['forward'].IndexOf($m[1], [StringComparison]::Ordinal)
            if ($i -lt 0) { Write-Host ('  FAIL mutante non applicabile ' + $m[0]); $failures.Add('mutante ' + $m[0]); continue }
            $mut = $opt['forward'].Substring(0, $i) + $m[2] + $opt['forward'].Substring($i + $m[1].Length)
            Remove-Synthetic
            $null = Invoke-Sql ($confirmOptin + $opt['rollback']) -Write
            $fo = Invoke-Sql $mut -Write
            if (Failed $fo) { Write-Host ('  FAIL mutante ' + $m[0] + ': forward rotto, non giudicabile'); $failures.Add('mutante ' + $m[0]); continue }
            $dead = $false
            switch ($m[0]) {
                'scadenza-ignorata' { $null = Req 1 'ks.optin.m@example.test' 'm1'; $null = Invoke-Sql ("UPDATE newsletter_conferme SET DataScadenza = NOW() - INTERVAL 1 MINUTE WHERE CodiceHash = " + (KsHash 'm1')) -Write; $dead = ((Ese 1 'm1') -ne '-3') }
                'azienda-ignorata' { $null = Req 1 'ks.optin.m@example.test' 'm1'; $dead = ((Ese 2 'm1') -ne '-1') }
                'limite-tolto' { foreach ($k in 1..3) { $null = Req 1 'ks.optin.m@example.test' ('m' + $k) }; $dead = ((Req 1 'ks.optin.m@example.test' 'm4') -ne '-4') }
                'revoca-per-indirizzo' { $null = Req 1 'ks.optin.m@example.test' 'm1'; $null = Req 1 'ks.optin.n@example.test' 'n1'; $null = Ann 1 'm1'; $dead = ((Row 'n1') -ne '--') }
                'codice-non-consumato' { $null = Req 1 'ks.optin.m@example.test' 'm1'; $first = Ese 1 'm1'; $dead = ($first -ne 'OK' -or (Ese 1 'm1') -ne '-2') }
                'disiscritto-dopo-ignorato' { $null = Req 1 'ks.optin.m@example.test' 'm1'; $null = Invoke-Sql "DO SLEEP(1.2); CALL NewsletterImposta(1, 'ks.optin.m@example.test', 0, 'gestionale', 0, @r);" -Write; $dead = ((Ese 1 'm1') -ne '-5') }
            }
            if ($dead) { $killed++; Write-Host ('  ok   mutante ' + $m[0] + ' ucciso') } else { Write-Host ('  FAIL mutante ' + $m[0] + ' sopravvissuto'); $failures.Add('mutante ' + $m[0]) }
        }
        Remove-Synthetic
        $null = Invoke-Sql ($confirmOptin + $opt['rollback']) -Write
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $mutants.Count)
    }
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $failures.Add('eccezione')
} finally {
    try {
        Remove-Synthetic
        $null = Invoke-Sql 'DROP PROCEDURE IF EXISTS KsTestRicalcolaOrig;' -Write
        if ($null -ne $opt) { $null = Invoke-Sql ($confirmOptin + $opt['rollback']) -Write }
        if ($appliedBase) { $null = Invoke-Sql ($confirmBase + $base['rollback']) -Write }
        $o9 = Objects
        if ($o9 -ne '0/0') { $failures.Add('D99'); Write-Host ('  FAIL D99 LAB non riportato allo stato di partenza (' + $o9 + ')') } else { Write-Host '  ok   D99 LAB riportato allo stato di partenza' }
    } catch { $failures.Add('D99') }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failures.Count -gt 0) { Write-Host ('NEWSLETTER_OPTIN_DB FAIL: ' + $failures.Count); exit 1 }
Write-Host 'NEWSLETTER_OPTIN_DB PASS'
