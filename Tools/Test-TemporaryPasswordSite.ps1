[CmdletBinding()]
param([string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [switch]$SkipMutants)

# SITE-TEMPORARY-PASSWORD-1A. Giro dal vero sul sito LAB: il cliente scrive la password provvisoria nella pagina di accesso, sceglie la sua ed entra.
# Serve la tabella login_attempt_limits sul LAB. Cliente sintetico cancellato e file del sito rimessi alla fine. Mai codici o password in output.
# Servizi e mutazioni: Tools/Test-TemporaryPassword.ps1. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$siteFiles = @('password.aspx', 'password.aspx.vb', 'login.aspx.vb', 'invito-accesso.ashx', 'resetpassword.aspx', 'resetpassword.aspx.vb', 'App_Code\KeepStoreAccessInvite.vb', 'App_Code\KeepStoreAccessInviteHandler.vb', 'App_Code\PasswordResetTokenService.vb', 'App_Code\KeepStoreTemporaryPassword.vb', 'App_Code\KeepStoreEmailTemplate.vb', 'App_Code\TenantEmailTransportContracts.vb', 'App_Code\KeepStoreAccountSecurityNotice.vb', 'App_Code\KeepStoreSignupNotice.vb', 'App_Code\TenantEmailDeliveryService.vb', 'App_Code\MailKitEmailTransport.vb', 'App_Code\KeepStoreAccessHistory.vb')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
$tag = [Guid]::NewGuid().ToString('N').Substring(0, 8)
function Post-Invite([string]$body, [string]$path = '/invito-accesso.ashx') {
    $f = Join-Path $tmp ('i' + [Guid]::NewGuid().ToString('N') + '.txt'); [IO.File]::WriteAllText($f, $body, $utf8)
    $hdr = Join-Path $tmp 'ih.txt'; $out = Join-Path $tmp 'ib.txt'
    [IO.File]::WriteAllText($out, '', $utf8)   # curl non crea il file se la risposta e vuota
    # come il gestionale: nessun cookie e nessuna origine
    $w = (& curl.exe --noproxy '*' -s --max-time 180 --resolve 'www.taikun.it:18843:127.0.0.1' -A 'KeepStore-Gestionale' -D $hdr -o $out -w '%{http_code}|%{remote_ip}' --data ('@' + $f) ($base + $path)) -join ''
    if ($w -notmatch '\|127\.0\.0\.1$') { throw ('NOT_LOOPBACK ' + $w) }
    return [pscustomobject]@{ Status = $w.Split('|')[0]; Body = [IO.File]::ReadAllText($out); Headers = [IO.File]::ReadAllText($hdr) }
}
$sqlTag = "'KSP" + $tag + "'"
$testUser = 'KSP' + $tag
$alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'
function New-Code { $b = New-Object byte[] 12; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); return (-join ($b | ForEach-Object { $alphabet[$_ % $alphabet.Length] })) }
function Send-NewWord([string]$path, [string]$jar, [string]$word) {
    $page = Invoke-Http $path $jar
    $f = New-FormFile $page.Body @{ (Get-FieldName $page.Body 'tbPasswordNuova') = $word; (Get-FieldName $page.Body 'tbPasswordConferma') = $word; (Get-FieldName $page.Body 'btnReset') = 'Salva la password' }
    try { return (Invoke-Http $path $jar $f $path) } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}
# Cambio password da cliente entrato (password.aspx).
function Send-Change([string]$jar, [string]$oldWord, [string]$word) {
    $page = Invoke-Http '/password.aspx' $jar
    $button = Get-FieldName $page.Body 'btnSalva'
    if ($button -eq '') { throw 'PASSWORD_PAGE_NOT_OPEN' }
    $f = New-FormFile $page.Body @{ (Get-FieldName $page.Body 'tbPasswordAttuale') = $oldWord; (Get-FieldName $page.Body 'tbPasswordNuova') = $word; (Get-FieldName $page.Body 'tbPasswordConferma') = $word; $button = 'Salva' }
    try { return (Invoke-Http '/password.aspx' $jar $f '/password.aspx') } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}
function Add-Code([string]$word, [string]$state) {
    $null = Invoke-Sql ("INSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, UsedAt, RevokedAt, CreatedBy) SELECT id, SHA2(CONCAT('provvisoria:', id, ':', '" + $word + "'), 256), DATE_SUB(NOW(), INTERVAL 4 DAY), " +
        $(if ($state -eq 'scaduta') { 'DATE_SUB(NOW(), INTERVAL 1 DAY)' } else { 'DATE_ADD(NOW(), INTERVAL 1 DAY)' }) + ", NULL, " + $(if ($state -eq 'annullata') { 'NOW()' } else { 'NULL' }) + ", 'gestionale_provvisoria' FROM login WHERE UserName = " + $sqlTag + ";") -Write
}
function Test-Word([string]$word) { return ((Get-Scalar ("SELECT COUNT(*) AS ksval FROM login WHERE UserName = " + $sqlTag + " AND BINARY " + $col + " = BINARY '" + $word + "';")) -eq '1') }
$refused = 'diversa da quella provvisoria'
function Test-Entered([string]$jar) { $r = Invoke-Http '/my-account-edit.aspx' $jar; return ($r.Status -eq 200 -and $r.Body -match 'btnSave') }
try {
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), [IO.File]::ReadAllBytes((Join-Path $root $f))) }
    $company = Get-Scalar "SELECT MIN(Id) AS ksval FROM aziende WHERE url1 LIKE '%www.taikun.it%' OR url2 LIKE '%www.taikun.it%' HAVING COUNT(*) = 1;"
    Check ($company -match '^\d+$') 'E00 azienda dell''host del sito LAB'
    $r = Post-Invite 'verifica=provvisoria'
    Check ($r.Status -eq '200' -and $r.Body -eq '{"esito":"provvisoria_pronta"}') ('E01 il sito dice al gestionale che la funzione e attiva (' + $r.Body + ')')
    $old = 'V' + [Guid]::NewGuid().ToString('N').Substring(0, 18)
    $new = 'N' + [Guid]::NewGuid().ToString('N').Substring(0, 18)
    $code = New-Code
    $null = Invoke-Sql ("INSERT INTO utenti (AziendeId, UtentiTipoId, RagioneSociale, CognomeNome, Email, Abilitato, Listino, CanOrder) VALUES (" + $company + ", 1, " + $sqlTag + ", 'Prova provvisoria', 'ks.provv." + $tag + "@example.invalid', 1, 1, 1);`n" +
        "INSERT INTO login (UtentiId, UserName, email, CognomeNome, Abilitato, " + $col + ") SELECT Id, " + $sqlTag + ", 'ks.provv." + $tag + "@example.invalid', 'Prova', 1, '" + $old + "' FROM utenti WHERE RagioneSociale = " + $sqlTag + ";`n" +
        "INSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, CreatedBy) SELECT id, SHA2(CONCAT('provvisoria:', id, ':', '" + $code + "'), 256), NOW(), DATE_ADD(NOW(), INTERVAL 72 HOUR), 'gestionale_provvisoria' FROM login WHERE UserName = " + $sqlTag + ";") -Write
    $jar = Join-Path $tmp 'p1.txt'
    $r = Invoke-Login $jar $false (New-Code)
    Check ($r.Location -notmatch 'resetpassword' -and -not (Test-Entered $jar)) 'E02 codice sbagliato: non entra e non apre la pagina della password'
    $typed = ($code.Substring(0, 4) + '-' + $code.Substring(4, 4) + ' ' + $code.Substring(8, 4)).ToLowerInvariant()
    $r = Invoke-Login $jar $false $typed
    Check ($r.Status -eq 302 -and $r.Location -match '(?i)/resetpassword\.aspx\?token=[A-Za-z0-9_%-]{40,}$') ('E03 provvisoria giusta, minuscola e con i trattini: porta alla nuova password (' + $r.Status + ')')
    $path = [regex]::Match($r.Location, '(?i)/resetpassword\.aspx\?token=\S+$').Value
    Check (-not (Test-Entered $jar)) 'E04 con la sola provvisoria non si e entrati'
    $page = Invoke-Http $path $jar
    Check ($page.Status -eq 200 -and $page.Body -match 'Scegli la tua password' -and $page.Body -match 'Salva la password') 'E05 pagina con i testi della provvisoria'
    $jar2 = Join-Path $tmp 'p2.txt'
    $r = Invoke-Login $jar2 $false $code
    Check ($r.Location -notmatch 'resetpassword' -and -not (Test-Entered $jar2)) 'E06 la stessa provvisoria non vale due volte'
    $null = Send-NewWord $path $jar $code
    Check ((Get-Scalar ("SELECT COUNT(*) AS ksval FROM login WHERE UserName = " + $sqlTag + " AND " + $col + " = '" + $old + "';")) -eq '1') 'E07 la provvisoria non puo diventare la password'
    $null = Send-NewWord $path $jar $new
    $again = Invoke-Http $path $jar
    Check ($again.Status -eq 200 -and (Get-FieldName $again.Body 'tbPasswordNuova') -eq '') 'E08 salvata la password, la pagina non si usa una seconda volta'
    $jar3 = Join-Path $tmp 'p3.txt'
    $null = Invoke-Login $jar3 $false $new
    Check (Test-Entered $jar3) 'E09 con la password scelta si entra'
    $jar4 = Join-Path $tmp 'p4.txt'
    $null = Invoke-Login $jar4 $false $old
    Check (-not (Test-Entered $jar4)) 'E10 la password di prima non vale piu'
    # SITE-TEMPORARY-PASSWORD-REUSE-1A: il cliente entrato non puo rimettere la provvisoria, in nessuno stato.
    $expired = New-Code; $revoked = New-Code; $live = New-Code
    Add-Code $expired 'scaduta'; Add-Code $revoked 'annullata'; Add-Code $live 'attiva'
    $liveSql = "SELECT COUNT(*) AS ksval FROM login_password_reset_tokens t INNER JOIN login l ON l.id = t.LoginId WHERE l.UserName = " + $sqlTag + " AND t.CreatedBy = 'gestionale_provvisoria' AND t.UsedAt IS NULL AND t.RevokedAt IS NULL AND t.ExpiresAt > NOW();"
    foreach ($c in @(@('E11 usata, minuscola e con i trattini', $typed), @('E12 scaduta', $expired), @('E13 annullata', $revoked), @('E14 ancora attiva', $live))) {
        $r = Send-Change $jar3 $new $c[1]
        Check ($r.Status -eq 200 -and $r.Body.Contains($refused) -and (Test-Word $new)) ($c[0] + ': rifiutata nel cambio password')
    }
    Check ((Get-Scalar $liveSql) -eq '1') 'E15 il rifiuto non annulla il codice ancora attivo'
    if (-not $SkipMutants) {
        $pagePath = Join-Path $SitePath 'password.aspx.vb'
        $good = [IO.File]::ReadAllBytes($pagePath); $text = [IO.File]::ReadAllText($pagePath, [Text.Encoding]::UTF8)
        $check = 'If KeepStoreTemporaryPassword.IsOwnCode(conn, tx, loginIdValue, newPwd) Then'
        $mutants = @(
            @('controllo tolto', $check, 'If False Then', $typed),
            @('messaggio generico', 'isTemporaryCode = True', 'isTemporaryCode = False', $typed),
            @('salva invece di annullare', ($check + "`r`n                tx.Rollback()"), ($check + "`r`n                tx.Commit()"), $typed))
        foreach ($mu in $mutants) {
            if (([regex]::Matches($text, [regex]::Escape($mu[1]))).Count -ne 1) { Check $false ('mutante non applicabile: ' + $mu[0]); continue }
            [IO.File]::WriteAllText($pagePath, $text.Replace($mu[1], $mu[2]), (New-Object Text.UTF8Encoding($true)))
            $r = Send-Change $jar3 $new $mu[3]
            $alive = $r.Status -eq 200 -and $r.Body.Contains($refused) -and (Test-Word $new)
            Check ($r.Status -eq 200 -and -not $alive) ('mutante ucciso: ' + $mu[0])
            $null = Invoke-Sql ("UPDATE login SET " + $col + " = '" + $new + "' WHERE UserName = " + $sqlTag + ";") -Write
            [IO.File]::WriteAllBytes($pagePath, $good)
        }
    }
    $plain = New-Code
    $r = Send-Change $jar3 $new $plain
    Check ($r.Status -eq 200 -and -not $r.Body.Contains($refused) -and (Test-Word $plain)) 'E16 una password normale di 12 segni si salva'
    Check ((Get-Scalar $liveSql) -eq '0') 'E17 il cambio riuscito annulla il codice ancora attivo'
} catch { Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione') }
finally {
    $null = Invoke-Sql ("DELETE t FROM login_password_reset_tokens t INNER JOIN login l ON l.id = t.LoginId WHERE l.UserName = " + $sqlTag + ";`nDELETE FROM login WHERE UserName = " + $sqlTag + ";`nDELETE FROM utenti WHERE RagioneSociale = " + $sqlTag + ";") -Write
    Check ((Get-Scalar ("SELECT (SELECT COUNT(*) FROM utenti WHERE RagioneSociale = " + $sqlTag + ") + (SELECT COUNT(*) FROM login WHERE UserName = " + $sqlTag + ") AS ksval;")) -eq '0') 'E98 righe di prova cancellate'
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($e2e.Count -gt 0) { Write-Host ('TEMPORARY_PASSWORD_SITE FAIL: ' + $e2e.Count + ' controlli sul sito LAB'); exit 1 }
Write-Host 'TEMPORARY_PASSWORD_SITE PASS'
exit 0
