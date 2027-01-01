[CmdletBinding()]
param([switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [int]$Product = 17189)

# REVIEW-EMAIL-PREFILL-1A. Nel modulo della recensione l'e-mail del cliente collegato e gia scritta (quella dell'accesso); il nome no, perche
# e pubblico; per un ospite i due campi sono vuoti. Richieste vere sul sito LAB con l'utente di prova: nessuna scrittura sul database.
# L'e-mail non si stampa mai: si confronta la sua impronta. Mutazioni nella sola copia LAB di articolo.aspx.vb, rimessa alla fine. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$files = @('articolo.aspx.vb', 'articolo.aspx')
$repoBytes = @{}; foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
function Get-Text([byte[]]$bytes) { $o = 0; if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $o = 3 }; return $utf8.GetString($bytes, $o, $bytes.Length - $o) }
$code = Get-Text $repoBytes['articolo.aspx.vb']

# (A) sorgente: la guardia dell'accesso non si vede via HTTP (la pagina madre ripulisce gia la sessione dell'ospite), quindi si fissa qui.
$src = 0
function Pin([bool]$ok, [string]$name) { if (-not $ok) { Write-Host ('  FAIL ' + $name); $script:src++ } }
Pin (-not ($code -match 'Session\("(Nome|NomeCliente|RagioneSociale|Email|EmailCliente)"\)')) 'A1 nessuna chiave di sessione mai impostata'
Pin (-not ($code -match 'txtReviewName\.Text\s*=\s*(?!String\.Empty)')) 'A2 il nome non si precompila mai'
Pin ($code -match '(?s)If Not IsPostBack AndAlso AvailabilityDisplayHelper\.IsAuthenticatedVisitor\(Context\) Then\s*\r?\n\s*Dim accountEmail As String = Convert\.ToString\(Session\("LoginEmail"\)\)\.Trim\(\)\s*\r?\n\s*If IsValidEmail\(accountEmail\) Then txtReviewEmail\.Text = accountEmail') 'A3 e-mail dell''accesso solo al primo caricamento, solo da collegato, solo se valida'
if ($src -gt 0) { Write-Host 'REVIEW_EMAIL_PREFILL FAIL (sorgente)'; exit 1 }
Write-Host '  ok   A1-A3 sorgente'

# (B) sito LAB
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
function Write-Site([string]$rel, [byte[]]$bytes) { [IO.File]::WriteAllBytes((Join-Path $SitePath $rel), $bytes) }
function Write-SiteText([string]$rel, [string]$text) { $b = $repoBytes[$rel]; $bom = ($b.Length -ge 3 -and $b[0] -eq 0xEF); [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text, (New-Object Text.UTF8Encoding($bom))); Start-Sleep -Seconds 6 }
$expected = Get-Scalar ("SELECT SHA2(TRIM(email), 256) AS ksval FROM login WHERE UserName='" + $testUser + "' LIMIT 1;")
$hasMail = Get-Scalar ("SELECT (TRIM(COALESCE(email,'')) LIKE '%_@_%._%') AS ksval FROM login WHERE UserName='" + $testUser + "' LIMIT 1;")
if ($hasMail -ne '1') { Write-Host 'REVIEW_EMAIL_PREFILL FAIL: l''utente di prova non ha un''e-mail nell''accesso'; Close-LabSite; exit 1 }
$script:path = '/articolo.aspx?id=' + $Product
function Get-Field([string]$html, [string]$suffix) {
    $m = [regex]::Match($html, '<input\b[^>]*\bname="[^"]*\$' + $suffix + '"[^>]*>')
    if (-not $m.Success) { return $null }
    $v = [regex]::Match($m.Value, '\bvalue="([^"]*)"')
    if ($v.Success) { return [Net.WebUtility]::HtmlDecode($v.Groups[1].Value) } else { return '' }
}
function Get-Page([string]$jar) {
    $p = Invoke-Http $script:path $jar
    if ($p.Status -eq 301 -or $p.Status -eq 302) { $script:path = $p.Location -replace '^https?://[^/]+', ''; $p = Invoke-Http $script:path $jar }
    return $p
}
function Invoke-Checks {
    $fail = New-Object 'Collections.Generic.List[string]'
    $guest = Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt')
    $g = Get-Page $guest
    if ($g.Status -ne 200 -or (Get-Field $g.Body 'txtReviewEmail') -ne '' -or (Get-Field $g.Body 'txtReviewName') -ne '') { $fail.Add('P01 ospite: attesi 200 e campi vuoti (avuto ' + $g.Status + ')') }
    $jar = Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt')
    $null = Invoke-Login $jar $false
    $a = Get-Page $jar
    $mail = Get-Field $a.Body 'txtReviewEmail'
    if ($a.Status -ne 200 -or $null -eq $mail -or $mail -eq '' -or (Get-Sha256Hex $mail) -ne $expected) { $fail.Add('P02 collegato: il campo e-mail non porta l''e-mail dell''accesso (stato ' + $a.Status + ')') }
    if ((Get-Field $a.Body 'txtReviewName') -ne '') { $fail.Add('P03 collegato: il nome (pubblico) non deve essere precompilato') }
    $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt')
    $null = & curl.exe --noproxy '*' -s --max-time 180 --resolve 'www.taikun.it:18843:127.0.0.1' -b $jar -H 'Accept-Encoding: gzip, deflate, br' -D $hdr -o NUL ($base + $script:path)
    if ([IO.File]::ReadAllText($hdr) -match '(?im)^Content-Encoding:') { $fail.Add('P04 la pagina del collegato esce compressa') }
    $g2 = Get-Page (Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt'))
    if ((Get-Field $g2.Body 'txtReviewEmail') -ne '') { $fail.Add('P05 un altro ospite dopo il collegato: campo e-mail non vuoto') }
    return $fail.ToArray()
}

$exit = 0; $seen = 0
try {
    foreach ($f in $files) { Write-Site $f $repoBytes[$f] }; Start-Sleep -Seconds 6
    $r = @(Invoke-Checks)
    foreach ($f in $r) { Write-Host ('  FAIL ' + $f) }
    if ($r.Count -gt 0) { $exit = 1 } else { Write-Host '  ok   P01-P05 sito LAB' }
    if ($exit -eq 0 -and -not $SkipMutants) {
        $mutants = @(
            @('M1 nome precompilato', 'If IsValidEmail(accountEmail) Then txtReviewEmail.Text = accountEmail', 'If IsValidEmail(accountEmail) Then txtReviewEmail.Text = accountEmail : txtReviewName.Text = Convert.ToString(Session("LoginNomeCognome"))', 'P03'),
            @('M2 chiave mai impostata', 'Convert.ToString(Session("LoginEmail")).Trim()', 'Convert.ToString(Session("Email")).Trim()', 'P02')
        )
        foreach ($mu in $mutants) {
            if (-not $code.Contains($mu[1])) { Write-Host ('  FAIL ' + $mu[0] + ': punto di mutazione non trovato'); $exit = 1; break }
            Write-SiteText 'articolo.aspx.vb' ($code.Replace($mu[1], $mu[2]))
            $mr = @(Invoke-Checks)
            if (@($mr | Where-Object { $_.StartsWith($mu[3] + ' ') }).Count -eq 0 -or @($mr | Where-Object { $_.StartsWith('P01') }).Count -gt 0) { Write-Host ('  FAIL ' + $mu[0] + ': atteso ' + $mu[3] + ', avuto: ' + ($mr -join ' | ')); $exit = 1; break }
            $seen++
        }
    }
}
catch { Write-Host ('REVIEW_EMAIL_PREFILL FAIL: ' + $_.Exception.Message); $exit = 1 }
finally { foreach ($f in $files) { Write-Site $f $repoBytes[$f] }; Close-LabSite }
if ($exit -eq 0) { Write-Host ('REVIEW_EMAIL_PREFILL PASS (' + $seen + ' mutazioni viste)') } else { Write-Host 'REVIEW_EMAIL_PREFILL FAIL' }
exit $exit
