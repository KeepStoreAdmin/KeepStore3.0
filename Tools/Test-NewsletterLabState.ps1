[CmdletBinding()]
param([switch]$SkipMutants, [string]$Engine = 'C:\Temp\KeepStoreRegOrderLab-20261025\mysql\engine')

# NEWSLETTER-LAB-TESTS-1A. Prova di Tools/KeepStoreLabNewsletterState.ps1 (stato, istantanea, ripristino, impronta) nei due casi: LAB con gli oggetti
# newsletter e LAB senza. NON usa il LAB condiviso: avvia un MySQL privato e temporaneo (programmi del LAB, cartella dati nuova sotto TEMP, porta libera
# su 127.0.0.1), con una tabella utenti minima, gli script veri dai documenti e righe sintetiche; alla fine lo spegne e cancella la cartella.
# L'identita del LAB (UUID e nome dello schema) e ricopiata solo li dentro, perche l'aiuto rifiuta di scrivere altrove. Solo ASCII. Circa un minuto.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if (-not (Test-Path -LiteralPath (Join-Path $Engine 'bin\mysqld.exe'))) { Write-Host 'NEWSLETTER_LAB_STATE NON ESEGUITO: programmi MySQL del LAB assenti'; exit 2 }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')   # Check, Get-Scalar, $tmp, $e2e; Invoke-Sql e sostituita qui sotto
$helperText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'KeepStoreLabNewsletterState.ps1'))
. ([ScriptBlock]::Create($helperText))
$schema = 'keepstore_regorder_lab_20261025'
$data = Join-Path $tmp 'data'
$listener = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $listener.Start(); $port = $listener.LocalEndpoint.Port; $listener.Stop()
$script:db = $schema
function Invoke-Sql([string]$sql, [switch]$Write) {
    $i = New-Object Diagnostics.ProcessStartInfo
    $i.FileName = Join-Path $Engine 'bin\mysql.exe'
    $i.Arguments = '--no-defaults --host=127.0.0.1 --port=' + $port + ' --user=root --batch --raw --default-character-set=utf8mb4 --connect-timeout=3 ' + $script:db
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardInput = $true; $i.RedirectStandardOutput = $true; $i.RedirectStandardError = $true
    $p = [Diagnostics.Process]::Start($i)
    $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
    $p.StandardInput.Write($(if ($Write) { '' } else { "SET SESSION TRANSACTION READ ONLY;`n" }) + $sql); $p.StandardInput.Close(); $p.WaitForExit()
    $r = @('client exit=' + $p.ExitCode) + @($o.Result -split "`r?`n")
    if ($e.Result.Trim()) { $r += ('stderr: ' + $e.Result.Trim()) }
    return $r
}
function Get-Script([string]$file, [string]$name) {
    $m = [regex]::Match([IO.File]::ReadAllText((Join-Path $root $file), $utf8), '(?s)## ' + [regex]::Escape($name) + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if (-not $m.Success) { throw ('script non trovato: ' + $name) }
    return ($m.Groups[1].Value -replace '\r\n', "`n")
}
$fwd = Get-Script 'docs\NEWSLETTER_DB_SCRIPTS.md' '20261129_NEWSLETTER_TABLE_1A_forward'
$optFwd = Get-Script 'docs\NEWSLETTER_OPTIN_DB_SCRIPTS.md' '20261130_NEWSLETTER_OPTIN_1A_forward'
$rollback = @(("SET @KeepStoreConfirmDropNewsletterOptin = 1;`n" + (Get-Script 'docs\NEWSLETTER_OPTIN_DB_SCRIPTS.md' '20261130_NEWSLETTER_OPTIN_1A_rollback')),
              ("SET @KeepStoreConfirmDropNewsletter = 1;`n" + (Get-Script 'docs\NEWSLETTER_DB_SCRIPTS.md' '20261129_NEWSLETTER_TABLE_1A_rollback')))
$mail = 'ks.nlweb.%@example.test'
function Hash([string]$c) { return ($c * 64) }
# Quello che fa un test sul sito: iscrizione, disiscrizione esplicita e una richiesta di conferma (che pulisce le richieste vere scadute da 30 giorni).
function Invoke-Scenario {
    Invoke-NlWrite ("CALL NewsletterImposta(1, 'ks.nlweb.a@example.test', 1, 'gestionale', 1, @r); CALL NewsletterImposta(1, 'ks.nlweb.b@example.test', 0, 'gestionale', 0, @r);" +
        " CALL NewsletterConfermaRichiedi(1, 'ks.nlweb.c@example.test', '" + (Hash 'c') + "', 'registrazione_web', @r); INSERT INTO utenti (AziendeId, Email, NewsLetter) VALUES (1, 'ks.nlweb.d@example.test', 1); DELETE FROM utenti WHERE Email = 'ks.nlweb.d@example.test';")
}
$expired = "SELECT COUNT(*) AS ksval FROM newsletter_conferme WHERE Email = 'vecchia@negozio.test';"
$proc = $null
try {
    $null = New-Item -ItemType Directory -Path $data
    $init = Start-Process -FilePath (Join-Path $Engine 'bin\mysqld.exe') -ArgumentList ('--no-defaults --initialize-insecure "--basedir=' + $Engine + '" "--datadir=' + $data + '" "--log-error=' + (Join-Path $tmp 'init.log') + '"') -PassThru -WindowStyle Hidden -Wait
    if ($init.ExitCode -ne 0) { throw ('creazione dei dati fallita, uscita ' + $init.ExitCode) }
    [IO.File]::WriteAllText((Join-Path $data 'auto.cnf'), "[auto]`nserver-uuid=1167ebae-d0c0-11f1-b348-9c7bef540c10`n", $utf8)
    $a = '--no-defaults "--basedir=' + $Engine + '" "--datadir=' + $data + '" --port=' + $port + ' --bind-address=127.0.0.1 --mysqlx=OFF --skip-log-bin --innodb-buffer-pool-size=64M --performance-schema=OFF "--log-error=' + (Join-Path $tmp 'err.log') + '"'
    $proc = Start-Process -FilePath (Join-Path $Engine 'bin\mysqld.exe') -ArgumentList $a -PassThru -WindowStyle Hidden
    $script:db = ''
    $ready = $false; for ($k = 0; $k -lt 60 -and -not $ready; $k++) { if ($proc.HasExited) { throw 'MySQL privato non partito' }; $ready = ((Get-Scalar 'SELECT 1 AS ksval;') -eq '1'); if (-not $ready) { Start-Sleep -Milliseconds 500 } }
    if (-not $ready) { throw 'MySQL privato non pronto' }
    Invoke-NlWrite ("CREATE DATABASE $schema; CREATE DATABASE altro;")

    $script:db = 'altro'; $refused = $false
    try { $null = Enter-NewsletterLab $mail } catch { $refused = ($_.Exception.Message -match 'non e il LAB') }
    Check $refused 'N01 database diverso dal LAB: rifiutato prima di scrivere'
    $script:db = $schema; $refused = $false
    try { $null = Enter-NewsletterLab '%' } catch { $refused = ($_.Exception.Message -match 'sintetici') }
    Check $refused 'N02 modello di indirizzi non sintetico: rifiutato'
    Invoke-NlWrite ("CREATE TABLE utenti (Id int NOT NULL AUTO_INCREMENT PRIMARY KEY, AziendeId int, Email varchar(150) COLLATE utf8mb4_unicode_ci, NewsLetter int, UtentiTipoId int, RagioneSociale varchar(50), Listino int) ENGINE=InnoDB;" +
        " CREATE TABLE sysparametristored (id int NOT NULL AUTO_INCREMENT PRIMARY KEY, NomeStore varchar(100), NomeParametro varchar(100), Tipo varchar(50), Lunghezza decimal(15,3), Direzione varchar(10)) ENGINE=InnoDB;" +
        " INSERT INTO utenti (AziendeId, Email, NewsLetter) VALUES (1, 'uno@negozio.test', 1), (1, 'due@negozio.test', 0);")

    Invoke-NlWrite 'CREATE INDEX ix_utenti_azienda_email ON utenti (AziendeId, Email);'
    $rest = Enter-NewsletterLab $mail
    Check ($rest.Mode -eq '' -and $rest.Before -eq '') ('N15 indice rimasto senza tabelle: fermo, il rollback lo toglierebbe (' + $rest.Objects + ')')
    Invoke-NlWrite 'DROP INDEX ix_utenti_azienda_email ON utenti;'

    # LAB senza oggetti: applicati dal test, tolti alla fine
    $st = Enter-NewsletterLab $mail
    Check ($st.Mode -eq 'assenti' -and $st.Objects -eq '0/0/0') ('N03 LAB senza oggetti riconosciuto (' + $st.Objects + ')')
    $st.Applied = $true
    Invoke-NlWrite $fwd
    $half = Enter-NewsletterLab $mail
    Check ($half.Mode -eq '' -and $half.Before -eq '') ('N04 oggetti a meta: fermo, nessuna impronta (' + $half.Objects + ')')
    Invoke-NlWrite $optFwd
    Check ((Get-NlObjects) -eq '2/6/5') 'N05 script applicati dal documento'
    Invoke-Scenario
    $diff = Exit-NewsletterLab $st $rollback
    Check ($diff -eq '' -and (Get-NlObjects) -eq '0/0/0') ('N06 LAB senza oggetti: tolti alla fine, tutto come prima (' + $diff + ')')

    # LAB con gli oggetti: dati veri (anche una richiesta scaduta da mesi che la routine cancella), oggetti mai toccati
    Invoke-NlWrite $fwd; Invoke-NlWrite $optFwd
    Invoke-NlWrite ("CALL NewsletterImposta(1, 'uno@negozio.test', 1, 'gestionale', 1, @r); INSERT INTO newsletter_conferme (AziendeId, Email, CodiceHash, DataRichiesta, DataScadenza) VALUES (1, 'vecchia@negozio.test', '" + (Hash 'a') + "', NOW() - INTERVAL 90 DAY, NOW() - INTERVAL 83 DAY), (1, 'aperta@negozio.test', '" + (Hash 'b') + "', NOW(), NOW() + INTERVAL 7 DAY);")
    $st = Enter-NewsletterLab $mail
    Check ($st.Mode -eq 'presenti' -and (Test-NlTable 'ks_nltest_conferme')) 'N07 LAB con gli oggetti riconosciuto, richiesta scaduta messa da parte'
    Invoke-Scenario
    Check ((Get-Scalar $expired) -eq '0' -and (Compare-NlPrint $st.Before (Get-NlPrint)) -eq 'contatori, dati') 'N08 durante il test: richiesta vera cancellata dalla routine, l''impronta lo vede'
    $diff = Exit-NewsletterLab $st $rollback
    Check ($diff -eq '' -and (Get-Scalar $expired) -eq '1' -and -not (Test-NlTable 'ks_nltest_conferme')) ('N09 dopo il test: oggetti, dati e contatori identici, richiesta rimessa (' + $diff + ')')
    # giro interrotto: niente uscita; quello dopo rimette la richiesta e toglie le righe sintetiche
    $null = Enter-NewsletterLab $mail; Invoke-Scenario
    $st2 = Enter-NewsletterLab $mail
    Check ((Get-Scalar $expired) -eq '1' -and (Compare-NlPrint $st.Before $st2.Before) -match '^(contatori)?$') 'N10 giro interrotto: il successivo recupera righe vere e toglie le sintetiche'
    $diff = Exit-NewsletterLab $st2 $rollback
    Check ($diff -eq '') ('N11 e lascia il LAB identico (' + $diff + ')')
    # copia di sicurezza rimasta e poi LAB ricaricato da un dump nuovo: le righe vecchie non si rimettono nella tabella nuova
    $null = Enter-NewsletterLab $mail; Start-Sleep -Milliseconds 1100
    Invoke-NlWrite 'ALTER TABLE newsletter_conferme FORCE;'
    $refused = $false; try { $null = Enter-NewsletterLab $mail } catch { $refused = ($_.Exception.Message -match 'ricaricato') }
    Check ($refused -and (Test-NlTable 'ks_nltest_conferme')) 'N16 copia di un LAB precedente: fermo, niente rimesso e copia conservata'
    Invoke-NlWrite 'DROP TABLE IF EXISTS ks_nltest_conferme;'
    # oggetto ricreato uguale: l'impronta lo dice
    $p0 = Get-NlPrint; Start-Sleep -Milliseconds 1100
    Invoke-NlWrite $optFwd
    Check ((Compare-NlPrint $p0 (Get-NlPrint)) -eq 'routine') 'N12 routine cancellata e ricreata uguale: l''impronta la segnala'

    if (-not $SkipMutants -and $e2e.Count -eq 0) {
        $mutants = @(
            @{ Id = 'M1_SENZA_COPIA'; Old = 'INTERVAL 29 DAY'; New = 'INTERVAL 2900 DAY' },
            @{ Id = 'M2_SINTETICHE_LASCIATE'; Old = "        Remove-NlSynthetic `$State.MailLike`r`n"; New = '' },
            @{ Id = 'M3_CONTATORI'; Old = '        Invoke-NlWrite $sql'; New = '' },
            @{ Id = 'M4_ROLLBACK_SEMPRE'; Old = 'if ($State.Applied) {'; New = 'if ($true) {' }
        )
        $base = $helperText.Replace("`r`n", "`n").Replace("`n", "`r`n"); $survived = @()
        foreach ($mu in $mutants) {
            if ($base.IndexOf($mu.Old, [StringComparison]::Ordinal) -lt 0) { $survived += ($mu.Id + ' (non trovata)'); continue }
            . ([ScriptBlock]::Create($base.Replace($mu.Old, $mu.New)))
            $sm = Enter-NewsletterLab $mail; Invoke-Scenario
            $dm = Exit-NewsletterLab $sm $rollback
            if ($dm -eq '') { $survived += $mu.Id } else { Write-Host ('  ok   ' + $mu.Id + ' vista (' + $dm + ')') }
            . ([ScriptBlock]::Create($helperText))
            if ((Get-NlObjects) -eq '0/0/0') { Invoke-NlWrite $fwd; Invoke-NlWrite $optFwd }
            Remove-NlSynthetic $mail
            if ((Get-Scalar $expired) -eq '0') { Invoke-NlWrite ("INSERT INTO newsletter_conferme (AziendeId, Email, CodiceHash, DataRichiesta, DataScadenza) VALUES (1, 'vecchia@negozio.test', '" + (Hash 'a') + "', NOW() - INTERVAL 90 DAY, NOW() - INTERVAL 83 DAY);") }
        }
        Check ($survived.Count -eq 0) ('N13 mutazioni viste ' + ($mutants.Count - $survived.Count) + ' su ' + $mutants.Count + ' (' + ($survived -join ', ') + ')')
    }
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    # mysqld su Windows lavora in un processo figlio: lo spegne il comando SHUTDOWN, non la chiusura del padre
    if ($null -ne $proc) {
        $script:db = ''
        try { $null = Invoke-Sql 'SHUTDOWN;' -Write } catch { }
        if (-not $proc.WaitForExit(20000)) { Write-Host '  FAIL MySQL privato non spento'; $e2e.Add('spegnimento') }
    }
    Close-LabSite
    if (Test-Path -LiteralPath $data) { Start-Sleep -Seconds 1; Close-LabSite }
    if (Test-Path -LiteralPath $data) { Write-Host '  FAIL cartella temporanea rimasta'; $e2e.Add('cartella') }
}
if ($e2e.Count -gt 0) { Write-Host ('NEWSLETTER_LAB_STATE FAIL: ' + $e2e.Count); exit 1 }
Write-Host 'NEWSLETTER_LAB_STATE PASS'
