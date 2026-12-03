[CmdletBinding()]
param([switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [string]$ShotDir = '')

# VETRINA-INTERNA-REFRESH-1A. La vetrina per TV o totem nel browser vero (Edge headless, host forzato a 127.0.0.1, sito LAB):
# vetrina di prova di 3 articoli (tabella vetrinainterna salvata e rimessa), titolo del primo con markup e apostrofo (rimesso alla fine),
# bollino copiato in /Public/assets/images/bollini/ (tolto alla fine). TV 1920x1080 e totem 1080x1920: nessun errore JavaScript, nessuna
# violazione CSP, nessuna risorsa esterna, una sola scheda a tutto schermo senza scorrimento, foto, titolo e prezzo dentro lo schermo;
# rotazione 0-1-2-0 ogni 10 secondi; senza JavaScript la prima scheda resta visibile; titolo reso come testo. Tre mutazioni eseguite sul sito.
# Nessun dato personale, nessuna password in output. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), $utf8) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')

$siteFiles = @('vetrina_interna.aspx', 'vetrina_interna.aspx.vb', 'App_Code\KeepStoreVetrinaInterna.vb', 'App_Code\KeepStoreContentSecurityPolicy.vb', 'App_Code\StorefrontCanonicalHostPolicy.vb',
    'App_Code\KeepStoreSecurity.vb', 'Public\assets\keepstore\css\vetrina-interna.css', 'Public\assets\keepstore\js\vetrina-interna.js')
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
function Put-Site([string]$rel, [string]$text) { $p = Join-Path $SitePath $rel; $d = Split-Path -Parent $p; if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d | Out-Null }; [IO.File]::WriteAllText($p, $text, $utf8) }
$probe = @'
(function () { var s = [].slice.call(document.querySelectorAll('[data-ks-slide]'));
  var vis = s.filter(function (e) { return getComputedStyle(e).display !== 'none'; });
  function inside(el) { if (!el) { return false; } var q = el.getBoundingClientRect(); return q.width > 0 && q.height > 0 && q.left >= -1 && q.top >= -1 && q.right <= innerWidth + 1 && q.bottom <= innerHeight + 1; }
  var r = vis.length ? vis[0].getBoundingClientRect() : null;
  var ext = [].slice.call(document.querySelectorAll('[src],[href]')).filter(function (e) { var u = e.getAttribute('src') || e.getAttribute('href'); if (!u) { return false; } try { return new URL(u, location.href).origin !== location.origin; } catch (x) { return true; } }).length;
  var t = s.length ? s[0].querySelector('.ks-slide__titolo') : null;
  return JSON.stringify({ n: s.length, vis: vis.length, active: vis.length ? s.indexOf(vis[0]) : -1,
    full: r ? (Math.abs(r.width - innerWidth) < 2 && Math.abs(r.height - innerHeight) < 2) : false,
    overflow: document.documentElement.scrollWidth > innerWidth + 1 || document.documentElement.scrollHeight > innerHeight + 1,
    foto: vis.length ? inside(vis[0].querySelector('.ks-slide__foto')) : false, titolo: vis.length ? inside(vis[0].querySelector('.ks-slide__titolo')) : false,
    prezzo: vis.length ? inside(vis[0].querySelector('.ks-prezzo__importo')) : false, bollino: [].slice.call(document.querySelectorAll('img.ks-slide__bollino')).filter(function (i) { return i.complete && i.naturalWidth > 0 && i.getAttribute('src').indexOf('/Public/assets/images/bollini/') === 0; }).length,
    ext: ext, err: (window.__ksErr || []).length, csp: window.__ksCsp || 0, b: t ? t.querySelectorAll('b').length : -1, txt: t ? t.textContent : '' }); })()
'@
$watch = "window.__ksErr = []; window.__ksCsp = 0; window.addEventListener('error', function (e) { window.__ksErr.push(String(e.message)); }); document.addEventListener('securitypolicyviolation', function () { window.__ksCsp++; });"
$url = $base + '/vetrina_interna.aspx'
function Open-Vetrina([int]$w, [int]$h, [switch]$NoScript) {
    $br = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height $h
    $null = Invoke-KsCdp $br 'Page.enable'
    $null = Invoke-KsCdp $br 'Page.addScriptToEvaluateOnNewDocument' @{ source = $watch }
    if ($NoScript) { $null = Invoke-KsCdp $br 'Emulation.setScriptExecutionDisabled' @{ value = $true } }
    Open-KsUrl $br $url
    return $br
}
function Measure-Vetrina($br) { return ((New-Object System.Web.Script.Serialization.JavaScriptSerializer).DeserializeObject((Invoke-KsJs $br $probe))) }
# indice della scheda attiva a 1,5 / 12 / 22,5 / 33 secondi dall'apertura (cambio ogni 10 secondi); una sola scheda visibile a ogni lettura
function Rotation-Sequence($br) {
    $seq = @(); $single = $true; $t0 = Get-Date
    foreach ($at in @(1.5, 12, 22.5, 33)) {
        $wait = $at - ((Get-Date) - $t0).TotalSeconds; if ($wait -gt 0) { Start-Sleep -Milliseconds ([int]($wait * 1000)) }
        $m = Measure-Vetrina $br; $seq += $m['active']; if ($m['vis'] -ne 1) { $single = $false }
    }
    return [pscustomobject]@{ Seq = ($seq -join ','); Single = $single }
}

$backedUp = $false; $artId = ''; $bollinoCopied = ''; $bollinoOrig = $null
try {
    foreach ($f in $siteFiles) { Put-Site $f (Read-Repo $f) }
    # vetrina di prova: 3 articoli del listino pubblico con prezzo, con il primo bollino
    $pub = [int](Get-Scalar "SELECT ListinoDefault AS ksval FROM aziende WHERE url1 LIKE '%www.taikun.it%' OR url2 LIKE '%www.taikun.it%' ORDER BY id LIMIT 1;")
    $bollId = Get-Scalar 'SELECT MIN(idBollino) AS ksval FROM bollini_vetrina;'
    $bollPath = Get-Scalar ('SELECT path AS ksval FROM bollini_vetrina WHERE idBollino = ' + [int]$bollId + ';')
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_test_vetrina_backup', 'ks_test_vetrina_art');") -ne '0') { throw 'tabelle di salvataggio gia presenti sul LAB: non tocco la vetrina' }
    $null = Invoke-Sql 'CREATE TABLE ks_test_vetrina_backup AS SELECT * FROM vetrinainterna;' -Write
    $backedUp = $true
    $ids = @(Invoke-Sql ('SELECT v.id FROM vsuperarticoli v WHERE v.NListino = ' + $pub + ' AND v.PrezzoIvato > 0 ORDER BY v.id LIMIT 3;') | Where-Object { [string]$_ -match '^\d+$' })
    if ($ids.Count -ne 3) { throw 'meno di 3 articoli con prezzo nel listino pubblico del LAB' }
    $artId = [string]$ids[0]
    $null = Invoke-Sql ('DELETE FROM vetrinainterna; INSERT INTO vetrinainterna (idArticolo, frequenza, id_bollino) VALUES (' + $ids[0] + ', 1, ' + [int]$bollId + '), (' + $ids[1] + ', 1, ' + [int]$bollId + '), (' + $ids[2] + ', 1, ' + [int]$bollId + '); ' +
        'CREATE TABLE ks_test_vetrina_art AS SELECT id, Descrizione1 FROM articoli WHERE id = ' + $artId + "; UPDATE articoli SET Descrizione1 = 'KS <b>prova</b> l''articolo' WHERE id = " + $artId + ';') -Write
    # REPO-CLEANUP-VS-VETRINA-1A: il bollino si copia sempre dal percorso nuovo del repository (una copia gia presente sul LAB non deve nascondere un file mancante)
    $bDir = Join-Path $SitePath 'Public\assets\images\bollini'; $bFile = Join-Path $bDir $bollPath
    if (-not (Test-Path -LiteralPath $bDir)) { New-Item -ItemType Directory -Path $bDir | Out-Null }
    $bollinoOrig = if (Test-Path -LiteralPath $bFile) { [IO.File]::ReadAllBytes($bFile) } else { $null }
    Copy-Item -LiteralPath (Join-Path $root ('Public\assets\images\bollini\' + $bollPath)) -Destination $bFile -Force; $bollinoCopied = $bFile

    # TV orizzontale 1920x1080
    $br = Open-Vetrina 1920 1080
    try {
        $m = Measure-Vetrina $br
        Check ($m['n'] -eq 3 -and $m['err'] -eq 0 -and $m['csp'] -eq 0 -and $m['ext'] -eq 0) ('T1 TV: 3 schede, nessun errore JavaScript, nessuna violazione CSP, nessuna risorsa esterna (errori ' + $m['err'] + ', csp ' + $m['csp'] + ', esterne ' + $m['ext'] + ')')
        Check ($m['vis'] -eq 1 -and $m['full'] -and -not $m['overflow'] -and $m['foto'] -and $m['titolo'] -and $m['prezzo']) ('T2 TV: una scheda a tutto schermo, nessuno scorrimento, foto, titolo e prezzo nello schermo')
        Check ($m['bollino'] -eq 3) ('T3 bollino caricato davvero dal percorso nuovo /Public/assets/images/bollini/ (' + $m['bollino'] + ')')
        Check ($m['b'] -eq 0 -and $m['txt'] -match '<b>prova</b>' -and $m['txt'] -match "l'articolo") 'T4 titolo con markup e apostrofo reso come testo'
        if ($ShotDir) { Save-KsScreenshot $br (Join-Path $ShotDir 'vetrina-tv.png') }
        $r = Rotation-Sequence $br
        Check ($r.Seq -eq '0,1,2,0' -and $r.Single) ('T5 rotazione ogni 10 secondi, giro completo e ritorno alla prima (' + $r.Seq + ')')
    } finally { Stop-KsBrowser $br }
    # totem verticale 1080x1920
    $br = Open-Vetrina 1080 1920
    try {
        $m = Measure-Vetrina $br
        if ($ShotDir) { Save-KsScreenshot $br (Join-Path $ShotDir 'vetrina-totem.png') }
        Check ($m['vis'] -eq 1 -and $m['full'] -and -not $m['overflow'] -and $m['foto'] -and $m['titolo'] -and $m['prezzo'] -and $m['err'] -eq 0 -and $m['csp'] -eq 0) 'T6 totem: una scheda a tutto schermo, foto sopra, titolo e prezzo nello schermo, nessun errore'
    } finally { Stop-KsBrowser $br }
    # senza JavaScript
    $br = Open-Vetrina 1920 1080 -NoScript
    try {
        $m = Measure-Vetrina $br
        Check ($m['vis'] -eq 1 -and $m['active'] -eq 0 -and $m['full']) ('T7 senza JavaScript: resta visibile la prima scheda (' + $m['vis'] + ' visibili)')
    } finally { Stop-KsBrowser $br }

    if (-not $SkipMutants) {
        $js = Read-Repo 'Public\assets\keepstore\js\vetrina-interna.js'; $css = Read-Repo 'Public\assets\keepstore\css\vetrina-interna.css'
        $mutants = @(
            @{ Id = 'MB1_NO_CYCLE'; File = 'Public\assets\keepstore\js\vetrina-interna.js'; Text = $js.Replace('(index + 1) % slides.length', 'Math.min(index + 1, slides.length - 1)') },
            @{ Id = 'MB2_NO_INTERVAL'; File = 'Public\assets\keepstore\js\vetrina-interna.js'; Text = $js.Replace('}, slideMs);', '}, 100000000);') },
            @{ Id = 'MB3_SPECIFICITY'; File = 'Public\assets\keepstore\css\vetrina-interna.css'; Text = [regex]::Replace($css, '(?s)\.ks-vetrina\.ks-vetrina--rotazione \.ks-slide:first-child:not\(\.ks-attiva\) \{.*?\}', '') }
        )
        foreach ($mu in $mutants) {
            $orig = Read-Repo $mu.File
            if ($mu.Text -eq $orig) { Check $false ($mu.Id + ' mutazione non applicata'); continue }
            Put-Site $mu.File $mu.Text
            $br = Open-Vetrina 1920 1080
            try { $r = Rotation-Sequence $br } finally { Stop-KsBrowser $br }
            Put-Site $mu.File $orig
            Check (-not ($r.Seq -eq '0,1,2,0' -and $r.Single)) ($mu.Id + ' sul sito: la prova la scopre (' + $r.Seq + ', una sola visibile ' + $r.Single + ')')
        }
    }
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    if ($backedUp) {
        try {
            $sql = 'DELETE FROM vetrinainterna; INSERT INTO vetrinainterna SELECT * FROM ks_test_vetrina_backup; DROP TABLE ks_test_vetrina_backup;'
            if ($artId -ne '') { $sql += ' UPDATE articoli a INNER JOIN ks_test_vetrina_art b ON b.id = a.id SET a.Descrizione1 = b.Descrizione1; DROP TABLE IF EXISTS ks_test_vetrina_art;' }
            $null = Invoke-Sql $sql -Write
        } catch { $e2e.Add('ripristino vetrina') }
    }
    if ($bollinoCopied -ne '') { if ($null -ne $bollinoOrig) { [IO.File]::WriteAllBytes($bollinoCopied, $bollinoOrig) } else { Remove-Item -LiteralPath $bollinoCopied -Force -ErrorAction SilentlyContinue } }
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    try {
        $left = Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_test_vetrina_backup', 'ks_test_vetrina_art');"
        $marked = Get-Scalar "SELECT COUNT(*) AS ksval FROM articoli WHERE Descrizione1 LIKE 'KS <b>prova</b>%';"
        Check ($left -eq '0' -and $marked -eq '0') 'C99 vetrina e articolo del LAB rimessi, nessuna tabella di prova, file del sito rimessi'
    } catch { $e2e.Add('C99') }
    Close-LabSite
}
if ($e2e.Count -gt 0) { Write-Host ('VETRINA_SCREEN FAIL (' + $e2e.Count + ')'); exit 1 }
Write-Host 'VETRINA_SCREEN PASS'
