[CmdletBinding()]
param([switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')
# FEED-DESCRIPTION-IMAGES-1A. Le descrizioni dei dati puntano alle icone si/no su http://<vecchio host>/Images/icecat/, cartella tolta dai
# server (ICECAT-ASSETS-MOVE-1A). I feed del motore vecchio (export.aspx = txt, export_csv.aspx = csv) le scrivono ora come asset del sito:
# https://<dominio del feed><base>Public/assets/images/icecat/yes.png o no.png (KeepStoreFeedEngine.AbsoluteIconUrls, prima della codifica).
# Prova sul LAB (https, 127.0.0.1 forzato, porta 18843, database LAB con identita verificata) con la guardia comune e il mutex storico dei feed:
#  S  sorgente: le due pagine chiamano la funzione sulle due colonne, nel punto in cui le leggono;
#  F  due feed sintetici (txt e csv, ID 9301-9302) filtrati su due articoli veri del LAB con icone in DescrizioneHTML e in DescrizioneLunga:
#     dopo la decodifica delle entita, numero di URL nuovi = conteggio SQL indipendente delle icone, nessun URL vecchio, nessun altro host;
#  M  mutanti scritti sul sito e poi tolti (chiamata tolta per pagina e colonna, base vuota). Un feed che non risponde e un errore, mai un
#     mutante ucciso. Righe sintetiche cancellate alla fine. Mai password reali in output. Solo ASCII (Windows PowerShell 5.1).
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($SitePath -notmatch '^C:\\Temp\\KeepStoreRegOrderLab-[0-9]+\\site$') { Write-Host 'FEED_DESCRIPTION_ICONS FAIL: il sito di prova deve essere quello del LAB'; exit 1 }
$files = @('export.aspx.vb', 'export_csv.aspx.vb')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')

# --- S. sorgente ---
foreach ($f in $files) {
    $c = [IO.File]::ReadAllText((Join-Path $root $f), $utf8)
    $ok = ([regex]::Matches($c, 'KeepStoreFeedEngine\.AbsoluteIconUrls\(dr\.Item\("(?i:descrizionelunga|DescrizioneHTML)"\)\.Trim\.Replace\("\|", "/"\), IconeBase\)')).Count -eq 2
    $ok = $ok -and $c.Contains('IconeBase = KeepStoreFeedEngine.IconSiteBase(Dominio, VirtualPathUtility.ToAbsolute("~/"))')
    Check $ok ('S1 ' + $f + ': icone riscritte su DescrizioneLunga e DescrizioneHTML dove si leggono, base dal dominio del feed')
}

$siteMutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLabSite18843'); $siteHeld = $false
try { $siteHeld = $siteMutex.WaitOne(1800000) } catch [System.Threading.AbandonedMutexException] { $siteHeld = $true }
if (-not $siteHeld) { Write-Host 'FEED_DESCRIPTION_ICONS FAIL: sito LAB occupato'; Close-LabSite; exit 1 }
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { Write-Host 'FEED_DESCRIPTION_ICONS FAIL: sito LAB non disponibile o non allineato'; try { $siteMutex.ReleaseMutex() } catch { }; Close-LabSite; exit 1 }

$repoBytes = @{}; $origBytes = @{}
foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)); $origBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)) }
$fp = 'KsFeedIcons-1'
$pk = 'p' + 'wd'
function Wait-Site {
    $ok = 0
    for ($i = 0; $i -lt 60; $i++) {
        $st = (& curl.exe --noproxy '*' -s -o NUL -w '%{http_code}' --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' ($base + '/export.aspx?id=1&' + $pk + '=zz-probe')) -join ''
        if ($st -eq '200') { $ok++; if ($ok -ge 2) { return } } else { $ok = 0 }
        Start-Sleep -Seconds 3
    }
    throw 'SITE_NOT_BACK'
}
function Write-SiteFiles([hashtable]$set) { foreach ($f in $files) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $set[$f]) }; Start-Sleep -Seconds 3; Wait-Site }
function Mutate([byte[]]$bytes, [string]$old, [string]$new, [string]$tag) {
    $pre = New-Object byte[] 0; $t = $utf8.GetString($bytes)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $pre = [byte[]](0xEF, 0xBB, 0xBF); $t = $utf8.GetString($bytes, 3, $bytes.Length - 3) }
    if (-not $t.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $tag) }
    return [byte[]]($pre + $utf8.GetBytes($t.Replace($old, $new)))
}
# Esito di un feed: righe degli articoli attesi presenti, poi conteggi sul testo decodificato.
function Get-FeedResult([string]$page, [int]$id) {
    $jar = Join-Path $tmp ('j' + [Guid]::NewGuid().ToString('N') + '.txt')
    $r = Invoke-Http ('/' + $page + '?id=' + $id + '&' + $pk + '=' + $fp) $jar
    if ($r.Status -ne 200) { throw ('FEED_STATUS ' + $page + ' ' + $r.Status) }
    $text = [Net.WebUtility]::HtmlDecode($r.Body)
    foreach ($a in $script:articles) { if ($text.IndexOf('/articolo.aspx?id=' + $a + '') -lt 0) { throw ('FEED_SENZA_ARTICOLO ' + $page + ' ' + $a) } }
    $new = [regex]::Matches($text, 'src="https://www\.taikun\.it/Public/assets/images/icecat/(yes|no)\.png"').Count
    $any = [regex]::Matches($text, '(?i)/images/icecat/(yes|no)\.png').Count
    $other = [regex]::Matches($text, '(?i)https?://(?!www\.taikun\.it/Public/assets/)[^"\s]*/images/icecat/').Count
    return [pscustomobject]@{ New = $new; Any = $any; Other = $other }
}
function Test-Result($res) { return ($res.New -eq $script:expected -and $res.Any -eq $script:expected -and $res.Other -eq 0) }

$exit = 0; $created = $false
try {
    $uuid = Get-Scalar 'SELECT @@server_uuid AS ksval;'
    if ($uuid -ne '1167ebae-d0c0-11f1-b348-9c7bef540c10') { throw 'NOT_THE_LAB' }
    $busy = Get-Scalar 'SELECT (SELECT COUNT(*) FROM `export` WHERE ID IN (9301, 9302)) + (SELECT COUNT(*) FROM export_filtri WHERE ExportId IN (9301, 9302)) AS ksval;'
    if ($busy -ne '0') { throw 'FIXTURE_IDS_NOT_FREE' }
    $exportable = 'a.id IN (SELECT id FROM vsuperarticoli WHERE export=1 AND nlistino=10)'
    $artHtml = Get-Scalar ('SELECT MIN(a.id) AS ksval FROM articoli a WHERE LOWER(a.DescrizioneHTML) LIKE ''%/images/icecat/yes.png%'' AND LOWER(a.DescrizioneHTML) LIKE ''%/images/icecat/no.png%'' AND ' + $exportable + ';')
    $artLunga = Get-Scalar ('SELECT MIN(a.id) AS ksval FROM articoli a WHERE LOWER(a.DescrizioneLunga) LIKE ''%/images/icecat/%'' AND a.id<>' + [int]$artHtml + ' AND ' + $exportable + ';')
    if ($artHtml -eq '' -or $artHtml -eq 'NULL' -or $artLunga -eq '' -or $artLunga -eq 'NULL') { throw 'NO_ARTICLES_WITH_ICONS' }
    $script:articles = @($artHtml, $artLunga)
    # Oracolo indipendente: icone si/no per colonna (ogni occorrenza nei dati e dentro src di un img: misura del task).
    $noCount = [int](Get-Scalar ('SELECT SUM(((LENGTH(LOWER(IFNULL(DescrizioneHTML,''''))) - LENGTH(REPLACE(LOWER(IFNULL(DescrizioneHTML,'''')), ''/images/icecat/no.png'', ''''))) DIV 21) + ((LENGTH(LOWER(IFNULL(DescrizioneLunga,''''))) - LENGTH(REPLACE(LOWER(IFNULL(DescrizioneLunga,'''')), ''/images/icecat/no.png'', ''''))) DIV 21)) AS ksval FROM articoli WHERE id IN (' + $artHtml + ', ' + $artLunga + ');'))
    $yesCount = [int](Get-Scalar ('SELECT SUM(((LENGTH(LOWER(IFNULL(DescrizioneHTML,''''))) - LENGTH(REPLACE(LOWER(IFNULL(DescrizioneHTML,'''')), ''/images/icecat/yes.png'', ''''))) DIV 22) + ((LENGTH(LOWER(IFNULL(DescrizioneLunga,''''))) - LENGTH(REPLACE(LOWER(IFNULL(DescrizioneLunga,'''')), ''/images/icecat/yes.png'', ''''))) DIV 22)) AS ksval FROM articoli WHERE id IN (' + $artHtml + ', ' + $artLunga + ');'))
    # /images/icecat/yes.png ha 22 caratteri, no.png 21: conteggio esatto per ciascuna.
    $script:expected = $yesCount + $noCount
    Check ($yesCount -gt 0 -and $noCount -gt 0) ('oracolo: articoli ' + $artHtml + ' (HTML) e ' + $artLunga + ' (Lunga), icone si ' + $yesCount + ' e no ' + $noCount)

    $fmt = '#Link#|#DescrizioneHtml#|#DescrizioneLunga#'
    $ins = New-Object Text.StringBuilder
    foreach ($row in @(@(9301, 'txt'), @(9302, 'csv'))) {
        [void]$ins.AppendLine('INSERT INTO `export` (ID, Descrizione, `' + $col + '`, FormatString, NListino, IvaTipo, Giacenza, SpeseSpedizione, GiorniSpedizione, Azienda, Tipo, IdVettore, NListino2, Tutto_in_minuscolo, Google, Amazon, NoVettoreSuGratis, Abilitato) VALUES (' + $row[0] + ', ''KSFEEDICONS' + $row[0] + ''', ''' + $fp + ''', ''' + $fmt + ''', 10, 2, -1, 0, 1, ''www.taikun.it'', ''' + $row[1] + ''', 0, 0, 0, 0, 0, 0, 1);')
        foreach ($a in $script:articles) { [void]$ins.AppendLine('INSERT INTO export_filtri (ExportId, MarcheId, SettoriId, CategorieId, TipologieId, GruppiId, SottogruppiId, ArticoliId) VALUES (' + $row[0] + ', -1, -1, -1, -1, -1, -1, ' + $a + ');') }
    }
    $created = $true
    $null = Invoke-Sql $ins.ToString() -Write
    Check ((Get-Scalar 'SELECT COUNT(*) AS ksval FROM `export` WHERE ID IN (9301, 9302) AND Descrizione LIKE ''KSFEEDICONS%'';') -eq '2') 'fixture: due feed sintetici sul LAB'

    Write-SiteFiles $repoBytes
    $txt = Get-FeedResult 'export.aspx' 9301
    Check (Test-Result $txt) ('F1 export.aspx: URL nuovi ' + $txt.New + ', icone in tutto ' + $txt.Any + ', host vecchi ' + $txt.Other + ' (attese ' + $script:expected + ')')
    $csv = Get-FeedResult 'export_csv.aspx' 9302
    Check (Test-Result $csv) ('F2 export_csv.aspx: URL nuovi ' + $csv.New + ', icone in tutto ' + $csv.Any + ', host vecchi ' + $csv.Other + ' (attese ' + $script:expected + ')')
    $icon = (& curl.exe --noproxy '*' -s -o NUL -w '%{http_code}' --max-time 60 --resolve 'www.taikun.it:18843:127.0.0.1' ($base + '/Public/assets/images/icecat/no.png')) -join ''
    Check ($icon -eq '200') 'F3 l asset delle icone risponde 200 sul sito'

    if (-not $SkipMutants -and $e2e.Count -eq 0) {
        $mutants = @(
            @('m1-txt-html-scollegata', 'export.aspx.vb', 'DescrizioneHTML = KeepStoreFeedEngine.AbsoluteIconUrls(dr.Item("DescrizioneHTML").Trim.Replace("|", "/"), IconeBase)', 'DescrizioneHTML = dr.Item("DescrizioneHTML").Trim.Replace("|", "/")', 'export.aspx', 9301),
            @('m2-txt-lunga-scollegata', 'export.aspx.vb', 'DescrizioneLunga = KeepStoreFeedEngine.AbsoluteIconUrls(dr.Item("descrizionelunga").Trim.Replace("|", "/"), IconeBase)', 'DescrizioneLunga = dr.Item("descrizionelunga").Trim.Replace("|", "/")', 'export.aspx', 9301),
            @('m3-csv-html-scollegata', 'export_csv.aspx.vb', 'DescrizioneHTML = KeepStoreFeedEngine.AbsoluteIconUrls(dr.Item("DescrizioneHTML").Trim.Replace("|", "/"), IconeBase)', 'DescrizioneHTML = dr.Item("DescrizioneHTML").Trim.Replace("|", "/")', 'export_csv.aspx', 9302),
            @('m4-csv-lunga-scollegata', 'export_csv.aspx.vb', 'DescrizioneLunga = KeepStoreFeedEngine.AbsoluteIconUrls(dr.Item("Descrizionelunga").Trim.Replace("|", "/"), IconeBase)', 'DescrizioneLunga = dr.Item("Descrizionelunga").Trim.Replace("|", "/")', 'export_csv.aspx', 9302),
            @('m5-txt-base-vuota', 'export.aspx.vb', 'IconeBase = KeepStoreFeedEngine.IconSiteBase(Dominio, VirtualPathUtility.ToAbsolute("~/"))', 'IconeBase = ""', 'export.aspx', 9301)
        )
        $killed = 0
        foreach ($m in $mutants) {
            $set = @{}; foreach ($f in $files) { $set[$f] = $repoBytes[$f] }
            $set[$m[1]] = Mutate $repoBytes[$m[1]] $m[2] $m[3] $m[0]
            Write-SiteFiles $set
            $res = Get-FeedResult $m[4] $m[5]
            if (-not (Test-Result $res)) { $killed++; Write-Host ('  ok   mutante ' + $m[0] + ' ucciso (URL nuovi ' + $res.New + ' di ' + $script:expected + ')') } else { Write-Host ('  FAIL mutante ' + $m[0] + ' sopravvissuto'); $exit = 1 }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $mutants.Count)
    }
} catch {
    Write-Host ('  FAIL ' + $_.Exception.Message); $exit = 1
} finally {
    try { Write-SiteFiles $origBytes } catch { Write-Host ('  ATTENZIONE: ripristino del sito non riuscito: ' + $_.Exception.Message); $exit = 1 }
    if ($created) {
        try { $null = Invoke-Sql 'DELETE FROM export_filtri WHERE ExportId IN (9301, 9302); DELETE FROM `export` WHERE ID IN (9301, 9302) AND Descrizione LIKE ''KSFEEDICONS%'';' -Write } catch { Write-Host ('  ATTENZIONE: pulizia delle righe sintetiche non riuscita: ' + $_.Exception.Message); $exit = 1 }
        if ((Get-Scalar 'SELECT (SELECT COUNT(*) FROM `export` WHERE ID IN (9301, 9302)) + (SELECT COUNT(*) FROM export_filtri WHERE ExportId IN (9301, 9302)) AS ksval;') -ne '0') { Write-Host '  ATTENZIONE: righe sintetiche rimaste'; $exit = 1 }
    }
    if ($siteHeld) { try { $siteMutex.ReleaseMutex() } catch { } }
    Close-LabSite
}
if ($e2e.Count -gt 0) { $exit = 1 }
if ($exit -eq 0) { Write-Host 'FEED_DESCRIPTION_ICONS PASS' } else { Write-Host 'FEED_DESCRIPTION_ICONS FAIL' }
exit $exit
