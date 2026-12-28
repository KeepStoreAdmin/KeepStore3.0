[CmdletBinding()]
param([string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# UTENTI-INVITO-ACCESSO-1A. Invito al cliente: gestore /invito-accesso.ashx e pagina della password veri sul sito LAB (https, 127.0.0.1, porta 18843).
# Nessuna e-mail spedita: il sito LAB le cattura. Cliente sintetico cancellato e file del sito rimessi alla fine. Servizi e mutazioni: Tools/Test-AccessInvite.ps1.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$siteFiles = @('invito-accesso.ashx', 'resetpassword.aspx', 'resetpassword.aspx.vb', 'App_Code\KeepStoreAccessInvite.vb', 'App_Code\KeepStoreAccessInviteHandler.vb', 'App_Code\PasswordResetTokenService.vb', 'App_Code\KeepStoreTemporaryPassword.vb', 'App_Code\KeepStoreEmailTemplate.vb', 'App_Code\TenantEmailTransportContracts.vb', 'App_Code\KeepStoreAccountSecurityNotice.vb', 'App_Code\KeepStoreSignupNotice.vb', 'App_Code\TenantEmailDeliveryService.vb', 'App_Code\MailKitEmailTransport.vb', 'App_Code\KeepStoreAccessHistory.vb')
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
$sqlTag = "'KSH" + $tag + "'"
try {
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), [IO.File]::ReadAllBytes((Join-Path $root $f))) }
    $company = Get-Scalar "SELECT MIN(Id) AS ksval FROM aziende WHERE url1 LIKE '%www.taikun.it%' OR url2 LIKE '%www.taikun.it%' HAVING COUNT(*) = 1;"
    Check ($company -match '^\d+$') 'D00 azienda dell''host del sito LAB'
    $ticket = ('t' + [Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N')).Substring(0, 43)
    $code = ('c' + [Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N')).Substring(0, 43)
    $null = Invoke-Sql ("INSERT INTO utenti (AziendeId, UtentiTipoId, RagioneSociale, CognomeNome, Email, Abilitato, Listino) VALUES (" + $company + ", 1, " + $sqlTag + ", 'Prova invito', 'ks.invito." + $tag + "@example.invalid', 1, 0);`n" +
        "INSERT INTO login (UtentiId, UserName, email, CognomeNome, Abilitato) SELECT Id, " + $sqlTag + ", 'ks.invito." + $tag + "@example.invalid', 'Prova', 1 FROM utenti WHERE RagioneSociale = " + $sqlTag + ";`n" +
        "INSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, RevokedAt, CreatedBy) SELECT id, SHA2('" + $ticket + "', 256), NOW(), DATE_ADD(NOW(), INTERVAL 5 MINUTE), NOW(), 'gestionale_richiesta' FROM login WHERE UserName = " + $sqlTag + ";`n" +
        "INSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, CreatedBy) SELECT id, SHA2('" + $code + "', 256), NOW(), DATE_ADD(NOW(), INTERVAL 1 DAY), 'gestionale_inviato' FROM login WHERE UserName = " + $sqlTag + ";") -Write
    $jar = Join-Path $tmp 'inv.txt'
    $g = Invoke-Http '/invito-accesso.ashx' $jar
    Check ($g.Status -eq 405 -and $g.Headers -match '(?im)^Allow:\s*POST') ('D01 GET rifiutato (' + $g.Status + ')')
    $zero = '0' * 64
    $r = Post-Invite 'biglietto=corto&destinatario=x'
    Check ($r.Status -eq '200' -and $r.Body -eq '{"esito":"non_valido"}' -and $r.Headers -match '(?im)^Content-Type:\s*application/json' -and $r.Headers -match '(?im)^Cache-Control:.*no-store') ('D02 corpo sbagliato (' + $r.Status + ' ' + $r.Body + ')')
    Check ($r.Headers -notmatch '(?im)^Set-Cookie:') 'D03 nessun cookie e nessuna sessione'
    Check ((Post-Invite ('biglietto=' + ('x' * 43) + '&destinatario=' + $zero)).Body -eq '{"esito":"non_valido"}') 'D04 biglietto inventato'
    Check ((Post-Invite ('biglietto=' + ('x' * 300))).Body -eq '{"esito":"non_valido"}') 'D05 corpo troppo lungo'
    Check ((Post-Invite ('biglietto=' + $ticket + '&destinatario=' + $zero) '/invito-accesso.ashx?x=1').Body -eq '{"esito":"non_valido"}') 'D06 parametri nell''indirizzo rifiutati, biglietto non consumato'
    $r = Post-Invite ('biglietto=' + $ticket + '&destinatario=' + $zero)
    Check ($r.Status -eq '200' -and $r.Body -eq '{"esito":"senza_listino"}') ('D07 biglietto vero: letto il cliente, fermato prima della posta (' + $r.Body + ')')
    Check ((Post-Invite ('biglietto=' + $ticket + '&destinatario=' + $zero)).Body -eq '{"esito":"non_valido"}') 'D08 biglietto consumato'
    $page = Invoke-Http ('/resetpassword.aspx?token=' + $code) $jar
    Check ($page.Status -eq 200 -and $page.Body -match 'Scegli la password' -and $page.Body -match 'Salva la password' -and $page.Body -notmatch 'Aggiorna password') 'D09 pagina con i testi dell''invito'
    $null = Invoke-Sql ("UPDATE login_password_reset_tokens SET CreatedBy = 'web_remind' WHERE TokenHash = SHA2('" + $code + "', 256);") -Write
    $page = Invoke-Http ('/resetpassword.aspx?token=' + $code) $jar
    Check ($page.Status -eq 200 -and $page.Body -match 'Imposta una nuova password' -and $page.Body -match 'Aggiorna password' -and $page.Body -notmatch 'Salva la password') 'D10 recupero: testi di sempre'
    $page = Invoke-Http '/resetpassword.aspx?token=nonvalido' $jar
    Check ($page.Status -eq 200 -and $page.Body -match 'chiedi al negozio' -and $page.Body -notmatch 'Aggiorna password') 'D11 link non valido'
    # D12 giro intero: il sito LAB e in modalita cattura (KeepStoreTestIsolation), l'e-mail e intercettata e mai spedita (@example.invalid non esiste comunque)
    $ticket = ('u' + [Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N')).Substring(0, 43)
    $null = Invoke-Sql ("UPDATE utenti SET Listino = 1 WHERE RagioneSociale = " + $sqlTag + ";`nINSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, RevokedAt, CreatedBy) SELECT id, SHA2('" + $ticket + "', 256), NOW(), DATE_ADD(NOW(), INTERVAL 5 MINUTE), NOW(), 'gestionale_richiesta' FROM login WHERE UserName = " + $sqlTag + ";") -Write
    $sha = [Security.Cryptography.SHA256]::Create()
    $hash = -join ($sha.ComputeHash($utf8.GetBytes(('ks.invito.' + $tag + '@example.invalid').ToUpperInvariant())) | ForEach-Object { $_.ToString('x2') })
    $r = Post-Invite ('biglietto=' + $ticket + '&destinatario=' + $hash)
    $alive = Get-Scalar ("SELECT COUNT(*) AS ksval FROM login_password_reset_tokens t INNER JOIN login l ON l.id = t.LoginId WHERE l.UserName = " + $sqlTag + " AND t.CreatedBy = 'gestionale_inviato' AND t.UsedAt IS NULL AND t.RevokedAt IS NULL AND TIMESTAMPDIFF(HOUR, t.CreatedAt, t.ExpiresAt) = 72;")
    Check ($r.Body -eq '{"esito":"spedito"}' -and $alive -eq '1') ('D12 invito spedito (catturato), un codice vivo di 3 giorni (' + $r.Body + ' ' + $alive + ')')
} catch { Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione') }
finally {
    $null = Invoke-Sql ("DELETE t FROM login_password_reset_tokens t INNER JOIN login l ON l.id = t.LoginId WHERE l.UserName = " + $sqlTag + ";`nDELETE FROM login WHERE UserName = " + $sqlTag + ";`nDELETE FROM utenti WHERE RagioneSociale = " + $sqlTag + ";") -Write
    Check ((Get-Scalar ("SELECT (SELECT COUNT(*) FROM utenti WHERE RagioneSociale = " + $sqlTag + ") + (SELECT COUNT(*) FROM login WHERE UserName = " + $sqlTag + ") AS ksval;")) -eq '0') 'D98 righe di prova cancellate'
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($e2e.Count -gt 0) { Write-Host ('ACCESS_INVITE_SITE FAIL: ' + $e2e.Count + ' controlli sul sito LAB'); exit 1 }
Write-Host 'ACCESS_INVITE_SITE PASS'
exit 0
