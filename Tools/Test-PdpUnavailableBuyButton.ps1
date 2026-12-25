[CmdletBinding()]
param(
    # Prova nel browser sul sito del LAB (carrello anonimo di prova, svuotato alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    [int]$UnavailableArticleId = 12229,
    [int]$AvailableArticleId = 13473
)

# UNAVAILABLE-BUY-BUTTON-1A - scheda prodotto di un articolo non disponibile senza "Acquista" attivo (05/12/2026).
# Con giacenza netta sotto 1 pezzo (la stessa del carrello, che rifiuta ogni aumento oltre il netto) la scheda rende un
# pulsante disabilitato "Non disponibile" (type=button, senza form/name/value, stesso id: la barra del telefono si nasconde
# da sola), toglie data-ks-qty ai pulsanti della quantita e disabilita il campo a ogni richiesta (Page_PreRender).
# Senza modello (postback senza caricamento) resta il pulsante di sempre. Stile in ks-pdp-unavailable.css.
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

$unavailableButton = "<% If PdpBuyUnavailable Then %>`n" +
    "                                            <button type=`"button`" id=`"MainContent_btnAddToCart`" class=`"tf-btn ks-pdp-buy-unavailable`" disabled=`"disabled`" aria-disabled=`"true`">`n" +
    "                                                <span>Non disponibile</span>`n" +
    "                                            </button>`n" +
    "                                            <% Else %>`n" +
    "                                            <button type=`"submit`" id=`"MainContent_btnAddToCart`" <%= PdpMainNativeCartAttributes %>"

function Test-Aspx([string]$aspx) {
    # TAGLIE-COLORI-SITO-1A: ramo in mezzo per la variante da scegliere, un collegamento al menu senza invio; il resto come prima.
    $choose = Get-Block $aspx "                                            <% ElseIf PdpChoosePending Then %>`n" "</a>`n"
    if ($choose -eq '' -or $choose.Contains('form=') -or $choose.Contains('name=') -or $choose.Contains('<button')) { return $false }
    $aspx = $aspx.Replace($choose, '')
    # SITE-HIDDEN-PRICES-1A: ramo davanti per chi non puo ancora vedere i prezzi, un collegamento all'accesso senza invio.
    $login = Get-Block $aspx ('<% If PdpPricesReserved Then %>' + "`n                                            " + '<a href="<%= PdpLoginUrl %>"') '<% ElseIf PdpBuyUnavailable Then %>'
    if ($login -eq '' -or $login.Contains('form=') -or $login.Contains('name=') -or $login.Contains('<button')) { return $false }
    $aspx = $aspx.Replace($login, '<% If PdpBuyUnavailable Then %>')
    $box = Get-Block $aspx '<div class="product-box-btn">' '<% End If %>'
    $quantity = Get-Block $aspx '<div class="wg-quantity">' '</div>'
    $disabledBranch = Get-Block $box '<% If PdpBuyUnavailable Then %>' '<% Else %>'
    return ($box.Contains($unavailableButton) -and
        -not $disabledBranch.Contains('form=') -and -not $disabledBranch.Contains('name=') -and -not $disabledBranch.Contains('value=') -and
        -not $disabledBranch.Contains('js-ks-cart-context') -and -not $disabledBranch.Contains('text-white') -and
        -not $disabledBranch.Contains('aria-label') -and
        $quantity.Contains('<button class="btn-quantity btn-decrease" type="button" <%= PdpQtyButtonAttributes("minus") %> aria-label=') -and
        $quantity.Contains('<button class="btn-quantity btn-increase" type="button" <%= PdpQtyButtonAttributes("plus") %> aria-label=') -and
        -not $quantity.Contains('data-ks-qty=') -and
        $aspx.Contains('<link rel="stylesheet" href="<%= ThemeManager.Asset("css/ks-pdp-unavailable.css") %>?v=20261205-pdp-related-unavailable-1a" />'))
}
function Test-Vb([string]$vb) {
    $prop = Get-Block $vb 'Protected ReadOnly Property PdpBuyUnavailable As Boolean' 'End Property'
    $qty = Get-Block $vb 'Protected Function PdpQtyButtonAttributes(' 'End Function'
    $pre = Get-Block $vb 'Protected Sub Page_PreRender(' 'End Sub'
    return ($prop.Contains('Return _pdpStructuredAvailability IsNot Nothing AndAlso _pdpStructuredAvailability.AvailableQty < 1D') -and
        $qty.Contains("If PdpBuyUnavailable Then Return `"disabled='disabled' aria-disabled='true'`"") -and
        $qty.Contains("Return `"data-ks-qty='`" & If(mode = `"minus`", `"minus`", `"plus`") & `"'`"") -and
        $pre.Contains('Handles Me.PreRender') -and $pre.Contains('txtQty.Enabled = Not PdpBuyUnavailable'))
}
function Test-Css([string]$css) {
    return ($css.Contains('.product-box-btn .tf-btn.ks-pdp-buy-unavailable:hover') -and $css.Contains('cursor: not-allowed;') -and
        $css.Contains('.product-quantity .btn-quantity:disabled'))
}

$aspx = Read-Repo 'articolo.aspx'
$vb = Read-Repo 'articolo.aspx.vb'
$css = Read-Repo 'Public\assets\keepstore\css\ks-pdp-unavailable.css'
Check (Test-Aspx $aspx) 'S01 scheda: ramo disabilitato senza invio, nome dal testo visibile, quantita senza data-ks-qty, foglio di stile'
Check (Test-Vb $vb) 'S02 code-behind: netto < 1 solo con modello, attributi di - e +, campo quantita assegnato a ogni richiesta'
Check (Test-Css $css) 'S03 stile: nessun hover, cursore non consentito, - e + disabilitati'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Vb (Mutate $vb '.AvailableQty < 1D' '.AvailableQty >= 1D' 'M01')) 'M01 condizione invertita'
    Detected (Test-Aspx (Mutate $aspx 'class="tf-btn ks-pdp-buy-unavailable" disabled="disabled"' 'class="tf-btn ks-pdp-buy-unavailable" form="ksNativeCartForm" disabled="disabled"' 'M02')) 'M02 form nel ramo disabilitato'
    Detected (Test-Aspx (Mutate $aspx '<%= PdpQtyButtonAttributes("plus") %>' 'data-ks-qty="plus"' 'M03')) 'M03 data-ks-qty rimasto'
    Detected (Test-Vb (Mutate $vb 'txtQty.Enabled = Not PdpBuyUnavailable' '' 'M04')) 'M04 campo quantita non assegnato'
    Detected (Test-Vb (Mutate $vb '_pdpStructuredAvailability.AvailableQty < 1D' 'Not _pdpStructuredAvailability.IsAvailable' 'M05')) 'M05 soglia IsAvailable al posto di netto < 1'
    Detected (Test-Vb (Mutate $vb '_pdpStructuredAvailability IsNot Nothing AndAlso _pdpStructuredAvailability.AvailableQty' '_pdpStructuredAvailability Is Nothing OrElse _pdpStructuredAvailability.AvailableQty' 'M06')) 'M06 modello assente trattato come non disponibile'
}

if ($Lab) {
    $before = $failures.Count
    function Lab-Text([string]$relativePath) {
        $path = Join-Path $LabSite $relativePath
        if (-not (Test-Path -LiteralPath $path)) { return '' }
        return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
    }
    Check ((Lab-Text 'articolo.aspx') -eq $aspx) 'L00 LAB articolo.aspx uguale al repository'
    Check ((Lab-Text 'articolo.aspx.vb') -eq $vb) 'L00 LAB articolo.aspx.vb uguale al repository'
    Check ((Lab-Text 'Public\assets\keepstore\css\ks-pdp-unavailable.css') -eq $css) 'L00 LAB ks-pdp-unavailable.css uguale al repository'
    if ($failures.Count -gt $before) { throw ('LAB_NOT_SYNCED: ' + (($failures | Select-Object -Skip $before) -join '; ')) }

    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    function Mouse-At($b, [string]$selector, [string[]]$types) {
        $pos = [string](Invoke-KsJs $b ('(function(){var e=document.querySelector(' + (ConvertTo-Json $selector -Compress) + ');if(!e)return "";e.scrollIntoView({block:"center",behavior:"instant"});var r=e.getBoundingClientRect();return Math.round(r.left+r.width/2)+","+Math.round(r.top+r.height/2);})()'))
        if ($pos -eq '') { throw ('ELEMENT_NOT_FOUND: ' + $selector) }
        $xy = $pos.Split(',')
        foreach ($t in $types) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = [int]$xy[0]; y = [int]$xy[1]; button = 'left'; clickCount = 1 } }
    }
    function Click-At($b, [string]$selector) { Mouse-At $b $selector @('mouseMoved', 'mousePressed', 'mouseReleased') }
    function Open-Pdp($b, [string]$path) {
        $null = Invoke-KsCdp $b 'Page.bringToFront'
        Open-KsUrl $b ($BaseUrl + $path) | Out-Null; Start-Sleep -Milliseconds 1500
        $null = Invoke-KsJs $b "(function(){var st=document.createElement('style');st.textContent='.ks-pdp-buybar{animation:none!important}';document.head.appendChild(st);window.__ksMark=1;return 1})()"
    }
    function Wait-NewPage($b) {
        for ($i = 0; $i -lt 80; $i++) {
            Start-Sleep -Milliseconds 250
            try { if ([string](Invoke-KsJs $b "(window.__ksMark?'old':document.readyState)") -eq 'complete') { Start-Sleep -Milliseconds 800; return $true } } catch { }
        }
        return $false
    }
    $stateJs = "(function(){var m=document.getElementById('MainContent_btnAddToCart'),q=document.getElementById('MainContent_txtQty'),mi=document.querySelector('.product-quantity .btn-decrease'),pl=document.querySelector('.product-quantity .btn-increase'),bar=document.querySelector('.ks-pdp-buybar'),f=document.querySelector('[id`$=pnlPdpCartFailure]'),c=document.getElementById('ksMiniCartCanvas');" +
        "var rows=[].slice.call(c?c.querySelectorAll('[data-ks-mini-quantity]'):[]).map(function(w){return w.getAttribute('data-ks-id')+'|'+w.getAttribute('data-ks-tcid')});" +
        "return JSON.stringify({type:m?m.getAttribute('type'):'',disabled:m?m.disabled:null,aria:m?(m.getAttribute('aria-disabled')||''):'',form:m?(m.getAttribute('form')||''):'',name:m?(m.getAttribute('name')||''):'',value:m?(m.getAttribute('value')||''):'',cls:m?m.className:'',text:m?m.textContent.replace(/\s+/g,' ').trim():''," +
        "qty:q?q.value:'',qtyDisabled:q?q.disabled:null,minus:mi?((mi.disabled?'d':'e')+(mi.hasAttribute('data-ks-qty')?'q':'')):'',plus:pl?((pl.disabled?'d':'e')+(pl.hasAttribute('data-ks-qty')?'q':'')):''," +
        "bar:bar?(bar.hidden||getComputedStyle(bar).display==='none'?'hidden':'shown'):'none',failure:!!f,mark:!!window.__ksMark,path:location.pathname+location.search,rows:rows," +
        "bg:m?getComputedStyle(m).backgroundColor:'',cursor:m?getComputedStyle(m).cursor:''})})()"
    function Get-State($b) { return ([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json }
    function Get-AxName($b, [string]$selector) {
        $null = Invoke-KsCdp $b 'Accessibility.enable' @{}
        $doc = Invoke-KsCdp $b 'DOM.getDocument' @{ depth = 0 }
        $node = Invoke-KsCdp $b 'DOM.querySelector' @{ nodeId = $doc['root']['nodeId']; selector = $selector }
        $ax = Invoke-KsCdp $b 'Accessibility.getPartialAXTree' @{ nodeId = $node['nodeId']; fetchRelatives = $false }
        foreach ($n in $ax['nodes']) {
            if ($n.ContainsKey('name') -and $n['name'].ContainsKey('value')) { return ([string]$n['role']['value']) + '|' + ([regex]::Replace([string]$n['name']['value'], '\s+', ' ').Trim()) }
        }
        return ''
    }
    function Clear-Cart($b) {
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null; Start-Sleep -Milliseconds 1500
        $null = Invoke-KsJs $b "(function(){var b=[].slice.call(document.querySelectorAll('button[name=ksCartAction]')).filter(function(x){return /Svuota/.test(x.textContent)})[0];if(b&&!b.disabled){b.click();return 1}return 0})()"
        Start-Sleep -Seconds 3
    }

    foreach ($size in @(@{ w = 1280; h = 900; m = $false }, @{ w = 390; h = 844; m = $true })) {
        $tag = [string]$size.w
        $b = if ($size.m) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $size.w -Height $size.h -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $size.w -Height $size.h }
        try {
            $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }
            Clear-Cart $b
            # Articolo non disponibile.
            Open-Pdp $b ('articolo.aspx?id=' + $UnavailableArticleId)
            $s = Get-State $b
            Check ($s.type -eq 'button' -and $s.disabled -eq $true -and $s.aria -eq 'true' -and $s.form -eq '' -and $s.name -eq '' -and $s.value -eq '' -and
                $s.text -eq 'Non disponibile' -and -not ($s.cls -match 'js-ks-cart-context|text-white')) ('L01 ' + $tag + ' pulsante disabilitato senza invio (' + $s.type + ' ' + $s.disabled + ' "' + $s.text + '" ' + $s.cls + ')')
            Check ($s.qtyDisabled -eq $true -and $s.minus -eq 'd' -and $s.plus -eq 'd') ('L02 ' + $tag + ' quantita disabilitata (' + $s.qtyDisabled + ' ' + $s.minus + ' ' + $s.plus + ')')
            $ax = Get-AxName $b '#MainContent_btnAddToCart'
            Check ($ax -eq 'button|Non disponibile') ('L03 ' + $tag + ' nome accessibile (' + $ax + ')')
            $bgBefore = $s.bg
            Mouse-At $b '#MainContent_btnAddToCart' @('mouseMoved')
            Start-Sleep -Milliseconds 400
            $s = Get-State $b
            Check ($s.bg -eq $bgBefore -and $s.cursor -eq 'not-allowed') ('L04 ' + $tag + ' nessun cambio al passaggio del mouse (' + $bgBefore + ' -> ' + $s.bg + ' ' + $s.cursor + ')')
            Click-At $b '.product-quantity .btn-increase i'
            Start-Sleep -Milliseconds 400
            Click-At $b '#MainContent_btnAddToCart'
            Start-Sleep -Milliseconds 2000
            $s = Get-State $b
            Check ($s.mark -and $s.qty -eq '1' -and $s.path -eq ('/articolo.aspx?id=' + $UnavailableArticleId) -and -not $s.failure) ('L05 ' + $tag + ' clic veri su + e sul pulsante: nessun cambio, nessun invio (' + $s.qty + ' ' + $s.path + ' mark=' + $s.mark + ')')
            $null = Invoke-KsJs $b "(function(){window.scrollTo({top:2000,behavior:'instant'});window.dispatchEvent(new Event('scroll'));return 1})()"
            Start-Sleep -Milliseconds 900
            $s = Get-State $b
            Check ($s.bar -ne 'shown') ('L06 ' + $tag + ' barra in basso assente (' + $s.bar + ')')
            # Rifiuto arrivato dal catalogo: messaggio e pulsante disabilitato insieme.
            Open-Pdp $b ('articolo.aspx?id=' + $UnavailableArticleId + '&cartfeedback=not-added')
            $s = Get-State $b
            Check ($s.failure -and $s.disabled -eq $true -and $s.text -eq 'Non disponibile') ('L07 ' + $tag + ' rifiuto dal catalogo con pulsante disabilitato (' + $s.failure + ')')
            # Articolo disponibile: invariato.
            Open-Pdp $b ('articolo.aspx?id=' + $AvailableArticleId)
            $s = Get-State $b
            Check ($s.type -eq 'submit' -and $s.disabled -eq $false -and $s.form -eq 'ksNativeCartForm' -and $s.name -eq 'ksCartAction' -and $s.text -eq 'Acquista' -and
                $s.cls -match 'js-ks-cart-context' -and $s.qtyDisabled -eq $false -and $s.minus -eq 'eq' -and $s.plus -eq 'eq') ('L08 ' + $tag + ' articolo disponibile invariato (' + $s.type + ' "' + $s.text + '" ' + $s.minus + $s.plus + ')')
            Click-At $b '.product-quantity .btn-increase i'
            Start-Sleep -Milliseconds 400
            $s = Get-State $b
            Check ($s.qty -eq '2') ('L09 ' + $tag + ' + funziona sull''articolo disponibile (' + $s.qty + ')')
            $null = Invoke-KsJs $b "(function(){document.getElementById('MainContent_txtQty').value='1';window.__ksMark=1;return 1})()"
            Click-At $b '#MainContent_btnAddToCart'
            $ok = Wait-NewPage $b
            Start-Sleep -Milliseconds 1200
            $s = Get-State $b
            Check ($ok -and -not $s.failure -and @($s.rows) -contains ([string]$AvailableArticleId + '|-1')) ('L10 ' + $tag + ' aggiunta riuscita (' + $ok + ' ' + $s.path + ' ' + (@($s.rows) -join ',') + ')')
        } finally {
            try { Clear-Cart $b } catch { }
            Stop-KsBrowser $b
        }
    }
}

if ($failures.Count -gt 0) {
    Write-Output ('PDP_UNAVAILABLE_BUY_BUTTON_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    $failures | ForEach-Object { Write-Output (' - ' + $_) }
    exit 1
}
Write-Output ('PDP_UNAVAILABLE_BUY_BUTTON_PASS checks=' + $passes)
