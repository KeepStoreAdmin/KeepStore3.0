[CmdletBinding()]
param([switch]$SkipMutants, [string]$PagePath = '')

# SITEMAP-INCOMPLETE-CACHE-1A. Una lettura fallita del database non deve mai diventare una mappa del sito incompleta, ne essere salvata.
# Prova sintetica: la pagina vera sitemap.aspx(.vb), con il suo gestore e la regola degli indirizzi, gira in un'applicazione ASP.NET isolata
# sotto la temp; database e identita dell'azienda sono finti (Tools/SitemapCacheFakes.vb). Nessuna rete, nessun LAB, nessun IIS. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($PagePath -eq '') { $PagePath = Join-Path $root 'sitemap.aspx.vb' }
$source = [IO.File]::ReadAllText($PagePath)
$work = Join-Path $env:TEMP ('ks-sitemap-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$auditKey = [Guid]::NewGuid().ToString('N')
$dll = Join-Path $work 'SitemapCacheHarness.dll'
& (Join-Path $env:windir 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe') /nologo /target:library /optionstrict+ /optionexplicit+ ('/out:' + $dll) /r:System.dll,System.Core.dll,System.Web.dll (Join-Path $PSScriptRoot 'SitemapCacheHarness.vb')
if ($LASTEXITCODE) { Write-Host 'SITEMAP_CACHE FAIL: compilazione'; exit 1 }
Add-Type -Path $dll

function New-App([string]$name, [string]$code) {
    $app = Join-Path $work $name
    foreach ($d in @('bin', 'App_Code', 'App_Data', 'temp')) { [void][IO.Directory]::CreateDirectory((Join-Path $app $d)) }
    Copy-Item -LiteralPath $dll -Destination (Join-Path $app 'bin')
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'SitemapCacheFakes.vb') -Destination (Join-Path $app 'App_Code')
    foreach ($f in @('StorefrontCanonicalHostPolicy.vb', 'StorefrontSeoEndpointHandler.vb')) { Copy-Item -LiteralPath (Join-Path $root ('App_Code\' + $f)) -Destination (Join-Path $app 'App_Code') }
    Copy-Item -LiteralPath (Join-Path $root 'sitemap.aspx') -Destination $app
    [IO.File]::WriteAllText((Join-Path $app 'sitemap.aspx.vb'), $code, (New-Object Text.UTF8Encoding($true)))
    $tempDir = [Security.SecurityElement]::Escape((Join-Path $app 'temp'))
    [IO.File]::WriteAllText((Join-Path $app 'web.config'), ('<configuration><appSettings><add key="KeepStore.Sitemap.Audit.Enabled" value="true"/><add key="KeepStore.Sitemap.Audit.Token" value="' + $auditKey + '"/></appSettings><connectionStrings><clear/><add name="EntropicConnectionString" connectionString="finta"/></connectionStrings><system.web><customErrors mode="Off"/><compilation targetFramework="4.8" tempDirectory="' + $tempDir + '"/><httpRuntime targetFramework="4.8"/><httpHandlers><add path="sitemap.xml" verb="GET,HEAD" type="StorefrontSeoEndpointHandler"/></httpHandlers></system.web></configuration>'), $utf8)
    $gate = [System.Web.Hosting.ApplicationHost]::CreateApplicationHost([SitemapTestHost], '/', ($app + '\'))
    return [pscustomobject]@{ Dir = $app; Gate = $gate; Maps = (Join-Path $app 'App_Data\Sitemaps') }
}
function Get-Map($app, [string]$mode, [string]$query = '', [string]$verb = 'GET') {
    [IO.File]::WriteAllText((Join-Path $app.Dir 'App_Data\modo.txt'), $mode)
    $raw = $app.Gate.Fetch($verb, 'sitemap.xml', $query)
    $cut = $raw.IndexOf("`n`n")
    $head = $raw.Substring(0, $cut); $body = $raw.Substring($cut + 2)
    return [pscustomobject]@{ Status = [int]$head.Split("`n")[0]; Headers = $head; Body = $body; Urls = [regex]::Matches($body, '<loc>').Count }
}
function Get-Opens($app) { $p = Join-Path $app.Dir 'App_Data\aperture.txt'; if (Test-Path -LiteralPath $p) { return (Get-Item -LiteralPath $p).Length } else { return 0 } }
function Get-Copies($app) { if (Test-Path -LiteralPath $app.Maps) { return @(Get-ChildItem -LiteralPath $app.Maps -File) } else { return @() } }
function Clear-Copies($app) { if (Test-Path -LiteralPath $app.Maps) { Remove-Item -LiteralPath $app.Maps -Recurse -Force } }
function Set-Age($app, [double]$hours) { foreach ($f in (Get-Copies $app)) { $f.LastWriteTimeUtc = [DateTime]::UtcNow.AddHours(-$hours) } }
function Test-Outage($r) { return ($r.Status -eq 503 -and $r.Headers -match '(?im)^Retry-After:\s*120\s*$' -and $r.Headers -match '(?im)^Cache-Control:.*no-store' -and $r.Urls -eq 0) }

function Invoke-Checks($app) {
    $fail = New-Object 'Collections.Generic.List[string]'
    function Check([string]$id, [bool]$ok, [string]$text) { if (-not $ok) { $fail.Add($id + ' ' + $text) } }
    $r = Get-Map $app 'ok'
    Check 'S01' ($r.Status -eq 200 -and $r.Urls -eq 16 -and $r.Body.TrimEnd().EndsWith('</urlset>')) ('mappa completa: attesi 200 e 16 indirizzi, avuti ' + $r.Status + ' e ' + $r.Urls)
    Check 'S02' (@(Get-Copies $app).Count -eq 1) 'la mappa completa si salva'
    $n = Get-Opens $app; $r = Get-Map $app 'giu'
    Check 'S03' ($r.Urls -eq 16 -and (Get-Opens $app) -eq $n) 'la copia fresca si usa senza aprire il database'
    Set-Age $app 2; $n = Get-Opens $app; $r = Get-Map $app 'giu'
    Check 'S04' ($r.Status -eq 200 -and $r.Urls -eq 16) ('guasto con la copia di prima: attesi 200 e 16, avuti ' + $r.Status + ' e ' + $r.Urls)
    $n2 = Get-Opens $app; $r = Get-Map $app 'giu'
    Check 'S05' ($n2 -gt $n -and (Get-Opens $app) -gt $n2) 'la copia di prima non torna fresca: a ogni richiesta si riprova'
    Set-Age $app 23; $r = Get-Map $app 'prodotti' '' 'HEAD'
    Check 'S18' ($r.Status -eq 200 -and $r.Body -eq '') ('HEAD durante il guasto con la copia di prima: atteso 200 senza corpo, avuto ' + $r.Status)
    $r = Get-Map $app 'prodotti'
    Check 'S06' ($r.Status -eq 200 -and $r.Urls -eq 16) ('guasto a meta lettura con la copia di prima: attesi 16, avuti ' + $r.Urls)
    Set-Age $app 25; $r = Get-Map $app 'giu'
    Check 'S19' (Test-Outage $r) ('copia di piu di un giorno: atteso 503, avuto ' + $r.Status)
    $r = Get-Map $app 'ok'; $n = Get-Opens $app; $r = Get-Map $app 'giu'
    Check 'S20' ($r.Urls -eq 16 -and (Get-Opens $app) -eq $n -and @(Get-Copies $app).Count -eq 1) 'la copia vecchia si sostituisce con quella nuova, senza file di troppo'
    foreach ($mode in @('giu', 'prodotti', 'catalogo')) {
        Clear-Copies $app; $r = Get-Map $app $mode
        Check 'S07' (Test-Outage $r) ('guasto [' + $mode + '] senza copia: atteso 503 con Retry-After e no-store, avuti ' + $r.Status + ' e ' + $r.Urls + ' indirizzi')
        Check 'S08' (@(Get-Copies $app).Count -eq 0) ('guasto [' + $mode + ']: niente si salva')
        $r = Get-Map $app 'ok'
        Check 'S09' ($r.Status -eq 200 -and $r.Urls -eq 16) ('subito dopo il guasto [' + $mode + '] la mappa torna completa: avuti ' + $r.Urls)
    }
    foreach ($f in (Get-Copies $app)) { $t = [IO.File]::ReadAllText($f.FullName); [IO.File]::WriteAllText($f.FullName, $t.Substring(0, [int]($t.Length / 2))) }
    $r = Get-Map $app 'ok'
    Check 'S10' ($r.Urls -eq 16 -and $r.Body.TrimEnd().EndsWith('</urlset>')) ('una copia tagliata a meta non si usa: avuti ' + $r.Urls)
    Clear-Copies $app; [void][IO.Directory]::CreateDirectory($app.Maps)
    [IO.File]::WriteAllText((Join-Path $app.Maps 'sitemap_https__shop-alpha.example__index.xml'), '<?xml version="1.0"?><urlset><url><loc>https://shop-alpha.example/</loc></url></urlset>')
    $r = Get-Map $app 'giu'
    Check 'S11' (Test-Outage $r) ('una copia lasciata dal codice di prima non si usa: avuti ' + $r.Status + ' e ' + $r.Urls)
    Clear-Copies $app; $r = Get-Map $app 'tanti'
    Check 'S12' ($r.Status -eq 200 -and $r.Urls -eq 2 -and $r.Body.Contains('<sitemapindex')) ('piu di 45000 indirizzi: atteso un indice di 2 parti, avuti ' + $r.Urls)
    $r = Get-Map $app 'tanti' 'part=2'
    Check 'S13' ($r.Status -eq 200 -and $r.Urls -eq 16) ('seconda parte: attesi 16, avuti ' + $r.Urls)
    $c = @(Get-Copies $app).Count; $r = Get-Map $app 'tanti' 'part=3'
    Check 'S14' ($r.Status -eq 404 -and $r.Urls -eq 0 -and @(Get-Copies $app).Count -eq $c) ('parte inesistente: atteso 404, avuto ' + $r.Status)
    Clear-Copies $app; $r = Get-Map $app 'azienda'
    Check 'S15' ($r.Status -eq 404) ('indirizzo senza azienda: atteso 404, avuto ' + $r.Status)
    $r = Get-Map $app 'giu' ('audit=1&token=' + $auditKey)
    Check 'S16' ($r.Status -eq 503 -and -not $r.Body.Contains('guasto di prova')) ('rapporto di controllo durante il guasto: atteso 503, avuto ' + $r.Status)
    $r = Get-Map $app 'ok' ('audit=1&token=' + $auditKey)
    Check 'S17' ($r.Status -eq 200 -and $r.Body.Contains('All URLs (pre-robots): 16')) 'rapporto di controllo normale'
    # Global.asax vero non gira qui: si controlla che legga il segno del guasto (il suo effetto lo prova Tools/Test-PdpOutage.ps1, mutazione M7).
    Check 'S21' ([IO.File]::ReadAllText((Join-Path $root 'Global.asax')).Contains('Context.Items("KeepStoreTransientUnavailable") Is Nothing') -and [IO.File]::ReadAllText((Join-Path $app.Dir 'sitemap.aspx.vb')).Contains('Context.Items("KeepStoreTransientUnavailable") = True')) 'il 503 passeggero non deve ricevere noindex'
    return , $fail.ToArray()
}

$exit = 0
try {
    $app = New-App 'base' $source
    $result = Invoke-Checks $app
    foreach ($f in $result) { Write-Host ('  FAIL ' + $f) }
    if ($result.Count -gt 0) { $exit = 1 } else { Write-Host '  ok   S01-S21' }
    if ($exit -eq 0 -and -not $SkipMutants) {
        $seen = 0
        $mutants = @(
            @('M1 mappa monca quando la lettura fallisce', "            Dim previous As String = Nothing`r`n", "            WriteToFileCache(cacheKey, RenderUrlSet(New List(Of UrlEntry)()))`r`n            Dim previous As String = Nothing`r`n", 'S08'),
            @('M2 errore dei prodotti ingoiato', '            AddProductUrls(urls)', "            Try`r`n                AddProductUrls(urls)`r`n            Catch`r`n            End Try", 'S07'),
            @('M3 errore del catalogo ingoiato', '            AddCatalogUrls(urls)', "            Try`r`n                AddCatalogUrls(urls)`r`n            Catch`r`n            End Try", 'S07'),
            @('M4 senza la copia di prima', 'If _fileCacheEnabled Then previous = ', 'If False Then previous = ', 'S04'),
            @('M5 copia di prima senza limite', 'As Integer = 1440', 'As Integer = 999999', 'S19'),
            @('M6 risposta 200 al posto di 503', 'Response.StatusCode = 503', 'Response.StatusCode = 200', 'S07'),
            @('M7 copie del codice di prima accettate', '"sitemap2_"', '"sitemap_"', 'S11'),
            @('M8 copia tagliata accettata', 'StringComparison.Ordinal) Then Return Nothing', 'StringComparison.Ordinal) AndAlso False Then Return Nothing', 'S10')
        )
        foreach ($m in $mutants) {
            if (-not $source.Contains($m[1])) { Write-Host ('  FAIL ' + $m[0] + ': punto di mutazione non trovato'); $exit = 1; continue }
            $r = Invoke-Checks (New-App ('mut' + $m[0].Substring(1, 1)) $source.Replace($m[1], $m[2]))
            if (@($r | Where-Object { $_.StartsWith($m[3] + ' ') }).Count -eq 0 -or @($r | Where-Object { $_.StartsWith('S01') }).Count -gt 0) { Write-Host ('  FAIL ' + $m[0] + ': atteso ' + $m[3] + ', avuto: ' + ($r -join ' | ')); $exit = 1 } else { $seen++ }
        }
        Write-Host ('  mutazioni viste ' + $seen + '/' + $mutants.Count)
    }
}
catch { Write-Host ('SITEMAP_CACHE FAIL: ' + $_.Exception.Message); $exit = 1 }
finally { [GC]::Collect(); Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
if ($exit -eq 0) { Write-Host 'SITEMAP_CACHE PASS' } else { Write-Host 'SITEMAP_CACHE FAIL' }
exit $exit
