# CATALOG-SEARCH-SCOPE-1A: the header search always covers the whole store; the scope of the page becomes a chip in the results.
# Read-only GET requests to a local KeepStore site (default: Smoke 8443, forced to loopback, TLS verified).
# Use:  powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Test-CatalogSearchScope.ps1 [-BaseUrl https://www.taikun.it:8443]
param(
    [string]$BaseUrl = 'https://www.taikun.it:8443',
    [int]$TimeoutSeconds = 120
)
$ErrorActionPreference = 'Stop'
$uri = [Uri]$BaseUrl
$curl = Join-Path $env:WINDIR 'System32\curl.exe'
$failures = New-Object System.Collections.Generic.List[string]
$checks = 0

function Get-Page([string]$PathAndQuery) {
    $url = $BaseUrl.TrimEnd('/') + $PathAndQuery
    $resolve = $uri.Host + ':' + $uri.Port + ':127.0.0.1'
    $out = & $curl -s --noproxy '*' --resolve $resolve -m $TimeoutSeconds -w "`n__STATUS__%{http_code}" $url
    $text = ($out -join "`n")
    $idx = $text.LastIndexOf('__STATUS__')
    if ($idx -lt 0) { throw ('NO_RESPONSE ' + $PathAndQuery) }
    $status = $text.Substring($idx + 10).Trim()
    if ($status -ne '200') { throw ('HTTP_' + $status + ' ' + $PathAndQuery) }
    return $text.Substring(0, $idx)
}

function Get-Location([string]$PathAndQuery) {
    $url = $BaseUrl.TrimEnd('/') + $PathAndQuery
    $resolve = $uri.Host + ':' + $uri.Port + ':127.0.0.1'
    $out = & $curl -s --noproxy '*' --resolve $resolve -m $TimeoutSeconds -o NUL -w '%{http_code} %{redirect_url}' $url
    return ($out -join '').Trim()
}

function Check([string]$Name, [bool]$Ok, [string]$Detail) {
    $script:checks++
    if ($Ok) { Write-Host ('OK   ' + $Name) } else { Write-Host ('FAIL ' + $Name + ' :: ' + $Detail); $script:failures.Add($Name) }
}

function Get-Select([string]$Html, [string]$Id) {
    $m = [regex]::Match($Html, '<select[^>]*\bid="' + [regex]::Escape($Id) + '"[^>]*>(.*?)</select>', 'Singleline')
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}

function Get-Heading([string]$Html) {
    $m = [regex]::Match($Html, '<h1[^>]*ks-catalog-heading[^>]*>(.*?)</h1>', 'Singleline')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return $null
}

function Get-Title([string]$Html) {
    $m = [regex]::Match($Html, '<title>(.*?)</title>', 'Singleline')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\s+', ' ').Trim() }
    return ''
}

function Get-Chips([string]$Html) {
    $list = @()
    foreach ($m in [regex]::Matches($Html, '<a class="ks-applied-filter[^"]*" href=''([^'']*)''>\s*<span class="caption">(.*?)</span>', 'Singleline')) {
        $list += [pscustomobject]@{ Href = [System.Net.WebUtility]::HtmlDecode($m.Groups[1].Value); Label = [System.Net.WebUtility]::HtmlDecode($m.Groups[2].Value.Trim()) }
    }
    return ,$list
}

function Get-Count([string]$Html) {
    $m = [regex]::Match($Html, 'lblCatalogSummary"[^>]*>(?:[0-9.]+-[0-9.]+ di )?([0-9.]+) risultat')
    if ($m.Success) { return [int]($m.Groups[1].Value -replace '\.', '') }
    return -1
}

function Get-QueryValue([string]$Href, [string]$Name) {
    $q = $Href
    $hash = $q.IndexOf('#'); if ($hash -ge 0) { $q = $q.Substring(0, $hash) }
    $qi = $q.IndexOf('?'); if ($qi -lt 0) { return $null }
    $parsed = [System.Web.HttpUtility]::ParseQueryString($q.Substring($qi + 1))
    return $parsed[$Name]
}
Add-Type -AssemblyName System.Web

# 0. A real category of this store, taken from the desktop scope list (value "articoli.aspx?st=X&ct=Y").
$base = Get-Page '/articoli.aspx'
$desk = Get-Select $base 'ctl00_SiteHeader1_product_cat'
if ($desk -eq $null) { $desk = [regex]::Match($base, '<select[^>]*product_cat[^_][^>]*>(.*?)</select>', 'Singleline').Groups[1].Value }
$cat = [regex]::Match($desk, 'value="articoli\.aspx\?st=(\d+)&amp;ct=(\d+)">([^<]*)<')
if (-not $cat.Success) { throw 'NO_CATEGORY_IN_SCOPE_LIST' }
$st = $cat.Groups[1].Value; $ct = $cat.Groups[2].Value
$catName = [System.Net.WebUtility]::HtmlDecode($cat.Groups[3].Value.Trim())
$leaf = ($catName -split ' / ')[-1].Trim()
Write-Host ('category st=' + $st + ' ct=' + $ct + ' "' + $catName + '"')

$scoped = Get-Page ('/articoli.aspx?st=' + $st + '&ct=' + $ct)
$search = Get-Page ('/articoli.aspx?st=' + $st + '&ct=' + $ct + '&q=mouse')
$plain = Get-Page '/articoli.aspx?q=mouse'
$evil = Get-Page ('/articoli.aspx?st=' + $st + '&ct=' + $ct + '&q=' + [Uri]::EscapeDataString('x"y&z'))
$badScope = Get-Page '/articoli.aspx?st=999999&ct=999999&q=mouse'
$sectorSearch = Get-Page ('/articoli.aspx?st=' + $st + '&q=mouse')

# 1. The scope list is never preselected on a category page (with or without a search).
foreach ($pair in @(@('category page', $scoped), @('search in category', $search), @('search in sector', $sectorSearch))) {
    $sel = [regex]::Match($pair[1], '<select[^>]*product_cat"?[^>]*>(.*?)</select>', 'Singleline').Groups[1].Value
    $allSel = [regex]::Matches($pair[1], '<select[^>]*dropdown_product_cat[^>]*>(.*?)</select>', 'Singleline')
    $bad = @()
    foreach ($s in $allSel) { foreach ($o in [regex]::Matches($s.Groups[1].Value, '<option selected="selected" value="([^"]*)"')) { if ($o.Groups[1].Value -ne '') { $bad += $o.Groups[1].Value } } }
    Check ('scope list not preselected: ' + $pair[0]) ($allSel.Count -ge 2 -and $bad.Count -eq 0) ('lists=' + $allSel.Count + ' preselected=' + ($bad -join ','))
}

# 1b. The desktop list still exists and starts with the whole store (no false PASS when the list disappears).
$deskSearch = [regex]::Match($search, '<select[^>]*\bid="[^"]*product_cat"[^>]*>(.*?)</select>', 'Singleline')
Check 'desktop scope list kept' ($deskSearch.Success -and $deskSearch.Groups[1].Value -match '^\s*<option[^>]*value="">Tutti i settori</option>') 'desktop list missing or first option changed'

# 2. The phone list stays (its options feed the "Reparto" chips of the suggestions), not preselected (check 1).
Check 'phone scope list kept' ($search -match 'id="product_cat_mobile"') 'product_cat_mobile missing'

# 3. Search in a category: heading, title and scope chip.
$h = Get-Heading $search
Check 'search heading' ($h -ne $null -and $h.StartsWith('Risultati per') -and $h.Contains('mouse')) ('h1=' + $h)
Check 'search title' ((Get-Title $search).StartsWith('Risultati per')) ('title=' + (Get-Title $search))
$chips = Get-Chips $search
$scopeChip = @($chips | Where-Object { $_.Label.StartsWith('In: ') })
Check 'scope chip present once' ($scopeChip.Count -eq 1) ('chips=' + (($chips | ForEach-Object { $_.Label }) -join ' | '))
if ($scopeChip.Count -eq 1) {
    $c = $scopeChip[0]
    $expected = 'In: ' + [System.Net.WebUtility]::HtmlDecode((Get-Heading $scoped))
    Check 'scope chip names the category' ($c.Label -eq $expected) ('label=' + $c.Label + ' expected=' + $expected)
    Check 'scope chip link drops st and ct' ((Get-QueryValue $c.Href 'st') -eq $null -and (Get-QueryValue $c.Href 'ct') -eq $null) ('href=' + $c.Href)
    Check 'scope chip link keeps q' ((Get-QueryValue $c.Href 'q') -eq 'mouse') ('href=' + $c.Href)
    # Follow the chip: the page must really widen to the whole store (same count as the whole-store search), with no scope chip left.
    $target = $c.Href; $hash = $target.IndexOf('#'); if ($hash -ge 0) { $target = $target.Substring(0, $hash) }
    $target = $target.Substring($target.IndexOf('/articoli.aspx'))
    $widened = Get-Page $target
    Check 'chip target is the whole-store search' ((Get-Count $widened) -eq (Get-Count $plain) -and (Get-Count $plain) -gt 0) ('target=' + (Get-Count $widened) + ' whole=' + (Get-Count $plain))
    Check 'chip target has no scope chip' (@((Get-Chips $widened) | Where-Object { $_.Label.StartsWith('In: ') }).Count -eq 0) 'scope chip still there'
}
Check 'scope chip not counted as a filter' (-not ($search -match 'class="ks-filter-count"')) 'the Filtri button counts the scope chip'

# 3b. Search in a sector only: the chip names the sector.
$sectorChip = @((Get-Chips $sectorSearch) | Where-Object { $_.Label.StartsWith('In: ') })
Check 'sector: scope chip present' ($sectorChip.Count -eq 1 -and $sectorChip[0].Label -eq ('In: ' + ($catName -split ' / ')[0].Trim())) ('chips=' + (((Get-Chips $sectorSearch) | ForEach-Object { $_.Label }) -join ' | '))

# 4. Category page without a search: heading and chips unchanged.
Check 'category heading unchanged' ((Get-Heading $scoped) -ne $null -and -not (Get-Heading $scoped).StartsWith('Risultati per') -and (Get-Heading $scoped) -ne 'Catalogo') ('h1=' + (Get-Heading $scoped))
Check 'no scope chip without q' (@((Get-Chips $scoped) | Where-Object { $_.Label.StartsWith('In: ') }).Count -eq 0) 'scope chip shown without a search'
Check 'category title unchanged' (-not (Get-Title $scoped).StartsWith('Risultati per')) ('title=' + (Get-Title $scoped))

# 5. Whole-store search: heading, no scope chip.
Check 'whole-store heading' ((Get-Heading $plain) -like 'Risultati per*mouse*') ('h1=' + (Get-Heading $plain))
Check 'whole-store no scope chip' (@((Get-Chips $plain) | Where-Object { $_.Label.StartsWith('In: ') }).Count -eq 0) 'scope chip without scope'

# 6. Unknown scope ids: no scope chip (nothing to name).
Check 'unknown scope no chip' (@((Get-Chips $badScope) | Where-Object { $_.Label.StartsWith('In: ') }).Count -eq 0) 'scope chip for an unknown category'

# 6b. A single tipology also rebuilds the category: the chip link must drop tp too, otherwise the search does not widen.
$tpMatch = [regex]::Match($scoped, 'data-ks-batch-key="tp" data-ks-batch-value=''(\d+)''')
if ($tpMatch.Success) {
    $tp = $tpMatch.Groups[1].Value
    $withTp = Get-Page ('/articoli.aspx?st=' + $st + '&ct=' + $ct + '&tp=' + $tp + '&q=mouse')
    $tpChip = @((Get-Chips $withTp) | Where-Object { $_.Label.StartsWith('In: ') })
    Check 'tp: scope chip present' ($tpChip.Count -eq 1) ('chips=' + (((Get-Chips $withTp) | ForEach-Object { $_.Label }) -join ' | '))
    if ($tpChip.Count -eq 1) { Check 'tp: chip link drops tp' ((Get-QueryValue $tpChip[0].Href 'tp') -eq $null -and (Get-QueryValue $tpChip[0].Href 'q') -eq 'mouse') ('href=' + $tpChip[0].Href) }
} else { Check 'tp: a tipology filter exists in the category page' $false 'no tp filter found' }

# 6c. Phone form without JavaScript (ksms=1): whole store unless the customer picks a scope.
$mobileText = [regex]::Match($search, '<input[^>]*\bname="([^"]+)"[^>]*\bid="tbCercaMobile"').Groups[1].Value
if (-not $mobileText) { $mobileText = [regex]::Match($search, '<input[^>]*\bid="tbCercaMobile"[^>]*\bname="([^"]+)"').Groups[1].Value }
$mobileSelect = [regex]::Match($search, '<select[^>]*\bname="([^"]+)"[^>]*\bid="product_cat_mobile"').Groups[1].Value
if (-not $mobileSelect) { $mobileSelect = [regex]::Match($search, '<select[^>]*\bid="product_cat_mobile"[^>]*\bname="([^"]+)"').Groups[1].Value }
Check 'phone form fields found' ($mobileText -and $mobileSelect) ('text=' + $mobileText + ' select=' + $mobileSelect)
if ($mobileText -and $mobileSelect) {
    $e = [Uri]::EscapeDataString
    $noScope = Get-Location ('/articoli.aspx?st=' + $st + '&ct=' + $ct + '&ksms=1&' + $e.Invoke($mobileSelect) + '=&' + $e.Invoke($mobileText) + '=mouse')
    Check 'phone form: whole store by default' ($noScope -match '^302 ' -and $noScope -match 'q=mouse' -and $noScope -notmatch '[?&](st|ct)=') ('got=' + $noScope)
    $picked = Get-Location ('/articoli.aspx?ksms=1&' + $e.Invoke($mobileSelect) + '=' + $e.Invoke('articoli.aspx?st=' + $st + '&ct=' + $ct) + '&' + $e.Invoke($mobileText) + '=mouse')
    Check 'phone form: explicit scope kept' ($picked -match '^302 ' -and $picked -match ('st=' + $st) -and $picked -match ('ct=' + $ct)) ('got=' + $picked)
}

# 7. The menu still marks the current department on a category page.
Check 'menu keeps current department' ($scoped -match "data-ks-current-path='(ancestor|current)'") 'no current marker in the menu'

# 8. The search text is encoded in heading and title (a '<' is refused by ASP.NET request validation with HTTP 500 before the page runs).
$eh = Get-Heading $evil
Check 'heading encodes the query' ($eh -ne $null -and $eh.Contains('x&quot;y&amp;z')) ('h1=' + $eh)
Check 'title encodes the query' (-not (Get-Title $evil).Contains('x"y&z')) ('title=' + (Get-Title $evil))

Write-Host ('checks=' + $checks + ' failures=' + $failures.Count)
if ($failures.Count -gt 0) { Write-Host 'CATALOG_SEARCH_SCOPE_FAIL'; exit 1 }
Write-Host 'CATALOG_SEARCH_SCOPE_PASS'
