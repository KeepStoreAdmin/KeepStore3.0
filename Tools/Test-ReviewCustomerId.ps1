[CmdletBinding()]
param([switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [int]$Product = 17189)

# REVIEW-CUSTOMER-ID-1A. La recensione inviata da un cliente collegato si salva con il suo UtentiId (non 0 e non il LoginId); quella di un
# ospite con 0; l'indirizzo salvato e quello della connessione, mai l'intestazione X-Forwarded-For. Invii veri sul sito LAB con l'utente
# di prova; le righe della prova si tolgono per marcatore. Mutazioni nella sola copia LAB di articolo.aspx.vb, rimessa alla fine. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$files = @('articolo.aspx.vb', 'articolo.aspx')
$repoBytes = @{}; foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
function Get-Text([byte[]]$bytes) { $o = 0; if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $o = 3 }; return $utf8.GetString($bytes, $o, $bytes.Length - $o) }
$code = Get-Text $repoBytes['articolo.aspx.vb']

# (A) sorgente: il controllo dell'accesso non si vede via HTTP (la pagina madre toglie gia il cliente all'ospite), quindi si fissa qui.
$src = 0
function Pin([bool]$ok, [string]$name) { if (-not $ok) { Write-Host ('  FAIL ' + $name); $script:src++ } }
$m = [regex]::Match($code, '(?s)Private Function GetCurrentUserId\(\) As Integer\r?\n(.*?)End Function')
Pin $m.Success 'A0 funzione trovata'
$bodyFn = if ($m.Success) { $m.Groups[1].Value } else { '' }
Pin ($bodyFn -match 'If Not AvailabilityDisplayHelper\.IsAuthenticatedVisitor\(Context\) Then Return 0') 'A1 ospite = 0 (controllo dell''accesso sul negozio)'
Pin ($bodyFn -match 'PositiveInteger\(Session\("UtentiId"\)\)') 'A2 cliente dalla chiave UtentiId'
Pin (-not ($code -match 'GetSessionInt\("(UtenteId|UserId|ClienteId|ClientiId|IdUtente|IDUtente)"')) 'A3 nessuna chiave di sessione mai impostata'
Pin (-not $code.Contains('HTTP_X_FORWARDED_FOR')) 'A4 nessun X-Forwarded-For nella scheda'
Pin ($code -match '(?s)Sub btnReviewSubmit_Click\(.*?If Response\.StatusCode = 421 Then Return.*?ValidateReviewInput') 'A5 negozio non riconosciuto: nessun salvataggio'
if ($src -gt 0) { Write-Host 'REVIEW_CUSTOMER_ID FAIL (sorgente)'; exit 1 }
Write-Host '  ok   A1-A5 sorgente'

# (B) sito LAB
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
function Write-Site([string]$rel, [byte[]]$bytes) { [IO.File]::WriteAllBytes((Join-Path $SitePath $rel), $bytes) }
function Write-SiteText([string]$rel, [string]$text) { $b = $repoBytes[$rel]; $bom = ($b.Length -ge 3 -and $b[0] -eq 0xEF); [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text, (New-Object Text.UTF8Encoding($bom))); Start-Sleep -Seconds 6 }
$mark = 'kscid' + [Guid]::NewGuid().ToString('N').Substring(0, 10)
$script:path = '/articolo.aspx?id=' + $Product
$expectedUser = Get-Scalar ("SELECT UtentiId AS ksval FROM login WHERE UserName='" + $testUser + "' LIMIT 1;")
$loginId = Get-Scalar ("SELECT id AS ksval FROM login WHERE UserName='" + $testUser + "' LIMIT 1;")
if ($expectedUser -notmatch '^[1-9]\d*$' -or $expectedUser -eq $loginId) { Write-Host 'REVIEW_CUSTOMER_ID FAIL: l''utente di prova deve avere UtentiId positivo e diverso dal LoginId'; Close-LabSite; exit 1 }

function Send-Review([string]$tag, [bool]$logged) {
    $jar = Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt')
    if ($logged) { $null = Invoke-Login $jar $false }
    $page = Invoke-Http $script:path $jar
    if ($page.Status -eq 301 -or $page.Status -eq 302) { $script:path = $page.Location -replace '^https?://[^/]+', ''; $page = Invoke-Http $script:path $jar }
    $set = @{ '__EVENTTARGET' = (Get-PostTarget $page.Body 'btnReviewSubmit'); '__EVENTARGUMENT' = '' }
    $rate = [regex]::Match($page.Body, '<select[^>]*name="([^"]*ddlReviewRating)"').Groups[1].Value
    if ($page.Status -ne 200 -or $set['__EVENTTARGET'] -eq '' -or $rate -eq '') { throw ('PAGINA_SENZA_MODULO ' + $page.Status) }
    $set[$rate] = '5'
    $set[(Get-FieldName $page.Body 'txtReviewName')] = 'Prova KeepStore'
    $set[(Get-FieldName $page.Body 'txtReviewEmail')] = $tag + '@example.invalid'
    $set[(Get-FieldName $page.Body 'txtReviewTitle')] = 'Prova ' + $tag
    $text = [regex]::Match($page.Body, '<textarea[^>]*name="([^"]*txtReviewText)"').Groups[1].Value
    $set[$text] = 'Commento di prova del test automatico, codice ' + $tag + '.'
    # La pagina del cliente collegato ha uno stato lungo: EscapeDataString si ferma a 65 mila caratteri, quindi lo stato si codifica a parte.
    $vs = [regex]::Match($page.Body, '<input\b[^>]*\bname="__VIEWSTATE"[^>]*\bvalue="([^"]*)"')
    $f = New-FullFormFile ($page.Body -replace '<input\b[^>]*\bname="__VIEWSTATE"[^>]*>', '') $set
    if ($vs.Success) { [IO.File]::AppendAllText($f, '&__VIEWSTATE=' + [Net.WebUtility]::UrlEncode([Net.WebUtility]::HtmlDecode($vs.Groups[1].Value)), $utf8) }
    # intestazione scritta dal visitatore: non deve finire nell'indirizzo salvato
    $out = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N') + '.html')
    $code2 = (& curl.exe --noproxy '*' -s --max-time 180 --resolve 'www.taikun.it:18843:127.0.0.1' -b $jar -c $jar -o $out -w '%{http_code}' -H ('Origin: ' + $base) -H ('Referer: ' + $base + $script:path) -H 'X-Forwarded-For: 203.0.113.77' --data ('@' + $f) ($base + $script:path)) -join ''
    Remove-Item -LiteralPath $out, $f -Force -ErrorAction SilentlyContinue
    $w = "FROM articoli_recensioni WHERE Email='" + $tag + "@example.invalid'"
    return [pscustomobject]@{ Post = $code2; Rows = (Get-Scalar ("SELECT COUNT(*) AS ksval " + $w + ";")); User = (Get-Scalar ("SELECT MAX(UtentiId) AS ksval " + $w + ";")); Ip = (Get-Scalar ("SELECT MAX(Ip) AS ksval " + $w + ";")); Ver = (Get-Scalar ("SELECT MAX(Verificata) AS ksval " + $w + ";")) }
}
$script:n = 0
function Invoke-Checks {
    $fail = New-Object 'Collections.Generic.List[string]'
    $script:n++
    $a = Send-Review ($mark + 'l' + $script:n) $true
    if ($a.Post -ne '302' -or $a.Rows -ne '1') { $fail.Add('P01 invio da collegato: atteso 302 e una riga, avuti ' + $a.Post + ' e ' + $a.Rows) }
    if ($a.User -ne $expectedUser) { $fail.Add('P02 cliente della recensione: atteso quello dell''accesso, avuto ' + $(if ($a.User -eq $loginId) { 'il LoginId' } elseif ($a.User -eq '0') { '0' } else { 'altro' })) }
    if ($a.Ip -eq '203.0.113.77' -or $a.Ip -eq '') { $fail.Add('P03 indirizzo salvato: preso dall''intestazione del visitatore o vuoto') }
    if ($a.Ver -ne '0') { $fail.Add('P04 recensione non verificata: avuto ' + $a.Ver) }
    $g = Send-Review ($mark + 'g' + $script:n) $false
    if ($g.Post -ne '302' -or $g.Rows -ne '1' -or $g.User -ne '0') { $fail.Add('P05 invio da ospite: attesi 302, una riga e cliente 0; avuti ' + $g.Post + ', ' + $g.Rows + ', ' + $g.User) }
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
            @('M1 cliente = LoginId', 'PositiveInteger(Session("UtentiId"))', 'PositiveInteger(Session("LoginId"))', 'P02'),
            @('M2 chiave mai impostata', 'PositiveInteger(Session("UtentiId"))', 'PositiveInteger(Session("UtenteId"))', 'P02'),
            @('M3 X-Forwarded-For rimesso', '        Return LimitText(Convert.ToString(Request.UserHostAddress), 45)', ('        If Not String.IsNullOrWhiteSpace(Request.Headers("X-Forwarded-For")) Then Return LimitText(Request.Headers("X-Forwarded-For"), 45)' + "`r`n" + '        Return LimitText(Convert.ToString(Request.UserHostAddress), 45)'), 'P03')
        )
        foreach ($mu in $mutants) {
            if (-not $code.Contains($mu[1])) { Write-Host ('  FAIL ' + $mu[0] + ': punto di mutazione non trovato'); $exit = 1; break }
            Write-SiteText 'articolo.aspx.vb' ($code.Replace($mu[1], $mu[2]))
            $mr = @(Invoke-Checks)
            if (@($mr | Where-Object { $_.StartsWith($mu[3] + ' ') }).Count -eq 0 -or @($mr | Where-Object { $_.StartsWith('P01') -or $_.StartsWith('P05') }).Count -gt 0) { Write-Host ('  FAIL ' + $mu[0] + ': atteso ' + $mu[3] + ', avuto: ' + ($mr -join ' | ')); $exit = 1; break }
            $seen++
        }
    }
}
catch { Write-Host ('REVIEW_CUSTOMER_ID FAIL: ' + $_.Exception.Message); $exit = 1 }
finally {
    foreach ($f in $files) { Write-Site $f $repoBytes[$f] }
    $null = Invoke-Sql ("DELETE FROM articoli_recensioni WHERE Email LIKE '" + $mark + "%@example.invalid';") -Write
    if ((Get-Scalar ("SELECT COUNT(*) AS ksval FROM articoli_recensioni WHERE Email LIKE '" + $mark + "%';")) -ne '0') { Write-Host '  ATTENZIONE: righe della prova non tolte'; $exit = 1 }
    Close-LabSite
}
if ($exit -eq 0) { Write-Host ('REVIEW_CUSTOMER_ID PASS (' + $seen + ' mutazioni viste)') } else { Write-Host 'REVIEW_CUSTOMER_ID FAIL' }
exit $exit
