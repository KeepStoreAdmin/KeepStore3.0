[CmdletBinding()]
param([string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# SETTORI-LIST-STARTUP-1A. La prima pagina di ogni visitatore nuovo andava in errore (ArgumentOutOfRangeException in Settore.controllaSottoLivelli,
# chiamata da Page_Init del master) quando due righe consecutive avevano lo stesso nome di settore e di categoria (o di tipologia) e il nodo non
# aveva figli: per esempio due categorie omonime senza articoli, tipico di un sito nuovo. La lista era scritta in sessione e mai usata (il menu viene
# da CatalogMenuProvider): la chiamata e le tre classi (Settore, Categoria, SottoLivello) sono state tolte.
# Prova sul LAB (https, 127.0.0.1, porta 18843) con la guardia comune, richieste SENZA cookie (ogni richiesta e una sessione nuova):
#  1. sorgente: nessuna chiamata, classi cancellate, nessun riferimento nei file del sito;
#  2. base: con il codice nuovo la HOME ha i collegamenti ai settori del menu;
#  3. righe di prova (settore 99001 con due categorie omonime senza articoli e una categoria con nome NULL), poi il codice della stable 499bce83
#     rimesso sul sito (riavvio dell'applicazione: la cache del menu si svuota): le pagine vanno in errore e il registro eventi riporta
#     ArgumentOutOfRangeException in Settore.controllaSottoLivelli (mutante ucciso solo con questa firma);
#  4. codice nuovo rimesso (altro riavvio): le pagine tornano 200 con lo stesso menu della base;
#  5. finally: righe di prova cancellate, contatori AUTO_INCREMENT rimessi ai valori letti prima, file del sito originali.
# Disponibilita del sito misurata su search_complete.aspx (ponte senza master, 301): non dipende dalla lista dei settori. Solo ASCII (PS 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($SitePath -notmatch '^C:\\Temp\\KeepStoreRegOrderLab-[0-9]+\\site$') { Write-Host 'SETTORI_LIST_STARTUP FAIL: il sito di prova deve essere quello del LAB'; exit 1 }
$files = @('Page.master.vb', 'App_Code\Settore.vb', 'App_Code\Categoria.vb', 'App_Code\SottoLivello.vb')
$oldSha = '499bce83ebdbfbe5a6811224e516a761b44ea96e'
$e2e = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $e2e.Add($name) } }

# --- 1. sorgente ---
$master = [IO.File]::ReadAllText((Join-Path $root 'Page.master.vb'), $utf8)
Check ($master -notmatch 'creaListaSettori' -and $master -notmatch '(?i)"ListaSettori"') 'S1 il master non costruisce piu la lista dei settori'
Check (-not (Test-Path -LiteralPath (Join-Path $root 'App_Code\Settore.vb')) -and -not (Test-Path -LiteralPath (Join-Path $root 'App_Code\Categoria.vb')) -and -not (Test-Path -LiteralPath (Join-Path $root 'App_Code\SottoLivello.vb'))) 'S2 le classi Settore, Categoria e SottoLivello non esistono piu'
$refs = @(& git -C $root grep -l -E 'creaListaSettori|\("ListaSettori"\)|New (Settore|Categoria|SottoLivello)\b|As (Settore|Categoria|SottoLivello)\b|Of (Settore|Categoria|SottoLivello)\)|Inherits SottoLivello' -- '*.vb' '*.aspx' '*.ascx' '*.master' '*.asax' '*.ashx' '*.asmx')
$gitExit = $LASTEXITCODE
Check ($gitExit -eq 1 -and $refs.Count -eq 0) ('S3 nessun file del sito usa la lista o le classi tolte (git grep uscita ' + $gitExit + ': ' + ($refs -join ', ') + ')')

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { Write-Host 'SETTORI_LIST_STARTUP FAIL: sito LAB non disponibile o non allineato'; exit 1 }

$tmp = Join-Path $env:TEMP ('ks-settori-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$labSql = Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1'
function Invoke-Sql([string]$sql, [switch]$Write) {
    $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
    try { $out = @(& $labSql -SqlFile $f -Write:$Write) } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
    $text = ($out -join "`n")
    if ($text -notmatch 'client exit=0') { throw ('SQL_FAILED ' + ($text -split "`n" | Select-Object -First 3) -join ' ') }
    return $text
}
function Get-Scalar([string]$sql) { $o = @((Invoke-Sql $sql) -split "`r?`n" | Where-Object { $_.Trim() -ne '' }); return ([string]$o[$o.Count - 1]).Trim() }

$repoBytes = @{}; $origBytes = @{}; $oldBytes = @{}
foreach ($f in $files) {
    $rp = Join-Path $root $f
    $repoBytes[$f] = if (Test-Path -LiteralPath $rp) { [IO.File]::ReadAllBytes($rp) } else { $null }
    $sp = Join-Path $SitePath $f
    $origBytes[$f] = if (Test-Path -LiteralPath $sp) { [IO.File]::ReadAllBytes($sp) } else { $null }
    $of = Join-Path $tmp ([IO.Path]::GetFileName($f))
    & cmd.exe /c ('git -C "' + $root + '" show ' + $oldSha + ':' + $f.Replace('\', '/') + ' > "' + $of + '"')
    if ($LASTEXITCODE -ne 0) { throw ('GIT_SHOW_FAILED ' + $f) }
    $oldBytes[$f] = [IO.File]::ReadAllBytes($of)
}

$base = 'https://www.taikun.it:18843'
function Invoke-Raw([string]$path) {
    $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt'); $out = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N') + '.html')
    $code = (& curl.exe --noproxy '*' -s --max-time 180 --resolve 'www.taikun.it:18843:127.0.0.1' -D $hdr -o $out -w '%{http_code}' ($base + $path)) -join ''
    $h = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
    $loc = ''; $m = [regex]::Match($h, '(?im)^Location:\s*(\S+)'); if ($m.Success) { $loc = $m.Groups[1].Value }
    $body = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllText($out) } else { '' }
    Remove-Item -LiteralPath $hdr, $out -Force -ErrorAction SilentlyContinue
    $st = 0; [void][int]::TryParse($code, [ref]$st)
    return @{ Status = $st; Location = $loc; Body = $body }
}
# Sito pronto: il ponte senza master risponde 301 due volte di fila (l'applicazione e compilata).
function Wait-Site {
    $ok = 0
    for ($i = 0; $i -lt 60; $i++) {
        $st = 0; try { $st = (Invoke-Raw '/search_complete.aspx').Status } catch { $st = 0 }
        if ($st -eq 301) { $ok++; if ($ok -ge 2) { return } } else { $ok = 0 }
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
# Settori distinti nel menu della HOME (collegamenti articoli.aspx?st=N).
function Get-MenuSectors([string]$html) { return @([regex]::Matches($html, 'href="articoli\.aspx\?st=([0-9]+)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique) }
# Pagine per un visitatore nuovo: numero di pagine in errore e settori del menu nella HOME.
function Get-Pages {
    $bad = 0; $sectors = @()
    foreach ($p in @('/Default.aspx', '/articoli.aspx', '/privacy.aspx')) {
        $r = Invoke-Raw $p
        if (-not (($r.Status -eq 200) -and ($r.Location -notmatch 'InternalError') -and ($r.Body -notmatch 'Server Error in'))) { $bad++ }
        if ($p -eq '/Default.aspx' -and $r.Status -eq 200) { $sectors = Get-MenuSectors $r.Body }
    }
    return @{ Bad = $bad; Sectors = $sectors }
}
function Get-SettoreErrors([datetime]$since) {
    $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1309; StartTime = $since } -ErrorAction SilentlyContinue |
            Where-Object { $_.ProviderName -like 'ASP.NET*' -and $_.Message -match 'ArgumentOutOfRangeException' -and $_.Message -match 'Settore\.controllaSottoLivelli' -and $_.Message -match [regex]::Escape($SitePath) })
    return $ev.Count
}

# --- rifiuti PRIMA del try: LAB giusto, id di prova liberi, contatori letti ---
if ((Get-Scalar 'SELECT @@server_uuid AS ksval;') -ne '1167ebae-d0c0-11f1-b348-9c7bef540c10') { Write-Host 'SETTORI_LIST_STARTUP FAIL: NOT_THE_LAB'; exit 1 }
if ((Get-Scalar 'SELECT (SELECT COUNT(*) FROM settori WHERE id = 99001) + (SELECT COUNT(*) FROM categorie WHERE id IN (99001, 99002, 99003) OR SettoriId = 99001) AS ksval;') -ne '0') { Write-Host 'SETTORI_LIST_STARTUP FAIL: FIXTURE_IDS_NOT_FREE (righe 99001-99003 gia presenti: controllare a mano)'; exit 1 }
$aiSql = "SELECT CONCAT((SELECT AUTO_INCREMENT FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'settori'), '|', (SELECT AUTO_INCREMENT FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie')) AS ksval;"
# information_schema.TABLES puo restituire un valore in cache: nella stessa sessione la scadenza delle statistiche va a 0
$aiBefore = Get-Scalar ('SET SESSION information_schema_stats_expiry = 0; ' + $aiSql)
if ($aiBefore -notmatch '^[0-9]+\|[0-9]+$') { Write-Host ('SETTORI_LIST_STARTUP FAIL: AUTO_INCREMENT non leggibile (' + $aiBefore + ')'); exit 1 }
$aiParts = $aiBefore.Split('|')

$fixture = $false
$exit = 0
try {
    # --- 2. base ---
    Write-SiteFiles $repoBytes
    $b = Get-Pages
    Check ($b.Bad -eq 0 -and $b.Sectors.Count -ge 1) ('B1 base: pagine 200 e ' + $b.Sectors.Count + ' settori nel menu della HOME')
    # --- 3. righe di prova + codice della stable ---
    $fixture = $true
    $null = Invoke-Sql ("INSERT INTO settori (id, Codice, Descrizione, Abilitato, Ordinamento, Predefinito, Img) VALUES (99001, 'KSPROVA', 'KS prova settori', 1, 10007, 0, NULL);`n" +
        "INSERT INTO categorie (id, SettoriId, Codice, Descrizione, Abilitato, Ordinamento) VALUES (99001, 99001, 'KSP1', 'KS prova doppia', 1, 1), (99002, 99001, 'KSP2', 'KS prova doppia', 1, 2), (99003, 99001, 'KSP3', NULL, 1, 3);") -Write
    Check ((Get-Scalar "SELECT COUNT(*) AS ksval FROM categorie WHERE SettoriId = 99001;") -eq '3') 'F1 settore di prova con due categorie omonime senza articoli e una categoria senza nome'
    $t0 = (Get-Date).AddSeconds(-2)
    Write-SiteFiles $oldBytes
    $m = Get-Pages
    Start-Sleep -Seconds 2
    $sig = Get-SettoreErrors $t0
    Check ($m.Bad -ge 1 -and $sig -ge 1) ('M1 codice della stable: ' + $m.Bad + ' pagine in errore, ' + $sig + ' eventi ArgumentOutOfRangeException in Settore.controllaSottoLivelli (mutante ucciso solo con la firma)')
    # --- 4. codice nuovo ---
    $t1 = Get-Date
    Write-SiteFiles $repoBytes
    $g = Get-Pages
    Start-Sleep -Seconds 2
    $sig2 = Get-SettoreErrors $t1
    $missing = @($b.Sectors | Where-Object { $g.Sectors -notcontains $_ })
    Check ($g.Bad -eq 0 -and $sig2 -eq 0) ('G1 codice nuovo con le stesse righe di prova: pagine 200 (errori ' + $g.Bad + '), nessun evento della lista (' + $sig2 + ')')
    Check ($missing.Count -eq 0 -and $g.Sectors.Count -ge $b.Sectors.Count) ('G2 menu della HOME conservato: ' + $g.Sectors.Count + ' settori, mancanti rispetto alla base: ' + ($missing -join ','))
} catch {
    Write-Host ('  FAIL ' + $_.Exception.Message); $exit = 1
} finally {
    if ($fixture) {
        try {
            $null = Invoke-Sql ("DELETE FROM categorie WHERE id IN (99001, 99002, 99003) AND SettoriId = 99001;`nDELETE FROM settori WHERE id = 99001;`n" +
                'ALTER TABLE settori AUTO_INCREMENT = ' + [int]$aiParts[0] + ";`nALTER TABLE categorie AUTO_INCREMENT = " + [int]$aiParts[1] + ';') -Write
            $left = Get-Scalar 'SELECT (SELECT COUNT(*) FROM settori WHERE id = 99001) + (SELECT COUNT(*) FROM categorie WHERE id IN (99001, 99002, 99003) OR SettoriId = 99001) AS ksval;'
            $aiAfter = Get-Scalar ('SET SESSION information_schema_stats_expiry = 0; ' + $aiSql)
            if ($left -ne '0') { throw 'FIXTURE_NOT_REMOVED' }
            if ($aiAfter -ne $aiBefore) { throw ('AUTO_INCREMENT_NOT_RESTORED prima=' + $aiBefore + ' dopo=' + $aiAfter) }
            Write-Host ('  ok   Z1 righe di prova tolte, AUTO_INCREMENT rimessi (' + $aiAfter + ')')
        } catch { Write-Host ('  ATTENZIONE: ripristino del database non completo: ' + $_.Exception.Message); $exit = 1 }
    }
    try { Write-SiteFiles $origBytes } catch { Write-Host ('  ATTENZIONE: ripristino del sito non riuscito: ' + $_.Exception.Message); $exit = 1 }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($e2e.Count -gt 0) { $exit = 1 }
if ($exit -eq 0) { Write-Host 'SETTORI_LIST_STARTUP PASS' } else { Write-Host 'SETTORI_LIST_STARTUP FAIL' }
exit $exit
