[CmdletBinding()]
param(
    # Prova sul sito del LAB (utente di prova PROVA) con una scrittura di prova su una riga di articoli_giacenze, ripristinata alla fine.
    [switch]$Lab,
    [int]$UnavailableArticleId = 21959,
    [int]$ArticleId = 18503,
    [int]$ControlArticleId = 20063
)

# WISHLIST-UNAVAILABLE-BUY-1A - nella wishlist il pulsante del carrello, la spunta e la quantita sono spenti con un testo visibile
# "Non disponibile" quando la giacenza canonica del carrello (magazzino 1, TCId -1, una sola riga) ha meno di 1 pezzo netto;
# ogni clic che non aggiunge mostra un messaggio veritiero (quantita non valida, disponibilita insufficiente, rifiuto,
# esito non confermato con l'intento marcato indeterminato); la quantita e un intero da 1 a 9999 (prima "1,5" entrava
# nel carrello e "1.5" valeva 15) (06/12/2026).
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

# S01 identita canonica: una sottoquery su articoli_giacenze magazzino 1 / TCId -1 della wishlist dell'utente, mai la riga del rank.
function Test-Query([string]$vb) {
    $f = Flat $vb
    return ($f.Contains('LEFT OUTER JOIN (SELECT ArticoliId, COUNT(*) AS KsStockRows, GREATEST(0, SUM(COALESCE(Giacenza,0)) - SUM(COALESCE(Impegnata,0))) AS KsStockNet, ') -and
        $f.Contains(' FROM articoli_giacenze WHERE MagazziniId = 1 AND TCId = -1 AND ArticoliId IN (SELECT id_articolo FROM wishlist WHERE id_utente=@id) GROUP BY ArticoliId) ks_g ON ks_g.ArticoliId = wishlist.id_articolo') -and
        $f.Contains('COALESCE(ks_g.KsStockRows, 0) AS KsCanonicalStockRows, COALESCE(ks_g.KsStockNet, 0) AS KsCanonicalStockNet'))
}
# S02 regola: una sola riga canonica e netto di almeno 1 pezzo.
function Test-Rule([string]$vb) {
    $fn = Flat (Get-Block $vb 'Private Shared Function IsWishlistRowPurchasable(' 'End Function')
    return ($fn.Contains('DataBinder.Eval(dataItem, "KsCanonicalStockRows")') -and $fn.Contains('DataBinder.Eval(dataItem, "KsCanonicalStockNet")') -and
        $fn.Contains('Return rows = 1 AndAlso net >= 1D') -and -not $fn.Contains('"Giacenza"'))
}
# S03 riga spenta: pulsante, spunta e quantita disabilitati e testo visibile.
function Test-Row([string]$vb, [string]$aspx) {
    $fn = Flat (Get-Block $vb 'Protected Sub GridView1_RowDataBound(' 'End Sub')
    return ($fn.Contains('Handles GridView1.RowDataBound') -and $fn.Contains('If IsWishlistRowPurchasable(e.Row.DataItem) Then RestoreWishlistPostedState(e.Row.DataItem, qty, pick) Return End If') -and
        $fn.Contains('buy.Enabled = False') -and $fn.Contains('pick.Enabled = False') -and $fn.Contains('qty.Enabled = False') -and
        $fn.Contains('unavailable.Visible = True') -and
        (Flat $aspx).Contains('<asp:Label ID="lblWishlistUnavailable" runat="server" Visible="false" CssClass="ks-wl-unavailable" Text="Non disponibile" />'))
}
# S04 quantita intera lato server, nel singolo e nel batch.
function Test-Quantity([string]$vb) {
    $fn = Flat (Get-Block $vb 'Private Shared Function TryParseWishlistQuantity(' 'End Function')
    $single = Flat (Get-Block $vb 'Protected Sub ImageButton1_Click(' 'End Sub')
    $batch = Flat (Get-Block $vb 'Protected Sub Selezione_Multipla_Click(' 'End Sub')
    return ($fn.Contains('Integer.TryParse(Convert.ToString(rawValue).Trim(), NumberStyles.None, CultureInfo.InvariantCulture, quantity)') -and
        $fn.Contains('quantity >= 1 AndAlso quantity <= 9999') -and
        $single.Contains('If Not TryParseWishlistQuantity(Qta.Text, quantity) Then ShowWishlistFeedback(InvalidQuantityMessage) : Return') -and
        $batch.Contains('TryParseWishlistQuantity(Qta.Text, quantity)') -and
        -not ($single + $batch).Contains('Decimal.TryParse'))
}
# S05 esito veritiero: rifiuto solo con rollback confermato Commercial/StockInsufficient, altrimenti intento indeterminato.
function Test-Outcome([string]$vb) {
    $fn = Flat (Get-Block $vb 'Private Shared Function ResolveWishlistFailure(' 'End Function')
    $single = Flat (Get-Block $vb 'Private Function ExecuteWishlistCartMutation(' 'End Function')
    $batch = Flat (Get-Block $vb 'Private Function ExecuteWishlistCartBatch(' 'End Function')
    return ($fn.Contains('If confirmedAbort AndAlso (failureKind = CartMutationFailureKind.Commercial OrElse failureKind = CartMutationFailureKind.StockInsufficient) Then CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)') -and
        $fn.Contains('CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True) Return WishlistCartOutcome.Unconfirmed') -and
        $single.Contains('Return ResolveWishlistFailure(requestId,') -and $batch.Contains('Return ResolveWishlistFailure(requestId,') -and
        $single.Contains('Catch ex As Exception CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)') -and
        -not $single.Contains('CartMutationIdempotencyService.AbandonIntent(') -and -not $batch.Contains('CartMutationIdempotencyService.AbandonIntent('))
}
# S06 messaggio osservabile con role alert per ogni esito che non aggiunge.
function Test-Feedback([string]$vb) {
    $fn = Flat (Get-Block $vb 'Private Sub ShowWishlistFeedback(' 'End Sub')
    $single = Flat (Get-Block $vb 'Protected Sub ImageButton1_Click(' 'End Sub')
    $msg = Flat (Get-Block $vb 'Private Shared Function WishlistOutcomeMessage(' 'End Function')
    return ($fn.Contains('feedback.Attributes("role") = "alert"') -and
        $single.Contains('Else If outcome = WishlistCartOutcome.Unconfirmed Then _wishlistKeepPostedState = False ShowWishlistFeedback(WishlistOutcomeMessage(outcome, False))') -and
        $msg.Contains('Case WishlistCartOutcome.StockInsufficient') -and $msg.Contains('Case WishlistCartOutcome.Rejected') -and
        $msg.Contains('Case Else Return UnconfirmedMessage'))
}

Check (Test-Query $vbSrc) 'S01 giacenza canonica magazzino 1 / TCId -1 letta a parte'
Check (Test-Rule $vbSrc) 'S02 acquistabile solo con una riga canonica e netto >= 1'
Check (Test-Row $vbSrc $aspxSrc) 'S03 riga spenta con testo visibile Non disponibile'
Check (Test-Quantity $vbSrc) 'S04 quantita intera 1..9999 lato server'
Check (Test-Outcome $vbSrc) 'S05 rifiuto certo distinto da esito non confermato'
Check (Test-Feedback $vbSrc) 'S06 messaggio con role alert per ogni esito'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Rule (Mutate $vbSrc 'Return rows = 1 AndAlso net >= 1D' 'Return rows = 1 AndAlso net > 0D' 'M1')) 'M1 soglia netto > 0'
    Detected (Test-Rule (Mutate $vbSrc 'DataBinder.Eval(dataItem, "KsCanonicalStockNet")' 'DataBinder.Eval(dataItem, "Giacenza")' 'M2')) 'M2 netto dalla riga del rank'
    Detected (Test-Quantity (Mutate $vbSrc 'Integer.TryParse(Convert.ToString(rawValue).Trim(), NumberStyles.None, CultureInfo.InvariantCulture, quantity)' 'Integer.TryParse(Convert.ToString(rawValue).Trim(), NumberStyles.Number, CultureInfo.GetCultureInfo("it-IT"), quantity)' 'M3')) 'M3 quantita con separatore delle migliaia'
    Detected (Test-Outcome (Mutate $vbSrc 'CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)' 'CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)' 'M4')) 'M4 indeterminato trattato come rifiuto'
    Detected (Test-Feedback (Mutate $vbSrc 'ShowWishlistFeedback(WishlistOutcomeMessage(outcome, False))' 'Return' 'M5')) 'M5 rifiuto senza messaggio'
    Detected (Test-Feedback (Mutate $vbSrc 'feedback.Attributes("role") = "alert"' 'feedback.ToolTip = "alert"' 'M6')) 'M6 messaggio senza role alert'
    Detected (Test-Query (Mutate $vbSrc 'WHERE MagazziniId = 1 AND TCId = -1' 'WHERE TCId = -1' 'M7')) 'M7 giacenza di tutti i magazzini'
}

if ($Lab) {
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false)
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    # LAB-STOCK-FIXTURE-1B: lucchetto dei test LAB, poi fotografia e impostazione completa delle tre righe e ripristino esatto.
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest -OwnFiles @())) { exit 1 }
    . (Join-Path $repoRoot 'Tools\KeepStoreLabStockFixture.ps1')
    $uid = 5630; $loginId = 2154
    $ids = @($UnavailableArticleId, $ArticleId, $ControlArticleId)
    if (@($ids | Select-Object -Unique).Count -ne 3) { throw 'LAB_ARTICLES_NOT_DISTINCT' }
    $fx = Start-LabFixture
    if ((Get-SqlCheckedScalar "SELECT CONCAT(id, '|', UtentiId) AS ksval FROM login WHERE id = $loginId;") -ne "$loginId|$uid") { throw 'LAB_TEST_USER_MISMATCH' }
    # Il carrello di PROVA non deve contenere i tre articoli (un'aggiunta aggiornerebbe la riga esistente e L10 non la vedrebbe).
    if ((Get-SqlCheckedScalar ("SELECT COUNT(*) AS ksval FROM carrello WHERE LoginId = $loginId AND ArticoliId IN (" + ($ids -join ',') + ');')) -ne '0') { throw 'LAB_TEST_CART_NOT_EMPTY' }
    $cartSql = "SELECT COALESCE(GROUP_CONCAT(CONCAT(id, ':', ArticoliId, ':', TCId, ':', Qnt) ORDER BY id SEPARATOR ';'), '') AS ksval FROM carrello WHERE LoginId = $loginId;"
    $wlBefore = [int](Get-SqlCheckedScalar "SELECT COALESCE(MAX(id_wishlist),0) AS ksval FROM wishlist;")
    $cartMax = [int](Get-SqlCheckedScalar "SELECT COALESCE(MAX(id),0) AS ksval FROM carrello;")
    $cartOrig = Get-SqlCheckedScalar $cartSql
    if ($wlBefore -le 0 -or $cartMax -le 0) { throw 'LAB_BASELINE_UNREADABLE' }
    $stock = Add-StockSnapshot $fx $ids
    # Articolo principale: Giacenza 1; netto 0,5 / 1 / 0 secondo Impegnata (esaurito = Impegnata 1).
    function Set-Impegnata([decimal]$value) { Set-StockRow $stock[$ArticleId] ([ordered]@{ Giacenza = 1; Impegnata = $value; InOrdine = 0 }) }
    function New-Cart() { return (Get-SqlCheckedScalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(ArticoliId, ':', TCId, ':', Qnt) ORDER BY id SEPARATOR ';'), '') AS ksval FROM carrello WHERE LoginId = $loginId AND id > $cartMax;") }
    function Clear-NewCart() { $null = Invoke-SqlChecked ("DELETE FROM carrello WHERE id > $cartMax AND LoginId = $loginId AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write }
    function Get-Cards([string]$html) {
        $cards = @{}
        foreach ($c in @([regex]::Split($html, 'id="[^"]*_BT_Rimuovi_wishlist_\d+"') | Select-Object -Skip 1)) {
            $m = [regex]::Match($c, 'articolo\.aspx\?id=(\d+)')
            # La cella contiene una tabella annidata (spedizione gratuita): si prende tutto dalla cella alla riga successiva.
            $i = $c.IndexOf('<td class="wishlist-item_action">')
            if ($m.Success -and $i -ge 0 -and -not $cards.ContainsKey($m.Groups[1].Value)) { $cards[$m.Groups[1].Value] = $c.Substring($i) }
        }
        return $cards
    }
    function Get-Name([string]$card, [string]$suffix) { return [Net.WebUtility]::HtmlDecode([regex]::Match($card, 'name="([^"]*' + $suffix + ')"').Groups[1].Value) }
    function Test-Off([string]$card) {
        $btn = [regex]::Match($card, '<input[^>]*ImageButton1[^>]*>').Value
        $qty = [regex]::Match($card, '<input[^>]*tbQuantita[^>]*>').Value
        $pick = [regex]::Match($card, '<input[^>]*CheckBox_SelezioneMultipla[^>]*>').Value
        return ($btn -match 'disabled' -and $qty -match 'disabled' -and $pick -match 'disabled' -and $card -match '<span[^>]*class="ks-wl-unavailable"[^>]*>Non disponibile</span>')
    }
    function Test-On([string]$card) {
        $btn = [regex]::Match($card, '<input[^>]*ImageButton1[^>]*>').Value
        return ($btn -ne '' -and $btn -notmatch 'disabled' -and $card -notmatch 'ks-wl-unavailable')
    }
    function Get-Alert([string]$html) { return [regex]::Match($html, '(?s)<span[^>]*role="alert"[^>]*>(.*?)</span>').Groups[1].Value }
    function Post-Click([string]$html, [string]$article, [string]$qtyValue, [string]$jar) {
        $card = (Get-Cards $html)[$article]
        $set = @{}
        $b = Get-Name $card 'ImageButton1'; $set[$b + '.x'] = '5'; $set[$b + '.y'] = '5'
        if ($qtyValue -ne '') { $set[(Get-Name $card 'tbQuantita')] = $qtyValue }
        $f = New-FormFile $html $set
        try { return (Invoke-Http '/wishlist.aspx' $jar $f '/wishlist.aspx') } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
    }
    $restored = $false; $wlClean = $false; $cartClean = $false
    try {
        # Righe impostate per intero: 21959 netto 0, 20063 netto 4 (11 - 7), principale netto 0,5.
        Set-StockRow $stock[$UnavailableArticleId] ([ordered]@{ Giacenza = 1; Impegnata = 1; InOrdine = 0 })
        Set-StockRow $stock[$ControlArticleId] ([ordered]@{ Giacenza = 11; Impegnata = 7; InOrdine = 0 })
        $null = Invoke-SqlChecked (Get-WishlistInsertSql $uid $ids) -Write
        $jar = Join-Path $tmp 'wl.txt'
        $null = Invoke-Login $jar $false

        Set-Impegnata 0.5
        $p = Invoke-Http '/wishlist.aspx' $jar; $cards = Get-Cards $p.Body
        Check ($p.Status -eq 200 -and $cards.Count -ge 3) 'L01 wishlist con le tre schede'
        Check (Test-Off $cards[[string]$UnavailableArticleId]) 'L02 netto 0: pulsante, spunta e quantita spenti con Non disponibile'
        Check (Test-Off $cards[[string]$ArticleId]) 'L03 netto 0,5: spento'
        Check (Test-On $cards[[string]$ControlArticleId]) 'L04 controllo netto 4: acceso'

        Set-Impegnata 0
        $p = Invoke-Http '/wishlist.aspx' $jar; $cards = Get-Cards $p.Body
        Check (Test-On $cards[[string]$ArticleId]) 'L05 netto 1: acceso'

        # Pagina vecchia: acceso quando disegnato, esaurito prima del clic.
        Set-Impegnata 1
        $r = Post-Click $p.Body ([string]$ArticleId) '' $jar
        Check ($r.Status -eq 200 -and (Get-Alert $r.Body) -match 'Disponibilit. insufficiente') 'L06 pagina vecchia: messaggio di disponibilita con role alert'
        Check ((New-Cart) -eq '') 'L07 pagina vecchia: carrello invariato'

        # POST forzato sul pulsante spento: carrello invariato (200 con messaggio o rifiuto della pagina).
        $p = Invoke-Http '/wishlist.aspx' $jar
        $r = Post-Click $p.Body ([string]$UnavailableArticleId) '' $jar
        Check ((New-Cart) -eq '' -and $r.Status -ne 302) 'L08 POST forzato su articolo spento: carrello invariato'

        foreach ($bad in @('1.5', '1,5', 'abc', '0', '10000')) {
            $p = Invoke-Http '/wishlist.aspx' $jar
            $r = Post-Click $p.Body ([string]$ControlArticleId) $bad $jar
            Check ($r.Status -eq 200 -and (Get-Alert $r.Body) -match 'Quantit. non valida' -and (New-Cart) -eq '') ('L09 quantita ' + $bad + ': messaggio e carrello invariato')
        }

        $p = Invoke-Http '/wishlist.aspx' $jar
        $r = Post-Click $p.Body ([string]$ControlArticleId) '2' $jar
        Check ($r.Status -eq 302 -and (New-Cart) -eq ([string]$ControlArticleId + ':-1:2.00000000')) 'L10 quantita 2: aggiunti esattamente 2 pezzi TCId -1'
        Clear-NewCart

        # Batch: controllo + articolo esaurito, spuntati con una pagina vecchia: tutto o niente, con messaggio.
        Set-Impegnata 0
        $p = Invoke-Http '/wishlist.aspx' $jar; $cards = Get-Cards $p.Body
        Set-Impegnata 1
        $mb = [Net.WebUtility]::HtmlDecode([regex]::Match($p.Body, 'name="([^"]*Selezione_Multipla)"').Groups[1].Value); $set = @{ $mb = 'Aggiungi selezionati al carrello' }
        $set[(Get-Name $cards[[string]$ControlArticleId] 'CheckBox_SelezioneMultipla')] = 'on'
        $set[(Get-Name $cards[[string]$ArticleId] 'CheckBox_SelezioneMultipla')] = 'on'
        $f = New-FormFile $p.Body $set
        try { $r = Invoke-Http '/wishlist.aspx' $jar $f '/wishlist.aspx' } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
        Check ($r.Status -eq 200 -and (Get-Alert $r.Body) -match 'Disponibilit. insufficiente' -and (New-Cart) -eq '') 'L11 batch con articolo esaurito: messaggio e carrello invariato'

        $p = Invoke-Http '/wishlist.aspx' $jar; $cards = Get-Cards $p.Body
        $mb = [Net.WebUtility]::HtmlDecode([regex]::Match($p.Body, 'name="([^"]*Selezione_Multipla)"').Groups[1].Value); $set = @{ $mb = 'Aggiungi selezionati al carrello' }
        $set[(Get-Name $cards[[string]$ControlArticleId] 'CheckBox_SelezioneMultipla')] = 'on'
        $set[(Get-Name $cards[[string]$ControlArticleId] 'tbQuantita')] = '1,5'
        $f = New-FormFile $p.Body $set
        try { $r = Invoke-Http '/wishlist.aspx' $jar $f '/wishlist.aspx' } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
        Check ($r.Status -eq 200 -and (Get-Alert $r.Body) -match 'Quantit. non valida' -and (New-Cart) -eq '') 'L12 batch con quantita 1,5: messaggio e carrello invariato'
    } finally {
        # Tre pulizie indipendenti: un errore in una non salta le altre.
        try { $restored = Restore-LabFixture $fx } catch { $restored = $false }
        try { $wlClean = Remove-WishlistTestRows $uid $wlBefore $ids } catch { $wlClean = $false }
        try { Clear-NewCart; $cartClean = ((Get-SqlCheckedScalar $cartSql) -eq $cartOrig) } catch { $cartClean = $false }
        Close-LabSite
    }
    Check $restored 'L13 ripristino: righe di giacenza dei tre articoli identiche alla fotografia'
    Check $wlClean 'L13b wishlist di PROVA: nessuna riga di prova rimasta'
    Check $cartClean 'L13c carrello di PROVA come prima'
    foreach ($e in $e2e) { $failures.Add($e) }
}

Write-Host ('Test-WishlistUnavailableBuy: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
