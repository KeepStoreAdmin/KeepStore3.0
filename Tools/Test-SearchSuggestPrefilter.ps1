# SITE-SEARCH-SUGGEST-PREFILTER-1A: i suggerimenti della ricerca filtrano per id PRIMA di materializzare il catalogo del listino.
# (S) sorgente: un solo predicato di testo (SearchMatchPredicate) usato dentro (alias s) e fuori (alias v) nei due chiamanti;
#     recenti con prefiltro per id; CatalogFrom() invariato per chi non passa un prefiltro.
# (L) LAB (salvo -SkipLab): stesse richieste a search_suggest.aspx con il codice della base (BaseRef) e con quello del worktree,
#     anonimo e con l'utente di prova; le risposte JSON devono essere identiche byte per byte. I due file del sito LAB sono
#     salvati prima e rimessi alla fine in ogni caso. Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.
param([switch]$SkipLab, [string]$BaseRef = 'origin/frontend-rebuild', [switch]$KeepTiming)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$fail = New-Object Collections.Generic.List[string]
$files = @('search_suggest.aspx.vb', 'App_Code/SearchSuggestCommercialSupport.vb')

# ---------- (S) sorgente ----------
$s = [IO.File]::ReadAllText((Join-Path $root 'search_suggest.aspx.vb'))
$c = [IO.File]::ReadAllText((Join-Path $root 'App_Code/SearchSuggestCommercialSupport.vb'))
if ($c -notmatch 'Public Function CatalogFrom\(\) As String\s+Return CatalogFrom\(Nothing\)') { $fail.Add('S1 CatalogFrom() senza prefiltro delega a CatalogFrom(Nothing)') }
if ($c -notmatch 'vsuperarticoli\.id IN \(') { $fail.Add('S2 CatalogFrom(prefiltro) filtra per id dentro la tabella derivata') }
if ($c -notmatch 'NListino=\?promoListino AND " & prefilter') { $fail.Add('S3 il prefiltro resta nel listino corrente') }
if ($s -notmatch 'Private (Shared )?Function SearchMatchPredicate\(') { $fail.Add('S4 un solo predicato di testo: SearchMatchPredicate') }
$uses = [regex]::Matches($s, 'CatalogFrom\((If\(query\.Length > 0, )?SearchMatchPredicate\(SearchSuggestCommercialSupport\.PrefilterAlias').Count
if ($uses -lt 2) { $fail.Add('S5 ricerca e guida v2 passano il predicato come prefiltro (trovati ' + $uses + ')') }
if ([regex]::Matches($s, 'LIKE @qContains OR LOWER\(COALESCE\(v\.DescrizioneHTML').Count -gt 0) { $fail.Add('S6 il testo del filtro non e piu scritto a mano con alias v') }
if ($s -notmatch 'CatalogFrom\(RecentIdsPrefilter\(') { $fail.Add('S7 i recenti filtrano per id prima della tabella derivata') }
if ($fail.Count -gt 0) { $fail | ForEach-Object { Write-Host ('  FAIL ' + $_) }; Write-Host 'SEARCH_SUGGEST_PREFILTER FAIL (sorgente)'; exit 1 }
Write-Host '  ok   sorgente (S1-S7)'
if ($SkipLab) { Write-Host 'SEARCH_SUGGEST_PREFILTER PASS (sorgente; LAB saltato)'; exit 0 }

# ---------- (L) LAB ----------
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$site = 'C:\Temp\KeepStoreRegOrderLab-20261025\site'
$backup = Join-Path $tmp 'site-backup'
New-Item -ItemType Directory -Force -Path $backup | Out-Null
foreach ($f in $files) { Copy-Item -LiteralPath (Join-Path $site $f) -Destination (Join-Path $backup ($f -replace '/', '_')) -Force }

$queries = @(
    'q=toner', 'q=toner+hp', 'q=mouse+logitech', 'q=stampante', 'q=stampanti', 'q=hp', 'q=cavo+hdmi', 'q=910-004424',
    'q=logitech', 'q=samsung', 'q=monitor+27', 'q=ssd+1tb', 'q=cartuccia', 'q=caricatore', 'q=pc+ricondizionato',
    'q=tastiera', 'q=cuffie', 'q=router', 'q=asciugacapelli', 'q=perch%C3%A9', 'q=100%25', 'q=a_b', 'q=co', 'q=bordercolor',
    'q=monitor+sotto+200+%E2%82%AC', 'q=zzzznessunrisultato', 'q=toner&st=2', 'q=mouse&disponibile=1', 'q=monitor&pmax=150',
    'q=stampante&inpromo=1', 'q=mouse&ordinamento=p_basso', 'q=monitor&ordinamento=p_alto', 'q=toner&ordinamento=p_offerta',
    'q=ricondizionato&refurbished=1', 'q=toner&mode=ai', 'q=stampante+laser&mode=guided', 'q=stampante&mode=guided2&st=2',
    'q=&mode=guided2&st=2', 'q=&recent=20871,21000,19000'
)
function Capture([string]$tag, [string]$jar) {
    $out = @{}; $times = @()
    foreach ($q in $queries) {
        $path = '/search_suggest.aspx?' + $q + $(if ($q -match 'mode=guided') { '&limit=6' } else { '&limit=10' }) + $(if ($q -match 'mode=') { '' } else { '&mode=marketplace' })
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $r = Invoke-Http $path $jar
        $sw.Stop(); $times += $sw.Elapsed.TotalSeconds
        $out[$q] = ([string]$r.Status) + '|' + $r.Body
    }
    $avg = ($times | Measure-Object -Average).Average
    Write-Host ('  ' + $tag + ': ' + $queries.Count + ' richieste, media ' + [Math]::Round($avg, 2) + ' s, max ' + [Math]::Round(($times | Measure-Object -Maximum).Maximum, 2) + ' s')
    return $out
}
# Base fedele ai byte: i file del sito LAB salvati all'inizio, solo se il loro hash Git coincide con BaseRef (niente git show decodificato).
function Deploy([string]$which) {
    foreach ($f in $files) {
        $dest = Join-Path $site $f
        if ($which -eq 'base') { Copy-Item -LiteralPath (Join-Path $backup ($f -replace '/', '_')) -Destination $dest -Force }
        else { Copy-Item -LiteralPath (Join-Path $root $f) -Destination $dest -Force }
    }
}
foreach ($f in $files) {
    $h1 = (& git -C $root hash-object ('--path=' + $f) (Join-Path $backup ($f -replace '/', '_'))).Trim()
    $h2 = (& git -C $root rev-parse ($BaseRef + ':' + $f)).Trim()
    if ($h1 -ne $h2) { Write-Host ('SEARCH_SUGGEST_PREFILTER FAIL il sito LAB non e alla base ' + $BaseRef + ': ' + $f); Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue; exit 1 }
}
function Warm([string]$jar) { $null = Invoke-Http '/' $jar; $null = Invoke-Http '/search_suggest.aspx?q=warm&limit=1&mode=marketplace' $jar }
function Compare-Runs($a, $b, [string]$label) {
    $diff = 0; $nonOk = 0
    foreach ($q in $queries) {
        if ($a[$q] -cne $b[$q]) { $diff++; Write-Host ('  FAIL ' + $label + ' risposta diversa: ' + $q) }
        if (-not $a[$q].StartsWith('200|')) { $nonOk++; if ($nonOk -le 4) { $m = [regex]::Match($a[$q], '"code":"([a-z_]+)"'); Write-Host ('  nota ' + $label + ' non-200: ' + $q + ' -> ' + $a[$q].Split('|')[0] + ' ' + $m.Groups[1].Value) } }
    }
    Check ($diff -eq 0) ($label + ': ' + $queries.Count + ' risposte identiche byte per byte')
    Check ($nonOk -eq 0) ($label + ': la base risponde 200 a ogni richiesta (non-200: ' + $nonOk + ')')
}
try {
    $anon = Join-Path $tmp 'anon.txt'; $user = Join-Path $tmp 'user.txt'
    Deploy 'base'; Warm $anon
    $a1 = Capture 'base anonimo' $anon
    $logged = $false
    if ((Test-Path -LiteralPath $secretFile) -and (Get-Command Invoke-Login -ErrorAction SilentlyContinue)) { $logged = ((Invoke-Login $user $false).Status -eq 302); if ($logged) { $null = Invoke-Http '/' $user } }
    if ($logged) { $a2 = Capture 'base utente' $user }
    Deploy 'new'; Warm $anon
    $b1 = Capture 'nuovo anonimo' $anon
    Compare-Runs $a1 $b1 'anonimo'
    if ($logged) { $user2 = Join-Path $tmp 'user2.txt'; $relogged = ((Invoke-Login $user2 $false).Status -eq 302); $null = Invoke-Http '/' $user2; Check $relogged 'nuovo accesso dell utente di prova'; $b2 = Capture 'nuovo utente' $user2; Compare-Runs $a2 $b2 'utente di prova' } else { Write-Host '  nota: utente di prova non disponibile, confronto solo anonimo' }
} finally {
    foreach ($f in $files) { Copy-Item -LiteralPath (Join-Path $backup ($f -replace '/', '_')) -Destination (Join-Path $site $f) -Force }
    Write-Host '  sito LAB ripristinato'
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($e2e.Count -gt 0) { Write-Host 'SEARCH_SUGGEST_PREFILTER FAIL'; exit 1 }
Write-Host 'SEARCH_SUGGEST_PREFILTER PASS'
exit 0
