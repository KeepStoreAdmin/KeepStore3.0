[CmdletBinding()]
param(
    # Prova sul sito del LAB (utente di prova PROVA, azienda 1 con DispoTipo 2): righe di prova in wishlist tolte alla fine.
    [switch]$Lab,
    [int]$AvailableArticleId = 20063,
    [int]$UnavailableArticleId = 21959,
    [int]$IncomingArticleId = 18503,
    [int]$EmptyArticleId = 22070
)

# WISHLIST-STOCK-DISPLAY-1A - la colonna della disponibilita della wishlist mostra lo stesso blocco del resto del sito
# (AvailabilityDisplayHelper: Disponibili / Impegnati / In arrivo e stato) calcolato sulla giacenza canonica del carrello
# (magazzino 1, TCId -1, una sola riga), la stessa che decide il pulsante; prima mostrava la giacenza lorda in rosso
# e "In arrivo" come numero nudo (06/12/2026).
# Parte sorgente con mutazioni (sempre); parte -Lab: HTTP reale sul LAB. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
}
function Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    if (-not $text.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    return $text.Replace($old, $new)
}
function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i + $end.Length)
}
function Flat([string]$s) { return [regex]::Replace($s, '\s+', ' ') }

$vbSrc = Read-Repo 'wishlist.aspx.vb'
$aspxSrc = Read-Repo 'wishlist.aspx'

# S01 la sottoquery canonica (magazzino 1, TCId -1) proietta anche giacenza, impegnata e in arrivo.
function Test-Query([string]$vb) {
    $f = Flat $vb
    return ($f.Contains('SUM(COALESCE(Giacenza,0)) AS KsStockGiacenza, SUM(COALESCE(Impegnata,0)) AS KsStockImpegnata, SUM(COALESCE(InOrdine,0)) AS KsStockInOrdine FROM articoli_giacenze WHERE MagazziniId = 1 AND TCId = -1') -and
        $f.Contains('COALESCE(ks_g.KsStockGiacenza, 0) AS KsCanonicalGiacenza, COALESCE(ks_g.KsStockImpegnata, 0) AS KsCanonicalImpegnata, COALESCE(ks_g.KsStockInOrdine, 0) AS KsCanonicalInOrdine'))
}
# S02 il blocco nasce dall'helper con i valori canonici; senza una sola riga canonica modo a parole con zero.
function Test-Html([string]$vb) {
    $fn = Flat (Get-Block $vb 'Protected Shared Function WishlistAvailabilityHtml(' 'End Function')
    return ($fn.Contains('stock = Convert.ToDecimal(DataBinder.Eval(dataItem, "KsCanonicalGiacenza")') -and
        $fn.Contains('committed = Convert.ToDecimal(DataBinder.Eval(dataItem, "KsCanonicalImpegnata")') -and
        $fn.Contains('incoming = Convert.ToDecimal(DataBinder.Eval(dataItem, "KsCanonicalInOrdine")') -and
        $fn.Contains('If rows <> 1 Then Return AvailabilityDisplayHelper.BuildFromValuesExplicit(0D, 0D, 0D, 0D, 0D, 1).Html') -and
        $fn.Contains('Return AvailabilityDisplayHelper.BuildFromValues(stock, 0D, committed, incoming, 0D, ctx).Html') -and
        -not $fn.Contains('"Giacenza"') -and -not $fn.Contains('"InOrdine"') -and -not $fn.Contains('"Impegnata"'))
}
# S03 colonna: un solo Literal legato nel markup (non in RowDataBound, che ritorna presto per le righe acquistabili), HTML gia codificato
# dall'helper, senza ViewState; nessun numero lordo in rosso ne ciclo legacy nel PreRender.
function Test-Column([string]$vb, [string]$aspx) {
    $col = Flat (Get-Block $aspx '<ItemStyle CssClass="wishlist-item_stock" />' '</ItemTemplate>')
    $pre = Flat (Get-Block $vb 'Protected Sub GridView1_PreRender(' 'End Sub')
    return ($col.Contains('<asp:Literal ID="litWishlistAvailability" runat="server" Mode="PassThrough" EnableViewState="false" Text=''<%# WishlistAvailabilityHtml(Container.DataItem) %>'' />') -and
        -not $col.Contains('Eval("Giacenza")') -and -not $col.Contains('ForeColor') -and -not $col.Contains('<asp:Label') -and -not $col.Contains('<asp:Image') -and
        -not $pre.Contains('Label_dispo') -and -not $pre.Contains('DispoTipo') -and $pre.Contains('Me.lblLinee.Text = Me.GridView1.PageSize') -and
        -not $vb.Contains('FindControl("Label_dispo")'))
}

# S04 nella cella della tabella etichette e stato restano interi (il blocco dell'helper ha overflow-wrap:anywhere).
function Test-Css([string]$aspx) {
    $css = Flat (Get-Block $aspx '<style id="ksWishlistStockStyles">' '</style>')
    return ($css.Contains('.tf-table-wishlist td.wishlist-item_stock .ks-availability__label, .tf-table-wishlist td.wishlist-item_stock .ks-availability__status-text { white-space: nowrap; }'))
}

Check (Test-Query $vbSrc) 'S01 giacenza, impegnata e in arrivo dalla riga canonica'
Check (Test-Css $aspxSrc) 'S04 parole intere nella cella della disponibilita'
Check (Test-Html $vbSrc) 'S02 blocco dell helper con i valori canonici, modo a parole senza riga canonica'
Check (Test-Column $vbSrc $aspxSrc) 'S03 colonna con un Literal legato, senza lordo rosso ne ViewState'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Html (Mutate $vbSrc 'DataBinder.Eval(dataItem, "KsCanonicalGiacenza")' 'DataBinder.Eval(dataItem, "Giacenza")' 'M1')) 'M1 giacenza lorda della vista'
    Detected (Test-Html (Mutate $vbSrc 'BuildFromValues(stock, 0D, committed, incoming, 0D, ctx)' 'BuildFromValues(stock, 0D, 0D, incoming, 0D, ctx)' 'M2')) 'M2 impegnata ignorata'
    Detected (Test-Html (Mutate $vbSrc 'DataBinder.Eval(dataItem, "KsCanonicalInOrdine")' 'DataBinder.Eval(dataItem, "InOrdine")' 'M3')) 'M3 in arrivo della vista'
    Detected (Test-Query (Mutate $vbSrc 'WHERE MagazziniId = 1 AND TCId = -1' 'WHERE TCId = -1' 'M4')) 'M4 tutti i magazzini'
    Detected (Test-Column $vbSrc (Mutate $aspxSrc 'Mode="PassThrough" EnableViewState="false"' 'Mode="Encode" EnableViewState="false"' 'M5')) 'M5 HTML codificato due volte'
    Detected (Test-Html (Mutate $vbSrc 'If rows <> 1 Then Return' 'If rows < 0 Then Return' 'M6')) 'M6 metriche senza riga canonica'
    Detected (Test-Column $vbSrc (Mutate $aspxSrc 'Mode="PassThrough" EnableViewState="false"' 'Mode="PassThrough"' 'M7')) 'M7 blocco nel ViewState'
    Detected (Test-Css (Mutate $aspxSrc '.ks-availability__status-text { white-space: nowrap; }' '.ks-availability__status-text { }' 'M8')) 'M8 parole spezzate a meta'
}

if ($Lab) {
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false)
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    # LAB-STOCK-FIXTURE-1A: lucchetto dei test LAB prima di ogni lettura della fixture; poi fotografia, impostazione completa e ripristino.
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest -OwnFiles @())) { exit 1 }
    . (Join-Path $repoRoot 'Tools\KeepStoreLabStockFixture.ps1')
    $uid = 5630; $loginId = 2154
    $fx = Start-LabFixture
    if ((Get-SqlCheckedScalar "SELECT CONCAT(id, '|', UtentiId) AS ksval FROM login WHERE id = $loginId;") -ne "$loginId|$uid") { throw 'LAB_TEST_USER_MISMATCH' }
    $ids = @($AvailableArticleId, $UnavailableArticleId, $IncomingArticleId, $EmptyArticleId)
    # Lettura controllata (0 se la tabella e vuota, mai '' per errore): la pulizia toglie solo le righe di prova oltre questo massimo.
    $wlBefore = [int](Get-SqlCheckedScalar "SELECT COALESCE(MAX(id_wishlist),0) AS ksval FROM wishlist;")
    # Le quattro righe di magazzino le imposta il test (disponibile, non disponibile, in arrivo, vuoto) e le rimette dalla fotografia.
    $stock = Add-StockSnapshot $fx $ids
    $fixture = @{
        $AvailableArticleId = [ordered]@{ Giacenza = 11; Impegnata = 7; InOrdine = 30 }
        $UnavailableArticleId = [ordered]@{ Giacenza = 1; Impegnata = 1; InOrdine = 0 }
        $IncomingArticleId = [ordered]@{ Giacenza = 1; Impegnata = 1; InOrdine = 32 }
        $EmptyArticleId = [ordered]@{ Giacenza = 0; Impegnata = 0; InOrdine = 0 }
    }
    function Get-StockCells([string]$html) {
        $cells = @{}
        foreach ($c in @([regex]::Split($html, 'id="[^"]*_BT_Rimuovi_wishlist_\d+"') | Select-Object -Skip 1)) {
            $m = [regex]::Match($c, 'articolo\.aspx\?id=(\d+)')
            $i = $c.IndexOf('<td class="wishlist-item_stock">')
            $j = $c.IndexOf('<td class="wishlist-item_action">')
            if ($m.Success -and $i -ge 0 -and $j -gt $i -and -not $cells.ContainsKey($m.Groups[1].Value)) {
                $cells[$m.Groups[1].Value] = @{ Stock = $c.Substring($i, $j - $i); Action = $c.Substring($j) }
            }
        }
        return $cells
    }
    function Get-Aria([string]$fragment) {
        return [Net.WebUtility]::HtmlDecode([regex]::Match($fragment, '<span class="ks-availability ks-availability--(?:numeric|synthetic)" role="status" aria-label="([^"]*)"').Groups[1].Value)
    }
    function Test-ButtonOff([string]$action) { return ([regex]::Match($action, '<input[^>]*ImageButton1[^>]*>').Value -match 'disabled') }
    $restored = $false; $wlClean = $false
    try {
        foreach ($a in $ids) { Set-StockRow $stock[$a] $fixture[$a] }
        $null = Invoke-SqlChecked (Get-WishlistInsertSql $uid $ids) -Write
        $jar = Join-Path $tmp 'wls.txt'
        $null = Invoke-Login $jar $false
        $p = Invoke-Http '/wishlist.aspx' $jar
        $cells = Get-StockCells $p.Body
        Check ($p.Status -eq 200 -and $cells.Count -ge 4) 'L01 wishlist con le quattro schede'
        $expected = @{
            ([string]$AvailableArticleId) = 'Disponibili: 4. Impegnati: 7. In arrivo: 30. Pochi pezzi'
            ([string]$UnavailableArticleId) = 'Disponibili: 0. Impegnati: 1. In arrivo: 0. Non disponibile'
            ([string]$IncomingArticleId) = 'Disponibili: 0. Impegnati: 1. In arrivo: 32. In arrivo'
            ([string]$EmptyArticleId) = 'Disponibili: 0. Impegnati: 0. In arrivo: 0. Non disponibile'
        }
        foreach ($k in $expected.Keys) {
            $cell = $cells[$k]
            Check ($null -ne $cell -and (Get-Aria $cell.Stock) -eq $expected[$k]) ('L02 ' + $k + ': blocco ' + $expected[$k])
            Check ($null -ne $cell -and $cell.Stock -notmatch '<font' -and $cell.Stock -notmatch 'Label_dispo|Label_arrivo|imgDispo|rosso2|verde2|giallo2') ('L03 ' + $k + ': nessun numero nudo in rosso ne pallino legacy')
            # Parita con il pulsante: stato senza pezzi esattamente dove il pulsante e spento.
            $noStock = ($expected[$k] -match '(Non disponibile|In arrivo)$')
            Check ($null -ne $cell -and (Test-ButtonOff $cell.Action) -eq $noStock) ('L04 ' + $k + ': stato coerente con il pulsante')
        }
        # Parita con la scheda prodotto per lo stesso utente: stesso blocco (stesso helper, stessi valori, stessa soglia).
        foreach ($k in @([string]$AvailableArticleId, [string]$IncomingArticleId)) {
            $pdp = Invoke-Http ('/articolo.aspx?id=' + $k) $jar
            Check ($pdp.Status -eq 200 -and (Get-Aria $pdp.Body) -eq $expected[$k]) ('L05 ' + $k + ': stesso blocco della scheda prodotto')
        }
        # Resa nel browser: etichette e stato su una riga (niente "Disponibil-i"), nulla fuori dalla cella, righe basse come prima
        # (stable: 103-129 px a ogni larghezza; il blocco ne aggiunge al massimo ~25).
        . (Join-Path $repoRoot 'Tools\KeepStoreBrowserDriver.ps1')
        $layoutJs = "(function(){var rows=[].slice.call(document.querySelectorAll('#MainContent_GridView1 tr')).filter(function(r){return r.querySelector('td.wishlist-item_stock')});" +
            "return JSON.stringify(rows.map(function(r){var s=r.querySelector('td.wishlist-item_stock'),sr=s.getBoundingClientRect();" +
            "var words=[].slice.call(s.querySelectorAll('.ks-availability__label,.ks-availability__status-text'));" +
            "var broken=words.filter(function(e){return e.getClientRects().length!==1||e.getBoundingClientRect().height>22}).length;" +
            "var out=[].slice.call(s.querySelectorAll('*')).filter(function(e){var b=e.getBoundingClientRect();return e.offsetParent&&(b.right>sr.right+0.5||b.left<sr.left-0.5)}).length;" +
            "return {h:Math.round(r.getBoundingClientRect().height),words:words.length,broken:broken,out:out}}))})()"
        foreach ($w in @(390, 1024, 1280)) {
            $b = if ($w -eq 390) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 }
            try {
                Open-KsUrl $b ($base + '/login.aspx') 300 | Out-Null
                if ([bool](Invoke-KsJs $b '!!document.querySelector("#MainContent_tbPassword")')) {
                    Set-KsValue $b '#MainContent_tbUsername' $testUser
                    Set-KsValue $b '#MainContent_tbPassword' (Get-Secret)
                    Invoke-KsClick $b '#MainContent_btnLogin'
                    Start-Sleep -Seconds 2
                }
                Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 2
                # Windows PowerShell 5.1: ConvertFrom-Json restituisce l'array come un solo oggetto; ForEach-Object lo srotola.
                $rows = @(([string](Invoke-KsJs $b $layoutJs)) | ConvertFrom-Json | ForEach-Object { $_ })
                Check ($rows.Count -ge 4 -and @($rows | Where-Object { $_.words -lt 2 -or $_.broken -gt 0 }).Count -eq 0) ('L07 ' + $w + ': etichette e stato su una riga (' + (@($rows | ForEach-Object { [string]$_.broken + '/' + $_.words }) -join ' ') + ')')
                Check ($rows.Count -ge 4 -and @($rows | Where-Object { $_.out -gt 0 }).Count -eq 0) ('L08 ' + $w + ': nulla fuori dalla cella')
                Check ($rows.Count -ge 4 -and ($w -lt 1200 -or @($rows | Where-Object { $_.h -gt 155 }).Count -eq 0)) ('L09 ' + $w + ': righe di tabella entro 155 px da 1200 in su, sotto sono schede (WISHLIST-MOBILE-CARDS-1A) (' + (@($rows | ForEach-Object { $_.h }) -join ' ') + ')')
            } finally { Stop-KsBrowser $b }
        }
    } finally {
        # Due pulizie indipendenti: un errore nella prima non salta la seconda.
        try { $restored = Restore-LabFixture $fx } catch { $restored = $false }
        try { $wlClean = Remove-WishlistTestRows $uid $wlBefore $ids } catch { $wlClean = $false }
        Close-LabSite
    }
    Check $restored 'L06 ripristino: le quattro righe di magazzino identiche alla fotografia (confronto esatto)'
    Check $wlClean 'L06b wishlist di PROVA: nessuna riga di prova rimasta'
    foreach ($e in $e2e) { $failures.Add($e) }
}

Write-Host ('Test-WishlistStockDisplay: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
