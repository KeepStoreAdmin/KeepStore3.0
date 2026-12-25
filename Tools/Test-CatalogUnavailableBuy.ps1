[CmdletBinding()]
param(
    # Prova nel browser sul sito del LAB (carrello anonimo di prova, svuotato alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    [string]$CatalogQuery = 'articoli.aspx?q=cavo%20flat',
    [int]$RecentUnavailableArticleId = 12229
)

# CATALOG-UNAVAILABLE-BUY-1A - catalogo senza "Acquista" attivo sulle schede non disponibili (05/12/2026).
# La scheda non e acquistabile solo se la riga porta giacenza e impegnato della stessa identita aggiunta dal carrello
# (StockIdentityExact) e il netto e sotto 1 pezzo (lo stesso calcolo del carrello). Allora i due pulsanti della scheda,
# i due dei "Visti di recente" e il pulsante dell'anteprima rapida diventano "Non disponibile" senza invio; casella della
# selezione multipla, quantita e i pulsanti - e + generati sono disabilitati. Stile in ks-catalog-unavailable.css.
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser. Solo ASCII (PS 5.1).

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

$ver = '20261205-catalog-unavailable-1a'
$prodVer = '20261225-hidden-prices-1a'
$files = @{
    vb = 'articoli.aspx.vb'; aspx = 'articoli.aspx'; card = 'Public\ui\controls\ProductCard.ascx'; cardVb = 'Public\ui\controls\ProductCard.ascx.vb'
    prod = 'Public\assets\keepstore\js\keepstore-product.js'; flow = 'Public\assets\keepstore\js\catalog-product-flow.js'
    css = 'Public\assets\keepstore\css\ks-catalog-unavailable.css'; home = 'Default.aspx'; pdp = 'articolo.aspx'; compare = 'compare.aspx'
}
$src = @{}
foreach ($k in $files.Keys) { $src[$k] = Read-Repo $files[$k] }

function Test-Vb([string]$vb) {
    $rule = Get-Block $vb 'Protected Function CatalogPurchasable(ByVal dataItem As Object) As Boolean' 'End Function'
    $native = Get-Block $vb 'Protected Function CatalogNativeCartButtonAttributes(ByVal dataItem As Object) As String' 'End Function'
    $attrs = Get-Block $vb 'Private Function BuildCatalogActionDataAttributes(' 'End Function'
    $exact = 'IF(COALESCE(vsuperarticoli.TCid,0)>0 OR atc_default.DefaultTCid IS NULL,1,0) AS StockIdentityExact'
    $exactRecent = 'IF(COALESCE(v.TCid,0)>0 OR atc_default.DefaultTCid IS NULL,1,0) AS StockIdentityExact'
    return ($rule.Contains('UiData.HasColumn(dataItem, "StockIdentityExact")) Then Return True') -and
        $rule.Contains('If UiData.Int(dataItem, "StockIdentityExact") <> 1 Then Return True') -and
        $rule.Contains('Return OrderInventoryAvailabilityService.CalculateNetAvailableQuantity(giacenza, impegnata) >= 1D') -and
        -not $rule.Contains('IsAvailable') -and
        $vb.Contains($exact) -and $vb.Contains($exactRecent) -and $vb.Contains('recent.TCid,recent.StockIdentityExact,') -and
        $native.Contains('If Not CatalogPurchasable(dataItem) Then Return " disabled=""disabled"" aria-disabled=""true"""') -and
        $attrs.Contains('If Not CatalogPurchasable(dataItem) Then attrs.Append(" data-ks-purchasable=""0""")') -and
        $vb.Contains('model.Purchasable = CatalogPurchasable(dataItem)') -and $vb.Contains('card.Purchasable = model.Purchasable'))
}
function Test-Aspx([string]$aspx) {
    $recent = Get-Block $aspx '<asp:Repeater ID="rptCatalogRecentlyViewed"' '</asp:Repeater>'
    return (([regex]::Matches($recent, [regex]::Escape('class=''<%# CatalogBuyButtonClass(Container.DataItem, '))).Count -eq 2 -and
        $recent.Contains('<span class="tooltip"><%# CatalogBuyButtonLabel(Container.DataItem, "Aggiungi al carrello") %></span>') -and
        $recent.Contains('<span class="ks-home-buy-cta__text"><%# CatalogBuyButtonLabel(Container.DataItem, "Acquista") %></span>') -and
        $aspx.Contains('css/ks-catalog-unavailable.css") %>?v=' + $ver + '"') -and
        $aspx -match 'js/catalog-product-flow\.js"\) %>\?v=\d{8}-[a-z0-9-]+"' -and $aspx.Contains('js/keepstore-product.js") %>?v=' + $prodVer + '"'))
}
function Test-Card([string]$card, [string]$cardVb) {
    $compact = Get-Block $card '<% ElseIf RenderAddToCart AndAlso Not Purchasable Then %>' '<% ElseIf RenderAddToCart AndAlso ChooseVariant Then %>'
    $primary = Get-Block $card.Substring([Math]::Max(0, $card.IndexOf('<div class="card-product-btn">'))) '<% ElseIf RenderAddToCart AndAlso Not Purchasable Then %>' '<% ElseIf RenderAddToCart AndAlso ChooseVariant Then %>'
    $sync = Get-Block $cardVb 'Private Sub SyncLegacyServerControls()' 'End Sub'
    $ok = $true
    foreach ($b in @($compact, $primary)) {
        $ok = $ok -and $b.Contains('<button type="button"') -and $b.Contains('ks-card-buy-unavailable') -and $b.Contains('disabled="disabled"') -and
            $b.Contains('aria-disabled="true"') -and -not $b.Contains('form=') -and -not $b.Contains('name=') -and -not $b.Contains('value=') -and
            -not $b.Contains('data-ks-') -and $b.Contains('Non disponibile')
    }
    return ($ok -and $compact.Contains('aria-label="Non disponibile"') -and -not $primary.Contains('aria-label') -and
        $cardVb.Contains('Public Property Purchasable As Boolean = True') -and
        $sync.Contains('tbQuantita.Enabled = Purchasable') -and $sync.Contains('CheckBox_SelezioneMultipla.Enabled = Purchasable'))
}
function Test-Js([string]$prod, [string]$flow) {
    $state = Get-Block $prod 'function setCartButtonState(button, purchasable) {' "`n  }"
    $click = Get-Block $prod 'function initCardActionLinks() {' 'var asyncConfig'
    return ($prod.Contains("purchasable: link.getAttribute('data-ks-purchasable') !== '0'") -and
        $state.Contains('button.disabled = !purchasable;') -and $state.Contains("button.classList.toggle('ks-card-buy-unavailable', !purchasable);") -and
        $state.Contains("label.textContent = purchasable ? 'Aggiungi al carrello' : 'Non disponibile';") -and
        $state.Contains("button.removeAttribute('aria-disabled');") -and $state.Contains("button.removeAttribute('form');") -and
        $prod.Contains("setCartButtonState(button, item.purchasable !== false);`n    if (item.purchasable === false) return;") -and
        $click.Contains("if (cartLink && (cartLink.disabled || cartLink.getAttribute('aria-disabled') === 'true')) {") -and
        $flow.Contains("btnMinus.disabled = input.disabled;`n    btnPlus.disabled = input.disabled;") -and
        $flow.Contains("function setQty(delta) {`n      if (input.disabled) return;"))
}
function Test-Css([string]$css) {
    return ($css.Contains('html body #ksCatalogPage article.card-product button.ks-card-buy-unavailable.ks-compact-buy-cta:hover,') -and
        $css.Contains('html body #quickView #ksQuickViewCartLink.ks-card-buy-unavailable:hover') -and
        $css.Contains('cursor: not-allowed !important;') -and $css.Contains('html body #ksCatalogPage .ks-qty-wrap .ks-qty-btn:disabled'))
}

Check (Test-Vb $src.vb) 'S01 code-behind: regola netto >= 1 solo con identita esatta, due query, pulsanti nativi e attributo per l''anteprima'
Check (Test-Aspx $src.aspx) 'S02 catalogo: due pulsanti dei recenti, foglio di stile, versioni degli script'
Check (Test-Card $src.card $src.cardVb) 'S03 scheda: due pulsanti senza invio "Non disponibile", casella e quantita disabilitate'
Check (Test-Js $src.prod $src.flow) 'S04 script: anteprima riscritta a ogni apertura, guardia sui clic, - e + disabilitati'
Check (Test-Css $src.css) 'S05 stile: selettori piu specifici del tema e dell''accento'
foreach ($p in @('home', 'pdp', 'compare')) { Check ($src[$p].Contains('js/keepstore-product.js") %>?v=' + $prodVer + '"')) ('S06 versione di keepstore-product.js in ' + $files[$p]) }

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Vb (Mutate $src.vb 'CalculateNetAvailableQuantity(giacenza, impegnata) >= 1D' 'CalculateNetAvailableQuantity(giacenza, impegnata) > 0D' 'M01')) 'M01 soglia IsAvailable (netto > 0)'
    Detected (Test-Vb (Mutate $src.vb '        If UiData.Int(dataItem, "StockIdentityExact") <> 1 Then Return True' '' 'M02')) 'M02 StockIdentityExact ignorato'
    Detected (Test-Card $src.card (Mutate $src.cardVb 'CheckBox_SelezioneMultipla.Enabled = Purchasable' '' 'M03')) 'M03 casella della selezione multipla attiva'
    Detected (Test-Js (Mutate $src.prod 'button.disabled = !purchasable;' 'if (!purchasable) button.disabled = true;' 'M04') $src.flow) 'M04 anteprima non riabilitata'
    Detected (Test-Js $src.prod (Mutate $src.flow 'btnPlus.disabled = input.disabled;' '' 'M05')) 'M05 + generato attivo'
}

if ($Lab) {
    $before = $failures.Count
    foreach ($k in $files.Keys) {
        $path = Join-Path $LabSite $files[$k]
        $labText = if (Test-Path -LiteralPath $path) { [IO.File]::ReadAllText($path) -replace "`r`n", "`n" } else { '' }
        Check ($labText -eq $src[$k]) ('L00 LAB ' + $files[$k] + ' uguale al repository')
    }
    if ($failures.Count -gt $before) { throw ('LAB_NOT_SYNCED: ' + (($failures | Select-Object -Skip $before) -join '; ')) }

    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    function Mouse-At($b, [string]$expr, [string[]]$types) {
        $pos = [string](Invoke-KsJs $b ('(function(){var e=' + $expr + ';if(!e)return "";e.scrollIntoView({block:"center",behavior:"instant"});var r=e.getBoundingClientRect();return Math.round(r.left+r.width/2)+","+Math.round(r.top+r.height/2);})()'))
        if ($pos -eq '') { throw ('ELEMENT_NOT_FOUND: ' + $expr) }
        $xy = $pos.Split(',')
        foreach ($t in $types) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = [int]$xy[0]; y = [int]$xy[1]; button = 'left'; clickCount = 1 } }
    }
    function Click-At($b, [string]$expr) { Mouse-At $b $expr @('mouseMoved', 'mousePressed', 'mouseReleased') }
    function Open-Page($b, [string]$path) {
        $null = Invoke-KsCdp $b 'Page.bringToFront'
        Open-KsUrl $b ($BaseUrl + $path) | Out-Null; Start-Sleep -Milliseconds 2500
        $null = Invoke-KsJs $b "(function(){window.__ksMark=1;return 1})()"
    }
    function Wait-NewPage($b) {
        for ($i = 0; $i -lt 80; $i++) {
            Start-Sleep -Milliseconds 250
            try { if ([string](Invoke-KsJs $b "(window.__ksMark?'old':document.readyState)") -eq 'complete') { Start-Sleep -Milliseconds 800; return $true } } catch { }
        }
        return $false
    }
    function Clear-Cart($b) {
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null; Start-Sleep -Milliseconds 1500
        $null = Invoke-KsJs $b "(function(){var b=[].slice.call(document.querySelectorAll('button[name=ksCartAction]')).filter(function(x){return /Svuota/.test(x.textContent)})[0];if(b&&!b.disabled){b.click();return 1}return 0})()"
        Start-Sleep -Seconds 3
    }
    function Get-AxName($b, [string]$selector) {
        $null = Invoke-KsCdp $b 'Accessibility.enable' @{}
        $doc = Invoke-KsCdp $b 'DOM.getDocument' @{ depth = 0 }
        $node = Invoke-KsCdp $b 'DOM.querySelector' @{ nodeId = $doc['root']['nodeId']; selector = $selector }
        if (-not $node['nodeId']) { return '' }
        $ax = Invoke-KsCdp $b 'Accessibility.getPartialAXTree' @{ nodeId = $node['nodeId']; fetchRelatives = $false }
        foreach ($n in $ax['nodes']) {
            if ($n.ContainsKey('name') -and $n['name'].ContainsKey('value')) { return ([string]$n['role']['value']) + '|' + ([regex]::Replace([string]$n['name']['value'], '\s+', ' ').Trim()) }
        }
        return ''
    }
    # Schede della griglia (escluse quelle dei recenti), con lo stato letto dal testo della disponibilita.
    $cardsJs = "[].slice.call(document.querySelectorAll('#ksCatalogPage article.card-product')).filter(function(c){return !c.closest('#ksRecentlyViewedBlock')})"
    $unJs = "(" + $cardsJs + ".filter(function(c){return /Non disponibile/.test(c.textContent)}))"
    $okJs = "(" + $cardsJs + ".filter(function(c){return /(^|[^n] )Disponibile/.test(c.textContent.replace(/\s+/g,' '))&&!/Non disponibile|Pochi pezzi/.test(c.textContent)}))"
    $gridJs = "(function(){var un=$unJs,ok=$okJs,cards=$cardsJs;function st(c){var bs=[].slice.call(c.querySelectorAll('.js-ks-cart-link'));var k=c.querySelector('input[type=checkbox][name*=SelezioneMultipla]'),q=c.querySelector('input.ks-qty'),gb=[].slice.call(c.querySelectorAll('.ks-qty-wrap .ks-qty-btn'));" +
        "return {btn:bs.map(function(x){return (x.disabled?'d':'e')+(x.getAttribute('type')||'')+(x.hasAttribute('form')||x.hasAttribute('name')||x.hasAttribute('value')?'+f':'')+(x.classList.contains('ks-card-buy-unavailable')?'+u':'')+(x.getAttribute('aria-disabled')==='true'?'+a':'')}).join(','),box:k?(k.disabled?'d':'e'):'',qty:q?(q.disabled?'d':'e'):'',gen:gb.map(function(x){return x.disabled?'d':'e'}).join('')}}" +
        "return JSON.stringify({n:cards.length,un:un.map(st),ok:ok.map(st),purch:cards.filter(function(c){var l=c.querySelector('.js-ks-quickview');return l&&l.getAttribute('data-ks-purchasable')==='0'}).length})})()"
    $msgJs = "(function(){var c=document.getElementById('ksMiniCartCanvas');var t=[].slice.call(document.querySelectorAll('[role=status],[role=alert],.ks-cart-feedback-toast')).map(function(e){return e.textContent.replace(/\s+/g,' ').trim()}).filter(function(x){return /insufficiente|non (sono stati |e stato )?aggiunt|Prodotto non aggiunto|Aggiunt|aggiornat/i.test(x)});" +
        "var rows=[].slice.call(c?c.querySelectorAll('[data-ks-mini-quantity]'):[]).map(function(w){return w.getAttribute('data-ks-id')});return JSON.stringify({mark:!!window.__ksMark,path:location.pathname+location.search,msgs:t,rows:rows,drawer:!!(c&&c.classList.contains('show'))})})()"
    function Get-Msg($b) { return ([string](Invoke-KsJs $b $msgJs)) | ConvertFrom-Json }
    $qvJs = "(function(){var m=document.getElementById('ksQuickViewCartLink');var s=m?m.querySelector('span'):null;return JSON.stringify({d:m?m.disabled:null,a:m?(m.getAttribute('aria-disabled')||''):'',f:m?(m.getAttribute('form')||''):'',n:m?(m.getAttribute('name')||''):'',v:m?(m.getAttribute('value')||''):'',u:m?m.classList.contains('ks-card-buy-unavailable'):null,t:s?s.textContent.trim():''})})()"
    function Open-QuickView($b, [string]$listJs) {
        $null = Invoke-KsJs $b ("(function(){var m=document.getElementById('quickView');if(m&&m.classList.contains('show')&&window.bootstrap){bootstrap.Modal.getOrCreateInstance(m).hide()}var c=" + $listJs + "[0];var l=c&&c.querySelector('.js-ks-quickview');if(l){l.click();return 1}return 0})()")
        Start-Sleep -Milliseconds 1500
        return ([string](Invoke-KsJs $b $qvJs)) | ConvertFrom-Json
    }

    foreach ($size in @(@{ w = 1280; h = 900; m = $false }, @{ w = 390; h = 844; m = $true })) {
        $tag = [string]$size.w
        $b = if ($size.m) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $size.w -Height $size.h -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $size.w -Height $size.h }
        try {
            $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }
            Clear-Cart $b
            # La scheda dell'articolo non disponibile entra nei "Visti di recente".
            Open-Page $b ('articolo.aspx?id=' + $RecentUnavailableArticleId)
            Open-Page $b $CatalogQuery
            $g = ([string](Invoke-KsJs $b $gridJs)) | ConvertFrom-Json
            $unOk = @($g.un | Where-Object { $_.btn -ne 'dbutton+u+a,dbutton+u+a' }).Count -eq 0
            Check (@($g.un).Count -ge 1 -and $unOk -and $g.purch -eq @($g.un).Count) ('L01 ' + $tag + ' schede non disponibili con i due pulsanti senza invio (' + @($g.un).Count + ' su ' + $g.n + ': ' + (@($g.un | ForEach-Object { $_.btn }) -join ' ') + ')')
            Check (@($g.un | Where-Object { $_.box -ne 'd' -or $_.qty -ne 'd' -or ($_.gen -ne '' -and $_.gen -ne 'dd') }).Count -eq 0) ('L02 ' + $tag + ' casella, quantita, - e + disabilitati (' + (@($g.un | ForEach-Object { $_.box + $_.qty + $_.gen }) -join ' ') + ')')
            Check (@($g.ok).Count -ge 1 -and @($g.ok | Where-Object { $_.btn -ne 'esubmit+f,esubmit+f' -or $_.box -ne 'e' -or $_.qty -ne 'e' }).Count -eq 0) ('L03 ' + $tag + ' schede disponibili invariate (' + (@($g.ok | ForEach-Object { $_.btn + ' ' + $_.box + $_.qty }) -join ' | ') + ')')
            # Nome accessibile del pulsante visibile della prima scheda non disponibile.
            $null = Invoke-KsJs $b ("(function(){var c=" + $unJs + "[0];var x=[].slice.call(c.querySelectorAll('.js-ks-cart-link')).filter(function(e){return e.offsetParent})[0];document.querySelectorAll('[data-ks-probe]').forEach(function(e){e.removeAttribute('data-ks-probe')});if(x)x.setAttribute('data-ks-probe','1');return 1})()")
            $ax = Get-AxName $b '[data-ks-probe="1"]'
            Check ($ax -eq 'button|Non disponibile') ('L04 ' + $tag + ' nome accessibile (' + $ax + ')')
            $visible = "document.querySelector('[data-ks-probe=""1""]')"
            $bgBefore = [string](Invoke-KsJs $b ("getComputedStyle(" + $visible + ").backgroundColor"))
            Mouse-At $b $visible @('mouseMoved')
            Start-Sleep -Milliseconds 400
            $hover = [string](Invoke-KsJs $b ("(function(){var s=getComputedStyle(" + $visible + ");return s.backgroundColor+'|'+s.cursor})()"))
            Check ($hover -eq ($bgBefore + '|not-allowed')) ('L05 ' + $tag + ' nessun cambio al passaggio del mouse (' + $bgBefore + ' -> ' + $hover + ')')
            Click-At $b $visible
            Start-Sleep -Milliseconds 2500
            $m = Get-Msg $b
            Check ($m.mark -and @($m.msgs).Count -eq 0 -and @($m.rows).Count -eq 0 -and -not $m.drawer) ('L06 ' + $tag + ' clic vero: nessun messaggio, nessuna navigazione (' + $m.path + ' ' + (@($m.msgs) -join ' / ') + ')')
            # - e + generati della scheda non disponibile (se visibili): il valore non cambia.
            $gen = [string](Invoke-KsJs $b ("(function(){var c=" + $unJs + "[0];var p=c.querySelector('.ks-qty-wrap .ks-qty-plus'),q=c.querySelector('input.ks-qty');return (p&&p.offsetParent?'v':'h')+'|'+(q?q.value:'')})()"))
            if ($gen.StartsWith('v')) {
                Click-At $b ("(" + $unJs + "[0].querySelector('.ks-qty-wrap .ks-qty-plus'))")
                Start-Sleep -Milliseconds 400
                $after = [string](Invoke-KsJs $b ("(function(){var q=" + $unJs + "[0].querySelector('input.ks-qty');return 'v|'+(q?q.value:'')})()"))
                Check ($after -eq $gen) ('L07 ' + $tag + ' + generato senza effetto (' + $gen + ' -> ' + $after + ')')
            } else { Check ($gen -ne '') ('L07 ' + $tag + ' quantita della scheda presente (' + $gen + ')') }
            # Anteprima rapida: non disponibile -> disponibile -> non disponibile.
            $q1 = Open-QuickView $b $unJs
            Check ($q1.d -eq $true -and $q1.a -eq 'true' -and $q1.f -eq '' -and $q1.n -eq '' -and $q1.v -eq '' -and $q1.u -eq $true -and $q1.t -eq 'Non disponibile') ('L08 ' + $tag + ' anteprima di una non disponibile (' + ($q1 | ConvertTo-Json -Compress) + ')')
            Click-At $b "document.getElementById('ksQuickViewCartLink')"
            Start-Sleep -Milliseconds 2000
            $m = Get-Msg $b
            Check ($m.mark -and @($m.msgs).Count -eq 0 -and @($m.rows).Count -eq 0) ('L09 ' + $tag + ' clic vero nell''anteprima senza effetto (' + $m.path + ' ' + (@($m.msgs) -join ' / ') + ')')
            $q2 = Open-QuickView $b $okJs
            Check ($q2.d -eq $false -and $q2.a -eq '' -and $q2.f -eq 'ksNativeCartForm' -and $q2.n -eq 'ksCartAction' -and $q2.v -ne '' -and $q2.u -eq $false -and $q2.t -eq 'Aggiungi al carrello') ('L10 ' + $tag + ' anteprima di una disponibile riattivata (' + ($q2 | ConvertTo-Json -Compress) + ')')
            $q3 = Open-QuickView $b $unJs
            Check ($q3.d -eq $true -and $q3.f -eq '' -and $q3.t -eq 'Non disponibile') ('L11 ' + $tag + ' anteprima di nuovo non disponibile (' + ($q3 | ConvertTo-Json -Compress) + ')')
            $null = Invoke-KsJs $b "(function(){var m=document.getElementById('quickView');if(m&&window.bootstrap){bootstrap.Modal.getOrCreateInstance(m).hide()}return 1})()"
            Start-Sleep -Milliseconds 800
            # "Visti di recente" del catalogo.
            $rec = [string](Invoke-KsJs $b ("(function(){var r=[].slice.call(document.querySelectorAll('#ksRecentlyViewedBlock article.card-product')).filter(function(c){var l=c.querySelector('.js-ks-wishlist-link');return l&&l.getAttribute('data-ks-id')==='" + $RecentUnavailableArticleId + "'})[0];if(!r)return 'none';return [].slice.call(r.querySelectorAll('.js-ks-cart-link')).map(function(x){var t=x.querySelector('.tooltip,.ks-home-buy-cta__text');return (x.disabled?'d':'e')+(x.hasAttribute('form')||x.hasAttribute('name')?'+f':'')+(x.classList.contains('ks-card-buy-unavailable')?'+u':'')+'|'+x.getAttribute('aria-label')+'|'+(t?t.textContent.trim():'')}).join(',')})()"))
            Check ($rec -eq 'd+u|Non disponibile|Non disponibile,d+u|Non disponibile|Non disponibile') ('L12 ' + $tag + ' recenti: ' + $RecentUnavailableArticleId + ' disabilitato (' + $rec + ')')
            # Aggiunta asincrona di una scheda disponibile, su una pagina appena aperta (nessuna anteprima davanti).
            Open-Page $b $CatalogQuery
            $okId = [string](Invoke-KsJs $b ("(function(){var c=" + $okJs + "[0];var l=c.querySelector('.js-ks-quickview');window.__ksMark=1;return l?l.getAttribute('data-ks-id'):''})()"))
            Click-At $b ("[].slice.call(" + $okJs + "[0].querySelectorAll('.js-ks-cart-link')).filter(function(e){return e.offsetParent})[0]")
            Start-Sleep -Milliseconds 3500
            $m = Get-Msg $b
            Check ($m.mark -and @($m.rows) -contains $okId) ('L13 ' + $tag + ' aggiunta asincrona di una disponibile (' + $okId + ' in ' + (@($m.rows) -join ',') + ' ' + (@($m.msgs) -join ' / ') + ')')
            Clear-Cart $b
            # Selezione multipla con una sola scheda disponibile spuntata.
            Open-Page $b $CatalogQuery
            $selId = [string](Invoke-KsJs $b ("(function(){var c=" + $okJs + "[0];var k=c.querySelector('input[type=checkbox][name*=SelezioneMultipla]');k.checked=true;k.dispatchEvent(new Event('change',{bubbles:true}));var l=c.querySelector('.js-ks-quickview');var btn=document.getElementById('MainContent_btnAggiungiSelezionati');window.__ksMark=1;if(btn)btn.click();return l?l.getAttribute('data-ks-id'):''})()"))
            $ok = Wait-NewPage $b
            Start-Sleep -Milliseconds 1200
            $fb = [string](Invoke-KsJs $b "(function(){var f=document.querySelector('[id`$=lblMultiSelectFeedback]');return f?f.textContent.trim():''})()")
            $m = Get-Msg $b
            Check ($ok -and @($m.rows) -contains $selId -and -not ($fb -match 'non sono stati aggiunti')) ('L14 ' + $tag + ' "Aggiungi selezionati" con una disponibile riesce (' + $selId + ' in ' + (@($m.rows) -join ',') + ' "' + $fb + '")')
        } finally {
            try { Clear-Cart $b } catch { }
            Stop-KsBrowser $b
        }
    }
}

if ($failures.Count -gt 0) {
    Write-Output ('CATALOG_UNAVAILABLE_BUY_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    $failures | ForEach-Object { Write-Output (' - ' + $_) }
    exit 1
}
Write-Output ('CATALOG_UNAVAILABLE_BUY_PASS checks=' + $passes)
