[CmdletBinding()]
param([switch]$SkipMutants, [switch]$SourceOnly, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [int]$Product = 17189)

# SITE-DB-DOWN-503-1A. A database irraggiungibile ogni pagina risponde 503 con Retry-After e un invito a riprovare, senza noindex, senza
# rinvii e in pochi secondi; robots e mappa del sito restano come sono; al ritorno del database il sito risponde di nuovo da solo.
# Tre prove: (U) la classe dello stato in memoria, con orologio e sonda finti; (P) il sito LAB SENZA riciclo: il guasto e finto, un file-segnale
# letto dalla sola copia LAB della sonda, cosi si prova anche la scadenza; (R) guasto vero: la stringa di connessione del solo sito LAB punta per
# poco a una porta chiusa (web.config rimesso identico, impronta confrontata) e la sonda vera deve vederlo. Nessuna scrittura sul database,
# MySQL mai toccato. File rimessi alla fine. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$files = @('Global.asax', 'App_Code/KeepStoreDatabaseAvailability.vb', 'App_Code/KeepStoreDatabaseAvailabilityState.vb', 'App_Code/StorefrontSeoTenantContext.vb')
foreach ($f in $files) { if (-not (Test-Path -LiteralPath (Join-Path $root $f))) { Write-Host ('SITE_DB_DOWN FAIL: file mancante ' + $f); exit 1 } }
$repoBytes = @{}; foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
function Get-Text([byte[]]$bytes) { $o = 0; if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $o = 3 }; return $utf8.GetString($bytes, $o, $bytes.Length - $o) }
$global = Get-Text $repoBytes['Global.asax']
$avail = Get-Text $repoBytes['App_Code/KeepStoreDatabaseAvailability.vb']
$stateSrc = Get-Text $repoBytes['App_Code/KeepStoreDatabaseAvailabilityState.vb']
$tenantSrc = Get-Text $repoBytes['App_Code/StorefrontSeoTenantContext.vb']

# (A) sorgente: cio che sul LAB (richieste locali) non si vede via HTTP.
$src = 0
function Pin([bool]$ok, [string]$name) { if (-not $ok) { Write-Host ('  FAIL ' + $name); $script:src++ } }
Pin ($global -match '(?s)RemoveRejectedCookies\(Context\)\s*\r?\n(\s*''[^\n]*\r?\n)*\s*If KeepStoreDatabaseAvailability\.TryReject\(Context\) Then Exit Sub') 'A1 il cancello e la prima cosa dopo il filtro dei cookie, anche in locale'
Pin ($global -match '(?s)If tenant Is Nothing Then\s*\r?\n(\s*''[^\n]*\r?\n)*\s*If KeepStoreDatabaseAvailability\.ConfirmDown\(\) Then\s*\r?\n\s*KeepStoreDatabaseAvailability\.WriteUnavailable\(Context\)\s*\r?\n\s*Exit Sub') 'A2 azienda non letta per guasto: 503, non 421'
Pin ($global -match '(?s)If isRead AndAlso Context\.IsCustomErrorEnabled AndAlso Not Response\.HeadersWritten AndAlso KeepStoreDatabaseAvailability\.IsDown\(\) Then') 'A3 Application_Error converte solo le letture e solo se la sonda conferma'
Pin ($avail -match 'builder\.Pooling = False' -and $avail -match 'builder\.ConnectionTimeout = 2UI') 'A4 sonda fuori dal pool, 2 secondi'
Pin ($avail -match 'Return ex\.Number = 1040 OrElse ex\.Number = 1203 OrElse ex\.Number = 1226') 'A5 server pieno ma vivo non e un guasto'
Pin (-not ($avail -match '(?i)http-equiv')) 'A6 nessun aggiornamento automatico della pagina'
Pin ($tenantSrc -match 'DateTime\.UtcNow\.Ticks - _lastGoodTicks < TimeSpan\.TicksPerHour Then Return lastGood') 'A7 ultimo elenco aziende buono, al massimo un''ora'
if ($src -gt 0) { Write-Host 'SITE_DB_DOWN FAIL (sorgente)'; exit 1 }
Write-Host '  ok   A1-A7 sorgente'

# (U) stato in memoria
function Invoke-Unit([string]$source) {
    $fail = New-Object 'Collections.Generic.List[string]'
    $name = 'KsDbState' + [Guid]::NewGuid().ToString('N')
    $type = (Add-Type -Language VisualBasic -TypeDefinition ($source.Replace('KeepStoreDatabaseAvailabilityState', $name)) -PassThru | Where-Object { $_.Name -eq $name })
    $sec = [TimeSpan]::TicksPerSecond
    $script:now = 1000 * $sec; $script:probes = 0; $script:answers = @(); $script:inner = $null; $script:s = $null
    $clock = [Func[long]] { $script:now }
    $probe = [Func[bool]] {
        $i = $script:probes; $script:probes++
        if ($null -ne $script:innerAt -and $script:innerAt -eq $i) { $script:inner = $script:s.IsDown($clock, $probe) }
        if ($i -lt $script:answers.Count) { return [bool]$script:answers[$i] } else { return $true }
    }
    function New-State { $script:s = [Activator]::CreateInstance($type, @([TimeSpan]::FromSeconds(5), [TimeSpan]::FromSeconds(10))); $script:probes = 0; $script:answers = @(); $script:innerAt = $null; $script:inner = $null }
    New-State; $script:answers = @($true)
    if ($script:s.IsDown($clock, $probe) -or $script:probes -ne 1) { $fail.Add('U1 sano: una sonda, su') }
    $script:now += 4 * $sec; $null = $script:s.IsDown($clock, $probe)
    if ($script:probes -ne 1) { $fail.Add('U2 sano: nessuna sonda prima di 5 secondi') }
    $script:now += 2 * $sec; $script:answers = @($true, $false, $false)
    if (-not $script:s.IsDown($clock, $probe) -or $script:probes -ne 3) { $fail.Add('U3 due tentativi falliti: giu') }
    $script:now += 9 * $sec
    if (-not $script:s.IsDown($clock, $probe) -or $script:probes -ne 3) { $fail.Add('U4 giu: respinge per 10 secondi senza sonde') }
    $script:now += 2 * $sec; $script:answers = @($true, $false, $false, $true)
    if ($script:s.IsDown($clock, $probe) -or $script:probes -ne 4) { $fail.Add('U5 alla scadenza una sonda riuscita: su') }
    New-State; $script:answers = @($false, $true)
    if ($script:s.IsDown($clock, $probe) -or $script:probes -ne 2) { $fail.Add('U6 primo tentativo fallito, secondo riuscito: su') }
    $script:s.RequestProbe(); $script:answers = @($false, $true, $false, $false)
    if (-not $script:s.IsDown($clock, $probe) -or $script:probes -ne 4) { $fail.Add('U7 la segnalazione anticipa la sonda') }
    $script:now += 11 * $sec; $script:innerAt = 4; $script:answers = @($false, $true, $false, $false, $false, $false)
    $null = $script:s.IsDown($clock, $probe)
    if ($script:inner -ne $true) { $fail.Add('U8 durante la sonda di ritorno le altre richieste restano respinte') }
    New-State; $script:innerAt = 0; $null = $script:s.IsDown($clock, $probe)
    if ($script:inner -ne $false) { $fail.Add('U9 da sano, durante la sonda le altre richieste passano') }
    return $fail.ToArray()
}
$u = @(Invoke-Unit $stateSrc)
foreach ($f in $u) { Write-Host ('  FAIL ' + $f) }
if ($u.Count -gt 0) { Write-Host 'SITE_DB_DOWN FAIL (stato)'; exit 1 }
Write-Host '  ok   U1-U9 stato in memoria'
$unitSeen = 0
if (-not $SkipMutants) {
    $um = @(
        @('MU1 mai scaduto', 'Interlocked.Exchange(_downUntilTicks, after + _downTicks)', 'Interlocked.Exchange(_downUntilTicks, Long.MaxValue)', 'U5'),
        @('MU2 un solo tentativo', 'alive = probe() OrElse probe()', 'alive = probe()', 'U3'),
        @('MU3 sonda di ritorno non protetta', 'If Interlocked.CompareExchange(_probing, 1, 0) <> 0 Then Return wasDown', 'If Interlocked.CompareExchange(_probing, 1, 0) <> 0 Then Return False', 'U8')
    )
    foreach ($mu in $um) {
        if (-not $stateSrc.Contains($mu[1])) { Write-Host ('  FAIL ' + $mu[0] + ': punto non trovato'); exit 1 }
        $r = @(Invoke-Unit ($stateSrc.Replace($mu[1], $mu[2])))
        if (@($r | Where-Object { $_.StartsWith($mu[3] + ' ') }).Count -eq 0) { Write-Host ('  FAIL ' + $mu[0] + ': atteso ' + $mu[3] + ', avuto: ' + ($r -join ' | ')); exit 1 }
        $unitSeen++
    }
    Write-Host ('  ok   ' + $unitSeen + ' mutazioni dello stato viste')
}
if ($SourceOnly) { Write-Host 'SITE_DB_DOWN SOURCE PASS'; exit 0 }

# (P) e (R) sito LAB
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
$base = 'https://www.taikun.it:18843'
$tmp = Join-Path $env:TEMP ('ks-dbdown-' + [Guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$flag = Join-Path 'C:\Temp' ('ks-db-down-' + [Guid]::NewGuid().ToString('N') + '.flag')
$cfg = Join-Path $SitePath 'web.config'
$cfgBytes = [IO.File]::ReadAllBytes($cfg)
function Get-Sha([byte[]]$b) { return ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($b)) -replace '-', '').ToLowerInvariant() }
function Write-Site([string]$rel, [byte[]]$bytes) { [IO.File]::WriteAllBytes((Join-Path $SitePath $rel), $bytes) }
function Write-SiteText([string]$rel, [string]$text) { $b = $repoBytes[$rel]; $bom = ($b.Length -ge 3 -and $b[0] -eq 0xEF); [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text, (New-Object Text.UTF8Encoding($bom))) }
function Hit([string]$path, [string]$method = 'GET') {
    $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N')); $out = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N'))
    $a = @('--noproxy', '*', '-s', '--max-time', '150', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-D', $hdr, '-o', $out, '-w', '%{http_code}|%{time_total}|%{remote_ip}')
    if ($method -eq 'HEAD') { $a += '-I' } elseif ($method -eq 'POST') { $a += @('-X', 'POST', '--data', 'x=1') }
    $a += ($base + $path)
    $w = ((& curl.exe @a) -join '').Split('|')
    if ($w.Count -lt 3 -or $w[2] -ne '127.0.0.1') { throw ('NOT_LOOPBACK ' + ($w -join '|')) }
    $h = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
    $b = if ($method -ne 'HEAD' -and (Test-Path -LiteralPath $out)) { [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) } else { '' }
    return [pscustomobject]@{ Status = [int]$w[0]; Seconds = [double]::Parse($w[1], [Globalization.CultureInfo]::InvariantCulture); Headers = $h; Body = $b }
}
function Test-Unavailable($r, [string]$what, [string]$kind, $fail) {
    if ($r.Status -ne 503) { $fail.Add($what + ': atteso 503, avuto ' + $r.Status); return }
    if (-not ($r.Headers -match '(?im)^Retry-After:\s*30\s*$')) { $fail.Add($what + ': manca Retry-After 30') }
    if ($r.Headers -match '(?im)^Location:') { $fail.Add($what + ': rinvio') }
    if ($r.Seconds -gt 6) { $fail.Add($what + ': lenta (' + $r.Seconds + ' s)') }
    if ($kind -eq 'index' -and $r.Headers -match '(?im)^X-Robots-Tag:.*noindex') { $fail.Add($what + ': noindex') }
    if ($kind -eq 'json' -and -not ($r.Headers -match '(?im)^Content-Type:\s*application/json' -and $r.Body -match '"code":"service_unavailable"')) { $fail.Add($what + ': corpo JSON atteso') }
    if ($kind -eq 'text' -and -not ($r.Headers -match '(?im)^Content-Type:\s*text/plain')) { $fail.Add($what + ': testo semplice atteso') }
    if ($kind -eq 'post' -and -not ($r.Body -match 'non &egrave; stata eseguita' -and $r.Body -match 'non pagare di nuovo')) { $fail.Add($what + ': avviso del POST atteso') }
    if (($kind -eq 'index' -or $kind -eq 'page') -and -not ($r.Body -match 'Servizio momentaneamente non disponibile' -and $r.Body -match 'Riprova ora')) { $fail.Add($what + ': invito a riprovare atteso') }
    if ($kind -eq 'head' -and $r.Body -ne '') { $fail.Add($what + ': HEAD con corpo') }
}
function Wait-Up([int]$seconds) {
    $end = [DateTime]::UtcNow.AddSeconds($seconds)
    do { $r = Hit '/robots.txt'; $h = Hit '/articoli.aspx'; if ($h.Status -eq 200) { return $true }; Start-Sleep -Seconds 2 } while ([DateTime]::UtcNow -lt $end)
    return $false
}
# Guasto finto senza riciclo: la sola copia LAB della sonda legge un file-segnale.
function Invoke-Phantom([switch]$Short) {
    $fail = New-Object 'Collections.Generic.List[string]'
    if (-not (Wait-Up 180)) { $fail.Add('P00 il sito non risponde 200 prima della prova'); return $fail.ToArray() }
    $robots0 = (Hit '/robots.txt').Status; $map0 = (Hit '/sitemap.xml').Status
    [IO.File]::WriteAllText($flag, 'x')
    try {
        Start-Sleep -Seconds 6
        $null = Hit '/articoli.aspx'
        Test-Unavailable (Hit '/') 'P01 home' 'index' $fail
        Test-Unavailable (Hit '/articoli.aspx') 'P02 catalogo' 'index' $fail
        if (-not $Short) {
            Test-Unavailable (Hit ('/articolo.aspx?id=' + $Product)) 'P03 scheda' 'index' $fail
            Test-Unavailable (Hit '/carrello.aspx') 'P04 carrello' 'page' $fail
            Test-Unavailable (Hit '/login.aspx') 'P05 login' 'page' $fail
            Test-Unavailable (Hit '/myaccount.aspx') 'P06 account' 'page' $fail
            Test-Unavailable (Hit '/search_suggest.aspx?q=ssd') 'P07 suggerimenti' 'json' $fail
            Test-Unavailable (Hit '/cart_quantity_async.aspx' 'POST') 'P08 carrello asincrono' 'json' $fail
            Test-Unavailable (Hit '/catalog-menu.ashx') 'P09 gestore' 'text' $fail
            Test-Unavailable (Hit '/login.aspx' 'POST') 'P10 POST di una pagina' 'post' $fail
            Test-Unavailable (Hit '/' 'HEAD') 'P11 HEAD' 'head' $fail
            if ((Hit '/robots.txt').Status -ne $robots0) { $fail.Add('P12 robots cambiato dal cancello') }
            if ((Hit '/sitemap.xml').Status -ne $map0) { $fail.Add('P13 mappa del sito cambiata dal cancello') }
            if ((Hit '/GenericErrorPage.htm').Status -ne 200) { $fail.Add('P14 file statico non 200') }
        }
    }
    finally { Remove-Item -LiteralPath $flag -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 12
    $back = Hit '/articoli.aspx'
    if ($back.Status -ne 200) { $back = Hit '/articoli.aspx' }
    if ($back.Status -ne 200) { $fail.Add('P15 database tornato: atteso 200, avuto ' + $back.Status) }
    return $fail.ToArray()
}
$hookFrom = '        Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings(ConnectionName)'
$hookTo = '        If IO.File.Exists("' + $flag + '") Then Return False' + "`r`n" + $hookFrom
function Set-LabSources([string]$availText, [string]$stateText, [string]$globalText) {
    Write-SiteText 'App_Code/KeepStoreDatabaseAvailability.vb' ($availText.Replace($hookFrom, $hookTo))
    Write-SiteText 'App_Code/KeepStoreDatabaseAvailabilityState.vb' $stateText
    Write-SiteText 'Global.asax' $globalText
    Start-Sleep -Seconds 5
}

$exit = 0; $seen = 0
try {
    if (-not $avail.Contains($hookFrom)) { throw 'punto del segnale di prova non trovato' }
    Set-LabSources $avail $stateSrc $global
    $r = @(Invoke-Phantom)
    foreach ($f in $r) { Write-Host ('  FAIL ' + $f) }
    if ($r.Count -gt 0) { $exit = 1 } else { Write-Host '  ok   P01-P15 sito LAB, guasto finto senza riciclo' }

    if ($exit -eq 0) {
        # (R) guasto vero: porta chiusa. La sezione e sostituita per intero, senza leggere quella vera.
        $fail = New-Object 'Collections.Generic.List[string]'
        $text = [Text.Encoding]::UTF8.GetString($cfgBytes)
        $rx = New-Object Text.RegularExpressions.Regex('(?s)<connectionStrings\b.*?</connectionStrings>|<connectionStrings\b[^>]*/>')
        if (-not $rx.IsMatch($text)) { throw 'sezione connectionStrings non trovata nel web.config del sito LAB' }
        $fake = '<connectionStrings><add name="EntropicConnectionString" connectionString="Server=127.0.0.1;Port=1;Database=ks_down;Uid=ks_down;Pwd=ks_down;Connection Timeout=3" providerName="MySql.Data.MySqlClient" /></connectionStrings>'
        try {
            [IO.File]::WriteAllText($cfg, $rx.Replace($text, $fake, 1), $utf8)
            Start-Sleep -Seconds 6
            $first = Hit '/articoli.aspx'
            if ($first.Status -ne 503 -or $first.Seconds -gt 20) { $fail.Add('R01 guasto vero, prima richiesta: atteso 503 entro 20 s, avuto ' + $first.Status + ' in ' + $first.Seconds + ' s') }
            Test-Unavailable (Hit '/') 'R02 guasto vero, home' 'index' $fail
            Test-Unavailable (Hit ('/articolo.aspx?id=' + $Product)) 'R03 guasto vero, scheda' 'index' $fail
        }
        finally {
            [IO.File]::WriteAllBytes($cfg, $cfgBytes)
        }
        if ((Get-Sha ([IO.File]::ReadAllBytes($cfg))) -ne (Get-Sha $cfgBytes)) { $fail.Add('R04 web.config non rimesso identico') }
        if (-not (Wait-Up 180)) { $fail.Add('R05 database tornato: il sito non risponde 200') }
        foreach ($f in $fail) { Write-Host ('  FAIL ' + $f) }
        if ($fail.Count -gt 0) { $exit = 1 } else { Write-Host '  ok   R01-R05 guasto vero e ritorno' }
    }

    if ($exit -eq 0 -and -not $SkipMutants) {
        $mutants = @(
            @('M1 sonda che non vede il guasto', 'a', $hookTo, $hookFrom, 'P01'),
            @('M2 noindex sul 503', 'a', '        context.Items(TransientItemKey) = True', '        context.Items(TransientItemKey) = Nothing', 'P01'),
            @('M3 home fuori dal cancello', 'a', 'If path.Length = 0 OrElse path.EndsWith("/", StringComparison.Ordinal) Then Return True', 'If path.Length = 0 OrElse path.EndsWith("/", StringComparison.Ordinal) Then Return False', 'P01'),
            @('M4 guasto che non scade', 's', 'Interlocked.Exchange(_downUntilTicks, after + _downTicks)', 'Interlocked.Exchange(_downUntilTicks, Long.MaxValue)', 'P15'),
            @('M5 cancello tolto', 'g', 'If KeepStoreDatabaseAvailability.TryReject(Context) Then Exit Sub', 'If False Then Exit Sub', 'P01')
        )
        foreach ($mu in $mutants) {
            $a2 = $avail; $s2 = $stateSrc; $g2 = $global
            if ($mu[1] -eq 'a') {
                $probeText = $avail.Replace($hookFrom, $hookTo)
                if (-not $probeText.Contains($mu[2])) { Write-Host ('  FAIL ' + $mu[0] + ': punto non trovato'); $exit = 1; break }
                Write-SiteText 'App_Code/KeepStoreDatabaseAvailability.vb' ($probeText.Replace($mu[2], $mu[3]))
                Write-SiteText 'App_Code/KeepStoreDatabaseAvailabilityState.vb' $stateSrc; Write-SiteText 'Global.asax' $global
            } elseif ($mu[1] -eq 's') {
                if (-not $stateSrc.Contains($mu[2])) { Write-Host ('  FAIL ' + $mu[0] + ': punto non trovato'); $exit = 1; break }
                Set-LabSources $avail ($stateSrc.Replace($mu[2], $mu[3])) $global
            } else {
                if (-not $global.Contains($mu[2])) { Write-Host ('  FAIL ' + $mu[0] + ': punto non trovato'); $exit = 1; break }
                Set-LabSources $avail $stateSrc ($global.Replace($mu[2], $mu[3]))
            }
            Start-Sleep -Seconds 5
            $mr = @(Invoke-Phantom -Short)
            if (@($mr | Where-Object { $_.StartsWith($mu[4] + ' ') }).Count -eq 0) { Write-Host ('  FAIL ' + $mu[0] + ': atteso ' + $mu[4] + ', avuto: ' + ($mr -join ' | ')); $exit = 1; break }
            $seen++
        }
    }
}
catch { Write-Host ('SITE_DB_DOWN FAIL: ' + $_.Exception.Message); $exit = 1 }
finally {
    Remove-Item -LiteralPath $flag -Force -ErrorAction SilentlyContinue
    [IO.File]::WriteAllBytes($cfg, $cfgBytes)
    foreach ($f in $files) { Write-Site $f $repoBytes[$f] }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($exit -eq 0) { Write-Host ('SITE_DB_DOWN PASS (' + $unitSeen + ' + ' + $seen + ' mutazioni viste)') } else { Write-Host 'SITE_DB_DOWN FAIL' }
exit $exit
