[CmdletBinding()]
param(
    # Prova sul sito del LAB (https, 127.0.0.1, porta 18843): schede, totale, valore del pulsante e clic vero su "Acquista tutti".
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    # Articoli del LAB con l'articolo corrente non disponibile: la sezione non deve esserci (misura del 05/12/2026).
    [int[]]$AbsentIds = @(17189, 20206),
    # Articoli del LAB con il gruppo (misura del 07/12/2026, LAB = taikun del 07/12): solo articoli acquistabili e da abbinare.
    [int[]]$PresentIds = @(20863, 20871, 20132, 22020, 20899, 19299, 17565, 20033),
    # Articolo del LAB per il clic vero su "Acquista tutti".
    [int]$ClickProductId = 20863,
    # Toner o cartuccia del LAB con altri colori della stessa serie nel gruppo (decisione del PO: restano).
    [int]$SeriesProductId = 16339
)

# PDP-BUNDLE-TOTAL-1A - scheda prodotto, "Spesso acquistati insieme" (05/12/2026).
# Il carrello accetta il gruppo solo tutto insieme e rifiuta TUTTO se un articolo non ha prezzo, ha le offerte in errore o non ha
# giacenza (CartMutationService, lotto tutto-o-niente); la pagina metteva nel gruppo anche articoli non disponibili e il totale
# sommava i prezzi grezzi. Regole provate:
#  - nel gruppo entrano solo articoli acquistabili: prezzo > 0, offerte risolte, giacenza netta >= pezzi gia nel carrello + 1;
#    anche l'articolo corrente: se non e acquistabile la sezione non c'e;
#  - le fonti si filtrano su copie (le stesse liste servono Simili e Correlati);
#  - schede, totale e valore del pulsante usano la stessa lista; il totale somma i prezzi arrotondati al centesimo come il carrello;
#  - il clic su "Acquista tutti" aggiunge davvero tutto il gruppo ai prezzi delle schede.
# PDP-BUNDLE-SIMILAR-1A (07/12/2026): il gruppo e composto da ProductBundleRules (regole provate da Test-ProductBundleRules.ps1):
#  - prima gli abbinamenti scritti nel gestionale (correlati, compatibili, collegati), poi gli automatici (companion, ripieghi);
#    i Simili non entrano; gli automatici dello stesso tipo del prodotto escono, salvo gli altri colori della stessa serie;
#  - il companion toglie i candidati non ammessi prima di cercarne altri; marca e categoria escludono lo stesso tipo nel WHERE.
#  - -Lab: tipo di ogni scheda letto dal database del LAB (nessun automatico dello stesso tipo), ordine delle schede.
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser. Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
function Read-Repo([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $repoRoot $relativePath)) -replace "`r`n", "`n") }
$script:failures = 0
function Check([bool]$condition, [string]$code) {
    if ($condition) { Write-Output ('PASS ' + $code) } else { Write-Output ('FAIL ' + $code); $script:failures++ }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    $out = $text.Replace(($old -replace "`r`n", "`n"), ($new -replace "`r`n", "`n"))
    if ($out -eq $text) { throw ('MUTATION_NOT_APPLIED=' + $code) }
    return $out
}
function Get-Block([string]$text, [string]$start, [string]$end) {
    $a = $text.IndexOf($start, [StringComparison]::Ordinal); if ($a -lt 0) { return '' }
    $b = $text.IndexOf($end, $a + $start.Length, [StringComparison]::Ordinal); if ($b -lt 0) { return '' }
    return $text.Substring($a, $b - $a + $end.Length)
}

# S01 code-behind: regola di acquistabilita, composizione con ProductBundleRules, stessa lista per schede, totale e pulsante.
function Test-Code([string]$vb) {
    $bind = Get-Block $vb 'Private Sub BindBundleProducts(' 'End Sub'
    $relations = Get-Block $vb 'Private Sub BindProductRelations(row As DataRow)' 'End Sub'
    $rule = Get-Block $vb 'Private Shared Function IsBundlePurchasable(it As RelatedItem, cartQuantity As Decimal) As Boolean' 'End Function'
    $entry = Get-Block $vb 'Private Function IsBundlePurchasable(it As RelatedItem) As Boolean' 'End Function'
    $cartQty = Get-Block $vb 'Private Shared Function BundleCartQuantity(it As RelatedItem) As Decimal' 'End Function'
    $allowed = Get-Block $vb 'Private Function IsBundleAutomaticAllowed(profile As AffinityProfile, candidate As RelatedItem) As Boolean' 'End Function'
    $companion = Get-Block $vb 'Private Function LoadCompanionProducts(row As DataRow, profile As AffinityProfile, maxItems As Integer) As List(Of RelatedItem)' 'End Function'
    $where = Get-Block $vb 'Private Function BuildCompanionWhere(' 'End Function'
    $total = Get-Block $vb 'Private Function FormatBundleTotal(' 'End Function'
    $resolved = Get-Block $vb 'Private Shared Function IsPromotionResolved(model As ProductPromotionDisplayModel) As Boolean' 'End Function'
    $current = Get-Block $vb 'Private Function BuildCurrentRelatedItem(row As DataRow) As RelatedItem' 'End Function'
    $append = Get-Block $vb 'Private Sub AppendRelated(' 'End Sub'
    $ok = ($bind -ne '' -and $relations -ne '' -and $rule -ne '' -and $entry -ne '' -and $cartQty -ne '' -and $allowed -ne '' -and $companion -ne '' -and
           $where -ne '' -and $total -ne '' -and $resolved -ne '' -and $current -ne '' -and $append -ne '' -and
           $rule.Contains('it.PriceValue.HasValue AndAlso it.PriceValue.Value > 0D AndAlso') -and
           $rule.Contains('it.PromotionResolved AndAlso') -and
           $rule.Contains('it.AvailableQty >= Decimal.Add(Math.Max(0D, cartQuantity), 1D)') -and
           $entry.Contains('Return IsBundlePurchasable(it, BundleCartQuantity(it))') -and
           $cartQty.Contains('CartStateSnapshotProvider.GetCurrent(HttpContext.Current).GetQuantity(it.Id, it.Tcid)') -and
           $resolved.Contains('model.ResolutionState <> ProductPromotionDisplayResolutionState.TechnicalError') -and
           $relations.Contains('BindBundleProducts(row, affinity, manualRelated, explicitCompatible, explicitLinked, companionItems, compatibleFallback, linkedFallback)') -and
           $relations.Contains('Dim compatibleItems As List(Of RelatedItem) = If(explicitCompatible.Count > 0, explicitCompatible, compatibleFallback)') -and
           $relations.Contains('Dim linkedItems As List(Of RelatedItem) = If(explicitLinked.Count > 0, explicitLinked, linkedFallback)') -and
           $bind.Contains('Dim explicitLists As New List(Of IEnumerable(Of RelatedItem)) From {manualRelated, explicitCompatible, explicitLinked}') -and
           $bind.Contains('Dim automaticLists As New List(Of IEnumerable(Of RelatedItem)) From {companionItems, compatibleFallback, linkedFallback}') -and
           $bind.Contains('ProductBundleRules.Compose(Of RelatedItem)(currentItem, explicitLists, automaticLists,') -and
           $bind.Contains('AddressOf IsBundlePurchasable,') -and
           $bind.Contains('Function(candidate As RelatedItem) IsBundleAutomaticAllowed(affinity, candidate))') -and
           -not $bind.Contains('similarItems') -and
           $allowed.Contains('Return ProductBundleRules.IsAutomaticAllowed(_id, profile.TipologiaId, profile.CategoryId, currentColor,') -and
           $companion.Contains('AddCompanionCandidates(conn, results, profile, "description", candidateLimit)' + "`n" + '                results.RemoveAll(Function(candidate As RelatedItem) Not IsBundleAutomaticAllowed(profile, candidate))') -and
           -not $companion.Contains('"tipologia"') -and
           $where.Contains('Return "v.MarcheId=?brand AND COALESCE(v.TipologieId,0)<>?tpx"') -and
           $where.Contains('Return "v.CategorieId=?cat AND COALESCE(v.TipologieId,0)>0 AND v.TipologieId<>?tpx"') -and
           $bind.Contains('rptBundle.DataSource = bundleItems') -and
           $bind.Contains('phBundleSection.Visible = (bundleItems.Count > 1)') -and
           $bind.Contains('litBundleTotal.Text = Server.HtmlEncode(FormatBundleTotal(bundleItems))') -and
           $bind.Contains('StoreBundleCartItems(bundleItems)') -and
           $total.Contains('total += CartPriceRevalidationHelper.RoundCurrency(it.PriceValue.Value)'))
    # I due costruttori degli articoli: un solo modello delle offerte passato al prezzo, giacenza netta e stato delle offerte valorizzati.
    foreach ($pair in @(@($current, '.AvailableQty = availability.AvailableQty,', '.PromotionResolved = IsPromotionResolved(promotionModel),', 'ResolveEffectiveProductGross(row),' + "`n" + '                                                                promotionModel)'),
                        @($append, 'item.AvailableQty = availability.AvailableQty', 'item.PromotionResolved = IsPromotionResolved(promotionModel)', 'effectiveGross,' + "`n" + '                                                                        promotionModel)'))) {
        if (-not ($pair[0].Contains($pair[1]) -and $pair[0].Contains($pair[2]) -and $pair[0].Contains($pair[3]))) { $ok = $false }
    }
    return $ok
}

$vb = Read-Repo 'articolo.aspx.vb'
Check (Test-Code $vb) 'S01 gruppo di soli articoli acquistabili e da abbinare (ProductBundleRules), stessa lista per schede, totale e pulsante'
$aspx = Read-Repo 'articolo.aspx'
Check ($aspx.Contains('<p class="ks-pdp-section__lead">Articoli da abbinare a questo prodotto: li aggiungi al carrello con un solo clic.</p>') -and -not $aspx.Contains('Gli articoli che i clienti abbinano')) 'S02 testo della sezione: articoli da abbinare'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Code (Mutate $vb 'it.PriceValue.HasValue AndAlso it.PriceValue.Value > 0D AndAlso' '' 'M01')) 'M01 articolo senza prezzo ammesso'
    Detected (Test-Code (Mutate $vb 'it.AvailableQty >= Decimal.Add(Math.Max(0D, cartQuantity), 1D)' 'it.AvailableQty > 0D' 'M02')) 'M02 giacenza > 0 invece di un pezzo in piu di quelli nel carrello'
    Detected (Test-Code (Mutate $vb 'Function(candidate As RelatedItem) IsBundleAutomaticAllowed(affinity, candidate))' 'Function(candidate As RelatedItem) True)' 'M03')) 'M03 automatici dello stesso tipo ammessi'
    Detected (Test-Code (Mutate $vb 'From {companionItems, compatibleFallback, linkedFallback}' 'From {companionItems, compatibleFallback, linkedFallback, similarItems}' 'M04')) 'M04 Simili di nuovo nel gruppo'
    Detected (Test-Code (Mutate $vb 'total += CartPriceRevalidationHelper.RoundCurrency(it.PriceValue.Value)' 'total += it.PriceValue.Value' 'M05')) 'M05 totale su prezzi grezzi'
    Detected (Test-Code (Mutate $vb '               it.PromotionResolved AndAlso' '' 'M06')) 'M06 offerte in errore ammesse'
    Detected (Test-Code (Mutate $vb 'litBundleTotal.Text = Server.HtmlEncode(FormatBundleTotal(bundleItems))' 'litBundleTotal.Text = Server.HtmlEncode(FormatBundleTotal(explicitLinked))' 'M07')) 'M07 totale su una lista diversa dal pulsante'
    Detected (Test-Code (Mutate $vb '                item.AvailableQty = availability.AvailableQty' '' 'M08')) 'M08 giacenza dei correlati non valorizzata'
    Detected (Test-Code (Mutate $vb 'From {manualRelated, explicitCompatible, explicitLinked}' 'From {explicitCompatible, explicitLinked}' 'M09')) 'M09 correlati scritti a mano fuori dal gruppo'
    Detected (Test-Code (Mutate $vb ('AddCompanionCandidates(conn, results, profile, "description", candidateLimit)' + "`n" + '                results.RemoveAll(Function(candidate As RelatedItem) Not IsBundleAutomaticAllowed(profile, candidate))') 'AddCompanionCandidates(conn, results, profile, "description", candidateLimit)' 'M10')) 'M10 candidati dello stesso tipo occupano i posti prima delle altre passate'
    Detected (Test-Code (Mutate $vb 'Return "v.MarcheId=?brand AND COALESCE(v.TipologieId,0)<>?tpx"' 'Return "v.MarcheId=?brand"' 'M11')) 'M11 passata per marca senza esclusione dello stesso tipo'
}

if ($Lab) {
    # LAB-TESTS-RESTORE-1A: il sito LAB deve essere uguale al commit (Sync-KeepStoreLabSite.ps1 -Apply); il test non scrive nel sito.
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest -SiteRoot $LabSite)) { exit 1 }
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $probe = @'
(function(){
 function T(e){return e?e.textContent.replace(/\s+/g,' ').trim():'';}
 function money(s){var m=(s||'').match(/\d{1,3}(?:\.\d{3})*,\d{2}/); return m?Math.round(parseFloat(m[0].replace(/\./g,'').replace(',','.'))*100):null;}
 var res={section:!!document.getElementById('prd-usually'),toc:!!document.querySelector('a[href="#prd-usually"]'),btn:!!document.getElementById('MainContent_btnBundleAddToCart'),cards:0,bad:[],sum:0,rows:[],btnIds:[]};
 if(!res.section){return JSON.stringify(res);}
 var sec=document.getElementById('prd-usually'), cards=[].slice.call(sec.querySelectorAll('.card-usually')); res.cards=cards.length;
 cards.forEach(function(c,i){
  var v=money(T(c.querySelector('.price-text .new-price')));
  var a=T(c.querySelector('.ks-availability__status-text'))||T(c.querySelector('.ks-availability'));
  if(v===null||v<=0) res.bad.push('card'+i+':noprice '+T(c.querySelector('.price-text')));
  if(/Non disponibile|In arrivo/.test(a)) res.bad.push('card'+i+':'+a);
  if(v!==null) res.sum+=v;
  var m=(c.querySelector('a.image').getAttribute('href')||'').match(/id=(\d+)/); res.rows.push({id:m?+m[1]:0,cents:v});
 });
 res.total=money(T(sec.querySelector('.box-total-btn .text-primary')));
 var bt=document.getElementById('MainContent_btnBundleAddToCart'), v=bt?decodeURIComponent(bt.value||''):'';
 var im=v.match(/items=([^&]*)/); res.btnIds=im?im[1].split(';').map(function(x){return +x.split(',')[0];}).filter(function(x){return x>0;}):[];
 return JSON.stringify(res);
})()
'@
    $cartJs = "(function(){function M(s){var m=(s||'').match(/\d{1,3}(?:\.\d{3})*,\d{2}/);return m?Math.round(parseFloat(m[0].replace(/\./g,'').replace(',','.'))*100):null;}return JSON.stringify([].slice.call(document.querySelectorAll('tr.tf-cart-item[data-ks-article-id]')).map(function(r){var q=r.querySelector('input.quantity-product');return {id:+r.getAttribute('data-ks-article-id'),cents:M((r.querySelector('[data-ks-cart-price-gross]')||{}).textContent),qty:q?q.value:''};}))})()"
    # Windows PowerShell 5.1: ConvertFrom-Json emette un array come UN oggetto; la seconda pipeline lo apre in righe.
    function Read-CartRows($browser) { return @((([string](Invoke-KsJs $browser $cartJs)) | ConvertFrom-Json) | ForEach-Object { $_ }) }
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        Open-KsUrl $b ($BaseUrl + 'Default.aspx') 240 | Out-Null
        foreach ($id in $AbsentIds) {
            Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $id) 240 | Out-Null
            $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
            Check (-not $m.section -and -not $m.toc -and -not $m.btn) "L01 $id articolo corrente non disponibile: nessuna sezione, nessuna voce d'indice, nessun pulsante"
        }
        $groups = @{}
        foreach ($id in @($PresentIds) + @($SeriesProductId)) {
            Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $id) 240 | Out-Null
            $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
            $groups[$id] = @($m.rows | ForEach-Object { [int]$_.id })
            Check ($m.section -and $m.cards -ge 2 -and @($m.bad).Count -eq 0) ("L02 $id gruppo di $($m.cards) articoli tutti con prezzo e disponibili " + (@($m.bad) -join '; '))
            Check ($null -ne $m.total -and [int]$m.total -eq [int]$m.sum) ("L03 $id totale $($m.total) = somma dei prezzi delle schede $($m.sum) (centesimi)")
            $cardIds = (@($m.rows | ForEach-Object { $_.id }) | Sort-Object) -join ','
            Check ($m.btn -and ((@($m.btnIds) | Sort-Object) -join ',') -eq $cardIds) ("L04 $id pulsante con gli stessi articoli delle schede: " + (@($m.btnIds) -join ',') + ' / ' + $cardIds)
        }
        # Clic vero: profilo nuovo (carrello vuoto); messaggio letto subito dopo il clic (torna sulla scheda), poi righe del carrello;
        # carrello svuotato alla fine.
        Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $ClickProductId) 240 | Out-Null
        $before = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') 240 | Out-Null
        $rows0 = Read-CartRows $b
        Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $ClickProductId) 240 | Out-Null
        Invoke-KsClick $b '#MainContent_btnBundleAddToCart'
        Start-Sleep -Seconds 3
        $after = [string](Invoke-KsJs $b "(function(){return document.body.innerText})()")
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') 240 | Out-Null
        $rows = Read-CartRows $b
        $want = (@($before.rows | ForEach-Object { '' + $_.id + ':' + $_.cents + ':1' }) | Sort-Object) -join ' '
        $got = (@($rows | ForEach-Object { '' + $_.id + ':' + $_.cents + ':' + $_.qty }) | Sort-Object) -join ' '
        Check ($before.section -and @($rows0).Count -eq 0 -and $after -notmatch 'non sono stati aggiunti' -and $got -eq $want) ("L05 $ClickProductId Acquista tutti: righe del carrello [$got], attese [$want], carrello vuoto prima, nessun messaggio di rifiuto")
        $clear = Invoke-KsJs $b "(function(){var b=[].slice.call(document.querySelectorAll('button[name=ksCartAction]')).filter(function(x){return /Svuota/.test(x.textContent)})[0];if(b&&!b.disabled){b.click();return 1}return 0})()"
        if ([int]$clear -eq 1) {
            Start-Sleep -Seconds 3
            Open-KsUrl $b ($BaseUrl + 'carrello.aspx') 240 | Out-Null
            Check (@(Read-CartRows $b).Count -eq 0) 'L06 carrello del LAB svuotato dopo la prova'
        }
    } finally { Stop-KsBrowser $b }

    # PDP-BUNDLE-SIMILAR-1A: tipo e relazioni scritte di ogni scheda letti dal database del LAB (sola lettura).
    $pairs = New-Object System.Collections.Generic.List[string]
    foreach ($id in $groups.Keys) {
        $cards = @($groups[$id])
        for ($i = 1; $i -lt $cards.Count; $i++) { $pairs.Add('SELECT ' + [int]$id + ' AS pid, ' + $i + ' AS pos, ' + [int]$cards[$i] + ' AS cid') }
    }
    $colorWord = '(^|[^A-Z])(NERO|BLACK|CIANO|CYAN|AZZURRO|MAGENTA|GIALLO|YELLOW|ROSSO|RED|BLU|BLUE|BIANCO|WHITE|GRIGIO|GREY|GRAY)([^A-Z]|$)'
    $sql = 'SELECT @@server_uuid AS u; SELECT p.pid, p.pos, p.cid, COALESCE(a.TipologieId,0), COALESCE(a.CategorieId,0), COALESCE(c.TipologieId,0), COALESCE(c.CategorieId,0), ' +
           '(EXISTS(SELECT 1 FROM articoli_correlati r WHERE r.ArticoloPadreId=p.pid AND r.ArticoloFiglioId=p.cid) OR ' +
           'EXISTS(SELECT 1 FROM articoli_compatibili r WHERE (r.ArticoliId=p.pid AND r.ArticoliCompatibiliId=p.cid) OR (r.ArticoliCompatibiliId=p.pid AND r.ArticoliId=p.cid)) OR ' +
           'EXISTS(SELECT 1 FROM articoli_collegati r WHERE (r.ArticoliId=p.pid AND r.ArticoliCollegatiId=p.cid) OR (r.ArticoliCollegatiId=p.pid AND r.ArticoliId=p.cid))) AS ex, ' +
           "(UPPER(COALESCE(c.Descrizione1,'')) REGEXP '" + $colorWord + "') AS col " +
           'FROM (' + ($pairs -join ' UNION ALL ') + ') p JOIN articoli a ON a.id=p.pid JOIN articoli c ON c.id=p.cid ORDER BY p.pid, p.pos;'
    $sqlFile = Join-Path ([IO.Path]::GetTempPath()) ('ks-bundle-' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($sqlFile, $sql, (New-Object Text.UTF8Encoding($false)))
    try { $out = @(& powershell -NoProfile -ExecutionPolicy RemoteSigned -File (Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1') -SqlFile $sqlFile) } finally { Remove-Item -LiteralPath $sqlFile -Force }
    Check ((($out | Select-Object -First 1) -match 'exit=0') -and $out.Count -ge 3 -and $out[2] -eq '1167ebae-d0c0-11f1-b348-9c7bef540c10') 'L07 lettura del database del LAB (identita verificata)'
    $rowsByProduct = @{}
    foreach ($line in @($out | Select-Object -Skip 4)) {
        $f = $line -split "`t"
        if ($f.Count -lt 9) { continue }
        $productKey = [int]$f[0]
        if (-not $rowsByProduct.ContainsKey($productKey)) { $rowsByProduct[$productKey] = New-Object System.Collections.Generic.List[object] }
        $rowsByProduct[$productKey].Add([pscustomobject]@{ Pos = [int]$f[1]; Cid = [int]$f[2]; Ptp = [int]$f[3]; Pct = [int]$f[4]; Ctp = [int]$f[5]; Cct = [int]$f[6]; Explicit = ($f[7] -eq '1'); Color = ($f[8] -eq '1') })
    }
    # Stesso tipo come ProductBundleRules.IsSameType: stesso articolo, tipologie uguali, o stessa categoria se una tipologia manca.
    function Test-SameType($r, [int]$productId) {
        if ($r.Cid -eq $productId) { return $true }
        if ($r.Ptp -gt 0 -and $r.Ctp -gt 0) { return ($r.Ptp -eq $r.Ctp) }
        return ($r.Pct -gt 0 -and $r.Cct -eq $r.Pct)
    }
    foreach ($id in $groups.Keys) {
        $cards = @($groups[$id])
        $rows = @(); if ($rowsByProduct.ContainsKey([int]$id)) { $rows = $rowsByProduct[[int]$id].ToArray() }   # PowerShell 5.1: @() su una List[object] di oggetti da errore
        $wrong = @($rows | Where-Object { -not $_.Explicit -and (Test-SameType $_ $id) -and -not $_.Color } | ForEach-Object { $_.Cid })
        Check ($cards.Count -ge 1 -and $cards[0] -eq $id -and $rows.Count -eq ($cards.Count - 1) -and $wrong.Count -eq 0) ("L08 $id gruppo [" + ($cards -join ',') + '] prima il prodotto, nessun automatico dello stesso tipo ' + ($wrong -join ','))
        $firstAuto = -1; $lateExplicit = $false
        foreach ($r in $rows) { if (-not $r.Explicit -and $firstAuto -lt 0) { $firstAuto = $r.Pos }; if ($r.Explicit -and $firstAuto -ge 0) { $lateExplicit = $true } }
        Check (-not $lateExplicit) ("L09 $id abbinamenti scritti nel gestionale prima degli automatici")
    }
    $series = @(); if ($rowsByProduct.ContainsKey($SeriesProductId)) { $series = @($rowsByProduct[$SeriesProductId].ToArray() | Where-Object { -not $_.Explicit -and (Test-SameType $_ $SeriesProductId) -and $_.Color }) }
    Check ($series.Count -ge 1) ("L10 $SeriesProductId altri colori della stessa serie nel gruppo: " + (@($series | ForEach-Object { $_.Cid }) -join ','))
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'PDP_BUNDLE_TOTAL_PASS'
