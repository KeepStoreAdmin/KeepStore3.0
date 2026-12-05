[CmdletBinding()]
param(
    # Prova nel browser sul sito del LAB con il server vero del carrello (carrello anonimo di prova, svuotato alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$CatalogPath = 'articoli.aspx'
)

# SIDECART-QTY-STEPPER-1B - nel carrello laterale la quantita si cambia con "- N +" (05/12/2026).
# Un passo = un ciclo POST cart_add -> GET cart_state_async gia esistente (blocco semplice, nessuna coda); i pulsanti dei
# passi sono dentro il blocco; il numero scritto si salva solo con Invio o "Aggiorna" (visibile solo se il campo e
# diverso dal carrello), mai su change/blur; senza script restano campo + "Aggiorna" (submit nativo). "Rimuovi" e il link
# della foto dicono il prodotto. cart_add azzera gli id progressivi del cassetto dopo un cart-set riuscito (prima, dopo
# "+" e "-", una pagina nuova riusava un id gia completato e il "+" non cambiava nulla).
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser sulla pagina vera. Solo ASCII (PowerShell 5.1).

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
    $a = $text.IndexOf($start); if ($a -lt 0) { return '' }
    if ($end -eq '') { return $text.Substring($a) }
    $b = $text.IndexOf($end, $a + $start.Length); if ($b -lt 0) { return '' }
    return $text.Substring($a, $b - $a)
}
$aGrave = [string][char]0x00E0

# S01 script: passi nel blocco, guardia prima di cambiare il numero, nessun salvataggio su change/blur, classe sul canvas
# solo con configurazione valida, riga modificata, observer per i controlli ricreati da fuori durante l'invio, fuoco.
function Test-Js([string]$js) {
    $step = Get-Block $js 'function stepQuantity(step) {' "`n  }"
    $init = Get-Block $js 'function initialize() {' "`n  if (document.readyState"
    $guard = $step.IndexOf('if (busy || blocked || !step || step.disabled) return;')
    $write = $step.IndexOf('input.value = String(next);')
    return ($step -ne '' -and $init -ne '' -and
            $js.Contains("var lockSelector = 'button[form=`"ksNativeCartForm`"],[data-ks-mini-quantity-input],[data-ks-mini-step]';") -and
            ([regex]::Matches($js, 'canvas\.querySelectorAll\(lockSelector\)').Count -eq 3) -and
            -not $js.Contains("querySelectorAll('button[form=`"ksNativeCartForm`"],[data-ks-mini-quantity-input]')") -and
            $guard -ge 0 -and $write -gt $guard -and
            $step.Contains('var next = Math.min(9999, Math.max(1, base + delta));') -and
            $step.Contains('submit(update);') -and
            -not ($js -match "addEventListener\('(change|blur|focusout)'") -and
            $js.Contains("wrapper.classList.toggle('ks-mini-quantity-dirty', dirty);") -and
            $init.Contains("if (configuration()) canvas.classList.add('ks-mini-stepper-ready');") -and
            $init.Contains('new window.MutationObserver(lockReplacedControls).observe(content, { childList: true });') -and
            $js.Contains("stepFocused: active && active.matches && active.matches('[data-ks-mini-step]') ? active.getAttribute('data-ks-mini-step') : null") -and
            ([regex]::Matches($js, 'view\.inputFocused \|\| view\.buttonFocused \|\| view\.stepFocused').Count -eq 2))
}
# S02 stile: passi nascosti senza la classe dello script, 44x44 con la classe; "Aggiorna" nascosto solo con la classe e
# riga non modificata.
function Test-Css([string]$css) {
    $m = Get-Block $css '/* KS-A04-SIDECART-QTY-STEPPER-1B' ''
    return ($m -ne '' -and
            $m.Contains("#ksMiniCartCanvas .ks-mini-step {`n    display: none;`n}") -and
            $m.Contains("#ksMiniCartCanvas.ks-mini-stepper-ready .ks-mini-step {`n    display: inline-flex;") -and
            $m.Contains("    width: 44px;`n    height: 44px;") -and
            $m.Contains("#ksMiniCartCanvas.ks-mini-stepper-ready .ks-mini-quantity-editor:not(.ks-mini-quantity-dirty) .ks-mini-quantity-update {`n    display: none;`n}") -and
            -not ($m -match '(?m)^#ksMiniCartCanvas \.ks-mini-quantity-update \{\s*display: none'))
}
# S03 markup del server: "-" prima e "+" dopo il campo, type=button, nomi con il prodotto, limiti 1 e 9999; "Aggiorna"
# resta un submit nativo.
function Test-Vb([string]$vb) {
    $render = Get-Block $vb 'Public Function RenderQuantityControl(' 'End Function'
    $minus = $render.IndexOf("data-ks-mini-step='-1'"); $area = $render.IndexOf('<textarea'); $plus = $render.IndexOf("data-ks-mini-step='1'"); $upd = $render.IndexOf("type='submit' form='ksNativeCartForm' name='ksCartAction'")
    $labels = Get-Block $vb 'Private Shared Function BuildRowLabel(' 'End Function'
    return ($render -ne '' -and $labels -ne '' -and $minus -ge 0 -and $area -gt $minus -and $plus -gt $area -and $upd -gt $plus -and
            ([regex]::Matches($render, "<button type='button' class='ks-mini-step'").Count -eq 2) -and
            $render.Contains('If(currentQuantity <= 1D, " disabled", "")') -and
            $render.Contains('If(currentQuantity >= 9999D, " disabled", "")') -and
            $render.Contains(('"Diminuisci quantit' + $aGrave + ' di " & productName')) -and
            $render.Contains(('"Aumenta quantit' + $aGrave + ' di " & productName')) -and
            $labels.Contains('If(description Is Nothing OrElse IsDBNull(description), String.Empty, Convert.ToString(description)).Trim()') -and
            $labels.Contains('Return If(name.Length = 0, fallback, prefix & name)') -and
            $vb.Contains('Return HttpUtility.HtmlAttributeEncode(BuildRowLabel("Rimuovi ", description, "Rimuovi articolo"))') -and
            $vb.Contains('Return HttpUtility.HtmlEncode(BuildRowLabel("Rimuovi ", description, "Rimuovi articolo"))') -and
            $vb.Contains('Return HttpUtility.HtmlAttributeEncode(BuildRowLabel("Vai a ", description, "Vai al prodotto"))'))
}
# S04 markup del cassetto: nessun nome fisso.
function Test-Ascx([string]$ascx) {
    return (-not $ascx.Contains('aria-label="Rimuovi articolo"') -and -not $ascx.Contains('aria-label="Vai al prodotto"') -and
            $ascx.Contains("title='<%# RemoveLabelAttr(Eval(`"Descrizione1`")) %>' aria-label='<%# RemoveLabelAttr(Eval(`"Descrizione1`")) %>'") -and
            $ascx.Contains('<span class="visually-hidden"><%# RemoveLabelText(Eval("Descrizione1")) %></span>') -and
            $ascx.Contains("aria-label='<%# ProductLinkLabelAttr(Eval(`"Descrizione1`")) %>'"))
}
# S05 cart_add: dopo un cart-set riuscito gli id progressivi del cassetto si azzerano (come le rimozioni a :104).
function Test-CartAdd([string]$vb) {
    $std = Get-Block $vb 'Private Sub HandleStandardAction(' 'End Sub'
    return ($std.Contains("        CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)`n        If setAbsoluteQuantity Then CartMutationIdempotencyService.ClearProgressiveRequestIds(HttpContext.Current, `"cart-set:mini:`")`n        StoreStandardFeedback(result, cartReturnUrl, setAbsoluteQuantity)"))
}
# S06 versioni di foglio e script.
function Test-Master([string]$master) {
    return ($master.Contains('ThemeManager.Asset("css/minicart-ui.css") & "?v=20261205-qty-stepper-1b"') -and
            $master.Contains('ThemeManager.Asset("js/ks-minicart-quantity.js") %>?v=20261205-qty-stepper-1b'))
}

$js = Read-Repo 'Public/assets/keepstore/js/ks-minicart-quantity.js'
$css = Read-Repo 'Public/assets/keepstore/css/minicart-ui.css'
$vb = Read-Repo 'Public/ui/controls/MiniCart.ascx.vb'
$ascx = Read-Repo 'Public/ui/controls/MiniCart.ascx'
$cartAdd = Read-Repo 'cart_add.aspx.vb'
$master = Read-Repo 'Page.master'
Check (Test-Js $js) 'S01 script: passi nel blocco, guardia, niente change/blur, classe, observer, fuoco'
Check (Test-Css $css) 'S02 stile dei passi e Aggiorna solo a riga modificata'
Check (Test-Vb $vb) 'S03 markup del server con - N + e nomi'
Check (Test-Ascx $ascx) 'S04 nomi con il prodotto nel cassetto'
Check (Test-CartAdd $cartAdd) 'S05 id progressivi del cassetto azzerati dopo cart-set'
Check (Test-Master $master) 'S06 versioni di foglio e script'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Js (Mutate $js "[data-ks-mini-quantity-input],[data-ks-mini-step]';" "[data-ks-mini-quantity-input]';" 'M01')) 'M01 passi fuori dal blocco'
    $m02 = Mutate $js "    if (busy || blocked || !step || step.disabled) return;`n" "" 'M02a'
    $m02 = Mutate $m02 "    input.value = String(next);`n" "    input.value = String(next);`n    if (busy || blocked || !step || step.disabled) return;`n" 'M02b'
    Detected (Test-Js $m02) 'M02 numero cambiato prima della guardia'
    Detected (Test-Js (Mutate $js "    canvas.addEventListener('keydown', function (event) {" "    canvas.addEventListener('change', function (event) { var b = event.target.closest('[data-ks-mini-quantity]'); if (b) submit(b.querySelector('[data-ks-mini-update]')); });`n    canvas.addEventListener('keydown', function (event) {" 'M03')) 'M03 salvataggio su change'
    Detected (Test-Css (Mutate $css "#ksMiniCartCanvas.ks-mini-stepper-ready .ks-mini-quantity-editor:not(.ks-mini-quantity-dirty) .ks-mini-quantity-update {" "#ksMiniCartCanvas .ks-mini-quantity-editor:not(.ks-mini-quantity-dirty) .ks-mini-quantity-update {" 'M04')) 'M04 Aggiorna nascosto anche senza script'
    Detected (Test-Ascx (Mutate $ascx "aria-label='<%# RemoveLabelAttr(Eval(`"Descrizione1`")) %>'" 'aria-label="Rimuovi articolo"' 'M05')) 'M05 nome di Rimuovi fisso'
    Detected (Test-CartAdd (Mutate $cartAdd "        If setAbsoluteQuantity Then CartMutationIdempotencyService.ClearProgressiveRequestIds(HttpContext.Current, `"cart-set:mini:`")`n" "" 'M06')) 'M06 id progressivi non azzerati'
    Detected (Test-Js (Mutate $js 'new window.MutationObserver(lockReplacedControls).observe(content, { childList: true });' '' 'M07')) 'M07 observer tolto'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    # Clic vero del mouse al centro dell'elemento (sposta il fuoco, rispetta disabled come una persona).
    function Invoke-Mouse($b, [string]$selector) {
        $pos = [string](Invoke-KsJs $b ('(function(){var e=document.querySelector(' + (ConvertTo-Json $selector -Compress) + ');if(!e)return "";e.scrollIntoView({block:"center"});var r=e.getBoundingClientRect();return Math.round(r.left+r.width/2)+","+Math.round(r.top+r.height/2);})()'))
        if ($pos -eq '') { throw ('ELEMENT_NOT_FOUND: ' + $selector) }
        $xy = $pos.Split(',')
        foreach ($t in @('mousePressed', 'mouseReleased')) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = [int]$xy[0]; y = [int]$xy[1]; button = 'left'; clickCount = 1 } }
    }
    # Contatore dei cicli POST cart-set -> GET dello stato: un POST con un ciclo ancora aperto e una sovrapposizione.
    $tracer = @'
(function(){ if(window.__ksQ) return 'ok'; var q=window.__ksQ={posts:0,overlap:0,open:false,cycles:[],start:0,lastSet:''}; var f=window.fetch.bind(window);
 window.fetch=function(raw,opt){ var u=String(raw&&raw.url||raw), body=opt&&typeof opt.body==='string'?opt.body:'';
  if(/cart_add\.aspx/i.test(u)&&/cart-set/.test(decodeURIComponent(body))){ if(q.open) q.overlap++; q.open=true; q.posts++; q.start=performance.now(); q.lastSet=body; }
  var p=f(raw,opt); if(/cart_state_async\.aspx/i.test(u)&&q.open){ p.then(function(){},function(){}).then(function(){ setTimeout(function(){ if(q.open){q.open=false;q.cycles.push(Math.round(performance.now()-q.start));} },0); }); }
  return p; }; return 'ok'; })()
'@
    $rowState = @'
(function(id,tcid){ var c=document.getElementById('ksMiniCartCanvas'); var w=c.querySelector('[data-ks-mini-quantity][data-ks-id="'+id+'"][data-ks-tcid="'+tcid+'"]'); if(!w) return JSON.stringify({missing:true});
 var m=w.querySelector('[data-ks-mini-step="-1"]'), p=w.querySelector('[data-ks-mini-step="1"]'), u=w.querySelector('[data-ks-mini-update]'), a=document.activeElement, s=c.querySelector('[data-ks-mini-quantity-status]');
 function R(e){var r=e.getBoundingClientRect();return [Math.round(r.width),Math.round(r.height)];}
 return JSON.stringify({qty:w.getAttribute('data-ks-quantity'), val:w.querySelector('[data-ks-mini-quantity-input]').value, minusDis:m.disabled, plusDis:p.disabled, minus:R(m), plus:R(p), updVisible:u.getClientRects().length>0,
  busy:c.getAttribute('aria-busy')==='true', status:s?s.getAttribute('data-state'):'', focus:a&&a.closest&&a.closest('[data-ks-mini-quantity]')===w?(a.getAttribute('data-ks-mini-step')||a.tagName):'', q:window.__ksQ}); })
'@
    function Get-Row($b, [string]$id, [string]$tcid) { return ([string](Invoke-KsJs $b ($rowState + "('" + $id + "','" + $tcid + "')"))) | ConvertFrom-Json }
    function Wait-Idle($b, [string]$id, [string]$tcid) {
        for ($i = 0; $i -lt 60; $i++) { Start-Sleep -Milliseconds 250; $r = Get-Row $b $id $tcid; if (-not $r.busy -and -not $r.q.open) { return $r } }
        return (Get-Row $b $id $tcid)
    }
    function Get-ServerQty($b, [string]$id, [string]$tcid) {
        $j = [string](Invoke-KsJs $b ("fetch('cart_state_async.aspx',{credentials:'same-origin',cache:'no-store',headers:{Accept:'application/json'}}).then(function(r){return r.json()}).then(function(d){var m=(d.cart&&d.cart.items||[]).filter(function(i){return String(i.id)==='" + $id + "'&&String(i.tcid)==='" + $tcid + "'});return JSON.stringify({n:(d.cart&&d.cart.items||[]).length,qty:m.length?m[0].qty:0});})"))
        return ($j | ConvertFrom-Json)
    }
    function Open-Drawer($b) {
        $null = Invoke-KsJs $b "(function(){var c=document.getElementById('ksMiniCartCanvas');if(!c.classList.contains('show'))bootstrap.Offcanvas.getOrCreateInstance(c).show();return 1})()"
        # Il clic del mouse usa le coordinate: si attende la fine dell'animazione (cassetto dentro lo schermo). Dopo una
        # navigazione il browser senza finestra non disegna fotogrammi da solo e la transizione resta ferma: una cattura
        # minima ne forza uno.
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 250
            $null = Invoke-KsCdp $b 'Page.captureScreenshot' @{ format = 'png'; clip = @{ x = 0; y = 0; width = 4; height = 4; scale = 1 } }
            if ([string](Invoke-KsJs $b "(function(){var r=document.getElementById('ksMiniCartCanvas').getBoundingClientRect();return r.right<=innerWidth+1&&r.left>=-1?'in':'out'})()") -eq 'in') { Start-Sleep -Milliseconds 300; return }
        }
    }
    function Add-Items($b, [int]$count) {
        Open-KsUrl $b ($BaseUrl + $CatalogPath) | Out-Null; Start-Sleep -Seconds 3
        for ($i = 0; $i -lt $count; $i++) {
            $null = Invoke-KsJs $b "(function(){var c=document.getElementById('ksMiniCartCanvas');if(c&&c.classList.contains('show')){bootstrap.Offcanvas.getOrCreateInstance(c).hide();}var card=document.querySelectorAll('.card-product')[$i];var l=card?[].slice.call(card.querySelectorAll('.js-ks-cart-link')).filter(function(x){return x.offsetParent!==null;})[0]:null;if(l){l.click();}return l?1:0})()"
            Start-Sleep -Seconds 4
        }
    }
    function Clear-Cart($b) {
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null
        $null = Invoke-KsJs $b "(function(){var b=[].slice.call(document.querySelectorAll('button[name=ksCartAction]')).filter(function(x){return /Svuota/.test(x.textContent)})[0];if(b&&!b.disabled){b.click();return 1}return 0})()"
        Start-Sleep -Seconds 3
    }
    $rowsJs = "JSON.stringify([].slice.call(document.querySelectorAll('#ksMiniCartCanvas [data-ks-mini-quantity]')).map(function(w){return w.getAttribute('data-ks-id')+'|'+w.getAttribute('data-ks-tcid')}))"

    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        Add-Items $b 2
        Open-Drawer $b
        $keys = @(([string](Invoke-KsJs $b $rowsJs) | ConvertFrom-Json) | ForEach-Object { $_ })
        Check ($keys.Count -eq 2) ('L00 due righe modificabili nel cassetto: ' + ($keys -join ','))
        $k = $keys[0].Split('|'); $id = $k[0]; $tc = $k[1]
        $null = Invoke-KsJs $b $tracer
        $g = [string](Invoke-KsJs $b @'
(function(){ var c=document.getElementById('ksMiniCartCanvas'), out={bad:[],remove:[],heights:[]}; function R(e){return e.getBoundingClientRect();}
 if(!c.classList.contains('ks-mini-stepper-ready')) out.bad.push('noready');
 [].slice.call(c.querySelectorAll('.ks-mini-cart-item')).forEach(function(it,i){ out.heights.push(Math.round(R(it).height));
  var rm=it.querySelector('.ks-mini-remove'); out.remove.push(rm.getAttribute('aria-label')+'|'+rm.getAttribute('title')+'|'+rm.textContent.trim());
  [].slice.call(it.querySelectorAll('[data-ks-mini-step],[data-ks-mini-quantity-input],.ks-mini-remove')).forEach(function(e,j){var r=R(e); if(r.width<43.9||r.height<43.9) out.bad.push('row'+i+':small'+j);});
  var ps=it.querySelectorAll('[data-ks-mini-step]'); var rr=R(rm); [].slice.call(ps).forEach(function(p,j){var r=R(p); if(r.right>rr.left-0.5&&r.bottom>rr.top+0.5&&r.top<rr.bottom-0.5) out.bad.push('row'+i+':overlap'+j);});
  if(it.querySelector('[data-ks-mini-update]').getClientRects().length) out.bad.push('row'+i+':updvisible');
  var link=it.querySelector('.ks-mini-product-link'); out.link=(out.link||[]).concat([link.getAttribute('aria-label')]); });
 out.overflowX=c.scrollWidth>c.clientWidth+1; return JSON.stringify(out); })()
'@) | ConvertFrom-Json
        $names = @($g.remove | ForEach-Object { $_.Split('|')[0] })
        Check ($g.bad.Count -eq 0 -and -not $g.overflowX) ('L01 passi visibili 44x44, nessuna sovrapposizione con Rimuovi, Aggiorna nascosto: ' + ($g.bad -join ' '))
        Check (@($g.heights | Where-Object { $_ -gt 148 }).Count -eq 0) ('L02 righe <= 148 px a 390: ' + ($g.heights -join ','))
        Check ($names.Count -eq 2 -and $names[0] -ne $names[1] -and @($names | Where-Object { $_ -notlike 'Rimuovi ?*' -or $_ -eq 'Rimuovi articolo' }).Count -eq 0 -and @($g.remove | Where-Object { $p = $_.Split('|'); $p[0] -ne $p[1] -or $p[0] -ne $p[2] }).Count -eq 0) ('L03 Rimuovi con il nome del prodotto: ' + ($names -join ' / '))
        Check (@($g.link | Where-Object { $_ -notlike 'Vai a ?*' -or $_ -eq 'Vai al prodotto' }).Count -eq 0 -and $g.link[0] -ne $g.link[1]) ('L04 link della foto con il nome: ' + ($g.link -join ' / '))
        $r = Get-Row $b $id $tc
        Check ($r.qty -eq '1' -and $r.minusDis -and -not $r.plusDis) ('L05 a 1: - disabilitato, + attivo')
        Invoke-Mouse $b ('[data-ks-mini-quantity][data-ks-id="' + $id + '"] [data-ks-mini-step="1"]')
        $r = Wait-Idle $b $id $tc; $s = Get-ServerQty $b $id $tc
        Check ($r.qty -eq '2' -and $s.qty -eq 2 -and $r.status -eq 'saved' -and $r.q.posts -eq 1 -and -not $r.minusDis) ("L06 + porta 1 -> 2 confermato dal server (cassetto $($r.qty), server $($s.qty), POST $($r.q.posts), stato $($r.status))")
        Check ($r.focus -eq '1') ('L07 fuoco resta su + della stessa riga: ' + $r.focus)
        $null = Invoke-KsJs $b ("(function(){var s='[data-ks-mini-quantity][data-ks-id=`"" + $id + "`"] [data-ks-mini-step=`"1`"]';[0,60,120].forEach(function(t){setTimeout(function(){var e=document.querySelector(s);if(e){e.click();}},t)});return 1})()")
        Start-Sleep -Milliseconds 300
        $r = Wait-Idle $b $id $tc; $s = Get-ServerQty $b $id $tc
        Check ($r.q.posts -eq 2 -and $r.qty -eq '3' -and $s.qty -eq 3 -and $r.q.overlap -eq 0) ("L08 tre clic rapidi = un solo ciclo, 2 -> 3, mai sovrapposti (POST $($r.q.posts), cassetto $($r.qty), server $($s.qty), sovrapposizioni $($r.q.overlap))")
        Invoke-Mouse $b ('[data-ks-mini-quantity][data-ks-id="' + $id + '"] [data-ks-mini-step="1"]'); $r = Wait-Idle $b $id $tc
        Invoke-Mouse $b ('[data-ks-mini-quantity][data-ks-id="' + $id + '"] [data-ks-mini-step="-1"]'); $r = Wait-Idle $b $id $tc; $s = Get-ServerQty $b $id $tc
        Check ($r.qty -eq '3' -and $s.qty -eq 3 -and $r.q.posts -eq 4 -and $r.focus -eq '-1') ("L09 + poi - = 4 -> 3, fuoco su - (cassetto $($r.qty), server $($s.qty), POST $($r.q.posts), fuoco $($r.focus))")
        Invoke-Mouse $b ('[data-ks-mini-quantity][data-ks-id="' + $id + '"] [data-ks-mini-step="-1"]'); $r = Wait-Idle $b $id $tc
        Invoke-Mouse $b ('[data-ks-mini-quantity][data-ks-id="' + $id + '"] [data-ks-mini-step="-1"]'); $r = Wait-Idle $b $id $tc; $s = Get-ServerQty $b $id $tc
        Check ($r.qty -eq '1' -and $s.qty -eq 1 -and $r.minusDis -and $r.focus -eq '1') ("L10 fino a 1: - disabilitato e fuoco sull'altro passo (cassetto $($r.qty), fuoco $($r.focus))")
        $cycles = @($r.q.cycles); $avg = if ($cycles.Count) { [Math]::Round((($cycles | Measure-Object -Sum).Sum) / $cycles.Count) } else { 0 }
        Write-Output ('INFO latenza POST+GET per passo (ms): ' + ($cycles -join ',') + ' media ' + $avg)
        # Numero scritto: Aggiorna compare solo se diverso, nessun invio senza Invio/Aggiorna, poi Rimuovi toglie la riga.
        $null = Invoke-KsJs $b ("(function(){var w=document.querySelector('[data-ks-mini-quantity][data-ks-id=`"" + $id + "`"]'),i=w.querySelector('textarea');i.focus();i.value='5';i.dispatchEvent(new Event('input',{bubbles:true}));return 1})()")
        $r = Get-Row $b $id $tc
        Check ($r.updVisible -and $r.q.posts -eq 6) ('L11 numero scritto: Aggiorna visibile, nessun invio')
        $postsBefore = $r.q.posts
        Invoke-Mouse $b ('#ksMiniCartCanvas .ks-mini-cart-item:has([data-ks-mini-quantity][data-ks-id="' + $id + '"]) .ks-mini-cart-costs')  # tocco fuori dal campo (blur) senza invio
        Start-Sleep -Milliseconds 800
        $r = Get-Row $b $id $tc
        Check ($r.q.posts -eq $postsBefore) ('L12 uscita dal campo senza invio (POST ' + $r.q.posts + ')')
        $removeSel = '#ksMiniCartCanvas .ks-mini-cart-item:has([data-ks-mini-quantity][data-ks-id="' + $id + '"]) .ks-mini-remove'
        Invoke-Mouse $b $removeSel
        Start-Sleep -Seconds 5; try { Wait-KsLoad $b 30 } catch { }
        $s = Get-ServerQty $b $id $tc
        Check ($s.qty -eq 0 -and $s.n -eq 1) ("L13 numero scritto poi Rimuovi: riga rimossa, nessun cart-set 5 (righe $($s.n), quantita $($s.qty))")
        # Riuso dell'id progressivo: pagina nuova (id progressivo per la quantita 1), +, -, pagina nuova, + deve funzionare.
        $k2 = $keys[1].Split('|'); $id2 = $k2[0]; $tc2 = $k2[1]
        Open-KsUrl $b ($BaseUrl + $CatalogPath) | Out-Null; Start-Sleep -Seconds 2; Open-Drawer $b; $null = Invoke-KsJs $b $tracer
        Invoke-Mouse $b ('[data-ks-mini-quantity][data-ks-id="' + $id2 + '"] [data-ks-mini-step="1"]'); $null = Wait-Idle $b $id2 $tc2
        Invoke-Mouse $b ('[data-ks-mini-quantity][data-ks-id="' + $id2 + '"] [data-ks-mini-step="-1"]'); $null = Wait-Idle $b $id2 $tc2
        Open-KsUrl $b ($BaseUrl + $CatalogPath) | Out-Null; Start-Sleep -Seconds 2; Open-Drawer $b; $null = Invoke-KsJs $b $tracer
        Invoke-Mouse $b ('[data-ks-mini-quantity][data-ks-id="' + $id2 + '"] [data-ks-mini-step="1"]'); $r = Wait-Idle $b $id2 $tc2; $s = Get-ServerQty $b $id2 $tc2
        Check ($r.qty -eq '2' -and $s.qty -eq 2 -and $r.status -eq 'saved') ("L14 +, -, pagina nuova, + = 2 (id non riusato): cassetto $($r.qty), server $($s.qty), stato $($r.status)")
        Clear-Cart $b
    } finally { Stop-KsBrowser $b }

    # Telefoni stretti e desktop: niente sporgenze o sovrapposizioni, passi visibili.
    foreach ($s in @(@(320, 700, $true), @(360, 780, $true), @(1280, 900, $false))) {
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            Add-Items $b 1; Open-Drawer $b
            $null = Invoke-KsJs $b "(function(){var i=document.querySelector('#ksMiniCartCanvas textarea[data-ks-mini-quantity-input]');i.value='12';i.dispatchEvent(new Event('input',{bubbles:true}));return 1})()"
            $m = [string](Invoke-KsJs $b @'
(function(){ var c=document.getElementById('ksMiniCartCanvas'),it=c.querySelector('.ks-mini-cart-item'),bad=[]; function R(e){return e.getBoundingClientRect();} var ir=R(it), rr=R(it.querySelector('.ks-mini-remove'));
 [].slice.call(it.querySelectorAll('[data-ks-mini-step],[data-ks-mini-quantity-input],[data-ks-mini-update]')).forEach(function(e,j){var r=R(e); if(r.width<43.9||r.height<43.9) bad.push('small'+j); if(r.right>ir.right+0.5||r.left<ir.left-0.5) bad.push('outside'+j); if(r.right>rr.left-0.5&&r.bottom>rr.top+0.5&&r.top<rr.bottom-0.5) bad.push('overlap'+j);});
 if(c.scrollWidth>c.clientWidth+1) bad.push('overflowX'); return JSON.stringify(bad); })()
'@)
            Check ($m -eq '[]') ("L$($s[0]) passi, campo e Aggiorna dentro la riga e fuori da Rimuovi: " + $m)
            Clear-Cart $b
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'SIDECART_QTY_STEPPER_1B_PASS'
