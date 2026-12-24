# CATALOG-SEARCH-MATCH-1A: a search with several words shows the products that contain all of them; only when none does,
# the results fall back to any word (as before). One word searches do not change.
# Read-only GET requests to a local KeepStore site (default: Smoke 8443, forced to loopback, TLS verified), plus source checks.
# Data-independent oracle: with all words required, count("a b") <= min(count("a"), count("b")); with any word it was >= max.
# Use:  powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Test-CatalogSearchMatch.ps1 [-BaseUrl https://www.taikun.it:8443] [-SourceOnly]
param(
    [string]$BaseUrl = 'https://www.taikun.it:8443',
    [int]$TimeoutSeconds = 120,
    [switch]$SourceOnly
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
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

function Check([string]$Name, [bool]$Ok, [string]$Detail) {
    $script:checks++
    if ($Ok) { Write-Host ('OK   ' + $Name) } else { Write-Host ('FAIL ' + $Name + ' :: ' + $Detail); $script:failures.Add($Name) }
}

function Get-Count([string]$Html) {
    $m = [regex]::Match($Html, 'lblCatalogSummary">\s*(?:\d+-\d+ di )?(\d+) risultat')
    if ($m.Success) { return [int]$m.Groups[1].Value }
    if ($Html -match 'lblCatalogSummary">\s*0 risultati') { return 0 }
    return -1
}

function Get-Titles([string]$Html) {
    $list = @()
    foreach ($m in [regex]::Matches($Html, 'ks-card-title">(.*?)</', 'Singleline')) {
        $list += ([System.Net.WebUtility]::HtmlDecode(($m.Groups[1].Value -replace '<[^>]+>', '')) -replace '\s+', ' ').Trim()
    }
    return $list
}

function Get-BrandFacetSum([string]$Html) {
    $sum = 0
    foreach ($m in [regex]::Matches($Html, 'data-ks-batch-key="mr" data-ks-batch-value=''\d+''>\s*<span>[^<]*</span>\s*<small>(\d+)</small>', 'Singleline')) { $sum += [int]$m.Groups[1].Value }
    return $sum
}

function Search([string]$Query) {
    $html = Get-Page ('/articoli.aspx?q=' + [Uri]::EscapeDataString($Query))
    return [pscustomobject]@{ Query = $Query; Html = $html; Count = (Get-Count $html) }
}

# --- source checks (filled after decisione.md) ---
$vb = [IO.File]::ReadAllText((Join-Path $repo 'articoli.aspx.vb'))
$ready = [IO.File]::ReadAllText((Join-Path $repo 'App_Code\KeepStoreSearchReady.vb'))
Check 'S01 ready results keyed by the new rule version' ($ready.Contains('Public Const AlgorithmVersion As String = "search-ready-2"')) 'AlgorithmVersion not bumped'
function Body([string]$Text, [string]$Start, [string]$End) {
    $i = $Text.IndexOf($Start); if ($i -lt 0) { return '' }
    $j = $Text.IndexOf($End, $i); if ($j -lt 0) { return '' }
    return $Text.Substring($i, $j - $i)
}
$vbn = $vb.Replace("`r`n", "`n")
$head = (& git -C $repo show 'origin/frontend-rebuild:articoli.aspx.vb' | Out-String).Replace("`r`n", "`n")
$whereNow = Body $vbn 'Private Shared Function BuildCatalogSearchWhere(' 'End Function'
$whereBase = Body $head 'Private Shared Function BuildCatalogSearchWhere(' 'End Function'
Check 'S02 any-word condition unchanged (fallback, one word, no word)' ($whereNow.Length -gt 100 -and $whereNow -eq $whereBase -and $vbn.Contains("            Else`n                searchWhereMain = BuildCatalogSearchWhere(searchTokens.Count)`n")) 'BuildCatalogSearchWhere or its call changed'
$all = Body $vbn 'Private Shared Function BuildCatalogAllWordsWhere(' 'End Function'
Check 'S03 all words: groups joined with AND inside the outer parenthesis, only from two words' ($all.Contains('If words Is Nothing OrElse words.Count < 2 Then Return String.Empty') -and $all.Contains('Return phraseWhere.Substring(0, phraseWhere.Length - 1) & "OR (" & String.Join(" AND ", groups) & "))"') -and $all.Contains('groups.Add("(" & String.Join(" OR ", forms) & ")")')) 'group SQL'
Check 'S04 groups use word forms, never synonyms' ($all.Contains('KeepStoreSearchHeadRank.WordForms(words(g))') -and -not $all.Contains('ExpandSearchTokens') -and -not $all.Contains('Synonym')) 'synonyms in groups'
$decide = $vbn.IndexOf('Dim allWordsWhere As String = BuildCatalogAllWordsWhere(KeepStoreSearchHeadRank.Tokens(userCerca),')
$compute = $vbn.IndexOf('catalogReadyCompute = New KeepStoreSearchReady.ComputeRequest')
Check 'S05 decision before the queued calculation copies parameters and condition' ($decide -gt 0 -and $compute -gt $decide) ('decide ' + $decide + ' compute ' + $compute)
Check 'S06 read error keeps all words and hides filters (never treated as zero)' ($vbn.Contains("If allWordsIds Is Nothing Then`n                        searchWhereMain = allWordsWhere`n                        catalogSearchIdsCache = String.Empty`n                    ElseIf allWordsIds.Count > 0 Then`n                        searchWhereMain = allWordsWhere")) 'error branch'
$hr = [IO.File]::ReadAllText((Join-Path $repo 'App_Code\KeepStoreSearchHeadRank.vb')).Replace("`r`n", "`n")
Check 'S07 word forms: a/e/i/o from 5 letters, Forms of the ranking unchanged' ($hr.Contains('If token.Length >= 5 AndAlso "aeio".IndexOf(token(token.Length - 1)) >= 0 Then') -and $hr.Contains('If token.Length > 4 AndAlso (token.EndsWith("i", StringComparison.Ordinal) OrElse token.EndsWith("e", StringComparison.Ordinal)) Then')) 'forms'

if (-not $SourceOnly) {
    # --- behaviour on the site ---
    $pairs = @(@('pen', 'drive'), @('mouse', 'wireless'), @('cavo', 'hdmi'), @('cuffie', 'bluetooth'))
    foreach ($p in $pairs) {
        $a = Search $p[0]; $b = Search $p[1]; $ab = Search ($p[0] + ' ' + $p[1])
        $min = [Math]::Min($a.Count, $b.Count)
        Check ('B01 all words: "' + $ab.Query + '" ' + $ab.Count + ' <= min(' + $a.Count + ', ' + $b.Count + ')') ($ab.Count -gt 0 -and $ab.Count -le $min) ('count ' + $ab.Count)
        $brands = Get-BrandFacetSum $ab.Html
        Check ('B02 brand filter of "' + $ab.Query + '" within the results (' + $brands + ' <= ' + $ab.Count + ')') ($brands -le $ab.Count) ('brand sum ' + $brands)
    }
    $pd = Search 'pen drive'
    $titles = @(Get-Titles $pd.Html)
    Check 'B03 pen drive: first page without the floppy drive' (-not ($titles | Where-Object { $_ -match '(?i)floppy' })) ($titles -join ' | ')
    Check 'B04 pen drive: first card is a pen drive' ($titles.Count -gt 0 -and $titles[0] -match '(?i)pen ?drive') ($titles | Select-Object -First 1)
    $mouse = Search 'mouse'; $fallback = Search 'zzqx mouse'
    Check ('B05 one word unchanged path, mouse > 0 (' + $mouse.Count + ')') ($mouse.Count -gt 0) ''
    Check ('B06 unknown word + real word falls back to any word (' + $fallback.Count + ' = ' + $mouse.Count + ')') ($fallback.Count -eq $mouse.Count) ''
    $none = Search 'zzqxw yyqk'
    Check 'B07 no match at all: empty page as before' ($none.Count -eq 0) ('count ' + $none.Count)
    $code = Search 'DTXG2/64GB'
    $codeTitles = @(Get-Titles $code.Html)
    Check ('B08 code with slash: few results with the code first (' + $code.Count + ')') ($code.Count -ge 1 -and $code.Count -le 10 -and $codeTitles.Count -gt 0 -and $codeTitles[0] -match '(?i)DTXG2/64GB') ($codeTitles | Select-Object -First 1)
    $mixed = Search 'kingston DTXG2'
    Check ('B09 brand + code: found and not wider than the code alone (' + $mixed.Count + ')') ($mixed.Count -ge 1 -and $mixed.Count -le (Search 'DTXG2').Count) ''
}

Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $failures.Count)
if ($failures.Count -gt 0) { Write-Host 'CATALOG_SEARCH_MATCH_FAIL'; exit 1 }
Write-Host 'CATALOG_SEARCH_MATCH_PASS'
exit 0
