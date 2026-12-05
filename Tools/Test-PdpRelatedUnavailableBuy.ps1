[CmdletBinding()]
param(
    # Prova nel browser sul sito del LAB (carrello anonimo di prova, svuotato alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    [int]$SimilarArticleId = 10704,
    [int]$RecentUnavailableArticleId = 12229,
    [int]$RecentHostArticleId = 19913
)

# PDP-RELATED-UNAVAILABLE-BUY-1A - scheda prodotto senza "Acquista" attivo sui riquadri non disponibili (05/12/2026).
# Le schede di Simili, Correlati e Visti di recente nascono in AppendRelated dalla stessa riga di vsuperarticoli: con TCid -1
# o positivo e netto sotto 1 pezzo (lo stesso calcolo del carrello) il pulsante del carrello diventa type=button disabilitato
# "Non disponibile" senza form/name/value e il link dell'anteprima rapida porta data-ks-purchasable='0'. Con TCid 0 resta il
# pulsante di sempre (il carrello usa -1). Stile in ks-pdp-unavailable.css.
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

$ver = '20261205-pdp-related-unavailable-1a'
$files = @{ vb = 'articolo.aspx.vb'; aspx = 'articolo.aspx'; css = 'Public\assets\keepstore\css\ks-pdp-unavailable.css' }
$src = @{}
foreach ($k in $files.Keys) { $src[$k] = Read-Repo $files[$k] }

function Test-Vb([string]$vb) {
    $rule = Get-Block $vb 'Private Shared Function RelatedCartUnavailable(ByVal tcid As Integer, ByVal availableQty As Decimal) As Boolean' 'End Function'
    $fin = Get-Block $vb 'Private Sub FinalizeRelatedItem(item As RelatedItem)' 'End Sub'
    $disabled = "`"type='button' disabled='disabled' aria-disabled='true'`","
    return ($rule.Contains('Return (tcid = -1 OrElse tcid > 0) AndAlso availableQty < 1D') -and
        $fin.Contains('Dim cartUnavailable As Boolean = RelatedCartUnavailable(item.Tcid, item.AvailableQty)') -and
        $fin.Contains('item.QuickNativeCartAttributes = If(cartUnavailable,') -and $fin.Contains($disabled) -and
        $fin.Contains("`"type='submit' `" & BuildNativeCartButtonAttributes(item.Id, item.Tcid, item.AddToCartUrl))") -and
        $fin.Contains('If(cartUnavailable, " ks-card-buy-unavailable", "")') -and
        $fin.Contains('item.CartButtonLabel = If(cartUnavailable, "Non disponibile", "Acquista: aggiungi al carrello")') -and
        $fin.Contains('item.CartButtonTooltip = If(cartUnavailable, "Non disponibile", "Acquista")') -and
        $fin.Contains("If cartUnavailable Then item.QuickViewAttrs &= `" data-ks-purchasable='0'`"") -and
        $fin.IndexOf('data-ks-purchasable') -lt $fin.IndexOf('item.CompareAttrs = item.QuickViewAttrs') -and
        -not $fin.Contains('IsAvailable'))
}
function Test-Aspx([string]$aspx) {
    $button = '<button <%# Eval("QuickNativeCartAttributes") %> class=''<%# Eval("CartButtonClass") %>'' aria-label=''<%# Eval("CartButtonLabel") %>'' title=''<%# Eval("CartButtonLabel") %>''>'
    $tooltip = '<span class="tooltip"><%# Eval("CartButtonTooltip") %></span>'
    $ok = $true
    foreach ($rep in @('rptSimilar', 'rptRelated', 'rptRecentlyViewed')) {
        $block = Get-Block $aspx ('<asp:Repeater ID="' + $rep + '"') '</asp:Repeater>'
        $ok = $ok -and $block.Contains($button) -and $block.Contains($tooltip) -and -not $block.Contains('QuickNativeCartAttributes") %> class="box-icon')
    }
    return ($ok -and -not $aspx.Contains('<button type="submit" <%# Eval("QuickNativeCartAttributes") %>') -and
        $aspx.Contains('css/ks-pdp-unavailable.css") %>?v=' + $ver + '"'))
}
function Test-Css([string]$css) {
    return ($css.Contains('html body .ks-product-list-section .ks-card-secondary-actions .ks-pdp-cart-action button.box-icon.ks-card-buy-unavailable:hover,') -and
        $css.Contains('html body #quickView #ksQuickViewCartLink.ks-card-buy-unavailable:hover,') -and
        $css.Contains('html body #quickView #ksQuickViewCartLink.ks-card-buy-unavailable * {') -and
        $css.Contains('cursor: not-allowed !important;'))
}

Check (Test-Vb $src.vb) 'S01 code-behind: regola netto < 1 con TCid -1 o positivo, attributi senza invio, testi e anteprima'
Check (Test-Aspx $src.aspx) 'S02 scheda prodotto: i tre riquadri con attributi, classe, nome e tooltip dinamici; versione del foglio di stile'
Check (Test-Css $src.css) 'S03 stile: riquadri e anteprima piu specifici dell''hover di product-ui.css'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Vb (Mutate $src.vb 'AndAlso availableQty < 1D' 'AndAlso availableQty <= 0D' 'M01')) 'M01 soglia IsAvailable (netto > 0)'
    Detected (Test-Vb (Mutate $src.vb 'Return (tcid = -1 OrElse tcid > 0) AndAlso availableQty < 1D' 'Return availableQty < 1D' 'M02')) 'M02 guardia TCid tolta'
    $m3 = $src.aspx
    $i3 = $m3.IndexOf('<asp:Repeater ID="rptRelated"')
    $m3 = $m3.Substring(0, $i3) + (Mutate $m3.Substring($i3) 'class=''<%# Eval("CartButtonClass") %>''' 'class="box-icon add-to-cart btn-icon-action hover-tooltip js-ks-cart-link"' 'M03')
    Detected (Test-Aspx $m3) 'M03 Correlati con la classe fissa'
    Detected (Test-Vb (Mutate $src.vb "If cartUnavailable Then item.QuickViewAttrs &= `" data-ks-purchasable='0'`"" '' 'M04')) 'M04 anteprima senza data-ks-purchasable'
    Detected (Test-Vb (Mutate $src.vb "`"type='button' disabled='disabled' aria-disabled='true'`"," "`"type='button' disabled='disabled' aria-disabled='true' form='ksNativeCartForm'`"," 'M05')) 'M05 form nel ramo disabilitato'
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
        $pos = [string](Invoke-KsJs $b ('(function(){var e=' + $expr + ';if(!e)return "";e.scrollIntoView({block:"center",behavior:"instant"});var r=e.getBoundingClientRect();var x=Math.round(r.left+r.width/2),y=Math.round(r.top+r.height/2);var h=document.elementFromPoint(x,y);return (h&&(h===e||e.contains(h))?"1":"0")+","+x+","+y;})()'))
        if ($pos -eq '') { throw ('ELEMENT_NOT_FOUND: ' + $expr) }
        $xy = $pos.Split(',')
        if ($xy[0] -ne '1') { throw ('ELEMENT_COVERED: ' + $expr) }
        foreach ($t in $types) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = [int]$xy[1]; y = [int]$xy[2]; button = 'left'; clickCount = 1 } }
    }
    function Click-At($b, [string]$expr) { Mouse-At $b $expr @('mouseMoved', 'mousePressed', 'mouseReleased') }
    function Open-Page($b, [string]$path) {
        $null = Invoke-KsCdp $b 'Page.bringToFront'
        Open-KsUrl $b ($BaseUrl + $path) | Out-Null; Start-Sleep -Milliseconds 2500
        $null = Invoke-KsJs $b "(function(){window.__ksMark=1;return 1})()"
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
    # Schede di una sezione: non disponibili e disponibili lette dal testo della disponibilita.
    function Cards-Js([string]$section) { return "[].slice.call(document.querySelectorAll('#" + $section + " .card-product'))" }
    function Un-Js([string]$section) { return "(" + (Cards-Js $section) + ".filter(function(c){return /Non disponibile/.test(c.textContent)}))" }
    function Ok-Js([string]$section) { return "(" + (Cards-Js $section) + ".filter(function(c){return !/Non disponibile/.test(c.textContent)}))" }
    $stJs = "function st(c){var x=c.querySelector('.js-ks-cart-link'),t=x?x.querySelector('.tooltip'):null,l=c.querySelector('.js-ks-quickview');return x?((x.disabled?'d':'e')+(x.getAttribute('type')||'')+(x.hasAttribute('form')||x.hasAttribute('name')||x.hasAttribute('value')?'+f':'')+(x.classList.contains('ks-card-buy-unavailable')?'+u':'')+(x.getAttribute('aria-disabled')==='true'?'+a':'')+(l&&l.getAttribute('data-ks-purchasable')==='0'?'+p':'')+'|'+x.getAttribute('aria-label')+'|'+(t?t.textContent.trim():'')):'none'}"
    function Section-State($b, [string]$section) {
        $js = "(function(){" + $stJs + ";return JSON.stringify({n:" + (Cards-Js $section) + ".length,un:" + (Un-Js $section) + ".map(st),ok:" + (Ok-Js $section) + ".map(st)})})()"
        return ([string](Invoke-KsJs $b $js)) | ConvertFrom-Json
    }
    $unState = 'dbutton+u+a+p|Non disponibile|Non disponibile'
    $okState = 'esubmit+f|Acquista: aggiungi al carrello|Acquista'
    # Primo elemento di una lista con il pulsante del carrello interamente nella finestra (le schede sono in uno swiper).
    function Visible-Js([string]$listJs) { return "(" + $listJs + ".map(function(c){return c.querySelector('.js-ks-cart-link')}).filter(function(x){if(!x)return false;x.scrollIntoView({block:'center',behavior:'instant'});var r=x.getBoundingClientRect();return r.width>0&&r.left>=0&&r.right<=innerWidth})[0])" }
    $msgJs = "(function(){var c=document.getElementById('ksMiniCartCanvas');var t=[].slice.call(document.querySelectorAll('[role=status],[role=alert],.ks-cart-feedback-toast')).map(function(e){return e.textContent.replace(/\s+/g,' ').trim()}).filter(function(x){return /insufficiente|non (sono stati |e stato )?aggiunt|Prodotto non aggiunto|Aggiunt|aggiornat/i.test(x)});" +
        "var rows=[].slice.call(c?c.querySelectorAll('[data-ks-mini-quantity]'):[]).map(function(w){return w.getAttribute('data-ks-id')});return JSON.stringify({mark:!!window.__ksMark,path:location.pathname+location.search,msgs:t,rows:rows})})()"
    function Get-Msg($b) { return ([string](Invoke-KsJs $b $msgJs)) | ConvertFrom-Json }
    $qvJs = "(function(){var m=document.getElementById('ksQuickViewCartLink');var s=m?m.querySelector('span'):null;return JSON.stringify({d:m?m.disabled:null,a:m?(m.getAttribute('aria-disabled')||''):'',f:m?(m.getAttribute('form')||''):'',n:m?(m.getAttribute('name')||''):'',v:m?(m.getAttribute('value')||''):'',u:m?m.classList.contains('ks-card-buy-unavailable'):null,t:s?s.textContent.trim():'',bg:m?getComputedStyle(m).backgroundColor:''})})()"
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
            Open-Page $b ('articolo.aspx?id=' + $SimilarArticleId)
            $s = Section-State $b 'prd-similar'
            Check (@($s.un).Count -ge 1 -and @($s.un | Where-Object { $_ -ne $unState }).Count -eq 0) ('L01 ' + $tag + ' Simili: schede non disponibili senza invio (' + @($s.un).Count + ' su ' + $s.n + ': ' + ((@($s.un) | Select-Object -Unique) -join ' / ') + ')')
            Check (@($s.ok).Count -ge 1 -and @($s.ok | Where-Object { $_ -ne $okState }).Count -eq 0) ('L02 ' + $tag + ' Simili: schede disponibili invariate (' + ((@($s.ok) | Select-Object -Unique) -join ' / ') + ')')
            $r = Section-State $b 'prd-related'
            Check (@($r.ok | Where-Object { $_ -ne $okState }).Count -eq 0 -and @($r.un | Where-Object { $_ -ne $unState }).Count -eq 0) ('L03 ' + $tag + ' Correlati coerenti con la regola (' + @($r.un).Count + ' non disponibili su ' + $r.n + ')')
            # Pulsante visibile di una scheda non disponibile dei Simili: nome, stile, clic vero.
            $null = Invoke-KsJs $b ("(function(){var x=" + (Visible-Js (Un-Js 'prd-similar')) + ";document.querySelectorAll('[data-ks-probe]').forEach(function(e){e.removeAttribute('data-ks-probe')});if(x)x.setAttribute('data-ks-probe','1');return x?1:0})()")
            $ax = Get-AxName $b '[data-ks-probe="1"]'
            Check ($ax -eq 'button|Non disponibile') ('L04 ' + $tag + ' nome accessibile (' + $ax + ')')
            $probe = "document.querySelector('[data-ks-probe=""1""]')"
            $bgBefore = [string](Invoke-KsJs $b ("getComputedStyle(" + $probe + ").backgroundColor"))
            Mouse-At $b $probe @('mouseMoved')
            Start-Sleep -Milliseconds 400
            $hover = [string](Invoke-KsJs $b ("(function(){var s=getComputedStyle(" + $probe + ");return s.backgroundColor+'|'+s.cursor})()"))
            Check ($bgBefore -eq 'rgb(233, 236, 239)' -and $hover -eq ($bgBefore + '|not-allowed')) ('L05 ' + $tag + ' grigio e nessun cambio al passaggio del mouse (' + $bgBefore + ' -> ' + $hover + ')')
            Click-At $b $probe
            Start-Sleep -Milliseconds 2500
            $m = Get-Msg $b
            Check ($m.mark -and @($m.msgs).Count -eq 0 -and @($m.rows).Count -eq 0) ('L06 ' + $tag + ' clic vero: nessun messaggio, nessuna navigazione, carrello vuoto (' + $m.path + ' ' + (@($m.msgs) -join ' / ') + ')')
            # Anteprima rapida: non disponibile -> disponibile -> non disponibile.
            $q1 = Open-QuickView $b (Un-Js 'prd-similar')
            Check ($q1.d -eq $true -and $q1.a -eq 'true' -and $q1.f -eq '' -and $q1.n -eq '' -and $q1.v -eq '' -and $q1.u -eq $true -and $q1.t -eq 'Non disponibile' -and $q1.bg -eq 'rgb(233, 236, 239)') ('L07 ' + $tag + ' anteprima di una non disponibile (' + ($q1 | ConvertTo-Json -Compress) + ')')
            $q2 = Open-QuickView $b (Ok-Js 'prd-similar')
            Check ($q2.d -eq $false -and $q2.a -eq '' -and $q2.f -eq 'ksNativeCartForm' -and $q2.n -eq 'ksCartAction' -and $q2.v -ne '' -and $q2.u -eq $false -and $q2.t -eq 'Aggiungi al carrello') ('L08 ' + $tag + ' anteprima di una disponibile riattivata (' + ($q2 | ConvertTo-Json -Compress) + ')')
            $q3 = Open-QuickView $b (Un-Js 'prd-similar')
            Check ($q3.d -eq $true -and $q3.f -eq '' -and $q3.t -eq 'Non disponibile') ('L09 ' + $tag + ' anteprima di nuovo non disponibile (' + ($q3 | ConvertTo-Json -Compress) + ')')
            # Aggiunta di una scheda disponibile (Correlati), su una pagina appena aperta.
            Open-Page $b ('articolo.aspx?id=' + $SimilarArticleId)
            $okId = [string](Invoke-KsJs $b ("(function(){var x=" + (Visible-Js (Ok-Js 'prd-related')) + ";document.querySelectorAll('[data-ks-probe]').forEach(function(e){e.removeAttribute('data-ks-probe')});if(!x)return '';x.setAttribute('data-ks-probe','1');var l=x.closest('.card-product').querySelector('.js-ks-quickview');return l?l.getAttribute('data-ks-id'):''})()"))
            Click-At $b $probe
            Start-Sleep -Milliseconds 3500
            $m = Get-Msg $b
            Check ($okId -ne '' -and @($m.rows) -contains $okId) ('L10 ' + $tag + ' aggiunta di una disponibile riuscita (' + $okId + ' in ' + (@($m.rows) -join ',') + ' ' + (@($m.msgs) -join ' / ') + ')')
            Clear-Cart $b
            # "Visti di recente": l'articolo non disponibile aperto prima compare nella scheda di un altro.
            Open-Page $b ('articolo.aspx?id=' + $RecentUnavailableArticleId)
            Open-Page $b ('articolo.aspx?id=' + $RecentHostArticleId)
            $rec = [string](Invoke-KsJs $b ("(function(){" + $stJs + ";var c=" + (Cards-Js 'prd-recent') + ".filter(function(c){var l=c.querySelector('.js-ks-quickview');return l&&l.getAttribute('data-ks-id')==='" + $RecentUnavailableArticleId + "'})[0];return c?st(c):'absent'})()"))
            Check ($rec -eq $unState) ('L11 ' + $tag + ' recenti: ' + $RecentUnavailableArticleId + ' disabilitato (' + $rec + ')')
        } finally {
            try { Clear-Cart $b } catch { }
            Stop-KsBrowser $b
        }
    }
}

if ($failures.Count -gt 0) {
    Write-Output ('PDP_RELATED_UNAVAILABLE_BUY_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    $failures | ForEach-Object { Write-Output (' - ' + $_) }
    exit 1
}
Write-Output ('PDP_RELATED_UNAVAILABLE_BUY_PASS checks=' + $passes)
