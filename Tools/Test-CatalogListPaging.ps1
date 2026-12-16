param(
    [switch]$SkipLab,
    [string]$Capture = '',
    [string]$CompareA = '',
    [string]$CompareB = '',
    [string]$BaseUrl = 'https://www.taikun.it:18843',
    [string]$ResolveIp = '127.0.0.1'
)
# SITE-CATALOG-LIST-PAGING-1A - l'elenco del catalogo legge dal database i dati completi solo della pagina mostrata.
# (A) sorgente e modulo compilato: SQL paginata = stesso FROM/WHERE/rank della completa, finestra ?ksPageFirst/?ksPageLast,
#     parametri solo sul comando dell'elenco, finestra presa dalla ListView nel Selecting, ripiego con la SQL completa.
# (B) LAB (solo con -Capture/-CompareA/-CompareB): fotografia delle pagine reali del catalogo prima e dopo, confronto dell'HTML
#     normalizzato (token e stato di pagina tolti), del conteggio, del codice HTTP e del redirect; tempi.
# Uso: -SkipLab (CI); -Capture <cartella> (fotografa il LAB); -CompareA <prima> -CompareB <dopo>.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding($false)
$script:fail = 0
function Check([string]$id, [bool]$ok, [string]$what) {
    if ($ok) { Write-Host "PASS $id $what" } else { Write-Host "FAIL $id $what"; $script:fail++ }
}

if ($Capture -eq '' -and $CompareA -eq '') {
    $vb = [IO.File]::ReadAllText((Join-Path $root 'articoli.aspx.vb'), $utf8)
    $modPath = Join-Path $root 'App_Code\CatalogListingPageSql.vb'
    $mod = if ([IO.File]::Exists($modPath)) { [IO.File]::ReadAllText($modPath, $utf8) } else { '' }

    Check 'A01' ($vb.Contains('Me.sdsArticoli.SelectCommand = BuildCatalogListingSql(strSelect, strWhere, sortSql)')) 'la SQL completa di oggi resta la sorgente e il ripiego'
    Check 'A02' ($vb -match 'catalogPagedListingSql\s*=\s*CatalogListingPageSql\.Build\(') 'la SQL paginata e costruita dal modulo'
    $sel = [regex]::Match($vb, '(?s)Private Sub CatalogDataSource_Selecting\(.*?\r?\n    End Sub').Value
    Check 'A03' ($sel -match 'CType\(Me\.lvProdotti, IPageableItemContainer\)\.StartRowIndex' -and $sel -match 'CType\(Me\.lvProdotti, IPageableItemContainer\)\.MaximumRows') 'finestra presa dalla ListView nel Selecting'
    Check 'A04' ($sel -match 'e\.Command\.Parameters\.Add' -and $sel -match 'ksPageFirst' -and $sel -match 'ksPageLast') 'parametri della finestra solo sul comando'
    Check 'A05' (-not ($vb -match 'SelectParameters\.Add\([^\r\n]*ksPage')) 'nessun parametro della finestra in SelectParameters (facet e candidati TC invariati)'
    $selIdx = $sel.IndexOf('catalogPagedListingSql'); $markIdx = $sel.IndexOf('CatalogSearchIdsMarker')
    Check 'A06' ($selIdx -ge 0 -and $markIdx -ge 0 -and $selIdx -lt $markIdx) 'SQL paginata messa prima della sostituzione dei segnaposto di ricerca'
    $db = [regex]::Match($vb, '(?s)Protected Sub lvProdotti_DataBound\(.*?\r?\n    End Sub').Value
    $pr = [regex]::Match($vb, '(?s)Protected Sub lvProdotti_PreRender\(.*?\r?\n    End Sub').Value
    Check 'A07' ($db -match 'IsDBNull\(row\("id"\)\)' -and $db -match 'catalogListingPagedFailed = True' -and $pr -match '(?s)If catalogListingPagedFailed AndAlso Not catalogListingPagingDisabled Then\s+catalogListingPagingDisabled = True\s+Me\.lvProdotti\.DataBind\(\)') 'riga senza dati o SQL in errore: ripiego con la SQL completa in PreRender'
    Check 'A09' ($vb -match 'If Not \(promoActive OrElse hasPriceRange\) Then\s+catalogPagedListingSql = ') 'offerte e fascia di prezzo restano sulla SQL completa (misura LAB)'
    $sd = [regex]::Match($vb, '(?s)Protected Sub sdsArticoli_Selected\(.*?\r?\n    End Sub').Value
    Check 'A10' ($sd -match 'catalogListingPagedBound' -and $sd -match 'e\.ExceptionHandled = True' -and $sd -match 'catalogListingPagedFailed = True' -and $pr -match 'If catalogListingPagedFailed') 'SQL paginata in errore: nessuna pagina di errore, SQL completa'
    Check 'A11' ($sel -match 'String\.Equals\(catalogPagedListingSource, e\.Command\.CommandText') 'SQL paginata usata solo per la SQL completa da cui e costruita'
    Check 'A08' ($vb -match 'CatalogListingPageSql\.AppendIdTieBreak\(sortSql\)') 'id come ultima chiave di ordinamento'

    if ($mod -ne '') {
        Add-Type -Language VisualBasic -TypeDefinition $mod -ReferencedAssemblies 'System.dll'
        $full = 'SELECT a, b, x AS CatalogRowRank FROM vsuperarticoli JOIN t ON t.id=vsuperarticoli.id'
        $keys = 'SELECT vsuperarticoli.id, b, x AS CatalogRowRank'
        $sql = [CatalogListingPageSql]::Build($full, $keys, ' AND z=?z', ' ORDER BY b DESC, id DESC')
        Check 'M01' ($sql -ne $null -and $sql.Contains('WHERE Nlistino=?NListino  AND z=?z') ) 'stesso WHERE nella fase stretta'
        Check 'M02' (([regex]::Matches($sql, [regex]::Escape(' AND z=?z'))).Count -eq 2) 'stesso WHERE anche nella fase larga'
        Check 'M03' ($sql.Contains('ROW_NUMBER() OVER (ORDER BY b DESC, id DESC) AS CatalogPos')) 'posizione con lo stesso ordinamento'
        Check 'M04' ($sql.Contains('CatalogPos BETWEEN ?ksPageFirst AND ?ksPageLast')) 'finestra della pagina'
        Check 'M05' (([regex]::Matches($sql, 'WHERE catalog\.CatalogRowRank=1')).Count -eq 2 -and $sql.EndsWith('ORDER BY ks_keys.CatalogPos')) 'rank prima, ordine della posizione in fondo'
        Check 'M06' ($sql.Contains(' FROM vsuperarticoli JOIN t ON t.id=vsuperarticoli.id')) 'stesso FROM nelle due fasi'
        Check 'M07' ([CatalogListingPageSql]::Build('SELECT a FROM x', $keys, '', ' ORDER BY a') -eq $null) 'SQL senza rank: nessuna paginazione (ripiego)'
        Check 'T01' ([CatalogListingPageSql]::AppendIdTieBreak(' ORDER BY Codice ASC, (Giacenza-Impegnata) DESC') -eq ' ORDER BY Codice ASC, (Giacenza-Impegnata) DESC, id DESC') 'tie-break aggiunto'
        Check 'T02' ([CatalogListingPageSql]::AppendIdTieBreak(' ORDER BY (Giacenza-Impegnata) DESC, id DESC') -eq ' ORDER BY (Giacenza-Impegnata) DESC, id DESC') 'tie-break gia presente'
        Check 'T03' ([CatalogListingPageSql]::AppendIdTieBreak(' ORDER BY x DESC, id ASC ,CatalogTagliaId, CatalogColoreId') -eq ' ORDER BY x DESC, id ASC ,CatalogTagliaId, CatalogColoreId, id DESC') 'tie-break dopo le chiavi TC'
        $w = [CatalogListingPageSql]::Window(24, 12)
        Check 'W01' ($w -ne $null -and $w[0] -eq 25 -and $w[1] -eq 36) 'finestra 24+12 -> 25..36'
        Check 'W02' ([CatalogListingPageSql]::Window(0, 0) -eq $null -and [CatalogListingPageSql]::Window(-1, 12) -eq $null) 'finestra non valida -> SQL completa'
        $big = [CatalogListingPageSql]::Window(2147483640, 96)
        Check 'W03' ($big -ne $null -and $big[1] -eq 2147483736) 'calcolo in Long, nessun overflow'
    } else {
        Check 'M00' $false 'modulo App_Code/CatalogListingPageSql.vb presente'
    }
    if ($script:fail -gt 0) { Write-Host "CATALOG_LIST_PAGING FAIL=$($script:fail)"; exit 1 }
    Write-Host 'CATALOG_LIST_PAGING ALL PASS'
    exit 0
}

# ---------------- (B) LAB ----------------
function Get-Norm([string]$html) {
    $h = [regex]::Replace($html, '(?s)<input type="hidden" name="(__VIEWSTATE|__EVENTVALIDATION|__VIEWSTATEGENERATOR|__VIEWSTATEENCRYPTED|csrfToken)"[^>]*>', '')
    $h = [regex]::Replace($h, 'token="[^"]*"', 'token=""')
    $h = [regex]::Replace($h, 'nonce="[^"]*"', 'nonce=""')
    $h = [regex]::Replace($h, '(requestId=|request-id="|hfCartMutationRequestId" value=")[0-9a-f]{32}', '$1R')
    return $h
}
function Get-Ids([string]$html) {
    $ids = New-Object System.Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($html, 'data-ks-id="(\d+)"')) { $v = $m.Groups[1].Value; if ($ids.Count -eq 0 -or $ids[$ids.Count - 1] -ne $v) { $ids.Add($v) } }
    return ($ids -join ',')
}

if ($Capture -ne '') {
    New-Item -ItemType Directory -Force $Capture | Out-Null
    $hostName = ([Uri]$BaseUrl).Host; $port = ([Uri]$BaseUrl).Port
    $resolve = "${hostName}:${port}:$ResolveIp"
    $jar = Join-Path $Capture 'jar.txt'
    $sorts = @('', 'p_offerta', 'p_basso', 'p_alto', 'p_popolarita', 'p_recenti', 'p_codice', 'p_descrizione', 'p_disponibilita')
    $bases = @('', 'st=2', 'st=1&ct=2', 'st=11&ct=15', 'inpromo=1', 'disp=1', 'q=cavo', 'q=cavo+usb', 'pmin=10&pmax=50', 'st=2&pmin=5', 'q=zzzqqq')
    function Invoke-Get([string]$url) {
        $tmp = [IO.Path]::GetTempFileName()
        $meta = & curl.exe -s -k --resolve $resolve -c $jar -b $jar -o $tmp -w '%{http_code}|%{time_total}|%{redirect_url}' $url
        $body = [IO.File]::ReadAllText($tmp, $utf8); Remove-Item $tmp
        $p = $meta.Split('|'); return @{ code = $p[0]; time = $p[1]; loc = $p[2]; body = $body }
    }
    if (Test-Path $jar) { Remove-Item $jar }
    [void](Invoke-Get "$BaseUrl/")
    $rows = New-Object System.Collections.Generic.List[string]
    $n = 0
    function Save-Case([string]$name, $r) {
        $norm = Get-Norm $r.body
        [IO.File]::WriteAllText((Join-Path $Capture "$name.html"), $norm, $utf8)
        $count = [regex]::Match($r.body, '(\d+ prodott[io] trovat[io])').Groups[1].Value
        $rows.Add(("{0}`t{1}`t{2}`t{3}`t{4}`t{5}" -f $name, $r.code, $r.loc, $count, (Get-Ids $r.body), $r.time))
    }
    foreach ($size in @(12, 48)) {
        if ($size -eq 48) {
            $g = Invoke-Get "$BaseUrl/articoli.aspx?st=2"
            $f = @{}
            foreach ($nm in @('__VIEWSTATE', '__EVENTVALIDATION', '__VIEWSTATEGENERATOR', 'csrfToken')) {
                $m = [regex]::Match($g.body, 'name="' + $nm + '"[^>]*value="([^"]*)"'); if ($m.Success) { $f[$nm] = $m.Groups[1].Value }
            }
            $action = [regex]::Match($g.body, '<form[^>]*action="([^"]*)"').Groups[1].Value.Replace('&amp;', '&')
            if ($action.StartsWith('./')) { $action = $action.Substring(2) }
            $postArgs = @('-s', '-k', '--resolve', $resolve, '-c', $jar, '-b', $jar, '-o', 'NUL', '-w', '%{http_code}|%{redirect_url}',
                '--data-urlencode', '__EVENTTARGET=ctl00$MainContent$Drop_Righe', '--data-urlencode', '__EVENTARGUMENT=',
                '--data-urlencode', 'ctl00$MainContent$Drop_Righe=48')
            foreach ($k in $f.Keys) { $postArgs += @('--data-urlencode', "$k=$($f[$k])") }
            $postArgs += "$BaseUrl/$action"
            $post = & curl.exe @postArgs
            $rows.Add("POST_righe48`t$post")
        }
        foreach ($b in $bases) {
            foreach ($s in $sorts) {
                foreach ($pg in @(1, 2, 'last', 999)) {
                    $q = @(); if ($b -ne '') { $q += $b }; if ($s -ne '') { $q += "ordinamento=$s" }
                    $pgv = $pg
                    if ($pg -eq 'last') {
                        $c = [regex]::Match((Get-Content (Join-Path $Capture ("s{0}_{1}_{2}_p1.html" -f $size, ($b -replace '[^a-z0-9]', '_'), $s)) -Raw), '(\d+) prodott').Groups[1].Value
                        if ($c -eq '' -or [int]$c -le $size) { continue }
                        $pgv = [math]::Ceiling([int]$c / $size)
                    }
                    if ($pgv -ne 1) { $q += "pg=$pgv" }
                    $url = "$BaseUrl/articoli.aspx" + $(if ($q.Count) { '?' + ($q -join '&') } else { '' })
                    $r = Invoke-Get $url
                    Save-Case ("s{0}_{1}_{2}_p{3}" -f $size, ($b -replace '[^a-z0-9]', '_'), $s, $pg) $r
                    $n++
                }
            }
        }
    }
    [IO.File]::WriteAllLines((Join-Path $Capture 'index.tsv'), $rows, $utf8)
    Write-Host "CAPTURED $n pagine in $Capture"
    exit 0
}

# Confronto
$a = @{}; foreach ($l in [IO.File]::ReadAllLines((Join-Path $CompareA 'index.tsv'), $utf8)) { $p = $l.Split("`t"); $a[$p[0]] = $p }
$diffHtml = 0; $diffMeta = 0; $same = 0; $tA = 0.0; $tB = 0.0; $nonEmpty = 0
foreach ($l in [IO.File]::ReadAllLines((Join-Path $CompareB 'index.tsv'), $utf8)) {
    $p = $l.Split("`t"); $k = $p[0]
    if (-not $a.ContainsKey($k)) { Write-Host "MANCA in A: $k"; $diffMeta++; continue }
    $q = $a[$k]
    if ($k -eq 'POST_righe48') { if ($q[1] -ne $p[1]) { Write-Host "DIFF POST $($q[1]) / $($p[1])"; $diffMeta++ }; continue }
    if ($q[1] -ne $p[1] -or $q[2] -ne $p[2] -or $q[3] -ne $p[3]) { Write-Host "DIFF META $k : $($q[1]) $($q[2]) $($q[3]) / $($p[1]) $($p[2]) $($p[3])"; $diffMeta++ }
    if ($p[4] -ne '') { $nonEmpty++ }
    $ha = [IO.File]::ReadAllText((Join-Path $CompareA "$k.html"), $utf8); $hb = [IO.File]::ReadAllText((Join-Path $CompareB "$k.html"), $utf8)
    if ($ha -ne $hb) { $diffHtml++; Write-Host "DIFF HTML $k ids A=$($q[4]) B=$($p[4])" } else { $same++ }
    $tA += [double]::Parse($q[5], [Globalization.CultureInfo]::InvariantCulture); $tB += [double]::Parse($p[5], [Globalization.CultureInfo]::InvariantCulture)
}
Write-Host ("COMPARE uguali={0} html_diversi={1} meta_diversi={2} pagine_con_schede={3} tempo_A={4:N1}s tempo_B={5:N1}s" -f $same, $diffHtml, $diffMeta, $nonEmpty, $tA, $tB)
if ($diffMeta -gt 0 -or $nonEmpty -eq 0) { exit 1 }
exit 0
