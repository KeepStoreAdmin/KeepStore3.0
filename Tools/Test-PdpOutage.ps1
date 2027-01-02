[CmdletBinding()]
param([switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# PDP-OUTAGE-503-1A. Se la lettura dell'articolo fallisce (guasto del database) la scheda risponde 503 con Retry-After e un invito a riprovare,
# mai 404 + noindex e mai un rinvio. Prova HTTP sul sito LAB (https, 127.0.0.1, porta 18843). Il guasto si simula nella SOLA copia LAB di
# articolo.aspx.vb: un'eccezione nella lettura quando la richiesta porta un'intestazione di prova (1 = sempre, 2 = solo la lettura con la
# variante, 3 = solo la lettura di ripiego); la stessa intestazione accende taglie e colori per quella richiesta, cosi si provano i rinvii.
# Le richieste portano Purpose: prefetch, cosi la scheda non conta la visita: nessuna scrittura nel database. File rimessi alla fine e
# riconfrontati. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$files = @('articolo.aspx.vb', 'articolo.aspx', 'Global.asax')
foreach ($f in $files) { if (-not (Test-Path -LiteralPath (Join-Path $root $f))) { Write-Host ('PDP_OUTAGE FAIL: file mancante ' + $f); exit 1 } }
$repoBytes = @{}; foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
function Get-Text([byte[]]$bytes) { $o = 0; if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $o = 3 }; return $utf8.GetString($bytes, $o, $bytes.Length - $o) }
if (-not (Test-Path -LiteralPath (Join-Path $SitePath 'Page.master'))) { Write-Host ('PDP_OUTAGE FAIL: cartella del sito LAB non trovata: ' + $SitePath); exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
function Write-Site([string]$rel, [byte[]]$bytes) { $p = Join-Path $SitePath $rel; if (-not (Test-Path -LiteralPath $p) -or [Convert]::ToBase64String([IO.File]::ReadAllBytes($p)) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) } }
function Sync-Site { foreach ($f in $files) { Write-Site $f $repoBytes[$f] } }
function Write-SiteText([string]$rel, [string]$text) { $b = $repoBytes[$rel]; $bom = ($b.Length -ge 3 -and $b[0] -eq 0xEF); [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text, (New-Object Text.UTF8Encoding($bom))) }

$base = 'https://www.taikun.it:18843'
$tmp = Join-Path $env:TEMP ('ks-pdpoutage-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$testHeader = 'X-KeepStore-Test-Pdp-Outage'

function Invoke-Http([string]$path, [string]$Outage = '') {
    $out = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N') + '.html'); $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt')
    $a = @('--noproxy', '*', '-s', '--max-time', '180', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-D', $hdr, '-o', $out, '-w', '%{http_code}|%{remote_ip}', '-H', 'Purpose: prefetch')
    if ($Outage -ne '') { $a += @('-H', ($testHeader + ': ' + $Outage)) }
    $a += ($base + $path)
    $w = (& curl.exe @a) -join ''
    $parts = $w.Split('|')
    if ($parts.Count -lt 2 -or $parts[1] -ne '127.0.0.1') { throw ('NOT_LOOPBACK ' + $w) }
    $headers = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
    $body = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) } else { '' }
    Remove-Item -LiteralPath $out, $hdr -Force -ErrorAction SilentlyContinue
    return [pscustomobject]@{ Status = [int]$parts[0]; Headers = $headers; Body = $body }
}

# Innesti di prova, solo nella copia LAB: il guasto nella lettura e taglie e colori accesi per la richiesta di prova.
$anchor = '        If explicitListino <= 0 Then Return Nothing'
$hv = 'HttpContext.Current.Request.Headers("' + $testHeader + '")'
$inject = $anchor + "`r`n" + '        If ' + $hv + ' = "1" OrElse (' + $hv + ' = "2" AndAlso includeTcidFilter) OrElse (' + $hv + ' = "3" AndAlso Not includeTcidFilter) Then Throw New InvalidOperationException("guasto di prova")'
$tcAnchor = '        _tcEnabled = KeepStoreVariantChoice.Enabled(HttpContext.Current)'
$tcInject = '        _tcEnabled = KeepStoreVariantChoice.Enabled(HttpContext.Current) OrElse Not String.IsNullOrEmpty(' + $hv + ')'
$codeRel = 'articolo.aspx.vb'
$repoCode = Get-Text $repoBytes[$codeRel]
$repoGlobal = Get-Text $repoBytes['Global.asax']
if (-not $repoCode.Contains($anchor) -or -not $repoCode.Contains($tcAnchor)) { Write-Host 'PDP_OUTAGE FAIL: punto di innesto non trovato'; exit 1 }
function Set-LabCode([string]$code) { Write-SiteText $codeRel ($code.Replace($anchor, $inject).Replace($tcAnchor, $tcInject)); Start-Sleep -Seconds 6 }

function Find-Article {
    $page = Invoke-Http '/articoli.aspx'
    foreach ($m in [regex]::Matches($page.Body, 'articolo\.aspx\?id=(\d+)')) {
        $id = [int]$m.Groups[1].Value
        # serve un articolo senza varianti: con una variante inesistente nell'indirizzo la scheda rinvia (302) alla riga del listino
        $probe = Invoke-Http ('/articolo.aspx?id=' + $id + '&TCid=987654') '0'
        if ($probe.Status -eq 302) { return $id }
    }
    throw 'nessun articolo adatto trovato in /articoli.aspx (serve il rinvio 302 con una variante inesistente)'
}

function Test-NoIndex($r) { return ($r.Headers -match '(?im)^X-Robots-Tag:.*noindex' -or $r.Body -match '(?is)<meta\b[^>]*noindex[^>]*>') }
function Invoke-Checks([int]$id) {
    $fail = New-Object 'Collections.Generic.List[string]'
    $u = '/articolo.aspx?id=' + $id
    $ok = Invoke-Http $u
    if ($ok.Status -ne 200 -or $ok.Body -notmatch 'ks-product-detail-page') { $fail.Add('P01 scheda normale: atteso 200 con la scheda, avuto ' + $ok.Status) }
    if ($ok.Body -match 'Servizio momentaneamente non disponibile') { $fail.Add('P01b scheda normale con il testo del guasto') }
    $down = Invoke-Http $u '1'
    if ($down.Status -ne 503) { $fail.Add('P02 guasto: atteso 503, avuto ' + $down.Status) }
    if ($down.Headers -notmatch '(?im)^Retry-After:\s*120\s*$') { $fail.Add('P03 guasto: manca Retry-After 120') }
    if (Test-NoIndex $down) { $fail.Add('P04 guasto: noindex presente') }
    if ($down.Body -notmatch 'Servizio momentaneamente non disponibile' -or $down.Body -notmatch '>Riprova<') { $fail.Add('P05 guasto: manca l''invito a riprovare') }
    if ($down.Body -match 'Prodotto non trovato' -or $down.Body -match 'ks-product-detail-page') { $fail.Add('P06 guasto: testo di articolo non trovato o scheda visibile') }
    if ($down.Headers -notmatch '(?im)^Cache-Control:.*no-store') { $fail.Add('P07 guasto: manca no-store') }
    if ($down.Headers -match '(?im)^Location:') { $fail.Add('P07b guasto: rinvio presente') }
    $tc = $u + '&TCid=987654'
    $first = Invoke-Http $tc '2'
    if ($first.Status -ne 503) { $fail.Add('P08 guasto sulla lettura con la variante: atteso 503, avuto ' + $first.Status) }
    $second = Invoke-Http $tc '3'
    if ($second.Status -ne 503) { $fail.Add('P09 guasto sulla lettura di ripiego: atteso 503, avuto ' + $second.Status) }
    $cart = Invoke-Http ($u + '&cartfeedback=not-added') '1'
    if ($cart.Status -ne 503 -or $cart.Body -match 'pnlPdpCartFailure') { $fail.Add('P10 guasto con avviso del carrello: atteso 503 senza avviso, avuto ' + $cart.Status) }
    $missing = Invoke-Http '/articolo.aspx?id=2147480000'
    if ($missing.Status -ne 404 -or -not (Test-NoIndex $missing) -or $missing.Body -notmatch 'Prodotto non trovato') { $fail.Add('P11 articolo inesistente: atteso 404 con noindex, avuto ' + $missing.Status) }
    $halted = Invoke-Http '/coupon.aspx'
    if ($halted.Status -ne 503 -or -not (Test-NoIndex $halted)) { $fail.Add('P13 pagina ferma: atteso 503 con noindex, avuto ' + $halted.Status) }
    $after = Invoke-Http $u
    if ($after.Status -ne 200 -or $after.Body -notmatch 'ks-product-detail-page') { $fail.Add('P12 dopo il guasto la scheda torna 200: avuto ' + $after.Status) }
    return $fail.ToArray()
}

$exit = 0
try {
    Sync-Site
    Set-LabCode $repoCode
    $id = Find-Article
    Write-Host ('  articolo di prova: ' + $id)
    $result = @(Invoke-Checks $id)
    foreach ($f in $result) { Write-Host ('  FAIL ' + $f) }
    if ($result.Count -gt 0) { $exit = 1 } else { Write-Host '  ok   P01-P13' }
    $seen = 0
    if ($exit -eq 0 -and -not $SkipMutants) {
        $check1 = "        If _productReadFailed Then`r`n            ShowUnavailable()`r`n            Return`r`n        End If`r`n        If _variantChoicePending AndAlso row IsNot Nothing Then"
        $check2 = "            If _productReadFailed Then`r`n                ShowUnavailable()`r`n                Return`r`n            End If`r`n"
        $notFound = "        If row Is Nothing Then`r`n            ShowNotFound()"
        $mutants = @(
            @('M1 errore non segnalato', 'articolo.aspx.vb', '            _productReadFailed = True', '            _productReadFailed = False', 'P02'),
            @('M2 senza Retry-After', 'articolo.aspx.vb', 'Response.AppendHeader("Retry-After", "120")', '', 'P03'),
            @('M3 risposta 404 al posto di 503', 'articolo.aspx.vb', 'Response.StatusCode = 503', 'Response.StatusCode = 404', 'P02'),
            @('M4 senza no-store', 'articolo.aspx.vb', 'Response.Cache.SetNoStore()', '', 'P07'),
            @('M5 un solo controllo, dopo i rinvii', 'articolo.aspx.vb', $check1, '        If _variantChoicePending AndAlso row IsNot Nothing Then', 'P08'),
            @('M6 senza il controllo sulla lettura di ripiego', 'articolo.aspx.vb', $check2, '', 'P09'),
            @('M7 noindex rimesso sul 503', 'Global.asax', ' AndAlso Context.Items("KeepStoreTransientUnavailable") Is Nothing)', ')', 'P04'),
            @('M8 avviso del carrello durante il guasto', 'articolo.aspx.vb', "        If _productReadFailed Then Return`r`n", '', 'P10')
        )
        foreach ($m in $mutants) {
            $src = if ($m[1] -eq 'Global.asax') { $repoGlobal } else { $repoCode }
            if (-not $src.Contains($m[2])) { Write-Host ('  FAIL ' + $m[0] + ': punto di mutazione non trovato'); $exit = 1; break }
            $mut = $src.Replace($m[2], $m[3])
            if ($m[0].StartsWith('M5')) { $mut = $mut.Replace($check2, '').Replace($notFound, "        If _productReadFailed Then`r`n            ShowUnavailable()`r`n            Return`r`n        End If`r`n" + $notFound) }
            if ($m[1] -eq 'Global.asax') { Write-SiteText 'Global.asax' $mut; Set-LabCode $repoCode } else { Write-Site 'Global.asax' $repoBytes['Global.asax']; Set-LabCode $mut }
            $r = @(Invoke-Checks $id)
            $hit = @($r | Where-Object { $_.StartsWith($m[4] + ' ') })
            $other = @($r | Where-Object { $_.StartsWith('P01') -or $_.StartsWith('P11') -or $_.StartsWith('P12') })
            if ($hit.Count -eq 0 -or $other.Count -gt 0) { Write-Host ('  FAIL ' + $m[0] + ': atteso il controllo ' + $m[4] + ', avuto: ' + ($r -join ' | ')); $exit = 1; break }
            $seen++
        }
    }
    if ($exit -eq 0) { Write-Host ('PDP_OUTAGE PASS (' + $seen + ' mutazioni viste)') } else { Write-Host 'PDP_OUTAGE FAIL' }
}
catch { Write-Host ('PDP_OUTAGE FAIL: ' + $_.Exception.Message); $exit = 1 }
finally {
    Sync-Site
    foreach ($f in $files) { if ([Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $SitePath $f))) -ne [Convert]::ToBase64String($repoBytes[$f])) { Write-Host ('  ATTENZIONE: file del LAB non rimesso: ' + $f); $exit = 1 } }
    Start-Sleep -Seconds 6
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
exit $exit
