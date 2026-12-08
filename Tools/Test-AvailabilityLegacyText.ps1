[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB da ospite: suggerimenti e anteprima rapida della HOME per l'articolo 20063 (netto 4, soglia 5).
    [switch]$Lab
)

# AVAILABILITY-LEGACY-TEXT-1A - "Pochi pezzi" a parole ovunque (decisione PO 03/12/2026): con il modo a parole (ospiti, aziende
# a parole) il testo della disponibilita usa la soglia dell'azienda come il distintivo; i suggerimenti e la guida della HOME pure.
# Una sola regola nel helper (IsLowStock), soglia dell'azienda letta una volta (TenantLowStockThreshold). Solo ASCII.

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

$helperSrc = Read-Repo 'App_Code/AvailabilityDisplayHelper.vb'
$suggestSrc = Read-Repo 'search_suggest.aspx.vb'
$flagsSrc = Read-Repo 'Public/assets/keepstore/js/ks-page-flags.js'
$guideSrc = Read-Repo 'Public/assets/keepstore/js/ks-shopping-guide.js'
$masterSrc = Read-Repo 'Page.master'
$homeSrc = Read-Repo 'Default.aspx'

# 1. Sorgente.
function Get-SourceFailures([string]$helper, [string]$suggest, [string]$flags, [string]$master, [string]$homePage) {
    $f = New-Object System.Collections.Generic.List[string]
    if (-not $helper.Contains('Return availableQty >= 1D AndAlso availableQty <= lowStockThreshold')) { $f.Add('S01 IsLowStock non e la regola unica') }
    if (-not $helper.Contains('If IsLowStock(model.AvailableQty, model.LowStockThreshold) Then')) { $f.Add('S02 ApplySyntheticStatus non usa IsLowStock') }
    if (-not $suggest.Contains('Dim lowStockThreshold As Decimal = AvailabilityDisplayHelper.TenantLowStockThreshold(HttpContext.Current)') -or
        -not $suggest.Contains('item.LowStock = AvailabilityDisplayHelper.IsLowStock(item.Availability, lowStockThreshold)')) { $f.Add('S03 suggerimenti senza la regola del helper') }
    if (-not $suggest.Contains('If item.Availability >= 1D Then badges.Add(If(item.LowStock, "Pochi pezzi", "Disponibile"))')) { $f.Add('S04 distintivo fuori dalla guardia di un pezzo') }
    if (-not $suggest.Contains('{"lowStock", item.LowStock}')) { $f.Add('S05 lowStock non serializzato') }
    if (-not $flags.Contains("label === 'Pochi pezzi' ? ' is-low'") -or -not $flags.Contains("'.ks-suggest-badge.is-low{background:#fff7ed;color:#b45309;}'")) { $f.Add('S06 distintivo Pochi pezzi senza ambra') }
    if (-not $master.Contains('js/ks-page-flags.js") %>?v=20261208-low-stock-badge"')) { $f.Add('S07 versione di ks-page-flags.js non aggiornata') }
    if (-not $homePage.Contains('js/ks-shopping-guide.js") & "?v=20261208-low-stock-text"')) { $f.Add('S08 versione della guida non aggiornata') }
    return $f.ToArray()
}
$srcFail = @(Get-SourceFailures $helperSrc $suggestSrc $flagsSrc $masterSrc $homeSrc)
Check ($srcFail.Count -eq 0) ('S01-S08 sorgente: ' + ($srcFail -join '; '))
if ($srcFail.Count -eq 0) {
    $mutants = @(
        @('M1', @((Mutate $helperSrc 'If IsLowStock(model.AvailableQty, model.LowStockThreshold) Then' 'If model.AvailableQty <= model.LowStockThreshold Then' 'M1'), $suggestSrc, $flagsSrc, $masterSrc, $homeSrc)),
        @('M2', @($helperSrc, (Mutate $suggestSrc 'If item.Availability >= 1D Then badges.Add(If(item.LowStock, "Pochi pezzi", "Disponibile"))' 'badges.Add(If(item.LowStock, "Pochi pezzi", "Disponibile"))' 'M2'), $flagsSrc, $masterSrc, $homeSrc)),
        @('M3', @($helperSrc, (Mutate $suggestSrc ', {"lowStock", item.LowStock}' '' 'M3'), $flagsSrc, $masterSrc, $homeSrc))
    )
    foreach ($m in $mutants) { $a = $m[1]; Check (@(Get-SourceFailures $a[0] $a[1] $a[2] $a[3] $a[4]).Count -gt 0) ('MUT_' + $m[0] + ' mutazione sorgente non rilevata') }
}

# 2. Comportamento del helper reale (sessioni finte) piu mutazioni comportamentali.
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('ks-legacy-' + [guid]::NewGuid().ToString('N'))
function Invoke-Harness([string]$helperPath, [string]$name) {
    $exe = Join-Path $tempRoot ($name + '.exe')
    $sources = @($helperPath) + @('App_Code\UiData.vb', 'App_Code\OrderInventoryAvailabilityService.vb', 'App_Code\StorefrontCommercialIsolationPolicy.vb',
        'App_Code\CartStorefrontScopePolicy.vb', 'App_Code\ThemeManager.vb', 'Tools\AvailabilityLegacyTextHarness.vb' | ForEach-Object { Join-Path $repoRoot $_ })
    & $compiler /nologo /optionstrict- /target:exe "/out:$exe" /reference:System.dll /reference:System.Web.dll /reference:System.Data.dll /reference:System.Configuration.dll ('/reference:' + (Join-Path $tempRoot 'MySql.Data.dll')) $sources | Out-Null
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ ExitCode = 99; Output = @('COMPILE_FAILED') } }
    $lines = @(& $exe)
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $lines }
}
New-Item -ItemType Directory -Path $tempRoot | Out-Null
try {
    Copy-Item -LiteralPath (Join-Path $repoRoot 'Bin\MySql.Data.dll') -Destination $tempRoot
    $real = Invoke-Harness (Join-Path $repoRoot 'App_Code\AvailabilityDisplayHelper.vb') 'real'
    Check ($real.ExitCode -eq 0) ('H01 harness sull''helper reale: ' + ((@($real.Output) | Where-Object { $_ -like 'FAIL *' -or $_ -eq 'COMPILE_FAILED' }) -join '; '))
    if ($real.ExitCode -eq 0) {
        $behaviour = @(
            @('B1', 'model.LegacyText = If(model.AvailableQty >= 1D, model.StatusText,', 'model.LegacyText = If(model.AvailableQty >= 1D, "Disponibile",'),
            @('B2', 'If availabilityQty >= 1D Then Return statusText', 'If availabilityQty >= 1D Then Return "Disponibile"'),
            @('B3', 'Return availableQty >= 1D AndAlso availableQty <= lowStockThreshold', 'Return availableQty >= 1D AndAlso availableQty < lowStockThreshold'),
            @('B4', 'Return availableQty >= 1D AndAlso availableQty <= lowStockThreshold', 'Return availableQty > 0D AndAlso availableQty <= lowStockThreshold'),
            @('B5', 'Public Function TenantLowStockThreshold(ByVal ctx As HttpContext) As Decimal' + "`n" + '        Return ResolveLowStockThreshold(Decimal.Zero, ctx)', 'Public Function TenantLowStockThreshold(ByVal ctx As HttpContext) As Decimal' + "`n" + '        Return DefaultLowStockThreshold')
        )
        foreach ($b in $behaviour) {
            $path = Join-Path $tempRoot ($b[0] + '.vb')
            [IO.File]::WriteAllText($path, (Mutate $helperSrc $b[1] $b[2] $b[0]))
            Check ((Invoke-Harness $path $b[0]).ExitCode -ne 0) ('MUT_' + $b[0] + ' mutazione comportamentale non rilevata')
        }
    }
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        $resolvedTemp = (Resolve-Path -LiteralPath $tempRoot).Path
        if (-not $resolvedTemp.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) { throw 'UNSAFE_TEMP_CLEANUP_PATH' }
        Remove-Item -LiteralPath $resolvedTemp -Recurse -Force
    }
}

# 3. Guida JS reale in Edge headless: validate e stock (schede e confronto) con lowStock assente, falso, vero, malformato.
. (Join-Path $repoRoot 'Tools\KeepStoreBrowserDriver.ps1')
function Get-GuideAnswers($browser, [string]$source) {
    $cases = "var paths=api.urls('http://localhost/','search_suggest.aspx');var b=api.blank();b.q='toner';" +
        "function run(a,ls){var row={id:5,TCId:-1,url:'articolo.aspx?id=5',title:'T',price:'10',priceValue:10,isOffer:false,isRefurbished:false,availability:a};" +
        "if(ls!=='absent')row.lowStock=ls;" +
        "var p={ok:true,mode:'guided',recent:false,query:'toner',suggestions:[row],total:1,catalogUrl:api.catalogURL(b,paths).href," +
        "guided:{version:1,criteria:{q:'toner',st:0,pmin:'0',pmax:'0',disponibile:false,ordinamento:''},displayLabel:'Prezzi visualizzati IVA inclusa',returnedCount:1,selectionLimited:true,limit:6}};" +
        "try{var r=api.validate(p,b,paths,null);return api.stock(r.items[0])+':'+r.items[0].lowStock;}catch(e){return 'ERR';}}" +
        "return [run(4,true),run(4,false),run(4,'absent'),run(4,'si'),run(0.5,true),run(null,true),run(0,false)].join('|');"
    $expr = '(function(){var module={exports:{}};' + "`n" + $source + "`n" + ';var api=module.exports;' + $cases + '})()'
    return [string](Invoke-KsJs $browser $expr)
}
$expected = 'Pochi pezzi:true|Disponibile:false|Disponibile:false|ERR|Non disponibile:false|Disponibilit' + [char]0x00E0 + ': dato non disponibile:false|Non disponibile:false'
$browser = Start-KsBrowser -LoopbackHosts @('localhost')
try {
    $realAnswers = Get-GuideAnswers $browser $guideSrc
    Check ($realAnswers -eq $expected) ('J01 guida reale: Pochi pezzi solo con lowStock vero e almeno 1 pezzo, malformato rifiutato (' + $realAnswers + ')')
    if ($realAnswers -eq $expected) {
        $jsMutants = @(
            @('J02 mutazione: lowStock non copiato', 'lowStock: row.lowStock === true && row.availability >= 1,', ''),
            @('J03 mutazione: lowStock senza guardia di un pezzo', 'lowStock: row.lowStock === true && row.availability >= 1,', 'lowStock: row.lowStock === true,'),
            @('J04 mutazione: stock ignora lowStock', "item.availability >= 1 ? (item.lowStock ? 'Pochi pezzi' : 'Disponibile')", "item.availability >= 1 ? 'Disponibile'"),
            @('J05 mutazione: lowStock malformato accettato', "(typeof row.lowStock !== 'undefined' && typeof row.lowStock !== 'boolean') ||", '')
        )
        foreach ($m in $jsMutants) {
            if (-not $guideSrc.Contains($m[1])) { $failures.Add('MUTATION_ANCHOR_MISSING ' + $m[0]); continue }
            $mutAnswers = Get-GuideAnswers $browser ($guideSrc.Replace($m[1], $m[2]))
            Check ($mutAnswers -ne $expected) ($m[0] + ' non rilevata (' + $mutAnswers + ')')
        }
    }
} finally {
    Stop-KsBrowser $browser
}

# 4. LAB: HTTP reale da ospite (articolo 20063: netto 4 = 11 - 7, soglia dell'azienda 5).
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest)) { Write-Output 'FAIL L00 sito LAB non disponibile o non allineato'; exit 1 }
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false)
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    Add-Type -AssemblyName System.Web.Extensions
    $art = 20063
    if ((Get-Scalar "SELECT @@server_uuid AS ksval;") -ne '1167ebae-d0c0-11f1-b348-9c7bef540c10') { throw 'LAB_IDENTITY' }
    if ((Get-Scalar "SELECT CONCAT(Giacenza, ':', Impegnata) AS ksval FROM articoli_giacenze WHERE ArticoliId = $art AND MagazziniId = 1 AND TCId = -1;") -ne '11.00000:7.00000') { throw 'LAB_FIXTURE_CHANGED' }
    if ((Get-Scalar "SELECT DispoMinima AS ksval FROM aziende WHERE id = 1;") -ne '5') { throw 'LAB_COMPANY_THRESHOLD_CHANGED' }
    $codice = Get-Scalar "SELECT Codice AS ksval FROM articoli WHERE id = $art;"
    if ([string]::IsNullOrWhiteSpace($codice)) { throw 'LAB_ARTICLE_CODE_MISSING' }
    $jar = Join-Path $tmp 'legacy-text-guest.txt'
    $homeResp = Invoke-Http '/' $jar
    Check ($homeResp.Status -eq 200) ('L01 HOME da ospite: HTTP ' + $homeResp.Status)
    $r = Invoke-Http ('/search_suggest.aspx?q=' + [Uri]::EscapeDataString($codice)) $jar
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $found = $null
    try { foreach ($s in @(($ser.DeserializeObject($r.Body))['suggestions'])) { if ([int]$s['id'] -eq $art) { $found = $s; break } } } catch { }
    if ($found -eq $null) { Check $false ('L02 suggerimenti: articolo non trovato (HTTP ' + $r.Status + ')') }
    else {
        $badges = @($found['badges']) -join ','
        Check ($found['lowStock'] -eq $true -and $badges -match '(^|,)Pochi pezzi(,|$)' -and $badges -notmatch '(^|,)Disponibile(,|$)') ('L02 suggerimenti netto 4 soglia 5: lowStock e distintivo Pochi pezzi (' + $found['lowStock'] + ' / ' + $badges + ')')
    }
    # Anteprima rapida della HOME: se l'articolo e fra le schede, il testo dell'anteprima dice Pochi pezzi.
    $m = [regex]::Match($homeResp.Body, "data-ks-id='" + $art + "'[^>]*?data-ks-available='([^']*)'")
    if ($m.Success) { Check ($m.Groups[1].Value -eq 'Pochi pezzi') ('L03 anteprima HOME: ' + $m.Groups[1].Value) }
    else { Write-Output 'L03 articolo non presente nella HOME del LAB: anteprima provata dal collaudo del helper' }
}

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Output ('FAIL ' + $_) }
    Write-Output ('AVAILABILITY_LEGACY_TEXT_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    exit 1
}
Write-Output ('AVAILABILITY_LEGACY_TEXT_PASS checks=' + $passes)
exit 0
