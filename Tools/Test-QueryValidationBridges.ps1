[CmdletBinding()]
param([switch]$SkipMutants, [string]$MutantFilter = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# QUERY-VALIDATION-OTHER-PAGES-1A. Tre ponti di compatibilita rinviano anche con una query o un corpo che la convalida della richiesta (modo 4.0)
# rifiuta ("<script>", "<a", "&#"): prima andavano alla pagina di errore InternalError.htm.
#  - search_complete.aspx: sola direttiva, classe KeepStoreCatalogBridgePage; GET/HEAD 301, altri metodi 303 verso /articoli.aspx;
#  - cambiapassword.aspx: 302 sempre verso /password.aspx (la sessione la controlla password.aspx con il master, che ripristina anche il
#    dispositivo ricordato); un anonimo arriva poi ad /accessonegato.aspx;
#  - pay_your_orders.aspx: 302 verso /documenti.aspx?t=4 con no-store e X-Robots-Tag noindex.
# Su ogni risposta: corpo vuoto, nessun Set-Cookie, nosniff. Controllo sul sorgente: nessun MyBase e nessuna lettura convalidata della richiesta
# nei ponti, in consent.aspx.vb e in KeepStoreFeedService.vb (il consenso e spento sul LAB; il feed e provato da Test-ExportFeedEngine).
# Prova HTTP sul sito LAB (https, 127.0.0.1, porta 18843), client SENZA redirect e SENZA cookie. Mutazioni sulla copia LAB; i byte originali tornano.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($SitePath -notmatch '^C:\\Temp\\KeepStoreRegOrderLab-[0-9]+\\site$') { Write-Host 'QUERY_VALIDATION_BRIDGES FAIL: il sito di prova deve essere quello del LAB'; exit 1 }
$files = @('search_complete.aspx', 'App_Code\KeepStoreBridgeRedirect.vb', 'cambiapassword.aspx', 'cambiapassword.aspx.vb', 'pay_your_orders.aspx', 'pay_your_orders.aspx.vb')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { Write-Host 'QUERY_VALIDATION_BRIDGES FAIL: sito LAB non disponibile o non allineato'; exit 1 }
$repoBytes = @{}; $origBytes = @{}
foreach ($f in $files) {
    $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f))
    $sp = Join-Path $SitePath $f
    $origBytes[$f] = if (Test-Path -LiteralPath $sp) { [IO.File]::ReadAllBytes($sp) } else { $null }
}
function Get-Text([byte[]]$bytes) { $o = 0; if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $o = 3 }; return $utf8.GetString($bytes, $o, $bytes.Length - $o) }

$base = 'https://www.taikun.it:18843'
$tmp = Join-Path $env:TEMP ('ks-qvbridges-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$e2e = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $e2e.Add($name) } }

# Una richiesta senza cookie e senza redirect: stato, Location, Set-Cookie, intestazioni, dimensione del corpo.
function Invoke-Raw([string]$method, [string]$path, [string]$postData = '') {
    $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt'); $out = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N') + '.html')
    $a = @('--noproxy', '*', '-s', '--max-time', '120', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-D', $hdr, '-o', $out, '-w', '%{http_code}')
    if ($method -eq 'HEAD') { $a += @('-I') }
    elseif ($method -eq 'POST') { $a += @('-X', 'POST', '--data', $postData, '-H', 'Content-Type: application/x-www-form-urlencoded') }
    $a += ($base + $path)
    $code = (& curl.exe @a) -join ''
    $h = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
    $loc = ''; $m = [regex]::Match($h, '(?im)^Location:\s*(\S+)'); if ($m.Success) { $loc = $m.Groups[1].Value }
    # con HEAD curl -I scrive le intestazioni anche nel file del corpo: il corpo non si misura
    $len = if ($method -ne 'HEAD' -and (Test-Path -LiteralPath $out)) { (Get-Item -LiteralPath $out).Length } else { 0 }
    Remove-Item -LiteralPath $hdr, $out -Force -ErrorAction SilentlyContinue
    $st = 0; [void][int]::TryParse($code, [ref]$st)
    return @{ Status = $st; Location = $loc; Cookie = ($h -match '(?im)^Set-Cookie:'); BodyLen = $len; Nosniff = ($h -match '(?im)^X-Content-Type-Options:\s*nosniff'); Headers = $h }
}
function Wait-Site {
    $ok = 0
    for ($i = 0; $i -lt 60; $i++) {
        $st = 0; try { $st = (Invoke-Raw 'GET' '/privacy.aspx').Status } catch { $st = 0 }
        if ($st -eq 200) { $ok++; if ($ok -ge 2) { return } } else { $ok = 0 }
        Start-Sleep -Seconds 3
    }
    throw 'SITE_NOT_BACK'
}
function Write-SiteFile([string]$f, [byte[]]$bytes) {
    $p = Join-Path $SitePath $f
    if ($null -eq $bytes) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } } else { [IO.File]::WriteAllBytes($p, $bytes) }
}
function Deploy-Repo { foreach ($f in $files) { Write-SiteFile $f $repoBytes[$f] }; Start-Sleep -Seconds 3; Wait-Site }
function Restore-Site { foreach ($f in $files) { Write-SiteFile $f $origBytes[$f] }; Start-Sleep -Seconds 3; Wait-Site }
function Set-Mutant([string]$f, [string]$text) { $bom = ($repoBytes[$f].Length -ge 3 -and $repoBytes[$f][0] -eq 0xEF); [IO.File]::WriteAllText((Join-Path $SitePath $f), $text, (New-Object Text.UTF8Encoding($bom))); Start-Sleep -Seconds 3; Wait-Site }

$catalog = '/articoli.aspx'
$changePage = '/password.aspx'
$orders = '/documenti.aspx?t=4'
$dirty = @('?x=%3Cscript%3E', '?x=%3Ca', '?x=%26%23')
$dirtyBody = @('x=%3Cscript%3E', 'x=%3Ca', 'x=%26%23')
# (pagina, metodo, query, corpo POST, stato atteso, Location attesa)
$cases = New-Object Collections.Generic.List[object]
foreach ($p in @(@('search_complete.aspx', 301, 303, $catalog), @('cambiapassword.aspx', 302, 302, $changePage), @('pay_your_orders.aspx', 302, 302, $orders))) {
    $cases.Add(@($p[0], 'GET', '', '', $p[1], $p[3]))
    $cases.Add(@($p[0], 'HEAD', '', '', $p[1], $p[3]))
    $cases.Add(@($p[0], 'POST', '', 'a=1', $p[2], $p[3]))
    foreach ($q in $dirty) { $cases.Add(@($p[0], 'GET', $q, '', $p[1], $p[3])) }
    $cases.Add(@($p[0], 'HEAD', $dirty[0], '', $p[1], $p[3]))
    foreach ($b in $dirtyBody) { $cases.Add(@($p[0], 'POST', '', $b, $p[2], $p[3])) }
    $cases.Add(@($p[0], 'POST', $dirty[0], $dirtyBody[0], $p[2], $p[3]))
}
# Esito di un caso: stato e Location attesi, nessun cookie, corpo vuoto, nosniff; pay_your_orders anche no-store e noindex.
function Test-Case($c) {
    $r = Invoke-Raw $c[1] ('/' + $c[0] + $c[2]) $c[3]
    $ok = ($r.Status -eq $c[4]) -and ($r.Location -ceq $c[5]) -and (-not $r.Cookie) -and ($r.BodyLen -eq 0) -and $r.Nosniff
    if ($c[0] -eq 'pay_your_orders.aspx') {
        $ok = $ok -and ($r.Headers -match '(?im)^Cache-Control:[^\r\n]*no-store') -and ($r.Headers -match '(?im)^X-Robots-Tag:\s*noindex, nofollow')
    }
    return @{ Ok = $ok; R = $r }
}
function Run-Cases {
    $bad = 0
    foreach ($c in $cases) {
        $x = Test-Case $c; $r = $x.R
        if (-not $x.Ok) { $bad++ }
        Check $x.Ok ($c[0] + ' ' + $c[1] + ' ' + $c[2] + ' [' + $c[3] + '] -> ' + $c[4] + ' ' + $c[5] + ' (visto ' + $r.Status + ' ' + $r.Location + $(if ($r.Cookie) { ' COOKIE' } else { '' }) + $(if (-not $r.Nosniff) { ' SENZA-NOSNIFF' } else { '' }) + ' corpo=' + $r.BodyLen + ')')
    }
    return $bad
}

# Sorgente: solo il codice, senza commenti.
function Get-Code([string]$text) { return (($text -split "`n" | Where-Object { $_ -notmatch "^\s*'" }) -join "`n") }
function Test-BridgeCode([string]$code) {
    if ($code -notmatch 'Public Overrides Sub ProcessRequest\(ByVal context As HttpContext\)') { return 'senza ProcessRequest' }
    if ($code -match 'MyBase\.ProcessRequest' -or $code -match 'Handles Me\.' -or $code -match 'Overrides Sub On[A-Z]') { return 'ciclo della pagina' }
    if ($code -match '(?i)\bRequest\s*\.\s*(QueryString|Form|Params|Cookies|Url|RawUrl|UrlReferrer|Unvalidated)\b' -or $code -match '(?i)\bRequest\s*\(') { return 'legge la richiesta' }
    if ($code -match '(?i)\bSession\b' -or $code -match '(?i)Response\.Redirect') { return 'sessione o Response.Redirect' }
    return ''
}
function Test-UnvalidatedReads([string]$code) {
    if ($code -match '\bRequest\.(QueryString|Form)\b') { return 'lettura convalidata' }
    return ''
}
$consentCode = Get-Code ([IO.File]::ReadAllText((Join-Path $root 'consent.aspx.vb'), $utf8))
$feedCode = Get-Code ([IO.File]::ReadAllText((Join-Path $root 'App_Code\KeepStoreFeedService.vb'), $utf8))

$exit = 0
try {
    # --- sorgente ---
    $bridge = Get-Code (Get-Text $repoBytes['App_Code\KeepStoreBridgeRedirect.vb'])
    $catalogClass = [regex]::Match($bridge, '(?s)Public Class KeepStoreCatalogBridgePage.*?End Class').Value
    Check ((Test-BridgeCode $catalogClass) -eq '' -and $catalogClass.Contains('Public Const CatalogPage As String = "articoli.aspx"')) 'S1 classe del catalogo: ProcessRequest senza ciclo, nessuna lettura della richiesta'
    $page = (Get-Text $repoBytes['search_complete.aspx']).Trim()
    Check ($page -ceq '<%@ Page Language="VB" AutoEventWireup="false" EnableViewState="false" EnableSessionState="false" Inherits="KeepStoreCatalogBridgePage" %>') 'S2 search_complete.aspx = sola direttiva senza sessione'
    foreach ($f in @('cambiapassword', 'pay_your_orders')) {
        $t = (Get-Text $repoBytes[$f + '.aspx']).Trim()
        Check ($t -match '^<%@ Page Language="VB" AutoEventWireup="false" EnableViewState="false" EnableSessionState="false" CodeFile="' + $f + '\.aspx\.vb" Inherits="' + $f + '" %>' -and $t -notmatch 'MasterPageFile' -and $t -notmatch '<asp:') ('S3 ' + $f + '.aspx = direttiva senza master, controlli ne sessione')
        $why = Test-BridgeCode (Get-Code (Get-Text $repoBytes[$f + '.aspx.vb']))
        Check ($why -eq '') ('S4 ' + $f + '.aspx.vb: ProcessRequest senza ciclo ne letture (' + $why + ')')
    }
    Check ((Test-UnvalidatedReads $consentCode) -eq '' -and $consentCode.Contains('context.Request.Unvalidated.QueryString("r")') -and $consentCode.Contains('context.Request.Unvalidated.Form("s")')) 'S5 consent.aspx.vb legge query e modulo senza convalida'
    Check ((Test-UnvalidatedReads $feedCode) -eq '' -and $feedCode.Contains('context.Request.Unvalidated.QueryString("c")') -and $feedCode.Contains('context.Request.Unvalidated.QueryString("anteprima")')) 'S6 KeepStoreFeedService legge la query senza convalida'
    # mutanti sul sorgente (testo): devono essere riconosciuti
    $srcMut = 0
    foreach ($m in @(
            @('S5', $consentCode, 'context.Request.Unvalidated.Form("s")', 'context.Request.Form("s")'),
            @('S5', $consentCode, 'context.Request.Unvalidated.QueryString("r")', 'context.Request.QueryString("r")'),
            @('S5', $consentCode, 'context.Request.Unvalidated.Form.GetValues("a")', 'context.Request.Form.GetValues("a")'),
            @('S6', $feedCode, 'context.Request.Unvalidated.QueryString("anteprima")', 'context.Request.QueryString("anteprima")'))) {
        if (-not $m[1].Contains($m[2])) { Check $false ('mutante sorgente ' + $m[2] + ': testo non trovato'); continue }
        if ((Test-UnvalidatedReads ($m[1].Replace($m[2], $m[3]))) -ne '') { $srcMut++ } else { Check $false ('mutante sorgente ' + $m[3] + ' non riconosciuto') }
    }
    $catMut = $catalogClass.Replace('Public Overrides Sub ProcessRequest(ByVal context As HttpContext)', ('Public Overrides Sub ProcessRequest(ByVal context As HttpContext)' + "`n" + 'MyBase.ProcessRequest(context)'))
    if ((Test-BridgeCode $catMut) -ne '') { $srcMut++ } else { Check $false 'mutante sorgente MyBase non riconosciuto' }
    Check ($srcMut -eq 5) ('S7 mutanti sul sorgente riconosciuti ' + $srcMut + '/5')

    # --- HTTP ---
    Deploy-Repo
    $null = Run-Cases
    $chain = Invoke-Raw 'GET' $changePage
    Check ($chain.Status -eq 302 -and $chain.Location -match '/accessonegato\.aspx$') ('C1 catena anonima: /password.aspx -> /accessonegato.aspx (visto ' + $chain.Status + ' ' + $chain.Location + ')')
    if ($e2e.Count -gt 0) { $exit = 1 }
    if (-not $SkipMutants -and $exit -eq 0) {
        $mutants = [ordered]@{
            'M01_CATALOG_PAGE_CYCLE'  = @{ File = 'App_Code\KeepStoreBridgeRedirect.vb'; From = '        Dim target As String = KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, CatalogPage)'; To = ('        MyBase.ProcessRequest(context)' + "`r`n" + '        Dim target As String = KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, CatalogPage)') }
            'M02_CATALOG_QUERY_FORWARDED' = @{ File = 'App_Code\KeepStoreBridgeRedirect.vb'; From = 'KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, CatalogPage)'; To = 'KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, CatalogPage) & context.Request.Url.Query' }
            'M03_POST_302'            = @{ File = 'App_Code\KeepStoreBridgeRedirect.vb'; From = 'Return If(permanent, 301, 303)'; To = 'Return If(permanent, 301, 302)' }
            'M04_ORDERS_PAGE_CYCLE'   = @{ File = 'pay_your_orders.aspx.vb'; From = 'Public Overrides Sub ProcessRequest(ByVal context As HttpContext)'; To = ('Public Overrides Sub ProcessRequest(ByVal context As HttpContext)' + "`n" + '        MyBase.ProcessRequest(context)') }
            'M05_ORDERS_STORE'        = @{ File = 'pay_your_orders.aspx.vb'; From = 'context.Response.Cache.SetNoStore()'; To = '' }
            'M06_PASSWORD_SESSION'    = @{ File = 'cambiapassword.aspx.vb'; From = 'KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, "password.aspx")'; To = 'KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, If(context.Session Is Nothing OrElse context.Session("LoginId") Is Nothing, "accessonegato.aspx", "password.aspx"))' }
            'M07_PASSWORD_QUERY'      = @{ File = 'cambiapassword.aspx.vb'; From = 'KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, "password.aspx")'; To = 'KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, "password.aspx") & context.Request.Url.Query' }
        }
        $killed = 0; $total = 0
        foreach ($id in $mutants.Keys) {
            if ($MutantFilter -ne '' -and $id -notmatch $MutantFilter) { continue }
            $total++; $mu = $mutants[$id]
            $src = Get-Text $repoBytes[$mu.File]
            if (-not $src.Contains($mu.From)) { Write-Host ('  FAIL ' + $id + ': punto di mutazione non trovato'); $exit = 1; continue }
            try {
                Set-Mutant $mu.File ($src.Replace($mu.From, $mu.To))
                # Ucciso solo se il sito risponde (nessuno stato 0) e il caso di controllo su un ALTRO ponte resta corretto.
                $control = if ($mu.File -like 'pay_your_orders*') { @('search_complete.aspx', 'GET', '', '', 301, $catalog) } else { @('pay_your_orders.aspx', 'GET', '', '', 302, $orders) }
                $bad = 0; $zero = 0
                foreach ($c in $cases) {
                    $x = Test-Case $c
                    if ($x.R.Status -eq 0) { $zero++ }
                    if (-not $x.Ok) { $bad++ }
                }
                $controlOk = (Test-Case $control).Ok
                if ($bad -gt 0 -and $zero -eq 0 -and $controlOk) { $killed++; Write-Host ('  ok   mutante ' + $id + ' ucciso (' + $bad + ' casi diversi)') }
                else { Write-Host ('  FAIL mutante ' + $id + ' non ucciso in modo valido (diversi ' + $bad + ', stato 0: ' + $zero + ', controllo ' + $controlOk + ')'); $exit = 1 }
            } finally { Deploy-Repo }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $total)
    }
} catch {
    Write-Host ('  FAIL ' + $_.Exception.Message); $exit = 1
} finally {
    try { Restore-Site } catch { Write-Host ('  ATTENZIONE: ripristino del sito non riuscito: ' + $_.Exception.Message); $exit = 1 }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($e2e.Count -gt 0) { $exit = 1 }
if ($exit -eq 0) { Write-Host 'QUERY_VALIDATION_BRIDGES PASS' } else { Write-Host 'QUERY_VALIDATION_BRIDGES FAIL' }
exit $exit
