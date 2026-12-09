[CmdletBinding()]
param([string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# LOGOUT-QUERY-VALIDATION-1A. Con una query che la convalida di ASP.NET rifiuta (`<script>`, `&#`) logout.aspx andava alla pagina di errore
# prima di PreInit: l'uscita non partiva e l'utente restava collegato (dispositivo ricordato compreso). Ora logout.aspx.vb sostituisce
# ProcessRequest: con una query rinvia con 303 a logout.aspx senza query ed esce subito (dispositivo ricordato, sessione, no-store); senza
# query il ciclo della pagina resta quello di prima. Prova sul LAB (https, 127.0.0.1, porta 18843) con la guardia comune:
#  S  sorgente;
#  U  PROVA collegato (con e senza "Resta collegato"), uscita con query sporche e pulite in GET, HEAD e POST: 303 senza corpo verso
#     logout.aspx, no-store, noindex, cookie del dispositivo cancellato sul 303 e non piu valido (rigiocato da solo in un jar nuovo, dopo un
#     controllo positivo prima dell'uscita), utente uscito (302 ad accessonegato); uscita senza query: 200 con il messaggio;
#  V  visitatore anonimo con query sporca: 303 e poi la pagina;
#  M  mutanti scritti sul sito e poi tolti: m1 file della base, m2 rinvio senza uscita, m3 senza sessione, m4 senza dispositivo,
#     m5 senza no-store. Un accesso preliminare fallito o un esito inatteso e un errore, mai un mutante ucciso.
# Mai valori di cookie o password in output. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($SitePath -notmatch '^C:\\Temp\\KeepStoreRegOrderLab-[0-9]+\\site$') { Write-Host 'LOGOUT_QUERY_VALIDATION FAIL: il sito di prova deve essere quello del LAB'; exit 1 }
$files = @('logout.aspx.vb')
$stayName = '__Host-KeepStoreStay'
$baseSha = '216c8e3768a408d9dbeba5ebe08599e3516d854e'

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')

# --- S. sorgente ---
$code = [IO.File]::ReadAllText((Join-Path $root 'logout.aspx.vb'), $utf8)
Check ($code.IndexOf('Public Overrides Sub ProcessRequest(') -ge 0) 'S1 logout.aspx.vb sostituisce ProcessRequest'
Check (($code -match 'Url\.Query' -or $code -match 'Unvalidated') -and $code -notmatch 'Request\.QueryString' -and $code -notmatch 'Request\.Params') 'S2 la query si guarda senza convalida'
Check ($code -match 'KeepStoreStaySignedInWeb\.SignOut\(context\)' -and $code -match 'Session\.Abandon\(\)' -and $code -match 'MyBase\.ProcessRequest\(context\)') 'S3 uscita completa e ciclo della pagina senza query'
Check ($code -match 'KeepStoreBridgeRedirect\.Send\(context, 303,' -and $code -match 'SetNoStore\(\)') 'S4 rinvio 303 con la classe comune dei ponti e no-store'

$baseBytes = $null
$gitShow = & git -C $root show ($baseSha + ':logout.aspx.vb') 2>$null
if ($LASTEXITCODE -eq 0) { $baseBytes = [byte[]]([byte[]](0xEF, 0xBB, 0xBF) + $utf8.GetBytes((($gitShow -join "`r`n") + "`r`n"))) }
Check ($null -ne $baseBytes) 'S5 file della base letto da Git per il mutante m1'

if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { Write-Host 'LOGOUT_QUERY_VALIDATION FAIL: sito LAB non disponibile o non allineato'; Close-LabSite; exit 1 }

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
function Mutate([byte[]]$bytes, [string]$old, [string]$new, [string]$tag) {
    $pre = New-Object byte[] 0; $t = $utf8.GetString($bytes)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $pre = [byte[]](0xEF, 0xBB, 0xBF); $t = $utf8.GetString($bytes, 3, $bytes.Length - 3) }
    if (-not $t.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $tag) }
    return [byte[]]($pre + $utf8.GetBytes($t.Replace($old, $new)))
}
function New-Jar { return (Join-Path $tmp ('j' + [Guid]::NewGuid().ToString('N') + '.txt')) }
# Stato dell'accesso: 'in' (200 senza rinvio), 'out' (302 ad accessonegato); ogni altro esito e un errore della prova.
function Get-AuthState([string]$jar) {
    $r = Invoke-Http '/documenti.aspx?t=4' $jar
    # Il ripristino del dispositivo ricordato rinvia una volta alla stessa pagina (cookie di passaggio): si segue una sola volta.
    if ($r.Status -eq 302 -and $r.Location -match '^(https://www\.taikun\.it:18843)?/documenti\.aspx\?t=4$') { $r = Invoke-Http '/documenti.aspx?t=4' $jar }
    if ($r.Status -eq 200 -and $r.Location -eq '') { return 'in' }
    if ($r.Status -eq 302 -and $r.Location -match '^(https://www\.taikun\.it:18843)?/accessonegato\.aspx') { return 'out' }
    throw ('ESITO_INATTESO documenti ' + $r.Status + ' ' + $r.Location)
}
function New-StayJar([string]$value) {
    $rj = New-Jar
    $line = 'www.taikun.it' + "`t" + 'FALSE' + "`t" + '/' + "`t" + 'TRUE' + "`t" + '0' + "`t" + $stayName + "`t" + $value
    [IO.File]::WriteAllLines($rj, [string[]]@($line))
    return $rj
}
# Uscita con HEAD: curl -I, stesso jar, nessun rinvio seguito.
function Invoke-Head([string]$path, [string]$jar) {
    $h = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt')
    $null = & curl.exe --noproxy '*' -k -s -I -D $h -o NUL -b $jar -c $jar --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' ($base + $path)
    $hd = [IO.File]::ReadAllText($h)
    $st = 0; $m = [regex]::Match($hd, '^HTTP/\S+\s+(\d+)'); if ($m.Success) { $st = [int]$m.Groups[1].Value }
    $loc = ''; $m = [regex]::Match($hd, '(?im)^Location:\s*(\S+)'); if ($m.Success) { $loc = $m.Groups[1].Value }
    return [pscustomobject]@{ Status = $st; Location = $loc; Headers = $hd; Body = '' }
}
# Un'uscita con la query e il metodo indicati. Un accesso preliminare che non riesce e un errore della prova.
function Invoke-LogoutCase([string]$query, [bool]$stay, [string]$method = 'GET') {
    $jar = New-Jar
    $null = Invoke-Login $jar $stay
    if ((Get-AuthState $jar) -ne 'in') { throw 'PRECONDIZIONE accesso preliminare non riuscito' }
    $stayValue = Get-JarValue $jar $stayName
    if ($stay) {
        if ($stayValue -eq '') { throw 'PRECONDIZIONE cookie del dispositivo assente' }
        if ((Get-AuthState (New-StayJar $stayValue)) -ne 'in') { throw 'PRECONDIZIONE dispositivo non valido prima dell uscita' }
    }
    $path = '/logout.aspx' + $query
    if ($method -eq 'HEAD') { $lo = Invoke-Head $path $jar }
    elseif ($method -eq 'POST') {
        $bf = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N') + '.txt'); [IO.File]::WriteAllText($bf, 'a=1')
        try { $lo = Invoke-Http $path $jar $bf '/logout.aspx' } finally { Remove-Item -LiteralPath $bf -Force -ErrorAction SilentlyContinue }
    } else { $lo = Invoke-Http $path $jar }
    $staySet = Get-SetCookie $lo.Headers $stayName
    $after = Get-AuthState $jar
    $replay = 'out'; if ($stay) { $replay = Get-AuthState (New-StayJar $stayValue) }
    return [pscustomobject]@{ Status = $lo.Status; Location = $lo.Location; Body = $lo.Body; Headers = $lo.Headers
        StayCleared = ($staySet.Found -and $staySet.Empty); NoStore = ($lo.Headers -match '(?im)^Cache-Control:[^\r\n]*no-store')
        NoIndex = ($lo.Headers -match '(?im)^X-Robots-Tag:[^\r\n]*noindex'); After = $after; Replay = $replay; Jar = $jar }
}
function Test-Redirect($c) { return ($c.Status -eq 303 -and $c.Location -match '^(https://www\.taikun\.it:18843)?/logout\.aspx$' -and $c.Body.Trim() -eq '') }
# Esito completo di un caso con query: rinvio, intestazioni, utente uscito, dispositivo non piu valido.
function Test-Case($c, [bool]$stay) {
    $ok = (Test-Redirect $c) -and $c.NoStore -and $c.NoIndex -and $c.After -eq 'out' -and $c.Replay -eq 'out'
    if ($stay) { $ok = $ok -and $c.StayCleared }
    return $ok
}
function Get-Describe($c) { return ($c.Status.ToString() + ' ' + $c.Location + ', no-store ' + $c.NoStore + ', noindex ' + $c.NoIndex + ', cookie tolto ' + $c.StayCleared + ', dopo ' + $c.After + ', dispositivo ' + $c.Replay) }

$exit = 0
try {
    Write-SiteFiles $repoBytes
    # --- U. PROVA ---
    foreach ($q in @('?x=%3Cscript%3E', '?x=%26%23106;', '?x=1', '?redirect=lista_coupon.aspx')) {
        foreach ($stay in @($false, $true)) {
            $c = Invoke-LogoutCase $q $stay
            Check (Test-Case $c $stay) ('U1 GET ' + $q + ', resta collegato ' + $stay + ': ' + (Get-Describe $c))
            $page = Invoke-Http '/logout.aspx' $c.Jar
            Check ($page.Status -eq 200 -and $page.Body -match 'Hai effettuato l.uscita' -and $page.Body -match '</html>') ('U2 pagina pulita dopo il rinvio: ' + $page.Status)
        }
    }
    foreach ($method in @('HEAD', 'POST')) {
        $c = Invoke-LogoutCase '?x=%3Cscript%3E' $true $method
        Check (Test-Case $c $true) ('U3 ' + $method + ' con query sporca: ' + (Get-Describe $c))
    }
    foreach ($stay in @($false, $true)) {
        $c = Invoke-LogoutCase '' $stay
        Check ($c.Status -eq 200 -and $c.Body -match 'Hai effettuato l.uscita' -and $c.After -eq 'out' -and $c.Replay -eq 'out') ('U4 uscita senza query come prima, resta collegato ' + $stay + ': ' + $c.Status + ', dopo ' + $c.After)
    }
    # --- V. visitatore ---
    $vj = New-Jar
    $v1 = Invoke-Http '/logout.aspx?x=%3Cscript%3E' $vj
    $v2 = Invoke-Http '/logout.aspx' $vj
    Check ((Test-Redirect $v1) -and $v2.Status -eq 200 -and $v2.Body -match 'Hai effettuato l.uscita') ('V1 visitatore con query sporca: ' + $v1.Status + ' poi ' + $v2.Status)

    # --- M. mutanti: ognuno deve far fallire almeno un caso con query sporca, per la causa del mutante ---
    $mutants = @(
        @{ Code = 'm1 file della base'; Bytes = $baseBytes; Need = 'redirect' },
        @{ Code = 'm2 rinvio senza uscita'; Bytes = (Mutate $repoBytes['logout.aspx.vb'] '            SignOutNow(context)' "            ' tolto" 'm2'); Need = 'compiled' },
        @{ Code = 'm3 senza sessione'; Bytes = (Mutate $repoBytes['logout.aspx.vb'] "                session.Clear()`r`n                session.Abandon()" "                ' tolto" 'm3'); Need = 'compiled' },
        @{ Code = 'm4 senza dispositivo'; Bytes = (Mutate $repoBytes['logout.aspx.vb'] '        KeepStoreStaySignedInWeb.SignOut(context)' "        ' tolto" 'm4'); Need = 'compiled' },
        @{ Code = 'm5 senza no-store'; Bytes = (Mutate $repoBytes['logout.aspx.vb'] '            context.Response.Cache.SetNoStore()' "            ' tolto" 'm5'); Need = 'compiled' }
    )
    foreach ($m in $mutants) {
        Write-SiteFiles @{ 'logout.aspx.vb' = $m.Bytes }
        $killed = 0; $wrong = 0
        foreach ($q in @('?x=%3Cscript%3E', '?x=%26%23106;')) { foreach ($stay in @($false, $true)) {
            $c = Invoke-LogoutCase $q $stay
            if (-not (Test-Case $c $stay)) {
                if ($m.Need -eq 'compiled' -and -not (Test-Redirect $c)) { $wrong++ } else { $killed++ }
            }
        } }
        if ($killed -ge 1 -and $wrong -eq 0) { Write-Host ('  ok   mutante ' + $m.Code + ' ucciso (' + $killed + ' casi su 4)') } else { Write-Host ('  FAIL mutante ' + $m.Code + ' (uccisi ' + $killed + ', causa sbagliata ' + $wrong + ')'); $exit = 1 }
    }
    Write-SiteFiles $repoBytes
    $z = Invoke-LogoutCase '?x=%3Cscript%3E' $true
    Check (Test-Case $z $true) 'Z1 codice del task rimesso: uscita completa con la query sporca'
} catch {
    Write-Host ('  FAIL ' + $_.Exception.Message); $exit = 1
} finally {
    try { Write-SiteFiles $origBytes } catch { Write-Host ('  ATTENZIONE: ripristino del sito non riuscito: ' + $_.Exception.Message); $exit = 1 }
    Close-LabSite
}
if ($e2e.Count -gt 0) { $exit = 1 }
if ($exit -eq 0) { Write-Host 'LOGOUT_QUERY_VALIDATION PASS' } else { Write-Host 'LOGOUT_QUERY_VALIDATION FAIL' }
exit $exit
