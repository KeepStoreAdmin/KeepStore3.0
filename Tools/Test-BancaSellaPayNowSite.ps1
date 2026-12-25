[CmdletBinding()]
param([switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# BANCASELLA-PAYNOW-START-1A. "Paga ora" con carta di un ordine gia creato: il link porta l'importo esatto dell'ordine, bancasella.aspx aperta senza il parametro pf non va in errore e arriva
# fino alla scelta del negozio della banca. Prova HTTP sul sito LAB (https, 127.0.0.1, porta 18843, utente di prova) col link vero del dettaglio ordine.
# LA BANCA NON VIENE MAI CHIAMATA: il negozio dell'azienda e reso non attivo (e riletto) prima di seguire il link con l'importo giusto; con il negozio
# attivo si prova solo un importo sbagliato, rifiutato prima del tentativo. Dati e file del sito rimessi com'erano. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$siteFiles = @('bancasella.aspx.vb', 'documentidettaglio.aspx.vb')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
$sitePage = Join-Path $SitePath $siteFiles[0]; $siteDetail = Join-Path $SitePath $siteFiles[1]
$original = @{}; $repo = @{}
foreach ($f in $siteFiles) { $original[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)); $repo[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
$repoBytes = $repo[$siteFiles[0]]
$generic = 'Pagamento non disponibile.'
$noShop = 'Pagamento con carta non disponibile in questo momento.'
$anon = Join-Path $tmp 'anon.txt'; $jar = Join-Path $tmp 'auth.txt'
$shopId = ''; $logStart = ''; $attempts = ''

# Dopo ogni cambio la pagina si ricompila e il sito puo riavviarsi (sessioni perse): prima si compila da anonimo, poi si rifa l'accesso.
function Set-Page([byte[]]$bytes) {
    [IO.File]::WriteAllBytes($sitePage, $bytes); Start-Sleep -Seconds 2
    $null = Invoke-Http '/bancasella.aspx?pf=' $anon; Start-Sleep -Seconds 1
    Remove-Item -LiteralPath $jar -Force -ErrorAction SilentlyContinue
    $null = Invoke-Login $jar $false
}
function Get-LinkValues([string]$url) {
    $q = [Uri]::UnescapeDataString($url)
    return ([regex]::Match($q, 'amount=([^&]+)').Groups[1].Value + '|' + [regex]::Match($q, 'shopTransactionId=([^&]+)').Groups[1].Value)
}
function Get-DetailLink([string]$id) {
    $d = Invoke-Http ('/documentidettaglio.aspx?id=' + $id) $jar
    $x = [regex]::Match($d.Body, '/bancasella\.aspx\?[^"''\s<>]+')
    if ($d.Status -ne 200 -or -not $x.Success) { return '' }
    return [Net.WebUtility]::HtmlDecode($x.Value)
}
function Get-Page([string]$path, [string]$j) {
    $r = Invoke-Http $path $j
    if ($r.Location -match '(?i)sella\.it') { throw 'BANK_REDIRECT_NOT_EXPECTED' }
    return $r
}
function Get-Shown($r) {
    if ($r.Status -ne 200) { return ('stato ' + $r.Status + ' ' + ($r.Location -replace '\?.*$', '')) }
    $text = [Net.WebUtility]::HtmlDecode($r.Body)
    if ($text.Contains($noShop)) { return 'NOSHOP' }
    if ($text.Contains($generic)) { return 'GENERIC' }
    return 'altro'
}
function Get-Failures {
    $f = New-Object Collections.Generic.List[string]
    $cases = @(
        @('P01 nessun parametro', '/bancasella.aspx', $anon, 'GENERIC'),
        @('P02 visitatore col link di un ordine', $link, $anon, 'GENERIC'),
        @('P03 pf vuoto', '/bancasella.aspx?pf=', $anon, 'GENERIC'),
        @('P04 pf inventato', '/bancasella.aspx?pf=prova', $jar, 'GENERIC'),
        @('P05 cliente col link vero, negozio della banca non attivo', $link, $jar, 'NOSHOP'),
        @('P06 cliente, ordine di un altro numero', ($link -replace 'shopTransactionId=\d+', 'shopTransactionId=1'), $jar, 'GENERIC'),
        @('P07 pf inventato insieme a un ordine valido: vale solo pf', ($link + '&pf=prova'), $jar, 'GENERIC')
    )
    foreach ($c in $cases) { $got = Get-Shown (Get-Page $c[1] $c[2]); if ($got -ne $c[3]) { $f.Add($c[0] + ': ' + $got) } }
    return $f.ToArray()
}
try {
    [IO.File]::WriteAllBytes($siteDetail, $repo[$siteFiles[1]])
    Set-Page $repoBytes
    $doc = Get-Scalar ("SELECT d.id AS ksval FROM documenti d JOIN login l ON l.UtentiId = d.UtentiId JOIN pagamentitipo p ON p.id = d.PagamentiTipoId JOIN documentipie t ON t.DocumentiId = d.id " +
        "WHERE l.UserName = '" + $testUser + "' AND p.OnLine = 3 AND d.Pagato = 0 AND d.StatiId NOT IN (0, 3) AND t.TotaleDocumento > 0 ORDER BY d.id DESC LIMIT 1;")
    if ($doc -notmatch '^\d+$') { throw 'NO_UNPAID_CARD_ORDER_FOR_TEST_USER' }
    $link = Get-DetailLink $doc
    Check ($link -ne '') 'N01 il dettaglio dell''ordine offre il link "Paga ora" con carta'
    if ($link -eq '') { throw 'NO_PAYNOW_LINK' }
    # il link porta importo e riferimento del documento: gli stessi valori che la pagina confronta prima di creare il tentativo
    $want = Get-Scalar ("SELECT CONCAT(CAST(ROUND(CAST(t.TotaleDocumento AS DECIMAL(20,6)), 2) AS DECIMAL(15,2)), '|', d.NDocumento, '/', YEAR(d.DataDocumento)) AS ksval FROM documenti d JOIN documentipie t ON t.DocumentiId = d.id WHERE d.id = " + $doc + ";")
    $have = Get-LinkValues $link
    Check ($want -ne '' -and $have -eq $want) ('N05 importo e riferimento del link uguali al documento (' + $have + ' ; ' + $want + ')')
    $shopId = Get-Scalar ("SELECT b.id AS ksval FROM bancasella_impostazioni_azienda b JOIN documenti d ON d.AziendeId = b.AziendeId AND d.PagamentiTipoId = b.PagamentiTipoId WHERE d.id = " + $doc + " AND b.Attivo = 1;")
    if ($shopId -notmatch '^\d+$') { $shopId = ''; throw 'NO_ACTIVE_SHOP_ROW' }
    $logStart = Get-Scalar 'SELECT COALESCE(MAX(idLog), 0) AS ksval FROM bancasella_log;'
    $attempts = Get-Scalar 'SELECT COUNT(*) AS ksval FROM bancasella_tentativi;'
    # negozio attivo, importo sbagliato: supera la scelta del negozio e si ferma prima del tentativo
    $wrong = [regex]::Replace($link, 'amount=[^&]+', 'amount=999999.99')
    if ($wrong -eq $link) { throw 'AMOUNT_NOT_REPLACED' }
    Check ((Get-Shown (Get-Page $wrong $jar)) -eq 'GENERIC') 'N02 importo diverso dal totale: rifiutato'
    $null = Invoke-Sql ('UPDATE bancasella_impostazioni_azienda SET Attivo = 0 WHERE id = ' + $shopId + ';') -Write
    if ((Get-Scalar ('SELECT COUNT(*) AS ksval FROM bancasella_impostazioni_azienda b JOIN documenti d ON d.AziendeId = b.AziendeId WHERE d.id = ' + $doc + ' AND b.Attivo = 1;')) -ne '0') { throw 'SHOP_STILL_ACTIVE' }
    $bad = @(Get-Failures)
    $signed = Get-Scalar ("SELECT COUNT(*) AS ksval FROM bancasella_log WHERE idLog > " + $logStart + " AND Log LIKE 'StartConfig: idDocumento=" + $doc + ";%' AND Log LIKE '%NO_SHOP%';")
    if ($signed -ne '1') { $bad += ('P05 non e arrivata alla scelta del negozio (righe nel registro: ' + $signed + ')') }
    foreach ($b in $bad) { Write-Host ('       ' + $b) }
    Check ($bad.Count -eq 0) 'N03 sette casi: messaggio al cliente, mai pagina di errore'
    if ($bad.Count -eq 0 -and -not $SkipMutants) {
        $text = $utf8.GetString($repoBytes)
        $good = 'If Not String.IsNullOrEmpty(payFirstKey) Then'
        $muts = [ordered]@{ 'M1 lettura senza guardia' = 'If payFirstKey.Length > 0 Then'; 'M2 condizione invertita' = 'If String.IsNullOrEmpty(payFirstKey) Then'; 'M3 sempre pagamento anticipato' = 'If True Then'; 'M4 pagamento anticipato mai scelto' = 'If False Then' }
        foreach ($k in $muts.Keys) {
            if (-not $text.Contains($good)) { throw 'MUTATION_NOT_APPLIED' }
            Set-Page $utf8.GetBytes($text.Replace($good, $muts[$k]))
            $r = @(Get-Failures)
            Check ($r.Count -gt 0) ('MUTANTE ' + $k + ' preso (' + $r.Count + ')')
            # la pagina giusta deve tornare a rispondere con la stessa sessione: un riavvio del sito non conta come mutante preso
            Set-Page $repoBytes
            if ((Get-Shown (Get-Page $link $jar)) -ne 'NOSHOP') { throw ('SITE_NOT_BACK_AFTER ' + $k) }
        }
        $dt = $utf8.GetString($repo[$siteFiles[1]]); $numeric = 'If TypeOf value Is Decimal OrElse TypeOf value Is Double OrElse'
        if (-not $dt.Contains($numeric)) { throw 'MUTATION_NOT_APPLIED' }
        [IO.File]::WriteAllBytes($siteDetail, $utf8.GetBytes($dt.Replace($numeric, 'If TypeOf value Is Decimal OrElse')))
        Start-Sleep -Seconds 2; $null = Get-DetailLink $doc; Set-Page $repoBytes
        $mutant = Get-DetailLink $doc
        Check ($mutant -ne '' -and (Get-LinkValues $mutant) -ne $want) ('MUTANTE M5 importo riletto dal testo preso (' + (Get-LinkValues $mutant) + ')')
    }
    Check ((Get-Scalar 'SELECT COUNT(*) AS ksval FROM bancasella_tentativi;') -eq $attempts) 'N04 nessun tentativo di pagamento creato'
} catch { Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione') }
finally {
    if ($shopId -ne '') {
        $null = Invoke-Sql ('UPDATE bancasella_impostazioni_azienda SET Attivo = 1 WHERE id = ' + $shopId + ';') -Write
        Check ((Get-Scalar ('SELECT Attivo + 0 AS ksval FROM bancasella_impostazioni_azienda WHERE id = ' + $shopId + ';')) -eq '1') 'N98 negozio della banca di nuovo attivo'
    }
    if ($logStart -match '^\d+$') { $null = Invoke-Sql ("DELETE FROM bancasella_log WHERE idLog > " + $logStart + " AND Log LIKE 'StartConfig:%';") -Write }
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $original[$f]) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($e2e.Count -gt 0) { Write-Host ('BANCASELLA_PAYNOW_SITE FAIL: ' + $e2e.Count); exit 1 }
Write-Host 'BANCASELLA_PAYNOW_SITE PASS'
exit 0
