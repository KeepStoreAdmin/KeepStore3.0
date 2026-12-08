[CmdletBinding()]
param([string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# COOKIE-VALIDATION-SITE-1A. Un cookie con un valore che la convalida di ASP.NET rifiuta (`<script>`, `&#`, anche di un altro sito sullo stesso
# dominio) mandava a InternalError.htm ogni pagina con sessione (modalita 4.0: SessionIDManager legge Request.Cookies e la convalida guarda
# tutta la raccolta). Ora KeepStoreRequestCookieFilter, chiamato in Application_BeginRequest subito dopo DemandRequestReady e prima di IsLocal,
# toglie quei cookie dalla raccolta vera (HttpRequest.EnsureCookies). Prova sul LAB (https, 127.0.0.1, porta 18843) con la guardia comune:
#  S  sorgente: chiamata al posto giusto, sorgente Cookies, NUL tolti, riflessione con ripiego;
#  A  visitatore con il cookie sporco: pagine complete, ponti che rinviano dopo una scrittura in sessione;
#  P  utente PROVA: cookie sporco (prima e dopo, anche a piu valori) gia nel jar, accesso (POST con anti-CSRF) e pagina riservata senza nuova sessione;
#  M  mutanti scritti sul sito e poi tolti: m1 senza chiamata, m2 sorgente Headers, m3 chiamata dopo IsLocal (pagine in errore con la firma
#     ValidateCookieCollection nel registro eventi), m4 raccolta svuotata (PROVA non resta collegato).
# Mai valori di cookie o password in output. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($SitePath -notmatch '^C:\\Temp\\KeepStoreRegOrderLab-[0-9]+\\site$') { Write-Host 'COOKIE_VALIDATION_SITE FAIL: il sito di prova deve essere quello del LAB'; exit 1 }
$files = @('Global.asax', 'App_Code\KeepStoreRequestCookieFilter.vb')

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')

# --- S. sorgente ---
$global = [IO.File]::ReadAllText((Join-Path $root 'Global.asax'), $utf8)
$filter = [IO.File]::ReadAllText((Join-Path $root 'App_Code\KeepStoreRequestCookieFilter.vb'), $utf8)
$iDemand = $global.IndexOf('KeepStoreTestIsolation.DemandRequestReady(Context)')
$iCall = $global.IndexOf('KeepStoreRequestCookieFilter.RemoveRejectedCookies(Context)')
$iLocal = $global.IndexOf('If Request.IsLocal Then Exit Sub')
Check ($iDemand -ge 0 -and $iCall -gt $iDemand -and $iLocal -gt $iCall -and $global.IndexOf('Try', $iDemand) -gt $iCall) 'S1 Global: filtro subito dopo DemandRequestReady, prima del Try e di IsLocal'
Check ($filter -match 'RequestValidationSource\.Cookies' -and $filter -notmatch 'RequestValidationSource\.(Headers|QueryString|Form)') 'S2 il validatore riceve la sorgente Cookies'
Check ($filter -match 'Replace\(ChrW\(0\), String\.Empty\)' -and $filter -match 'String\.IsNullOrEmpty\(value\)') 'S3 NUL tolti e valori vuoti mai rifiutati, come ValidateString'
$filterCode = (@($filter -split "`r?`n" | Where-Object { $_.TrimStart() -notmatch "^'" }) -join "`n")
Check ($filterCode -match '"EnsureCookies"' -and $filterCode -match 'Return -1' -and $filterCode -notmatch '\.Unvalidated\b') 'S4 raccolta vera con ripiego, mai la copia Unvalidated'

if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { Write-Host 'COOKIE_VALIDATION_SITE FAIL: sito LAB non disponibile o non allineato'; Close-LabSite; exit 1 }

$repoBytes = @{}; $origBytes = @{}
foreach ($f in $files) {
    $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f))
    $sp = Join-Path $SitePath $f
    $origBytes[$f] = if (Test-Path -LiteralPath $sp) { [IO.File]::ReadAllBytes($sp) } else { $null }
}
function Wait-Site {
    $ok = 0
    for ($i = 0; $i -lt 60; $i++) {
        $st = (& curl.exe --noproxy '*' -s -o NUL -w '%{http_code}' --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' ($base + '/search_complete.aspx')) -join ''
        if ($st -eq '301') { $ok++; if ($ok -ge 2) { return } } else { $ok = 0 }
        Start-Sleep -Seconds 3
    }
    throw 'SITE_NOT_BACK'
}
function Write-SiteFiles([hashtable]$set) {
    foreach ($f in $files) {
        $p = Join-Path $SitePath $f
        if ($null -eq $set[$f]) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } } else { [IO.File]::WriteAllBytes($p, $set[$f]) }
    }
    Start-Sleep -Seconds 3; Wait-Site
}
function Mutate([byte[]]$bytes, [string]$old, [string]$new, [string]$code) {
    $t = $utf8.GetString($bytes)
    if (-not $t.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    $pre = New-Object byte[] 0
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $pre = [byte[]](0xEF, 0xBB, 0xBF); $t = $utf8.GetString($bytes, 3, $bytes.Length - 3) }
    return [byte[]]($pre + $utf8.GetBytes($t.Replace($old, $new)))
}
# Cookie aggiunto al jar di curl (stesso host, percorso /, https). Il valore non va mai in output.
function Add-JarCookie([string]$jar, [string]$name, [string]$value, [switch]$First) {
    $line = 'www.taikun.it' + "`t" + 'FALSE' + "`t" + '/' + "`t" + 'TRUE' + "`t" + '0' + "`t" + $name + "`t" + $value
    $lines = New-Object Collections.Generic.List[string]
    if (Test-Path -LiteralPath $jar) { foreach ($l in [IO.File]::ReadAllLines($jar)) { $lines.Add($l) } }
    if ($First) { $lines.Insert(0, $line) } else { $lines.Add($line) }
    [IO.File]::WriteAllLines($jar, $lines.ToArray())
}
function Test-FullPage($r) { return ($r.Status -eq 200 -and $r.Location -notmatch 'InternalError' -and $r.Body -match '</html>' -and $r.Body -notmatch 'Server Error in') }
# Visitatore anonimo con il cookie sporco: numero di pagine che non arrivano complete.
function Get-AnonymousBad([string]$tag) {
    $jar = Join-Path $tmp ('anon-' + $tag + '.txt')
    Add-JarCookie $jar 'ksprobe' '<script>'
    $bad = 0
    foreach ($p in @('/', '/articolo.aspx?id=18503', '/privacy.aspx', '/login.aspx', '/carrello.aspx')) {
        if (-not (Test-FullPage (Invoke-Http $p $jar))) { $bad++ }
    }
    return $bad
}
function Get-SignatureEvents([datetime]$since) {
    $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1309; StartTime = $since } -ErrorAction SilentlyContinue |
            Where-Object { $_.ProviderName -like 'ASP.NET*' -and $_.Message -match 'ValidateCookieCollection' -and $_.Message -match [regex]::Escape($SitePath) })
    return $ev.Count
}
# PROVA collegato con i cookie sporchi gia nel jar: accesso riuscito e pagina riservata senza rinvio e senza nuova sessione.
function Test-ProvaWithDirty([string]$tag) {
    $jar = Join-Path $tmp ('prova-' + $tag + '.txt')
    Add-JarCookie $jar 'ksfirst' '<script>' -First
    Add-JarCookie $jar 'ksmulti' 'a=1&b=<b>'
    Add-JarCookie $jar 'ksent' '&#106;x'
    $login = Invoke-Login $jar $false
    $loginOk = ($login.Status -eq 302 -and $login.Location -notmatch '(?i)InternalError|login\.aspx')
    Add-JarCookie $jar 'kslast' '<img src=x>'
    $doc = Invoke-Http '/documenti.aspx?t=4' $jar
    $sessionName = Get-SessionCookieName
    $newSession = ($sessionName -ne '' -and (Get-SetCookie $doc.Headers $sessionName).Found)
    return [pscustomobject]@{ LoginOk = $loginOk; DocOk = (Test-FullPage $doc); NewSession = $newSession; LoginStatus = $login.Status; DocStatus = $doc.Status; DocLoc = $doc.Location }
}

$exit = 0
try {
    Write-SiteFiles $repoBytes
    # --- A. visitatore con il cookie sporco ---
    $badA = Get-AnonymousBad 'a'
    Check ($badA -eq 0) ('A1 visitatore con cookie sporco: pagine complete (' + (5 - $badA) + '/5)')
    $jarB = Join-Path $tmp 'bridge.txt'
    $null = Invoke-Http '/privacy.aspx' $jarB
    $null = Invoke-Http '/carrello.aspx' $jarB
    Add-JarCookie $jarB 'ksprobe' '<script>'
    $b1 = Invoke-Http '/promo_in_scadenza.aspx' $jarB
    $b2 = Invoke-Http '/search_complete.aspx' $jarB
    Check ($b1.Status -eq 301 -and $b1.Location -match 'articoli\.aspx' -and $b2.Status -eq 301 -and $b2.Location -match 'articoli\.aspx') ('A2 ponti dopo una sessione usata, con cookie sporco: 301 (' + $b1.Status + ', ' + $b2.Status + ')')
    # --- P. utente PROVA ---
    $p = Test-ProvaWithDirty 'p'
    Check ($p.LoginOk) ('P1 accesso di PROVA con cookie sporchi nel jar (POST con anti-CSRF): ' + $p.LoginStatus)
    Check ($p.DocOk -and -not $p.NewSession) ('P2 pagina riservata 200 senza nuova sessione (' + $p.DocStatus + ' ' + $p.DocLoc + ', nuova sessione: ' + $p.NewSession + ')')

    # --- M. mutanti ---
    $mutants = @(
        @{ Code = 'm1 senza chiamata'; Set = @{ 'Global.asax' = (Mutate $repoBytes['Global.asax'] '    KeepStoreRequestCookieFilter.RemoveRejectedCookies(Context)' "    ' tolto" 'm1') }; Kind = 'error' },
        @{ Code = 'm2 sorgente Headers'; Set = @{ 'App_Code\KeepStoreRequestCookieFilter.vb' = (Mutate $repoBytes['App_Code\KeepStoreRequestCookieFilter.vb'] 'RequestValidationSource.Cookies, name' 'RequestValidationSource.Headers, name' 'm2') }; Kind = 'error' },
        @{ Code = 'm3 chiamata dopo IsLocal'; Set = @{ 'Global.asax' = (Mutate (Mutate $repoBytes['Global.asax'] '    KeepStoreRequestCookieFilter.RemoveRejectedCookies(Context)' "    ' spostato" 'm3a') '        If Request.IsLocal Then Exit Sub' "        If Request.IsLocal Then Exit Sub`r`n        KeepStoreRequestCookieFilter.RemoveRejectedCookies(Context)" 'm3b') }; Kind = 'error' },
        @{ Code = 'm4 raccolta svuotata'; Set = @{ 'App_Code\KeepStoreRequestCookieFilter.vb' = (Mutate $repoBytes['App_Code\KeepStoreRequestCookieFilter.vb'] 'If IsRejected(context, cookie.Name, cookie.Value) Then rejected.Add' 'If True Then rejected.Add' 'm4') }; Kind = 'session' }
    )
    foreach ($m in $mutants) {
        $set = @{}; foreach ($f in $files) { $set[$f] = $repoBytes[$f] }
        foreach ($k in $m.Set.Keys) { $set[$k] = $m.Set[$k] }
        $t0 = (Get-Date).AddSeconds(-2)
        Write-SiteFiles $set
        if ($m.Kind -eq 'error') {
            $bad = Get-AnonymousBad ('m' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
            Start-Sleep -Seconds 2
            $sig = Get-SignatureEvents $t0
            if ($bad -ge 1 -and $sig -ge 1) { Write-Host ('  ok   mutante ' + $m.Code + ' ucciso (' + $bad + ' pagine in errore, ' + $sig + ' eventi ValidateCookieCollection)') } else { Write-Host ('  FAIL mutante ' + $m.Code + ' sopravvissuto (' + $bad + ', ' + $sig + ')'); $exit = 1 }
        } else {
            $q = Test-ProvaWithDirty ('m' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
            if (-not ($q.LoginOk -and $q.DocOk)) { Write-Host ('  ok   mutante ' + $m.Code + ' ucciso (accesso ' + $q.LoginStatus + ', pagina ' + $q.DocStatus + ')') } else { Write-Host ('  FAIL mutante ' + $m.Code + ' sopravvissuto'); $exit = 1 }
        }
    }
    Write-SiteFiles $repoBytes
    Check ((Get-AnonymousBad 'z') -eq 0) 'Z1 codice del task rimesso: pagine di nuovo complete'
} catch {
    Write-Host ('  FAIL ' + $_.Exception.Message); $exit = 1
} finally {
    try { Write-SiteFiles $origBytes } catch { Write-Host ('  ATTENZIONE: ripristino del sito non riuscito: ' + $_.Exception.Message); $exit = 1 }
    Close-LabSite
}
if ($e2e.Count -gt 0) { $exit = 1 }
if ($exit -eq 0) { Write-Host 'COOKIE_VALIDATION_SITE PASS' } else { Write-Host 'COOKIE_VALIDATION_SITE FAIL' }
exit $exit
