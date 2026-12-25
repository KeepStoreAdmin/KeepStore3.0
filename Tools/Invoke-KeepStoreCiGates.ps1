[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Split-Path -Parent $PSScriptRoot),
    [Parameter(Mandatory=$true)][ValidateSet('push','pull_request')][string]$EventName,
    [Parameter(Mandatory=$true)][string]$RefName,
    [Parameter(Mandatory=$true)][string]$CandidateSha,
    [string]$BaseSha
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$RepositoryRoot = (Resolve-Path -LiteralPath $RepositoryRoot).Path.TrimEnd('\')
if ($PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion -lt [version]'5.1' -or
    [IntPtr]::Size -ne 8) { throw 'CI_REQUIRES_WINDOWS_POWERSHELL_51_X64' }
$powershell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'

function Invoke-CiGit([string[]]$Arguments) {
    # Never forward diff contents, Git credentials or native diagnostics to CI logs.
    $result = @(& git -C $RepositoryRoot @Arguments 2>$null)
    if ($LASTEXITCODE -ne 0) { throw 'CI_GIT_VALIDATION_FAILED' }
    return $result
}

function Resolve-CiCommit([string]$Sha) {
    if ($Sha -cnotmatch '^[0-9a-f]{40}$' -or $Sha -eq ('0' * 40)) { throw 'CI_INVALID_COMMIT' }
    $resolved = @(Invoke-CiGit @('rev-parse','--verify',($Sha+'^{commit}')))
    if ($resolved.Count -ne 1 -or $resolved[0] -cne $Sha) { throw 'CI_COMMIT_NOT_AVAILABLE' }
    return $Sha
}

function Invoke-CiGate([string]$Name, [string]$ScriptName, [string[]]$Arguments) {
    $script = Join-Path $RepositoryRoot ('Tools\' + $ScriptName)
    if (-not (Test-Path -LiteralPath $script -PathType Leaf)) { throw ('CI_GATE_MISSING_' + $Name) }
    # A child process isolates explicit exit statements and stale LASTEXITCODE.
    & $powershell -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File $script @Arguments
    if ($LASTEXITCODE -ne 0) { throw ('CI_GATE_FAILED_' + $Name) }
    Write-Output ('CI_GATE_PASS=' + $Name)
}

$top = @(Invoke-CiGit @('rev-parse','--show-toplevel'))
if ($top.Count -ne 1 -or [IO.Path]::GetFullPath($top[0]).TrimEnd('\') -ine $RepositoryRoot) {
    throw 'CI_REPOSITORY_ROOT_MISMATCH'
}
$candidate = Resolve-CiCommit $CandidateSha
$head = @(Invoke-CiGit @('rev-parse','HEAD'))
if ($head.Count -ne 1 -or $head[0] -cne $candidate) { throw 'CI_CHECKOUT_SHA_MISMATCH' }
$null = Invoke-CiGit @('diff','--quiet','HEAD','--')
$null = Invoke-CiGit @('diff','--cached','--quiet','HEAD','--')

if ($EventName -eq 'pull_request') {
    # The workflow checks out PR head, never the synthetic merge tree.
    $base = Resolve-CiCommit $BaseSha
} elseif ($RefName -cmatch '^task/[A-Za-z0-9._/-]+$') {
    # Scan the whole task even after a second push, not only its last commit.
    $mergeBase = @(Invoke-CiGit @('merge-base','origin/frontend-rebuild',$candidate))
    if ($mergeBase.Count -ne 1) { throw 'CI_BASE_UNAVAILABLE' }
    $base = Resolve-CiCommit $mergeBase[0]
} elseif ($RefName -ceq 'frontend-rebuild') {
    # Comparing a stable push against the updated remote ref would scan nothing.
    $base = Resolve-CiCommit $BaseSha
} else {
    throw 'CI_BRANCH_OUTSIDE_SCOPE'
}
$null = Invoke-CiGit @('merge-base','--is-ancestor',$base,$candidate)
$merges = @(Invoke-CiGit @('rev-list','--min-parents=2',($base+'..'+$candidate)))
if ($merges.Count -ne 0) { throw 'CI_NONLINEAR_CANDIDATE' }
$null = Invoke-CiGit @('diff','--check',$base,$candidate,'--')
Write-Output ('CI_GIT_PASS base=' + $base + ' candidate=' + $candidate)

Invoke-CiGate 'SECRETS' 'Test-DatabaseSecretsGuard.ps1' @('-RepositoryRoot',$RepositoryRoot,'-BaseRef',$base)
Invoke-CiGate 'CART_CONSISTENCY' 'Test-CartConsistency.ps1' @()
Invoke-CiGate 'THUMBS_DB' 'Test-RepoNoThumbsDb.ps1' @('-SkipMutants')
# SITE-SNIPPET-REMOVE-1A: nessuna chiave o token in tutti i file versionati, non solo nel diff (circa 1,5 s).
Invoke-CiGate 'REPO_SECRET_FILES' 'Test-RepoNoSecretFiles.ps1' @('-RepositoryRoot',$RepositoryRoot)
# REQUEST-INDEXER-GATE-1A: casi in memoria compresi (circa 3 s).
Invoke-CiGate 'REQUEST_INDEXER' 'Test-RequestIndexerGate.ps1' @()
# SITE-DB-CONN-LEAK-1A: connessioni chiuse in un Finally nelle pagine del negozio (circa 1 s).
Invoke-CiGate 'SITE_CONNECTION_CLOSE' 'Test-SiteConnectionClose.ps1' @('-RepositoryRoot',$RepositoryRoot)
# SITE-DB-POOLING-1B: stato di sessione MySQL solo su connessioni senza pool (sorgenti, circa 5 s; la prova LAB resta locale).
Invoke-CiGate 'POOLING_SESSION_STATE' 'Test-PoolingSessionState.ps1' @('-RepositoryRoot',$RepositoryRoot,'-SkipLab')
# SITE-CATALOG-BRAND-FACET-1A: conteggio delle Marche con join diretta sul listino solo nei casi ammessi (instradamento e mutazioni, senza LAB).
Invoke-CiGate 'CATALOG_BRAND_FACET' 'Test-CatalogBrandFacet.ps1' @('-SkipLab')
# SITE-SEARCH-SUGGEST-PREFILTER-1A: i suggerimenti filtrano per id prima di materializzare il catalogo (sorgente, senza LAB).
Invoke-CiGate 'SEARCH_SUGGEST_PREFILTER' 'Test-SearchSuggestPrefilter.ps1' @('-SkipLab')
Invoke-CiGate 'SEARCH_SUGGEST_NARROW' 'Test-SearchSuggestNarrow.ps1' @()
Invoke-CiGate 'HOME_DEALS_PREFILTER' 'Test-HomeDealsPrefilter.ps1' @('-SkipLab')
Invoke-CiGate 'HOME_BESTSELLER_RANKING' 'Test-HomeBestSellerRanking.ps1' @('-SkipLab')
Invoke-CiGate 'PDP_COMPANION_SEARCH' 'Test-PdpCompanionSearch.ps1' @()
Invoke-CiGate 'PDP_VISITS_ASYNC' 'Test-PdpVisitsAsync.ps1' @('-SkipLab')
Invoke-CiGate 'PDP_SIMILAR_QUERY' 'Test-PdpSimilarQuery.ps1' @('-SkipLab')
# SITE-CATALOG-FACET-LISTINO-1A: conteggi Tipologie, Gruppi e Sottogruppi letti da articoli_listini (instradamento e mutazioni).
Invoke-CiGate 'CATALOG_FACET_LISTINO' 'Test-CatalogFacetListino.ps1' @('-SkipLab')
Invoke-CiGate 'CATALOG_LIST_PAGING' 'Test-CatalogListPaging.ps1' @('-SkipLab')
# SITE-MARKETPLACE-PAGES-HALT-1A: ebay.aspx e amazon.aspx ferme (503 fisso, il code-behind non apre connessioni), elenco chiuso e mutazioni.
Invoke-CiGate 'MARKETPLACE_PAGES_HALTED' 'Test-MarketplacePagesHalted.ps1' @('-RepositoryRoot',$RepositoryRoot)
# SITE-COUPON-PAGES-HALT-1A: pagine coupon/groupon ferme (503), ingresso di aggiungi fermo, lettori dei buoni sconto con Finally.
Invoke-CiGate 'COUPON_PAGES_HALTED' 'Test-CouponPagesHalted.ps1' @('-RepositoryRoot',$RepositoryRoot)
# NEWSLETTER-DB-TESTS-PRIVATE-1A: i test che installano e tolgono gli oggetti newsletter restano sul MySQL privato (solo sorgente, 1 s).
Invoke-CiGate 'PRIVATE_MYSQL_TESTS' 'Test-PrivateMySql.ps1' @('-SourceOnly')
Invoke-CiGate 'PRECOMPILE' 'Test-KeepStorePrecompileSafe.ps1' @('-RepositoryRoot',$RepositoryRoot)
Write-Output 'KEEPSTORE_SOURCE_GATES_PASS'
