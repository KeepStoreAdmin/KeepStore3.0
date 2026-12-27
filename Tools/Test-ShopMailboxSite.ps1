[CmdletBinding()]
param([string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# SITE-EMAIL-PANEL-1A. Il gestore vero /posta-negozio.ashx sul sito LAB (https, 127.0.0.1, porta 18843): compila, metodo, parametri, risposta del sito di prova.
# Il sito LAB e isolato: per regola risponde "solo_sito_vero" e non legge ne il corpo ne il database. Servizi, posta finta e mutazioni: Tools/Test-ShopMailbox.ps1.
# File del sito rimessi alla fine. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$siteFiles = @('posta-negozio.ashx') + @('KeepStoreShopMailbox.vb', 'KeepStoreShopMailboxHandler.vb', 'EmailCredentialStore.vb', 'KeepStoreDpapiSecretDeposit.vb', 'MailKitEmailTransport.vb', 'TenantEmailTransportProfileResolver.vb' | ForEach-Object { 'App_Code\' + $_ })
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
function Post-Mailbox([string]$path) {
    $f = Join-Path $tmp 'pn.txt'; [IO.File]::WriteAllText($f, 'azione=verifica&biglietto=' + ('a' * 64), $utf8)
    $hdr = Join-Path $tmp 'ph.txt'; $out = Join-Path $tmp 'pb.txt'; [IO.File]::WriteAllText($out, '', $utf8)
    $w = (& curl.exe --noproxy '*' -s --max-time 180 --resolve 'www.taikun.it:18843:127.0.0.1' -A 'KeepStore-Gestionale' -H 'Content-Type: application/octet-stream' -D $hdr -o $out -w '%{http_code}|%{remote_ip}' --data-binary ('@' + $f) ($base + $path)) -join ''
    if ($w -notmatch '\|127\.0\.0\.1$') { throw ('NOT_LOOPBACK ' + $w) }
    return [pscustomobject]@{ Status = $w.Split('|')[0]; Body = [IO.File]::ReadAllText($out); Headers = [IO.File]::ReadAllText($hdr) }
}
try {
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), [IO.File]::ReadAllBytes((Join-Path $root $f))) }
    $g = Invoke-Http '/posta-negozio.ashx' (Join-Path $tmp 'pj.txt')
    Check ($g.Status -eq 405 -and $g.Headers -match '(?im)^Allow:\s*POST') ('D01 GET rifiutato (' + $g.Status + ')')
    $r = Post-Mailbox '/posta-negozio.ashx'
    Check ($r.Status -eq '200' -and $r.Body -eq '{"esito":"solo_sito_vero"}' -and $r.Headers -match '(?im)^Content-Type:\s*application/json' -and $r.Headers -match '(?im)^Cache-Control:.*no-store') ('D02 sito di prova fermo (' + $r.Status + ' ' + $r.Body + ')')
    Check ($r.Headers -notmatch '(?im)^Set-Cookie:') 'D03 nessun cookie e nessuna sessione'
    Check ((Post-Mailbox '/posta-negozio.ashx?x=1').Body -eq '{"esito":"non_valido"}') 'D04 parametri nell''indirizzo rifiutati'
} catch { Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione') }
finally {
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($e2e.Count -gt 0) { Write-Host ('SHOP_MAILBOX_SITE FAIL: ' + $e2e.Count + ' controlli sul sito LAB'); exit 1 }
Write-Host 'SHOP_MAILBOX_SITE PASS'
exit 0
