[CmdletBinding()]
param([switch]$SkipLab)
# SITE-HOME-DEALS-PREFILTER-1A - le offerte del giorno della HOME partono dagli id con un'offerta valida (semi-join su voffertearticoli)
# invece di attraversare tutti gli articoli in vetrina. Il prefiltro ripete la condizione che vsuperarticoli usa per InOfferta, quindi
# toglie solo righe gia scartate. (A) sorgente: OfferWhereClause contiene il prefiltro esatto e conserva i filtri di prima.
# (B) LAB: per i listini 1-11, prezzo netto e lordo, la SQL delle offerte con e senza prefiltro da le stesse righe nello stesso ordine;
# dati di prova (rimossi alla fine): offerta di un altro listino, offerta scaduta piu offerta valida sullo stesso articolo, offerta
# futura, offerta con date e listini NULL. Solo database LAB (Tools/Invoke-KeepStoreLabSql.ps1, identita verificata). Solo ASCII (PS 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$fail = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fail.Add($name) } }

$prefilter = 'v.id IN (SELECT o.id FROM voffertearticoli o WHERE o.OfferteDaListino<=@listino AND o.OfferteAListino>=@listino AND TO_DAYS(o.OfferteDataInizio)<=TO_DAYS(CURDATE()) AND TO_DAYS(o.OfferteDataFine)>=TO_DAYS(CURDATE()))'

Write-Host '(A) sorgente'
$vb = [IO.File]::ReadAllText((Join-Path $root 'Default.aspx.vb')) -replace "`r`n", "`n"
$s = $vb.IndexOf('Private Function OfferWhereClause() As String')
$e = $vb.IndexOf('End Function', [Math]::Max($s, 0))
$body = if ($s -ge 0 -and $e -gt $s) { $vb.Substring($s, $e - $s) } else { '' }
$text = (([regex]::Matches($body, '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value }) -join '')
Note ($text.Contains($prefilter)) 'A01 OfferWhereClause contiene il prefiltro sugli id con offerta valida (stessa condizione di InOfferta della vista)'
Note ($text.Contains('COALESCE(v.InOfferta,0)=1 AND ') -and $text.Contains('(v.OfferteDaListino IS NULL OR @listino >= v.OfferteDaListino) AND ') -and
      $text.Contains('(v.OfferteAListino IS NULL OR @listino <= v.OfferteAListino) AND ') -and $body.Contains('NetStockSql() & ">=1')) 'A02 i filtri di prima restano (InOfferta, listino, quantita netta)'
Note (([regex]::Matches($vb, 'voffertearticoli')).Count -eq 1) 'A03 voffertearticoli compare solo nel prefiltro'
$call = [regex]::Replace($vb.Substring([Math]::Max(0, $vb.IndexOf('Dim authorized As DataTable = QueryProducts(OfferWhereClause(),')), 600), '\s+', ' ')
Note ($call.StartsWith('Dim authorized As DataTable = QueryProducts(OfferWhereClause(), "COALESCE(v.Visite,0) DESC, v.id DESC, COALESCE(v.TCid,-1) ASC", 0, True) Return SortAuthorizedDealRows(authorized, limit)')) 'A04 le offerte si leggono tutte (nessun LIMIT), con l''autorizzazione delle promozioni, e solo dopo si ordinano e si tagliano'
Note ($vb.Contains("If requireAuthorizedPromotion Then`n                            PopulatePromotionDisplaySnapshot(dt)`n                            dt = FilterAuthorizedPromotionRows(dt)")) 'A05 l''autorizzazione delle promozioni resta subito dopo la lettura'

# Il prefiltro puo cambiare l'ordine fisico dei pari (stesso id/TCid, una riga per offerta), che differiscono solo nelle colonne Offerte* e
# PrezzoPromo*: la HOME non le legge (prezzi e scadenza vengono dallo snapshot autorizzato). Se una lettura comparisse, i pari diventerebbero visibili.
Note (-not [regex]::IsMatch($vb, '\("(Offerte[A-Za-z]*|PrezzoPromo[A-Za-z]*|InOfferta)"\)')) 'A06 la HOME non legge dalle righe le colonne che distinguono i pari (Offerte*, PrezzoPromo*, InOfferta)'

if ($SkipLab) { if ($fail.Count -gt 0) { Write-Host ('HOME_DEALS_PREFILTER FAIL ' + $fail.Count); exit 1 }; Write-Host 'HOME_DEALS_PREFILTER PASS (senza LAB)'; exit 0 }

Write-Host '(B) LAB: stesse righe con e senza prefiltro'
. (Join-Path $root 'Tools\KeepStoreLabSiteHttp.ps1')
. (Join-Path $root 'Tools\KeepStoreLabSiteGuard.ps1')
if (-not (Lock-LabSiteTests)) { Write-Host 'LAB_BUSY: un altro test usa il LAB'; exit 1 }
. (Join-Path $root 'Tools\KeepStoreLabStockFixture.ps1')

$marker = -991701
$net = '(COALESCE(stk.Giacenza,0)-COALESCE(stk.Impegnata,0))'
$cols = "v.id, COALESCE(v.TCid,-1) AS tc, COALESCE(v.Prezzo,0) AS p, COALESCE(v.PrezzoPromo,0) AS pp, COALESCE(v.PrezzoPromoIvato,0) AS ppi, COALESCE(v.OfferteDettagliId,0) AS od, COALESCE(v.OfferteDataFine,'N') AS df, $net AS nt, COALESCE(v.Visite,0) AS vi"
function Get-DealSql([string]$listino, [string]$price, [bool]$withPrefilter) {
    $where = "COALESCE(v.InOfferta,0)=1 AND (v.OfferteDaListino IS NULL OR $listino >= v.OfferteDaListino) AND (v.OfferteAListino IS NULL OR $listino <= v.OfferteAListino) AND $net>=1"
    if ($withPrefilter) { $where += ' AND ' + $prefilter.Replace('@listino', $listino) }
    $q = "SELECT $cols FROM vsuperarticoli v INNER JOIN articoli aBase ON aBase.id = v.id " +
         "LEFT JOIN articoli_giacenze stk ON stk.MagazziniId=1 AND stk.ArticoliId=v.id AND stk.TCid=COALESCE(v.TCid,-1) " +
         "WHERE v.NListino=$listino AND COALESCE(v.id,0)>0 AND COALESCE(aBase.Abilitato,1)=1 AND COALESCE(v.Vetrina,0)=1 AND (COALESCE(v.TCid,-1)=-1 OR v.TCid>0) " +
         "AND $price>0 AND $where"
    $k = "CONCAT_WS(':', id, tc, p, pp, ppi, od, df, nt)"
    # Ordine della HOME (Visite DESC, id DESC, TCid ASC); i pari (stesso id e TCid, una riga per offerta) si ordinano per contenuto:
    # una sottoquery senza LIMIT non conserva l'ORDER BY, quindi l'hash confronta insieme e ordinamento, non l'ordine fisico dei pari.
    return "SELECT COUNT(*) AS n, MD5(COALESCE(GROUP_CONCAT($k ORDER BY vi DESC, id DESC, tc ASC, $k SEPARATOR ','),'')) AS ho FROM ($q) y"
}

$cleanup = "DELETE FROM voffertearticoli WHERE OfferteDettagliId=$marker;"
$removed = $false
# Il marcatore deve essere libero: se esistono gia righe con quel OfferteDettagliId il test si ferma senza cancellarle.
if ((Get-SqlCheckedScalar "SELECT COUNT(*) AS ksval FROM voffertearticoli WHERE OfferteDettagliId=$marker;") -ne '0') { Write-Host 'LAB: marcatore di prova gia usato, nessuna modifica'; exit 1 }
try {
    # Quattro articoli in vetrina del listino 1, acquistabili (netto >= 2), senza alcuna riga in voffertearticoli.
    $ids = @((Get-SqlCheckedScalar ("SELECT GROUP_CONCAT(id ORDER BY id) AS ksval FROM (SELECT DISTINCT v.id FROM vsuperarticoli v INNER JOIN articoli_giacenze g ON g.ArticoliId=v.id AND g.MagazziniId=1 AND g.TCid=-1 " +
        "WHERE v.NListino=1 AND COALESCE(v.Vetrina,0)=1 AND COALESCE(v.TCid,-1)=-1 AND COALESCE(v.Prezzo,0)>0 AND COALESCE(v.PrezzoIvato,0)>0 AND COALESCE(g.Giacenza,0)-COALESCE(g.Impegnata,0)>=2 " +
        "AND NOT EXISTS (SELECT 1 FROM voffertearticoli o WHERE o.id=v.id) ORDER BY v.id LIMIT 4) a;")).Split(',') | ForEach-Object { [int]$_ })
    if ($ids.Count -ne 4) { throw 'LAB: servono 4 articoli di prova' }
    $ins = 'INSERT INTO voffertearticoli (id, OfferteID, OfferteDettagliId, OfferteDescrizione, OfferteDataInizio, OfferteDataFine, OfferteDaListino, OfferteAListino, OfferteQntMinima, OfferteMultipli, OffertePrezzo, OfferteSconto) VALUES ' +
        "($($ids[0]), $marker, $marker, 'ks test', CURDATE() - INTERVAL 1 DAY, CURDATE() + INTERVAL 5 DAY, 2, 3, 0, 0, 0, 30)," +     # altro listino
        "($($ids[1]), $marker, $marker, 'ks test', CURDATE() - INTERVAL 9 DAY, CURDATE() - INTERVAL 1 DAY, 1, 11, 0, 0, 0, 40)," +    # scaduta
        "($($ids[1]), $marker, $marker, 'ks test', CURDATE(), CURDATE(), 1, 1, 0, 0, 0, 20)," +                                       # valida solo oggi
        "($($ids[1]), $marker, $marker, 'ks test', CURDATE(), CURDATE() + INTERVAL 3 DAY, 1, 2, 0, 0, 0, 25)," +   # seconda valida, anch'essa da oggi
        "($($ids[2]), $marker, $marker, 'ks test', CURDATE() + INTERVAL 1 DAY, CURDATE() + INTERVAL 9 DAY, 1, 11, 0, 0, 0, 30)," +    # futura
        "($($ids[3]), $marker, $marker, 'ks test', NULL, NULL, NULL, NULL, 0, 0, 0, 30);"                                             # NULL
    Invoke-SqlChecked $ins -Write | Out-Null

    $sql = "SET SESSION group_concat_max_len = 50000000;`n"
    $keys = New-Object Collections.Generic.List[string]
    foreach ($listino in 1..11) {
        foreach ($price in @('COALESCE(v.Prezzo,0)', 'COALESCE(v.PrezzoIvato,0)')) {
            $key = 'L' + $listino + '-' + $(if ($price.Contains('Ivato')) { 'lordo' } else { 'netto' })
            $keys.Add($key)
            $sql += "SELECT '$key|old' AS k, z.* FROM (" + (Get-DealSql ([string]$listino) $price $false) + ") z;`n"
            $sql += "SELECT '$key|new' AS k, z.* FROM (" + (Get-DealSql ([string]$listino) $price $true) + ") z;`n"
        }
    }
    $res = @{}
    foreach ($line in @(Invoke-SqlChecked $sql)) { $c = ([string]$line).Split("`t"); if ($c.Count -eq 3 -and $c[0].Contains('|')) { $res[$c[0]] = $c } }
    $rows = 0
    foreach ($key in $keys) {
        $o = $res[$key + '|old']; $n = $res[$key + '|new']
        if ($null -eq $o -or $null -eq $n) { Note $false ('B ' + $key + ' risposta mancante'); continue }
        $rows += [int]$o[1]
        Note ($o[1] -eq $n[1] -and $o[2] -eq $n[2]) ('B ' + $key + ' righe=' + $o[1] + ' identiche (insieme e ordinamento della HOME)')
    }
    Note ($rows -gt 500) ('B00 confronto non vuoto (' + $rows + ' righe)')
    # I dati di prova sono davvero nei confronti: altro listino solo in L2/L3, due offerte valide sullo stesso articolo in L1, futura e NULL mai.
    $p = Get-SqlCheckedScalar ("SELECT CONCAT_WS('|', SUM(v.NListino=1 AND v.id=$($ids[0])), SUM(v.NListino=2 AND v.id=$($ids[0])), SUM(v.NListino=1 AND v.id=$($ids[1])), SUM(v.id=$($ids[2])), SUM(v.id=$($ids[3]))) AS ksval " +
        "FROM vsuperarticoli v WHERE v.id IN ($($ids -join ',')) AND COALESCE(v.InOfferta,0)=1 AND " + $prefilter.Replace('@listino', 'v.NListino') + ';')
    Note ($p -eq '0|1|2|0|0') ('B01 dati di prova visti come previsto (due offerte valide sullo stesso articolo) (' + $p + ')')
} finally {
    Invoke-SqlChecked $cleanup -Write | Out-Null
    $removed = ((Get-SqlCheckedScalar "SELECT COUNT(*) AS ksval FROM voffertearticoli WHERE OfferteDettagliId=$marker;") -eq '0')
}
Note $removed 'B02 dati di prova rimossi'
if ($fail.Count -gt 0) { Write-Host ('HOME_DEALS_PREFILTER FAIL ' + $fail.Count); exit 1 }
Write-Host 'HOME_DEALS_PREFILTER PASS'
exit 0
