[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [switch]$Site, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# UTENTI-INVITO-ACCESSO-1A. Invito al cliente a scegliere la password, chiesto dal gestionale e spedito dal sito.
# (A) sorgente: gestore /invito-accesso.ashx, revoca del solo codice nel recupero, testi della pagina.
# (B) LAB: servizi reali con invio finto (Tools/AccessInviteLabHarness.vb), clienti sintetici cancellati alla fine.
# (C) mutazioni del servizio eseguite sul LAB: un mutante e "ucciso" solo se compila e fa fallire un controllo.
# (D) con -Site: gestore e pagina veri sul sito LAB (https, 127.0.0.1, porta 18843), nessuna e-mail spedita: il sito LAB le cattura.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), [Text.Encoding]::UTF8) }
$service = Read-Repo 'App_Code\KeepStoreAccessInvite.vb'
$reset = Read-Repo 'App_Code\PasswordResetTokenService.vb'
$bad = New-Object Collections.Generic.List[string]

# ---------------------------------------------------------------- (A)
$handler = Read-Repo 'App_Code\KeepStoreAccessInviteHandler.vb'
$codeOnly = ($handler -split "`r?`n" | Where-Object { $_ -notmatch "^\s*'" }) -join "`n"
if ((Read-Repo 'invito-accesso.ashx') -notmatch 'Class="KeepStoreAccessInviteHandler"') { $bad.Add('A01 gestore non collegato') }
if ($codeOnly -match 'IRequiresSessionState|IReadOnlySessionState|\.Session\b') { $bad.Add('A02 il gestore usa la sessione') }
if ($codeOnly -notmatch 'KeepStoreAccessInvite\.Send\(conn, tenant\.CompanyId, ticket, recipientHash, tenant\.CanonicalBaseUrl, brand, New TenantEmailDeliveryService\(\)\)') { $bad.Add('A03 azienda o indirizzo non presi dall''host riconosciuto') }
if ($codeOnly -notmatch 'KeepStoreEmailUniqueness\.WithoutPooling\(') { $bad.Add('A04 connessione dal pool') }
if ($codeOnly -notmatch '"POST"' -or $codeOnly -notmatch 'StatusCode = 405') { $bad.Add('A05 metodo non limitato') }
if ($codeOnly -match 'ex\.Message|ex\.ToString|, ex,') { $bad.Add('A06 testo dell''errore nel registro') }
if ($reset -notmatch '(?s)Catch ex As Exception\s+Try\s+''[^\r\n]*\s+RevokeToken\(conn, tokenHash\)\s+Catch') { $bad.Add('A07 il recupero fallito annulla anche i codici degli altri') }
if (([regex]::Matches($reset, 't\.ExpiresAt >= NOW\(\) AND " & EnabledAccountCondition')).Count -ne 2) { $bad.Add('A08 stato dell''accesso non controllato in tutt''e due le letture') }
if ($bad.Count -gt 0) { Write-Host ('ACCESS_INVITE FAIL ' + ($bad -join '; ')); exit 1 }
Write-Host 'ACCESS_INVITE sorgenti OK'
if ($SkipLab) { Write-Host 'ACCESS_INVITE PASS (senza LAB)'; exit 0 }

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Lock-LabSiteTests)) { Write-Host 'LAB_BUSY: un altro test o una sincronizzazione sta usando il LAB; riprova quando ha finito'; exit 1 }

# ---------------------------------------------------------------- (B)
$labMutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLocalLabSql')
function Invoke-Lab([string]$serviceText, [string]$resetText) {
    $credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
    $vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
    $bin = Join-Path $root 'Bin'
    if (-not (Test-Path -LiteralPath $credFile)) { return 'LAB_UNAVAILABLE credenziale assente' }
    $work = Join-Path $env:TEMP ('ks-accessinvite-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $held = $false
    try {
        foreach ($dep in Get-ChildItem -LiteralPath $bin -Filter '*.dll') { Copy-Item -LiteralPath $dep.FullName -Destination $work -Force }
        $redirect = { param($n, $k, $v) '<dependentAssembly><assemblyIdentity name="' + $n + '" publicKeyToken="' + $k + '" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-' + $v + '" newVersion="' + $v + '"/></dependentAssembly>' }
        $cfg = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
            (& $redirect 'System.Threading.Tasks.Extensions' 'cc7b13ffcd2ddd51' '4.2.4.0') + (& $redirect 'System.Buffers' 'cc7b13ffcd2ddd51' '4.0.5.0') + (& $redirect 'System.Memory' 'cc7b13ffcd2ddd51' '4.0.5.0') +
            (& $redirect 'System.Runtime.CompilerServices.Unsafe' 'b03f5f7f11d50a3a' '6.0.3.0') + (& $redirect 'System.Numerics.Vectors' 'b03f5f7f11d50a3a' '4.1.6.0') + '</assemblyBinding></runtime></configuration>'
        $exe = Join-Path $work 'AccessInviteLabHarness.exe'
        [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
        $svcFile = Join-Path $work 'KeepStoreAccessInvite.vb'; [IO.File]::WriteAllText($svcFile, $serviceText, [Text.Encoding]::UTF8)
        $rstFile = Join-Path $work 'PasswordResetTokenService.vb'; [IO.File]::WriteAllText($rstFile, $resetText, [Text.Encoding]::UTF8)
        $refs = @('System.dll', 'System.Core.dll', 'System.Data.dll', 'System.Web.dll', 'System.Configuration.dll', 'System.Security.dll', 'System.Xml.dll') +
                @('MySql.Data.dll', 'MailKit.dll', 'MimeKit.dll', 'BouncyCastle.Cryptography.dll', 'System.Formats.Asn1.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll' | ForEach-Object { Join-Path $bin $_ })
        $src = @('TenantEmailTransportContracts.vb', 'TenantEmailTransportProfileResolver.vb', 'EmailCredentialStore.vb', 'KeepStoreDpapiSecretDeposit.vb', 'MailKitEmailTransport.vb', 'TenantEmailDeliveryService.vb',
                 'KeepStoreTestIsolation.vb', 'KeepStoreEmailTemplate.vb', 'PasswordResetTokenIssuance.vb' | ForEach-Object { Join-Path $root ('App_Code\' + $_) }) + @($svcFile, $rstFile, (Join-Path $root 'Tools\AccessInviteLabHarness.vb'))
        $build = & $vbc /nologo /target:exe /optionstrict- '/imports:Microsoft.VisualBasic' ('/out:' + $exe) ('/reference:' + ($refs -join ',')) $src 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { return ('COMPILE_ERROR ' + ((@($build) | Where-Object { $_ -match 'error' } | Select-Object -First 4) -join ' | ')) }
        try { $held = $labMutex.WaitOne(600000) } catch [System.Threading.AbandonedMutexException] { $held = $true }
        if (-not $held) { return 'LAB_UNAVAILABLE occupato' }
        $cred = Import-Clixml -LiteralPath $credFile
        $plain = $cred.GetNetworkCredential().Password
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = $exe; $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
        $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
        $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
        $proc = [Diagnostics.Process]::Start($info)
        $outTask = $proc.StandardOutput.ReadToEndAsync(); $errTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(240000)) { try { $proc.Kill() } catch { }; return 'HARNESS_ERROR tempo scaduto' }
        $stdout = $outTask.Result
        if ($plain) { $stdout = $stdout.Replace($plain, '<hidden>') }
        $plain = $null; $cred = $null
        return $stdout
    } finally {
        if ($held) { try { $labMutex.ReleaseMutex() } catch { } }
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
$run = Invoke-Lab $service $reset
$run -split "`r?`n" | Where-Object { $_ -match '^(FAIL|HARNESS_ERROR|COMPILE_ERROR|LAB_UNAVAILABLE|ACCESS_INVITE_LAB)' } | ForEach-Object { Write-Host ('  ' + $_) }
if ($run -notmatch '(?m)^ACCESS_INVITE_LAB total=\d+ FAIL=0\s*$') { Write-Host 'ACCESS_INVITE FAIL (LAB)'; exit 1 }

# ---------------------------------------------------------------- (C)
if (-not $SkipMutants) {
    $mutants = @(
        @{ Id = 'M01_TICKET_REUSABLE'; Old = 'AND CreatedBy = @origin AND UsedAt IS NULL AND ExpiresAt'; New = 'AND CreatedBy = @origin AND ExpiresAt' },
        @{ Id = 'M02_ANY_ORIGIN'; Old = 'AND CreatedBy = @origin AND UsedAt'; New = 'AND @origin = @origin AND UsedAt' },
        @{ Id = 'M03_TICKET_NEVER_EXPIRES'; Old = 'AND UsedAt IS NULL AND ExpiresAt >= NOW()"'; New = 'AND UsedAt IS NULL"' },
        @{ Id = 'M04_ANY_COMPANY'; Old = 'If account Is Nothing OrElse account.CompanyId <> companyId Then'; New = 'If account Is Nothing Then' },
        @{ Id = 'M05_RECIPIENT_IGNORED'; Old = 'If Not String.Equals(RecipientHash(account.Email), confirmedRecipientHash, StringComparison.Ordinal) Then'; New = 'If False Then' },
        @{ Id = 'M06_SHARED_NAME_IGNORED'; Old = 'If ToInt(cmd.ExecuteScalar()) <> 1 Then Return ResultSharedName'; New = '' },
        @{ Id = 'M07_COUNT_ON_VIEW'; Old = 'FROM login l INNER JOIN utenti u ON u.Id = l.UtentiId WHERE u.AziendeId = @companyId AND UPPER(l.UserName)'; New = 'FROM vlogin l WHERE l.AziendeId = @companyId AND UPPER(l.UserName)' },
        @{ Id = 'M08_REVOKE_EVERYTHING'; Old = 'SET RevokedAt = NOW() WHERE TokenHash = @hash AND UsedAt IS NULL AND RevokedAt IS NULL"'; New = 'SET RevokedAt = NOW() WHERE LENGTH(@hash) > 0 AND CreatedBy <> ''gestionale_richiesta'' AND LoginId IN (SELECT x.LoginId FROM (SELECT LoginId FROM login_password_reset_tokens WHERE TokenHash = @hash) x) AND UsedAt IS NULL AND RevokedAt IS NULL"' },
        @{ Id = 'M09_NO_REVOKE_ON_FAILURE'; Old = "                RevokeOnly(conn, tokenHash)`r`n                Return Finish(ResultMailFailed, deliveryCode)"; New = "                Return Finish(ResultMailFailed, deliveryCode)" },
        @{ Id = 'M10_SENT_BEFORE_DELIVERY'; Old = 'Value = OriginIssued' + "`r`n" + '            cmd.Parameters.Add("@days"'; New = 'Value = OriginSent' + "`r`n" + '            cmd.Parameters.Add("@days"' },
        @{ Id = 'M11_THIRTY_MINUTES'; Old = 'DATE_ADD(CreatedAt, INTERVAL @days DAY)'; New = 'DATE_ADD(CreatedAt, INTERVAL @days*10 MINUTE)' },
        @{ Id = 'M12_DISABLED_ACCEPTED'; Old = 'AndAlso ToInt(reader("UtenteAbilitato")) = 1'; New = '' },
        @{ Id = 'M13_PAGE_IGNORES_STATE'; File = 'reset'; Old = '"l.Abilitato=1 AND (SELECT u.Abilitato FROM utenti u WHERE u.Id=l.UtentiId)=1"'; New = '"1=1"' }
    )
    $survived = New-Object Collections.Generic.List[string]
    foreach ($mu in $mutants) {
        $isReset = $mu.ContainsKey('File')
        $text = if ($isReset) { $reset } else { $service }
        if (([regex]::Matches($text, [regex]::Escape($mu.Old))).Count -ne 1) { $survived.Add($mu.Id + ' (ancora non unica)'); continue }
        $mutated = $text.Replace($mu.Old, $mu.New)
        $out = if ($isReset) { Invoke-Lab $service $mutated } else { Invoke-Lab $mutated $reset }
        $hits = @([regex]::Matches($out, '(?m)^FAIL (\S+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        if ($out -match '(?m)^ACCESS_INVITE_LAB total=\d+ FAIL=[1-9]' -and $hits.Count -gt 0 -and $hits -notcontains 'Z1') { Write-Host ('  ucciso ' + $mu.Id + ' da ' + ($hits -join ',')) }
        else { $survived.Add($mu.Id + ' ' + (($out -split "`n")[-2..-1] -join ' ')) }
    }
    if ($survived.Count -gt 0) { Write-Host ('ACCESS_INVITE FAIL mutanti: ' + ($survived -join '; ')); exit 1 }
    Write-Host ('ACCESS_INVITE mutanti uccisi sul LAB: ' + $mutants.Count)
}
if (-not $Site) { Write-Host 'ACCESS_INVITE PASS'; exit 0 }

# ---------------------------------------------------------------- (D)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$siteFiles = @('invito-accesso.ashx', 'resetpassword.aspx', 'resetpassword.aspx.vb', 'App_Code\KeepStoreAccessInvite.vb', 'App_Code\KeepStoreAccessInviteHandler.vb', 'App_Code\PasswordResetTokenService.vb', 'App_Code\KeepStoreEmailTemplate.vb', 'App_Code\TenantEmailTransportContracts.vb')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
$tag = [Guid]::NewGuid().ToString('N').Substring(0, 8)
function Post-Invite([string]$body, [string]$path = '/invito-accesso.ashx') {
    $f = Join-Path $tmp ('i' + [Guid]::NewGuid().ToString('N') + '.txt'); [IO.File]::WriteAllText($f, $body, $utf8)
    $hdr = Join-Path $tmp 'ih.txt'; $out = Join-Path $tmp 'ib.txt'
    # come il gestionale: nessun cookie, nessuna origine, nessun User-Agent
    $w = (& curl.exe --noproxy '*' -s --max-time 180 --resolve 'www.taikun.it:18843:127.0.0.1' -A '' -D $hdr -o $out -w '%{http_code}|%{remote_ip}' --data ('@' + $f) ($base + $path)) -join ''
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
if ($e2e.Count -gt 0) { Write-Host ('ACCESS_INVITE FAIL: ' + $e2e.Count + ' controlli sul sito LAB'); exit 1 }
Write-Host 'ACCESS_INVITE PASS (con il sito LAB)'
exit 0
