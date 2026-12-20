[CmdletBinding()]
param([switch]$SkipLab)
# SITE-CATALOG-FACET-CACHE-1A - i quattro conteggi dei filtri del catalogo (marche, tipologie, gruppi, sottogruppi) restano in cache
# 120 secondi solo quando la loro SQL prende il percorso veloce di articoli_listini (residui ammessi: categoria, settore, mr/tp/gr/sg;
# niente ricerca, disponibilita, ricondizionati, offerta, spedizione gratuita, prezzo, promozioni). Solo in quel caso il filtro riceve
# i soli parametri che la sua SQL usa, cosi la chiave della cache (database + SQL + parametri) e la stessa per le scelte che non legge;
# negli altri casi tutti i parametri come prima (la ricerca li riusa). Interruttore: appSettings KeepStoreCatalogFacetCacheEnabled.
# (R) modulo App_Code/CatalogBrandFacetSql.vb compilato: cacheabilita per filtro, parametri usati, durata, piu mutazioni;
# (A) sorgente di articoli.aspx.vb e articoli.aspx;
# (C) sito LAB: il nome di una marca cambiato fra due richieste uguali NON si vede (cache), con il prezzo minimo SI vede (niente cache).
# Solo ASCII (PS 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$fail = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }

$modPath = Join-Path $root 'App_Code\CatalogBrandFacetSql.vb'
$modSrc = [IO.File]::ReadAllText($modPath)
$page = [IO.File]::ReadAllText((Join-Path $root 'articoli.aspx.vb'))
$markup = [IO.File]::ReadAllText((Join-Path $root 'articoli.aspx'))

# Residuo, join promozioni, join prezzo, cacheabile atteso (uguale per i quattro filtri). Residui come li scrive articoli.aspx.vb.
$bodies = @(
    @('WHERE 1=1 ', '', '', $true),
    @('WHERE 1=1  AND varticolibase.MarcheId IN (?mr0,?mr1) ', '', '', $true),
    @('WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId)  AND varticolibase.MarcheId IN (?mr10) ', '', '', $true),
    @('WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId)  AND varticolibase.TipologieId IN (?tp0)  AND varticolibase.GruppiId IN (?gr0)  AND varticolibase.SottogruppiId IN (?sg0) ', '', '', $true),
    @('WHERE 1=1  AND COALESCE(vsuperarticoli.Ricondizionato,0) = 1 ', '', '', $false),
    @('WHERE 1=1  AND (varticolibase.OfferteId=?OfferteId) ', '', '', $false),
    @('WHERE 1=1  AND (ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1)', '', '', $false),
    @("WHERE 1=1  AND (SpedizioneGratis_Listini LIKE CONCAT('%', ?NListino, ';%'))", '', '', $false),
    @('WHERE 1=1  AND 1=0 ', '', '', $false),
    @('WHERE 1=1  AND varticolibase.id IN (/*ks-search-ids*/) ', '', '', $false),
    @('WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId) ', ' INNER JOIN (SELECT 1) ks_promo_catalog ON 1=1 ', '', $false),
    @('WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId) ', '', ' LEFT OUTER JOIN (SELECT 1) atc_default ON 1=1 ', $false)
)
$allNames = @('NListino', 'ksRcEnabled', 'ksHasVatOverride', 'ksVatOverride', 'qExact', 'qLike', 'SettoriId', 'CategorieId', 'OfferteId',
    'mr0', 'mr1', 'mr10', 'tp0', 'gr0', 'sg0', 'Pmin', 'Pmax', 'TagliaId', 'ColoreId', 'nlistino', 'CurrentUserId', 'EvaluationDate')
$builders = @('BuildSelectCommand', 'BuildTipologieCommand', 'BuildGruppiCommand', 'BuildSottogruppiCommand')

function Get-Module([string]$src) {
    $name = 'KsFacetCache' + [guid]::NewGuid().ToString('N')
    Add-Type -TypeDefinition ($src.Replace('Public Module CatalogBrandFacetSql', 'Public Module ' + $name)) -Language VisualBasic -ReferencedAssemblies @('System.dll') | Out-Null
    return ([AppDomain]::CurrentDomain.GetAssemblies() | ForEach-Object { $_.GetType($name, $false) } | Where-Object { $_ } | Select-Object -First 1)
}
function Test-Module([string]$src) {
    $bad = @()
    try { $t = Get-Module $src } catch { return @('compilazione') }
    $uses = $t.GetMethod('UsesParameter'); $cache = $t.GetMethod('IsCacheableCommand')
    if ($null -eq $uses -or $null -eq $cache) { return @('UsesParameter o IsCacheableCommand mancante') }
    foreach ($b in $builders) {
        foreach ($bc in $bodies) {
            $sql = [string]$t.GetMethod($b).Invoke($null, @($bc[0], $bc[1], $bc[2]))
            if ([bool]$cache.Invoke($null, @($sql)) -ne $bc[3]) { $bad += ($b + ' cacheabile atteso=' + $bc[3] + ' per ' + $bc[0]) }
            # oracolo indipendente: i nomi dopo ? o @ nella SQL, senza distinguere maiuscole (il connettore non le distingue)
            $tokens = @([regex]::Matches($sql, '[?@]([A-Za-z_][A-Za-z0-9_]*)') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() })
            foreach ($n in $allNames) {
                $expected = $tokens -contains $n.ToLowerInvariant()
                if ([bool]$uses.Invoke($null, @($sql, $n)) -ne $expected) { $bad += ($b + ' ' + $n + ' usato atteso=' + $expected) }
            }
        }
    }
    if ([bool]$cache.Invoke($null, @([string]$null))) { $bad += 'IsCacheableCommand vero senza SQL' }
    if (-not [bool]$uses.Invoke($null, @('x=?NListino', 'NListino'))) { $bad += 'parametro in fondo alla SQL perso' }
    $secField = $t.GetField('CacheSeconds')
    if ($null -eq $secField -or [int]$secField.GetValue($null) -ne 120) { $bad += 'CacheSeconds diverso da 120' }
    return $bad
}

Write-Host '(R) modulo compilato'
$bad = @(Test-Module $modSrc)
Note ($bad.Count -eq 0) ('R01 cacheabilita e parametri usati (4 filtri x ' + $bodies.Count + ' casi x ' + $allNames.Count + ' nomi), durata 120' + $(if ($bad.Count) { ' - ' + (($bad | Select-Object -First 5) -join '; ') } else { '' }))
$mutants = @(
    @('M1 mr1 vale anche per mr10', '(?![0-9A-Za-z_])', ''),
    @('M2 sempre cacheabile', 'Return selectCommand IsNot Nothing AndAlso selectCommand.Contains(ListinoJoin)', 'Return selectCommand IsNot Nothing'),
    @('M3 maiuscole distinte', 'RegexOptions.IgnoreCase Or RegexOptions.CultureInvariant', 'RegexOptions.CultureInvariant'),
    @('M4 durata zero (eterna)', 'Public Const CacheSeconds As Integer = 120', 'Public Const CacheSeconds As Integer = 0'),
    @('M5 disponibilita ammessa nel percorso veloce', 'CategorieId=\?CategorieId\) ', 'CategorieId=\?CategorieId\) | AND \(ROUND\(COALESCE\(vsuperarticoli\.Giacenza,0\)-COALESCE\(vsuperarticoli\.Impegnata,0\),5\)>=1\)')
)
foreach ($m in $mutants) {
    if (-not $modSrc.Contains($m[1])) { Note $false ($m[0] + ': ancora non trovata'); continue }
    $mb = @(Test-Module ($modSrc.Replace($m[1], $m[2])))
    Note ($mb.Count -gt 0) ($m[0] + ' -> rossa (' + $mb.Count + ')')
}

Write-Host '(A) sorgente'
$cfg = [regex]::Match($page, '(?s)For Each facetSource As SqlDataSource In New SqlDataSource\(\) \{Me\.sdsMarche, Me\.sdsTipologie, Me\.sdsGruppo, Me\.sdsSottogruppo\}(.*?)\r?\n\s*Next')
Note $cfg.Success 'A01 i quattro filtri configurati in un solo ciclo'
$blk = if ($cfg.Success) { $cfg.Groups[1].Value } else { '' }
Note ($blk -match 'If CatalogFacetCacheEnabled\(\) AndAlso CatalogBrandFacetSql\.IsCacheableCommand\(facetSource\.SelectCommand\) Then') 'A02 cache solo con interruttore acceso e SQL veloce del filtro'
Note ($blk -match 'CopyUsedParams\(Me\.sdsArticoli\.SelectParameters, facetSource\)' -and $blk -match 'Else\s*\r?\n\s*CopyParams\(Me\.sdsArticoli\.SelectParameters, facetSource\.SelectParameters\)') 'A03 parametri usati solo nel ramo cacheabile, altrimenti tutti come prima'
Note ($blk -match 'facetSource\.EnableCaching = True' -and $blk -match 'facetSource\.CacheDuration = CatalogBrandFacetSql\.CacheSeconds' -and $blk -match 'facetSource\.CacheExpirationPolicy = DataSourceCacheExpiry\.Absolute') 'A04 durata dal modulo, scadenza assoluta'
Note ($page -match 'AppSettings\("KeepStoreCatalogFacetCacheEnabled"\)') 'A05 interruttore KeepStoreCatalogFacetCacheEnabled'
Note (-not ($markup -match '(?i)EnableCaching')) 'A06 nessuna cache scritta nel markup'
Note (-not ($page -match 'CopyParams\(Me\.sdsArticoli\.SelectParameters, Me\.sds(Marche|Tipologie|Gruppo|Sottogruppo)')) 'A07 nessuna copia dei parametri fuori dal ciclo'

if ($SkipLab) { if ($fail.Count) { Write-Host ('CATALOG_FACET_CACHE FAIL ' + $fail.Count); exit 1 }; Write-Host 'CATALOG_FACET_CACHE PASS (senza LAB)'; exit 0 }

Write-Host '(C) sito LAB'
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$brand = ''; $orig = ''
try {
    # categoria con piu marche (id letti dal LAB)
    $ct = Get-Scalar "SELECT a.CategorieId AS ksval FROM articoli a WHERE a.CategorieId>0 AND a.MarcheId>0 GROUP BY a.CategorieId HAVING COUNT(DISTINCT a.MarcheId) >= 3 ORDER BY COUNT(DISTINCT a.MarcheId) DESC, a.CategorieId LIMIT 1;"
    Note ($ct -match '^\d+$') 'C01 categoria con almeno tre marche'
    $jar = Join-Path $tmp 'jar.txt'
    $nonce = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $path = '/articoli.aspx?ct=' + $ct
    $first = Invoke-Http $path $jar
    # la categoria puo rimandare al suo indirizzo canonico dello stesso sito: si segue una volta
    if (($first.Status -eq 301 -or $first.Status -eq 302) -and $first.Location -ne '') {
        $loc = $first.Location
        if ($loc.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { $loc = $loc.Substring($base.Length) }
        if ($loc.StartsWith('/')) { $path = $loc; $first = Invoke-Http $path $jar }
    }
    Note ($first.Status -eq 200) ('C02 prima richiesta 200 (' + $first.Status + ' ' + $path + ')')
    $m = [regex]::Match($first.Body, "data-ks-batch-key=""mr"" data-ks-batch-value='(\d+)'>\s*<span>([^<]+)<")
    Note $m.Success 'C03 il filtro Marche mostra almeno una marca'
    if ($m.Success) {
        $brand = $m.Groups[1].Value
        $orig = Get-Scalar ("SELECT Descrizione AS ksval FROM Marche WHERE id=" + [int]$brand + ";")
        $mark = 'KSCACHE' + $nonce
        $null = Invoke-Sql ("UPDATE Marche SET Descrizione=CONCAT(Descrizione,' " + $mark + "') WHERE id=" + [int]$brand + " AND @@server_uuid IS NOT NULL;") -Write
        $second = Invoke-Http $path $jar
        Note ($second.Status -eq 200 -and $second.Body.Contains("data-ks-batch-value='" + $brand + "'") -and -not $second.Body.Contains($mark)) 'C04 stessa richiesta: conteggi dalla cache (nome cambiato non visibile)'
        $priced = Invoke-Http ($path + $(if ($path.Contains('?')) { '&' } else { '?' }) + 'pmin=0.01') $jar
        Note ($priced.Status -eq 200 -and $priced.Body.Contains($mark)) 'C05 con il prezzo minimo niente cache: nome cambiato visibile'
    }
} finally {
    if ($brand -match '^\d+$' -and $orig -ne '') {
        $null = Invoke-Sql ("UPDATE Marche SET Descrizione=SUBSTRING_INDEX(Descrizione,' KSCACHE',1) WHERE id=" + [int]$brand + " AND Descrizione LIKE '% KSCACHE%' AND @@server_uuid IS NOT NULL;") -Write
        $back = Get-Scalar ("SELECT Descrizione AS ksval FROM Marche WHERE id=" + [int]$brand + ";")
        Note ($back -eq $orig) 'C06 nome della marca ripristinato'
    }
    Close-LabSite
}

if ($fail.Count -gt 0 -or $e2e.Count -gt 0) { Write-Host ('CATALOG_FACET_CACHE FAIL ' + ($fail.Count + $e2e.Count)); exit 1 }
Write-Host 'CATALOG_FACET_CACHE PASS'
exit 0
