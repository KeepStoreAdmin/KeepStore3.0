[CmdletBinding()]
param([switch]$Mutants, [string]$ShotDir = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CART-SHIPPING-ESTIMATE-BAR-1A. La barra fissa del carrello ripete la spedizione stimata del riepilogo, solo copiata.
# Sito LAB (https, 127.0.0.1, porta 18843), visitatore, un articolo nel carrello di una sessione nuova: nessun ordine e nessuna
# scrittura diretta nel database. I casi rari (Gratis, stima assente, importi lunghi) si ottengono cambiando nella pagina il
# riquadro del server, che e la sola fonte della barra; il calcolo della stima lo prova Test-CartShippingEstimate.ps1. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$css = 'Public\assets\keepstore\css\cart-ui.css'
$js = 'Public\assets\keepstore\js\ks-cart-bar.js'
$files = @('carrello.aspx', $css, $js)
$fail = 0; $checks = 0
$label = 'Spedizione stimata '
function Check([string]$id, [bool]$ok, [string]$text) { $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + ($text -replace '[^ -~]', '?')) }; if ($script:until -eq $id) { throw 'FERMATA' } }
$until = ''   # nelle mutazioni lo scenario si ferma al controllo che la deve prendere
$repoBytes = @{}; $siteBytes = @{}
foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
# Lo stato da rimettere si legge solo col lucchetto preso.
foreach ($f in $files) { $siteBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)) }
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$base = 'https://www.taikun.it:18843'
function Write-Site([string]$rel, [byte[]]$bytes) {
    $p = Join-Path $SitePath $rel
    if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($p)) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) }
}

$helpers = @'
(function(){
function q(s){return document.querySelector(s);}
function txt(e){return e?e.textContent.replace(/\s+/g,' ').trim():'';}
function vis(e){return !!e&&e.getClientRects().length>0&&getComputedStyle(e).visibility!=='hidden';}
document.documentElement.style.scrollBehavior='auto';
window.__ksB={
 box:function(){return q('[data-ks-cart-shipping]');},
 row:function(){return q('#ksCartBar .ks-cart-bar__shipping');},
 state:function(){var x=this.box(),r=this.row(),b=q('#ksCartBar'),c=q('#ksCartBar .ks-cart-bar__cta'),s=q('#ksCartBar .ks-cart-bar__summary');
  var on=vis(b),cr=on?c.getBoundingClientRect():null,sr=on?s.getBoundingClientRect():null,rr=vis(r)?r.getBoundingClientRect():null;
  return JSON.stringify({on:on,boxShown:!!x&&!x.hidden,busy:!!x&&x.getAttribute('aria-busy')==='true',amount:x?txt(x.querySelector('[data-ks-cart-shipping-amount]')):'',
   row:vis(r),text:vis(r)?txt(r):'',total:txt(q('#ksCartBar .ks-cart-bar__total')),
   lines:rr?Math.round(rr.height/parseFloat(getComputedStyle(r).lineHeight)):0,size:rr?parseFloat(getComputedStyle(r).fontSize):0,
   cta:on&&!!document.elementFromPoint(cr.left+cr.width/2,cr.top+cr.height/2)&&document.elementFromPoint(cr.left+cr.width/2,cr.top+cr.height/2)===c&&c.scrollWidth<=c.clientWidth+1&&cr.right<=window.innerWidth-15&&cr.width>=96&&(cr.left>=sr.right+8||cr.top>=sr.bottom),
   cut:on?(s.scrollWidth>s.clientWidth+1||(rr?r.scrollWidth>r.clientWidth+1:false)):false,ctaW:on?Math.round(cr.width):0,
   h:on?b.offsetHeight:0,varH:document.documentElement.style.getPropertyValue('--ks-cart-bar-h'),pad:Math.round(parseFloat(getComputedStyle(document.body).paddingBottom)),
   over:document.documentElement.scrollWidth-window.innerWidth,live:b?[b].concat([].slice.call(b.querySelectorAll('*'))).filter(function(e){return e.hasAttribute('aria-live')||/^(status|alert|log)$/.test(e.getAttribute('role')||'')||e.tagName==='OUTPUT';}).length:0});},
 set:function(o){var x=this.box();if('amount' in o)x.querySelector('[data-ks-cart-shipping-amount]').textContent=o.amount;if('hidden' in o)x.hidden=o.hidden;if('total' in o)q('.ks-cart-subtotal-value').textContent=o.total;return 1;},
 watch:function(){var me=this;window.__ksLog=[];window.__ksNoReload=1;function rec(){var s=JSON.parse(me.state());window.__ksLog.push({busy:s.busy,row:s.row,text:s.text,h:s.h});}
  var o=new MutationObserver(function(){Promise.resolve().then(function(){Promise.resolve().then(rec);});});o.observe(me.box(),{attributes:true,childList:true,characterData:true,subtree:true});return 1;},
 log:function(){return JSON.stringify(window.__ksLog||[]);}
};
return 1;})()
'@
function Js($b, [string]$expr) { return [string](Invoke-KsJs $b $expr) }
function Wait-Js($b, [string]$expr, [int]$sec = 40) { for ($i = 0; $i -lt ($sec * 5); $i++) { try { if ((Js $b $expr) -eq 'true') { return $true } } catch { }; Start-Sleep -Milliseconds 200 }; return $false }
# scheda in primo piano: da nascosta non arrivano scroll, resize e ResizeObserver
function Open-Page($b, [string]$path) { Open-KsUrl $b ($base + $path) 300 | Out-Null; $null = Invoke-KsCdp $b 'Page.bringToFront' @{}; $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }; $null = Wait-Js $b "document.readyState==='complete'" 90; Start-Sleep -Milliseconds 500; $null = Invoke-KsJs $b $helpers }
function State($b) { return (ConvertFrom-Json (Js $b 'window.__ksB.state()')) }
function Set-Box($b, [string]$o) { $null = Invoke-KsJs $b ('window.__ksB.set(' + $o + ')'); Start-Sleep -Milliseconds 250; return (State $b) }
function Set-Width($b, [int]$w, [int]$h = 844) { $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = $w; height = $h; deviceScaleFactor = 2; mobile = $true }; $null = Invoke-KsJs $b 'window.scrollTo(0,0);1'; Start-Sleep -Milliseconds 500 }
function Height-Ok($s) { return ($s.varH -eq ([string]$s.h + 'px') -and $s.pad -eq $s.h) }
function Save-Shot($b, [string]$name) { if ($ShotDir) { Save-KsScreenshot $b (Join-Path $ShotDir ($name + '.png')) } }

function Invoke-Scenario {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        Open-Page $b '/articoli.aspx?q=mouse'
        $null = Invoke-KsJs $b "(function(){var x=[].filter.call(document.querySelectorAll('button.js-ks-cart-link'),function(e){return e.offsetParent!==null})[0];if(x){x.click()};return 1})()"; Start-Sleep -Seconds 3
        for ($t = 0; $t -lt 5; $t++) { Open-Page $b '/carrello.aspx'; if ((Js $b "document.querySelectorAll('[data-ks-cart-row-id]').length>0") -eq 'true') { break }; Start-Sleep -Seconds 2 }
        if ((Js $b 'document.visibilityState') -ne 'visible') { throw 'PAGINA_NON_VALIDA: scheda del browser nascosta' }
        $s = State $b
        if (-not $s.boxShown -or $s.amount -notmatch '\d') { throw 'PAGINA_NON_VALIDA: nessuna spedizione stimata nel riepilogo' }
        $first = $s.amount
        # B1 importo del server a tutte le larghezze del telefono
        foreach ($w in 390, 360, 430) {
            Set-Width $b $w; $s = State $b
            Check ('B1-' + $w) ($s.on -and $s.row -and $s.text -eq ($label + $first) -and $s.lines -eq 1 -and $s.size -ge 12 -and $s.cta -and -not $s.cut -and $s.over -le 1 -and (Height-Ok $s)) ($w.ToString() + ' px: "' + $s.text + '" sotto ' + $s.total + ', Continua ' + $s.ctaW + ' px, barra ' + $s.h + ' px')
            if ($w -ne 430) { Save-Shot $b ('barra-' + $w) }
        }
        Check 'B2' ($s.live -eq 0) 'la barra non annuncia: resta una sola regione aria-live, il riquadro'
        # B3 importi lunghi: Continua intero e niente testo tagliato, anche a 320
        $bad = ''
        foreach ($w in 320, 360, 390, 430) {
            Set-Width $b $w; $s = Set-Box $b "{amount:'1.234,56',total:'12.345,67'}"
            if (-not ($s.row -and $s.text -eq ($label + '1.234,56') -and $s.cta -and -not $s.cut -and $s.over -le 1 -and (Height-Ok $s))) { $bad += ($w.ToString() + ':' + ($s | ConvertTo-Json -Compress) + ' ') }
            if ($w -eq 360) { Save-Shot $b 'barra-360-lunga' }
        }
        Check 'B3' ($bad -eq '') ('importi lunghi a 320, 360, 390 e 430 px ' + $bad)
        # B3z carattere al 200%: Continua resta intero, sotto se di fianco non ci sta
        $null = Invoke-KsJs $b "(function(){var s=document.createElement('style');s.id='ksBig';s.textContent='.ks-cart-bar__label,.ks-cart-bar__shipping{font-size:24px!important}.ks-cart-bar__total{font-size:40px!important}.ks-cart-bar__cta{font-size:32px!important}';document.head.appendChild(s);return 1})()"
        $bad = ''
        foreach ($w in 320, 390) { Set-Width $b $w; $s = State $b; if (-not ($s.row -and $s.cta -and -not $s.cut -and $s.over -le 1 -and (Height-Ok $s))) { $bad += ($w.ToString() + ':' + ($s | ConvertTo-Json -Compress) + ' ') } }
        Check 'B3z' ($bad -eq '') ('carattere al 200% a 320 e 390 px ' + $bad)
        # l'altezza segue il carattere anche senza altri eventi
        $null = Invoke-KsJs $b "document.getElementById('ksBig').remove();1"; $null = Wait-Js $b "document.documentElement.style.getPropertyValue('--ks-cart-bar-h')===document.getElementById('ksCartBar').offsetHeight+'px'" 5; $s = State $b
        Check 'B3h' (Height-Ok $s) ('altezza della barra riletta da sola: ' + $s.h + ' px, spazio in fondo ' + $s.pad)
        # B4 Gratis, B5 stima nascosta e tornata
        Set-Width $b 390; $s = Set-Box $b "{amount:'Gratis',total:'25,00'}"; $tall = $s.h
        Check 'B4' ($s.row -and $s.text -eq ($label + 'Gratis') -and (Height-Ok $s)) ('stima gratuita: "' + $s.text + '"')
        Save-Shot $b 'barra-390-gratis'
        $s = Set-Box $b '{hidden:true}'
        Check 'B5' ($s.on -and -not $s.row -and $s.h -lt $tall -and (Height-Ok $s)) ('stima assente: nessuna riga, barra ' + $tall + ' -> ' + $s.h + ' px')
        $s = Set-Box $b "{amount:'9,90',hidden:false}"
        Check 'B5b' ($s.row -and $s.text -eq ($label + '9,90') -and (Height-Ok $s)) ('stima tornata: "' + $s.text + '"')
        # B6 cambio di quantita vero: mai l'importo vecchio durante il salvataggio, poi quello del server
        Open-Page $b '/carrello.aspx'; Set-Width $b 390
        $null = Invoke-KsJs $b "window.__ksB.watch();(function(){var i=document.querySelector('[data-ks-cart-row-id] .quantity-product');i.focus();i.value='2';i.dispatchEvent(new Event('input',{bubbles:true}));i.dispatchEvent(new Event('change',{bubbles:true}));i.blur();return 1})()"
        $null = Wait-Js $b "(function(){var l=window.__ksLog;return l.some(function(x){return x.busy})&&!l[l.length-1].busy&&document.querySelector('[data-ks-cart-row-id] .quantity-product').value==='2'})()" 40
        Start-Sleep -Milliseconds 500
        $log = @((ConvertFrom-Json (Js $b 'window.__ksB.log()')) | ForEach-Object { $_ }); $busy = @($log | Where-Object { $_.busy }); $stale = @($busy | Where-Object { $_.text -match '\d' }); $s = State $b
        Check 'B6' ($busy.Count -gt 0 -and $stale.Count -eq 0 -and @($busy | Where-Object { -not $_.row }).Count -eq 0 -and @($busy | Where-Object { $_.h -ne $s.h }).Count -eq 0) ('durante il salvataggio nessun importo e stessa altezza: letture ' + $busy.Count + ', con importo ' + $stale.Count)
        Check 'B6b' ((Js $b 'window.__ksNoReload===1') -eq 'true' -and -not $s.busy -and $s.boxShown -and $s.row -and $s.text -eq ($label + $s.amount)) ('dopo il salvataggio, senza ricarica, la barra dice l importo del riquadro: "' + $s.text + '"')
        # B9 errore definitivo (il server non ricalcola le condizioni): nessun puntino che resta li
        $null = Invoke-KsJs $b "window.fetch=function(){return Promise.resolve(new Response(JSON.stringify({ok:false,code:'commercial_unavailable'}),{status:422,headers:{'Content-Type':'application/json'}}))};document.querySelector('[data-ks-cart-row-id] .btn-increase').click();1"
        $null = Wait-Js $b "!document.querySelector('.ks-cart-page').classList.contains('ks-cart-quantity-async-ready')" 20; Start-Sleep -Milliseconds 500; $s = State $b
        Check 'B9' ($s.on -and $s.busy -and -not $s.row -and (Height-Ok $s)) ('errore definitivo: riga nascosta, riquadro "' + $s.amount + '"')
        # B7 riquadro assente dalla pagina: barra di prima, nessun errore
        Open-Page $b '/carrello.aspx'; Set-Width $b 390
        $r = Js $b ("fetch(document.querySelector('script[src*=\""ks-cart-bar.js\""]').src).then(function(r){return r.text()}).then(function(t){window.__ksB.box().remove();document.getElementById('ksCartBar').remove();try{(0,eval)(t);}catch(e){return 'errore '+e.message}return 'ok'})")
        Start-Sleep -Milliseconds 400; $s = State $b
        Check 'B7' ($r -eq 'ok' -and $s.on -and -not $s.row -and $s.total -ne '') ('senza riquadro: ' + $r + ', barra con il solo totale ' + $s.total)
        # B8 telefono in orizzontale
        Open-Page $b '/carrello.aspx'; Set-Width $b 844 390; $s = State $b
        Check 'B8' ($s.on -and $s.row -and $s.cta -and $s.h -le 90 -and (Height-Ok $s)) ('orizzontale 844x390: barra ' + $s.h + ' px')
        Save-Shot $b 'barra-orizzontale'
    } catch { if ($_.Exception.Message -ne 'FERMATA') { Check 'BX' $false ('errore dello scenario: ' + $_.Exception.Message + ' riga ' + $_.InvocationInfo.ScriptLineNumber) } } finally { Stop-KsBrowser $b }
}

$mutantTable = [ordered]@{
    'MU1' = @{ File = $js; Old = '!shipping || shipping.hidden'; New = '!shipping'; Expect = 'B5' }
    'MU2' = @{ File = $js; Old = 'if (shippingEl.textContent !== text) { shippingEl.textContent = text; }'; New = 'if (!shippingEl.textContent) { shippingEl.textContent = text; }'; Expect = 'B6' }
    'MU3' = @{ File = $js; Old = 'observer.observe(shipping,'; New = 'if (false) observer.observe(shipping,'; Expect = 'B5' }
    'MU4' = @{ File = $css; Old = 'flex-wrap: wrap; /* CART-SHIPPING-ESTIMATE-BAR-1A */'; New = ''; Expect = 'B3z' }
    'MU6' = @{ File = $js; Old = 'new window.ResizeObserver(syncHeight).observe(bar);'; New = ''; Expect = 'B3h' }
    'MU5' = @{ File = $js; Old = "!page.classList.contains('ks-cart-quantity-async-ready')"; New = 'false'; Expect = 'B9' }
}

try {
    foreach ($f in $files) { Write-Site $f $repoBytes[$f] }
    Write-Host 'NOTE prima richiesta al LAB (compilazione)'
    Invoke-Scenario
    if ($Mutants) {
        $ShotDir = ''
        foreach ($k in $mutantTable.Keys) {
            $mu = $mutantTable[$k]
            $text = $utf8.GetString($repoBytes[$mu.File])
            if (([regex]::Matches($text, [regex]::Escape($mu.Old))).Count -ne 1) { Check $k $false 'mutazione non applicabile'; continue }
            foreach ($f in $files) { Write-Site $f $repoBytes[$f] }
            Write-Site $mu.File ($utf8.GetBytes($text.Replace($mu.Old, $mu.New)))
            $saveFail = $script:fail; $saveChecks = $script:checks
            $script:until = $mu.Expect
            $out = & { Invoke-Scenario } 6>&1 | Out-String
            $script:until = ''
            $script:fail = $saveFail; $script:checks = $saveChecks
            Check $k ($out -match ('FAIL ' + $mu.Expect + ' ') -and $out -notmatch 'FAIL BX ') ('mutazione presa da ' + $mu.Expect)
        }
    }
} finally {
    foreach ($f in $files) { Write-Site $f $siteBytes[$f] }
    if (Get-Command Exit-LabSiteTest -ErrorAction SilentlyContinue) { Exit-LabSiteTest }
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'CART_SHIPPING_ESTIMATE_BAR_FAIL'; exit 1 }
Write-Host 'CART_SHIPPING_ESTIMATE_BAR_PASS'
