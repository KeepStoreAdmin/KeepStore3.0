[CmdletBinding()]
param([switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [string]$ShotDir = '')

# VETRINA-INTERNA-REFRESH-1A / VETRINA-INTERNA-DESIGN-1A. La vetrina per TV o totem nel browser vero (Edge headless, host forzato a 127.0.0.1,
# sito LAB): vetrina di prova di 3 articoli (tabella vetrinainterna salvata e rimessa), titolo e codice di un articolo con markup (rimessi alla
# fine), i 4 bollini copiati dal repository in /Public/assets/images/bollini/ e un logo di prova per l'azienda del primo host (tolti o rimessi
# alla fine). TV 1920x1080 e totem 1080x1920: nessun errore JavaScript, nessuna violazione CSP, nessuna risorsa esterna, testata sopra le
# schede, una sola scheda che riempie la vetrina, foto, titolo (a righe intere), prezzo e invito dentro lo schermo e senza sovrapposizioni, contrasto almeno
# 4,5:1 sul fondo reale, prezzo rosso solo in offerta; rotazione 0-1-2-0 ogni 10 secondi; senza JavaScript la prima scheda resta visibile
# (TV e totem); titolo e codice resi come testo; secondo host con la sua azienda e il suo marchio. Cinque mutazioni eseguite sul sito.
# Nessun dato personale, nessuna password in output. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), $utf8) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
Add-Type -AssemblyName System.Drawing

$siteFiles = @('vetrina_interna.aspx', 'vetrina_interna.aspx.vb', 'App_Code\KeepStoreVetrinaInterna.vb', 'App_Code\KeepStoreContentSecurityPolicy.vb', 'App_Code\StorefrontCanonicalHostPolicy.vb',
    'App_Code\KeepStoreSecurity.vb', 'App_Code\KeepStoreEmailTemplate.vb', 'Public\assets\keepstore\css\vetrina-interna.css', 'Public\assets\keepstore\js\vetrina-interna.js',
    'Public\assets\keepstore\css\tenant-accent.css')
$bolliniNames = @('novita.png', 'offertaSpeciale.gif', 'sottocosto.jpg', 'superOfferta.png')
# LAB-WRITERS-LOCK-1A: lucchetto comune dei test LAB e sito allineato PRIMA della fotografia dei file e di ogni scrittura (sito e DB);
# un altro test a meta non viene fotografato e poi rimesso nel suo stato intermedio. Un rifiuto esce senza toccare nulla.
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { Close-LabSite; exit 1 }
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
function Put-Site([string]$rel, [string]$text) { $p = Join-Path $SitePath $rel; $d = Split-Path -Parent $p; if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d | Out-Null }; [IO.File]::WriteAllText($p, $text, $utf8) }
$probe = @'
(function () { var s = [].slice.call(document.querySelectorAll('[data-ks-slide]'));
  var vis = s.filter(function (e) { return getComputedStyle(e).display !== 'none'; });
  var v = vis.length ? vis[0] : null, box = document.getElementById('ksVetrina'), head = document.querySelector('.ks-vetrina-testata');
  function q(sel) { return v ? v.querySelector(sel) : null; }
  function rc(el) { return el ? el.getBoundingClientRect() : null; }
  function inside(el) { var r = rc(el); return !!r && r.width > 0 && r.height > 0 && r.left >= -1 && r.top >= -1 && r.right <= innerWidth + 1 && r.bottom <= innerHeight + 1; }
  function within(el, outer) { var a = rc(el), b = rc(outer); return !!a && !!b && a.width > 0 && a.height > 0 && a.left >= b.left - 1 && a.top >= b.top - 1 && a.right <= b.right + 1 && a.bottom <= b.bottom + 1; }
  function ov(a, b) { var p = rc(a), r = rc(b); if (!p || !r) { return true; } return p.left < r.right - 1 && r.left < p.right - 1 && p.top < r.bottom - 1 && r.top < p.bottom - 1; }
  function lum(c) { var m = c.match(/[\d.]+/g).map(Number); var a = [m[0], m[1], m[2]].map(function (x) { x /= 255; return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); }); return 0.2126 * a[0] + 0.7152 * a[1] + 0.0722 * a[2]; }
  function bg(el) { while (el) { var m = (getComputedStyle(el).backgroundColor.match(/[\d.]+/g) || []); if (m.length >= 3 && (m.length < 4 || +m[3] > 0.99)) { return getComputedStyle(el).backgroundColor; } el = el.parentElement; } return 'rgb(255, 255, 255)'; }
  function ratio(el) { if (!el) { return 0; } var a = lum(getComputedStyle(el).color), b = lum(bg(el)); return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05); }
  var cr = [q('.ks-slide__marca'), q('.ks-slide__titolo'), q('.ks-prezzo__importo'), q('.ks-invito__titolo'), q('.ks-invito__testo'), q('.ks-invito__codice'), document.querySelector('.ks-vetrina-testata__nome'), document.querySelector('.ks-vetrina-testata__etichetta')]
    .filter(function (e) { return !!e; }).map(ratio);
  var redWrong = s.filter(function (e) { var i = e.querySelector('.ks-prezzo__importo'); if (!i) { return false; } var red = getComputedStyle(i).color === 'rgb(216, 0, 39)'; return red !== !!e.querySelector('.ks-prezzo--offerta'); }).length;
  var ext = [].slice.call(document.querySelectorAll('[src],[href]')).filter(function (e) { var u = e.getAttribute('src') || e.getAttribute('href'); if (!u || u.indexOf('data:') === 0) { return false; } try { return new URL(u, location.href).origin !== location.origin; } catch (x) { return true; } }).length;
  var marked = s.filter(function (e) { var t = e.querySelector('.ks-slide__titolo'); return !!t && t.textContent.indexOf('KS <b>prova</b>') === 0; })[0] || null;
  var t = marked ? marked.querySelector('.ks-slide__titolo') : null, c = marked ? marked.querySelector('.ks-invito__codice') : null;
  var logo = document.querySelector('img.ks-vetrina-testata__logo'), nome = document.querySelector('.ks-vetrina-testata__nome');
  var foto = q('.ks-slide__foto'), testo = q('.ks-slide__testo'), piede = document.querySelector('.ks-vetrina__piede');
  var bol = q('img.ks-slide__bollino');
  return JSON.stringify({ n: s.length, vis: vis.length, active: v ? s.indexOf(v) : -1,
    fill: !!v && !!box && Math.abs(rc(v).width - rc(box).width) < 2 && Math.abs(rc(v).height - rc(box).height) < 2 && Math.abs(rc(v).top - rc(box).top) < 2,
    headOk: !!head && !!box && !box.contains(head) && inside(head) && rc(head).bottom <= rc(box).top + 1 && rc(box).bottom <= innerHeight + 1,
    overflow: document.documentElement.scrollWidth > innerWidth + 1 || document.documentElement.scrollHeight > innerHeight + 1,
    foto: inside(foto), titolo: inside(q('.ks-slide__titolo')), prezzo: inside(q('.ks-prezzo__importo')), invito: inside(q('.ks-invito')),
    layout: !!v && !ov(foto, testo) && within(q('.ks-slide__titolo'), testo) && within(q('.ks-prezzo'), testo) && within(q('.ks-invito'), testo) &&
      !ov(q('.ks-slide__titolo'), q('.ks-prezzo')) && !ov(q('.ks-prezzo'), q('.ks-invito')) && !ov(piede, foto) && !ov(piede, testo) && (!bol || within(bol, foto)),
    righe: (function (el) { if (!el) { return false; } var n = el.clientHeight / parseFloat(getComputedStyle(el).lineHeight); return n >= 0.95 && Math.abs(n - Math.round(n)) < 0.08; })(q('.ks-slide__titolo')),
    minRatio: cr.length ? Math.min.apply(null, cr) : 0, nRatio: cr.length, redWrong: redWrong,
    bollino: [].slice.call(document.querySelectorAll('img.ks-slide__bollino')).filter(function (i) { return i.complete && i.naturalWidth > 0 && i.getAttribute('src').indexOf('/Public/assets/images/bollini/') === 0 && /\?v=\d+$/.test(i.getAttribute('src')); }).length,
    company: document.body.getAttribute('data-ks-company') || '',
    logo: logo ? ((logo.complete && logo.naturalWidth > 0 && logo.getAttribute('src').indexOf('/Public/assets/images/logo/') === 0) ? logo.getAttribute('src') : 'ROTTO') : '', nome: nome ? nome.textContent : '',
    ext: ext, err: (window.__ksErr || []).length, csp: window.__ksCsp || 0,
    marked: !!marked, b: t ? t.querySelectorAll('b').length : -1, txt: t ? t.textContent : '', ci: c ? c.querySelectorAll('i').length : -1, ctxt: c ? c.textContent : '' }); })()
'@
$watch = "window.__ksErr = []; window.__ksCsp = 0; window.addEventListener('error', function (e) { window.__ksErr.push(String(e.message)); }); document.addEventListener('securitypolicyviolation', function () { window.__ksCsp++; });"
$host1 = 'www.taikun.it'; $host2 = 'www.webaffare.it'
function Open-Vetrina([int]$w, [int]$h, [switch]$NoScript, [string]$HostName = $host1) {
    $br = Start-KsBrowser -LoopbackHosts @($host1, $host2) -Width $w -Height $h
    $null = Invoke-KsCdp $br 'Page.enable'
    $null = Invoke-KsCdp $br 'Page.addScriptToEvaluateOnNewDocument' @{ source = $watch }
    if ($NoScript) { $null = Invoke-KsCdp $br 'Emulation.setScriptExecutionDisabled' @{ value = $true } }
    Open-KsUrl $br ($base.Replace($host1, $HostName) + '/vetrina_interna.aspx')
    return $br
}
function Measure-Vetrina($br) { return ((New-Object System.Web.Script.Serialization.JavaScriptSerializer).DeserializeObject((Invoke-KsJs $br $probe))) }
function Test-Screen($m) { return ($m['vis'] -eq 1 -and $m['fill'] -and $m['headOk'] -and -not $m['overflow'] -and $m['foto'] -and $m['titolo'] -and $m['prezzo'] -and $m['invito'] -and $m['layout'] -and $m['righe']) }
function Test-Contrast($m) { return ($m['nRatio'] -ge 6 -and $m['minRatio'] -ge 4.5 -and $m['redWrong'] -eq 0) }
# indice della scheda attiva a 1,5 / 12 / 22,5 / 33 secondi dall'apertura (cambio ogni 10 secondi); una sola scheda visibile a ogni lettura
function Rotation-Sequence($br) {
    $seq = @(); $single = $true; $t0 = Get-Date
    foreach ($at in @(1.5, 12, 22.5, 33)) {
        $wait = $at - ((Get-Date) - $t0).TotalSeconds; if ($wait -gt 0) { Start-Sleep -Milliseconds ([int]($wait * 1000)) }
        $m = Measure-Vetrina $br; $seq += $m['active']; if ($m['vis'] -ne 1) { $single = $false }
    }
    return [pscustomobject]@{ Seq = ($seq -join ','); Single = $single }
}
function Company-Field([string]$hostName, [string]$field) {
    return Get-Scalar ('SELECT ' + $field + " AS ksval FROM aziende WHERE url1 LIKE '%" + $hostName + "%' OR url2 LIKE '%" + $hostName + "%' ORDER BY id LIMIT 1;")
}

$backedUp = $false; $artId = ''; $copied = @{}
try {
    foreach ($f in $siteFiles) { Put-Site $f (Read-Repo $f) }
    # vetrina di prova: 3 articoli del listino pubblico con prezzo, con il primo bollino (novita: sempre visibile)
    $pub = [int](Company-Field $host1 'ListinoDefault')
    $bollId = Get-Scalar 'SELECT MIN(idBollino) AS ksval FROM bollini_vetrina;'
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_test_vetrina_backup', 'ks_test_vetrina_art');") -ne '0') { throw 'tabelle di salvataggio gia presenti sul LAB: non tocco la vetrina' }
    $null = Invoke-Sql 'CREATE TABLE ks_test_vetrina_backup AS SELECT * FROM vetrinainterna;' -Write
    $backedUp = $true
    $ids = @(Invoke-Sql ('SELECT v.id FROM vsuperarticoli v WHERE v.NListino = ' + $pub + ' AND v.PrezzoIvato > 0 ORDER BY v.id LIMIT 3;') | Where-Object { [string]$_ -match '^\d+$' })
    if ($ids.Count -ne 3) { throw 'meno di 3 articoli con prezzo nel listino pubblico del LAB' }
    $artId = [string]$ids[1]
    $null = Invoke-Sql ('DELETE FROM vetrinainterna; INSERT INTO vetrinainterna (idArticolo, frequenza, id_bollino) VALUES (' + $ids[0] + ', 1, ' + [int]$bollId + '), (' + $ids[1] + ', 1, ' + [int]$bollId + '), (' + $ids[2] + ', 1, ' + [int]$bollId + '); ' +
        'CREATE TABLE ks_test_vetrina_art AS SELECT id, Descrizione1, Codice FROM articoli WHERE id = ' + $artId + "; UPDATE articoli SET Descrizione1 = 'KS <b>prova</b> l''articolo', Codice = 'KS<i>7</i>' WHERE id = " + $artId + ';') -Write
    # i 4 bollini sempre dal percorso nuovo del repository; logo di prova (PNG generato) col nome dell'azienda del primo host
    $bDir = Join-Path $SitePath 'Public\assets\images\bollini'; if (-not (Test-Path -LiteralPath $bDir)) { New-Item -ItemType Directory -Path $bDir | Out-Null }
    foreach ($n in $bolliniNames) {
        $dst = Join-Path $bDir $n; $copied[$dst] = if (Test-Path -LiteralPath $dst) { [IO.File]::ReadAllBytes($dst) } else { $null }
        Copy-Item -LiteralPath (Join-Path $root ('Public\assets\images\bollini\' + $n)) -Destination $dst -Force
    }
    $logo1 = Company-Field $host1 'logoWeb'; $logo2 = Company-Field $host2 'logoWeb'
    if ($logo1 -notmatch '^[A-Za-z0-9_.-]+\.png$') { throw 'logo del primo host non adatto alla prova' }
    $lDir = Join-Path $SitePath 'Public\assets\images\logo'; $lFile = Join-Path $lDir $logo1
    $copied[$lFile] = if (Test-Path -LiteralPath $lFile) { [IO.File]::ReadAllBytes($lFile) } else { $null }
    $bmp = New-Object System.Drawing.Bitmap(600, 150); $g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::FromArgb(31, 41, 51)); $g.Dispose(); $bmp.Save($lFile, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $logo2Exists = ($logo2 -match '^[A-Za-z0-9_.-]+\.(svg|png|jpg|jpeg|gif|webp)$') -and (Test-Path -LiteralPath (Join-Path $lDir $logo2))

    # TV orizzontale 1920x1080
    $br = Open-Vetrina 1920 1080
    try {
        $m = Measure-Vetrina $br
        Check ($m['n'] -eq 3 -and $m['err'] -eq 0 -and $m['csp'] -eq 0 -and $m['ext'] -eq 0) ('T1 TV: 3 schede, nessun errore JavaScript, nessuna violazione CSP, nessuna risorsa esterna (errori ' + $m['err'] + ', csp ' + $m['csp'] + ', esterne ' + $m['ext'] + ')')
        Check (Test-Screen $m) ('T2 TV: testata sopra, una scheda che riempie la vetrina, foto, titolo, prezzo e invito nello schermo senza sovrapposizioni (fill ' + $m['fill'] + ', testata ' + $m['headOk'] + ', layout ' + $m['layout'] + ', invito ' + $m['invito'] + ', titolo a righe intere ' + $m['righe'] + ')')
        Check ($m['bollino'] -eq 3) ('T3 bollino caricato davvero dal percorso nuovo /Public/assets/images/bollini/ con la versione (' + $m['bollino'] + ')')
        Check ($m['marked'] -and $m['b'] -eq 0 -and $m['txt'] -match '<b>prova</b>' -and $m['txt'] -match "l'articolo" -and $m['ci'] -eq 0 -and $m['ctxt'] -match 'Codice KS<i>7</i>') 'T4 titolo e codice con markup resi come testo (scheda cercata per titolo)'
        Check (Test-Contrast $m) ('T8 contrasto almeno 4,5:1 sul fondo reale (minimo ' + [Math]::Round([double]$m['minRatio'], 2) + ' su ' + $m['nRatio'] + ' testi), prezzo rosso solo in offerta (' + $m['redWrong'] + ' errati)')
        $company1 = [string]$m['company']; $brand1 = [string]$m['logo']
        Check ($company1 -match '^\d+$' -and $brand1 -eq ('/Public/assets/images/logo/' + $logo1)) ('T9 primo host: azienda ' + $company1 + ', logo dell azienda caricato (' + $brand1 + ')')
        if ($ShotDir) { Save-KsScreenshot $br (Join-Path $ShotDir 'vetrina-tv.png') }
        $r = Rotation-Sequence $br
        Check ($r.Seq -eq '0,1,2,0' -and $r.Single) ('T5 rotazione ogni 10 secondi, giro completo e ritorno alla prima (' + $r.Seq + ')')
    } finally { Stop-KsBrowser $br }
    # totem verticale 1080x1920
    $br = Open-Vetrina 1080 1920
    try {
        $m = Measure-Vetrina $br
        if ($ShotDir) { Save-KsScreenshot $br (Join-Path $ShotDir 'vetrina-totem.png') }
        Check ((Test-Screen $m) -and (Test-Contrast $m) -and $m['err'] -eq 0 -and $m['csp'] -eq 0) ('T6 totem: testata sopra, foto sopra e testo sotto senza sovrapposizioni, contrasto, nessun errore (layout ' + $m['layout'] + ', titolo a righe intere ' + $m['righe'] + ', minimo ' + [Math]::Round([double]$m['minRatio'], 2) + ')')
    } finally { Stop-KsBrowser $br }
    # senza JavaScript, TV e totem
    foreach ($size in @(@(1920, 1080, 'TV'), @(1080, 1920, 'totem'))) {
        $br = Open-Vetrina $size[0] $size[1] -NoScript
        try {
            $m = Measure-Vetrina $br
            Check ($m['active'] -eq 0 -and (Test-Screen $m)) ('T7 senza JavaScript (' + $size[2] + '): resta visibile la prima scheda sotto la testata (' + $m['vis'] + ' visibili)')
        } finally { Stop-KsBrowser $br }
    }
    # secondo host: la sua azienda e il suo marchio, nessuno scambio col primo
    $br = Open-Vetrina 1920 1080 -HostName $host2
    try {
        $m = Measure-Vetrina $br
        if ($ShotDir) { Save-KsScreenshot $br (Join-Path $ShotDir 'vetrina-host2.png') }
        $brandOk = if ($logo2Exists) { [string]$m['logo'] -eq ('/Public/assets/images/logo/' + $logo2) } else { [string]$m['logo'] -eq '' -and ([string]$m['nome']).Trim().Length -gt 0 }
        Check ([string]$m['company'] -match '^\d+$' -and [string]$m['company'] -ne $company1 -and $brandOk -and [string]$m['logo'] -ne $brand1 -and $m['err'] -eq 0 -and $m['csp'] -eq 0) ('T10 secondo host: azienda ' + $m['company'] + ' diversa, marchio proprio (logo "' + $m['logo'] + '", nome presente ' + (([string]$m['nome']).Trim().Length -gt 0) + ')')
    } finally { Stop-KsBrowser $br }

    if (-not $SkipMutants) {
        $js = Read-Repo 'Public\assets\keepstore\js\vetrina-interna.js'; $css = Read-Repo 'Public\assets\keepstore\css\vetrina-interna.css'; $page = Read-Repo 'vetrina_interna.aspx'
        $rotation = { param($br) $r = Rotation-Sequence $br; return ($r.Seq -eq '0,1,2,0' -and $r.Single) }
        $mutants = @(
            @{ Id = 'MB1_NO_CYCLE'; File = 'Public\assets\keepstore\js\vetrina-interna.js'; Text = $js.Replace('(index + 1) % slides.length', 'Math.min(index + 1, slides.length - 1)'); Probe = $rotation },
            @{ Id = 'MB2_NO_INTERVAL'; File = 'Public\assets\keepstore\js\vetrina-interna.js'; Text = $js.Replace('}, slideMs);', '}, 100000000);'); Probe = $rotation },
            @{ Id = 'MB3_SPECIFICITY'; File = 'Public\assets\keepstore\css\vetrina-interna.css'; Text = [regex]::Replace($css, '(?s)\.ks-vetrina\.ks-vetrina--rotazione \.ks-slide:first-child:not\(\.ks-attiva\) \{.*?\}', ''); Probe = $rotation },
            @{ Id = 'MB4_TESTATA_DENTRO'; File = 'vetrina_interna.aspx'; Text = $page.Replace('<div class="ks-vetrina" id="ksVetrina">', '<div class="ks-vetrina" id="ksVetrina"><header class="ks-vetrina-testata"></header>'); NoScript = $true; Probe = { param($br) $m = Measure-Vetrina $br; return ($m['active'] -eq 0 -and (Test-Screen $m)) } },
            @{ Id = 'MB5_INVITO_SENZA_FONDO'; File = 'Public\assets\keepstore\css\vetrina-interna.css'; Text = $css.Replace('background: #1F2933;', 'background: transparent;'); Probe = { param($br) return (Test-Contrast (Measure-Vetrina $br)) } }
        )
        foreach ($mu in $mutants) {
            $orig = Read-Repo $mu.File
            if ($mu.Text -eq $orig) { Check $false ($mu.Id + ' mutazione non applicata'); continue }
            Put-Site $mu.File $mu.Text
            $br = if ($mu.ContainsKey('NoScript')) { Open-Vetrina 1920 1080 -NoScript } else { Open-Vetrina 1920 1080 }
            try { $passed = & $mu.Probe $br } finally { Stop-KsBrowser $br }
            Put-Site $mu.File $orig
            Check (-not $passed) ($mu.Id + ' sul sito: la prova la scopre')
        }
    }
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    if ($backedUp) {
        try {
            $sql = 'DELETE FROM vetrinainterna; INSERT INTO vetrinainterna SELECT * FROM ks_test_vetrina_backup; DROP TABLE ks_test_vetrina_backup;'
            if ($artId -ne '') { $sql += ' UPDATE articoli a INNER JOIN ks_test_vetrina_art b ON b.id = a.id SET a.Descrizione1 = b.Descrizione1, a.Codice = b.Codice; DROP TABLE IF EXISTS ks_test_vetrina_art;' }
            $null = Invoke-Sql $sql -Write
        } catch { $e2e.Add('ripristino vetrina') }
    }
    foreach ($k in @($copied.Keys)) { if ($null -ne $copied[$k]) { [IO.File]::WriteAllBytes($k, $copied[$k]) } else { Remove-Item -LiteralPath $k -Force -ErrorAction SilentlyContinue } }
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    try {
        $left = Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_test_vetrina_backup', 'ks_test_vetrina_art');"
        $marked = Get-Scalar "SELECT COUNT(*) AS ksval FROM articoli WHERE Descrizione1 LIKE 'KS <b>prova</b>%' OR Codice = 'KS<i>7</i>';"
        Check ($left -eq '0' -and $marked -eq '0') 'C99 vetrina e articolo del LAB rimessi, nessuna tabella di prova, file del sito, bollini e logo rimessi'
    } catch { $e2e.Add('C99') }
    Close-LabSite
}
if ($e2e.Count -gt 0) { Write-Host ('VETRINA_SCREEN FAIL (' + $e2e.Count + ')'); exit 1 }
Write-Host 'VETRINA_SCREEN PASS'
