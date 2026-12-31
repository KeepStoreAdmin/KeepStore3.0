# CATALOG-EXPORT-FLAG-SITE-1A: «Non esporta» (articoli.Export = 0) vale solo per i feed dei comparatori di prezzo.
# Nel sito nessuna condizione e nessun punteggio dipende da Export; il feed continua a pretendere Export = 1.
# Prova sui sorgenti, con mutazioni in memoria. Uso: Test-ExportFlagSiteScope.ps1 [-RepositoryRoot <cartella>] [-SkipMutants]
[CmdletBinding()]
param([string]$RepositoryRoot, [switch]$SkipMutants)
$ErrorActionPreference = 'Stop'
if (-not $RepositoryRoot) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$feedFile = 'App_Code\KeepStoreFeedService.vb'
$sitePoints = @{
    'App_Code\SearchSuggestCommercialSupport.vb'    = 'suggerimenti'
    'App_Code\CompareCommercialSnapshotProvider.vb' = 'confronto'
    'App_Code\KeepStoreCatalogExportSnapshot.vb'    = 'listino da scaricare'
    'carrello.aspx.vb'                              = 'consigliati del carrello'
    'articoli.aspx.vb'                              = 'ricerca nel catalogo'
}
# Una condizione o un punteggio: la colonna Export dentro COALESCE/IFNULL o accanto a un confronto. Una semplice proiezione (", Export,") non conta.
$predicate = '(?i)(COALESCE|IFNULL)\(\s*(\w+\.)?`?Export`?\s*,|(?<![\w.])(\w+\.)?`?Export`?\s*(=|<>|!=|>|<|\bIS\b|\bIN\b)'
function Get-Code([string]$text) { (($text -split "`r?`n") | Where-Object { $_ -notmatch "^\s*'" }) -join "`n" }
function Read-All {
    $map = @{}
    $root = $RepositoryRoot.TrimEnd('\')
    $files = @(Get-ChildItem -LiteralPath $root -File) + @(Get-ChildItem -LiteralPath $root -Directory | Where-Object { @('Tools', 'Public', 'docs', 'Database Taikun', 'App_Data', 'bin', 'obj', '.git', '.ai-review', '.vscode') -notcontains $_.Name -and -not $_.Name.StartsWith('.') } | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Recurse -File })
    $files | Where-Object { @('.vb', '.aspx', '.ascx', '.ashx', '.master') -contains $_.Extension.ToLowerInvariant() } |
        ForEach-Object { $map[$_.FullName.Substring($RepositoryRoot.TrimEnd('\').Length + 1)] = [IO.File]::ReadAllText($_.FullName) }
    $map
}
function Test-Sources($map) {
    $fail = New-Object 'Collections.Generic.List[string]'
    foreach ($name in $map.Keys) {
        if ($name -ieq $feedFile) { continue }
        if ((Get-Code $map[$name]) -match $predicate) { $fail.Add('E01 ' + $name + ': condizione o punteggio su Export') }
    }
    foreach ($name in $sitePoints.Keys) { if (-not $map.ContainsKey($name)) { $fail.Add('E02 manca ' + $name) } }
    $feed = if ($map.ContainsKey($feedFile)) { Get-Code $map[$feedFile] } else { '' }
    if ($feed -notmatch 'COALESCE\(v\.Export,0\)=1') { $fail.Add('E03 feed: manca COALESCE(v.Export,0)=1') }
    if ($feed -match 'Export,\s*\d\)\s*(<>|!=)') { $fail.Add('E04 feed: confronto diverso da =1') }
    , $fail
}
$sources = Read-All
$result = Test-Sources $sources
foreach ($f in $result) { Write-Host ('  FAIL ' + $f) }
if ($result.Count -gt 0) { Write-Host 'EXPORT_FLAG_SITE_SCOPE FAIL'; exit 1 }
Write-Host ('  ok   E01-E04 (' + $sources.Count + ' file letti)')
$seen = 0
if (-not $SkipMutants) {
    $mutants = @(
        @('M1 filtro nei suggerimenti', 'App_Code\SearchSuggestCommercialSupport.vb', ' WHERE vsuperarticoli.NListino=?promoListino"', ' WHERE vsuperarticoli.NListino=?promoListino AND COALESCE(vsuperarticoli.Export,0)<>0"'),
        @('M2 filtro nel confronto', 'App_Code\CompareCommercialSnapshotProvider.vb', 'COALESCE(a.Abilitato,0)=1"', 'COALESCE(a.Abilitato,0)=1 AND v.Export<>0"'),
        @('M3 filtro nel listino', 'App_Code\KeepStoreCatalogExportSnapshot.vb', 'COALESCE(a.Abilitato,0)=1) x"', 'COALESCE(a.Abilitato,0)=1 AND COALESCE(v.Export,0)<>0) x"'),
        @('M4 filtro nei consigliati', 'carrello.aspx.vb', 'aBase.Abilitato=1 AND v.id>0 ', 'aBase.Abilitato=1 AND IFNULL(v.Export,0)=1 AND v.id>0 '),
        @('M5 premio nella ricerca', 'articoli.aspx.vb', '" + (CASE WHEN COALESCE(InOfferta,0)<>0 THEN 450 ELSE 0 END)"', '" + (CASE WHEN COALESCE(Export,1)<>0 THEN 500 ELSE 0 END)"'),
        @('M6 feed senza filtro', $feedFile, ' AND COALESCE(v.Export,0)=1', ''),
        @('M7 feed con <>0', $feedFile, 'COALESCE(v.Export,0)=1', 'COALESCE(v.Export,0)<>0')
    )
    foreach ($m in $mutants) {
        $copy = @{}; foreach ($k in $sources.Keys) { $copy[$k] = $sources[$k] }
        if (-not $copy[$m[1]].Contains($m[2])) { Write-Host ('  FAIL ' + $m[0] + ': punto di mutazione non trovato'); exit 1 }
        $copy[$m[1]] = $copy[$m[1]].Replace($m[2], $m[3])
        if ((Test-Sources $copy).Count -eq 0) { Write-Host ('  FAIL ' + $m[0] + ': mutazione non vista'); exit 1 }
        $seen++
    }
}
Write-Host ('EXPORT_FLAG_SITE_SCOPE PASS (' + $seen + ' mutazioni viste)')
