[CmdletBinding()]
param(
    # Prova sul sito del LAB (https, 127.0.0.1, porta 18843): schede, totale, valore del pulsante e clic vero su "Acquista tutti".
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    # Articoli del LAB con l'articolo corrente non disponibile: la sezione non deve esserci (misura del 05/12/2026).
    [int[]]$AbsentIds = @(17189, 20206),
    # Articoli del LAB il cui gruppo conteneva articoli non disponibili (tranne 20033): la sezione resta, solo con articoli acquistabili.
    [int[]]$PresentIds = @(20863, 20871, 20132, 22020, 20899, 19299, 17565, 20033),
    # Articolo il cui gruppo conteneva un articolo non disponibile: "Acquista tutti" falliva sempre.
    [int]$ClickProductId = 20863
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

$sources = @(@('companionItems', 4), @('compatibleItems', 3), @('linkedItems', 3), @('manualRelated', 3), @('similarItems', 3))
# S01 code-behind: regola di acquistabilita, filtro su copie, corrente compreso, stessa lista per schede, totale e pulsante, totale arrotondato.
function Test-Code([string]$vb) {
    $bind = Get-Block $vb 'Private Sub BindBundleProducts(' 'End Sub'
    $inside = Get-Block $bind 'If IsBundlePurchasable(currentItem) Then' 'End If'
    $rule = Get-Block $vb 'Private Shared Function IsBundlePurchasable(it As RelatedItem, cartQuantity As Decimal) As Boolean' 'End Function'
    $entry = Get-Block $vb 'Private Function IsBundlePurchasable(it As RelatedItem) As Boolean' 'End Function'
    $cartQty = Get-Block $vb 'Private Shared Function BundleCartQuantity(it As RelatedItem) As Decimal' 'End Function'
    $filter = Get-Block $vb 'Private Function PurchasableBundleItems(source As List(Of RelatedItem)) As List(Of RelatedItem)' 'End Function'
    $total = Get-Block $vb 'Private Function FormatBundleTotal(' 'End Function'
    $resolved = Get-Block $vb 'Private Shared Function IsPromotionResolved(model As ProductPromotionDisplayModel) As Boolean' 'End Function'
    $current = Get-Block $vb 'Private Function BuildCurrentRelatedItem(row As DataRow) As RelatedItem' 'End Function'
    $append = Get-Block $vb 'Private Sub AppendRelated(' 'End Sub'
    $ok = ($bind -ne '' -and $inside -ne '' -and $rule -ne '' -and $entry -ne '' -and $cartQty -ne '' -and $filter -ne '' -and $total -ne '' -and
           $resolved -ne '' -and $current -ne '' -and $append -ne '' -and
           $rule.Contains('it.PriceValue.HasValue AndAlso it.PriceValue.Value > 0D AndAlso') -and
           $rule.Contains('it.PromotionResolved AndAlso') -and
           $rule.Contains('it.AvailableQty >= Decimal.Add(Math.Max(0D, cartQuantity), 1D)') -and
           $entry.Contains('Return IsBundlePurchasable(it, BundleCartQuantity(it))') -and
           $cartQty.Contains('CartStateSnapshotProvider.GetCurrent(HttpContext.Current).GetQuantity(it.Id, it.Tcid)') -and
           $filter.Contains('Dim result As New List(Of RelatedItem)()') -and $filter.Contains('If IsBundlePurchasable(it) Then result.Add(it)') -and
           $resolved.Contains('model.ResolutionState <> ProductPromotionDisplayResolutionState.TechnicalError') -and
           $inside.Contains('bundleItems.Add(currentItem)') -and
           $bind.Contains('rptBundle.DataSource = bundleItems') -and
           $bind.Contains('phBundleSection.Visible = (bundleItems.Count > 1)') -and
           $bind.Contains('litBundleTotal.Text = Server.HtmlEncode(FormatBundleTotal(bundleItems))') -and
           $bind.Contains('StoreBundleCartItems(bundleItems)') -and
           $total.Contains('total += CartPriceRevalidationHelper.RoundCurrency(it.PriceValue.Value)'))
    foreach ($s in $sources) {
        if (-not $inside.Contains('AddUniqueRelatedItems(bundleItems, PurchasableBundleItems(' + $s[0] + '), ' + $s[1] + ')')) { $ok = $false }
    }
    # I due costruttori degli articoli: un solo modello delle offerte passato al prezzo, giacenza netta e stato delle offerte valorizzati.
    foreach ($pair in @(@($current, '.AvailableQty = availability.AvailableQty,', '.PromotionResolved = IsPromotionResolved(promotionModel),', 'ResolveEffectiveProductGross(row),' + "`n" + '                                                                promotionModel)'),
                        @($append, 'item.AvailableQty = availability.AvailableQty', 'item.PromotionResolved = IsPromotionResolved(promotionModel)', 'effectiveGross,' + "`n" + '                                                                        promotionModel)'))) {
        if (-not ($pair[0].Contains($pair[1]) -and $pair[0].Contains($pair[2]) -and $pair[0].Contains($pair[3]))) { $ok = $false }
    }
    return $ok
}

$vb = Read-Repo 'articolo.aspx.vb'
Check (Test-Code $vb) 'S01 gruppo di soli articoli acquistabili (corrente compreso), filtro su copie, stessa lista per schede, totale e pulsante'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Code (Mutate $vb 'it.PriceValue.HasValue AndAlso it.PriceValue.Value > 0D AndAlso' '' 'M01')) 'M01 articolo senza prezzo ammesso'
    Detected (Test-Code (Mutate $vb 'it.AvailableQty >= Decimal.Add(Math.Max(0D, cartQuantity), 1D)' 'it.AvailableQty > 0D' 'M02')) 'M02 giacenza > 0 invece di un pezzo in piu di quelli nel carrello'
    Detected (Test-Code (Mutate $vb 'If IsBundlePurchasable(currentItem) Then' 'If currentItem IsNot Nothing Then' 'M03')) 'M03 corrente non acquistabile nel gruppo'
    Detected (Test-Code (Mutate $vb 'AddUniqueRelatedItems(bundleItems, PurchasableBundleItems(similarItems), 3)' 'AddUniqueRelatedItems(bundleItems, similarItems, 3)' 'M04')) 'M04 una fonte senza filtro'
    Detected (Test-Code (Mutate $vb 'total += CartPriceRevalidationHelper.RoundCurrency(it.PriceValue.Value)' 'total += it.PriceValue.Value' 'M05')) 'M05 totale su prezzi grezzi'
    Detected (Test-Code (Mutate $vb '               it.PromotionResolved AndAlso' '' 'M06')) 'M06 offerte in errore ammesse'
    Detected (Test-Code (Mutate $vb 'litBundleTotal.Text = Server.HtmlEncode(FormatBundleTotal(bundleItems))' 'litBundleTotal.Text = Server.HtmlEncode(FormatBundleTotal(similarItems))' 'M07')) 'M07 totale su una lista diversa dal pulsante'
    Detected (Test-Code (Mutate $vb '                item.AvailableQty = availability.AvailableQty' '' 'M08')) 'M08 giacenza dei correlati non valorizzata'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    # Il LAB e indietro sulla stable (registro, LAB-SITE-SYNC-1A): nel suo App_Code manca KeepStoreTikTokPixel. Si copia la pagina
    # del repository riportando la sola riga di TIKTOK-PIXEL-1A alla forma del LAB, e alla fine si rimette il file del LAB.
    $labVb = Join-Path $LabSite 'articolo.aspx.vb'
    $backup = [IO.File]::ReadAllBytes($labVb)
    $repoVb = [IO.File]::ReadAllText((Join-Path $repoRoot 'articolo.aspx.vb'))
    if (-not (Test-Path -LiteralPath (Join-Path $LabSite 'App_Code\KeepStoreTikTokPixel.vb'))) {
        $repoVb = $repoVb.Replace('If Not KeepStoreMetaPixel.IsEnabled() AndAlso Not KeepStoreTikTokPixel.IsEnabled() Then Return', 'If Not KeepStoreMetaPixel.IsEnabled() Then Return')
        if ($repoVb.Contains('KeepStoreTikTokPixel')) { throw 'LAB_ADAPT_FAILED' }
    }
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
    try {
        [IO.File]::WriteAllText($labVb, $repoVb, (New-Object Text.UTF8Encoding($true)))
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
        try {
            Open-KsUrl $b ($BaseUrl + 'Default.aspx') 240 | Out-Null
            foreach ($id in $AbsentIds) {
                Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $id) 240 | Out-Null
                $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
                Check (-not $m.section -and -not $m.toc -and -not $m.btn) "L01 $id articolo corrente non disponibile: nessuna sezione, nessuna voce d'indice, nessun pulsante"
            }
            foreach ($id in $PresentIds) {
                Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $id) 240 | Out-Null
                $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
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
    } finally {
        [IO.File]::WriteAllBytes($labVb, $backup)
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'PDP_BUNDLE_TOTAL_PASS'
