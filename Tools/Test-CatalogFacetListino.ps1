[CmdletBinding()]
param([switch]$SkipLab)
# SITE-CATALOG-FACET-LISTINO-1A - i conteggi dei filtri Tipologie, Gruppi e Sottogruppi del catalogo (articoli.aspx) leggono
# l'appartenenza al listino da articoli_listini invece che dalla vista vsuperarticoli, con la stessa regola gia usata per le Marche
# (SITE-CATALOG-BRAND-FACET-1A): solo quando gli altri filtri sono tutti su colonne di varticolibase (categoria, marche, tipologie,
# gruppi, sottogruppi) e non ci sono join di promozioni o prezzi. In ogni altro caso la SQL di prima, byte per byte.
# (A) sorgente; (R) instradamento con il modulo App_Code/CatalogBrandFacetSql.vb compilato, piu mutazioni;
# (B) database LAB: stessa risposta della SQL di prima su 11 listini x 7 filtri x 3 filtri laterali, in una transazione annullata
# che toglie a qualche articolo (e a una tipologia intera) la riga di un listino e mette una riga con NListino NULL. Solo ASCII (PS 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$fail = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }
$ic = [Text.RegularExpressions.RegexOptions]::IgnoreCase

# Le tre SQL di prima, dal testo originale di articoli.aspx.vb (stable 30aac952, righe 1278-1305), indipendenti dal modulo.
$facets = @(
    @{ Name = 'Tipologie'; Fn = 'BuildTipologieCommand'; Own = ' AND varticolibase.TipologieId in \(([^\)])+\) '
       Head = 'select `varticolibase`.`TipologieId` AS `TipologieId`,`tipologie`.`Descrizione` AS `Descrizione`,' +
              '`tipologie`.`Ordinamento` AS `Ordinamento`,count(DISTINCT `varticolibase`.`id`) AS `Numero`,' +
              'MIN(`ks_contesto`.`Descrizione`) AS `ContestoDescrizione`,COUNT(*) OVER (PARTITION BY `tipologie`.`Descrizione`) AS `OmonimiNumero`' +
              ' from `varticolibase` join `tipologie` on(`varticolibase`.`TipologieId` = `tipologie`.`id`) ' +
              ' LEFT JOIN `categorie` `ks_contesto` ON `ks_contesto`.`id` = `tipologie`.`CategorieId` '
       Tail = ' group by `varticolibase`.`TipologieId`, `tipologie`.`Descrizione`, `tipologie`.`Ordinamento` order by CASE WHEN `tipologie`.`Ordinamento`>0 THEN 0 ELSE 1 END, CASE WHEN `tipologie`.`Ordinamento`>0 THEN `tipologie`.`Ordinamento` ELSE 0 END, `Numero` DESC, `tipologie`.`Descrizione`, `varticolibase`.`TipologieId`'
       Cols = 'TipologieId' },
    @{ Name = 'Gruppi'; Fn = 'BuildGruppiCommand'; Own = ' AND varticolibase.GruppiId in \(([^\)])+\) '
       Head = 'select `varticolibase`.`GruppiId` AS `GruppiId`,' +
              '`Gruppi`.`Descrizione` AS `Descrizione`,`Gruppi`.`Ordinamento` AS `Ordinamento`,' +
              'count(DISTINCT `varticolibase`.`id`) AS `Numero`,' +
              'MIN(`ks_contesto`.`Descrizione`) AS `ContestoDescrizione`,COUNT(*) OVER (PARTITION BY `Gruppi`.`Descrizione`) AS `OmonimiNumero`' +
              ' from `varticolibase` join `Gruppi` on(`varticolibase`.`GruppiId` = `Gruppi`.`id`) ' +
              ' LEFT JOIN `tipologie` `ks_contesto` ON `ks_contesto`.`id` = `Gruppi`.`IdPadre` '
       Tail = ' group by `varticolibase`.`GruppiId`, `Gruppi`.`Descrizione`, `Gruppi`.`Ordinamento` order by `Numero` DESC, `Gruppi`.`Descrizione`, `varticolibase`.`GruppiId`'
       Cols = 'GruppiId' },
    @{ Name = 'Sottogruppi'; Fn = 'BuildSottogruppiCommand'; Own = ' AND varticolibase.SottogruppiId in \(([^\)])+\) '
       Head = 'select `varticolibase`.`SottoGruppiId` AS `SottoGruppiId`,' +
              '`SottoGruppi`.`Descrizione` AS `Descrizione`,`SottoGruppi`.`Ordinamento` AS `Ordinamento`,' +
              'count(DISTINCT `varticolibase`.`id`) AS `Numero`,' +
              'MIN(`ks_contesto`.`Descrizione`) AS `ContestoDescrizione`,COUNT(*) OVER (PARTITION BY `SottoGruppi`.`Descrizione`) AS `OmonimiNumero`' +
              ' from `varticolibase` join `SottoGruppi` on(`varticolibase`.`SottoGruppiId` = `SottoGruppi`.`id`) ' +
              ' LEFT JOIN `Gruppi` `ks_contesto` ON `ks_contesto`.`id` = `SottoGruppi`.`IdPadre` '
       Tail = ' group by `varticolibase`.`SottoGruppiId`, `SottoGruppi`.`Descrizione`, `SottoGruppi`.`Ordinamento` order by `Numero` DESC, `SottoGruppi`.`Descrizione`, `varticolibase`.`SottoGruppiId`'
       Cols = 'SottoGruppiId' }
)
function Get-LegacySql($f, [string]$body, [string]$pj, [string]$qj) {
    $w = ' LEFT JOIN vsuperarticoli ON vsuperarticoli.Id = varticolibase.id ' + $pj + $qj + $body + ' AND Nlistino=?NListino'
    return $f.Head + [regex]::Replace($w, $f.Own, '', $ic) + $f.Tail
}
$fastJoin = ' JOIN `articoli_listini` `ks_al` ON `ks_al`.`ArticoliId` = `varticolibase`.`id` AND `ks_al`.`NListino`=?NListino '
function Get-FastSql($f, [string]$body) {
    $b = [regex]::Replace($body, $f.Own, '', $ic).Replace(' AND (vsuperarticoli.SettoriId=?SettoriId) ', ' AND (varticolibase.SettoriId=?SettoriId) ')
    return $f.Head + $fastJoin + $b + $f.Tail
}

Write-Host '(A) sorgente'
$modPath = Join-Path $root 'App_Code\CatalogBrandFacetSql.vb'
$page = [IO.File]::ReadAllText((Join-Path $root 'articoli.aspx.vb'))
$modSrc = [IO.File]::ReadAllText($modPath)
foreach ($p in @(@('sdsTipologie', 'BuildTipologieCommand'), @('sdsGruppo', 'BuildGruppiCommand'), @('sdsSottogruppo', 'BuildSottogruppiCommand'))) {
    Note ([regex]::IsMatch($page, 'Me\.' + $p[0] + '\.SelectCommand\s*=\s*CatalogBrandFacetSql\.' + $p[1] + '\(\s*brandFacetWhere2\s*,\s*promotionFacetJoin\s*,\s*quantityOneFacetJoin\s*\)')) ('A01 ' + $p[0] + ' usa la propria funzione con il residuo prima della composizione')
}
Note ([regex]::IsMatch($page, 'Me\.sdsMarche\.SelectCommand\s*=\s*CatalogBrandFacetSql\.BuildSelectCommand\(\s*brandFacetWhere2\s*,\s*promotionFacetJoin\s*,\s*quantityOneFacetJoin\s*\)')) 'A02 sdsMarche invariata'
Note (-not [regex]::IsMatch($page, 'Regex\.Replace\(strWhere2, " AND varticolibase\.(Tipologie|Gruppi|Sottogruppi)Id in')) 'A03 nessuna facet compone ancora la SQL con strWhere2 nella pagina'
Note ([regex]::IsMatch($page, 'Dim brandFacetWhere2 As String = strWhere2\s*\r?\n\s*\r?\n\s*Me\.sdsMarche\.SelectCommand')) 'A04 residuo salvato subito dopo l''ultima parte del filtro'

# Residui (prima della composizione), join promo, join prezzo, percorso veloce atteso.
$cases = @(
    @('base', 'WHERE 1=1 ', '', '', $true),
    @('mr', 'WHERE 1=1  AND varticolibase.MarcheId IN (?mr0) ', '', '', $true),
    @('mr2', 'WHERE 1=1  AND varticolibase.MarcheId IN (?mr0,?mr1) ', '', '', $true),
    @('ct', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId) ', '', '', $true),
    @('ctmr', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId)  AND varticolibase.MarcheId IN (?mr0) ', '', '', $true),
    @('tp', 'WHERE 1=1  AND varticolibase.TipologieId IN (?tp0,?tp1) ', '', '', $true),
    @('gr', 'WHERE 1=1  AND varticolibase.GruppiId IN (?gr0) ', '', '', $true),
    @('sg', 'WHERE 1=1  AND varticolibase.SottogruppiId IN (?sg0) ', '', '', $true),
    @('tutti', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId)  AND varticolibase.MarcheId IN (?mr0)  AND varticolibase.TipologieId IN (?tp0)  AND varticolibase.GruppiId IN (?gr0)  AND varticolibase.SottogruppiId IN (?sg0) ', '', '', $true),
    @('settore', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId)  AND varticolibase.MarcheId IN (?mr0) ', '', '', $true),
    @('settorect', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId)  AND (varticolibase.CategorieId=?CategorieId)  AND varticolibase.TipologieId IN (?tp0) ', '', '', $true),
    @('settorericond', 'WHERE 1=1  AND COALESCE(vsuperarticoli.Ricondizionato,0) = 1  AND (vsuperarticoli.SettoriId=?SettoriId) ', '', '', $false),
    @('settoredisp', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId)  AND (ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1)', '', '', $false),
    @('settoreprezzo', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId) ', '', ' LEFT OUTER JOIN (SELECT 1) atc_default ON 1=1 ', $false),
    @('settorealtro', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId2) ', '', '', $false),
    @('spedgratis', "WHERE 1=1  AND (SpedizioneGratis_Listini LIKE CONCAT('%', ?NListino, ';%'))", '', '', $false),
    @('ricond', 'WHERE 1=1  AND COALESCE(vsuperarticoli.Ricondizionato,0) = 1 ', '', '', $false),
    @('offerta', 'WHERE 1=1  AND (varticolibase.OfferteId=?OfferteId) ', '', '', $false),
    @('chiuso', 'WHERE 1=1  AND 1=0 ', '', '', $false),
    @('disp', 'WHERE 1=1  AND (ROUND(COALESCE(vsuperarticoli.Giacenza,0)-COALESCE(vsuperarticoli.Impegnata,0),5)>=1)', '', '', $false),
    @('promo', 'WHERE 1=1  AND varticolibase.MarcheId IN (?mr0) ', ' INNER JOIN (SELECT 1) ks_promo_catalog ON 1=1 ', '', $false),
    @('prezzo', 'WHERE 1=1 ', '', ' LEFT OUTER JOIN (SELECT 1) atc_default ON 1=1 ', $false),
    @('ricerca', 'WHERE 1=1  AND varticolibase.id IN (/*ks-search-ids*/) ', '', '', $false),
    @('mrvuoto', 'WHERE 1=1  AND varticolibase.MarcheId IN () ', '', '', $false),
    @('mriniezione', 'WHERE 1=1  AND varticolibase.MarcheId IN (?mr0) OR 1=1 ', '', '', $false),
    @('mrletterale', 'WHERE 1=1  AND varticolibase.MarcheId IN (5) ', '', '', $false),
    @('senzawhere', ' AND (varticolibase.CategorieId=?CategorieId) ', '', '', $false)
)

function Get-Module([string]$src) {
    $name = 'KsFacet' + [guid]::NewGuid().ToString('N')
    Add-Type -TypeDefinition ($src.Replace('Public Module CatalogBrandFacetSql', 'Public Module ' + $name)) -Language VisualBasic -ReferencedAssemblies @('System.dll') | Out-Null
    return ([AppDomain]::CurrentDomain.GetAssemblies() | ForEach-Object { $_.GetType($name, $false) } | Where-Object { $_ } | Select-Object -First 1)
}
function Test-Routing([string]$src) {
    $bad = @()
    try { $t = Get-Module $src } catch { return @('non compila') }
    foreach ($f in $facets) {
        $build = $t.GetMethod($f.Fn)
        if ($null -eq $build) { $bad += ($f.Fn + ' assente'); continue }
        foreach ($c in $cases) {
            $sql = [string]$build.Invoke($null, @($c[1], $c[2], $c[3]))
            if ($c[4]) { $exp = Get-FastSql $f $c[1] } else { $exp = Get-LegacySql $f $c[1] $c[2] $c[3] }
            if ($sql -cne $exp) { $bad += ($f.Name + '/' + $c[0] + $(if ($sql.Contains('ks_al')) { ' veloce' } else { ' vecchia' })) }
        }
    }
    return $bad
}

Write-Host '(R) instradamento (modulo compilato)'
$bad = @(Test-Routing $modSrc)
Note ($bad.Count -eq 0) ('R01 ' + ($cases.Count * 3) + ' casi: percorso e SQL attesi' + $(if ($bad.Count) { ' - ' + ($bad -join '; ') } else { '' }))

$mutants = @(
    @('M1 listino tolto dalla join veloce', ' AND `ks_al`.`NListino`=?NListino ', ' '),
    @('M2 ricondizionati ammessi', 'CategorieId=\?CategorieId\) ', 'CategorieId=\?CategorieId\) | AND COALESCE\(vsuperarticoli\.Ricondizionato,0\) = 1 '),
    @('M3 marche non ammesse', 'MarcheId IN \(\?mr\d+(?:,\?mr\d+)*\)|', ''),
    @('M4 join di promozioni ignorata', 'If Not String.IsNullOrEmpty(promotionFacetJoin) OrElse', 'If False OrElse'),
    @('M6 join di prezzo ignorata', 'OrElse Not String.IsNullOrEmpty(quantityOneFacetJoin) Then', 'Then'),
    @('M7 settore non riscritto', 'body.Replace(SettoreView, SettoreBase)', 'body'),
    @('M8 filtro di un''altra facet', 'Return BuildFacet(TipologieHead, TipologieFilter,', 'Return BuildFacet(TipologieHead, GruppiFilter,'),
    @('M5 sempre la SQL di prima', 'Return AdmittedResidue.IsMatch(', 'Return False AndAlso AdmittedResidue.IsMatch(')
)
foreach ($m in $mutants) {
    if (-not $modSrc.Contains($m[1])) { Note $false ($m[0] + ': ancora non trovata'); continue }
    $mb = @(Test-Routing ($modSrc.Replace($m[1], $m[2])))
    Note ($mb.Count -gt 0) ($m[0] + ' -> rossa (' + $mb.Count + ' casi)')
}

if ($SkipLab) { if ($fail.Count) { Write-Host ('CATALOG_FACET_LISTINO FAIL ' + $fail.Count); exit 1 }; Write-Host 'CATALOG_FACET_LISTINO PASS (senza LAB)'; exit 0 }

Write-Host '(B) LAB: stessa risposta della SQL di prima'
. (Join-Path $root 'Tools\KeepStoreLabSiteHttp.ps1')
. (Join-Path $root 'Tools\KeepStoreLabSiteGuard.ps1')
if (-not (Lock-LabSiteTests)) { Write-Host 'LAB_BUSY: un altro test usa il LAB'; exit 1 }
. (Join-Path $root 'Tools\KeepStoreLabStockFixture.ps1')
$mod = Get-Module $modSrc

# Valori reali del LAB; una tipologia intera (2-6 articoli nel listino 3) perde il listino 3; un articolo di categoria perde il 3 e ha NULL al posto del 7.
$v = (Get-SqlCheckedScalar "SELECT CONCAT_WS('|', (SELECT CategorieId FROM varticolibase WHERE CategorieId>0 GROUP BY CategorieId ORDER BY COUNT(*) DESC, CategorieId LIMIT 1), (SELECT TipologieId FROM varticolibase WHERE TipologieId>0 GROUP BY TipologieId ORDER BY COUNT(*) DESC, TipologieId LIMIT 1), (SELECT GruppiId FROM varticolibase WHERE GruppiId>0 GROUP BY GruppiId ORDER BY COUNT(*) DESC, GruppiId LIMIT 1), (SELECT SottoGruppiId FROM varticolibase WHERE SottoGruppiId>0 GROUP BY SottoGruppiId ORDER BY COUNT(*) DESC, SottoGruppiId LIMIT 1), (SELECT MarcheId FROM varticolibase WHERE MarcheId>0 GROUP BY MarcheId ORDER BY COUNT(*) DESC, MarcheId LIMIT 1), (SELECT SettoriId FROM varticolibase WHERE SettoriId>0 GROUP BY SettoriId ORDER BY COUNT(*) DESC, SettoriId LIMIT 1), (SELECT v.TipologieId FROM varticolibase v JOIN articoli_listini a3 ON a3.ArticoliId=v.id AND a3.NListino=3 WHERE v.TipologieId>0 GROUP BY v.TipologieId HAVING COUNT(DISTINCT v.id) BETWEEN 2 AND 6 ORDER BY v.TipologieId LIMIT 1)) AS ksval;").Split('|')
$st = $v[5]; $tpGone = $v[6]
# Categoria, marca, tipologia, gruppo e sottogruppo coerenti: dalla stessa riga piu frequente del settore (risultati non vuoti).
$w = (Get-SqlCheckedScalar "SELECT CONCAT_WS('|', CategorieId, MarcheId, TipologieId, GruppiId, SottoGruppiId) AS ksval FROM varticolibase WHERE SettoriId=$st AND CategorieId>0 AND MarcheId>0 AND TipologieId>0 AND GruppiId>0 AND SottoGruppiId>0 GROUP BY CategorieId, MarcheId, TipologieId, GruppiId, SottoGruppiId ORDER BY COUNT(*) DESC LIMIT 1;").Split('|')
$ct = $w[0]; $mr = $w[1]; $tp = $w[2]; $gr = $w[3]; $sg = $w[4]
$ctArticle = Get-SqlCheckedScalar ("SELECT MIN(v.id) AS ksval FROM varticolibase v JOIN articoli_listini a3 ON a3.ArticoliId=v.id AND a3.NListino=3 JOIN articoli_listini a7 ON a7.ArticoliId=v.id AND a7.NListino=7 WHERE v.CategorieId=$ct AND v.TipologieId<>$tpGone;")
$params = @{ CategorieId = $ct; tp0 = $tp; gr0 = $gr; sg0 = $sg; mr0 = $mr; SettoriId = $st }
$filters = @(
    @('base', 'WHERE 1=1 '),
    @('mr', 'WHERE 1=1  AND varticolibase.MarcheId IN (?mr0) '),
    @('ct', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId) '),
    @('tp', 'WHERE 1=1  AND varticolibase.TipologieId IN (?tp0) '),
    @('gr', 'WHERE 1=1  AND varticolibase.GruppiId IN (?gr0) '),
    @('sg', 'WHERE 1=1  AND varticolibase.SottogruppiId IN (?sg0) '),
    @('ctmrtp', 'WHERE 1=1  AND (varticolibase.CategorieId=?CategorieId)  AND varticolibase.MarcheId IN (?mr0)  AND varticolibase.TipologieId IN (?tp0) '),
    @('st', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId) '),
    @('stct', 'WHERE 1=1  AND (vsuperarticoli.SettoriId=?SettoriId)  AND (varticolibase.CategorieId=?CategorieId) ')
)
function Set-Params([string]$sql, [int]$listino) {
    $sql = $sql.Replace('?NListino', [string]$listino)
    foreach ($k in $params.Keys) { $sql = [regex]::Replace($sql, '\?' + $k + '(?![0-9A-Za-z_])', [string]$params[$k]) }
    return $sql
}
$sql = "SET SESSION group_concat_max_len = 10000000;`nSTART TRANSACTION;`n" +
    "DELETE FROM articoli_listini WHERE NListino=3 AND (ArticoliId IN (SELECT id FROM articoli WHERE TipologieId=$tpGone) OR ArticoliId=$ctArticle) AND @@server_uuid IS NOT NULL;`n" +
    "UPDATE articoli_listini SET NListino=NULL WHERE NListino=7 AND ArticoliId=$ctArticle;`n" +
    "SELECT CONCAT('probe|', (SELECT COUNT(*) FROM articoli_listini WHERE NListino=3 AND ArticoliId IN (SELECT id FROM articoli WHERE TipologieId=$tpGone)), '|', (SELECT COUNT(*) FROM articoli_listini WHERE NListino IS NULL AND ArticoliId=$ctArticle)) AS k;`n"
$keys = New-Object Collections.Generic.List[string]
foreach ($f in $facets) {
    $h = "CONCAT(COUNT(*),'/',COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(':',QUOTE(" + $f.Cols + "),QUOTE(Descrizione),QUOTE(Ordinamento),QUOTE(Numero),QUOTE(ContestoDescrizione),QUOTE(OmonimiNumero)) ORDER BY " + $f.Cols + " SEPARATOR '|')),'-'))"
    foreach ($listino in 1..11) {
        foreach ($fl in $filters) {
            $key = $f.Name + '-L' + $listino + '-' + $fl[0]
            $keys.Add($key)
            $new = [string]$mod.GetMethod($f.Fn).Invoke($null, @($fl[1], '', ''))
            if (-not $new.Contains('ks_al')) { Note $false ($key + ' non prende il percorso veloce') }
            $old = Set-Params (Get-LegacySql $f $fl[1] '' '') $listino
            $new = Set-Params $new $listino
            $sql += "SELECT '$key' AS k, (SELECT $h FROM ($old) x) AS o, (SELECT $h FROM ($new) y) AS n;`n"
        }
    }
}
$sql += "ROLLBACK;`nSELECT CONCAT('after|', (SELECT COUNT(*) FROM articoli_listini WHERE NListino IS NULL AND ArticoliId=$ctArticle), '|', (SELECT COUNT(*) FROM articoli_listini WHERE NListino=3 AND ArticoliId=$ctArticle)) AS k;`n"
$out = @(Invoke-SqlChecked $sql -Write)
$res = @{}; $probe = ''; $after = ''
foreach ($line in $out) {
    $c = ([string]$line).Split("`t")
    if ($c[0].StartsWith('probe|')) { $probe = $c[0] } elseif ($c[0].StartsWith('after|')) { $after = $c[0] } elseif ($c.Count -eq 3 -and $c[0] -match '-L\d+-') { $res[$c[0]] = $c }
}
Note ($probe -eq 'probe|0|1') ('B01 dati di prova applicati nella transazione (' + $probe + ')')
$diff = 0; $empty = 0
foreach ($k in $keys) {
    $r = $res[$k]
    if ($null -eq $r) { Note $false ($k + ' risposta mancante'); continue }
    if ($r[1] -ne $r[2]) { $diff++; Write-Host ('       diverso ' + $k + ' ' + $r[1] + ' / ' + $r[2]) }
    if ($k -match '-L1-' -and $r[1].StartsWith('0/')) { $empty++; Write-Host ('       vuoto ' + $k) }
}
Note ($keys.Count -eq 297 -and $diff -eq 0) ('B02 ' + $keys.Count + ' confronti (3 filtri x 11 listini x 9 residui), differenze=' + $diff)
Note ($empty -eq 0) ('B05 nessun confronto vuoto sul listino 1 (vuoti=' + $empty + ')')
Note ($res['Tipologie-L3-base'][1] -ne $res['Tipologie-L1-base'][1] -and $res['Gruppi-L7-ct'][1] -ne $res['Gruppi-L1-ct'][1]) 'B03 il listino conta davvero: listini 3 e 7 diversi dal listino 1'
Note ($after -eq 'after|0|1' -and $ctArticle -match '^[1-9][0-9]*$') ('B04 transazione annullata, dati invariati (' + $after + ')')

if ($fail.Count -gt 0) { Write-Host ('CATALOG_FACET_LISTINO FAIL ' + $fail.Count); exit 1 }
Write-Host 'CATALOG_FACET_LISTINO PASS'
exit 0
