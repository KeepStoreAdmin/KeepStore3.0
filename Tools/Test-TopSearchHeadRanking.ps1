[CmdletBinding()]
param(
    [switch]$Lab,
    [string]$LabBase = 'https://www.taikun.it:18843/',
    [string]$LabHost = 'www.taikun.it',
    [string]$Baseline = '',
    [switch]$CaptureBaseline
)

# HOME-TOP-SEARCH-2A. La ricerca in alto (search_suggest.aspx, mode=marketplace) e la pagina dei risultati (articoli.aspx?q=, ordine
# per rilevanza) mettono prima il prodotto chiesto e non gli accessori che lo citano: chiavi separate ExactId (codice o EAN uguali),
# IdTier (codice o EAN, prefisso o parola), Coverage (parole della richiesta, mai sinonimi, all'inizio di una parola di marchio + titolo),
# HeadRank (titolo che inizia con la frase o con una forma di una parola), poi l'ordine di sempre. Ordinamenti scelti dal cliente e
# modo ai invariati. Funzione condivisa App_Code/KeepStoreSearchHeadRank.vb.
# Senza parametri: sorgente, modulo compilato e mutanti. Con -Lab: comportamento sul sito LAB (browser headless, sessione della HOME);
# Marchio prima della parola: "lenovo tablet" (sul LAB non ci sono tablet Samsung, solo accessori). -CaptureBaseline salva in -Baseline gli ordinamenti espliciti e i tempi di oggi per il confronto dopo la modifica.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fails = New-Object 'System.Collections.Generic.List[string]'
function Report([string]$Id, [bool]$Ok, [string]$Text) {
    if ($Ok) { Write-Host ('  ok   ' + $Id + ' ' + $Text) } else { Write-Host ('  FAIL ' + $Id + ' ' + $Text); $fails.Add($Id) }
}
function Get-Block([string]$Text, [string]$Header) {
    $m = [regex]::Match($Text, '(?s)' + [regex]::Escape($Header) + '.*?\r?\n    End (Function|Sub)')
    if ($m.Success) { return $m.Value } else { return '' }
}

$script:compileIndex = 0
function Get-ModuleProblems([string]$Module) {
    # Compila il modulo con un nome di classe unico e ne prova il comportamento puro.
    $p = New-Object 'System.Collections.Generic.List[string]'
    $script:compileIndex++
    $name = 'KeepStoreSearchHeadRankProbe' + $script:compileIndex + '_' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $code = $Module.Replace('Class KeepStoreSearchHeadRank', 'Class ' + $name)
    try { Add-Type -TypeDefinition $code -Language VisualBasic -ReferencedAssemblies @('System.Web', 'System.Core') -ErrorAction Stop }
    catch { $p.Add('U0 il modulo non compila: ' + $_.Exception.Message.Split("`n")[0]); return , $p }
    $t = [type]$name
    $tokens = @($t::Tokens('Cerco una stampante per ufficio'))
    if (($tokens -join ',') -ne 'stampante,ufficio') { $p.Add('U1 parole: atteso stampante,ufficio, avuto ' + ($tokens -join ',')) }
    $tokens = @($t::Tokens('NOTEBOOK  Lenovo, 16GB!'))
    if (($tokens -join ',') -ne 'notebook,lenovo,16gb') { $p.Add('U1b parole normalizzate: ' + ($tokens -join ',')) }
    if ((@($t::Forms('stampante')) -join ',') -ne 'stampante,stampanta,stampanti,stampanto') { $p.Add('U2 forme di stampante') }
    if ((@($t::Forms('cuffie')) -join ',') -ne 'cuffie,cuffia,cuffii,cuffio') { $p.Add('U2b forme di cuffie') }
    if ((@($t::Forms('tablet')) -join ',') -ne 'tablet') { $p.Add('U2c tablet non deve avere forme') }
    if ($t::EscapeLike('no_eb%\') -ne 'no\_eb\%\\') { $p.Add('U3 EscapeLike non protegge \ % _') }
    $bound = New-Object 'System.Collections.Generic.Dictionary[string,string]'
    $bind = [Func[string, string, string]] { param($n, $v) $bound[$n] = $v; return '@' + $n }
    $words = New-Object 'System.Collections.Generic.List[string]'; $words.Add('samsung'); $words.Add('tablet')
    $sql = [string]$t::Projection('v.Codice', 'v.Ean', 'v.MarcheDescrizione', 'v.Descrizione1', 'Samsung  Tablet', $words, 'Search', $bind)
    $iE = $sql.IndexOf(' AS SearchExactId'); $iT = $sql.IndexOf(' AS SearchIdTier'); $iC = $sql.IndexOf(' AS SearchCoverage'); $iH = $sql.IndexOf(' AS SearchHeadRank')
    if (-not ($iE -gt 0 -and $iT -gt $iE -and $iC -gt $iT -and $iH -gt $iC)) { $p.Add('U4 proiezione: colonne ExactId, IdTier, Coverage, HeadRank assenti o fuori ordine') }
    if (-not $sql.StartsWith(', ')) { $p.Add('U4b la proiezione deve iniziare con ", "') }
    if ($sql -match "(?i)samsung|tablet|'%") { $p.Add('U5 valore della richiesta scritto nel testo SQL (deve essere un parametro)') }
    $vals = @($bound.Values)
    if (-not ($vals -contains 'samsung tablet') -or -not ($vals -contains '% samsung%') -or -not ($vals -contains '% tablet%') -or -not ($vals -contains 'tablet %')) { $p.Add('U6 parametri attesi (frase, inizio parola per Coverage, titolo che inizia con la forma) assenti') }
    $cov = [regex]::Match($sql, '(?s) AS SearchIdTier, \((.*)\) AS SearchCoverage').Groups[1].Value
    if (([regex]::Matches($cov, 'THEN 1 ELSE 0 END')).Count -ne 2) { $p.Add('U7 Coverage deve sommare una voce per ogni parola') }
    $bound.Clear()
    $empty = [string]$t::Projection('v.Codice', 'v.Ean', 'v.MarcheDescrizione', 'v.Descrizione1', '  ', (New-Object 'System.Collections.Generic.List[string]'), '', $bind)
    if ($empty -notmatch '0 AS ExactId, 0 AS IdTier, 0 AS Coverage, 0 AS HeadRank' -or $bound.Count -ne 0) { $p.Add('U8 frase vuota: attese chiavi a zero senza parametri') }
    $bound.Clear()
    $esc = [string]$t::Projection('v.Codice', 'v.Ean', 'v.MarcheDescrizione', 'v.Descrizione1', 'no_ebook', (New-Object 'System.Collections.Generic.List[string]'), '', $bind)
    if (-not (@($bound.Values) -contains 'no\_ebook%')) { $p.Add('U9 prefisso del codice non protetto (no_ebook)') }
    return , $p
}

function Find-SourceProblems([string]$Vb, [string]$Cat, [string]$Module) {
    $p = New-Object 'System.Collections.Generic.List[string]'
    if ($Module -eq '') { $p.Add('S1 manca App_Code/KeepStoreSearchHeadRank.vb'); return , $p }
    foreach ($f in @('Public Shared Function Projection(', 'Public Shared Function Tokens(', 'Public Shared Function Forms(', 'Public Shared Function EscapeLike(')) {
        if (-not $Module.Contains($f)) { $p.Add('S1 modulo senza ' + $f) }
    }
    if ($Module -match 'SqlEscapeLike|MySqlHelper|Synonym') { $p.Add('S1b il modulo non deve usare SqlEscapeLike, MySqlHelper o sinonimi') }
    $sr = Get-Block $Vb 'Private Function BuildSearchResult('
    if ($sr -notmatch 'Dim searchKeys As Boolean = Not guided AndAlso Not aiMode AndAlso String\.IsNullOrWhiteSpace\(filters\.Sort\)') { $p.Add('S2 chiavi della testata non legate a: non guida, non ai, nessun ordinamento scelto') }
    if ($sr -notmatch 'If searchKeys Then sql\.Append\(KeepStoreSearchHeadRank\.Projection\("v\.Codice", "v\.Ean", "v\.MarcheDescrizione", "v\.Descrizione1", normalizedQuery, intent\.Tokens, ""') { $p.Add('S2b proiezione della testata assente o non alimentata da intent.SearchText/intent.Tokens') }
    if ($sr -notmatch 'BuildOrderBy\(filters, guided, guided, searchKeys\)') { $p.Add('S2c BuildOrderBy della testata senza searchKeys') }
    $order = Get-Block $Vb 'Private Function BuildOrderBy('
    if ($order -notmatch 'If searchKeys Then Return " ORDER BY ExactId DESC, IdTier DESC, Coverage DESC, HeadRank DESC, " & order\.Substring') { $p.Add('S3 ordine della testata: ExactId, IdTier, Coverage, HeadRank') }
    if ($order -notmatch '" ORDER BY ExactId DESC, IdTier DESC, HeadRank DESC, "') { $p.Add('S3b ordine della guida: ExactId prima di IdTier e HeadRank') }
    $head = Get-Block $Vb 'Private Function GuidedHeadProjection('
    if ($head -notmatch 'AS ExactId' -or $head -notmatch 'KeepStoreSearchHeadRank\.Forms\(') { $p.Add('S4 guida: ExactId non proiettato o forme non condivise') }
    $g2 = Get-Block $Vb 'Private Function BuildGuided2Result('
    if ($g2 -notmatch '0 AS ExactId, 0 AS IdTier, 0 AS HeadRank') { $p.Add('S4b guided2 senza q: ExactId non proiettato (503)') }
    # SITE-SEARCH-LEARNING-1A: la proiezione si tiene in searchHeadSql (serve anche al calcolo dei risultati pronti) e poi si aggiunge a searchScoreSql.
    if ($Cat -notmatch 'searchScoreSql &= searchHeadSql') { $p.Add('S5 catalogo: proiezione non aggiunta al punteggio') }
    if ($Cat -notmatch 'Dim searchHeadSql As String = KeepStoreSearchHeadRank\.Projection\("vsuperarticoli\.Codice", "vsuperarticoli\.Ean", "vsuperarticoli\.MarcheDescrizione", "vsuperarticoli\.Descrizione1", exactTerm, KeepStoreSearchHeadRank\.Tokens\(userCerca\), "Search"') { $p.Add('S5 catalogo: proiezione assente o non dalla richiesta') }
    if ($Cat -notmatch 'sortSql &= " ORDER BY SearchExactId DESC, SearchIdTier DESC, SearchCoverage DESC, SearchHeadRank DESC, SearchScore DESC, \(ROUND\(Giacenza-Impegnata,5\)>=1\) DESC, InOfferta DESC, COALESCE\(Vetrina,0\) DESC, visite DESC, id DESC"') { $p.Add('S5b catalogo: ordine per rilevanza senza le chiavi') }
    if (([regex]::Matches($Cat, 'ORDER BY SearchExactId')).Count -ne 1) { $p.Add('S5c catalogo: chiavi in piu di un ordinamento') }
    if ($Cat -notmatch 'sortSql &= " ORDER BY CASE WHEN CatalogDisplayPrice>0 THEN 0 ELSE 1 END ASC, CatalogDisplayPrice ASC, \(Giacenza-Impegnata\) DESC, id ASC"') { $p.Add('S5d catalogo: prima i meno costosi cambiato') }
    if ([regex]::IsMatch($Cat, 'ROW_NUMBER\(\) OVER \(PARTITION BY vsuperarticoli\.id ORDER BY[^)]*Search')) { $p.Add('S5e catalogo: chiavi dentro ROW_NUMBER') }
    foreach ($x in (Get-ModuleProblems $Module)) { $p.Add($x) }
    return , $p
}

if (-not $Lab) {
    $vb = [IO.File]::ReadAllText((Join-Path $root 'search_suggest.aspx.vb'))
    $cat = [IO.File]::ReadAllText((Join-Path $root 'articoli.aspx.vb'))
    $modPath = Join-Path $root 'App_Code\KeepStoreSearchHeadRank.vb'
    $mod = if (Test-Path -LiteralPath $modPath) { [IO.File]::ReadAllText($modPath) } else { '' }
    $found = Find-SourceProblems $vb $cat $mod
    foreach ($x in $found) { Report 'SRC' $false $x }
    if ($found.Count -eq 0) {
        Report 'SRC' $true 'sorgente e modulo: condizione delle chiavi, ordine, guida, catalogo, parametri, escape'
        $mutants = @(
            @{ Id = 'MT1_SOLO_MODO_VUOTO'; V = $vb.Replace('Not guided AndAlso Not aiMode AndAlso String.IsNullOrWhiteSpace(filters.Sort)', 'String.IsNullOrEmpty(filters.Mode)') },
            @{ Id = 'MT2_EXACT_TOLTO'; V = $vb.Replace('" ORDER BY ExactId DESC, IdTier DESC, Coverage DESC, HeadRank DESC, "', '" ORDER BY IdTier DESC, Coverage DESC, HeadRank DESC, "') },
            @{ Id = 'MT3_EXACT_DOPO_HEAD'; V = $vb.Replace('" ORDER BY ExactId DESC, IdTier DESC, Coverage DESC, HeadRank DESC, "', '" ORDER BY IdTier DESC, Coverage DESC, HeadRank DESC, ExactId DESC, "') },
            @{ Id = 'MT4_ANCHE_CON_ORDINAMENTO'; V = $vb.Replace('Not guided AndAlso Not aiMode AndAlso String.IsNullOrWhiteSpace(filters.Sort)', 'Not guided AndAlso Not aiMode') },
            @{ Id = 'MT5_FORME_DA_QUERY'; V = $vb.Replace('normalizedQuery, intent.Tokens, ""', 'normalizedQuery, ExtractTokens(query), ""') },
            @{ Id = 'MT6_GUIDED2_SENZA_EXACT'; V = $vb.Replace('0 AS ExactId, 0 AS IdTier, 0 AS HeadRank', '0 AS IdTier, 0 AS HeadRank') },
            @{ Id = 'MT7_ANCHE_AI'; V = $vb.Replace('Not guided AndAlso Not aiMode AndAlso', 'Not guided AndAlso') },
            @{ Id = 'MT8_GUIDA_SENZA_EXACT'; V = $vb.Replace('" ORDER BY ExactId DESC, IdTier DESC, HeadRank DESC, "', '" ORDER BY IdTier DESC, HeadRank DESC, "') },
            @{ Id = 'MT9_CATALOGO_ANCHE_PREZZO'; C = $cat.Replace('sortSql &= " ORDER BY CASE WHEN CatalogDisplayPrice>0 THEN 0 ELSE 1 END ASC, CatalogDisplayPrice ASC,', 'sortSql &= " ORDER BY SearchExactId DESC, CASE WHEN CatalogDisplayPrice>0 THEN 0 ELSE 1 END ASC, CatalogDisplayPrice ASC,') },
            @{ Id = 'MT10_CATALOGO_SENZA_CHIAVI'; C = $cat.Replace('" ORDER BY SearchExactId DESC, SearchIdTier DESC, SearchCoverage DESC, SearchHeadRank DESC, SearchScore DESC,', '" ORDER BY SearchScore DESC,') },
            @{ Id = 'MT11_ESCAPE_SQL'; M = [regex]::Replace($mod, 'Return Convert\.ToString\(value\)\.Replace\("\\", "\\\\"\)\.Replace\("%", "\\%"\)\.Replace\("_", "\\_"\)', 'Return Convert.ToString(value).Replace("''", "''''")') },
            @{ Id = 'MT12_SINONIMI_COVERAGE'; M = $mod.Replace('If Not result.Contains(stem & ending) Then result.Add(stem & ending)', 'If Not result.Contains(stem & ending) Then result.Add(stem & ending)' + "`r`n" + '                    If Not result.Contains("toner") Then result.Add("toner")') },
            @{ Id = 'MT13_COVERAGE_PRIMA_PAROLA'; M = $mod.Replace('For wordIndex As Integer = 0 To wordList.Count - 1', 'For wordIndex As Integer = 0 To Math.Min(0, wordList.Count - 1)') }
        )
        foreach ($m in $mutants) {
            $mv = if ($m.ContainsKey('V')) { $m.V } else { $vb }
            $mc = if ($m.ContainsKey('C')) { $m.C } else { $cat }
            $mm = if ($m.ContainsKey('M')) { $m.M } else { $mod }
            if ($mv -eq $vb -and $mc -eq $cat -and $mm -eq $mod) { Report $m.Id $false 'mutante non applicato'; continue }
            Report $m.Id ((Find-SourceProblems $mv $mc $mm).Count -gt 0) 'scoperto dal controllo'
        }
    }
    if ($fails.Count -gt 0) { Write-Host ('TOP_SEARCH_HEAD FAIL (' + $fails.Count + ')'); exit 1 }
    Write-Host 'TOP_SEARCH_HEAD PASS'
    exit 0
}

. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$b = Start-KsBrowser -LoopbackHosts $LabHost -Width 1280 -Height 900
try {
    Open-KsUrl $b $LabBase
    function Get-Suggest([string]$Query) {
        $url = $LabBase + 'search_suggest.aspx?' + $Query
        $js = '(async function(){var t0=performance.now();var r=await fetch(' + (ConvertTo-Json $url -Compress) + ',{credentials:"same-origin",cache:"no-store"});var j={};try{j=await r.json();}catch(e){}var s=j.strong||{};return JSON.stringify({s:r.status,ms:Math.round(performance.now()-t0),redirect:!!s.canRedirect,i:(j.suggestions||[]).map(function(x){return {id:String(x.id)+"/"+String(x.tcId||""),t:String(x.title||""),code:String(x.code||""),c:String(x.category||"")};})});})()'
        return (Invoke-KsJs $b $js | ConvertFrom-Json)
    }
    function Get-Catalog([string]$Query) {
        Open-KsUrl $b ($LabBase + 'articoli.aspx?' + $Query) | Out-Null
        Start-Sleep -Milliseconds 800
        $script:catalogSort = [string](Invoke-KsJs $b '(document.getElementById("MainContent_Drop_Ordinamento")||{}).value||""')
        $js = 'JSON.stringify(Array.from(document.querySelectorAll("#ksCatalogPage article.card-product")).map(function(a){var l=a.querySelector("a.name-product")||a.querySelector("a.product-img");var t=l?String(l.textContent||"").trim():"";if(!t&&l){t=String(l.getAttribute("aria-label")||"").trim();}return {id:l?String(l.getAttribute("href")||""):"",t:t};}))'
        $r = @((Invoke-KsJs $b $js | ConvertFrom-Json) | ForEach-Object { $_ })
        Open-KsUrl $b $LabBase | Out-Null
        return $r
    }
    function M([string]$Text, [string]$Extra = '') { return 'mode=marketplace&q=' + [Uri]::EscapeDataString($Text) + '&limit=10' + $Extra }
    function Heads([object[]]$Items, [string[]]$Forms) {
        $n = 0
        foreach ($it in $Items) { $t = $it.t.Trim().ToLowerInvariant(); if ($Forms | Where-Object { $t -eq $_ -or $t.StartsWith($_ + ' ') }) { $n++ } }
        return $n
    }
    function Short([object[]]$Items) { return (($Items | ForEach-Object { $_.t.Substring(0, [Math]::Min(26, $_.t.Length)) }) -join ' | ') }
    function Ids([object[]]$Items) { return (@($Items | ForEach-Object { $_.id }) -join ',') }

    $explicit = @(
        @{ K = 'hdr:notebook:p_basso'; Q = (M 'notebook' '&ordinamento=p_basso') }, @{ K = 'hdr:stampante:p_popolarita'; Q = (M 'stampante' '&ordinamento=p_popolarita') },
        @{ K = 'cat:notebook:p_basso'; C = 'q=notebook&ordinamento=P_basso'; S = 'P_basso' }, @{ K = 'cat:stampante:p_popolarita'; C = 'q=stampante&ordinamento=P_popolarita'; S = 'P_popolarita' }
    )
    if ($CaptureBaseline) {
        $snap = @{}
        foreach ($e in $explicit) { if ($e.ContainsKey('Q')) { $snap[$e.K] = Ids @((Get-Suggest $e.Q).i) } else { $snap[$e.K] = Ids (Get-Catalog $e.C) } }
        $first = @((Get-Suggest (M 'notebook')).i)[0]
        $snap['code'] = $first.code
        $times = @(); foreach ($k in 1..3) { $times += (Get-Suggest ('mode=marketplace&q=' + [Uri]::EscapeDataString($first.code) + '&limit=3')).ms }
        $snap['codeMs'] = ($times | Measure-Object -Minimum).Minimum
        [IO.File]::WriteAllText($Baseline, ($snap | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
        Write-Host ('baseline salvata in ' + $Baseline + ' (codice ' + $first.code + ', ' + $snap['codeMs'] + ' ms)')
        return
    }

    $targets = @(
        @{ Q = 'notebook'; F = @('notebook'); Min = 3 }, @{ Q = 'stampante'; F = @('stampante', 'stampanti'); Min = 3 },
        @{ Q = 'tablet'; F = @('tablet'); Min = 2 }
    )
    foreach ($t in $targets) {
        $r = Get-Suggest (M $t.Q); $top = @($r.i | Select-Object -First 3)
        Report ('L1_testata_' + $t.Q) ($r.s -eq 200 -and (Heads $top $t.F) -ge $t.Min) ('primi 3 (' + $r.ms + ' ms): ' + (Short $top))
    }
    $r = Get-Suggest (M 'cuffie'); $top = @($r.i | Select-Object -First 1)
    Report 'L2_testata_cuffie' ($r.s -eq 200 -and (Heads $top @('cuffie', 'cuffia')) -eq 1) ('primo: ' + (Short $top))
    $r = Get-Suggest (M 'mouse'); $top = @($r.i | Select-Object -First 3)
    $realMice = @($top | Where-Object { $x = $_.t.Trim().ToLowerInvariant(); $x.StartsWith('mouse ') -and -not $x.StartsWith('mouse pad') -and -not $x.StartsWith('mousepad') }).Count
    Report 'L3_testata_mouse' ($r.s -eq 200 -and $realMice -ge 2) ('mouse veri nei primi 3: ' + $realMice + ' - ' + (Short $top))
    $r = Get-Suggest (M 'lenovo tablet'); $top = @($r.i | Select-Object -First 3)
    Report 'L4_testata_lenovo_tablet' ($r.s -eq 200 -and (Heads $top @('tablet')) -ge 1) ('primi 3: ' + (Short $top))
    foreach ($c in @('notebook 16gb', 'monitor 24', 'toner hp')) {
        $r = Get-Suggest (M $c); $top = @($r.i | Select-Object -First 3)
        $words = $c.Split(' ')
        $all = @($top | Where-Object { $x = $_.t.ToLowerInvariant(); -not ($words | Where-Object { -not $x.Contains($_) }) }).Count
        Report ('L5_testata_' + $c.Replace(' ', '_')) ($r.s -eq 200 -and $all -ge 2) ('con tutte le parole nei primi 3: ' + $all + ' - ' + (Short $top))
    }
    foreach ($t in $targets) {
        $items = @(Get-Catalog ('q=' + $t.Q)); $top = @($items | Select-Object -First 3)
        Report ('L6_catalogo_' + $t.Q) ((Heads $top $t.F) -ge $t.Min) ('primi 3: ' + (Short $top))
    }
    if ($Baseline -ne '') {
        $base = [IO.File]::ReadAllText($Baseline) | ConvertFrom-Json
        foreach ($e in $explicit) {
            $script:catalogSort = ''
            $now = if ($e.ContainsKey('Q')) { Ids @((Get-Suggest $e.Q).i) } else { Ids (Get-Catalog $e.C) }
            $sortOk = (-not $e.ContainsKey('S')) -or ($script:catalogSort -eq $e.S)
            Report ('L7_' + $e.K.Replace(':', '_')) ($sortOk -and $now -ne '' -and $now -eq $base.($e.K)) ('ordinamento scelto dal cliente applicato e sequenza identica a prima')
        }
        $times = @(); $last = $null
        foreach ($k in 1..3) { $last = Get-Suggest ('mode=marketplace&q=' + [Uri]::EscapeDataString($base.code) + '&limit=3'); $times += $last.ms }
        $ms = ($times | Measure-Object -Minimum).Minimum
        $firstCode = if (@($last.i).Count -gt 0) { @($last.i)[0].code } else { '' }
        Report 'L8_codice_esatto' ($last.s -eq 200 -and $firstCode.ToLowerInvariant() -eq ([string]$base.code).ToLowerInvariant() -and $last.redirect) ('codice ' + $base.code + ' primo, redirect=' + $last.redirect + ', ' + $ms + ' ms (prima ' + $base.codeMs + ' ms)')
    }
    $r = Get-Suggest ('mode=ai&q=notebook&limit=10')
    Report 'L9_modo_ai' ($r.s -eq 200) ('modo ai: HTTP ' + $r.s)
    $r = Get-Suggest ('mode=guided2&q=&st=2&limit=6')
    Report 'L10_guided2_senza_q' ($r.s -eq 200) ('guided2 senza q: HTTP ' + $r.s)
} finally { Stop-KsBrowser $b }
if ($fails.Count -gt 0) { Write-Host ('TOP_SEARCH_HEAD_LAB FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'TOP_SEARCH_HEAD_LAB PASS'
