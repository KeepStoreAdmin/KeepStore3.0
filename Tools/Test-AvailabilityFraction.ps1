[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB (ospite e utente PROVA): impegnata di prova 10,5 su 20063 (netto 0,5), rimessa a 7 alla fine.
    [switch]$Lab
)

# AVAILABILITY-FRACTION-TEXT-1A - il carrello vende pezzi interi: con netto (Giacenza - Impegnata) fra 0 e 1 pezzo
# AvailabilityDisplayHelper diceva "Disponibile" / "Pochi pezzi" e IsAvailable vero (dati strutturati InStock, punteggio
# dei correlati, file del catalogo). Ora una sola soglia: netto >= 1 pezzo. I numeri mostrati restano quelli veri.
# Parte sorgente e comportamentale con mutazioni (sempre); parte -Lab: HTTP reale sul LAB. Solo ASCII.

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
    if (-not $text.Contains($old)) { $script:failures.Add('MUTATION_ANCHOR_MISSING ' + $code); return $null }
    return $text.Replace($old, $new)
}

$helperSrc = Read-Repo 'App_Code/AvailabilityDisplayHelper.vb'

# Mutazioni comportamentali: ciascun punto della soglia riportato a "> 0D".
$behaviour = @(
    @('B1', 'If model.AvailableQty >= 1D Then', 'If model.AvailableQty > 0D Then'),
    @('B2', 'model.IsAvailable = (model.AvailableQty >= 1D)', 'model.IsAvailable = (model.AvailableQty > 0D)'),
    @('B3', 'model.LegacyText = If(model.AvailableQty >= 1D, model.StatusText,', 'model.LegacyText = If(model.AvailableQty > 0D, model.StatusText,'),
    @('B4', 'If availabilityQty >= 1D Then Return statusText', 'If availabilityQty > 0D Then Return statusText'),
    @('B5', 'If model.AvailableQty >= 1D Then', 'If model.AvailableQty > 1D Then'),
    @('B6', 'model.AvailableQtyText = FormatQuantity(Decimal.Truncate(model.AvailableQty * 100D) / 100D)', 'model.AvailableQtyText = FormatQuantity(model.AvailableQty)')
)

$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('ks-frac-' + [guid]::NewGuid().ToString('N'))
function Invoke-Harness([string]$helperPath, [string]$name) {
    $exe = Join-Path $tempRoot ($name + '.exe')
    $sources = @($helperPath) + @('App_Code\UiData.vb', 'App_Code\OrderInventoryAvailabilityService.vb', 'App_Code\StorefrontCommercialIsolationPolicy.vb',
        'App_Code\CartStorefrontScopePolicy.vb', 'App_Code\ThemeManager.vb', 'Tools\AvailabilityFractionHarness.vb' | ForEach-Object { Join-Path $repoRoot $_ })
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
    foreach ($b in $behaviour) {
        $mutated = Mutate $helperSrc $b[1] $b[2] $b[0]
        if ($null -eq $mutated) { continue }
        $path = Join-Path $tempRoot ($b[0] + '.vb')
        [IO.File]::WriteAllText($path, $mutated)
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
    $art = 20063
    $labUuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10'
    if ((Get-Scalar "SELECT @@server_uuid AS ksval;") -ne $labUuid) { throw 'LAB_IDENTITY' }
    if ((Get-Scalar "SELECT CONCAT(id, '|', UtentiId) AS ksval FROM login WHERE id = 2154;") -ne '2154|5630') { throw 'LAB_TEST_USER_MISMATCH' }
    # Fissati dai dati del LAB (letti): riga canonica 32532, 11 / 7 / 30 in arrivo; soglia dell'azienda 5, modo 2.
    # La tabella non ha trigger ne colonne automatiche (misurato): l'impronta di tutte le colonne prova il ripristino.
    $rowKey = "id = 32532 AND ArticoliId = $art AND MagazziniId = 1 AND TCId = -1"
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TRIGGERS WHERE EVENT_OBJECT_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = 'articoli_giacenze';") -ne '0') { throw 'LAB_TRIGGERS_PRESENT' }
    $rowPrint = "SELECT CONCAT_WS('|', id, MagazziniId, ArticoliId, Giacenza, InOrdine, Disponibilita, Impegnata, ScortaMinima, TCid) AS ksval FROM articoli_giacenze WHERE $rowKey;"
    $before = Get-Scalar $rowPrint
    if ($before -ne '32532|1|20063|11.00000|30.00000|0.00000|7.00000|0.00000|-1') { throw 'LAB_FIXTURE_CHANGED' }
    if ((Get-Scalar "SELECT CONCAT(DispoMinima, ':', DispoTipo) AS ksval FROM aziende WHERE id = 1;") -ne '5:2') { throw 'LAB_COMPANY_THRESHOLD_CHANGED' }
    $codice = Get-Scalar "SELECT Codice AS ksval FROM articoli WHERE id = $art;"
    if ([string]::IsNullOrWhiteSpace($codice)) { throw 'LAB_ARTICLE_CODE_MISSING' }
    function Get-Aria([string]$fragment) {
        return [Net.WebUtility]::HtmlDecode([regex]::Match($fragment, '<span class="ks-availability ks-availability--(?:numeric|synthetic)" role="status" aria-label="([^"]*)"').Groups[1].Value)
    }
    function Get-AriaAfterLink([string]$html, [string]$linkPattern) {
        $m = [regex]::Match($html, $linkPattern)
        if (-not $m.Success) { return '' }
        $rest = $html.Substring($m.Index)
        $next = [regex]::Match($rest.Substring(1), 'articolo\.aspx\?id=(?!' + $art + '\b)\d+')
        $chunk = if ($next.Success) { $rest.Substring(0, $next.Index + 1) } else { $rest }
        return (Get-Aria $chunk)
    }
    # Disponibilita dell'offerta nel solo blocco JSON-LD del prodotto richiesto (sku = codice dell'articolo).
    function Get-JsonLdAvailability([string]$html) {
        $found = @()
        foreach ($m in [regex]::Matches($html, '<script type="application/ld\+json">(.*?)</script>', 'Singleline')) {
            $json = $m.Groups[1].Value
            if ($json.Contains('"sku":"' + $codice + '"')) { $found += [regex]::Match($json, '"availability":"https?:\\?/\\?/schema\.org\\?/(InStock|OutOfStock)"').Groups[1].Value }
        }
        if ($found.Count -ne 1) { return ('BLOCCHI=' + $found.Count) }
        return $found[0]
    }
    $restored = $false
    try {
        $null = Invoke-Sql ("UPDATE articoli_giacenze SET Impegnata = 10.5 WHERE $rowKey AND @@server_uuid = '$labUuid';") -Write
        # Ospite: parole, stato "In arrivo" (netto 0,5 e 30 in arrivo), dati strutturati OutOfStock.
        $gjar = Join-Path $tmp 'frac-guest.txt'
        $gpdp = Invoke-Http ('/articolo.aspx?id=' + $art) $gjar
        Check ($gpdp.Status -eq 200 -and (Get-Aria $gpdp.Body) -eq 'Disponibilita: In arrivo') ('L01 scheda ospite: In arrivo con netto 0,5 (' + (Get-Aria $gpdp.Body) + ')')
        Check ((Get-JsonLdAvailability $gpdp.Body) -eq 'OutOfStock') ('L02 dati strutturati: OutOfStock con netto 0,5 (' + (Get-JsonLdAvailability $gpdp.Body) + ')')
        $notifyHalf = ($gpdp.Body.Contains('ks-pdp-tool--notify') -and $gpdp.Body.Contains('quando arriva'))
        $gcat = Invoke-Http ('/articoli.aspx?q=' + [Uri]::EscapeDataString($codice)) $gjar
        $gcatAria = Get-AriaAfterLink $gcat.Body ('articolo\.aspx\?id=' + $art + '\b')
        Check ($gcat.Status -eq 200 -and $gcatAria -eq 'Disponibilita: In arrivo') ('L03 catalogo ospite: In arrivo (' + $gcatAria + ')')
        # Utente PROVA (modo 2): numero vero 0,5 e stato In arrivo.
        $ujar = Join-Path $tmp 'frac-user.txt'
        $null = Invoke-Login $ujar $false
        $upd = Invoke-Http ('/articolo.aspx?id=' + $art) $ujar
        Check ($upd.Status -eq 200 -and (Get-Aria $upd.Body) -eq 'Disponibili: 0.5. Impegnati: 10.5. In arrivo: 30. In arrivo') ('L04 scheda PROVA: numeri veri e stato In arrivo (' + (Get-Aria $upd.Body) + ')')
        # Controllo: con netto 1 (impegnata 10) torna Pochi pezzi e InStock.
        $null = Invoke-Sql ("UPDATE articoli_giacenze SET Impegnata = 10 WHERE $rowKey AND @@server_uuid = '$labUuid';") -Write
        $g1 = Invoke-Http ('/articolo.aspx?id=' + $art) $gjar
        Check ((Get-Aria $g1.Body) -eq 'Disponibilita: Pochi pezzi' -and (Get-JsonLdAvailability $g1.Body) -eq 'InStock') ('L05 netto 1: Pochi pezzi e InStock (' + (Get-Aria $g1.Body) + ' / ' + (Get-JsonLdAvailability $g1.Body) + ')')
        Check ($notifyHalf -and -not $g1.Body.Contains('ks-pdp-tool--notify')) ('L07 Chiedi di essere avvisato: presente con netto 0,5 (' + $notifyHalf + '), assente con netto 1')
    } finally {
        $null = Invoke-Sql ("UPDATE articoli_giacenze SET Impegnata = 7 WHERE $rowKey AND @@server_uuid = '$labUuid';") -Write
        $restored = ((Get-Scalar $rowPrint) -eq $before)
        Close-LabSite
    }
    Check $restored 'L06 ripristino: riga 32532 identica a prima in tutte le colonne'
    foreach ($e in $e2e) { $failures.Add($e) }
}

if ($passes -eq 0) { $failures.Add('ZERO_CHECKS nessun controllo eseguito') }
Write-Host ('Test-AvailabilityFraction: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
