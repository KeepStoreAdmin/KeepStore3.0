# SITE-SEARCH-SUGGEST-NARROW-1A: nei suggerimenti della ricerca in alto i testi lunghi (DescrizioneLunga, DescrizioneHTML) non
# attraversano piu le tabelle temporanee: CatalogFrom proietta al loro posto due colonne calcolate per id (SuggestTextMatch,
# SuggestTextScore) generate dalle stesse funzioni del filtro e del punteggio; i testi per la descrizione breve si leggono dopo
# VerifyRows con una SQL per id, solo per le righe mostrate senza Descrizione2. Guida v2 e recenti invariati.
# Solo sorgente (la prova dei risultati e il confronto JSON sul LAB, decisione.md). Solo ASCII (Windows PowerShell 5.1).
param([switch]$SkipLab)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$s = [IO.File]::ReadAllText((Join-Path $root 'search_suggest.aspx.vb'))
$c = [IO.File]::ReadAllText((Join-Path $root 'App_Code/SearchSuggestCommercialSupport.vb'))
$h = [IO.File]::ReadAllText((Join-Path $root 'Tools/SearchSuggestCommercialContextHarness.vb'))
$fail = New-Object Collections.Generic.List[string]
function Check($id, $ok, $text) { if ($ok) { Write-Host ('PASS ' + $id + ' ' + $text) } else { Write-Host ('FAIL ' + $id + ' ' + $text); $fail.Add($id) } }
function Body($src, $name) { return [regex]::Match($src, '(?s)(Function|Sub) ' + $name + '\(.*?\r?\n    End (Function|Sub)').Value }

$cf = Body $c 'CatalogFrom'
$cf2 = [regex]::Match($c, '(?s)Public Function CatalogFrom\(ByVal prefilter As String.*?\r?\n    End Function').Value
Check 'N01' ($cf2 -match 'If Not String\.IsNullOrEmpty\(textProjection\) AndAlso \(field = "DescrizioneLunga" OrElse field = "DescrizioneHTML"\) Then Continue For' -and $cf2 -match 'If Not String\.IsNullOrEmpty\(textProjection\) Then projection\.Add\(textProjection\)') 'CatalogFrom toglie i testi lunghi solo con textProjection'
$sr = Body $s 'BuildSearchResult'
Check 'N02' ($sr -match '_commercial\.CatalogFrom\(SearchMatchPredicate\(SearchSuggestCommercialSupport\.PrefilterAlias, matchCount\), textProjection\)') 'la ricerca passa la proiezione stretta'
$g2 = Body $s 'BuildGuided2Result'; $rc = Body $s 'BuildRecentResult'
Check 'N03' ($g2 -match '_commercial\.CatalogFrom\(If\(query\.Length > 0, SearchMatchPredicate\(SearchSuggestCommercialSupport\.PrefilterAlias, tokens\.Count\), Nothing\)\)\)' -and $rc -match 'CatalogFrom\(RecentIdsPrefilter\(SearchSuggestCommercialSupport\.PrefilterAlias, recentIds\)\) &' -and $g2 -notmatch 'textProjection' -and $rc -notmatch 'textProjection') 'guida v2 e recenti senza proiezione stretta'
Check 'N04' ($sr -match 'SearchMatchPredicate\("vsuperarticoli", matchCount\) & " AS SuggestTextMatch' -and $sr -match 'BuildTextScoreExpression\(scoringTokens, "vsuperarticoli"\) & " AS SuggestTextScore' -and $sr -match 'sql\.Append\(" AND v\.SuggestTextMatch=1"\)') 'filtro e punteggio di testo dalle stesse funzioni, calcolati per id'
$bs = Body $s 'BuildScoreExpression'; $ts = Body $s 'BuildTextScoreExpression'
Check 'N05' ($bs -match 'BuildTextScoreExpression\(tokens, "v"\) & CommercialScoreBoost\(\)' -and $ts -match 'WHEN LOWER\(COALESCE\(" & a & "DescrizioneLunga' -and $s -match '"\(v\.SuggestTextScore" & CommercialScoreBoost\(\) & "\)"' -and ([regex]::Matches($s, 'THEN 2600000')).Count -eq 1) 'un solo testo dei CASE, RankScore = SuggestTextScore + premi commerciali'
Check 'N06' ($sr -match 'AppendSelect\(sql, True, rankExpr, True\)' -and $sr -match 'If aiMode Then sql\.Append\(" AND \(" & rankExpr & "\) >= "') 'proiezione esterna stretta e soglia ai sulla stessa espressione'
$ms = Body $s 'MapSuggestions'
Check 'N07' ($ms -match '(?s)_commercial\.VerifyRows\(table\)\s+(\x27[^\r\n]*\r?\n\s+)?If Not table\.Columns\.Contains\("DescrizioneLunga"\) Then LoadDescriptionTexts\(table\)' -and $sr -notmatch '\.VerifyRows\(') 'testi letti nel mapper subito dopo VerifyRows, solo senza colonne dei testi'
$ld = Body $s 'LoadDescriptionTexts'; $lc = Body $c 'LoadDescriptionTexts'
Check 'N08' ($ld -match 'String\.IsNullOrWhiteSpace\(SafeString\(row\("Descrizione2"\)\)\)' -and $lc -match 'FROM articoli WHERE id IN \(' -and $lc -match 'ToString\(CultureInfo\.InvariantCulture\)' -and $lc -match 'If id <= 0') 'testi solo per righe senza Descrizione2, id interi positivi'
Check 'N09' ($h -match 'Function LastProductSql\(' -and $h -notmatch 'commands\(commands\.Count - 1\)' -and $h -match 'Function LastProductCaptures\(' -and $h -notmatch 'commands\.Last\(\)' -and $h -notmatch 'captures\.Last\(\)' -and $h -notmatch 'captures\(captures\.Count - 1\)') 'harness: asserzioni sulla SQL principale'
if ($fail.Count -gt 0) { Write-Host ('SEARCH_SUGGEST_NARROW FAIL ' + ($fail -join ',')); exit 1 }
Write-Host 'SEARCH_SUGGEST_NARROW ALL PASS'
