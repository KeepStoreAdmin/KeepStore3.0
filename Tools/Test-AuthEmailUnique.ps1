[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# AUTH-EMAIL-UNIQUE-1A. Un indirizzo e-mail per account nella stessa azienda: controllo unico (App_Code/KeepStoreEmailUniqueness.vb) con
# login.email oppure, se vuoto, utenti.Email; blocco MySQL per azienda su una connessione senza pool. In "Dati account": blocco prima del
# tentativo, "indirizzo gia usato" solo dopo la password giusta, nessuna scrittura dell'e-mail se non cambia. La registrazione e provata da
# Tools/Test-NewsletterRegistration.ps1 (R17-R18). (A) sorgenti, (B) mutazioni, (C) sito LAB (https, 127.0.0.1:18843, database LAB). Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), $utf8) }
$files = @{ uniq = Read-Repo 'App_Code\KeepStoreEmailUniqueness.vb'; reg = Read-Repo 'registrazione.aspx.vb'; edit = Read-Repo 'my-account-edit.aspx.vb' }

function Test-Source([hashtable]$f, [switch]$Quiet) {
    $fail = New-Object Collections.Generic.List[string]
    $u = [string]$f.uniq; $r = [string]$f.reg; $e = [string]$f.edit
    if ($u -notmatch "u\.AziendeId = @KsEmailCompany AND l\.id <> @KsEmailExclude" -or $u -notmatch "TRIM\(COALESCE\(NULLIF\(TRIM\(l\.email\), ''\), u\.Email\)\) = @KsEmailValue") { $fail.Add('S1 controllo senza azienda, senza esclusione o senza utenti.Email') }
    if ($u -notmatch "CONCAT\('ks-email-', @KsEmailCompany, '-', MD5\(DATABASE\(\)\)\)" -or $u -notmatch 'Convert\.ToInt64\(r\) = 1') { $fail.Add('S2 nome del blocco o esito diverso da 1') }
    if ($u -notmatch 'b\.Pooling = False') { $fail.Add('S3 connessione con pool') }
    if ($r -notmatch 'KeepStoreEmailUniqueness\.WithoutPooling\(ConfigurationManager') { $fail.Add('S4 registrazione con pool') }
    if ($r -notmatch '(?s)If KeepStoreEmailUniqueness\.AcquireCompanyLock\(conn, registrationLockCompanyId\) Then\s+registrationLockHeld = True\s+Registrazione\(\)') { $fail.Add('S4 registrazione senza blocco') }
    if ($r -notmatch '(?s)Dim added As Boolean = AggiungiUtente\(codice\)\s+(''[^\r\n]*\s+)?ReleaseRegistrationLock\(\)' -or $r -notmatch '(?s)Finally\s+ReleaseRegistrationLock\(\)') { $fail.Add('S5 blocco non rilasciato dopo l account o nel Finally') }
    if ($r -notmatch 'KeepStoreEmailUniqueness\.IsTaken\(conn, Nothing, aziendaId, RegistrationEmail\(\), 0\)') { $fail.Add('S6 registrazione senza il controllo unico') }
    if ($e -notmatch 'settings\.Pooling = False') { $fail.Add('S7 Dati account con pool') }
    $iLock = $e.IndexOf('KeepStoreEmailUniqueness.AcquireCompanyLock(conn, scope.CompanyId)', [StringComparison]::Ordinal)
    $iRes = $e.IndexOf('KeepStoreAuthAttemptLimitWeb.Reserve(', [StringComparison]::Ordinal)
    $iUpd = $e.IndexOf('Dim affectedUsers As Integer = cmd.ExecuteNonQuery()', [StringComparison]::Ordinal)
    $iTaken = $e.IndexOf('KeepStoreEmailUniqueness.IsTaken(conn, tr, scope.CompanyId, updated.Email, loginId)', [StringComparison]::Ordinal)
    $iLogin = $e.IndexOf('Dim sqlLogin As String', [StringComparison]::Ordinal)
    if (-not ($iLock -gt 0 -and $iLock -lt $iRes -and $iRes -lt $iUpd -and $iUpd -lt $iTaken -and $iTaken -lt $iLogin)) { $fail.Add('S8 ordine: blocco, tentativo, password, indirizzo libero, accesso') }
    if ($e -notmatch 'u\.Email = IF\(@EmailChanged = 1, @Email, u\.Email\)' -or $e -notmatch 'l\.Email = IF\(@EmailChanged = 1, @Email, l\.Email\)') { $fail.Add('S9 e-mail scritta anche se non cambia') }
    if (-not $Quiet) { foreach ($x in $fail) { Write-Host ('  FAIL ' + $x) } }
    return ($fail.Count -eq 0)
}
$sourceOk = Test-Source $files
Write-Host $(if ($sourceOk) { '  ok   sorgente' } else { 'AUTH_EMAIL_UNIQUE sorgente: FAIL' })
if (-not $SkipMutants -and $sourceOk) {
    $mutants = @(
        @{ Id = 'M1_NO_COALESCE'; File = 'uniq'; Old = "COALESCE(NULLIF(TRIM(l.email), ''), u.Email)"; New = 'l.email' },
        @{ Id = 'M2_NO_COMPANY'; File = 'uniq'; Old = 'u.AziendeId = @KsEmailCompany AND '; New = '' },
        @{ Id = 'M3_NO_LOCK'; File = 'reg'; Old = 'If KeepStoreEmailUniqueness.AcquireCompanyLock(conn, registrationLockCompanyId) Then'; New = 'If True Then' },
        @{ Id = 'M4_POOLED'; File = 'uniq'; Old = 'b.Pooling = False'; New = 'b.Pooling = True' },
        @{ Id = 'M5_TAKEN_BEFORE_PASSWORD'; File = 'edit'; Old = '                    Dim limitReserved As Boolean = False'; New = '                    If emailChanged AndAlso KeepStoreEmailUniqueness.IsTaken(conn, tr, scope.CompanyId, updated.Email, loginId) Then Return' + "`r`n" + '                    Dim limitReserved As Boolean = False' }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        $t = [string]$files[$mu.File]; $i = $t.IndexOf($mu.Old, [StringComparison]::Ordinal)
        if ($i -lt 0) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        $c = $files.Clone(); $c[$mu.File] = $t.Substring(0, $i) + $mu.New + $t.Substring($i + $mu.Old.Length)
        if (Test-Source $c -Quiet) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('AUTH_EMAIL_UNIQUE FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
}
if ($SkipLab) { if (-not $sourceOk) { exit 1 }; Write-Host 'AUTH_EMAIL_UNIQUE PASS (senza sito LAB)'; exit 0 }

# ---------------------------------------------------------------- (C) sito LAB: "Dati account"
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$siteFiles = @('my-account-edit.aspx.vb', 'App_Code\KeepStoreEmailUniqueness.vb')
# LAB-WRITERS-REST-1A: lucchetto comune prima di ogni accesso al LAB (questo test cambia l'account di prova o le tabelle di accesso).
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
$taken = 'Questo indirizzo email e gia usato da un altro account.'
$g = [Guid]::NewGuid().ToString('N').Substring(0, 6)
$mA = 'ks.uniq.a' + $g + '@example.test'; $mB = 'ks.uniq.b' + $g + '@example.test'; $mC = 'ks.uniq.c' + $g + '@example.test'
$loginId = ''
function Remove-Synthetic {
    $null = Invoke-Sql "CREATE TEMPORARY TABLE ks_uniq_ids AS SELECT id FROM utenti WHERE RagioneSociale = 'KSUNIQTEST'; DELETE FROM login WHERE UtentiId IN (SELECT id FROM ks_uniq_ids); DELETE FROM utenti WHERE id IN (SELECT id FROM ks_uniq_ids); DROP TEMPORARY TABLE ks_uniq_ids;" -Write
}
function Add-Account([int]$az, [string]$tag, [string]$uMail, [string]$lMail) {
    $l = if ($lMail -eq '') { 'NULL' } else { "'" + $lMail + "'" }
    $null = Invoke-Sql ("INSERT INTO utenti (AziendeId, RagioneSociale, CognomeNome, Email, NewsLetter, UtentiTipoId, Listino) VALUES ($az, 'KSUNIQTEST', '$tag', '$uMail', 0, 1, 1); " +
        "INSERT INTO login (UtentiId, UserName, email, Abilitato) VALUES (LAST_INSERT_ID(), 'ksuniq$tag$g', $l, 1);") -Write
}
function Mine { return (Get-Scalar ("SELECT CONCAT(COALESCE(l.Email, '<NULL>'), '|', COALESCE(u.Email, '<NULL>')) AS ksval FROM login l INNER JOIN utenti u ON u.id = l.UtentiId WHERE l.id = $loginId;")) }
try {
    if (-not (Test-Path -LiteralPath $secretFile)) { Write-Host 'AUTH_EMAIL_UNIQUE FAIL credenziale di prova assente'; exit 1 }
    $loginId = Get-Scalar ("SELECT DISTINCT id AS ksval FROM vlogin WHERE AziendeId=1 AND UPPER(UserName)='" + $testUser + "' AND Abilitato=1 AND UtentiAbilitato=1;")
    if ($loginId -notmatch '^\d+$') { Write-Host 'AUTH_EMAIL_UNIQUE FAIL utente di prova assente sul LAB'; exit 1 }
    $null = Invoke-Sql ("DROP TABLE IF EXISTS ks_test_uniq_backup; CREATE TABLE ks_test_uniq_backup AS SELECT l.id, l.Email AS em, u.Email AS uem, u.Telefono AS tel FROM login l INNER JOIN utenti u ON u.id=l.UtentiId WHERE l.id=$loginId;") -Write
    $before = Mine
    foreach ($f in $siteFiles) { [IO.File]::WriteAllText((Join-Path $SitePath $f), (Read-Repo $f), $utf8) }
    Remove-Synthetic
    Add-Account 1 'a' 'ks.uniq.altro@example.test' $mA
    Add-Account 1 'b' $mB ''
    Add-Account 2 'c' $mC $mC
    $secret = Get-Secret
    $jar = Join-Path $tmp 'u.txt'
    Check ((Invoke-Login $jar $false).Status -eq 302) 'U0 accesso di prova'
    $r = Send-AccountEdit $jar @{ 'txtEmail' = $mA; 'txtCurrentPassword' = ('X' + $g) }
    Check ($r.Body.Contains('La password attuale non e corretta') -and -not $r.Body.Contains($taken) -and (Mine) -eq $before) 'U1 indirizzo altrui con password errata: solo "password errata", nessuna informazione sull indirizzo'
    $r = Send-AccountEdit $jar @{ 'txtEmail' = (' ' + $mA.ToUpperInvariant()); 'txtCurrentPassword' = $secret }
    Check ($r.Body.Contains($taken) -and (Mine) -eq $before) 'U2 indirizzo di un altro account della stessa azienda (spazi e maiuscole): rifiutato, dati invariati'
    $r = Send-AccountEdit $jar @{ 'txtEmail' = $mB; 'txtCurrentPassword' = $secret }
    Check ($r.Body.Contains($taken) -and (Mine) -eq $before) 'U3 indirizzo presente solo nell anagrafica di un account (login.email vuota): rifiutato'
    $null = Invoke-Sql "UPDATE login SET email = NULL WHERE id = $loginId;" -Write
    $page = Invoke-Http '/my-account-edit.aspx' $jar
    $shown = [regex]::Match($page.Body, 'name="[^"]*\$txtEmail"[^>]*value="([^"]*)"').Groups[1].Value
    if ($shown -eq '') { $shown = [regex]::Match($page.Body, 'value="([^"]*)"[^>]*name="[^"]*\$txtEmail"').Groups[1].Value }
    $phone = '+39 0' + (Get-Random -Minimum 10000000 -Maximum 99999999)
    $r = Send-AccountEdit $jar @{ 'txtEmail' = $shown; 'txtTelefono' = $phone }
    Check ($r.Body -match 'Dati aggiornati correttamente' -and (Get-Scalar "SELECT COUNT(*) AS ksval FROM login WHERE id = $loginId AND email IS NULL;") -eq '1') 'U4 solo il telefono: l e-mail dell accesso non viene scritta'
    $r = Send-AccountEdit $jar @{ 'txtEmail' = (' ' + $mC.ToUpperInvariant() + ' '); 'txtCurrentPassword' = $secret }
    Check ($r.Body -match 'Dati aggiornati correttamente' -and (Mine) -ceq ($mC + '|' + $mC)) 'U5 indirizzo usato solo in un altra azienda: accettato, salvato pulito e minuscolo'
    Check ((Get-Scalar "SELECT IS_FREE_LOCK(CONCAT('ks-email-', 1, '-', MD5(DATABASE()))) AS ksval;") -eq '1') 'U6 nessun blocco rimasto dopo la richiesta'
    $secret = $null
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    if ($loginId -match '^\d+$') {
        try {
            Remove-Synthetic
            $null = Invoke-Sql 'UPDATE login l INNER JOIN ks_test_uniq_backup b ON b.id=l.id SET l.Email=b.em; UPDATE utenti u INNER JOIN login l ON l.UtentiId=u.id INNER JOIN ks_test_uniq_backup b ON b.id=l.id SET u.Email=b.uem, u.Telefono=b.tel;' -Write
            if ((Get-Scalar 'SELECT COUNT(*) AS ksval FROM login l INNER JOIN ks_test_uniq_backup b ON b.id=l.id INNER JOIN utenti u ON u.id=l.UtentiId WHERE l.Email<=>b.em AND u.Email<=>b.uem AND u.Telefono<=>b.tel;') -eq '1' -and (Get-Scalar "SELECT COUNT(*) AS ksval FROM utenti WHERE RagioneSociale = 'KSUNIQTEST';") -eq '0') {
                $null = Invoke-Sql 'DROP TABLE IF EXISTS ks_test_uniq_backup;' -Write; Write-Host '  ok   U99 dati di prova e file del sito LAB ripristinati'
            } else { Write-Host '  FAIL U99 dati di prova NON ripristinati (copia in ks_test_uniq_backup)'; $e2e.Add('U99') }
        } catch { $e2e.Add('U99 ripristino') }
    }
    Close-LabSite
}
if ($e2e.Count -gt 0 -or -not $sourceOk) { Write-Host ('AUTH_EMAIL_UNIQUE FAIL (' + $e2e.Count + ')'); exit 1 }
Write-Host 'AUTH_EMAIL_UNIQUE PASS'
