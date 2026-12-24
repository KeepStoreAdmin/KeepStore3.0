[CmdletBinding()]
param([switch]$SkipLab)
# SITE-CATALOG-BRAND-FACET-1A - il conteggio delle Marche nei filtri del catalogo (articoli.aspx) legge l'appartenenza al listino
# direttamente da articoli_listini (indice UNIQUE ArticoliId, NListino) invece che dalla vista vsuperarticoli, ma SOLO quando gli altri
# filtri sono tutti su colonne di varticolibase (categoria, tipologie, gruppi, sottogruppi) e non ci sono join di promozioni o prezzi.
# In ogni altro caso la SQL di prima, byte per byte.
# (A) sorgente; (R) instradamento con il modulo App_Code/CatalogBrandFacetSql.vb compilato, piu mutazioni;
# (B) database LAB: stessa risposta della SQL di prima su 11 listini e filtri, in una transazione annullata che toglie a
# qualche articolo (e a una marca intera) la riga di un listino e mette una riga con NListino NULL. Solo ASCII (PS 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$fail = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }

# La SQL di prima, scritta qui dal testo originale di articoli.aspx.vb (1271-1279), indipendente dal modulo.
$marcheFilter = ' AND varticolibase.MarcheId in \(([^\)])+\) '
function Get-LegacySql([string]$body, [string]$pj, [string]$qj) {
    $w = ' LEFT JOIN vsuperarticoli ON vsuperarticoli.Id = varticolibase.id ' + $pj + $qj + $body + ' AND Nlistino=?NListino'
    return 'select `varticolibase`.`MarcheId` AS `MarcheId`,`Marche`.`Descrizione` AS `Descrizione`,' +
        '`Marche`.`Ordinamento` AS `Ordinamento`,count(DISTINCT `varticolibase`.`id`) AS `Numero`' +
        ' from `varticolibase` join `Marche` on(`varticolibase`.`MarcheId` = `Marche`.`id`) ' +
        [regex]::Replace($w, $marcheFilter, '', [Text.RegularExpressions.RegexOptions]::IgnoreCase) +
        ' group by `varticolibase`.`MarcheId`, `Marche`.`Descrizione`, `Marche`.`Ordinamento` order by `Numero` DESC, `Marche`.`Descrizione`, `varticolibase`.`MarcheId`'  # CATALOG-FILTERS-LAYOUT-1A: per numero
}

Write-Host '(A) sorgente'
$modPath = Join-Path $root 'App_Code\CatalogBrandFacetSql.vb'
$page = [IO.File]::ReadAllText((Join-Path $root 'articoli.aspx.vb'))
Note ([IO.File]::Exists($modPath)) 'A01 modulo App_Code/CatalogBrandFacetSql.vb presente'
Note ([regex]::IsMatch($page, 'Me\.sdsMarche\.SelectCommand\s*=\s*CatalogBrandFacetSql\.BuildSelectCommand\(\s*brandFacetWhere2\s*,\s*promotionFacetJoin\s*,\s*quantityOneFacetJoin\s*\)')) 'A02 sdsMarche usa CatalogBrandFacetSql.BuildSelectCommand'
Note ([regex]::IsMatch($page, 'Dim brandFacetWhere2 As String = strWhere2\s*\r?\n\s*\r?\n\s*Me\.sdsMarche\.SelectCommand')) 'A03 residuo salvato subito dopo l''ultima parte del filtro (SITE-CATALOG-FACET-LISTINO-1A)'
Note (-not $page.Contains('Me.sdsMarche.SelectCommand =' + "`r`n" + '            "select `varticolibase`.`MarcheId`')) 'A04 nessuna SQL Marche scritta ancora nella pagina'
if (-not [IO.File]::Exists($modPath)) { Write-Host ('CATALOG_BRAND_FACET FAIL ' + $fail.Count); exit 1 }
$modSrc = [IO.File]::ReadAllText($modPath)

# Casi: residuo (prima della composizione), join promo, join prezzo, percorso atteso.
$cases = @(
    @('base', 'WHERE 1=1 ', '', '', $true),
    @('mr', 'WHERE 1=1  AND varticolibase.MarcheId IN (?mr0) ', '', '', $true),
    @('mr2', 'WHERE 1=1  AND varticolibase.MarcheId IN (?mr0,?mr1) ', '', '', $true),
    @('ct', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId) ', '', '', $true),
    @('mrct', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId)  AND varticolibase.MarcheId IN (?mr0) ', '', '', $true),
    @('tp', 'WHERE 1=1  AND varticolibase.TipologieId IN (?tp0,?tp1) ', '', '', $true),
    @('grsg', 'WHERE 1=1  AND varticolibase.GruppiId IN (?gr0)  AND varticolibase.SottogruppiId IN (?sg0) ', '', '', $true),
    @('settore', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId)  AND varticolibase.MarcheId IN (?mr0) ', '', '', $true),
    @('ctsettore', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId)  AND (varticolibase.CategorieId=?CategorieId) ', '', '', $true),
    @('settorericond', 'WHERE 1=1  AND COALESCE(vsuperarticoli.Ricondizionato,0) = 1  AND (vsuperarticoli.SettoriId=?SettoriId) ', '', '', $false),
    @('ricond', 'WHERE 1=1  AND COALESCE(vsuperarticoli.Ricondizionato,0) = 1 ', '', '', $false),
    @('offerta', 'WHERE 1=1  AND (varticolibase.OfferteId=?OfferteId) ', '', '', $false),
    @('spedgratis', "WHERE 1=1  AND (SpedizioneGratis_Listini LIKE CONCAT('%', ?NListino, ';%'))", '', '', $false),
    @('chiuso', 'WHERE 1=1  AND 1=0 ', '', '', $false),
    @('disp', 'WHERE 1=1  AND (ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1)', '', '', $false),
    @('promo', 'WHERE 1=1  AND varticolibase.MarcheId IN (?mr0) ', ' INNER JOIN (SELECT 1) ks_promo_catalog ON 1=1 ', '', $false),
    @('prezzo', 'WHERE 1=1 ', '', ' LEFT OUTER JOIN (SELECT 1) atc_default ON 1=1 ', $false),
    @('ricerca', 'WHERE 1=1  AND varticolibase.id IN (/*ks-search-ids*/) ', '', '', $false),
    @('tpvuoto', 'WHERE 1=1  AND varticolibase.TipologieId IN () ', '', '', $false),
    @('tpiniezione', 'WHERE 1=1  AND varticolibase.TipologieId IN (?tp0) OR 1=1 ', '', '', $false),
    @('senzawhere', ' AND (varticolibase.CategorieId=?CategorieId) ', '', '', $false),
    @('ctdoppio', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId)  AND (varticolibase.CategorieId=?CategorieId) ', '', '', $true)
)
$fastJoin = ' JOIN `articoli_listini` `ks_al` ON `ks_al`.`ArticoliId` = `varticolibase`.`id` AND `ks_al`.`NListino`=?NListino '

function Test-Routing([string]$src, [string]$tag) {
    $name = 'KsBrandFacet' + [guid]::NewGuid().ToString('N')
    $code = $src.Replace('Public Module CatalogBrandFacetSql', 'Public Module ' + $name)
    $refs = @('System.dll')
    Add-Type -TypeDefinition $code -Language VisualBasic -ReferencedAssemblies $refs | Out-Null
    $t = ([AppDomain]::CurrentDomain.GetAssemblies() | ForEach-Object { $_.GetType($name, $false) } | Where-Object { $_ } | Select-Object -First 1)
    $bad = @()
    foreach ($c in $cases) {
        $fast = [bool]$t.GetMethod('UsesListinoJoin').Invoke($null, @($c[1], $c[2], $c[3]))
        $sql = [string]$t.GetMethod('BuildSelectCommand').Invoke($null, @($c[1], $c[2], $c[3]))
        if ($fast -ne $c[4]) { $bad += ($c[0] + ' percorso=' + $fast) ; continue }
        if ($fast) {
            $expected = (Get-LegacySql $c[1] '' '').Replace(' LEFT JOIN vsuperarticoli ON vsuperarticoli.Id = varticolibase.id ', $fastJoin).Replace(' AND Nlistino=?NListino', '').Replace(' AND (vsuperarticoli.SettoriId=?SettoriId) ', ' AND (varticolibase.SettoriId=?SettoriId) ')
            if ($sql -cne $expected) { $bad += ($c[0] + ' SQL veloce inattesa') }
        } elseif ($sql -cne (Get-LegacySql $c[1] $c[2] $c[3])) { $bad += ($c[0] + ' SQL di prima cambiata') }
    }
    return $bad
}

Write-Host '(R) instradamento (modulo compilato)'
$bad = @(Test-Routing $modSrc 'reale')
Note ($bad.Count -eq 0) ('R01 ' + $cases.Count + ' casi: percorso atteso e SQL attesa' + $(if ($bad.Count) { ' - ' + ($bad -join '; ') } else { '' }))

$mutants = @(
    @('M1 listino tolto dalla join veloce', ' AND `ks_al`.`NListino`=?NListino ', ' '),
    @('M2 ricondizionati ammessi', 'CategorieId=\?CategorieId\) ', 'CategorieId=\?CategorieId\) | AND COALESCE\(vsuperarticoli\.Ricondizionato,0\) = 1 '),
    @('M3 AND 1=0 ammesso', 'CategorieId=\?CategorieId\) ', 'CategorieId=\?CategorieId\) | AND 1=0 '),
    @('M4 sempre la SQL di prima', 'Return AdmittedResidue.IsMatch(', 'Return False AndAlso AdmittedResidue.IsMatch('),
    @('M5 filtro marca non tolto nel percorso veloce', 'Dim body As String = Regex.Replace(where2Body, ownFilter, String.Empty, RegexOptions.IgnoreCase)', 'Dim body As String = where2Body'),
    @('M7 settore non riscritto', 'body.Replace(SettoreView, SettoreBase)', 'body'),
    @('M6 join di promozioni ignorata', 'If Not String.IsNullOrEmpty(promotionFacetJoin) OrElse', 'If False OrElse')
)
foreach ($m in $mutants) {
    if (-not $modSrc.Contains($m[1])) { Note $false ($m[0] + ': ancora non trovata'); continue }
    $mb = @(Test-Routing ($modSrc.Replace($m[1], $m[2])) $m[0])
    Note ($mb.Count -gt 0) ($m[0] + ' -> rossa (' + $mb.Count + ' casi)')
}

if ($SkipLab) { if ($fail.Count) { Write-Host ('CATALOG_BRAND_FACET FAIL ' + $fail.Count); exit 1 }; Write-Host 'CATALOG_BRAND_FACET PASS (senza LAB)'; exit 0 }

Write-Host '(B) LAB: stessa risposta della SQL di prima'
. (Join-Path $root 'Tools\KeepStoreLabSiteHttp.ps1')
. (Join-Path $root 'Tools\KeepStoreLabSiteGuard.ps1')
if (-not (Lock-LabSiteTests)) { Write-Host 'LAB_BUSY: un altro test usa il LAB'; exit 1 }
. (Join-Path $root 'Tools\KeepStoreLabStockFixture.ps1')
$null = Add-Type -TypeDefinition $modSrc -Language VisualBasic -ReferencedAssemblies @('System.dll') -PassThru

# Valori reali del LAB: due categorie, tipologia, gruppo, sottogruppo piu frequenti; marca intera da togliere al listino 3.
$v = (Get-SqlCheckedScalar "SELECT CONCAT_WS('|', (SELECT CategorieId FROM varticolibase WHERE CategorieId>0 GROUP BY CategorieId ORDER BY COUNT(*) DESC, CategorieId LIMIT 1), (SELECT TipologieId FROM varticolibase WHERE TipologieId>0 GROUP BY TipologieId ORDER BY COUNT(*) DESC, TipologieId LIMIT 1), (SELECT GruppiId FROM varticolibase WHERE GruppiId>0 GROUP BY GruppiId ORDER BY COUNT(*) DESC, GruppiId LIMIT 1), (SELECT SottoGruppiId FROM varticolibase WHERE SottoGruppiId>0 GROUP BY SottoGruppiId ORDER BY COUNT(*) DESC, SottoGruppiId LIMIT 1), (SELECT v.MarcheId FROM varticolibase v JOIN articoli_listini a3 ON a3.ArticoliId=v.id AND a3.NListino=3 GROUP BY v.MarcheId HAVING COUNT(DISTINCT v.id) BETWEEN 2 AND 6 ORDER BY v.MarcheId LIMIT 1), (SELECT MIN(id) FROM varticolibase WHERE CategorieId>0)) AS ksval;").Split('|')
$ct = $v[0]; $tp = $v[1]; $gr = $v[2]; $sg = $v[3]; $brand = $v[4]
$ctArticle = Get-SqlCheckedScalar ("SELECT MIN(v.id) AS ksval FROM varticolibase v JOIN articoli_listini a3 ON a3.ArticoliId=v.id AND a3.NListino=3 JOIN articoli_listini a7 ON a7.ArticoliId=v.id AND a7.NListino=7 WHERE v.CategorieId=$ct AND v.MarcheId<>$brand;")
$st = Get-SqlCheckedScalar "SELECT SettoriId AS ksval FROM varticolibase WHERE SettoriId>0 GROUP BY SettoriId ORDER BY COUNT(*) DESC, SettoriId LIMIT 1;"
$params = @{ CategorieId = $ct; tp0 = $tp; gr0 = $gr; sg0 = $sg; mr0 = $brand; SettoriId = $st }
$filters = @(
    @('base', 'WHERE 1=1 '),
    @('mr', 'WHERE 1=1  AND varticolibase.MarcheId IN (?mr0) '),
    @('ct', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId) '),
    @('tp', 'WHERE 1=1  AND varticolibase.TipologieId IN (?tp0) '),
    @('gr', 'WHERE 1=1  AND varticolibase.GruppiId IN (?gr0) '),
    @('sg', 'WHERE 1=1  AND varticolibase.SottogruppiId IN (?sg0) '),
    @('cttp', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId)  AND varticolibase.TipologieId IN (?tp0)  AND varticolibase.MarcheId IN (?mr0) '),
    @('st', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId) ')
)
function Set-Params([string]$sql, [int]$listino) {
    $sql = $sql.Replace('?NListino', [string]$listino)
    foreach ($k in $params.Keys) { $sql = [regex]::Replace($sql, '\?' + $k + '(?![0-9A-Za-z_])', [string]$params[$k]) }
    return $sql
}
$h = "CONCAT(COUNT(*),'/',COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(':',MarcheId,Descrizione,Ordinamento,Numero) ORDER BY rn SEPARATOR '|')),'-'))"
$sql = "SET SESSION group_concat_max_len = 10000000;`nSTART TRANSACTION;`n" +
    # Prova: la marca intera e un articolo di categoria perdono il listino 3; un articolo ha una riga con NListino NULL al posto del listino 7.
    "DELETE FROM articoli_listini WHERE NListino=3 AND (ArticoliId IN (SELECT id FROM articoli WHERE MarcheId=$brand) OR ArticoliId=$ctArticle) AND @@server_uuid IS NOT NULL;`n" +
    "UPDATE articoli_listini SET NListino=NULL WHERE NListino=7 AND ArticoliId=$ctArticle;`n" +
    "SELECT CONCAT('probe|', (SELECT COUNT(*) FROM articoli_listini WHERE NListino=3 AND ArticoliId IN (SELECT id FROM articoli WHERE MarcheId=$brand)), '|', (SELECT COUNT(*) FROM articoli_listini WHERE NListino IS NULL AND ArticoliId=$ctArticle)) AS k;`n"
$keys = New-Object Collections.Generic.List[string]
foreach ($listino in 1..11) {
    foreach ($f in $filters) {
        $key = 'L' + $listino + '-' + $f[0]
        $keys.Add($key)
        $old = Set-Params (Get-LegacySql $f[1] '' '') $listino
        $new = Set-Params ([CatalogBrandFacetSql]::BuildSelectCommand($f[1], '', '')) $listino
        if (-not [CatalogBrandFacetSql]::UsesListinoJoin($f[1], '', '')) { Note $false ($key + ' non prende il percorso veloce') }
        $sql += "SELECT '$key' AS k, (SELECT $h FROM (SELECT o.*, ROW_NUMBER() OVER () rn FROM ($old) o) x) AS o, (SELECT $h FROM (SELECT n.*, ROW_NUMBER() OVER () rn FROM ($new) n) y) AS n;`n"
    }
}
$sql += "ROLLBACK;`nSELECT CONCAT('after|', (SELECT COUNT(*) FROM articoli_listini WHERE NListino IS NULL AND ArticoliId=$ctArticle), '|', (SELECT COUNT(*) FROM articoli_listini WHERE NListino=3 AND ArticoliId=$ctArticle)) AS k;`n"
$out = @(Invoke-SqlChecked $sql -Write)
$res = @{}; $probe = ''; $after = ''
foreach ($line in $out) {
    $c = ([string]$line).Split("`t")
    if ($c[0].StartsWith('probe|')) { $probe = $c[0] } elseif ($c[0].StartsWith('after|')) { $after = $c[0] } elseif ($c.Count -eq 3 -and $c[0] -match '^L\d+-') { $res[$c[0]] = $c }
}
Note ($probe -eq 'probe|0|1') ('B01 dati di prova applicati nella transazione (' + $probe + ')')
$diff = 0; $l3 = ''; $l1 = ''
foreach ($k in $keys) {
    $r = $res[$k]
    if ($null -eq $r) { Note $false ($k + ' risposta mancante'); continue }
    if ($r[1] -ne $r[2]) { $diff++; Write-Host ('       diverso ' + $k + ' ' + $r[1] + ' / ' + $r[2]) }
}
Note ($keys.Count -eq 88 -and $diff -eq 0) ('B02 ' + $keys.Count + ' confronti (11 listini x 8 filtri), differenze=' + $diff)
Note ($res['L3-base'][1] -ne $res['L1-base'][1] -and $res['L3-ct'][1] -ne $res['L1-ct'][1] -and $res['L7-ct'][1] -ne $res['L1-ct'][1]) 'B03 il listino conta davvero: listini 3 e 7 diversi dal listino 1 nelle stesse condizioni'
Note ($after -eq 'after|0|1' -and $ctArticle -match '^[1-9][0-9]*$') ('B04 transazione annullata, dati invariati (' + $after + ')')

if ($fail.Count -gt 0) { Write-Host ('CATALOG_BRAND_FACET FAIL ' + $fail.Count); exit 1 }
Write-Host 'CATALOG_BRAND_FACET PASS'
exit 0
