[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB (utente PROVA): scorta minima di prova su 20063 e riga di wishlist rimesse come prima alla fine.
    [switch]$Lab
)

# CATALOG-AVAILABILITY-THRESHOLD-1A - "Pochi pezzi" usa solo la soglia dell'azienda (aziende.DispoMinima, default 2) su tutto il sito
# (decisione PO 07/12/2026): la scorta minima del gestionale (articoli_giacenze.ScortaMinima) e un livello di riordino interno.
# Prima: scheda prodotto, confronto, suggerimenti, esportazioni e wishlist usavano ScortaMinima se > 0, catalogo e correlati no.
# Parte sorgente con mutazioni (sempre); parte -Lab: HTTP reale sul LAB. Solo ASCII.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
}
function Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    if (-not $text.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    return $text.Replace($old, $new)
}
function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i + $end.Length)
}
function Flat([string]$s) { return [regex]::Replace($s, '\s+', ' ') }

$helperSrc = Read-Repo 'App_Code/AvailabilityDisplayHelper.vb'
$wishSrc = Read-Repo 'wishlist.aspx.vb'

function Get-SourceFailures([string]$helper, [string]$wish) {
    $f = New-Object System.Collections.Generic.List[string]
    # S01 l'helper non legge piu la scorta minima della riga (ne nel percorso di sessione ne in quello esplicito).
    if ($helper.Contains('"ScortaMinima"')) { $f.Add('S01 helper legge ancora ScortaMinima') }
    $low = Flat (Get-Block $helper 'Private Function LowStockThreshold(' 'End Function')
    if (-not $low.Contains('Return ResolveLowStockThreshold(0D, ctx)')) { $f.Add('S02 LowStockThreshold non usa solo la soglia dell''azienda') }
    $exp = Flat (Get-Block $helper 'Public Function BuildFromDataItemExplicit(' 'End Function')
    if (-not $exp.Contains('Dim threshold As Decimal = tenantLowStockThreshold')) { $f.Add('S03 percorso esplicito non usa solo la soglia dell''azienda') }
    # S04 la wishlist passa 0D (soglia dell'azienda dalla sessione) e non legge ScortaMinima.
    $wl = Flat (Get-Block $wish 'Protected Shared Function WishlistAvailabilityHtml(' 'End Function')
    if ($wl -eq '' -or $wl.Contains('ScortaMinima') -or -not $wl.Contains('BuildFromValues(stock, 0D, committed, incoming, 0D, ctx)')) { $f.Add('S04 wishlist passa ancora una soglia della riga') }
    return $f.ToArray()
}

$srcFail = @(Get-SourceFailures $helperSrc $wishSrc)
Check ($srcFail.Count -eq 0) ('S01-S04 sorgente: ' + ($srcFail -join '; '))
$mutants = @(
    @('M1', (Mutate $helperSrc 'Return ResolveLowStockThreshold(0D, ctx)' 'Return ResolveLowStockThreshold(Quantity(dataItem, "ScortaMinima"), ctx)' 'M1'), $wishSrc),
    @('M2', (Mutate $helperSrc 'Dim threshold As Decimal = tenantLowStockThreshold' 'Dim threshold As Decimal = Math.Max(0D, tenantLowStockThreshold)' 'M2'), $wishSrc),
    @('M3', $helperSrc, (Mutate $wishSrc 'BuildFromValues(stock, 0D, committed, incoming, 0D, ctx)' 'BuildFromValues(stock, 0D, committed, incoming, threshold, ctx)' 'M3'))
)
foreach ($m in $mutants) { Check (@(Get-SourceFailures $m[1] $m[2]).Count -gt 0) ('MUT_' + $m[0] + ' mutazione sorgente non rilevata') }

# Comportamento: harness compilato contro l'helper REALE con sessioni finte, piu mutazioni comportamentali dell'helper.
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('ks-thr-' + [guid]::NewGuid().ToString('N'))
function Invoke-Harness([string]$helperPath, [string]$name) {
    $exe = Join-Path $tempRoot ($name + '.exe')
    $sources = @($helperPath) + @('App_Code\UiData.vb', 'App_Code\OrderInventoryAvailabilityService.vb', 'App_Code\StorefrontCommercialIsolationPolicy.vb',
        'App_Code\CartStorefrontScopePolicy.vb', 'App_Code\ThemeManager.vb', 'Tools\AvailabilityThresholdHarness.vb' | ForEach-Object { Join-Path $repoRoot $_ })
    & $compiler /nologo /optionstrict- /target:exe "/out:$exe" /reference:System.dll /reference:System.Web.dll /reference:System.Data.dll /reference:System.Configuration.dll ('/reference:' + (Join-Path $tempRoot 'MySql.Data.dll')) $sources | Out-Null
    if ($LASTEXITCODE -ne 0) { throw ('HARNESS_COMPILE_FAILED=' + $name) }
    $lines = @(& $exe)
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $lines }
}
New-Item -ItemType Directory -Path $tempRoot | Out-Null
try {
    Copy-Item -LiteralPath (Join-Path $repoRoot 'Bin\MySql.Data.dll') -Destination $tempRoot
    $real = Invoke-Harness (Join-Path $repoRoot 'App_Code\AvailabilityDisplayHelper.vb') 'real'
    Check ($real.ExitCode -eq 0) ('H01 harness sull''helper reale: ' + ((@($real.Output) | Where-Object { $_ -like 'FAIL *' }) -join '; '))
    $behaviour = @(
        @('B1', 'Return ResolveLowStockThreshold(0D, ctx)', 'Return ResolveLowStockThreshold(Quantity(dataItem, "ScortaMinima"), ctx)'),
        @('B2', 'Return ResolveLowStockThreshold(0D, ctx)', 'Return Math.Max(Quantity(dataItem, "ScortaMinima"), ResolveLowStockThreshold(0D, ctx))'),
        @('B3', 'Dim threshold As Decimal = tenantLowStockThreshold', 'Dim threshold As Decimal = If(Quantity(dataItem, "ScortaMinima") > 0D, Quantity(dataItem, "ScortaMinima"), tenantLowStockThreshold)'),
        @('B4', 'Dim threshold As Decimal = tenantLowStockThreshold', 'Dim threshold As Decimal = Math.Max(Quantity(dataItem, "ScortaMinima"), tenantLowStockThreshold)')
    )
    foreach ($b in $behaviour) {
        $path = Join-Path $tempRoot ($b[0] + '.vb')
        [IO.File]::WriteAllText($path, (Mutate $helperSrc $b[1] $b[2] $b[0]))
        Check ((Invoke-Harness $path $b[0]).ExitCode -ne 0) ('MUT_' + $b[0] + ' mutazione comportamentale non rilevata')
    }
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        $resolvedTemp = (Resolve-Path -LiteralPath $tempRoot).Path
        if (-not $resolvedTemp.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) { throw 'UNSAFE_TEMP_CLEANUP_PATH' }
        Remove-Item -LiteralPath $resolvedTemp -Recurse -Force
    }
}

if ($Lab) {
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false)
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    $uid = 5630; $loginId = 2154; $art = 20063
    if ((Get-Scalar "SELECT @@server_uuid AS ksval;") -ne '1167ebae-d0c0-11f1-b348-9c7bef540c10') { throw 'LAB_IDENTITY' }
    if ((Get-Scalar "SELECT CONCAT(id, '|', UtentiId) AS ksval FROM login WHERE id = $loginId;") -ne "$loginId|$uid") { throw 'LAB_TEST_USER_MISMATCH' }
    # Fissati dai dati del LAB (letti): netto 4 (11 - 7), soglia dell'azienda 5, scorta minima 0. Se cambiano il test si ferma.
    if ((Get-Scalar "SELECT CONCAT(Giacenza, ':', Impegnata, ':', ScortaMinima) AS ksval FROM articoli_giacenze WHERE ArticoliId = $art AND MagazziniId = 1 AND TCId = -1;") -ne '11.00000:7.00000:0.00000') { throw 'LAB_FIXTURE_CHANGED' }
    if ((Get-Scalar "SELECT CONCAT(DispoMinima, ':', DispoTipo) AS ksval FROM aziende WHERE id = 1;") -ne '5:2') { throw 'LAB_COMPANY_THRESHOLD_CHANGED' }
    $codice = Get-Scalar "SELECT Codice AS ksval FROM articoli WHERE id = $art;"
    if ([string]::IsNullOrWhiteSpace($codice)) { throw 'LAB_ARTICLE_CODE_MISSING' }
    $wlRowsBefore = Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(id_wishlist, ':', id_articolo) ORDER BY id_wishlist SEPARATOR ';'), '') AS ksval FROM wishlist WHERE id_utente = $uid;"
    function Get-Aria([string]$fragment) {
        return [Net.WebUtility]::HtmlDecode([regex]::Match($fragment, '<span class="ks-availability ks-availability--(?:numeric|synthetic)" role="status" aria-label="([^"]*)"').Groups[1].Value)
    }
    # Blocco della disponibilita dopo il primo collegamento all'articolo, fino al collegamento successivo a un altro articolo.
    function Get-AriaAfterLink([string]$html, [string]$linkPattern) {
        $m = [regex]::Match($html, $linkPattern)
        if (-not $m.Success) { return '' }
        $rest = $html.Substring($m.Index)
        $next = [regex]::Match($rest.Substring(1), 'articolo\.aspx\?id=(?!' + $art + '\b)\d+')
        $chunk = if ($next.Success) { $rest.Substring(0, $next.Index + 1) } else { $rest }
        return (Get-Aria $chunk)
    }
    $expected = 'Disponibili: 4. Impegnati: 7. In arrivo: 30. Pochi pezzi'
    $restored = $false
    try {
        $null = Invoke-Sql ("UPDATE articoli_giacenze SET ScortaMinima = 1 WHERE ArticoliId = $art AND MagazziniId = 1 AND TCId = -1 AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
        if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM wishlist WHERE id_utente = $uid AND id_articolo = $art;") -eq '0') {
            $null = Invoke-Sql ("INSERT INTO wishlist (id_utente, id_articolo) VALUES ($uid, $art);") -Write
        }
        $jar = Join-Path $tmp 'thr.txt'
        $null = Invoke-Login $jar $false
        $pdp = Invoke-Http ('/articolo.aspx?id=' + $art) $jar
        Check ($pdp.Status -eq 200 -and (Get-Aria $pdp.Body) -eq $expected) ('L01 scheda prodotto: soglia dell''azienda, non la scorta minima (' + (Get-Aria $pdp.Body) + ')')
        $cat = Invoke-Http ('/articoli.aspx?q=' + [Uri]::EscapeDataString($codice)) $jar
        $catAria = Get-AriaAfterLink $cat.Body ('articolo\.aspx\?id=' + $art + '\b')
        Check ($cat.Status -eq 200 -and $catAria -eq $expected) ('L02 catalogo: stessa soglia (' + $catAria + ')')
        $wl = Invoke-Http '/wishlist.aspx' $jar
        $wlAria = Get-AriaAfterLink $wl.Body ('articolo\.aspx\?id=' + $art + '\b')
        Check ($wl.Status -eq 200 -and $wlAria -eq $expected) ('L03 wishlist: stessa soglia (' + $wlAria + ')')
    } finally {
        $null = Invoke-Sql ("UPDATE articoli_giacenze SET ScortaMinima = 0 WHERE ArticoliId = $art AND MagazziniId = 1 AND TCId = -1 AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
        $now = Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(id_wishlist, ':', id_articolo) ORDER BY id_wishlist SEPARATOR ';'), '') AS ksval FROM wishlist WHERE id_utente = $uid;"
        if ($now -ne $wlRowsBefore) {
            $keep = @($wlRowsBefore.Split(';') | Where-Object { $_ -ne '' } | ForEach-Object { $_.Split(':')[0] })
            $drop = if ($keep.Count -gt 0) { " AND id_wishlist NOT IN (" + ($keep -join ',') + ")" } else { '' }
            $null = Invoke-Sql ("DELETE FROM wishlist WHERE id_utente = $uid" + $drop + " AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
        }
        $restored = ((Get-Scalar "SELECT ScortaMinima AS ksval FROM articoli_giacenze WHERE ArticoliId = $art AND MagazziniId = 1 AND TCId = -1;") -eq '0.00000' -and
            (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(id_wishlist, ':', id_articolo) ORDER BY id_wishlist SEPARATOR ';'), '') AS ksval FROM wishlist WHERE id_utente = $uid;") -eq $wlRowsBefore)
        Close-LabSite
    }
    Check $restored 'L04 ripristino: scorta minima 0 e wishlist di PROVA come prima'
    foreach ($e in $e2e) { $failures.Add($e) }
}

if ($passes -eq 0) { $failures.Add('ZERO_CHECKS nessun controllo eseguito') }
Write-Host ('Test-AvailabilityThreshold: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
